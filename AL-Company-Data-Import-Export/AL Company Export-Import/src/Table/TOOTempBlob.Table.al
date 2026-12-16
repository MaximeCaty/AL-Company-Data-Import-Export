/*
    Used to export RecRef blobs faster than converting fieldref to a "temp blob" codeunit
*/
table 51014 "TOO Temp Blob"
{
    Access = Internal;
    DataClassification = SystemMetadata;
    TableType = Temporary;

    fields
    {
        field(1; "Primary Key"; Integer) {
            ToolTip = 'Specifies the number that identifies this temporary record.', Comment = 'Spécifie le numéro qui identifie cet enregistrement temporaire.';
        }
        field(2; "Blob"; Blob) {
            ToolTip = 'Contains the binary data held temporarily in this record.', Comment = 'Contient les données binaires conservées temporairement dans cet enregistrement.';
        }
    }
    keys
    {
        key(Key1; "Primary Key")
        {
            Clustered = true;
        }
    }
}

