table 51005 "TOO Pipou Import Log"
{
    DataClassification = CustomerContent;
    DataPerCompany = false;
    DrillDownPageId = "TOO Pipou Import Logs";
    LookupPageId = "TOO Pipou Import Logs";

    fields
    {
        field(1; "Entry No."; Integer)
        {
            ToolTip = 'Specifies the unique number of the log entry.', Comment = 'Spécifie le numéro unique de l''entrée de journal.';
            AutoIncrement = true;
        }
        field(2; "Archive Name"; Text[150]) {
            ToolTip = 'Specifies the name of the archive whose import produced this log entry.', Comment = 'Spécifie le nom de l''archive dont l''import a produit cette entrée de journal.';
        }
        field(3; "Archive ID"; Guid) {
            ToolTip = 'Specifies the unique identifier of the archive whose import produced this log entry.', Comment = 'Spécifie l''identifiant unique de l''archive dont l''import a produit cette entrée de journal.';
        }
        field(4; "Thread No."; Integer) {
            ToolTip = 'Specifies the number of the thread that produced this log entry.', Comment = 'Spécifie le numéro du thread qui a produit cette entrée de journal.';
        }
        field(10; "Chunk Entry No."; Text[100]) {
            ToolTip = 'Identifies the data chunk of the archive that was being processed when the entry was logged.', Comment = 'Identifie le bloc de données de l''archive qui était en cours de traitement lors de l''enregistrement de l''entrée.';
        } // = "TOO Pipou Archive Files"."File Name"
        field(15; "Table ID"; Integer) {
            ToolTip = 'Specifies the ID of the table that was being imported when the entry was logged.', Comment = 'Spécifie le N° de la table qui était en cours d''import lors de l''enregistrement de l''entrée.';
        }
        field(16; "Table Name"; Text[30])
        {
            ToolTip = 'Shows the name of the table that was being imported when the entry was logged.', Comment = 'Affiche le nom de la table qui était en cours d''import lors de l''enregistrement de l''entrée.';
            TableRelation = "Table Metadata".Name where(ID = field("Table ID"));
        }

        field(20; "Record ID"; RecordId) {
            ToolTip = 'Identifies the record that was being processed when the entry was logged.', Comment = 'Identifie l''enregistrement qui était en cours de traitement lors de l''enregistrement de l''entrée.';
        }
        field(30; "Action"; Option)
        {
            ToolTip = 'Indicates the import step during which the log entry was recorded: Clear Table, Insert Record, Parsing Field, Commit or AL Code.', Comment = 'Indique l''étape de l''import pendant laquelle l''entrée de journal a été enregistrée : Clear Table, Insert Record, Parsing Field, Commit ou AL Code.';
            OptionMembers = " ","Clear Table","Insert Record","Parsing Field",Commit,"AL Code";
        }
        field(40; Status; Option)
        {
            ToolTip = 'Indicates the severity of the log entry: Warning, Error or Information.', Comment = 'Indique la gravité de l''entrée de journal : Warning, Error ou Information.';
            OptionMembers = " ","Warning",Error,Information;
        }
        field(50; Message; Text[2048]) {
            ToolTip = 'Contains the warning, error or information text recorded during the import.', Comment = 'Contient le texte d''avertissement, d''erreur ou d''information enregistré pendant l''import.';
        }
        field(60; CallStack; Text[2048]) {
            ToolTip = 'Contains the call stack at the time the entry was logged, which helps diagnose the cause.', Comment = 'Contient la pile d''appels au moment de l''enregistrement de l''entrée, ce qui aide à en diagnostiquer la cause.';
        }
    }

    keys
    {
        key(Key1; "Archive Name", "Archive ID", "Entry No.", "Thread No.")
        {
            Clustered = true;
        }
    }
}