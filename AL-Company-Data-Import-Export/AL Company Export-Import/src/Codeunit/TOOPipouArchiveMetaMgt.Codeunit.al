codeunit 51012 "TOO Pipou Archive Meta Mgt."
{
    // CARC container (CARC.md §1-2) : cpio of chunks/, dicts/ and carc.json.gz, written from and read into the archive
    // records ("TOO Pipou Archive" and its Tables / Fields / Files / Dict. / Entity tables).

    #region Create Archive
    procedure CreateArchiveFile(Archive: Record "TOO Pipou Archive"; var TarTempBlob: Codeunit "Temp Blob")
    var
        ArchiveDict: Record "TOO Pipou Archive Dict.";
        ArchiveFile: Record "TOO Pipou Archive Files";
        CpioMgt: Codeunit "TOO CPIO Mgt.";
        TempBlobMeta, TempBlobMetaGZ : Codeunit "Temp Blob";
        PackedBlob: Codeunit "Temp Blob";
        Mgt: Codeunit "TOO Pipou Mgt.";
        DataComp: Codeunit "Data Compression";
        AdvCompress: Codeunit "TOO Advanced Compression Mgt.";
        ExportData: Codeunit "TOO Pipou Export Data";
        Hash: Codeunit "Cryptography Management";
        Window: Dialog;
        InStr: InStream;
        PackedInStr: InStream;
        ChunkCount: Integer;
        I: Integer;
        JsonDicts: JsonArray;
        JsonFiles: JsonArray;
        Root: JsonObject;
        Obj: JsonObject;
        CreatingArchiveMsg: Label 'Merging files into an archive... \ #1########### \ #2#########', Comment = 'Fusion de fichiers dans une archive... \ #1########### \ #2#########';
        OutStr: OutStream;
        Mode: Enum "TOO Compression Algo.";
        HashAlgorithmType: Option MD5,SHA1,SHA256,SHA384,SHA512;
        Serialized: Text;
    begin
        CpioMgt.CreateCpioArchive();
        if GuiAllowed then
            Window.Open(CreatingArchiveMsg);

        // Chunks : stored compressed as they were exported
        ArchiveFile.SetAutoCalcFields(Data);
        ArchiveFile.SetRange("Archive ID", Archive."Archive ID");
        ArchiveFile.SetRange("Archive Name", Archive."Archive Name");
        ChunkCount := ArchiveFile.Count();
        if ArchiveFile.FindSet() then
            repeat
                ArchiveFile.Data.CreateInStream(InStr);
                if InStr.Length() = 0 then
                    Error('File %1 content is empty.', ArchiveFile."File Name");
                CpioMgt.WriteCpioEntry(InStr, ArchiveFile."File Name");
                JsonFiles.Add(FileJson(ArchiveFile));
                I += 1;
                if GuiAllowed then begin
                    Window.Update(1, Mgt.ProgressBar(I / ChunkCount));
                    Window.Update(2, Format(I) + ' / ' + Format(ChunkCount));
                end;
            until ArchiveFile.Next() = 0;

        // Archive dictionaries : only the ones a column used, compressed like a chunk
        ArchiveDict.SetAutoCalcFields(Data);
        ArchiveDict.SetRange("Archive ID", Archive."Archive ID");
        ArchiveDict.SetRange(Used, true);
        if ArchiveDict.FindSet() then
            repeat
                ArchiveDict.Data.CreateInStream(InStr);
                Clear(PackedBlob);
                PackedBlob.CreateOutStream(OutStr);
                Mode := ExportData.DetectBestCompression(Archive, InStr);
                InStr.ResetPosition();
                AdvCompress.Compress(InStr, OutStr, Mode, Archive."Compression Level");
                PackedBlob.CreateInStream(PackedInStr);
                CpioMgt.WriteCpioEntry(PackedInStr, ArchiveDict.ArchiveEntryName());
                InStr.ResetPosition();
                Clear(Obj);
                Obj.Add('name', ArchiveDict."File Name");
                Obj.Add('entry', ArchiveDict.ArchiveEntryName());
                if ArchiveDict."Option Map" then
                    Obj.Add('kind', 'i32')
                else
                    Obj.Add('kind', 'text');
                Obj.Add('codeSize', 1);
                Obj.Add('count', ArchiveDict."Entry Count");
                Obj.Add('compression', AdvCompress.CarcName(Mode));
                Obj.Add('length', PackedBlob.Length());
                Obj.Add('rawLength', InStr.Length());
                Obj.Add('md5', Hash.GenerateHash(InStr, HashAlgorithmType::MD5));
                JsonDicts.Add(Obj);
            until ArchiveDict.Next() = 0;

        // carc.json.gz, last
        Root := BuildMeta(Archive);
        Root.Add('dictionaries', JsonDicts);
        Root.Add('files', JsonFiles);
        Root.WriteTo(Serialized);
        TempBlobMeta.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(Serialized);
        TempBlobMeta.CreateInStream(InStr);
        TempBlobMetaGZ.CreateOutStream(OutStr);
        DataComp.GZipCompress(InStr, OutStr);
        TempBlobMetaGZ.CreateInStream(InStr);
        CpioMgt.WriteCpioEntry(InStr, MetaEntryTok);

        if GuiAllowed then
            Window.Close();
        CpioMgt.SaveCpioArchive(TarTempBlob);
    end;

    /// <summary>Root, entities and tables of carc.json (CARC.md §2).</summary>
    local procedure BuildMeta(Archive: Record "TOO Pipou Archive") Root: JsonObject
    var
        ArchiveEntity: Record "TOO Pipou Archive Entity";
        ArchiveFields: Record "TOO Pipou Archive Fields";
        ArchiveTables: Record "TOO Pipou Archive Tables";
        Mgt: Codeunit "TOO Pipou Mgt.";
        Entities: JsonArray;
        Fields: JsonArray;
        Tables: JsonArray;
        Limits: JsonObject;
        Obj: JsonObject;
        Properties: JsonObject;
        TableObj: JsonObject;
    begin
        Root.Add('format', 'CARC');
        Root.Add('version', Mgt.ArchiveFormatVersion());
        Root.Add('minor', 0);
        Root.Add('createdAt', Format(Archive."Exported Date Time", 0, 9));
        Root.Add('producer', 'ECA Tools (AL)');
        // Informative : what the archive record shows once imported
        Properties.Add('archiveId', Format(Archive."Archive ID", 0, 4));
        Properties.Add('exportedFrom', Archive."Exported From Company");
        Properties.Add('compressionLevel', Format(Archive."Compression Level"));
        Properties.Add('compressionPreset', Archive."Compression Preset");
        Properties.Add('dataSizeKB', Archive."Files Size (KB)");
        Properties.Add('compressedSizeKB', Archive."Files Compressed Size (KB)");
        Properties.Add('totalRecords', Archive."Total Records");
        Root.Add('properties', Properties);
        Limits.Add('chunkMaxBytes', Archive."Chunk Max Size");
        Limits.Add('mixedChunkMaxBytes', Mgt.MixedChunkMaxSize());
        Limits.Add('chunkMaxRows', Mgt.ChunkMaxRows());
        Limits.Add('blobMaxBytes', Archive."Blob Max Size");
        Root.Add('limits', Limits);

        ArchiveEntity.SetRange("Archive ID", Archive."Archive ID");
        if ArchiveEntity.FindSet() then
            repeat
                Clear(Obj);
                Obj.Add('id', ArchiveEntity."Entity ID");
                Obj.Add('name', ArchiveEntity."Company Name");
                Entities.Add(Obj);
            until ArchiveEntity.Next() = 0;
        Root.Add('entities', Entities);

        ArchiveTables.SetRange("Archive ID", Archive."Archive ID");
        if ArchiveTables.FindSet() then
            repeat
                Clear(TableObj);
                Clear(Fields);
                TableObj.Add('id', ArchiveTables."Table ID");
                TableObj.Add('name', ArchiveTables."Table Name");
                TableObj.Add('caption', ArchiveTables."Table Caption");
                TableObj.Add('perEntity', ArchiveTables.DataPerCompany);
                ArchiveFields.SetRange("Archive ID", Archive."Archive ID");
                ArchiveFields.SetRange("Table ID", ArchiveTables."Table ID");
                if ArchiveFields.FindSet() then
                    repeat
                        Fields.Add(FieldJson(ArchiveFields));
                    until ArchiveFields.Next() = 0;
                TableObj.Add('fields', Fields);
                Tables.Add(TableObj);
            until ArchiveTables.Next() = 0;
        Root.Add('tables', Tables);
    end;

    local procedure FieldJson(var ArchiveField: Record "TOO Pipou Archive Fields") Obj: JsonObject
    var
        Kind: Integer;
    begin
        Kind := ArchiveField.Kind;
        if Kind = 0 then // table not exported by a thread (no row) : same rule as the export
            Kind := Codec.KindOf(ArchiveField."Field Type");
        Obj.Add('no', ArchiveField."Field ID");
        Obj.Add('name', ArchiveField."Field Name");
        Obj.Add('caption', ArchiveField."Field Caption");
        Obj.Add('type', Format(ArchiveField."Field Type"));
        if ArchiveField."Max Length" > 0 then
            Obj.Add('len', ArchiveField."Max Length");
        if ArchiveField."Part of Primary Key" then
            Obj.Add('pk', true);
        Obj.Add('kind', Codec.KindName(Kind));
        if ArchiveField."Use Dictionary" and (ArchiveField."Dictionary File Name" <> '') then
            Obj.Add('dict', ArchiveField."Dictionary File Name");
        if ArchiveField.Masked or (Kind = 0) then
            Obj.Add('masked', true);
    end;

    local procedure FileJson(var ArchiveFile: Record "TOO Pipou Archive Files") Obj: JsonObject
    var
        AdvCompress: Codeunit "TOO Advanced Compression Mgt.";
        Runs: JsonArray;
        RunArr: JsonArray;
        Part: Text;
        Sep: Integer;
        EntityID: Integer;
        Rows: Integer;
    begin
        Obj.Add('entry', ArchiveFile."File Name");
        Obj.Add('table', ArchiveFile."Table ID");
        Obj.Add('chunk', ArchiveFile."Chunk No.");
        Obj.Add('rows', ArchiveFile."Number Of Recs");
        foreach Part in ArchiveFile."Entity Runs".Split(';') do
            if Part <> '' then begin
                Sep := StrPos(Part, ':');
                Evaluate(EntityID, CopyStr(Part, 1, Sep - 1));
                Evaluate(Rows, CopyStr(Part, Sep + 1));
                Clear(RunArr);
                RunArr.Add(EntityID);
                RunArr.Add(Rows);
                Runs.Add(RunArr);
            end;
        Obj.Add('entities', Runs);
        Obj.Add('compression', AdvCompress.CarcName(ArchiveFile."Compression Mode"));
        Obj.Add('length', ArchiveFile."Compressed Length");
        Obj.Add('rawLength', ArchiveFile."Uncompressed Length");
        if ArchiveFile."Uncompressed MD5 Hash" <> '' then
            Obj.Add('md5', ArchiveFile."Uncompressed MD5 Hash");
    end;
    #endregion

    #region Import Meta
    /// <summary>carc.json (decompressed in "Metadata Json Content") -> archive records. The archive record is not inserted here.</summary>
    procedure ParseJsonMetaData(var Archive: Record "TOO Pipou Archive")
    var
        ArchDict: Record "TOO Pipou Archive Dict.";
        ArchEntity: Record "TOO Pipou Archive Entity";
        ArchFields: Record "TOO Pipou Archive Fields";
        ArchFile: Record "TOO Pipou Archive Files";
        ArchTable: Record "TOO Pipou Archive Tables";
        TableMeta: Record "Table Metadata";
        AdvComp: Codeunit "TOO Advanced Compression Mgt.";
        Mgt: Codeunit "TOO Pipou Mgt.";
        Win: Dialog;
        InStr: InStream;
        AutoMatchedFields: Integer;
        FieldCount: Integer;
        I: Integer;
        Rows: Integer;
        TotalRecords: Integer;
        TableNames: Dictionary of [Integer, Text];
        TableRows: Dictionary of [Integer, Integer];
        DictSizes: Dictionary of [Text, Integer];
        Arr: JsonArray;
        Runs: JsonArray;
        Obj: JsonObject;
        Root: JsonObject;
        Properties: JsonObject;
        Tok: JsonToken;
        FieldTok: JsonToken;
        RunTok: JsonToken;
        RunArr: JsonArray;
        RunTxt: Text;
        EntityID: Integer;
        LoadingMetaMsg: Label 'Loading archive data definition...\ #1####### \ #2######', Comment = 'Chargement de la définition des données d''archive...\ #1####### \ #2######';
        InvalidJsonErr: Label 'carc.json is not valid JSON : the archive is truncated or corrupted.', Comment = 'carc.json n''est pas un JSON valide : l''archive est tronquée ou corrompue.';
        FormatErr: Label 'This file is not a CARC archive (format "%1").', Comment = 'Ce fichier n''est pas une archive CARC (format "%1").';
        VersionErr: Label 'CARC version %1 is not supported by this application (version %2). Update the extension to import this archive.', Comment = 'La version CARC %1 n''est pas prise en charge par cette application (version %2). Mettez l''extension à jour pour importer cette archive.';
#if not ONPREM
        BscOnCloudErr: Label 'Chunk "%1" is compressed with libbsc, which only exists on-premises.', Comment = 'Le bloc "%1" est compressé avec libbsc, disponible uniquement on-premise.';
#endif
    begin
        if GuiAllowed then
            Win.Open(LoadingMetaMsg);
        Archive."Metadata Json Content".CreateInStream(InStr, TextEncoding::UTF8);
        if not Root.ReadFrom(InStr) then
            Error(InvalidJsonErr);
        if GetText(Root, 'format') <> 'CARC' then
            Error(FormatErr, GetText(Root, 'format'));
        Archive.Version := GetInt(Root, 'version');
        if Archive.Version <> Mgt.ArchiveFormatVersion() then
            Error(VersionErr, Archive.Version, Mgt.ArchiveFormatVersion());

        // Archive
        if Root.Get('properties', Tok) then
            Properties := Tok.AsObject();
        if not Evaluate(Archive."Archive ID", GetText(Properties, 'archiveId')) then
            Archive."Archive ID" := CreateGuid();
        if IsNullGuid(Archive."Archive ID") then
            Archive."Archive ID" := CreateGuid();
        Archive."Archive Sequence No." := 1;
        if Evaluate(Archive."Exported Date Time", GetText(Root, 'createdAt'), 9) then;
        Archive."Files Size (KB)" := GetDec(Properties, 'dataSizeKB');
        Archive."Files Compressed Size (KB)" := GetDec(Properties, 'compressedSizeKB');
        if Archive."Files Size (KB)" <> 0 then
            Archive."Compression Ratio (%)" := Round(100 * (1 - (Archive."Files Compressed Size (KB)" / Archive."Files Size (KB)")), 0.01);
        Archive."Exported From Company" := CopyStr(GetText(Properties, 'exportedFrom'), 1, MaxStrLen(Archive."Exported From Company"));
        Archive."Enable Columns Transcoding" := true;
        // Informative, blank on archives written before the property
        Archive."Compression Preset" := CopyStr(GetText(Properties, 'compressionPreset'), 1, MaxStrLen(Archive."Compression Preset"));

        // Entities (companies)
        ArchEntity.SetRange("Archive ID", Archive."Archive ID");
        ArchEntity.DeleteAll();
        if Root.Get('entities', Tok) then
            foreach Tok in Tok.AsArray() do begin
                Obj := Tok.AsObject();
                ArchEntity.Init();
                ArchEntity."Archive ID" := Archive."Archive ID";
                ArchEntity."Entity ID" := GetInt(Obj, 'id');
                ArchEntity."Company Name" := CopyStr(GetText(Obj, 'name'), 1, MaxStrLen(ArchEntity."Company Name"));
                ArchEntity.Insert();
                if Archive."Exported From Company" = '' then
                    Archive."Exported From Company" := ArchEntity."Company Name";
            end;

        // Dictionaries : the content is extracted by ImportArchiveFile
        ArchDict.SetRange("Archive ID", Archive."Archive ID");
        ArchDict.DeleteAll();
        if Root.Get('dictionaries', Tok) then
            foreach Tok in Tok.AsArray() do begin
                Obj := Tok.AsObject();
                ArchDict.Init();
                ArchDict."Archive ID" := Archive."Archive ID";
                ArchDict."File Name" := CopyStr(GetText(Obj, 'name'), 1, MaxStrLen(ArchDict."File Name"));
                ArchDict."Entry Name" := CopyStr(GetText(Obj, 'entry'), 1, MaxStrLen(ArchDict."Entry Name"));
                ArchDict."Compression Mode" := AdvComp.FromCarcName(GetText(Obj, 'compression'));
                ArchDict."Entry Count" := GetInt(Obj, 'count');
                ArchDict."Option Map" := GetText(Obj, 'kind') = 'i32';
                ArchDict.Used := true;
                ArchDict."Built At" := CurrentDateTime();
                ArchDict.Insert();
                DictSizes.Set(ArchDict."File Name", GetInt(Obj, 'codeSize'));
            end;

        // Tables and fields
        if GuiAllowed then
            Win.Update(1, 'Tables');
        if Root.Get('tables', Tok) then begin
            Arr := Tok.AsArray();
            foreach Tok in Arr do begin
                Obj := Tok.AsObject();
                ArchTable.Init();
                ArchTable."Archive ID" := Archive."Archive ID";
                ArchTable."Table ID" := GetInt(Obj, 'id');
                ArchTable."Table Name" := CopyStr(GetText(Obj, 'name'), 1, MaxStrLen(ArchTable."Table Name"));
                ArchTable."Table Caption" := CopyStr(GetText(Obj, 'caption'), 1, MaxStrLen(ArchTable."Table Caption"));
                ArchTable.DataPerCompany := GetBool(Obj, 'perEntity', true);
                TableNames.Set(ArchTable."Table ID", ArchTable."Table Name");
                // Try to match table
                TableMeta.SetRange(ID, ArchTable."Table ID");
                if not TableMeta.IsEmpty() then begin
                    ArchTable."Matched Table ID" := ArchTable."Table ID";
                    ArchTable."Select For Import" := true;
                end;

                AutoMatchedFields := 0;
                FieldCount := 0;
                if Obj.Get('fields', FieldTok) then
                    foreach FieldTok in FieldTok.AsArray() do begin
                        ParseField(Archive, ArchTable, FieldTok.AsObject(), DictSizes, ArchFields);
                        ArchFields.Insert();
                        FieldCount += 1;
                        if ArchFields."Matched Field ID" <> 0 then
                            AutoMatchedFields += 1;
                    end;

                if (ArchTable."Matched Table ID" = 0) or (AutoMatchedFields = 0) then
                    ArchTable."Match Status" := ArchTable."Match Status"::Missing
                else
                    if AutoMatchedFields = FieldCount then
                        ArchTable."Match Status" := ArchTable."Match Status"::Full
                    else
                        ArchTable."Match Status" := ArchTable."Match Status"::Partial;
                ArchTable.Insert();
                I += 1;
                if GuiAllowed then
                    Win.Update(2, Mgt.ProgressBar(I / Arr.Count()));
            end;
        end;

        // Files (chunks)
        if GuiAllowed then
            Win.Update(1, 'Files');
        I := 0;
        if Root.Get('files', Tok) then begin
            Arr := Tok.AsArray();
            foreach Tok in Arr do begin
                Obj := Tok.AsObject();
                ArchFile.Init();
                ArchFile."Archive ID" := Archive."Archive ID";
                ArchFile."Archive Name" := Archive."Archive Name";
                ArchFile."Archive Seq. No." := Archive."Archive Sequence No.";
                ArchFile."File Name" := CopyStr(GetText(Obj, 'entry'), 1, MaxStrLen(ArchFile."File Name"));
                ArchFile."Table ID" := GetInt(Obj, 'table');
                if TableNames.ContainsKey(ArchFile."Table ID") then
                    ArchFile."Table Name" := CopyStr(TableNames.Get(ArchFile."Table ID"), 1, MaxStrLen(ArchFile."Table Name"));
                ArchFile."Chunk No." := GetInt(Obj, 'chunk');
                ArchFile."Column Storage" := true;
                ArchFile."Compression Mode" := AdvComp.FromCarcName(GetText(Obj, 'compression'));
#if not ONPREM
                if ArchFile."Compression Mode" = ArchFile."Compression Mode"::libbsc then
                    Error(BscOnCloudErr, ArchFile."File Name");
#endif
                ArchFile."Compressed Length" := GetInt(Obj, 'length');
                ArchFile."Uncompressed Length" := GetInt(Obj, 'rawLength');
                if ArchFile."Uncompressed Length" > 0 then
                    ArchFile."Comp. Ratio" := Round(100 * (1 - (ArchFile."Compressed Length" / ArchFile."Uncompressed Length")), 0.01);
                ArchFile."Uncompressed MD5 Hash" := CopyStr(GetText(Obj, 'md5'), 1, MaxStrLen(ArchFile."Uncompressed MD5 Hash"));
                Rows := GetInt(Obj, 'rows');
                ArchFile."Number Of Recs" := Rows;
                ArchFile."End Index" := Rows; // informative : rows of the chunk
                if TableRows.ContainsKey(ArchFile."Table ID") then
                    TableRows.Set(ArchFile."Table ID", TableRows.Get(ArchFile."Table ID") + Rows)
                else
                    TableRows.Set(ArchFile."Table ID", Rows);
                RunTxt := '';
                if Obj.Get('entities', RunTok) then begin
                    Runs := RunTok.AsArray();
                    foreach RunTok in Runs do begin
                        RunArr := RunTok.AsArray();
                        RunArr.Get(0, FieldTok);
                        EntityID := FieldTok.AsValue().AsInteger();
                        RunArr.Get(1, FieldTok);
                        RunTxt += Format(EntityID, 0, 9) + ':' + Format(FieldTok.AsValue().AsInteger(), 0, 9) + ';';
                    end;
                end;
                ArchFile."Entity Runs" := CopyStr(RunTxt.TrimEnd(';'), 1, MaxStrLen(ArchFile."Entity Runs"));
                ArchFile.Insert();
                TotalRecords += Rows;
                I += 1;
                if GuiAllowed then
                    Win.Update(2, Mgt.ProgressBar(I / Arr.Count()));
            end;
            Archive."No. Files" := Arr.Count();
        end;
        Archive."Total Records" := TotalRecords;
        Archive."Total Tables" := TableNames.Count();

        // Records per table, all companies : the import progress counts them
        foreach EntityID in TableRows.Keys() do
            if ArchTable.Get(Archive."Archive ID", EntityID) then begin
                ArchTable."No. of Records" := TableRows.Get(EntityID);
                ArchTable.Modify();
            end;
        ArchEntity.UpdateTotalRecords(Archive."Archive ID");

        if GuiAllowed then
            Win.Close();
    end;

    local procedure ParseField(var Archive: Record "TOO Pipou Archive"; var ArchTable: Record "TOO Pipou Archive Tables"; Obj: JsonObject; var DictSizes: Dictionary of [Text, Integer]; var ArchFields: Record "TOO Pipou Archive Fields")
    var
        LocalField: Record Field;
        Size: Integer;
    begin
        ArchFields.Init();
        ArchFields."Archive ID" := Archive."Archive ID";
        ArchFields."Table ID" := ArchTable."Table ID";
        ArchFields."Field ID" := GetInt(Obj, 'no');
        ArchFields."Field Name" := CopyStr(GetText(Obj, 'name'), 1, MaxStrLen(ArchFields."Field Name"));
        ArchFields."Field Caption" := CopyStr(GetText(Obj, 'caption'), 1, MaxStrLen(ArchFields."Field Caption"));
        ArchFields."Field Type" := FieldTypeFromName(GetText(Obj, 'type'));
        ArchFields."Field Type Name" := CopyStr(GetText(Obj, 'type'), 1, MaxStrLen(ArchFields."Field Type Name"));
        ArchFields."Max Length" := GetInt(Obj, 'len');
        ArchFields."Part of Primary Key" := GetBool(Obj, 'pk', false);
        if not Obj.Contains('pk') then
            if LocalField.Get(ArchFields."Table ID", ArchFields."Field ID") then
                ArchFields."Part of Primary Key" := LocalField.IsPartOfPrimaryKey;
        // A kind this reader does not know is masked : the field imports its empty value (minor version, CARC.md §2)
        ArchFields.Kind := Codec.KindFromName(GetText(Obj, 'kind'));
        ArchFields.Masked := GetBool(Obj, 'masked', false) or (ArchFields.Kind = 0);
        ArchFields."Dictionary File Name" := CopyStr(GetText(Obj, 'dict'), 1, MaxStrLen(ArchFields."Dictionary File Name"));
        ArchFields."Use Dictionary" := ArchFields."Dictionary File Name" <> '';
        if DictSizes.Get(ArchFields."Dictionary File Name", Size) then
            ArchFields."Dict Index Size" := Size;
        // Try to match field
        ArchFields."Matched Table ID" := ArchTable."Table ID"; // avoid additional calcfield
        ArchFields.SearchMatchingField(ArchTable."Table ID");
    end;

    /// <summary>AL type name of carc.json (CARC.md §2.1) -> "TOO Fields Types" : the enum value of the same name.</summary>
    local procedure FieldTypeFromName(Name: Text) FldType: Enum "TOO Fields Types"
    var
        Names: List of [Text];
        Index: Integer;
    begin
        Names := Enum::"TOO Fields Types".Names();
        Index := Names.IndexOf(Name);
        if Index = 0 then
            exit(FldType::" ");
        exit(Enum::"TOO Fields Types".FromInteger(Enum::"TOO Fields Types".Ordinals().Get(Index)));
    end;
    #endregion

    #region JSON Helper
    // Direct key lookup, not a JSONPath : Get is a single hashtable hit, the key is taken literally.
    local procedure GetText(var JsObj: JsonObject; KeyName: Text): Text
    var
        JsonTok: JsonToken;
    begin
        if not JsObj.Get(KeyName, JsonTok) then
            exit('');
        if not JsonTok.IsValue then
            exit('');
        if JsonTok.AsValue().IsNull then
            exit('');
        exit(JsonTok.AsValue().AsText());
    end;

    local procedure GetInt(var JsObj: JsonObject; KeyName: Text): Integer
    var
        JsonTok: JsonToken;
    begin
        if not JsObj.Get(KeyName, JsonTok) then
            exit(0);
        if not JsonTok.IsValue then
            exit(0);
        exit(JsonTok.AsValue().AsInteger());
    end;

    local procedure GetDec(var JsObj: JsonObject; KeyName: Text): Decimal
    var
        JsonTok: JsonToken;
    begin
        if not JsObj.Get(KeyName, JsonTok) then
            exit(0);
        if not JsonTok.IsValue then
            exit(0);
        exit(JsonTok.AsValue().AsDecimal());
    end;

    local procedure GetBool(var JsObj: JsonObject; KeyName: Text; Default: Boolean): Boolean
    var
        JsonTok: JsonToken;
    begin
        if not JsObj.Get(KeyName, JsonTok) then
            exit(Default);
        if not JsonTok.IsValue then
            exit(Default);
        exit(JsonTok.AsValue().AsBoolean());
    end;
    #endregion

    var
        Codec: Codeunit "TOO CARC Codec";
        MetaEntryTok: Label 'carc.json.gz', Locked = true;
}
