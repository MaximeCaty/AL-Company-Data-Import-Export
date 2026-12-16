codeunit 51013 "TOO CARC colstore Mgt."
{
    // CARC column file (CARC.md §1.3) : an inner cpio holding columns.json + one entry "F<field no>" per present column.
    // Read side : column files of archives written before the cpio container are TAR, told apart from their first bytes.

    #region Read
    /// <summary>Decompresses the chunk, checks its MD5 and loads columns.json. Column bytes are extracted on demand.</summary>
    procedure OpenColStore(ArchiveFile: Record "TOO Pipou Archive Files")
    var
        Hash: Codeunit "Cryptography Management";
        MetadataBlob: Codeunit "Temp Blob";
        ColStoreFileInStr: InStream;
        DecompressedInStr: InStream;
        MetadataInStr: InStream;
        HashAlgorithmType: Option MD5,SHA1,SHA256,SHA384,SHA512;
        DecompressedOutStr: OutStream;
        MetadataOutStr: OutStream;
        CalulatedHash: Text;
        Entries: List of [Text];
        I: Integer;
        Md5Err: Label 'File "%1" decompression integrity check failed.\Original data signature hash : %2\Decompressed data signature hash : %3', Comment = 'Le contrôle d''intégrité de la décompression du fichier "%1" a échoué.\Signature d''origine : %2\Signature après décompression : %3';
        NoManifestErr: Label 'Chunk "%1" : missing columns.json.', Comment = 'Bloc "%1" : columns.json manquant.';
        MissingColumnErr: Label 'Chunk "%1" : column entry "%2" is missing.', Comment = 'Bloc "%1" : l''entrée de colonne "%2" est manquante.';
    begin
        ArchiveFile.CalcFields(Data);
        ArchiveFile.Data.CreateInStream(ColStoreFileInStr);
        Clear(DecompressedBlob);
        DecompressedBlob.CreateOutStream(DecompressedOutStr);
        AdvCompress.Decompress(ColStoreFileInStr, DecompressedOutStr, ArchiveFile."Compression Mode");
        DecompressedInStr := DecompressedBlob.CreateInStream();
        if ArchiveFile."Uncompressed MD5 Hash" <> '' then begin
            CalulatedHash := Hash.GenerateHash(DecompressedInStr, HashAlgorithmType::MD5);
            if UpperCase(ArchiveFile."Uncompressed MD5 Hash") <> UpperCase(CalulatedHash) then
                Error(Md5Err, ArchiveFile."File Name", ArchiveFile."Uncompressed MD5 Hash", CalulatedHash);
            DecompressedInStr.ResetPosition();
        end;
        IsCpioFile := CpioMgt.IsCpio(DecompressedInStr);
        if IsCpioFile then begin
            CpioMgt.OpenCpioArchive(DecompressedInStr);
            CpioMgt.GetEntryList(Entries);
        end else begin
            TarMgt.OpenTarArchive(DecompressedInStr); // former container
            TarMgt.GetEntryList(Entries);
        end;
        if not Entries.Contains(ManifestTok) then
            Error(NoManifestErr, ArchiveFile."File Name");
        MetadataOutStr := MetadataBlob.CreateOutStream(TextEncoding::UTF8);
        ExtractEntry(ManifestTok, MetadataOutStr);
        MetadataInStr := MetadataBlob.CreateInStream(TextEncoding::UTF8);
        ParseManifest(MetadataInStr);
        for I := 1 to ColCount do
            if not Entries.Contains(ColEntry[I]) then
                Error(MissingColumnErr, ArchiveFile."File Name", ColEntry[I]);
        FileName := ArchiveFile."File Name";
    end;

    procedure RowCount(): Integer
    begin
        exit(Rows);
    end;

    procedure ColumnCount(): Integer
    begin
        exit(ColCount);
    end;

    /// <summary>Index of the field's column in this chunk, 0 when absent (every value empty).</summary>
    procedure ColumnIndexOf(FieldNo: Integer): Integer
    var
        I: Integer;
    begin
        for I := 1 to ColCount do
            if ColField[I] = FieldNo then
                exit(I);
        exit(0);
    end;

    procedure ColumnField(Index: Integer): Integer
    begin
        exit(ColField[Index]);
    end;

    procedure ColumnCodec(Index: Integer): Text
    begin
        exit(ColCodec[Index]);
    end;

    procedure ColumnSameAs(Index: Integer): Integer
    begin
        exit(ColSameAs[Index]);
    end;

    procedure ColumnDiffOf(Index: Integer): Integer
    begin
        exit(ColDiffOf[Index]);
    end;

    /// <summary>Bytes of a column, extracted into <paramref name="ColumnBlob"/>.</summary>
    procedure GetColumnBlob(Index: Integer; var ColumnBlob: Codeunit "Temp Blob")
    var
        OutStr: OutStream;
    begin
        Clear(ColumnBlob);
        ColumnBlob.CreateOutStream(OutStr);
        ExtractEntry(ColEntry[Index], OutStr);
    end;

    local procedure ExtractEntry(EntryName: Text; OutStr: OutStream)
    begin
        if IsCpioFile then
            CpioMgt.ExtractEntry(EntryName, OutStr)
        else
            TarMgt.ExtractEntry(EntryName, OutStr);
    end;

    local procedure ParseManifest(JsonInStream: InStream)
    var
        I: Integer;
        ColumnsArray: JsonArray;
        ColumnObject: JsonObject;
        RootObject: JsonObject;
        Token: JsonToken;
        InvalidManifestErr: Label 'Chunk "%1" : invalid columns.json (%2).', Comment = 'Bloc "%1" : columns.json invalide (%2).';
    begin
        Clear(ColField);
        Clear(ColEntry);
        Clear(ColCodec);
        Clear(ColSameAs);
        Clear(ColDiffOf);
        ColCount := 0;
        if not RootObject.ReadFrom(JsonInStream) then
            Error(InvalidManifestErr, FileName, 'JSON');
        if not RootObject.Get('rows', Token) then
            Error(InvalidManifestErr, FileName, 'rows');
        Rows := Token.AsValue().AsInteger();
        if not RootObject.Get('columns', Token) then
            Error(InvalidManifestErr, FileName, 'columns');
        ColumnsArray := Token.AsArray();
        if ColumnsArray.Count() > ArrayLen(ColField) then
            Error(InvalidManifestErr, FileName, 'too many columns');
        for I := 0 to ColumnsArray.Count() - 1 do begin
            ColumnsArray.Get(I, Token);
            ColumnObject := Token.AsObject();
            ColCount += 1;
            if not ColumnObject.Get('field', Token) then
                Error(InvalidManifestErr, FileName, 'field');
            ColField[ColCount] := Token.AsValue().AsInteger();
            if not ColumnObject.Get('entry', Token) then
                Error(InvalidManifestErr, FileName, 'entry');
            ColEntry[ColCount] := CopyStr(Token.AsValue().AsText(), 1, MaxStrLen(ColEntry[ColCount]));
            if not ColumnObject.Get('codec', Token) then
                Error(InvalidManifestErr, FileName, 'codec');
            ColCodec[ColCount] := CopyStr(Token.AsValue().AsText(), 1, MaxStrLen(ColCodec[ColCount]));
            if ColumnObject.Get('sameAs', Token) then
                ColSameAs[ColCount] := Token.AsValue().AsInteger();
            if ColumnObject.Get('diffOf', Token) then
                ColDiffOf[ColCount] := Token.AsValue().AsInteger();
        end;
    end;
    #endregion

    #region Write
    procedure CreateColStore()
    begin
        CpioMgt.CreateCpioArchive();
        ColCount := 0;
        Clear(ColSameAs);
    end;

    /// <summary>Adds a present column : entry "F" + field no, its codec name (CARC.md §6).</summary>
    procedure AddColumn(FieldNo: Integer; CodecName: Text; var ColumnBlob: Codeunit "Temp Blob")
    begin
        AddColumn(FieldNo, CodecName, ColumnBlob, 0);
    end;

    /// <summary>Adds a present column with a sameAs modifier (CARC.md §8.1) on field <paramref name="SameAsField"/>, 0 = none.</summary>
    procedure AddColumn(FieldNo: Integer; CodecName: Text; var ColumnBlob: Codeunit "Temp Blob"; SameAsField: Integer)
    var
        InStr: InStream;
        EmptyColumnErr: Label 'Column of field %1 is empty : an all-empty column must be left out of the chunk.', Comment = 'La colonne du champ %1 est vide : une colonne entièrement vide doit être omise du bloc.';
    begin
        if ColumnBlob.Length() = 0 then
            Error(EmptyColumnErr, FieldNo);
        ColCount += 1;
        ColField[ColCount] := FieldNo;
        ColEntry[ColCount] := 'F' + Format(FieldNo, 0, 9);
        ColCodec[ColCount] := CopyStr(CodecName, 1, MaxStrLen(ColCodec[ColCount]));
        ColSameAs[ColCount] := SameAsField;
        ColumnBlob.CreateInStream(InStr);
        CpioMgt.WriteCpioEntry(InStr, ColEntry[ColCount]);
        Clear(ColumnBlob); // free RAM : the column is in the archive now
    end;

    /// <summary>Writes columns.json (last entry) and returns the uncompressed column file.</summary>
    procedure WriteColstoreTo(ChunkRows: Integer; var InStream: InStream)
    var
        I: Integer;
        ColumnsArray: JsonArray;
        ColumnJson: JsonObject;
        MetaJson: JsonObject;
        SerializedJson: Text;
    begin
        MetaJson.Add('rows', ChunkRows);
        for I := 1 to ColCount do begin
            Clear(ColumnJson);
            ColumnJson.Add('field', ColField[I]);
            ColumnJson.Add('entry', ColEntry[I]);
            ColumnJson.Add('codec', ColCodec[I]);
            if ColSameAs[I] <> 0 then
                ColumnJson.Add('sameAs', ColSameAs[I]);
            ColumnsArray.Add(ColumnJson);
        end;
        MetaJson.Add('columns', ColumnsArray);
        MetaJson.WriteTo(SerializedJson);
        CpioMgt.WriteCpioEntryUtf8(SerializedJson, ManifestTok);
        CpioMgt.SaveCpioArchive(InStream);
    end;
    #endregion

    var
        AdvCompress: Codeunit "TOO Advanced Compression Mgt.";
        CpioMgt: Codeunit "TOO CPIO Mgt.";
        TarMgt: Codeunit "TOO TAR Mgt."; // read only : column files of former archives
        DecompressedBlob: Codeunit "Temp Blob"; // backs the stream of CpioMgt / TarMgt : a local one is freed when OpenColStore returns, ExtractEntry then sees an empty stream
        IsCpioFile: Boolean;
        ColCount: Integer;
        Rows: Integer;
        ColField: array[1024] of Integer;
        ColSameAs: array[1024] of Integer;
        ColDiffOf: array[1024] of Integer;
        ColEntry: array[1024] of Text[100];
        ColCodec: array[1024] of Text[30];
        FileName: Text;
        ManifestTok: Label 'columns.json', Locked = true;
}
