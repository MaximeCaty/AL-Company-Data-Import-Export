table 51004 "TOO Pipou Archive Files"
{
    CompressionType = None; // we already compress the blob
    DataClassification = CustomerContent;
    DataPerCompany = false;
    DrillDownPageId = "TOO Pipou Archive Files";
    LookupPageId = "TOO Pipou Archive Files";

    fields
    {
        field(1; "Archive Name"; Text[150])
        {
            ToolTip = 'Specifies the name of the archive that contains this chunk file.', Comment = 'Spécifie le nom de l''archive qui contient ce fichier de bloc.';
            Editable = false;
            TableRelation = "TOO Pipou Archive"."Archive Name";
        }
        field(10; "Archive ID"; Guid)
        {
            ToolTip = 'Specifies the archive that contains this chunk file.', Comment = 'Spécifie l''archive qui contient ce fichier de bloc.';
            Editable = false;
            TableRelation = "TOO Pipou Archive"."Archive ID" where("Archive Name" = field("Archive Name"));
        }
        field(11; "Archive Seq. No."; Integer)
        {
            ToolTip = 'Specifies the sequence number of the archive version that contains this chunk file.', Comment = 'Spécifie le numéro de séquence de la version d''archive qui contient ce fichier de bloc.';
            Editable = false;
            TableRelation = "TOO Pipou Archive"."Archive Sequence No." where("Archive Name" = field("Archive Name"), "Archive ID" = field("Archive ID"));
        }
        field(40; "Table ID"; Integer)
        {
            ToolTip = 'Specifies the number of the table whose records this chunk contains.', Comment = 'Spécifie le numéro de la table dont ce bloc contient les enregistrements.';
            TableRelation = "Table Metadata";
        }
        field(50; "Table Name"; Text[30])
        {
            ToolTip = 'Contains the name of the table whose records this chunk contains.', Comment = 'Contient le nom de la table dont ce bloc contient les enregistrements.';
            TableRelation = "Table Metadata".Name;
        }
        field(60; "Chunk No."; Integer) {
            ToolTip = 'Specifies the sequence number of this chunk among the chunks of the same table.', Comment = 'Spécifie le numéro d''ordre de ce bloc parmi les blocs de la même table.';
        }
        field(70; "File Name"; Text[100]) {
            ToolTip = 'Contains the name of the chunk entry inside the archive.', Comment = 'Contient le nom de l''entrée du bloc dans l''archive.';
        } // CARC entry names : up to 99 ASCII bytes (CARC.md §1.1)
        field(80; "Start Index"; Integer) {
            ToolTip = 'Specifies the index of the first record of the table contained in this chunk.', Comment = 'Spécifie l''index du premier enregistrement de la table contenu dans ce bloc.';
        }
        field(90; "End Index"; Integer) {
            ToolTip = 'Specifies the index of the last record of the table contained in this chunk.', Comment = 'Spécifie l''index du dernier enregistrement de la table contenu dans ce bloc.';
        }
        field(100; "Number Of Recs"; Integer) {
            ToolTip = 'Shows the number of records of the table contained in this chunk.', Comment = 'Affiche le nombre d''enregistrements de la table contenus dans ce bloc.';
        }
        field(110; "Compression Mode"; Enum "TOO Compression Algo.") {
            ToolTip = 'Specifies the algorithm used to compress the chunk: None, Gzip, zStandard, libbsc, Auto (On-Premise) or Auto (Cloud).', Comment = 'Spécifie l''algorithme utilisé pour compresser le bloc : None, Gzip, zStandard, libbsc, Auto (On-Premise) ou Auto (Cloud).';
        }
        field(120; "Compressed Length"; Integer) {
            ToolTip = 'Shows the size in bytes of the chunk once compressed.', Comment = 'Affiche la taille en octets du bloc une fois compressé.';
        }
        field(130; "Comp. Ratio"; Decimal) {
            ToolTip = 'Shows the ratio between the compressed and the uncompressed size of the chunk.', Comment = 'Affiche le rapport entre la taille compressée et la taille non compressée du bloc.';
        }
        field(140; "Uncompressed Length"; Integer) {
            ToolTip = 'Shows the size in bytes of the chunk before compression.', Comment = 'Affiche la taille en octets du bloc avant compression.';
        }
        field(150; "Uncompressed MD5 Hash"; Text[150]) {
            ToolTip = 'Contains the MD5 hash of the uncompressed chunk, used to check its integrity.', Comment = 'Contient l''empreinte MD5 du bloc non compressé, utilisée pour vérifier son intégrité.';
        }
        field(160; "Column Storage"; Boolean) {
            ToolTip = 'Indicates that the chunk stores its data column by column instead of row by row.', Comment = 'Indique que le bloc stocke ses données colonne par colonne plutôt que ligne par ligne.';
        }
        field(170; "Entity Runs"; Text[2048])
        {
            // CARC.md §3.2 : "entity:rows" runs in row order, ";" separated ("1:1000;2:250")
            Caption = 'Entity Runs', Comment = 'Plages par entité';
            ToolTip = 'Lists the entity and row count pairs in row order, separated by semicolons, for example 1:1000;2:250.', Comment = 'Liste les paires entité et nombre de lignes dans l''ordre des lignes, séparées par des points-virgules, par exemple 1:1000;2:250.';
            Editable = false;
        }
        field(200; Data; Blob)
        {
            ToolTip = 'Contains the compressed content of the chunk, that is the records of the table read during the import.', Comment = 'Contient le contenu compressé du bloc, soit les enregistrements de la table lus lors de l''import.';
            Compressed = false;
        }
        field(500; Exported; Boolean) {
            ToolTip = 'Indicates that the chunk was written to an archive during the export.', Comment = 'Indique que le bloc a été écrit dans une archive lors de l''export.';
        }
        field(600; Imported; Boolean) {
            ToolTip = 'Indicates that the chunk was imported into the database.', Comment = 'Indique que le bloc a été importé dans la base de données.';
        }
        // AL import timing of the chunk (decode + insert), to calibrate the remaining duration estimate
        field(620; "Import Started At"; DateTime) {
            ToolTip = 'Shows the date and time at which the import of the chunk started.', Comment = 'Affiche la date et l''heure auxquelles l''import du bloc a démarré.'; Editable = false;
        }
        field(630; "Import Duration (ms)"; Integer) {
            ToolTip = 'Shows how long in milliseconds the import of the chunk took, used to estimate the remaining import time.', Comment = 'Affiche la durée en millisecondes de l''import du bloc, utilisée pour estimer le temps d''import restant.'; Editable = false;
        }
        field(610; "Table Selected For Import"; Boolean)
        {
            ToolTip = 'Indicates whether the archived table of this chunk is selected for import.', Comment = 'Indique si la table archivée de ce bloc est sélectionnée pour l''import.';
            CalcFormula = lookup("TOO Pipou Archive Tables"."Select For Import" where("Archive ID" = field("Archive ID"), "Table ID" = field("Table ID")));
            Editable = false;
            FieldClass = FlowField;
        }
        field(1000; "Original Table Name"; Text[150])
        {
            ToolTip = 'Shows the name that the archived table had in the exported database.', Comment = 'Affiche le nom que la table archivée avait dans la base de données exportée.';
            CalcFormula = lookup("TOO Pipou Archive Tables"."Table Name" where("Archive ID" = field("Archive ID"), "Table ID" = field("Table ID")));
            Editable = false;
            FieldClass = FlowField;
        }
        field(1010; "Original Table Caption"; Text[150])
        {
            ToolTip = 'Shows the caption that the archived table had in the exported database.', Comment = 'Affiche le libellé que la table archivée avait dans la base de données exportée.';
            CalcFormula = lookup("TOO Pipou Archive Tables"."Table Caption" where("Archive ID" = field("Archive ID"), "Table ID" = field("Table ID")));
            Editable = false;
            FieldClass = FlowField;
        }
        field(1020; "No. of Fields"; Integer)
        {
            ToolTip = 'Shows the number of fields recorded for the archived table of this chunk.', Comment = 'Affiche le nombre de champs enregistrés pour la table archivée de ce bloc.';
            CalcFormula = count("TOO Pipou Archive Fields" where("Archive ID" = field("Archive ID"), "Table ID" = field("Table ID")));
            Editable = false;
            FieldClass = FlowField;
        }
        field(2000; "Affected Thread"; Integer)
        {
            ToolTip = 'Specifies the number of the import thread to which this chunk is assigned.', Comment = 'Spécifie le numéro du thread d''import auquel ce bloc est affecté.';
            DataClassification = SystemMetadata;
        }
        field(2020; "Matched Table ID"; Integer)
        {
            ToolTip = 'Shows the number of the table of the current database that matches the archived table of this chunk.', Comment = 'Affiche le numéro de la table de la base actuelle qui correspond à la table archivée de ce bloc.';
            CalcFormula = lookup("TOO Pipou Archive Tables"."Matched Table ID" where("Archive ID" = field("Archive ID"), "Table ID" = field("Table ID")));
            Editable = false;
            FieldClass = FlowField;
        }
        field(2030; "Matched Status"; Enum "TOO Table Match Status")
        {
            ToolTip = 'Shows how well the archived table matches the current database: Full, Partial or Missing.', Comment = 'Affiche dans quelle mesure la table archivée correspond à la base actuelle : Complet, Partiel ou Manquant.';
            CalcFormula = lookup("TOO Pipou Archive Tables"."Match Status" where("Archive ID" = field("Archive ID"), "Table ID" = field("Table ID")));
            Editable = false;
            FieldClass = FlowField;
        }
    }

    keys
    {
        key(Key1; "Archive Name", "Archive ID", "File Name")
        {
            Clustered = true;
        }
        key(SizeSort; "Archive ID", "Uncompressed Length") { }
        key(SumNbRecsRemaining; "Archive ID", Imported, "Table ID")
        {
            SumIndexFields = "Number Of Recs";
        }
    }
}