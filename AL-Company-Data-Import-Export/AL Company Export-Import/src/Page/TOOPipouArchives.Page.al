page 51007 "TOO Pipou Archives"
{
    ApplicationArea = All;
    Caption = 'Company Data Archives', Comment = 'Archives de données Pipou';
    CardPageId = "TOO Pipou Archive Card";
    InsertAllowed = false;
    ModifyAllowed = false;
    PageType = List;
    SourceTable = "TOO Pipou Archive";
    UsageCategory = Lists;

    layout
    {
        area(Content)
        {
            repeater(Lst)
            {
                field("Archive Name"; Rec."Archive Name") { }
                field("Process Status"; Rec."Process Status")
                {

                    trigger OnDrillDown()
                    begin
                        if Rec."Process Status" <> Rec."Process Status"::" " then
                            Page.Run(Page::"TOO Pipou Archive Card", Rec);
                    end;
                }
                field("Archive Sequence No."; Rec."Archive Sequence No.") { }
                field("Files Size (KB)"; Rec."Files Size (KB)") { }
                field("Files Compressed Size (KB)"; Rec."Files Compressed Size (KB)") { }
                field("Compression Ratio (%)"; Rec."Compression Ratio (%)") { }
                field("No. Files"; Rec."No. Files")
                {

                    trigger OnDrillDown()
                    var
                        ArchFiles: Record "TOO Pipou Archive Files";
                    begin
                        if Rec."Archive Name" = '' then
                            exit;
                        ArchFiles.SetRange("Archive ID", Rec."Archive ID");
                        Page.Run(Page::"TOO Pipou Archive Files", ArchFiles)
                    end;
                }
                field("Import Destination Company"; Rec."Import Destination Company") { }
                field("Imported Files"; Rec."Imported Files") { }
                field("Import Warning / Error"; Rec."Import Warning / Error") { }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(Download)
            {
                Caption = 'Download archive', Comment = 'Télécharger l''archive';
                ToolTip = 'Download the selected archive file to your computer after confirming its approximate size.', Comment = 'Téléchargez le fichier d''archive sélectionné sur votre ordinateur après confirmation de sa taille approximative.';
                Image = Download;
                Promoted = true;
                PromotedCategory = Process;
                PromotedIsBig = true;
                PromotedOnly = true;

                trigger OnAction()
                var
                    ConfirmLbl: Label 'This archive file is ~%1 %2.\ Download the file ?', Comment = 'Le fichier d''archive fait environ %1 %2.\ Télécharger le fichier ?';
                begin
                    if Confirm(StrSubstNo(ConfirmLbl, Round(Rec."Files Compressed Size (KB)" / 1024, 0.1), 'MB')) then
                        Rec.DownloadArchiveFile();
                end;
            }
            action(Apply)
            {
                Caption = 'Apply Data', Comment = 'Appliquer les données';
                Image = ImportDatabase;
                Promoted = true;
                PromotedCategory = Process;
                PromotedIsBig = true;
                PromotedOnly = true;
                ToolTip = 'Apply archive data content to a specific company', Comment = 'Appliquer le contenu des données d''archive à une société spécifié';

                trigger OnAction()
                var
                    PipouImport: Page "TOO Pipou Import Asst. Setup";
                begin
                    if Rec."Archive Name" <> '' then begin
                        PipouImport.SetOpenAtStep(3);
                        PipouImport.SetRecord(Rec);
                        PipouImport.SetTableView(Rec);
                        PipouImport.Run();
                    end;
                end;
            }
            action(Reset)
            {
                Caption = 'Reset Import State', Comment = 'Réinitialiser l’état d’importation';
                ToolTip = 'Reset the import progress of the selected archive (imported files, truncation flags, import log) so that the import can be redone.', Comment = 'Réinitialisez l''avancement d''import de l''archive sélectionnée (fichiers importés, indicateurs de troncature, journal d''import) pour pouvoir refaire l''import.';
                Image = ResetStatus;
                Promoted = true;
                PromotedCategory = Process;
                PromotedIsBig = true;
                PromotedOnly = true;

                trigger OnAction()
                var
                    ArchFiles: Record "TOO Pipou Archive Files";
                    ArchTables: Record "TOO Pipou Archive Tables";
                    ArchLogs: Record "TOO Pipou Import Log";
                    StatusErrLbl: Label 'The processing state must be empty to reset import.', Comment = 'L’état de traitement doit être vide pour réinitialiser l’importation.';
                    ResetImportQst: Label 'Continue and reset any current import progression for selected archive "%1" ?', Comment = 'Continuer et réinitialiser la progression de l''importation en cours pour l''archive sélectionnée "%1" ?';
                begin
                    if not (Rec."Process Status" in [Rec."Process Status"::" ", Rec."Process Status"::"✅ Imported", Rec."Process Status"::"✅ Partially Imported"]) then
                        Error(StatusErrLbl);

                    if Confirm(StrSubstNo(ResetImportQst, Rec."Archive Name")) then begin
                        Rec."Process Status" := Rec."Process Status"::" ";
                        Rec.Modify();
                        ArchFiles.SetRange("Archive ID", Rec."Archive ID");
                        ArchFiles.ModifyAll(Imported, false);
                        ArchLogs.SetRange("Archive ID", Rec."Archive ID");
                        ArchLogs.DeleteAll();
                        ArchTables.SetRange("Archive ID", Rec."Archive ID");
                        ArchTables.ModifyAll("PreImport Truncated", false);
                    end;
                end;
            }
            action(ImportPath)
            {
                Caption = 'Upload Archive', Comment = 'Upload un fichier';
                Image = Import;
                Promoted = true;
                PromotedCategory = Process;
                PromotedIsBig = true;
                PromotedOnly = true;
                ToolTip = 'Upload and store an archive file using among import method of your choice.', Comment = 'Upload un fichier local avec le chemin d''acces windows';


                trigger OnAction()
                begin
                    Rec.UploadArchiveFileDialog();
                end;
            }

        }
    }
}