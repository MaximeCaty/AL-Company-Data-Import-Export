page 51021 "TOO Pipou Archive Card"
{
    ApplicationArea = All;
    Caption = 'Pipou Archive', Comment = 'Archive Pipou';
    InsertAllowed = false;
    ModifyAllowed = false;
    PageType = Card;
    SourceTable = "TOO Pipou Archive";

    layout
    {
        area(Content)
        {
            group(Info)
            {
                Caption = 'General', Comment = 'Général';
                field("Archive Name";
                Rec."Archive Name")
                { }
                field("Archive ID"; Rec."Archive ID") { }

                group(DataContent)
                {
                    Caption = 'Data Content', Comment = 'Contenue des données';

                    field("Total Records"; Rec."Total Records") { }
                    field("Files Compressed Size (KB)"; Rec."Files Compressed Size (KB)") { }
                    field("Compression Ratio (%)"; Rec."Compression Ratio (%)") { }
                    field("No. Files"; Rec."No. Files") { }
                    field("No. Tables"; Rec."No. Tables") { }
                }
                group(Encoding)
                {
                    field(Version; Rec.Version)
                    {
                        Caption = 'CARC Version', Comment = 'Version CARC';
                        Editable = false;
                    }
                    field("Compression Preset"; Rec."Compression Preset") { }
                }
                group(Export)
                {
                    Caption = 'Exported From', Comment = 'Export';

                    // Companies : the factbox, one line per entity with its "Imported To"
                    field("Exported Date Time"; Rec."Exported Date Time") { }
                    field("Export Duration"; Rec."Export Duration") { }
                    field("Import Duration"; Rec."Import Duration") { }
                }
            }


            field("Process Status"; Rec."Process Status")
            {
                Editable = false;
            }
            group(Import)
            {
                Caption = 'Import', Comment = 'Import';
                Visible = (Rec."Process Status" = Rec."Process Status"::"✅ Imported") or (Rec."Process Status" = Rec."Process Status"::"⌛ Importing");

                field("Import Entity Name"; Rec."Import Entity Name") { }
                field("Imported Files"; Rec."Imported Files") { }
                field("Import Use SQL Bulk"; Rec."Import Use SQL Bulk") { }
                field("Import Warning / Error"; Rec."Import Warning / Error") { }
            }

            group(ProcessActions)
            {
                ShowCaption = false;
                Visible = (Rec."Process Status" = Rec."Process Status"::"⌛ Importing") or (Rec."Process Status" = Rec."Process Status"::"⌛ Exporting");

                field(Stop; StopTxt)
                {
                    ToolTip = 'Stops the running import or export.', Comment = 'Permet d''arrêter l''import ou l''export en cours.';
                    Editable = false;
                    ShowCaption = false;

                    trigger OnDrillDown()
                    var
                        ActiveSession: Record "Active Session";
                        Thread: Record "TOO Pipou Thread";
                        ConfirmLbl: Label 'This action will stop all threads and any uncommited import/export data will be lost. This is irreversible. Continue ?', Comment = 'Cette action arrêtera tous les threads et toutes les données d''importation/exportation non validées seront perdues. C''est irréversible. Continuer ?';
                    begin
                        if not Confirm(ConfirmLbl) then
                            exit;

                        // Check if another export is running
                        Thread.SetRange("Archive ID", Rec."Archive ID");
                        if Thread.FindSet() then
                            repeat
                                // Close session
                                if Thread."Session ID" <> 0 then begin
                                    ActiveSession.SetRange("Session ID", Thread."Session ID");
                                    if not ActiveSession.IsEmpty then
                                        StopSession(Thread."Session ID", 'Manually stopped by user ' + UserId());
                                end;
                            until Thread.Next() = 0;
                        Thread.DeleteAll();

                        // Remove exported residual files / clear importing state
                        if Rec."Process Status" = Rec."Process Status"::"⌛ Exporting" then
                            Rec.Delete(true);
                        if Rec."Process Status" = Rec."Process Status"::"⌛ Importing" then begin
                            Rec."Process Status" := Rec."Process Status"::" ";
                            Rec.Modify();
                        end;
                    end;

                }
                field(Refresh; RefreshTxt)
                {
                    ToolTip = 'Refreshes the page to show the latest progress of the import or export.', Comment = 'Permet d''actualiser la page pour afficher l''avancement le plus récent de l''import ou de l''export.';
                    Editable = false;
                    ShowCaption = false;

                    trigger OnDrillDown()
                    begin
                        CurrPage.ThreadsList.Page.Update(false);
                        UpdateProcessProgression();
                    end;
                }
                field(AutoRefresh; AutoRefresh)
                {
                    Caption = 'Auto-refresh', Comment = 'Actualisation automatique';
                    ToolTip = 'Specifies whether the page refreshes itself every second while the archive is being imported or exported.', Comment = 'Spécifie si la page s''actualise d''elle-même chaque seconde pendant l''import ou l''export de l''archive.';
                }


                group(ProgressFields)
                {
                    ShowCaption = false;
                    Visible = (Rec."Process Status" = Rec."Process Status"::"⌛ Importing") or (Rec."Process Status" = Rec."Process Status"::"⌛ Exporting");

                    field(GlobalProgressBar; GlobalProgressBar)
                    {
                        Caption = 'Progression total', Comment = 'Progression totale';
                        ToolTip = 'Shows the overall progress of the running import or export as a progress bar.', Comment = 'Affiche l''avancement global de l''import ou de l''export en cours sous forme de barre de progression.';
                        ColumnSpan = 2;
                        Editable = false;
                        Width = 25;
                    }

                    field(GlobalEstRemDuration; GlobalEstRemDuration)
                    {
                        Caption = 'Estimated Remaining Duration', Comment = 'Durée restante estimée';
                        ToolTip = 'Shows the estimated time left before the running import or export completes.', Comment = 'Affiche le temps restant estimé avant la fin de l''import ou de l''export en cours.';
                        Editable = false;
                        Width = 15;
                    }
                    field(AvgRecPerSecond; AvgRecPerSecond)
                    {
                        Caption = 'Avg. Rec/S', Comment = 'Rec/S Moy.';
                        ToolTip = 'Shows the average number of records processed per second since the running import or export started.', Comment = 'Affiche le nombre moyen d''enregistrements traités par seconde depuis le début de l''import ou de l''export en cours.';
                        Editable = false;
                    }
                }
            }
            group(ThreadsPart)
            {
                ShowCaption = false;
                Visible = (Rec."Process Status" = Rec."Process Status"::"⌛ Importing") or (Rec."Process Status" = Rec."Process Status"::"⌛ Exporting");

                part(ThreadsList; "TOO Pipou Threads")
                {
                    SubPageLink = "Archive ID" = field("Archive ID");
                    UpdatePropagation = Both;
                }
            }
            usercontrol(PageAutoRefreshAddin; TOOPageAutoRefreshAddin)
            {
                Visible = AutoRefresh;

                trigger AddinReady()
                begin
                    CurrPage.PageAutoRefreshAddin.Run(1000);
                end;

                trigger Refresh()
                var
                    PreviousStatusExporting: Boolean;
                    ConfirmLbl: Label 'Export as finished. Would you like to download the archive ? (~%1 %2) ?', Comment = 'Export terminé. Souhaitez-vous télécharger l''archive ? (~%1 %2) ?';
                begin
                    PreviousStatusExporting := (Rec."Process Status" = Rec."Process Status"::"⌛ Exporting");
                    if RefreshCounter > 900 then
                        exit; // stop after 15mn
                    if AutoRefresh and IsProcessing then begin
                        RefreshCounter += 1;
                        CurrPage.ThreadsList.Page.Update(false);
                        Rec.Get(Rec."Archive Name", Rec."Archive ID");
                        UpdateProcessProgression();
                    end;
                    if Rec."Process Status" in [Rec."Process Status"::"✅ Exported", Rec."Process Status"::"✅ Imported", Rec."Process Status"::"✅ Partially Imported", Rec."Process Status"::" "] then begin
                        AutoRefresh := false;
                        if PreviousStatusExporting and (Rec."Process Status" = Rec."Process Status"::"✅ Exported") then
                            if Confirm(StrSubstNo(ConfirmLbl, Round(Rec."Files Compressed Size (KB)" / 1024, 0.1), 'MB')) then
                                Rec.DownloadArchiveFile();
                    end else
                        CurrPage.PageAutoRefreshAddin.Run(1000);
                    CurrPage.Update(false);
                end;
            }
        }
        area(FactBoxes)
        {
            part(EntitiesFactBox; "TOO Pipou Arch. Entity FactBox")
            {
                SubPageLink = "Archive ID" = field("Archive ID");
            }
        }
    }

    #region Actions
    actions
    {
        area(Navigation)
        {
            action(Companies)
            {
                Caption = 'Companies', Comment = 'Sociétés';
                Image = Company;
                RunObject = page "TOO Pipou Archive Entities";
                RunPageLink = "Archive ID" = field("Archive ID");
                ToolTip = 'Shows the companies (CARC entities) the archive holds.', Comment = 'Affiche les sociétés (entités CARC) contenues dans l''archive.';
            }
        }
        area(Processing)
        {
            action(Download)
            {
                Caption = 'Download archive', Comment = 'Télécharger l''archive';
                ToolTip = 'Download the archive file to your computer after confirming its approximate size.', Comment = 'Téléchargez le fichier d''archive sur votre ordinateur après confirmation de sa taille approximative.';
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
                ToolTip = 'Reset the import progress of the archive (imported files, truncation flags, import log) so that the import can be redone.', Comment = 'Réinitialisez l''avancement d''import de l''archive (fichiers importés, indicateurs de troncature, journal d''import) pour pouvoir refaire l''import.';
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
                    if not (Rec."Process Status" in [Rec."Process Status"::" ", Rec."Process Status"::"✅ Imported"]) then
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
        }
    }
    #endregion

    trigger OnAfterGetRecord()
    var
        ArchThreads: Record "TOO Pipou Thread";
    begin
        if Rec."Process Status" in [Rec."Process Status"::"⌛ Exporting", Rec."Process Status"::"⌛ Importing", Rec."Process Status"::"✅ Exported", Rec."Process Status"::"✅ Imported", Rec."Process Status"::"✅ Partially Imported"] then
            IsProcessing := true
        else begin
            ArchThreads.SetRange("Archive ID", Rec."Archive ID");
            IsProcessing := not ArchThreads.IsEmpty;
        end;
    end;

    local procedure UpdateProcessProgression()
    var
        ArchThreads: Record "TOO Pipou Thread";
        ElapsedTime: Duration;
    begin
        if IsProcessing then begin
            ArchThreads.CalcSums("Total Rec. Proceed", "Weight Proceed", "Weight To Process", "Cost Proceed", "Cost To Process");

            // Progress bar : in decoded bytes when the AL import counts them, else in records
            if ArchThreads."Weight To Process" > 0 then
                GlobalProgress := ArchThreads."Weight Proceed" / ArchThreads."Weight To Process"
            else
                if Rec."Total Records" > 0 then
                    GlobalProgress := (ArchThreads."Total Rec. Proceed" / Rec."Total Records")
                else
                    GlobalProgress := 0;
            GlobalProgressBar := ProgressBar(GlobalProgress, 15);

            // Remaining Duration
            if (GlobalProgress > 0) and (ArchThreads."Total Rec. Proceed" > 1000) then begin
                ElapsedTime := Round(CurrentDateTime - Rec."Process Started At", 1000);
                GlobalEstRemDuration := ThreadsMgt.EstRemainingDuration(ElapsedTime, GlobalProgress, ArchThreads."Cost Proceed", ArchThreads."Cost To Process");
                AvgRecPerSecond := Round(ArchThreads."Total Rec. Proceed" / ElapsedTime * 1000, 1);
            end else begin
                GlobalEstRemDuration := 0;
                AvgRecPerSecond := 0;
            end;
        end;
    end;

    trigger OnOpenPage()
    begin
        RefreshTxt := RefreshLbl;
        StopTxt := StopLbl;
        if Rec."Process Status" in [Rec."Process Status"::"⌛ Importing", Rec."Process Status"::"⌛ Exporting"] then
            AutoRefresh := true
        else
            AutoRefresh := false;
    end;

    procedure ProgressBar(ProgressPercent: Decimal; Len: Integer) AsciiResult: Text
    var
        i: Integer;
        ProgressChar: Integer;
    begin
        ProgressChar := Round(ProgressPercent * Len, 1, '<') + 1;
        for i := 1 to Len do
            if i < ProgressChar then
                AsciiResult += '▰'
            else
                if i = ProgressChar then
                    AsciiResult += '▴'
                else
                    AsciiResult += '▱';
    end;


    var
        ThreadsMgt: Codeunit "TOO Pipou Threads Mgt."; // page instance : keeps the rate history of EstRemainingDuration
        AutoRefresh: Boolean;
        IsProcessing: Boolean;
        GlobalProgress: Decimal;
        GlobalEstRemDuration: Duration;
        AvgRecPerSecond: Integer;
        RefreshCounter: Integer;
        RefreshLbl: Label '🔄 Refresh', Comment = '🔄 Actualiser';
        StopLbl: Label '🛑 Stop Process', Comment = '🛑 Arrêter le processus';
        GlobalProgressBar: Text;
        RefreshTxt: Text;
        StopTxt: Text;
}