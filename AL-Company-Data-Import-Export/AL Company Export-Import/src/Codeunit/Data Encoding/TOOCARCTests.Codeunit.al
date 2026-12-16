// CARC test vectors (CARC.md §11) against the AL codec : the byte layouts the C# reader (PipouNativeCheck) checks too.
// Also pins down the BC runtime behaviours the format relies on : UTF-8 Write(Text) + 0x00, Write(Guid) byte order.
codeunit 51054 "TOO CARC Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Codec: Codeunit "TOO CARC Codec";
        AreEqualErr: Label 'Expected: <%1>, actual: <%2>. %3', Locked = true;
        AreNotEqualErr: Label 'Expected different values: <%1> and <%2>. %3', Locked = true;
        IsTrueErr: Label 'Expected true. %1', Locked = true;
        IsFalseErr: Label 'Expected false. %1', Locked = true;

    [Test]
    procedure T01_SVarint()
    var
        TempBlob: Codeunit "Temp Blob";
        OutS: OutStream;
        InS: InStream;
    begin
        TempBlob.CreateOutStream(OutS);
        Codec.WriteSVarint(OutS, 0);
        Codec.WriteSVarint(OutS, -1);
        Codec.WriteSVarint(OutS, 1);
        Codec.WriteSVarint(OutS, -3);
        Codec.WriteSVarint(OutS, 63);
        Codec.WriteSVarint(OutS, 64);
        Codec.WriteSVarint(OutS, 400);
        AreEqual('00 01 02 05 7E 80 01 A0 06', Hex(TempBlob), 'svarint bytes');
        TempBlob.CreateInStream(InS);
        AreEqual(0, Codec.ReadSVarint(InS), 'svarint 0');
        AreEqual(-1, Codec.ReadSVarint(InS), 'svarint -1');
        AreEqual(1, Codec.ReadSVarint(InS), 'svarint 1');
        AreEqual(-3, Codec.ReadSVarint(InS), 'svarint -3');
        AreEqual(63, Codec.ReadSVarint(InS), 'svarint 63');
        AreEqual(64, Codec.ReadSVarint(InS), 'svarint 64');
        AreEqual(400, Codec.ReadSVarint(InS), 'svarint 400');
    end;

    [Test]
    procedure T02_Decimal()
    var
        TempBlob: Codeunit "Temp Blob";
        OutS: OutStream;
        InS: InStream;
        Wide: Decimal;
    begin
        TempBlob.CreateOutStream(OutS);
        Codec.WriteDecimal(OutS, 0);
        Codec.WriteDecimal(OutS, -1);
        Codec.WriteDecimal(OutS, 12.50);
        Codec.WriteDecimal(OutS, 0.001);
        AreEqual('00 00 00 01 01 FA 01 03 02', Hex(TempBlob), 'dec bytes');
        TempBlob.CreateInStream(InS);
        AreEqual(0, Codec.ReadDecimal(InS), 'dec 0');
        AreEqual(-1, Codec.ReadDecimal(InS), 'dec -1');
        AreEqual(12.5, Codec.ReadDecimal(InS), 'dec 12.50');
        AreEqual(0.001, Codec.ReadDecimal(InS), 'dec 0.001');

        // Mantissas beyond 62 bits : the decimal arithmetic path, both ways
        Clear(TempBlob);
        TempBlob.CreateOutStream(OutS);
        Wide := 79228162514264337593543950335.0;
        Codec.WriteDecimal(OutS, Wide);
        Codec.WriteDecimal(OutS, -Wide);
        Codec.WriteDecimal(OutS, 1234567890.12345678901234567);
        TempBlob.CreateInStream(InS);
        AreEqual(Wide, Codec.ReadDecimal(InS), 'dec max');
        AreEqual(-Wide, Codec.ReadDecimal(InS), 'dec min');
        AreEqual(1234567890.12345678901234567, Codec.ReadDecimal(InS), 'dec 27 digits');
    end;

    [Test]
    procedure T03_TextUtf8()
    var
        TempBlob: Codeunit "Temp Blob";
        OutS: OutStream;
        InS: InStream;
        Value: Text;
    begin
        // The whole format relies on it : Write(Text) on a UTF-8 stream = UTF-8 bytes + 0x00, no BOM
        TempBlob.CreateOutStream(OutS, TextEncoding::UTF8);
        Codec.WriteText(OutS, 'AB');
        Codec.WriteText(OutS, '');
        Codec.WriteText(OutS, 'é€');
        AreEqual('41 42 00 00 C3 A9 E2 82 AC 00', Hex(TempBlob), 'utf8z bytes');
        TempBlob.CreateInStream(InS, TextEncoding::UTF8);
        InS.Read(Value);
        AreEqual('AB', Value, 'utf8z AB');
        InS.Read(Value);
        AreEqual('', Value, 'utf8z empty');
        InS.Read(Value);
        AreEqual('é€', Value, 'utf8z é€');
    end;

    [Test]
    procedure T04_Front()
    var
        TempBlob: Codeunit "Temp Blob";
        OutS: OutStream;
        InS: InStream;
        Prev: Text;
    begin
        TempBlob.CreateOutStream(OutS, TextEncoding::UTF8);
        Codec.WriteFront(OutS, 'C00001', Prev);
        Codec.WriteFront(OutS, 'C00002', Prev);
        Codec.WriteFront(OutS, 'Cé1', Prev);
        Codec.WriteFront(OutS, 'Cé2', Prev);
        AreEqual('00 43 30 30 30 30 31 00 05 32 00 01 C3 A9 31 00 03 32 00', Hex(TempBlob), 'front bytes');
        Prev := '';
        TempBlob.CreateInStream(InS, TextEncoding::UTF8);
        AreEqual('C00001', Codec.ReadFront(InS, Prev), 'front 1');
        AreEqual('C00002', Codec.ReadFront(InS, Prev), 'front 2');
        AreEqual('Cé1', Codec.ReadFront(InS, Prev), 'front 3');
        AreEqual('Cé2', Codec.ReadFront(InS, Prev), 'front 4');
    end;

    [Test]
    procedure T05_Guid()
    var
        TempBlob: Codeunit "Temp Blob";
        OutS: OutStream;
        Value: Guid;
    begin
        // .NET byte order : what Write(Guid) produces and the C# reader expects
        Evaluate(Value, '{00112233-4455-6677-8899-AABBCCDDEEFF}');
        TempBlob.CreateOutStream(OutS);
        OutS.Write(Value);
        AreEqual('33 22 11 00 55 44 77 66 88 99 AA BB CC DD EE FF', Hex(TempBlob), 'guid bytes');
    end;

    [Test]
    procedure T06_DateTimeUnits()
    var
        Value: DateTime;
    begin
        AreEqual(199958, Codec.DateToP(20260926D), 'date p');
        AreEqual(199959, Codec.DateToP(ClosingDate(20260926D)), 'closing date p');
        AreEqual(0, Codec.DateToP(0D), '0D');
        AreEqual(20260926D, Codec.PToDate(199958), 'p -> date');
        AreEqual(ClosingDate(20260926D), Codec.PToDate(199959), 'p -> closing date');
        AreEqual(0D, Codec.PToDate(0), 'p 0 -> 0D');

        AreEqual(48871138, Codec.TimeToP(133431.137T), 'time p');
        AreEqual(1, Codec.TimeToP(000000T), 'midnight p');
        AreEqual(0, Codec.TimeToP(0T), '0T');
        AreEqual(133431.137T, Codec.PToTime(48871138), 'p -> time');
        AreEqual(000000T, Codec.PToTime(1), 'p 1 -> midnight');
        AreEqual(0T, Codec.PToTime(0), 'p 0 -> 0T');

        Evaluate(Value, '2026-09-26T13:34:31.137Z', 9);
        AreEqual(8638234471137L, Codec.DateTimeToV(Value), 'datetime v');
        AreEqual(Value, Codec.VToDateTime(8638234471137L), 'v -> datetime');
        AreEqual(0, Codec.DateTimeToV(0DT), '0DT');
        AreEqual(0DT, Codec.VToDateTime(0), 'v 0 -> 0DT');
    end;

    [Test]
    procedure T07_Dictionaries()
    var
        TempBlob: Codeunit "Temp Blob";
        OutS: OutStream;
        InS: InStream;
        Texts: List of [Text];
        Ints: List of [Integer];
        I: Integer;
    begin
        Texts.Add('CHF');
        Texts.Add('EUR');
        TempBlob.CreateOutStream(OutS, TextEncoding::UTF8);
        Codec.WriteTextDict(OutS, Texts);
        AreEqual('02 00 43 48 46 00 00 45 55 52 00', Hex(TempBlob), 'text dictionary bytes');
        Clear(Texts);
        TempBlob.CreateInStream(InS);
        Codec.ReadTextDict(InS, Texts);
        AreEqual('EUR', Texts.Get(2), 'text dictionary read');

        // 200 entries : the count varint is 2 bytes >= 128 (export failed with "invalid data in the stream")
        Clear(Texts);
        for I := 1 to 199 do
            Texts.Add('K' + Format(I, 0, 9));
        Texts.Add('Kéa€😀');
        Clear(TempBlob);
        TempBlob.CreateOutStream(OutS, TextEncoding::UTF8);
        Codec.WriteTextDict(OutS, Texts);
        Clear(Texts);
        TempBlob.CreateInStream(InS);
        Codec.ReadTextDict(InS, Texts);
        AreEqual(200, Texts.Count(), 'large text dictionary count');
        AreEqual('K150', Texts.Get(150), 'large text dictionary entry');
        AreEqual('Kéa€😀', Texts.Get(200), 'large text dictionary utf-8');

        // Empty blob : a dictionary not built yet (inline build of this thread) reads as no entry
        Clear(Texts);
        Clear(TempBlob);
        TempBlob.CreateInStream(InS);
        Codec.ReadTextDict(InS, Texts);
        AreEqual(0, Texts.Count(), 'empty text dictionary');
        Clear(Ints);
        Codec.ReadIntDict(InS, Ints);
        AreEqual(0, Ints.Count(), 'empty i32 dictionary');

        Ints.Add(0);
        Ints.Add(1);
        Ints.Add(2);
        Ints.Add(10);
        Clear(TempBlob);
        TempBlob.CreateOutStream(OutS);
        Codec.WriteIntDict(OutS, Ints);
        AreEqual('04 00 02 02 10', Hex(TempBlob), 'i32 dictionary bytes');
        Clear(Ints);
        TempBlob.CreateInStream(InS);
        Codec.ReadIntDict(InS, Ints);
        AreEqual(10, Ints.Get(4), 'i32 dictionary read');
    end;

    [Test]
    procedure T09_Utf8StreamRawByte()
    var
        TempBlob: Codeunit "Temp Blob";
        OutS: OutStream;
        InS: InStream;
        B: Byte;
    begin
        // Platform behaviour the import relies on : is a Byte >= 128 written / read raw on a UTF-8 stream ?
        B := 200;
        TempBlob.CreateOutStream(OutS, TextEncoding::UTF8);
        OutS.Write(B);
        AreEqual('C8', Hex(TempBlob), 'Write(Byte) raw on a UTF-8 stream');
        B := 0;
        TempBlob.CreateInStream(InS, TextEncoding::UTF8);
        InS.Read(B);
        AreEqual(200, B, 'Read(Byte) raw on a UTF-8 stream');
    end;

    [Test]
    procedure T08_RecordIdRef()
    var
        TempLog: Record "TOO Pipou Import Log" temporary;
        TempBlob: Codeunit "Temp Blob";
        EmptyRecID: RecordId;
        RecID: RecordId;
        KeyRef: RecordRef;
        LogRef: RecordRef;
        FldRef: FieldRef;
        InS: InStream;
        OutS: OutStream;
    begin
        // ref : BC's binary RecordID, table no LE + NavType Code (31490 = 02 7B) + key value + 00 00
        KeyRef.Open(Database::Customer);
        KeyRef.Field(1).Value := 'C00010';
        RecID := KeyRef.RecordId;
        TempLog."Record ID" := RecID;
        LogRef.GetTable(TempLog);
        FldRef := LogRef.Field(TempLog.FieldNo("Record ID"));
        TempBlob.CreateOutStream(OutS, TextEncoding::UTF8);
        IsTrue(Codec.WriteRef(OutS, FldRef), 'ref written');
        // after the 1-byte length : table 18, NavType Code
        IsTrue(Hex(TempBlob).Substring(4).StartsWith('12 00 00 00 02 7B'), 'ref bytes ' + Hex(TempBlob));

        // Read back into an empty RecordID field
        Clear(TempLog."Record ID");
        LogRef.GetTable(TempLog);
        FldRef := LogRef.Field(TempLog.FieldNo("Record ID"));
        TempBlob.CreateInStream(InS, TextEncoding::UTF8);
        Codec.ReadRef(InS, FldRef);
        AreEqual(Format(RecID), Format(FldRef.Value), 'ref round trip');

        // Empty RecordID : length 0
        Clear(TempBlob);
        TempLog."Record ID" := EmptyRecID;
        LogRef.GetTable(TempLog);
        FldRef := LogRef.Field(TempLog.FieldNo("Record ID"));
        TempBlob.CreateOutStream(OutS);
        IsFalse(Codec.WriteRef(OutS, FldRef), 'empty ref');
        AreEqual('00', Hex(TempBlob), 'empty ref bytes');
    end;

    [Test]
    procedure T10_TableFilterText()
    var
        TempTenantPermission: Record "Tenant Permission" temporary;
        RecRef: RecordRef;
        FldRef: FieldRef;
        EnUsText: Text;
        Lang: Integer;
    begin
        // TableFilter (kind text) : Format / Evaluate use the field captions of the session language, the export and
        // the import pin en-US. Same calls as the export (Format 0, 9) and the import (Evaluate on the FieldRef).
        RecRef.GetTable(TempTenantPermission);
        FldRef := RecRef.Field(TempTenantPermission.FieldNo("Security Filter"));
        Lang := GlobalLanguage();
        GlobalLanguage(Codec.TableFilterLanguage());
        IsTrue(Evaluate(FldRef, 'G/L Entry: Global Dimension 1 Code=13*'), 'evaluate en-US');
        EnUsText := Format(FldRef.Value, 0, 9);
        GlobalLanguage(4108);
        AreNotEqual(EnUsText, Format(FldRef.Value, 0, 9), 'fr-CH captions differ (observed on DEV)');
        GlobalLanguage(Codec.TableFilterLanguage());
        AreEqual('G/L Entry: Global Dimension 1 Code=13*', Format(FldRef.Value, 0, 9), 'en-US round trip');
        IsTrue(Evaluate(FldRef, ''), 'evaluate empty');
        AreEqual('', Format(FldRef.Value, 0, 9), 'empty filter');
        GlobalLanguage(Lang);
    end;

    // Minimal asserts (Library Assert semantics : numbers compared as decimals, other values by Format(â€¦, 0, 2)) :
    // keeps the app free of the test toolkit dependency, which cannot be installed in a production cloud environment.
    local procedure AreEqual(Expected: Variant; Actual: Variant; Msg: Text)
    begin
        if not Equal(Expected, Actual) then
            Error(AreEqualErr, Expected, Actual, Msg);
    end;

    local procedure AreNotEqual(Expected: Variant; Actual: Variant; Msg: Text)
    begin
        if Equal(Expected, Actual) then
            Error(AreNotEqualErr, Expected, Actual, Msg);
    end;

    local procedure IsTrue(Condition: Boolean; Msg: Text)
    begin
        if not Condition then
            Error(IsTrueErr, Msg);
    end;

    local procedure IsFalse(Condition: Boolean; Msg: Text)
    begin
        if Condition then
            Error(IsFalseErr, Msg);
    end;

    local procedure Equal(Left: Variant; Right: Variant): Boolean
    var
        LeftDec: Decimal;
        RightDec: Decimal;
    begin
        if IsNumber(Left) and IsNumber(Right) then begin
            LeftDec := Left;
            RightDec := Right;
            exit(LeftDec = RightDec);
        end;
        exit(Format(Left, 0, 2) = Format(Right, 0, 2));
    end;

    local procedure IsNumber(Value: Variant): Boolean
    begin
        exit(Value.IsDecimal() or Value.IsInteger() or Value.IsBigInteger() or Value.IsChar());
    end;

    local procedure Hex(var TempBlob: Codeunit "Temp Blob") Result: Text
    var
        InS: InStream;
        B: Byte;
        Digits: Text;
    begin
        Digits := '0123456789ABCDEF';
        TempBlob.CreateInStream(InS);
        while not InS.EOS do begin
            InS.Read(B);
            if Result <> '' then
                Result += ' ';
            Result += Format(Digits[B div 16 + 1]) + Format(Digits[B mod 16 + 1]);
        end;
    end;
}
