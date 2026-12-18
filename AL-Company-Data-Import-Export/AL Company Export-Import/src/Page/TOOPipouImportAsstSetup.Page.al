page 51018 "TOO Pipou Import Asst. Setup"
{
    ApplicationArea = All;
    Caption = 'Assisted company data import', Comment = 'Import données société assisté';
    DeleteAllowed = false;
    InsertAllowed = false;
    PageType = NavigatePage;
    RefreshOnActivate = true;
    SourceTable = "TOO Pipou Archive";
    UsageCategory = Lists;

    layout
    {
        area(Content)
        {
            #region Step 1 Intro
            group(Step1)
            {
                Caption = '', Locked = true;
                InstructionalText = '', Locked = true;
                Visible = Step1Visible;

                group(Group10)
                {
                    Caption = 'Let''s Go', Comment = 'C''est parti';
                    InstructionalText = 'Welcome to the Company data import wizard. Fill in the informations at each step until you see the “Start Import” button.', Comment = 'Bienvenue dans l''assistant d''import de données sociétés. Remplissez les informations à chaque étape jusqu''à voir le bouton "Lancer l''import".';
                }
                group(Group11)
                {
                    Caption = '', Locked = true;
                    InstructionalText = 'The import process will start once you press the button in last step.', Comment = 'Le processus d''import débutera après avoir cliquer sur le bouton en dermière étape.';
                }
                group(Group12)
                {
                    Caption = 'Click on "Next" to begin.', Comment = 'Cliquer sur "Suivant" pour commencer.';
                    InstructionalText = '', Locked = true;
                }
            }
            #endregion

            #region Step2 File
            group(Step2)
            {
                Caption = 'Archive File', Comment = 'Choix du fichier à importer';
                InstructionalText = 'Specify the archive file to import from.', Comment = 'Spécifier le fichier à importer.';
                Visible = Step2Visible;

                field(UploadNewfile; UploadNewFileLbl)
                {
                    ToolTip = 'Opens a dialog to upload a new archive file.', Comment = 'Permet de téléverser un nouveau fichier d''archive depuis une boîte de dialogue.';
                    Editable = false;
                    ShowCaption = false;

                    trigger OnDrillDown()
                    begin
                        if Rec.UploadArchiveFileDialog() then
                            ArchiveName := Rec."Archive Name";
                    end;
                }
                field(OrLbl; OrLbl)
                {
                    ToolTip = 'Separates the two ways to choose the archive: an existing uploaded file or a new upload.', Comment = 'Indique les deux façons de choisir l''archive : un fichier déjà téléversé ou un nouveau téléversement.';
                    Editable = false;
                    ShowCaption = false;
                }

                field(SelectExistingFile; SelectExistingFileLbl)
                {
                    ToolTip = 'Introduces the choice of an archive file that was already uploaded.', Comment = 'Indique le choix d''un fichier d''archive déjà téléversé, proposé juste en dessous.';
                    Editable = false;
                    ShowCaption = false;
                }

                field(ArchiveName; ArchiveName)
                {
                    Caption = 'Archive File', Comment = 'Choix du fichier à importer';
                    ToolTip = 'Specifies the uploaded archive file to import, among those not yet imported or only partially imported.', Comment = 'Spécifie le fichier d''archive téléversé à importer, parmi ceux pas encore importés ou partiellement importés.';
                    NotBlank = true;
                    ShowMandatory = true;
                    TableRelation = "TOO Pipou Archive"."Archive Name" where("Process Status" = filter(" " | "✅ Partially Imported"));

                    trigger OnValidate()
                    var
                        PipouChunks: Record "TOO Pipou Archive Files";
                        Logs: Record "TOO Pipou Import Log";
                        ConfResetImportQst: Label 'The archive data %1 as already been fully imported in company %2. Would you like to reset this archive import and start over ?', Comment = 'Les données d’archivage %1 ont déjà été entièrement importées dans l’entreprise %2. Vous souhaitez réinitialiser cette importation d’archives et recommencer ?';
                    begin
                        Rec.SetRange("Archive Name", ArchiveName);
                        Rec.FindFirst();
                        ArchiveName := Rec."Archive Name";

                        // Ask to reset import ?
                        if Rec."Process Status" = Rec."Process Status"::"✅ Imported" then
                            if Confirm(StrSubstNo(ConfResetImportQst, ArchiveName, Rec."Import Destination Company")) then begin
                                Rec."Process Status" := Rec."Process Status"::" ";
                                Rec."Import Destination Company" := Rec."Import Destination Company";
                                Rec.Modify();
                                PipouChunks.SetRange("Archive Name", ArchiveName);
                                PipouChunks.SetRange("Archive ID", Rec."Archive ID");
                                PipouChunks.ModifyAll(Imported, false);
                                Logs.SetRange("Archive Name", ArchiveName);
                                Logs.SetRange("Archive ID", Rec."Archive ID");
                                Logs.DeleteAll();
                            end;
                        if Rec."Number of Threads" = 0 then begin
                            Rec."Number of Threads" := 2;
                            Rec.Modify();
                        end;
                    end;

                }


            }
            #endregion
            #region Step3 Dest. & Info
            group(Step3)
            {
                Caption = 'Source and destination', Comment = 'Source et destination';
                InstructionalText = 'Specify the company where you like to import the datas, existing or new (it will be created empty). Select tables to import in next step.', Comment = 'Spécifier la société ou importer les données, existante ou nouvelle (elle sera créée vide). Le choix des tables a importer a la prochaine étape.';
                Visible = Step3Visible;

                group(SourceGrp)
                {
                Caption = 'Source', Comment = 'Source';

                field(SourceCompany; Rec."Import Entity Name")
                {
                    Caption = 'Source Company', Comment = 'Société source';
                    Editable = SourceEditable; // an archive holding one company : nothing to pick
                    ShowMandatory = true;

                    trigger OnValidate()
                    var
                        ArchFiles: Record "TOO Pipou Archive Files";
                        ArchEntity: Record "TOO Pipou Archive Entity";
                        EntityID: Integer;
                        EntityFound: Boolean;
                    begin
                        if Evaluate(EntityID, Rec."Import Entity Name") then begin
                            ArchEntity.SetRange("Archive ID", Rec."Archive ID");
                            ArchEntity.SetRange("Entity ID", EntityID);
                            if ArchEntity.FindFirst() then begin
                                Rec."Import Entity Name" := ArchEntity."Company Name";
                                Rec."Import Entity ID" := ArchEntity."Entity ID";
                                EntityFound := true;
                            end;
                        end;

                        if not EntityFound then begin
                            ArchEntity.SetRange("Archive ID", Rec."Archive ID");
                            ArchEntity.SetRange("Company Name", Rec."Import Entity Name");
                            if ArchEntity.FindFirst() then begin
                                Rec."Import Entity Name" := ArchEntity."Company Name";
                                Rec."Import Entity ID" := ArchEntity."Entity ID";
                                EntityFound := true;
                            end;
                        end;

                        // Another company of the archive : every chunk is to be read again
                        if EntityFound then begin
                            ArchFiles.SetRange("Archive ID", Rec."Archive ID");
                            ArchFiles.ModifyAll(Imported, false);
                            Rec.Modify();
                        end;
                    end;
                }
                }
                group(DestinationGrp)
                {
                Caption = 'Destination', Comment = 'Destination';

                field(DestinationType; DestinationType)
                {
                    Caption = 'Destination Type', Comment = 'Type de destination';
                    OptionCaption = 'New Company,Existing Company', Comment = 'Nouvelle société,Société existante';
                    ToolTip = 'Specifies whether the data is imported into a new company, created empty at import start (New Company), or into an existing company whose data will be erased (Existing Company).', Comment = 'Spécifie si les données sont importées dans une nouvelle société, créée vide au début de l''import (Nouvelle société), ou dans une société existante dont les données seront effacées (Société existante).';

                    trigger OnValidate()
                    begin
                        Rec."Import Destination Company" := '';
                        if DestinationType = DestinationType::"New Company" then
                            Rec.DeleteData := true; // a new company still holds the data BC inserts at creation
                        Rec.Modify();
                        SetDestinationVisibility();
                        CurrPage.Update(false);
                    end;
                }

                group(NewComp)
                {
                    Visible = NewCompanyVisible;
                    ShowCaption = false;

                    field(NewCompanyName; Rec."Import Destination Company")
                    {
                        Caption = 'New Company Name', Comment = 'Nom de la nouvelle société';
                        NotBlank = true;
                        ShowMandatory = true;


                        trigger OnValidate()
                        var
                            Company: Record Company;
                        begin
                            if Company.Get(Rec."Import Destination Company") then
                                Error(CompanyAlreadyExistsErr, Rec."Import Destination Company");
                        end;
                    }
                }

                group(ExistingComp)
                {
                    Visible = ExistingCompanyVisible;
                    ShowCaption = false;

                    field(ExistingCompanyName; Rec."Import Destination Company")
                    {
                        Caption = 'Existing Company Name', Comment = 'Nom de la société existante';
                        NotBlank = true;
                        ShowMandatory = true;
                        TableRelation = Company;


                        trigger OnValidate()
                        var
                            Company: Record Company;
                        begin
                            if not Company.Get(Rec."Import Destination Company") then
                                Error(CompanyDoesNotExistErr, Rec."Import Destination Company");
                        end;
                    }
                }

                field(DeleteData; Rec.DeleteData)
                {
                    Visible = ExistingCompanyVisible;
                }
                }

#if ONPREM
                group(ImportDataAcessGroup)
                {
                    Caption = '', Locked = true;
                    InstructionalText = 'Select the method to import data.', Comment = 'Sélectionnez la méthode d’importation des données.';

                    field(ImportMethod; ImportMethod)
                    {
                        Caption = 'Database Access', Comment = 'Acces a la base de donnees.';
                        ToolTip = 'Specifies the method used to import the data; on-premises, SQLBulkCopy (native .NET engine) is several times faster, bypasses Business Central events and triggers, and can import audit fields.', Comment = 'Spécifie la méthode d''import des données ; en on-premise, SQLBulkCopy (moteur .NET natif) est plusieurs fois plus rapide, ignore les événements et triggers de Business Central et peut importer les champs d''audit.';

                        trigger OnValidate()
                        var
                            ChangeLogSetup: Record "Change Log Setup";
                            Company: Record Company;
                        begin
                            Rec."Import Use SQL Bulk" := (ImportMethod = ImportMethod::"DotNet SqlBulkCopy");
                            Rec.Modify();

                            // Verify that change log is OFF in target company (a new company is only created at import start : nothing to check)
                            if (ImportMethod = ImportMethod::"AL Record.Insert") and Company.Get(Rec."Import Destination Company") then begin
                                ChangeLogSetup.ChangeCompany(Rec."Import Destination Company");
                                if ChangeLogSetup.Get() then
                                    ChangeLogSetup.TestField("Change Log Activated", false);
                            end;
                        end;
                    }
                }
#endif

                group(Info)
                {
                    Caption = 'Archive information', Comment = 'Informations sur l''archive';

                    group(ExportFrom)
                    {
                        Caption = 'Exported From', Comment = 'Exporté depuis';

                        field("Exported From Company"; Rec."Exported From Company")
                        {
                            Editable = false;
                        }
                        field("Exported Date Time"; Rec."Exported Date Time")
                        {
                            Editable = false;
                        }
                    }
                    group(DataCont)
                    {
                        Caption = 'Data content', Comment = 'Contenu des données';
                        field("Compression Preset"; Rec."Compression Preset")
                        {
                            Editable = false;
                        }
                        field("Total Tables"; Format(Rec."Total Tables", 0, '<Sign><Integer Thousand><1000Character, >'))
                        {
                            Caption = 'Total Tables', Comment = 'Nb. Tables';
                            ToolTip = 'Shows the total number of tables contained in the archive.', Comment = 'Affiche le nombre total de tables contenues dans l''archive.';
                            Editable = false;

                        }
                        field("Total Records"; Format(Rec."Total Records", 0, '<Sign><Integer Thousand><1000Character, >'))
                        {
                            Caption = 'Total Records', Comment = 'Nb. Enregistrements';
                            ToolTip = 'Shows the total number of records contained in the archive.', Comment = 'Affiche le nombre total d''enregistrements contenus dans l''archive.';
                            Editable = false;
                        }
                        field("Files Compressed Size (KB)"; Format(Rec."Files Compressed Size (KB)", 0, '<Sign><Integer Thousand><1000Character, >'))
                        {
                            Caption = 'Files Compressed Size (KB)', Comment = 'Taille compressée des fichiers (Ko)';
                            ToolTip = 'Shows the compressed size of the archive files, in KB.', Comment = 'Affiche la taille compressée des fichiers de l''archive, en Ko.';
                            Editable = false;
                        }
                        field("Compression Ratio (%)"; Rec."Compression Ratio (%)")
                        {
                            Editable = false;
                        }
                    }
                }
            }
            #endregion

            #region Step 4 Data Scope
            group(Step4)
            {
                Caption = 'Data Scope', Comment = 'Périmètre des données';
                InstructionalText = 'Review and modify the selection of table data to import.', Comment = 'Passer en revue la liste des tables a importer et modifier la selection si besoin.';
                Visible = Step4Visible;

                part(TableList; "TOO Pipou Import Tables Sub")
                {
                    SubPageLink = "Archive ID" = field("Archive ID"), "Import Completed" = const(false);
                }
            }
            #endregion

            #region Step 5 Import
            group(Step5)
            {
                Caption = 'Run import !', Comment = 'Lancer l''import !';
                InstructionalText = 'All parameters were set. You can review the information bellow. Click "Start Import" to launch the process of importing all data from the selected archive. Encountered errors and warnings will show once the process is finished.',
                        Comment = 'Tous les paramètres ont été saisis. Cliquez sur "Lancer l''import" pour demarrer le processus d''import. Les avertissements et erreurs rencontré pendant le traitement seront afficher à la fin du processus.';
                Visible = Step5Visible;

                group(Group51)
                {
                    Caption = 'Summary', Comment = 'Recapitulatif';

                    field("Import Company Name 2"; Rec."Import Destination Company")
                    {
                        Caption = 'Destination Company Name', Comment = 'Nom de la société destination';
                        Editable = false;
                    }
                    field(CompanyTotalTables; CompanyTotalTables)
                    {
                        Caption = 'Tables Selected', Comment = 'Nb. Tables sélectionnées';
                        ToolTip = 'Shows the number of tables selected for import.', Comment = 'Affiche le nombre de tables sélectionnées pour l''import.';
                        Editable = false;
                    }
                }
                group(Group52)
                {
                    Caption = 'Multithreading', Comment = 'Exécution parallèle';

                    field(MultiThreading; Rec."Number of Threads")
                    {
                        Caption = 'Number of Threads', Comment = 'Nombre de thread';
                        MaxValue = 6;
                        MinValue = 1;
                        NotBlank = true;
                    }
                }
            }
            #endregion

            #region Step 6 Result
            group(Step6)
            {
                Caption = 'Import finished', Comment = 'Import terminé';
                Visible = Step6Visible;

                field(ResultTxt; ResultTxt)
                {
                    ShowCaption = false;
                    Editable = false;
                    MultiLine = true;
                    StyleExpr = ResultStyle;
                    ToolTip = 'Shows the outcome of the import.', Comment = 'Affiche le résultat de l''import.';
                }
                group(Group61)
                {
                    Caption = 'Import log', Comment = 'Journal d''import';

                    field(WarnCount; WarnCount)
                    {
                        Caption = 'Warnings', Comment = 'Avertissements';
                        ToolTip = 'Shows the number of warnings logged by this import; click to open them.', Comment = 'Affiche le nombre d''avertissements journalisés par cet import ; cliquez pour les ouvrir.';
                        Editable = false;
                        StyleExpr = WarnStyle;

                        trigger OnDrillDown()
                        var
                            Logs: Record "TOO Pipou Import Log";
                        begin
                            ShowLogs(Logs.Status::Warning);
                        end;
                    }
                    field(ErrCount; ErrCount)
                    {
                        Caption = 'Errors', Comment = 'Erreurs';
                        ToolTip = 'Shows the number of errors logged by this import; click to open them.', Comment = 'Affiche le nombre d''erreurs journalisées par cet import ; cliquez pour les ouvrir.';
                        Editable = false;
                        StyleExpr = ErrStyle;

                        trigger OnDrillDown()
                        var
                            Logs: Record "TOO Pipou Import Log";
                        begin
                            ShowLogs(Logs.Status::Error);
                        end;
                    }
                }
                field(OpenArchiveCard; OpenArchiveCardLbl)
                {
                    ShowCaption = false;
                    Editable = false;
                    ToolTip = 'Opens the card of the imported archive, with its tables, files and threads.', Comment = 'Ouvre la fiche de l''archive importée, avec ses tables, fichiers et threads.';

                    trigger OnDrillDown()
                    var
                        Archive: Record "TOO Pipou Archive";
                    begin
                        if Archive.Get(Rec."Archive Name", Rec."Archive ID") then
                            Page.Run(Page::"TOO Pipou Archive Card", Archive);
                    end;
                }
            }
            #endregion
        }
    }

    #region Actions
    actions
    {
        area(Processing)
        {
            action(Back)
            {
                Caption = 'Previous', Comment = 'Précédent';
                ToolTip = 'Go back to the previous step of the import assistant.', Comment = 'Revenez à l''étape précédente de l''assistant d''import.';
                Enabled = BackEnable;
                Image = PreviousRecord;
                InFooterBar = true;

                trigger OnAction()
                begin
                    NextStep(true);
                end;
            }
            action(Next)
            {
                Caption = 'Next', Comment = 'Suivant';
                ToolTip = 'Go to the next step of the import assistant.', Comment = 'Passez à l''étape suivante de l''assistant d''import.';
                Enabled = NextEnable;
                Image = NextRecord;
                InFooterBar = true;

                trigger OnAction()
                begin
                    NextStep(false);
                end;
            }
            action(Finish)
            {
                Caption = 'Start Import 🚀', Comment = 'Lancer l''import 🚀';
                ToolTip = 'Start importing the data of the selected archive into the chosen company.', Comment = 'Lancez l''import des données de l''archive sélectionnée dans la société choisie.';
                Enabled = FinishEnable;
                Visible = not Step6Visible;
                InFooterBar = true;

                trigger OnAction()
                begin
                    PressedImport := true;
                    StartImport();
                    Step := 6;
                    EnableControls();
                    CurrPage.Update(false);
                end;
            }
            action(Done)
            {
                Caption = 'Close', Comment = 'Fermer';
                ToolTip = 'Close the import assistant.', Comment = 'Fermez l''assistant d''import.';
                Visible = Step6Visible;
                Image = Approve;
                InFooterBar = true;

                trigger OnAction()
                begin
                    CurrPage.Close();
                end;
            }
        }
    }
    #endregion

    procedure SetOpenAtStep(AtStep: Integer)
    begin
        OpenAtStep := AtStep;
        Step := OpenAtStep;
        EnableControls();
    end;

    trigger OnInit()
    begin
        if OpenAtStep > 0 then
            Step := OpenAtStep
        else
            Step := 1;
        EnableControls();
    end;

    trigger OnOpenPage()
    var
#if ONPREM
        Mgt: Codeunit "TOO Pipou Mgt.";
#endif
        ThreadMgt: Codeunit "TOO Pipou Threads Mgt.";
#if not ONPREM
        WriteInsideTryFunctionEnabled: Codeunit "TOO WriteInsideTryEnabled";
        WriteInTryMustBeEnabledErr: Label 'The service instance does not allow transaction inside TryFunction, this must be enabled to run this process.\Use Business Central Administration Shell to set this configuration :\Powershell:\Set-NavServerConfiguration InstanceName -KeyName DisableWriteInsideTryFunctions -KeyValue false \-\Restarting Business Central service is required after this change.', Comment = 'L''instance de service n''autorise pas les transactions dans une TryFunction, cette option doit être activée pour exécuter ce traitement.\Utilisez l''interface d''administration de Business Central pour modifier cette configuration :\Powershell:\Set-NavServerConfiguration InstanceName -KeyName DisableWriteInsideTryFunctions -KeyValue false \-\Le redémarrage du service Business Central est nécessaire après cette modification.';
#endif
    begin
#if not ONPREM
        if not WriteInsideTryFunctionEnabled.Run() then
            Error(WriteInTryMustBeEnabledErr);
        ThreadMgt.CheckThreadsRunning();
#endif
        if (Rec."Archive Name" <> '') then
            ArchiveName := Rec."Archive Name";
        // Reopening an archive already pointing to a company : it exists by now
        if Rec."Import Destination Company" <> '' then
            DestinationType := DestinationType::"Existing Company";
        EnableControls();
#if ONPREM
        // Version < 23 not supported for SQL Bulk, has different tablextension schema
        if Mgt.GetMajorBCVersion() >= 23 then
            ImportMethod := ImportMethod::"DotNet SqlBulkCopy";
#endif
    end;

    trigger OnAfterGetCurrRecord()
    var
        Archive: Record "TOO Pipou Archive";
    begin
        if (Step = 5) and PressedImport then
            // If import was pressed but Dialog closed, open the archive card
            if Archive.Get(Rec."Archive Name", Rec."Archive ID") then begin
                Page.RunModal(Page::"TOO Pipou Archive Card", Archive);
                CurrPage.Close();
            end;
    end;

    local procedure ShowStep1()
    begin
        Step1Visible := true;
        NextEnable := true;
    end;

    local procedure ShowStep2()
    begin
        Step2Visible := true;
        NextEnable := true;
        BackEnable := true;
    end;

    local procedure SetDestinationVisibility()
    begin
        NewCompanyVisible := DestinationType = DestinationType::"New Company";
        ExistingCompanyVisible := not NewCompanyVisible;
    end;

    /// <summary>An archive holding one company : set as the source and locked. Covers archives uploaded before this rule.</summary>
    local procedure SetSource()
    var
        PrevName: Text;
    begin
        SourceEditable := true;
        if IsNullGuid(Rec."Archive ID") or (Rec."Archive Name" = '') then
            exit;
        PrevName := Rec."Import Entity Name";
        SourceEditable := not Rec.SetSingleEntityAsSource();
        if Rec."Import Entity Name" <> PrevName then
            Rec.Modify();
    end;

    local procedure ShowStep3()
    begin
        SetSource();
        SetDestinationVisibility();
        Step3Visible := true;
        NextEnable := true;
        BackEnable := true;
    end;

    local procedure ShowStep4()
    begin
        if ImportMethod = ImportMethod::"DotNet SqlBulkCopy" then;
        Step4Visible := true;
        NextEnable := true;
        BackEnable := true;
    end;

    local procedure ShowStep5()
    var
        ArchiveTables: Record "TOO Pipou Archive Tables";
    begin
        // Refresh company total data size
        ArchiveTables.SetRange("Archive ID", Rec."Archive ID");
        ArchiveTables.SetRange("Select For Import", true);
        CompanyTotalTables := ArchiveTables.Count();

        Step5Visible := true;
        BackEnable := true;
        FinishEnable := true;
    end;

    local procedure NextStep(Backwards: Boolean)
    var
        ArchTables: Record "TOO Pipou Archive Tables";
    begin
        // Controls 2
        if (Step = 2) and not Backwards then
            if Rec."Archive Name" = '' then
                Error(SelectArchiveFirstErr);
        // Controls 3
        if (Step = 3) and not Backwards then
            if Rec."Import Destination Company" = '' then
                Error(SelectCompanyErr);
        // Control 4
        if (Step = 4) and not Backwards then begin
            ArchTables.SetRange("Select For Import", true);
            if ArchTables.IsEmpty() then
                Error(NoTableSelectErr);
        end;

        if Backwards then
            Step := Step - 1
        else
            Step := Step + 1;
        EnableControls();
    end;

    #region Launch Import
    local procedure StartImport()
    var
        Company: Record Company;
        Logs: Record "TOO Pipou Import Log";
        Import: Codeunit "TOO Pipou Import Multithreads";
        Elapsed: Duration;
        SuccessTxt: Label 'The archive %1 was imported into company %2 in %3, without warning nor error.', Comment = 'L''archive %1 a été importée dans la société %2 en %3, sans avertissement ni erreur.';
        WarningsTxt: Label 'The archive %1 was imported into company %2 in %3. Review the warnings below.', Comment = 'L''archive %1 a été importée dans la société %2 en %3. Consultez les avertissements ci-dessous.';
        ErrorsTxt: Label 'The import of archive %1 into company %2 finished in %3 with errors. Review them below, then run the import again for the files left.', Comment = 'L''import de l''archive %1 dans la société %2 s''est terminé en %3 avec des erreurs. Consultez-les ci-dessous, puis relancez l''import pour les fichiers restants.';
        CreatingCompanyMsg: Label 'Preparing empty company "%1"...', Comment = 'Préparation de la société vide "%1"...';
        Win: Dialog;
    begin
        // Create the destination company, empty (no setup data, the archive brings it)
        if DestinationType = DestinationType::"New Company" then begin
            if Company.Get(Rec."Import Destination Company") then
                Error(CompanyAlreadyExistsErr, Rec."Import Destination Company");
            Win.Open(StrSubstNo(CreatingCompanyMsg, Rec."Import Destination Company"));
            Company.Init();
            Company.Name := Rec."Import Destination Company";
            Company.Insert(true);
            Win.Close();
            Rec.DeleteData := true;
        end;

        Rec."Import Use SQL Bulk" := (ImportMethod = ImportMethod::"DotNet SqlBulkCopy");
        Rec.Modify();
        StartDT := CurrentDateTime;
        Import.MultiThreadImport(Rec, true);
        Elapsed := CurrentDateTime - StartDT;
        SelectLatestVersion(); // clear instance cache : the logs were written by other sessions
        SetLogFilter(Logs);
        Logs.SetRange(Status, Logs.Status::Warning);
        WarnCount := Logs.Count();
        Logs.SetRange(Status, Logs.Status::Error);
        ErrCount := Logs.Count();

        WarnStyle := 'Standard';
        ErrStyle := 'Standard';
        case true of
            ErrCount > 0:
                begin
                    ResultTxt := StrSubstNo(ErrorsTxt, Rec."Archive Name", Rec."Import Destination Company", Elapsed);
                    ResultStyle := 'Unfavorable';
                    ErrStyle := 'Unfavorable';
                    if WarnCount > 0 then
                        WarnStyle := 'Attention';
                end;
            WarnCount > 0:
                begin
                    ResultTxt := StrSubstNo(WarningsTxt, Rec."Archive Name", Rec."Import Destination Company", Elapsed);
                    ResultStyle := 'Attention';
                    WarnStyle := 'Attention';
                end;
            else begin
                ResultTxt := StrSubstNo(SuccessTxt, Rec."Archive Name", Rec."Import Destination Company", Elapsed);
                ResultStyle := 'Favorable';
            end;
        end;
    end;

    /// <summary>Logs of the import just run : same archive, written since it started.</summary>
    local procedure SetLogFilter(var Logs: Record "TOO Pipou Import Log")
    begin
        Logs.SetRange("Archive ID", Rec."Archive ID");
        Logs.SetFilter(SystemCreatedAt, '>=%1', StartDT);
    end;

    local procedure ShowLogs(Status: Option)
    var
        Logs: Record "TOO Pipou Import Log";
    begin
        SetLogFilter(Logs);
        Logs.SetRange(Status, Status);
        Page.Run(Page::"TOO Pipou Import Logs", Logs);
    end;
    #endregion

    local procedure EnableControls()
    begin
        ResetControls();
        case Step of
            1:
                ShowStep1();
            2:
                ShowStep2();
            3:
                ShowStep3();
            4:
                ShowStep4();
            5:
                ShowStep5();
            6:
                Step6Visible := true; // import done : only the Close button is left
        end;
    end;

    local procedure ResetControls()
    begin
        Step1Visible := false;
        Step2Visible := false;
        Step3Visible := false;
        Step4Visible := false;
        Step5Visible := false;
        Step6Visible := false;
        NextEnable := false;
        BackEnable := false;
        FinishEnable := false;
    end;

    var
        BackEnable: Boolean;
        ExistingCompanyVisible: Boolean;
        FinishEnable: Boolean;
        NewCompanyVisible: Boolean;
        NextEnable: Boolean;
        PressedImport: Boolean;
        SourceEditable: Boolean;
        Step1Visible: Boolean;
        Step2Visible: Boolean;
        Step3Visible: Boolean;
        Step4Visible: Boolean;
        Step5Visible: Boolean;
        Step6Visible: Boolean;
        StartDT: DateTime;
        CompanyTotalTables: Integer;
        ErrCount: Integer;
        WarnCount: Integer;
        OpenAtStep: Integer;
        Step: Integer;
        CompanyAlreadyExistsErr: Label 'Company %1 already exists. Choose another name or select the destination type "Existing Company".', Comment = 'La société %1 existe déjà. Choisissez un autre nom ou sélectionnez le type de destination "Société existante".';
        CompanyDoesNotExistErr: Label 'Company %1 does not exist. Select the destination type "New Company" to create it.', Comment = 'La société %1 n''existe pas. Sélectionnez le type de destination "Nouvelle société" pour la créer.';
        NoTableSelectErr: Label 'You must select at least one table to import data from.', Comment = 'Vous devez sélectionner au moins une table pour importer des données.';
        SelectArchiveFirstErr: Label 'You must select an archive file to import data from.', Comment = 'Vous devez sélectionner un fichier d''archive à partir duquel importer des données.';
        SelectCompanyErr: Label 'You must select the destination company to import data to.', Comment = 'Vous devez sélectionner la société de destination vers laquelle importer les données.';
        OrLbl: Label '---- OR ----', Comment = '---- OU ----';
        SelectExistingFileLbl: Label 'Select existing uploaded file :', Comment = 'Sélectionner un fichier téléversé existant :';
        UploadNewFileLbl: Label 'Upload a new file', Comment = 'Téléverser une Archive';
        OpenArchiveCardLbl: Label 'Open the archive card', Comment = 'Ouvrir la fiche de l''archive';
        DestinationType: Option "New Company","Existing Company";
        ImportMethod: Option "AL Record.Insert","DotNet SqlBulkCopy";
        ArchiveName: Text;
        ErrStyle: Text;
        ResultStyle: Text;
        ResultTxt: Text;
        WarnStyle: Text;
}