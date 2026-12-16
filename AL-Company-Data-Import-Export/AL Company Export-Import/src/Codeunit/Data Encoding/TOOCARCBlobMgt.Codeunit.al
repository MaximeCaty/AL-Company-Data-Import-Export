codeunit 51006 "TOO CARC Blob Mgt."
{
    // CARC blob (CARC.md §5) : uvarint length + the BLOB content as AL reads it (decompressed). Media and MediaSet
    // columns only hold their GUID : the payloads travel as rows of "Tenant Media" / "Tenant Media Set".
    // The writer is inlined in "TOO Pipou Export Data".WriteRow (column mode 18).

    /// <summary>Reads one value into the field. Written even when empty : the import reuses one record buffer.</summary>
    procedure ReadBlob(var InStr: InStream; var FieldRef: FieldRef)
    var
        TempBlob: Codeunit "Temp Blob";
        Length: Integer;
        OutStr: OutStream;
    begin
        Length := Codec.ReadUVarint(InStr);
        if Length > 0 then begin
            TempBlob.CreateOutStream(OutStr);
            CopyStream(OutStr, InStr, Length);
        end;
        TempBlob.ToFieldRef(FieldRef);
    end;

    /// <summary>Skips one value : a row outside the imported company.</summary>
    procedure SkipBlob(var InStr: InStream)
    var
        TempBlob: Codeunit "Temp Blob";
        Length: Integer;
        OutStr: OutStream;
    begin
        Length := Codec.ReadUVarint(InStr);
        if Length > 0 then begin
            TempBlob.CreateOutStream(OutStr);
            CopyStream(OutStr, InStr, Length);
        end;
    end;

    var
        Codec: Codeunit "TOO CARC Codec";
}
