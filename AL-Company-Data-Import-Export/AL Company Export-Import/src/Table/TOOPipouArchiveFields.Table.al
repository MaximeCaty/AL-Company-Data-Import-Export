table 51008 "TOO Pipou Archive Fields"
{
    DataClassification = SystemMetadata;
    DataPerCompany = false;
    DrillDownPageId = "TOO Pipou Archive Fields";
    LookupPageId = "TOO Pipou Archive Fields";

    fields
    {
        field(1; "Archive ID"; Guid) {
            ToolTip = 'Specifies the archive that contains the table to which this field belongs.', Comment = 'Spécifie l''archive qui contient la table à laquelle appartient ce champ.';
        }
        field(10; "Table ID"; Integer) {
            ToolTip = 'Specifies the number that the table had in the exported database.', Comment = 'Spécifie le numéro que la table avait dans la base de données exportée.';
        }
        field(30; "Field ID"; Integer) {
            ToolTip = 'Specifies the number that the field had in the exported table.', Comment = 'Spécifie le numéro que le champ avait dans la table exportée.';
        }
        field(40; "Field Name"; Text[150]) {
            ToolTip = 'Contains the name that the field had in the exported table.', Comment = 'Contient le nom que le champ avait dans la table exportée.';
        }
        field(45; "Field Caption"; Text[150]) {
            ToolTip = 'Contains the caption that the field had in the exported database.', Comment = 'Contient le libellé que le champ avait dans la base de données exportée.';
        }
        field(50; "Field Type"; Enum "TOO Fields Types") {
            ToolTip = 'Specifies the data type of the field in the exported table, which drives how its values are read back.', Comment = 'Spécifie le type de données du champ dans la table exportée, qui détermine la façon dont ses valeurs sont relues.';
        }
        field(55; "Field Type Name"; Text[30]) {
            ToolTip = 'Contains the name of the data type that the field had in the exported table.', Comment = 'Contient le nom du type de données que le champ avait dans la table exportée.';
        }
        field(60; "Max Length"; Integer) {
            ToolTip = 'Shows the maximum length that the field had in the exported table.', Comment = 'Affiche la longueur maximale que le champ avait dans la table exportée.';
        }
        field(70; "Part of Primary Key"; Boolean) {
            ToolTip = 'Indicates that the field belonged to the primary key of the exported table.', Comment = 'Indique que le champ faisait partie de la clé primaire de la table exportée.';
        }
        field(80; "Empty In Chunks List"; Text[150]) {
            ToolTip = 'Contains the list of chunks in which the column is empty; it is no longer used since the CARC format.', Comment = 'Contient la liste des blocs dans lesquels la colonne est vide ; il n''est plus utilisé depuis le format CARC.';
        } // ponytail: unused since CARC (an absent column is empty), dropped at the next schema-breaking deploy
        field(85; Kind; Option)
        {
            // CARC value kind (CARC.md §5) : drives the decoding. Ordinals = "TOO CARC Codec" kind codes.
            Caption = 'Kind', Comment = 'Type de valeur';
            ToolTip = 'Specifies how the values of the column are stored in the archive: bool, i32, i64, dec, date, time, datetime, guid, text, blob or ref.', Comment = 'Spécifie la façon dont les valeurs de la colonne sont stockées dans l''archive : bool, i32, i64, dec, date, time, datetime, guid, text, blob ou ref.';
            Editable = false;
            OptionMembers = " ",bool,i32,i64,dec,date,time,datetime,guid,text,blob,ref;
        }
        field(87; Masked; Boolean)
        {
            // Classified data exported empty on purpose : never present in a chunk
            Caption = 'Masked', Comment = 'Masqué';
            ToolTip = 'Indicates that the field is classified data exported empty on purpose, so it is never present in a chunk.', Comment = 'Indique que le champ est une donnée classifiée exportée vide volontairement, et qu''il n''apparaît donc dans aucun bloc.';
            Editable = false;
        }
        field(100; "Field DataClassification"; Integer) {
            ToolTip = 'Contains the data classification code that the field had in the exported database.', Comment = 'Contient le code de classification des données que le champ avait dans la base de données exportée.';
        }
        field(990; "Matched Table ID"; Integer)
        {
            ToolTip = 'Shows the number of the table of the current database that matches the archived table of this field.', Comment = 'Affiche le numéro de la table de la base actuelle qui correspond à la table archivée de ce champ.';
            CalcFormula = lookup("TOO Pipou Archive Tables"."Matched Table ID" where("Archive ID" = field("Archive ID"), "Table ID" = field("Table ID")));
            Editable = false;
            FieldClass = FlowField;
        }
        field(1000; "Matched Field ID"; Integer)
        {
            ToolTip = 'Specifies the field of the matched table of the current database that receives the values of this archived field.', Comment = 'Spécifie le champ de la table correspondante de la base actuelle qui reçoit les valeurs de ce champ archivé.';
            TableRelation = Field where(TableNo = field("Matched Table ID"));

            trigger OnValidate()
            var
                ArchTable: Record "TOO Pipou Archive Tables";
            begin
                ArchTable.Get(Rec."Archive ID", Rec."Table ID");
                ArchTable.UpdateMatchStatus();
            end;
        }
        field(1010; "Matched Field Name"; Text[150])
        {
            ToolTip = 'Shows the name of the matched field of the current database, looked up from the matched field number.', Comment = 'Affiche le nom du champ correspondant de la base actuelle, retrouvé à partir de son numéro.';
            CalcFormula = lookup(Field.FieldName where("No." = field("Matched Field ID"), TableNo = field("Table ID")));
            Editable = false;
            FieldClass = FlowField;
        }
        field(1100; "Use Dictionary"; Boolean)
        {
            Caption = 'Use Dictionary', Comment = 'Utilise un dictionnaire';
            ToolTip = 'Indicates that the column stores ordinals into a foreign key dictionary instead of the literal values.', Comment = 'Indique que la colonne stocke des numéros d''ordre d''un dictionnaire de clés étrangères au lieu des valeurs littérales.';
            Editable = false;
        }
        field(1110; "Dictionary File Name"; Text[70])
        {
            Caption = 'Dictionary', Comment = 'Dictionnaire';
            ToolTip = 'Contains the name of the foreign key dictionary that holds the values of this column.', Comment = 'Contient le nom du dictionnaire de clés étrangères qui contient les valeurs de cette colonne.';
            Editable = false;
        }
        field(1120; "Dict Index Size"; Integer)
        {
            // Bytes per encoded cell : 1 up to 253 parent rows, 4 above (native export engine only)
            Caption = 'Dictionary Index Size', Comment = 'Taille d''index du dictionnaire';
            ToolTip = 'Shows the number of bytes per encoded cell: 1 up to 253 parent rows, 4 above.', Comment = 'Affiche le nombre d''octets par cellule encodée : 1 jusqu''à 253 lignes parentes, 4 au-delà.';
            Editable = false;
        }
    }

    keys
    {
        key(Key1; "Archive ID", "Table ID", "Field ID")
        {
            Clustered = true;
        }
    }

    procedure SearchMatchingField(MatchedTableID: Integer)
    var
        Fields: Record Field;
    begin
        if Rec."Matched Table ID" = 0 then
            Rec.CalcFields("Matched Table ID");

        // Base Filter on Table No + Type
        Fields.SetRange(TableNo, MatchedTableID);
        Fields.SetRange("Type", Rec."Field Type");

        // 1. Same Name + Same ID
        Fields.SetRange("No.", Rec."Field ID");
        Fields.SetRange(FieldName, Rec."Field Name");
        if not Fields.IsEmpty then
            Rec."Matched Field ID" := Rec."Field ID"
        else begin
            // 2. Same ID only
            Fields.SetRange(FieldName);
            if Fields.FindFirst() then
                Rec."Matched Field ID" := Fields."No."
            else begin
                // 3. Same Name only
                Fields.SetRange("No.");
                Fields.SetRange(FieldName, Rec."Field Name");
                if Fields.FindFirst() then
                    Rec."Matched Field ID" := Fields."No."
                else begin
                    // 4. Same Caption + Only 1 match
                    Fields.SetRange(FieldName);
                    Fields.SetRange("Field Caption", Rec."Field Caption");
                    if Fields.FindFirst() then
                        if Fields.Count() = 1 then
                            Rec."Matched Field ID" := Fields."No."
                        else
                            Rec."Matched Field ID" := 0
                    else
                        Rec."Matched Field ID" := 0;
                end;
            end;
        end;
    end;
}