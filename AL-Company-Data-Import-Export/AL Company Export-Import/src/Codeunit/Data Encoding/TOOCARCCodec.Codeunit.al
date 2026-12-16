codeunit 51037 "TOO CARC Codec"
{
    // CARC primitives (CARC.md §4-5) shared by the AL export and import. The export hot loop inlines the varint
    // writers instead of calling them (one call per cell is ~450 ns) : the bytes must stay identical to these.
    // Text : every CARC text is UTF-8 + 0x00. Write(Text) / Read(Text) follow the stream's TextEncoding, so every
    // column stream is created with TextEncoding::UTF8 (the default MSDos code page loses characters).

    #region Kinds
    /// <summary>CARC kind code of an AL field type (CARC.md §5), 0 when the type is not exported (Binary...).</summary>
    procedure KindOf(FldType: FieldType): Integer
    begin
        case FldType of
            FieldType::Boolean:
                exit(KindBool());
            FieldType::Integer, FieldType::Option:
                exit(KindI32());
            FieldType::BigInteger, FieldType::Duration:
                exit(KindI64());
            FieldType::Decimal:
                exit(KindDec());
            FieldType::Date:
                exit(KindDate());
            FieldType::Time:
                exit(KindTime());
            FieldType::DateTime:
                exit(KindDateTime());
            FieldType::Guid, FieldType::Media, FieldType::MediaSet:
                exit(KindGuid());
            FieldType::Code, FieldType::Text, FieldType::DateFormula, FieldType::TableFilter:
                exit(KindText());
            FieldType::RecordId:
                exit(KindRef());
            FieldType::Blob:
                exit(KindBlob());
        end;
        exit(0);
    end;

    procedure KindOf(FldType: Enum "TOO Fields Types"): Integer
    begin
        case FldType of
            FldType::Boolean:
                exit(KindBool());
            FldType::Integer, FldType::Option:
                exit(KindI32());
            FldType::BigInteger, FldType::Duration:
                exit(KindI64());
            FldType::Decimal:
                exit(KindDec());
            FldType::Date:
                exit(KindDate());
            FldType::Time:
                exit(KindTime());
            FldType::DateTime:
                exit(KindDateTime());
            FldType::GUID, FldType::Media, FldType::MediaSet:
                exit(KindGuid());
            FldType::Code, FldType::Text, FldType::DateFormula, FldType::OemCode, FldType::OemText, FldType::TableFilter:
                exit(KindText());
            FldType::RecordID:
                exit(KindRef());
            FldType::BLOB:
                exit(KindBlob());
        end;
        exit(0);
    end;

    procedure KindName(Kind: Integer): Text
    begin
        case Kind of
            KindBool():
                exit('bool');
            KindI32():
                exit('i32');
            KindI64():
                exit('i64');
            KindDec():
                exit('dec');
            KindDate():
                exit('date');
            KindTime():
                exit('time');
            KindDateTime():
                exit('datetime');
            KindGuid():
                exit('guid');
            KindText():
                exit('text');
            KindBlob():
                exit('blob');
            KindRef():
                exit('ref');
        end;
        exit('');
    end;

    procedure KindFromName(Name: Text): Integer
    var
        K: Integer;
    begin
        for K := KindBool() to KindRef() do
            if KindName(K) = Name then
                exit(K);
        exit(0); // a kind this reader does not know : the fields using it are skipped (minor version, CARC.md §2)
    end;

    // Kind codes : the ordinals of the Option above and of "TOO Pipou Archive Fields".Kind
    procedure KindBool(): Integer
    begin
        exit(1);
    end;

    procedure KindI32(): Integer
    begin
        exit(2);
    end;

    procedure KindI64(): Integer
    begin
        exit(3);
    end;

    procedure KindDec(): Integer
    begin
        exit(4);
    end;

    procedure KindDate(): Integer
    begin
        exit(5);
    end;

    procedure KindTime(): Integer
    begin
        exit(6);
    end;

    procedure KindDateTime(): Integer
    begin
        exit(7);
    end;

    procedure KindGuid(): Integer
    begin
        exit(8);
    end;

    procedure KindText(): Integer
    begin
        exit(9);
    end;

    procedure KindBlob(): Integer
    begin
        exit(10);
    end;

    procedure KindRef(): Integer
    begin
        exit(11);
    end;

    /// <summary>
    /// Language of the TableFilter text (kind text) : Format / Evaluate use the field captions of the session language,
    /// so export and import both switch to en-US around them.
    /// </summary>
    procedure TableFilterLanguage(): Integer
    begin
        exit(1033);
    end;
    #endregion

    #region Codecs
    // Codec codes (CARC.md §6) : 0 = unknown to this reader
    procedure CodecPlain(): Integer
    begin
        exit(1);
    end;

    procedure CodecVarint(): Integer
    begin
        exit(2);
    end;

    procedure CodecDelta(): Integer
    begin
        exit(3);
    end;

    procedure CodecPlanes(): Integer
    begin
        exit(4);
    end;

    procedure CodecFront(): Integer
    begin
        exit(5);
    end;

    procedure CodecDict(): Integer
    begin
        exit(6);
    end;

    procedure CodecGlobal(): Integer
    begin
        exit(7);
    end;

    procedure CodecTableDict(): Integer
    begin
        exit(8);
    end;

    procedure CodecName(Codec: Integer): Text
    begin
        case Codec of
            CodecPlain():
                exit('plain');
            CodecVarint():
                exit('varint');
            CodecDelta():
                exit('delta');
            CodecPlanes():
                exit('planes');
            CodecFront():
                exit('front');
            CodecDict():
                exit('dict');
            CodecGlobal():
                exit('global');
            CodecTableDict():
                exit('tabledict');
        end;
        exit('');
    end;

    procedure CodecFromName(Name: Text): Integer
    var
        C: Integer;
    begin
        for C := CodecPlain() to CodecTableDict() do
            if CodecName(C) = Name then
                exit(C);
        exit(0);
    end;
    #endregion

    #region Varints
    /// <summary>uvarint : LEB128, 7 bits per byte, low group first. Value must be >= 0.</summary>
    procedure WriteUVarint(var OutS: OutStream; Value: BigInteger)
    var
        B: Byte;
    begin
        while Value >= 128 do begin
            B := Value mod 128 + 128;
            OutS.Write(B);
            Value := Value div 128;
        end;
        B := Value;
        OutS.Write(B);
    end;

    /// <summary>svarint : zigzag LEB128, written sign-split so that -(v + 1) never overflows a BigInteger.</summary>
    procedure WriteSVarint(var OutS: OutStream; Value: BigInteger)
    var
        B: Byte;
    begin
        if Value < 0 then begin
            Value := -(Value + 1);
            B := (Value mod 64) * 2 + 1;
        end else
            B := (Value mod 64) * 2;
        Value := Value div 64;
        while Value > 0 do begin
            B += 128; // continuation bit
            OutS.Write(B);
            B := Value mod 128;
            Value := Value div 128;
        end;
        OutS.Write(B);
    end;

    procedure ReadUVarint(var InS: InStream) Value: BigInteger
    var
        B: Byte;
        Mul: BigInteger;
    begin
        InS.Read(B);
        Value := B mod 128;
        Mul := 128;
        while B >= 128 do begin
            InS.Read(B);
            Value += (B mod 128) * Mul;
            if B >= 128 then
                Mul *= 128;
        end;
    end;

    procedure ReadSVarint(var InS: InStream) Value: BigInteger
    var
        B: Byte;
        Mul: BigInteger;
        Neg: Boolean;
    begin
        InS.Read(B);
        Neg := B mod 2 = 1;
        Value := (B mod 128) div 2;
        Mul := 64;
        while B >= 128 do begin
            InS.Read(B);
            Value += (B mod 128) * Mul;
            if B >= 128 then
                Mul *= 128;
        end;
        if Neg then
            Value := -Value - 1;
    end;

    /// <summary>i64 little endian, assembled by hand : BC's own Write(BigInteger) layout is not part of the format.</summary>
    procedure ReadI64(var InS: InStream) Value: BigInteger
    var
        B: Byte;
        I: Integer;
        Mul: BigInteger;
    begin
        Mul := 1;
        for I := 1 to 7 do begin
            InS.Read(B);
            Value += B * Mul;
            Mul *= 256;
        end;
        InS.Read(B);
        if B >= 128 then
            Value += (B - 256) * Mul
        else
            Value += B * Mul;
    end;
    #endregion

    #region Decimal
    /// <summary>dec : scale byte + svarint mantissa (CARC.md §5), trailing zeros stripped.</summary>
    procedure WriteDecimal(var OutS: OutStream; Value: Decimal)
    var
        Scale: Byte;
        Mantissa: BigInteger;
        X: Decimal;
    begin
        if Value = 0 then begin
            Scale := 0;
            OutS.Write(Scale);
            OutS.Write(Scale);
            exit;
        end;
        // Smallest scale making the value integral : an AL decimal never holds more than 28 decimals, and
        // multiplying a value short of its own scale never leaves the 96-bit mantissa.
        X := Value;
        while (Scale < 28) and (Round(X, 1) <> X) do begin
            X := X * 10;
            Scale += 1;
        end;
        OutS.Write(Scale);
        if (X < 4000000000000000000.0) and (X > -4000000000000000000.0) then begin
            Mantissa := X;
            WriteSVarint(OutS, Mantissa);
        end else
            WriteWideSVarint(OutS, X);
    end;

    /// <summary>svarint of a mantissa beyond 62 bits (up to 96) : same bytes as WriteSVarint, decimal arithmetic.</summary>
    local procedure WriteWideSVarint(var OutS: OutStream; Value: Decimal)
    var
        B: Byte;
        Rest: Decimal;
        Neg: Boolean;
    begin
        Neg := Value < 0;
        if Neg then
            Value := -(Value + 1);
        DivMod(Value, 64, Value, Rest);
        B := Rest * 2;
        if Neg then
            B += 1;
        while Value > 0 do begin
            B += 128;
            OutS.Write(B);
            DivMod(Value, 128, Value, Rest);
            B := Rest;
        end;
        OutS.Write(B);
    end;

    /// <summary>
    /// Integer division of a non negative decimal. The quotient of a 96-bit value is rounded at 28 digits and may be
    /// one too high, where Q * Divisor would overflow : start one below, then correct upwards.
    /// </summary>
    local procedure DivMod(Value: Decimal; Divisor: Integer; var Quotient: Decimal; var Rest: Decimal)
    var
        Q: Decimal;
    begin
        Q := Round(Value / Divisor, 1, '<');
        if Q > 0 then
            Q -= 1;
        Rest := Value - Q * Divisor;
        while Rest >= Divisor do begin
            Q += 1;
            Rest -= Divisor;
        end;
        Quotient := Q;
    end;

    procedure ReadDecimal(var InS: InStream) Value: Decimal
    var
        B: Byte;
        Scale: Byte;
        Neg: Boolean;
        Mul: Decimal;
        Count: Integer;
        Mantissa: BigInteger;
        MulBig: BigInteger;
    begin
        InS.Read(Scale);
        InS.Read(B);
        Neg := B mod 2 = 1;
        Mantissa := (B mod 128) div 2;
        MulBig := 64;
        Count := 0;
        // BigInteger while the mantissa fits (8 bytes = 55 bits), decimal beyond : amounts take the fast path
        while (B >= 128) and (Count < 7) do begin
            InS.Read(B);
            Mantissa += (B mod 128) * MulBig;
            MulBig *= 128;
            Count += 1;
        end;
        Value := Mantissa;
        if B >= 128 then begin
            // Beyond 55 bits : decimal arithmetic, the multiplier only grows while bytes follow (2^97 would overflow)
            Mul := MulBig;
            repeat
                InS.Read(B);
                Value += (B mod 128) * Mul;
                if B >= 128 then
                    Mul *= 128;
            until B < 128;
        end;
        if Neg then
            Value := -Value - 1;
        if Scale > 0 then begin
            if Scale > 28 then
                Error(ScaleErr, Scale);
            if not P10Ready then
                InitP10();
            Value := Value / P10[Scale + 1];
        end;
    end;

    /// <summary>P10[S + 1] = 10^S, exact (Power goes through floating point).</summary>
    local procedure InitP10()
    var
        I: Integer;
    begin
        P10[1] := 1;
        for I := 2 to ArrayLen(P10) do
            P10[I] := P10[I - 1] * 10;
        P10Ready := true;
    end;
    #endregion

    #region Text
    /// <summary>utf8z on a UTF-8 stream : the value, then 0x00.</summary>
    procedure WriteText(var OutS: OutStream; Value: Text)
    begin
        OutS.Write(Value);
    end;

    /// <summary>Front coding (CARC.md §4) : UTF-8 bytes shared with Prev, cut on a character boundary, then the rest.</summary>
    procedure WriteFront(var OutS: OutStream; Value: Text; var Prev: Text)
    var
        K: Integer;
        Max: Integer;
    begin
        Max := StrLen(Value);
        if StrLen(Prev) < Max then
            Max := StrLen(Prev);
        K := 0;
        while (K < Max) and (Value[K + 1] = Prev[K + 1]) do
            K += 1;
        // At most 127 shared bytes : the count stays one varint byte < 128, which the import reads through a UTF-8
        // stream (Read(Byte) decodes a character there, a lone byte >= 128 is invalid). Long shared keys are rare.
        while Utf8Length(Value, K) > 127 do
            K -= 1;
        // Never split a surrogate pair : the shared part must be whole characters
        if K > 0 then
            if (Value[K] >= 55296) and (Value[K] <= 56319) then
                K -= 1;
        WriteUVarint(OutS, Utf8Length(Value, K));
        OutS.Write(CopyStr(Value, K + 1));
        Prev := Value;
    end;

    procedure ReadFront(var InS: InStream; var Prev: Text) Value: Text
    var
        Bytes: Integer;
        Chars: Integer;
        Suffix: Text;
    begin
        Bytes := ReadUVarint(InS);
        Chars := CharsForUtf8Bytes(Prev, Bytes);
        InS.Read(Suffix);
        Value := CopyStr(Prev, 1, Chars) + Suffix;
        Prev := Value;
    end;

    /// <summary>UTF-8 byte length of the first Chars characters (UTF-16 units) of Value.</summary>
    procedure Utf8Length(Value: Text; Chars: Integer) Bytes: Integer
    var
        C: Integer;
        I: Integer;
    begin
        for I := 1 to Chars do begin
            C := Value[I];
            case true of
                C < 128:
                    Bytes += 1;
                C < 2048:
                    Bytes += 2;
                (C >= 55296) and (C <= 57343):
                    Bytes += 2; // half of a 4-byte surrogate pair
                else
                    Bytes += 3;
            end;
        end;
    end;

    local procedure CharsForUtf8Bytes(Value: Text; Bytes: Integer) Chars: Integer
    var
        Len: Integer;
        Done: Integer;
        C: Integer;
        NotOnBoundaryErr: Label 'CARC front coding : %1 shared bytes do not end on a character boundary of "%2".', Comment = 'Codage front CARC : %1 octets partagés ne tombent pas sur une limite de caractère de "%2".';
    begin
        Len := StrLen(Value);
        Done := 0;
        while (Done < Bytes) and (Chars < Len) do begin
            Chars += 1;
            C := Value[Chars];
            case true of
                C < 128:
                    Done += 1;
                C < 2048:
                    Done += 2;
                (C >= 55296) and (C <= 57343):
                    Done += 2;
                else
                    Done += 3;
            end;
        end;
        if Done <> Bytes then
            Error(NotOnBoundaryErr, Bytes, Value);
    end;
    #endregion

    #region Date and time
    /// <summary>date p = days since 1753-01-01 &lt;&lt; 1 | closing, 0 = 0D.</summary>
    procedure DateToP(Value: Date): Integer
    begin
        if Value = 0D then
            exit(0);
        if Value <> NormalDate(Value) then
            exit((NormalDate(Value) - 17530101D) * 2 + 1);
        exit((Value - 17530101D) * 2);
    end;

    procedure PToDate(P: Integer): Date
    begin
        if P <= 0 then
            exit(0D);
        if P mod 2 = 1 then
            exit(ClosingDate(17530101D + (P div 2)));
        exit(17530101D + (P div 2));
    end;

    /// <summary>time p = ms since midnight + 1, 0 = 0T.</summary>
    procedure TimeToP(Value: Time): Integer
    begin
        if Value = 0T then
            exit(0);
        exit(Value - 000000T + 1);
    end;

    procedure PToTime(P: Integer): Time
    begin
        if P <= 0 then
            exit(0T);
        exit(000000T + (P - 1));
    end;

    /// <summary>datetime v = ms since 1753-01-01T00:00:00Z, 0 = 0DT. The base is taken one day later : 1753-01-01 is 0DT itself.</summary>
    procedure DateTimeToV(Value: DateTime): BigInteger
    begin
        if Value = 0DT then
            exit(0);
        exit((Value - BaseDateTime()) + 86400000);
    end;

    procedure VToDateTime(V: BigInteger): DateTime
    begin
        if V = 0 then
            exit(0DT);
        exit(BaseDateTime() + (V - 86400000));
    end;

    local procedure BaseDateTime(): DateTime
    begin
        if BaseDT = 0DT then
            Evaluate(BaseDT, '1753-01-02T00:00:00Z', 9);
        exit(BaseDT);
    end;
    #endregion

    #region Record references
    // CARC ref (CARC.md §5) holds a RecordID in the binary form BC stores in its SQL varbinary column, so the native
    // import copies it as is. Layout from Microsoft.Dynamics.Nav.Runtime.NavRecordID :
    //   [4 bytes]  table no, little-endian int32
    //   repeated per primary key field :
    //     [2 bytes]  NavType code, unsigned little-endian (FieldTypeToNavType)
    //     [n bytes]  the field value as OutStream.Write writes it on a default stream (nested RecordID : same layout)
    //   [2 bytes]  terminator 00 00
    // BC's empty RecordID is table 0 + terminator (6 zero bytes) : CARC stores it as an empty value (length 0).

    /// <summary>uvarint length + the RecordID of <paramref name="FldRef"/> in BC binary form. False when empty.</summary>
    procedure WriteRef(var OutS: OutStream; var FldRef: FieldRef): Boolean
    var
        TempBlob: Codeunit "Temp Blob";
        BinOut: OutStream;
        BinIn: InStream;
    begin
        // Built aside : a reference to a table that is not installed throws half way, nothing partial reaches the column
        TempBlob.CreateOutStream(BinOut);
        if not TryRecordIdToBinary(FldRef, BinOut) then begin
            WriteUVarint(OutS, 0);
            exit(false);
        end;
        if TempBlob.Length() <= 6 then begin // empty RecordID
            WriteUVarint(OutS, 0);
            exit(false);
        end;
        WriteUVarint(OutS, TempBlob.Length());
        TempBlob.CreateInStream(BinIn);
        CopyStream(OutS, BinIn);
        exit(true);
    end;

    /// <summary>Reads one ref value into a RecordID field. A reference the destination cannot resolve is left empty.</summary>
    procedure ReadRef(var InS: InStream; var FldRef: FieldRef)
    var
        TempBlob: Codeunit "Temp Blob";
        RecID: RecordId;
        BinIn: InStream;
        BinOut: OutStream;
        Length: Integer;
    begin
        Length := ReadUVarint(InS);
        if Length > 0 then begin
            TempBlob.CreateOutStream(BinOut);
            CopyStream(BinOut, InS, Length);
            TempBlob.CreateInStream(BinIn);
            if not TryBinaryToRecordId(BinIn, RecID) then
                Clear(RecID);
        end;
        FldRef.Value := RecID;
    end;

    /// <summary>Skips one ref value : a row outside the imported company, or an unmapped column.</summary>
    procedure SkipRef(var InS: InStream)
    var
        TempBlob: Codeunit "Temp Blob";
        BinOut: OutStream;
        Length: Integer;
    begin
        Length := ReadUVarint(InS);
        if Length > 0 then begin
            TempBlob.CreateOutStream(BinOut);
            CopyStream(BinOut, InS, Length);
        end;
    end;

    [TryFunction]
    local procedure TryRecordIdToBinary(var FldRef: FieldRef; var OutStr: OutStream)
    var
        RecID: RecordId;
    begin
        RecID := FldRef.Value;
        RecordIdToBinary(RecID, OutStr);
    end;

    local procedure RecordIdToBinary(RecID: RecordId; var OutStr: OutStream)
    var
        EmptyRecID: RecordId;
        NestedRecID: RecordId;
        RecRef: RecordRef;
        PK: KeyRef;
        I: Integer;
        TableNo: Integer;
        ZeroByte: Byte;
    begin
        if RecID = EmptyRecID then begin
            TableNo := 0;
            ZeroByte := 0;
            OutStr.Write(TableNo);
            OutStr.Write(ZeroByte);
            OutStr.Write(ZeroByte);
            exit;
        end;
        TableNo := RecID.TableNo;
        OutStr.Write(TableNo);
        RecRef := RecID.GetRecord(); // key values only, no read
        PK := RecRef.KeyIndex(1);
        for I := 1 to PK.FieldCount do begin
            WriteUInt16LE(OutStr, FieldTypeToNavType(PK.FieldIndex(I).Type));
            if PK.FieldIndex(I).Type = FieldType::RecordId then begin
                NestedRecID := PK.FieldIndex(I).Value;
                RecordIdToBinary(NestedRecID, OutStr);
            end else
                OutStr.Write(PK.FieldIndex(I).Value);
        end;
        OutStr.Write(ZeroByte);
        OutStr.Write(ZeroByte);
    end;

    [TryFunction]
    local procedure TryBinaryToRecordId(var InS: InStream; var RecID: RecordId)
    begin
        BinaryToRecordId(InS, RecID);
    end;

    /// <summary>Inverse of RecordIdToBinary : the key values are read with the type of each primary key field.</summary>
    local procedure BinaryToRecordId(var InS: InStream; var RecID: RecordId)
    var
        DFValue: DateFormula;
        NestedRecID: RecordId;
        RecRef: RecordRef;
        FldRef: FieldRef;
        PK: KeyRef;
        B: Byte;
        BoolValue: Boolean;
        IntValue: Integer;
        BigValue: BigInteger;
        DecValue: Decimal;
        DateValue: Date;
        TimeValue: Time;
        DTValue: DateTime;
        DurValue: Duration;
        GuidValue: Guid;
        TextValue: Text;
        I: Integer;
        TableNo: Integer;
    begin
        Clear(RecID);
        InS.Read(TableNo);
        if TableNo = 0 then
            exit;
        RecRef.Open(TableNo);
        PK := RecRef.KeyIndex(1);
        for I := 1 to PK.FieldCount do begin
            FldRef := PK.FieldIndex(I);
            InS.Read(B); // NavType code, 2 bytes : the field type of the destination drives the read
            InS.Read(B);
            case FldRef.Type of
                FieldType::Integer, FieldType::Option:
                    begin
                        InS.Read(IntValue);
                        FldRef.Value := IntValue;
                    end;
                FieldType::BigInteger:
                    begin
                        InS.Read(BigValue);
                        FldRef.Value := BigValue;
                    end;
                FieldType::Duration:
                    begin
                        InS.Read(DurValue);
                        FldRef.Value := DurValue;
                    end;
                FieldType::Decimal:
                    begin
                        InS.Read(DecValue);
                        FldRef.Value := DecValue;
                    end;
                FieldType::Boolean:
                    begin
                        InS.Read(BoolValue);
                        FldRef.Value := BoolValue;
                    end;
                FieldType::Date:
                    begin
                        InS.Read(DateValue);
                        FldRef.Value := DateValue;
                    end;
                FieldType::Time:
                    begin
                        InS.Read(TimeValue);
                        FldRef.Value := TimeValue;
                    end;
                FieldType::DateTime:
                    begin
                        InS.Read(DTValue);
                        FldRef.Value := DTValue;
                    end;
                FieldType::Guid:
                    begin
                        InS.Read(GuidValue);
                        FldRef.Value := GuidValue;
                    end;
                FieldType::DateFormula:
                    begin
                        InS.Read(DFValue);
                        FldRef.Value := DFValue;
                    end;
                FieldType::RecordId:
                    begin
                        BinaryToRecordId(InS, NestedRecID);
                        FldRef.Value := NestedRecID;
                    end;
                else begin // Code, Text
                    InS.Read(TextValue);
                    FldRef.Value := TextValue;
                end;
            end;
        end;
        InS.Read(B); // terminator
        InS.Read(B);
        RecID := RecRef.RecordId;
    end;

    /// <summary>NavType code of a field type (Microsoft.Dynamics.Nav.Types.NavType, NCL type + 1).</summary>
    local procedure FieldTypeToNavType(FldType: FieldType): Integer
    var
        UnsupportedErr: Label 'Field type %1 cannot be part of a RecordID key.', Comment = 'Le type de champ %1 ne peut pas faire partie de la clé d''un RecordID.';
    begin
        case FldType of
            FieldType::Integer:
                exit(34560);
            FieldType::Boolean:
                exit(34048);
            FieldType::Code:
                exit(31490);
            FieldType::Text:
                exit(31489);
            FieldType::Date:
                exit(11776);
            FieldType::Time:
                exit(11777);
            FieldType::Decimal:
                exit(12800);
            FieldType::Option:
                exit(35584);
            FieldType::DateFormula:
                exit(11798);
            FieldType::Guid:
                exit(37120);
            FieldType::BigInteger:
                exit(36096);
            FieldType::Duration:
                exit(36864);
            FieldType::DateTime:
                exit(37376);
            FieldType::Media:
                exit(26208);
            FieldType::MediaSet:
                exit(26209);
            FieldType::Blob:
                exit(33794);
            FieldType::RecordId:
                exit(4989);
            FieldType::TableFilter:
                exit(4913);
        end;
        Error(UnsupportedErr, FldType);
    end;

    local procedure WriteUInt16LE(var OutStr: OutStream; Value: Integer)
    var
        Lo: Byte;
        Hi: Byte;
    begin
        Lo := Value mod 256;
        Hi := (Value div 256) mod 256;
        OutStr.Write(Lo);
        OutStr.Write(Hi);
    end;
    #endregion

    #region Dictionary entries
    /// <summary>Archive dictionary content, text (CARC.md §7) : uvarint count, front-coded entries.</summary>
    procedure WriteTextDict(var OutS: OutStream; Values: List of [Text])
    var
        Prev: Text;
        Value: Text;
    begin
        WriteUVarint(OutS, Values.Count());
        foreach Value in Values do
            WriteFront(OutS, Value, Prev);
    end;

    /// <summary>InS must carry no text encoding : the entries are decoded from their UTF-8 bytes here.</summary>
    procedure ReadTextDict(var InS: InStream; var Values: List of [Text])
    var
        Count: Integer;
        I: Integer;
        Prev: Text;
    begin
        // Empty blob (dictionary not built yet, or built with 0 entry) : Read(Byte) on an empty stream throws
        // "invalid data in the stream, cannot read text"
        if InS.EOS() then
            exit;
        Count := ReadUVarint(InS);
        for I := 1 to Count do begin
            Prev := CopyStr(Prev, 1, CharsForUtf8Bytes(Prev, ReadUVarint(InS))) + ReadUtf8Z(InS);
            Values.Add(Prev);
        end;
    end;

    /// <summary>0x00 terminated UTF-8 text from a raw (no encoding) stream.</summary>
    procedure ReadUtf8Z(var InS: InStream): Text
    var
        TB: TextBuilder;
        B: Byte;
        Ch: Char;
        C: Integer;
        K: Integer;
        Need: Integer;
    begin
        // ponytail: one AL statement block per byte, fine for dictionaries (a few KB), too slow for column data
        InS.Read(B);
        while B <> 0 do begin
            case true of
                B < 128:
                    begin
                        C := B;
                        Need := 0;
                    end;
                B >= 240:
                    begin
                        C := B mod 8;
                        Need := 3;
                    end;
                B >= 224:
                    begin
                        C := B mod 16;
                        Need := 2;
                    end;
                else begin
                    C := B mod 32;
                    Need := 1;
                end;
            end;
            for K := 1 to Need do begin
                InS.Read(B);
                C := C * 64 + B mod 64;
            end;
            if C >= 65536 then begin
                // outside the BMP : surrogate pair
                C -= 65536;
                Ch := 55296 + C div 1024;
                TB.Append(Ch);
                C := 56320 + C mod 1024;
            end;
            Ch := C;
            TB.Append(Ch);
            InS.Read(B);
        end;
        exit(TB.ToText());
    end;

    /// <summary>Archive dictionary content, i32 : uvarint count, delta svarint values.</summary>
    procedure WriteIntDict(var OutS: OutStream; Values: List of [Integer])
    var
        Prev: BigInteger;
        Value: Integer;
    begin
        WriteUVarint(OutS, Values.Count());
        Prev := 0;
        foreach Value in Values do begin
            WriteSVarint(OutS, Value - Prev);
            Prev := Value;
        end;
    end;

    procedure ReadIntDict(var InS: InStream; var Values: List of [Integer])
    var
        Count: Integer;
        I: Integer;
        Prev: BigInteger;
    begin
        if InS.EOS() then
            exit; // empty blob, see ReadTextDict
        Count := ReadUVarint(InS);
        for I := 1 to Count do begin
            Prev += ReadSVarint(InS);
            Values.Add(Prev);
        end;
    end;
    #endregion

    var
        BaseDT: DateTime;
        P10: array[29] of Decimal;
        P10Ready: Boolean;
        ScaleErr: Label 'CARC decimal scale %1 above 28.', Comment = 'Échelle décimale CARC %1 supérieure à 28.';
}
