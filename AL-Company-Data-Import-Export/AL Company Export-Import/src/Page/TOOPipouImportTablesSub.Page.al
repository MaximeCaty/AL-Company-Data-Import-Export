page 51019 "TOO Pipou Import Tables Sub"
{
    ApplicationArea = All;
    Caption = 'Tables to Import', Comment = 'Tables à importer';
    DeleteAllowed = false;
    InsertAllowed = false;
    PageType = ListPart;
    SourceTable = "TOO Pipou Archive Tables";

    layout
    {
        area(Content)
        {
            repeater(Lst)
            {
                field("Select For Import"; Rec."Select For Import") { }
                field("Table ID"; Rec."Table ID")
                {
                    Editable = false;
                }
                field("Table Name"; Rec."Table Name")
                {
                    Editable = false;
                }
                field(DataPerCompany; Rec.DataPerCompany) { }
                field("Table Caption"; Rec."Table Caption")
                {
                    Editable = false;
                }
                field("No. Records"; Rec."No. of Records")
                {
                    Editable = false;
                }
                field("Match Status"; Rec."Match Status") { }
                field("Matched Table ID"; Rec."Matched Table ID") { }
                field("Matched Table Name"; Rec."Matched Table Name") { }
                field("No. Fields"; Rec."No. Fields")
                {
                    Editable = false;
                }

            }
        }
    }
    actions
    {
        area(Processing)
        {
            action(ClearSelect)
            {
                Caption = 'Clear Selection', Comment = 'Effacer la sélection';
                ToolTip = 'Clear the selection of all tables of the archive so that none is imported.', Comment = 'Effacez la sélection de toutes les tables de l''archive afin qu''aucune ne soit importée.';
                Image = ClearFilter;

                trigger OnAction()
                begin
                    Rec.SetRange("Archive ID", Rec."Archive ID");
                    Rec.ModifyAll("Select For Import", false);
                end;
            }
            action(SelectAll)
            {
                Caption = 'Select All', Comment = 'Sélectionner tout';
                ToolTip = 'Select all tables of the archive for import.', Comment = 'Sélectionnez toutes les tables de l''archive pour l''import.';
                Image = AllLines;

                trigger OnAction()
                begin
                    Rec.SetRange("Archive ID", Rec."Archive ID");
                    Rec.ModifyAll("Select For Import", true);
                end;
            }
            action(ExclArch)
            {
                Caption = 'Exclude Archives', Comment = 'Exclure les Archives';
                ToolTip = 'Exclude the archive tables (workflow event archives, purchase and sales document archives) from the import selection.', Comment = 'Excluez les tables d''archives (archives d''événements de workflow, archives de documents d''achat et de vente) de la sélection d''import.';
                Image = Archive;

                trigger OnAction()
                begin
                    Rec.SetFilter("Table Name", '* Archive*|* Archives*');
                    Rec.ModifyAll("Select For Import", false);
                    Rec.SetRange("Table Name");
                end;
            }
            action(ExclLogs)
            {
                Caption = 'Exclude Log', Comment = 'Exclure les Logs';
                ToolTip = 'Exclude the log tables from the import selection.', Comment = 'Excluez les tables de journaux de la sélection d''import.';
                Image = Log;

                trigger OnAction()
                begin
                    Rec.SetFilter("Table Name", '* Log|* Logs|*Log Entry*');
                    Rec.ModifyAll("Select For Import", false);
                    Rec.SetRange("Table Name");
                end;
            }
        }
    }
}