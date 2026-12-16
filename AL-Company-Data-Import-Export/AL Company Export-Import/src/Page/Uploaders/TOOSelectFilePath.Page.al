#if ONPREM
page 51013 "TOO Select File Path"
{
    ApplicationArea = All;
    Caption = 'Choose a file path', Comment = 'Choisissez un chemin d’accès au fichier';
    PageType = Card;

    layout
    {
        area(Content)
        {
            group("File")
            {
                ShowCaption = false;

                field(FilePath; FilePath)
                {
                    Caption = 'File Name', Comment = 'Nom du fichier';
                    ToolTip = 'Specifies the name of the selected file.', Comment = 'Spécifie le nom du fichier sélectionné.';
                    ApplicationArea = All;

                    trigger OnValidate()
                    var
                        Fl: File;
                    begin
                        if not Fl.Open(FilePath) then
                            Error('Unable to Open the provided file path. Please check availability form the server instance and read permission for the busienss central service account.')
                        else begin
                            FileSize := Format(Fl.Len() div (1024 * 1024)) + ' MB';
                            Fl.Close();
                        end;
                    end;
                }

                field(FileSize; FileSize)
                {
                    Caption = 'File Size', Comment = 'Taille fichier';
                    ToolTip = 'Shows the size of the selected file.', Comment = 'Affiche la taille du fichier sélectionné.';
                    Editable = false;
                    ApplicationArea = All;
                }
            }
        }
    }

    procedure GetFilePath(): Text
    begin
        exit(FilePath);
    end;

    var
        FilePath: Text;
        FileSize: Text;
}
#endif