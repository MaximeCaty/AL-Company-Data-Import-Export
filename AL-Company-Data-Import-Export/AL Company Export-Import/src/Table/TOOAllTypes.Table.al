// ponytail: unused since CARC (the export compares with the empty value of each kind), dropped at the next schema-breaking deploy
table 51016 "TOO All Types"
{
    DataClassification = ToBeClassified;
    TableType = Temporary;


    fields
    {
        field(1; PK; Code[10])
        {
            ToolTip = 'Contains the primary key of the test record, which holds one field of each data type for the company export and import checks.', Comment = 'Contient la clé primaire de l''enregistrement de test, qui porte un champ de chaque type de données pour les contrôles d''export et d''import de société.';
            DataClassification = SystemMetadata;
        }

        field(10; Text; Text[1])
        {
            ToolTip = 'Contains a Text test value, used to check that this data type survives the company export and import.', Comment = 'Contient une valeur de test de type Text, utilisée pour vérifier que ce type de données survit à l''export et à l''import de société.';
            DataClassification = SystemMetadata;
        }
        field(11; Code; Code[1])
        {
            ToolTip = 'Contains a Code test value, used to check that this data type survives the company export and import.', Comment = 'Contient une valeur de test de type Code, utilisée pour vérifier que ce type de données survit à l''export et à l''import de société.';
            DataClassification = SystemMetadata;
        }
        field(12; Date; Date)
        {
            ToolTip = 'Contains a Date test value, used to check that this data type survives the company export and import.', Comment = 'Contient une valeur de test de type Date, utilisée pour vérifier que ce type de données survit à l''export et à l''import de société.';
            DataClassification = SystemMetadata;
        }
        field(13; Time; Time)
        {
            ToolTip = 'Contains a Time test value, used to check that this data type survives the company export and import.', Comment = 'Contient une valeur de test de type Time, utilisée pour vérifier que ce type de données survit à l''export et à l''import de société.';
            DataClassification = SystemMetadata;
        }
        field(14; DateTime; DateTime)
        {
            ToolTip = 'Contains a DateTime test value, used to check that this data type survives the company export and import.', Comment = 'Contient une valeur de test de type DateTime, utilisée pour vérifier que ce type de données survit à l''export et à l''import de société.';
            DataClassification = SystemMetadata;
        }
        field(15; Integer; Integer)
        {
            ToolTip = 'Contains an Integer test value, used to check that this data type survives the company export and import.', Comment = 'Contient une valeur de test de type Integer, utilisée pour vérifier que ce type de données survit à l''export et à l''import de société.';
            DataClassification = SystemMetadata;
        }
        field(16; BigInteger; BigInteger)
        {
            ToolTip = 'Contains a BigInteger test value, used to check that this data type survives the company export and import.', Comment = 'Contient une valeur de test de type BigInteger, utilisée pour vérifier que ce type de données survit à l''export et à l''import de société.';
            DataClassification = SystemMetadata;
        }
        field(17; Decimal; Decimal)
        {
            ToolTip = 'Contains a Decimal test value, used to check that this data type survives the company export and import.', Comment = 'Contient une valeur de test de type Decimal, utilisée pour vérifier que ce type de données survit à l''export et à l''import de société.';
            DataClassification = SystemMetadata;
        }
        field(18; Duration; Duration)
        {
            ToolTip = 'Contains a Duration test value, used to check that this data type survives the company export and import.', Comment = 'Contient une valeur de test de type Duration, utilisée pour vérifier que ce type de données survit à l''export et à l''import de société.';
            DataClassification = SystemMetadata;
        }
        field(19; RecordID; RecordId)
        {
            ToolTip = 'Contains a RecordId test value, used to check that this data type survives the company export and import.', Comment = 'Contient une valeur de test de type RecordId, utilisée pour vérifier que ce type de données survit à l''export et à l''import de société.';
            DataClassification = SystemMetadata;
        }
        field(20; DateFormula; DateFormula)
        {
            ToolTip = 'Contains a DateFormula test value, used to check that this data type survives the company export and import.', Comment = 'Contient une valeur de test de type DateFormula, utilisée pour vérifier que ce type de données survit à l''export et à l''import de société.';
            DataClassification = SystemMetadata;
        }
        field(22; TableFilter; TableFilter)
        {
            ToolTip = 'Contains a TableFilter test value, used to check that this data type survives the company export and import.', Comment = 'Contient une valeur de test de type TableFilter, utilisée pour vérifier que ce type de données survit à l''export et à l''import de société.';
            DataClassification = SystemMetadata;
        }
    }

    keys
    {
        key(Key1; PK)
        {
            Clustered = true;
        }
    }
}