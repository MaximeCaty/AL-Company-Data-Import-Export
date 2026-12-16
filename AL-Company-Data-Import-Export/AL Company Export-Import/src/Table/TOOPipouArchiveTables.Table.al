table 51007 "TOO Pipou Archive Tables"
{
    DataClassification = SystemMetadata;
    DataPerCompany = false;
    DrillDownPageId = "TOO Pipou Archive Tables";
    LookupPageId = "TOO Pipou Archive Tables";

    fields
    {
        field(1; "Archive ID"; Guid) {
            ToolTip = 'Specifies the unique identifier of the archive this table belongs to.', Comment = 'Spécifie l''identifiant unique de l''archive à laquelle appartient cette table.';
        }
        field(10; "Table ID"; Integer) {
            ToolTip = 'Specifies the ID of the table in the source system from which the data was exported.', Comment = 'Spécifie le N° de la table dans le système source à partir duquel les données ont été exportées.';
        }
        field(20; "Table Name"; Text[150]) {
            ToolTip = 'Contains the name of the table in the source system from which the data was exported.', Comment = 'Contient le nom de la table dans le système source à partir duquel les données ont été exportées.';
        }
        field(25; "Table Caption"; Text[150]) {
            ToolTip = 'Contains the caption of the table as it was displayed in the source system when the archive was exported.', Comment = 'Contient le libellé de la table tel qu''il était affiché dans le système source lors de l''export de l''archive.';
        }
        field(30; DataPerCompany; Boolean)
        {
            ToolTip = 'Indicates whether the archived table holds data separately for each company or is shared by all companies.', Comment = 'Indique si la table archivée contient des données distinctes pour chaque société ou si elle est partagée par toutes les sociétés.';
            Editable = false;
        }
        field(40; "No. of Records"; Integer) {
            ToolTip = 'Shows the number of records of this table contained in the archive.', Comment = 'Affiche le nombre d''enregistrements de cette table contenus dans l''archive.';
        }
        field(90; "Table DataClassification"; Integer) {
            ToolTip = 'Contains the data classification code of the table in the source system, used to handle classified data.', Comment = 'Contient le code de classification des données de la table dans le système source, utilisé pour traiter les données classifiées.';
        }
        field(100; "No. Fields"; Integer)
        {
            ToolTip = 'Shows the number of fields of this table described in the archive.', Comment = 'Affiche le nombre de champs de cette table décrits dans l''archive.';
            CalcFormula = count("TOO Pipou Archive Fields" where("Archive ID" = field("Archive ID"), "Table ID" = field("Table ID")));
            Editable = false;
            FieldClass = FlowField;
        }
        field(900; "Select For Import"; Boolean) {
            ToolTip = 'Specifies that this table is imported when the archive import is run.', Comment = 'Spécifie que cette table est importée lors du lancement de l''import de l''archive.';
        }
        field(910; "Import Completed"; Boolean)
        {
            ToolTip = 'Indicates that all data files of this table have been imported.', Comment = 'Indique que tous les fichiers de données de cette table ont été importés.';
            CalcFormula = - exist("TOO Pipou Archive Files" where("Archive ID" = field("Archive ID"), "Table ID" = field("Table ID"), Imported = const(false)));
            Editable = false;
            FieldClass = FlowField;
        }
        field(1000; "Matched Table ID"; Integer)
        {
            ToolTip = 'Specifies the ID of the table in this database that receives the archived data; fields are matched again when it changes.', Comment = 'Spécifie le N° de la table de cette base qui reçoit les données archivées ; les champs sont à nouveau mis en correspondance lorsqu''il change.';
            TableRelation = "Table Metadata";

            trigger OnValidate()
            var
                ArchFields: Record "TOO Pipou Archive Fields";
            begin
                // Match field
                if xRec."Matched Table ID" <> Rec."Matched Table ID" then begin
                    ArchFields.SetRange("Archive ID", Rec."Archive ID");
                    ArchFields.SetRange("Table ID", Rec."Table ID");
                    ArchFields.FindSet();
                    repeat
                        ArchFields.SearchMatchingField(Rec."Matched Table ID"); // sets the matched field of ArchFields
#pragma warning disable AA0214 // false positive : SearchMatchingField modifies the record
                        ArchFields.Modify();
#pragma warning restore AA0214
                    until ArchFields.Next() = 0;
                end;
                UpdateMatchStatus();
            end;
        }
        field(1010; "Matched Table Name"; Text[150])
        {
            ToolTip = 'Shows the name of the destination table that receives the archived data.', Comment = 'Affiche le nom de la table de destination qui reçoit les données archivées.';
            CalcFormula = lookup("Table Metadata".Name where(ID = field("Matched Table ID")));
            Editable = false;
            FieldClass = FlowField;
        }
        field(1020; "Match Status"; Enum "TOO Table Match Status")
        {
            ToolTip = 'Indicates how well the archived table matches the destination table: Full, Partial when some fields are missing, or Missing when no table matches.', Comment = 'Indique la correspondance entre la table archivée et la table de destination : Complet, Partiel si des champs manquent, ou Manquant si aucune table ne correspond.';
            Editable = false;
        }
        field(1030; "PreImport Truncated"; Boolean)
        {
            ToolTip = 'Indicates that the destination table was emptied before the import started.', Comment = 'Indique que la table de destination a été vidée avant le début de l''import.';
            Editable = false;
        }
        field(1040; "Indexes Disabled"; Boolean)
        {
            Caption = 'Indexes Disabled', Comment = 'Index désactivés';
            ToolTip = 'Indicates whether the indexes of the destination table are currently disabled for the import.', Comment = 'Indique si les index de la table de destination sont actuellement désactivés pour l''import.';
            Editable = false;
        }
        field(1050; "Disabled Indexes Count"; Integer)
        {
            Caption = 'Disabled Indexes', Comment = 'Index désactivés';
            ToolTip = 'Shows how many indexes of the destination table were disabled to speed up the import.', Comment = 'Affiche le nombre d''index de la table de destination qui ont été désactivés pour accélérer l''import.';
            Editable = false;
        }
        field(1100; "Is Dictionary Source"; Boolean)
        {
            Caption = 'Dictionary Source', Comment = 'Source de dictionnaire';
            ToolTip = 'Indicates that the values of this table feed a dictionary used to compress other tables of the archive.', Comment = 'Indique que les valeurs de cette table alimentent un dictionnaire utilisé pour compresser d''autres tables de l''archive.';
            Editable = false;
        }
        field(1110; "Dictionary Entry Count"; Integer)
        {
            Caption = 'Dictionary Entries', Comment = 'Entrées du dictionnaire';
            ToolTip = 'Shows the number of values stored in the dictionary built from this table during the archive export.', Comment = 'Affiche le nombre de valeurs enregistrées dans le dictionnaire construit à partir de cette table lors de l''export de l''archive.';
            Editable = false;
        }
        field(1120; "Export Order"; Integer)
        {
            Caption = 'Export Order', Comment = 'Ordre d''export';
            ToolTip = 'Shows the position of this table in the export sequence, which ensures that dictionary source tables are exported first.', Comment = 'Affiche la position de cette table dans la séquence d''export, qui garantit que les tables sources de dictionnaire sont exportées en premier.';
            Editable = false;
        }
        field(2000; "Affected Thread"; Integer) {
            ToolTip = 'Specifies the number of the import or export thread that processes this table, assigned when the work is spread across threads.', Comment = 'Spécifie le numéro du thread d''import ou d''export qui traite cette table, attribué lors de la répartition du travail entre les threads.';
        }
        field(2010; "Thread Weight"; Integer)
        {
            Caption = 'Thread Weight', Comment = 'Poids pour les threads';
            ToolTip = 'Shows the estimated workload of this table, used to balance the tables between threads.', Comment = 'Affiche la charge de travail estimée de cette table, utilisée pour équilibrer les tables entre les threads.';
            Editable = false;
        }
        field(3000; "Rem. Rec. To Import"; Integer)
        {
            ToolTip = 'Shows the number of records of this table that are still to be imported, from the files not yet imported.', Comment = 'Affiche le nombre d''enregistrements de cette table restant à importer, d''après les fichiers pas encore importés.';
            CalcFormula = sum("TOO Pipou Archive Files"."Number Of Recs" where("Archive ID" = field("Archive ID"), "Table ID" = field("Table ID"), Imported = const(false)));
            Editable = false;
            FieldClass = FlowField;
        }
    }

    keys
    {
        key(Key1; "Archive ID", "Table ID")
        {
            Clustered = true;
        }
        key(WeightSort; "Archive ID", "Thread Weight") { }
        // Covers the table loop of an export thread : range on the thread, sorted by export order
        key(ExportOrder; "Archive ID", "Affected Thread", "Export Order", "Table ID") { }
    }

    procedure UpdateMatchStatus()
    var
        ArchFields: Record "TOO Pipou Archive Fields";
    begin
        if Rec."Matched Table ID" = 0 then
            Rec."Match Status" := Rec."Match Status"::Missing
        else begin
            ArchFields.SetRange("Archive ID", Rec."Archive ID");
            ArchFields.SetRange("Table ID", Rec."Table ID");
            ArchFields.SetRange("Matched Field ID", 0);
            if ArchFields.IsEmpty then
                Rec."Match Status" := Rec."Match Status"::Full
            else begin
                ArchFields.SetFilter("Matched Field ID", '<>0');
                if not ArchFields.IsEmpty then
                    Rec."Match Status" := Rec."Match Status"::Partial
                else
                    Rec."Match Status" := Rec."Match Status"::Missing;
            end;
        end;
        if Rec."Match Status" <> Rec."Match Status"::Full then
            Rec."Select For Import" := false;
    end;
}