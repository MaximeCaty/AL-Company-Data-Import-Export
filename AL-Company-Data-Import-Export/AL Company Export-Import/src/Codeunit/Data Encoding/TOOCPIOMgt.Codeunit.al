codeunit 51026 "TOO CPIO Mgt."
{
    /* Cloud compatible cpio archive fast reading / writing : "new ASCII" format (newc, magic 070701), CARC.md §1.1.
       Same use as "TOO TAR Mgt." with a 110-byte header and 4-byte alignment instead of 512-byte blocks.
       Readable by 7-Zip, bsdtar (tar.exe of Windows) and GNU cpio.

     Create / Write :
        CreateCpioArchive();
        WriteCpioEntry(FileInStream: InStream; EntryName: Text);
        SaveCpioArchive(...)

     Read :
        IsCpio(InputInStream: InStream): Boolean
        OpenCpioArchive(CpioInStreamParam: InStream)
        GetEntryList(var EntryList: List of [Text])
        ExtractEntry(EntryName: Text; FileOutStream: OutStream)

     No copy of the archive in memory : written straight into one blob that SaveCpioArchive hands over, read in place
     from the caller's stream (the caller keeps the blob behind it alive), entries reached by position.
     Stream I/O is done in bulk : one text write per header, and headers are read as one block turned to base64 then
     decoded in AL only where needed (a byte-per-byte stream read costs one interop call per byte).
    */

    var
        Base64Convert: Codeunit "Base64 Convert";
        TempBlob: Codeunit "Temp Blob";
        OpenedInStream: InStream;
        ArchOutStream: OutStream;
        EntryPos: Dictionary of [Text, BigInteger];   // name -> position of the entry data in the stream (1-based)
        EntrySize: Dictionary of [Text, BigInteger];  // name -> size of the entry data
        EntryNames: List of [Text];                   // names in archive order
        Buf: array[192] of Byte;                      // decoded header bytes, index = byte offset + 1
        Base64RevMap: array[128] of Integer;          // base64 char code + 1 -> 6-bit value
        HexVal: array[256] of Integer;                // byte + 1 -> hex digit value + 1, 0 = not a hex digit
        EntryNo: Integer;
        IsInitialized: Boolean;
        IsIndexed: Boolean;
        TrailerWritten: Boolean;
        HexDigits: Text;
        MtimeHex: Text;
        BadHeaderErr: Label 'Invalid cpio archive : bad entry header at position %1.', Comment = 'Archive cpio invalide : en-tête d''entrée incorrect à la position %1.';
        TruncatedErr: Label 'Invalid cpio archive : it ends before its trailer entry (position %1).', Comment = 'Archive cpio invalide : elle se termine avant son entrée de fin (position %1).';
        EntryNameErr: Label 'Invalid cpio entry name "%1" : 1 to 99 ASCII characters expected.', Comment = 'Nom d''entrée cpio "%1" invalide : 1 à 99 caractères ASCII attendus.';
        DuplicateErr: Label 'Invalid cpio archive : entry "%1" is present twice.', Comment = 'Archive cpio invalide : l''entrée "%1" est présente deux fois.';
        NotFoundErr: Label 'Entry "%1" not found in the archive.', Comment = 'Entrée "%1" introuvable dans l''archive.';
        NotCpioErr: Label 'The stream is not a cpio archive (new ASCII format).', Comment = 'Le flux n''est pas une archive cpio (format new ASCII).';
        TooLargeErr: Label 'Entry "%1" is too large for a cpio archive (4 GiB at most).', Comment = 'L''entrée "%1" est trop volumineuse pour une archive cpio (4 Gio au plus).';
        MagicTok: Label 'MDcwNzAx', Locked = true;      // base64 of "070701"
        MagicCrcTok: Label 'MDcwNzAy', Locked = true;   // base64 of "070702" (same layout, checksum ignored)
        TrailerTok: Label 'TRAILER!!!', Locked = true;
        FileModeTok: Label '000081A4', Locked = true;   // regular file, 0644
        Zero8Tok: Label '00000000', Locked = true;
        One8Tok: Label '00000001', Locked = true;

    procedure IsCpio(var InputInStream: InStream) Result: Boolean
    var
        Magic: Text;
    begin
        if InputInStream.Length < HeaderSize() then
            exit(false);
        Magic := ReadBlock(InputInStream, 1, 6);
        InputInStream.Position := 1; // reset the stream for reuse
        exit(Magic in [MagicTok, MagicCrcTok]);
    end;

    #region Write
    procedure CreateCpioArchive()
    begin
        Initialize();
        Clear(TempBlob);
        TempBlob.CreateOutStream(ArchOutStream);
        TrailerWritten := false;
        EntryNo := 0;
        MtimeHex := Hex8((CurrentDateTime() - CreateDateTime(19700101D, 000000T)) div 1000);
    end;

    procedure WriteCpioEntry(FileInStream: InStream; EntryName: Text)
    var
        FileSize: BigInteger;
    begin
        if (EntryName = '') or (StrLen(EntryName) > MaxNameLength()) then
            Error(EntryNameErr, EntryName);
        FileInStream.ResetPosition();
        FileSize := FileInStream.Length;
        if FileSize > 4294967295L then
            Error(TooLargeErr, EntryName);
        EntryNo += 1;
        WriteHeader(Hex8(EntryNo), FileModeTok, MtimeHex, FileSize, EntryName);
        if FileSize > 0 then
            CopyStream(ArchOutStream, FileInStream);
        WriteZeros(Pad4(FileSize));
    end;

    /// <summary>Text entry as UTF-8, no terminator (JSON manifests).</summary>
    procedure WriteCpioEntryUtf8(FileContent: Text; EntryName: Text)
    var
        ContentBlob: Codeunit "Temp Blob";
        OutStr: OutStream;
    begin
        OutStr := ContentBlob.CreateOutStream(TextEncoding::UTF8);
        OutStr.WriteText(FileContent);
        WriteCpioEntry(ContentBlob.CreateInStream(), EntryName);
    end;

    procedure SaveCpioArchive(var OutStream: OutStream)
    var
        ArchInStream: InStream;
    begin
        WriteTrailer();
        TempBlob.CreateInStream(ArchInStream);
        CopyStream(OutStream, ArchInStream);
    end;

    /// <summary>Hands the archive blob over, no copy.</summary>
    procedure SaveCpioArchive(var vTempBlob: Codeunit "Temp Blob")
    begin
        WriteTrailer();
        vTempBlob := TempBlob;
    end;

    /// <summary>Stream on the archive blob, no copy : valid as long as this codeunit instance lives and no new archive is created.</summary>
    procedure SaveCpioArchive(var ArchInStream: InStream)
    begin
        WriteTrailer();
        TempBlob.CreateInStream(ArchInStream);
    end;

    local procedure WriteTrailer()
    begin
        if TrailerWritten then
            exit;
        WriteHeader(Zero8Tok, Zero8Tok, Zero8Tok, 0, TrailerTok);
        TrailerWritten := true;
    end;

    local procedure WriteHeader(InoHex: Text; ModeHex: Text; TimeHex: Text; FileSize: BigInteger; EntryName: Text)
    var
        NameSize: Integer;
    begin
        // magic, ino, mode, uid, gid, nlink, mtime, filesize, devmajor, devminor, rdevmajor, rdevminor, namesize,
        // check, name : all ASCII, so one text write gives the exact bytes whatever the stream encoding
        NameSize := StrLen(EntryName) + 1; // with its ending NUL
        ArchOutStream.WriteText(
            '070701' + InoHex + ModeHex + Zero8Tok + Zero8Tok + One8Tok + TimeHex + Hex8(FileSize) +
            Zero8Tok + Zero8Tok + Zero8Tok + Zero8Tok + Hex8(NameSize) + Zero8Tok + EntryName);
        WriteZeros(1 + Pad4(HeaderSize() + NameSize)); // ending NUL + padding of header and name
    end;

    local procedure WriteZeros(Count: Integer)
    var
        ZeroByte: Byte;
        I: Integer;
    begin
        // 4 bytes at most : cheaper than a stream copy from a zero blob
        ZeroByte := 0;
        for I := 1 to Count do
            ArchOutStream.Write(ZeroByte);
    end;

    local procedure Hex8(Value: BigInteger) Hex: Text
    var
        Digit: Integer;
        I: Integer;
    begin
        Hex := Zero8Tok;
        I := 8;
        while Value > 0 do begin
            Digit := Value mod 16;
            Hex[I] := HexDigits[Digit + 1];
            Value := Value div 16;
            I -= 1;
        end;
    end;
    #endregion

    #region Read
    /// <summary>Opens an archive in place : the stream is kept, not copied (its blob must outlive the reads).</summary>
    procedure OpenCpioArchive(var CpioInStreamParam: InStream)
    begin
        Initialize();
        Clear(OpenedInStream);
        OpenedInStream := CpioInStreamParam;
        OpenedInStream.ResetPosition();
        if not IsCpio(OpenedInStream) then
            Error(NotCpioErr);
        ClearIndex();
    end;

    procedure GetEntryList(var Names: List of [Text])
    begin
        BuildIndex();
        Names := EntryNames;
    end;

    procedure HasEntry(EntryName: Text): Boolean
    begin
        BuildIndex();
        exit(EntryPos.ContainsKey(EntryName));
    end;

    /// <summary>Size in bytes of an entry.</summary>
    procedure EntryLength(EntryName: Text) Size: BigInteger
    begin
        BuildIndex();
        if not EntrySize.Get(EntryName, Size) then
            Error(NotFoundErr, EntryName);
    end;

    procedure ExtractEntry(EntryName: Text; FileOutStream: OutStream)
    var
        Size: BigInteger;
        StartPos: BigInteger;
    begin
        BuildIndex();
        if not EntryPos.Get(EntryName, StartPos) then
            Error(NotFoundErr, EntryName);
        Size := EntrySize.Get(EntryName);
        if Size = 0 then
            exit;
        OpenedInStream.Position := StartPos;
        CopyStream(FileOutStream, OpenedInStream, Size);
    end;

    local procedure ClearIndex()
    begin
        Clear(EntryPos);
        Clear(EntrySize);
        Clear(EntryNames);
        IsIndexed := false;
    end;

    /// <summary>Walks the headers once : name -> data position and size. Positions are computed, never read back from the stream.</summary>
    local procedure BuildIndex()
    var
        DataPos: BigInteger;
        FileSize: BigInteger;
        Pos: BigInteger;
        StreamLen: BigInteger;
        BlockLen: Integer;
        NameLen: Integer;
        Block: Text;
        Name: Text;
    begin
        if IsIndexed then
            exit;
        ClearIndex();
        StreamLen := OpenedInStream.Length;
        Pos := 1;
        while true do begin
            if StreamLen - Pos + 1 < 110 then
                Error(TruncatedErr, Pos);
            // One block holds the header and, nearly always, the name (82 characters)
            BlockLen := 192;
            if StreamLen - Pos + 1 < BlockLen then
                BlockLen := StreamLen - Pos + 1;
            Block := ReadBlock(OpenedInStream, Pos, BlockLen);
            if not (CopyStr(Block, 1, 8) in [MagicTok, MagicCrcTok]) then
                Error(BadHeaderErr, Pos);

            // c_filesize at offset 54 (base64 groups 18-20), c_namesize at offset 94 (groups 31-33)
            DecodeGroups(Block, 18, 20);
            DecodeGroups(Block, 31, 33);
            FileSize := HexField(54, Pos);
            NameLen := HexField(94, Pos) - 1; // without its ending NUL
            if (NameLen < 0) or (NameLen > 192) then
                Error(BadHeaderErr, Pos);
            if 110 + NameLen <= BlockLen then begin
                DecodeGroups(Block, 110 div 3, (110 + NameLen - 1) div 3);
                Name := NameFromBuf(110, NameLen);
            end else begin
                // Long name : not whole in the block, read alone
                if Pos + 110 + NameLen - 1 > StreamLen then
                    Error(TruncatedErr, Pos);
                Block := ReadBlock(OpenedInStream, Pos + 110, NameLen);
                DecodeGroups(Block, 0, (NameLen - 1) div 3);
                Name := NameFromBuf(0, NameLen);
            end;

            if Name = TrailerTok then begin
                IsIndexed := true;
                exit;
            end;
            DataPos := Pos + 110 + NameLen + 1 + Pad4(110 + NameLen + 1);
            if DataPos + FileSize - 1 > StreamLen then
                Error(TruncatedErr, Pos);
            if not EntryPos.Add(Name, DataPos) then
                Error(DuplicateErr, Name);
            EntrySize.Add(Name, FileSize);
            EntryNames.Add(Name);
            Pos := DataPos + FileSize + Pad4(FileSize);
        end;
    end;

    /// <summary>Bytes [Pos, Pos + Len) of a stream as base64 : 3 calls whatever the length.</summary>
    local procedure ReadBlock(var InStr: InStream; Pos: BigInteger; Len: Integer): Text
    var
        BlockBlob: Codeunit "Temp Blob";
        BlobInStream: InStream;
        BlobOutStream: OutStream;
    begin
        InStr.Position := Pos;
        BlockBlob.CreateOutStream(BlobOutStream);
        CopyStream(BlobOutStream, InStr, Len);
        BlockBlob.CreateInStream(BlobInStream);
        exit(Base64Convert.ToBase64(BlobInStream));
    end;

    /// <summary>Decodes base64 groups FirstGroup..LastGroup (0-based, 3 bytes each) of a block into Buf, byte offset b at Buf[b + 1].</summary>
    local procedure DecodeGroups(Block: Text; FirstGroup: Integer; LastGroup: Integer)
    var
        C1, C2, C3, C4 : Integer;
        G: Integer;
        I: Integer;
        J: Integer;
    begin
        J := FirstGroup * 4 + 1;
        I := FirstGroup * 3 + 1;
        for G := FirstGroup to LastGroup do begin
            C1 := Base64RevMap[Block[J] + 1];
            C2 := Base64RevMap[Block[J + 1] + 1];
            C3 := Base64RevMap[Block[J + 2] + 1];
            C4 := Base64RevMap[Block[J + 3] + 1];
            Buf[I] := C1 * 4 + C2 div 16;
            Buf[I + 1] := (C2 mod 16) * 16 + C3 div 4;
            Buf[I + 2] := (C3 mod 4) * 64 + C4;
            J += 4;
            I += 3;
        end;
    end;

    /// <summary>8 hex digits at a byte offset of Buf.</summary>
    local procedure HexField(Offset: Integer; Pos: BigInteger) Value: BigInteger
    var
        Digit: Integer;
        I: Integer;
    begin
        for I := Offset + 1 to Offset + 8 do begin
            Digit := HexVal[Buf[I] + 1];
            if Digit = 0 then
                Error(BadHeaderErr, Pos);
            Value := Value * 16 + Digit - 1;
        end;
    end;

    local procedure NameFromBuf(Offset: Integer; NameLen: Integer) Name: Text
    var
        I: Integer;
    begin
        Name := PadStr('', NameLen, ' ');
        for I := 1 to NameLen do
            Name[I] := Buf[Offset + I];
    end;
    #endregion

    #region Tech.
    local procedure Initialize()
    var
        I: Integer;
        Base64Alphabet: Text;
        LowerDigits: Text;
    begin
        if IsInitialized then
            exit;
        Base64Alphabet := 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
        for I := 1 to 64 do
            Base64RevMap[Base64Alphabet[I] + 1] := I - 1;
        HexDigits := '0123456789ABCDEF';
        LowerDigits := 'abcdef';
        for I := 1 to 16 do
            HexVal[HexDigits[I] + 1] := I;
        for I := 1 to 6 do
            HexVal[LowerDigits[I] + 1] := I + 10;
        IsInitialized := true;
    end;

    /// <summary>Bytes to add after N bytes to reach a multiple of 4.</summary>
    local procedure Pad4(N: BigInteger): Integer
    begin
        exit((4 - N mod 4) mod 4);
    end;

    local procedure HeaderSize(): Integer
    begin
        exit(110);
    end;

    local procedure MaxNameLength(): Integer
    begin
        exit(99); // CARC.md §1.1
    end;
    #endregion
}
