table 51009 "TOO Pipou Thread"
{
    DataClassification = ToBeClassified;
    DataPerCompany = false;

    fields
    {
        field(1; "Thread No."; Integer)
        {
            ToolTip = 'Specifies the number that identifies this thread within the export or import.', Comment = 'Spécifie le numéro qui identifie ce thread dans l''export ou l''import.';
            DataClassification = SystemMetadata;
        }
        field(10; "Session ID"; Integer)
        {
            ToolTip = 'Specifies the ID of the Business Central session in which this thread runs.', Comment = 'Spécifie l''ID de la session Business Central dans laquelle ce thread s''exécute.';
            DataClassification = SystemMetadata;
        }
        field(20; "Archive ID"; Guid)
        {
            ToolTip = 'Specifies the unique identifier of the archive processed by this thread.', Comment = 'Spécifie l''identifiant unique de l''archive traitée par ce thread.';
            DataClassification = SystemMetadata;
            TableRelation = "TOO Pipou Archive"."Archive ID";
        }
        field(30; "Archive Name"; Text[150])
        {
            ToolTip = 'Specifies the name of the archive processed by this thread.', Comment = 'Spécifie le nom de l''archive traitée par ce thread.';
            DataClassification = SystemMetadata;
            TableRelation = "TOO Pipou Archive"."Archive Name";
        }
        field(1100; Status; Option)
        {
            ToolTip = 'Indicates the step this thread is currently at, for example exporting, compressing, importing, committing, truncating a table, rebuilding indexes, completed or in error.', Comment = 'Indique l''étape à laquelle ce thread se trouve, par exemple export, compression, import, validation des données, vidage d''une table, reconstruction des index, terminé ou en erreur.';
            DataClassification = SystemMetadata;
            OptionMembers = " ",Starting,"Exporting Data","Compressing - Storing","Importing Data",Commiting,"Decompressing - Decoding","Completed ✅","❌ Error","Truncating Table","Rebuilding Indexes","Building Dictionaries";
        }
        field(1105; "Error Message"; Text[2048])
        {
            ToolTip = 'Contains the text of the error that stopped this thread.', Comment = 'Contient le texte de l''erreur qui a arrêté ce thread.';
            DataClassification = SystemMetadata;
        }
        field(1106; "Error CallStack"; Text[2048])
        {
            ToolTip = 'Contains the call stack of the error that stopped this thread, which helps diagnose the cause.', Comment = 'Contient la pile d''appels de l''erreur qui a arrêté ce thread, ce qui aide à en diagnostiquer la cause.';
            DataClassification = SystemMetadata;
        }
        field(1110; "Current Table"; Text[30])
        {
            ToolTip = 'Shows the name of the table this thread is currently processing.', Comment = 'Affiche le nom de la table que ce thread est en train de traiter.';
            DataClassification = SystemMetadata;
        }
        field(1120; "Current Table Progress %"; Integer)
        {
            ToolTip = 'Shows the percentage of the current table already processed by this thread.', Comment = 'Affiche le pourcentage de la table en cours déjà traité par ce thread.';
            DataClassification = SystemMetadata;
        }
        field(1130; "Current File"; Text[150])
        {
            ToolTip = 'Shows the name of the archive file this thread is currently processing.', Comment = 'Affiche le nom du fichier d''archive que ce thread est en train de traiter.';
            DataClassification = SystemMetadata;
        }
        field(1140; "Current File Progress %"; Integer)
        {
            ToolTip = 'Shows the percentage of the current file already processed by this thread.', Comment = 'Affiche le pourcentage du fichier en cours déjà traité par ce thread.';
            DataClassification = SystemMetadata;
        }
        field(1200; "Total Rec. Proceed"; Integer)
        {
            ToolTip = 'Shows the number of records this thread has already processed.', Comment = 'Affiche le nombre d''enregistrements que ce thread a déjà traités.';
            DataClassification = SystemMetadata;
        }
        field(1210; "Total Rec. To Process"; Integer)
        {
            ToolTip = 'Shows the total number of records this thread has to process.', Comment = 'Affiche le nombre total d''enregistrements que ce thread doit traiter.';
            DataClassification = SystemMetadata;
        }
        // AL import : weight of the imported rows, in bytes of their decoded chunk (see ChunkRowWeight of "TOO Pipou
        // Threads Mgt."), a finer progress measure than the record count.
        // 0 = not counted (export, native import) : the progress falls back on the records.
        field(1220; "Weight Proceed"; BigInteger) {
            ToolTip = 'Shows the weight, in bytes of decoded data, of the rows this thread has already imported; a finer progress measure than the record count.', Comment = 'Affiche le poids, en octets de données décodées, des lignes que ce thread a déjà importées ; une mesure d''avancement plus fine que le nombre d''enregistrements.'; DataClassification = SystemMetadata;
        }
        field(1230; "Weight To Process"; BigInteger) {
            ToolTip = 'Shows the total weight, in bytes of decoded data, of the rows this thread has to import; 0 means the progress is based on records.', Comment = 'Affiche le poids total, en octets de données décodées, des lignes que ce thread doit importer ; 0 signifie que l''avancement se base sur les enregistrements.'; DataClassification = SystemMetadata;
        }
        // AL import : time cost of the imported rows (ChunkRowCost of "TOO Pipou Threads Mgt."), for the remaining duration
        field(1240; "Cost Proceed"; BigInteger) {
            ToolTip = 'Shows the processing cost, a time-based measure, of the rows this thread has already imported.', Comment = 'Affiche le coût de traitement, une mesure basée sur le temps, des lignes que ce thread a déjà importées.'; DataClassification = SystemMetadata;
        }
        field(1250; "Cost To Process"; BigInteger) {
            ToolTip = 'Shows the total processing cost, a time-based measure, of the rows this thread has to import; used to estimate the remaining time.', Comment = 'Affiche le coût de traitement total, une mesure basée sur le temps, des lignes que ce thread doit importer ; utilisé pour estimer la durée restante.'; DataClassification = SystemMetadata;
        }
        field(1300; "Files Compressed Size (KB)"; Decimal) {
            ToolTip = 'Shows the size, in KB, of the compressed files handled by this thread.', Comment = 'Affiche la taille, en Ko, des fichiers compressés traités par ce thread.'; DataClassification = SystemMetadata;
        }
        field(1400; "Files Size (KB)"; Decimal) {
            ToolTip = 'Shows the size, in KB, of the uncompressed data handled by this thread.', Comment = 'Affiche la taille, en Ko, des données non compressées traitées par ce thread.'; DataClassification = SystemMetadata;
        }
    }

    keys
    {
        key(Key1; "Thread No.")
        {
            Clustered = true;
        }
        key(SumPerArchiveKey; "Archive ID")
        {
            SumIndexFields = "Total Rec. Proceed", "Files Size (KB)", "Files Compressed Size (KB)";
        }
    }
}