page 51008 "TOO Pipou Export Asst. Setup"
{
    ApplicationArea = All;
    Caption = 'Assisted company data export', Comment = 'Export données société assisté';
    PageType = NavigatePage;
    RefreshOnActivate = true;
    SourceTable = "TOO Pipou Archive"; // not temporary to allow catch of OnAfterGetRecord when the window dialog is closed
    UsageCategory = Lists;

    layout
    {
        area(Content)
        {
            // *** Top Banner ***
            #region Step 1 Intro
            group(Step1)
            {
                Caption = '', Locked = true;
                InstructionalText = '', Locked = true;
                Visible = Step1Visible;

                group(Group10)
                {
                    Caption = 'Let''s Go', Comment = 'C''est parti';
                    InstructionalText = 'Welcome to the Pipou Company data export wizard. Fill in the informations at each step until you see the “Start Export” button.', Comment = 'Bienvenue dans l''assistant d''export de données sociétés. Remplissez les informations à chaque étape jusqu''à voir le bouton "Lancer l''export".';
                    //
                }
                group(Group11)
                {
                    Caption = '', Locked = true;
                    InstructionalText = 'The export process will start once you press Finish in last step.', Comment = 'Le processus d''export débutera après avoir cliquer sur le bouton "Terminer" en dermière étape.';
                }
                group(Group12)
                {
                    Caption = 'Click on "Next" to begin.', Comment = 'Cliquer sur "Suivant" pour commencer.';
                    InstructionalText = '', Locked = true;
                }
            }
            #endregion
            #region Step2 Company
            group(Step2)
            {
                Caption = 'Companies', Comment = 'Choix des sociétés';
                InstructionalText = 'Tick the companies to export data from. Several companies go into one archive : their tables are compressed together.', Comment = 'Cochez les sociétés dont exporter les données. Plusieurs sociétés vont dans une seule archive : leurs tables sont compressées ensemble.';
                Visible = Step2Visible;

                part(Companies; "TOO Pipou Export Companies")
                {
                    UpdatePropagation = Both;
                }
            }
            #endregion
            #region Step 3 Data
            group(Step3)
            {
                Caption = 'Data to export', Comment = 'Choix des données à exporter';
                InstructionalText = 'Specify what table to export and how to handle classified data.', Comment = 'Spécifier quelle table exporter et comment gérer les données classifiées.';
                Visible = Step3Visible;

                field(ClassifiedDataHandling; ClassifiedDataHandling)
                {
                    Caption = 'Classified Data Handling', Comment = 'Traitement des données sensibles';
                    OptionCaption = 'Keep,Empty', Comment = 'Conserver,Vider';
                    ToolTip = 'Specifies how to handle data such as name and email whose DataClassification is CustomerContent.', Comment = 'Spécifie comment traiter les données telles que le nom et l''e-mail dont la classification (DataClassification) est CustomerContent.';
                }
                field(IncludeGlobalData; IncludeGlobalData)
                {
                    Caption = 'Include Global data', Comment = 'Inclure données globales';
                    ToolTip = 'Specifies whether tables that are not per company (users, permission sets, profiles, personalizations...) are exported.', Comment = 'Spécifie si les tables communes à toutes les sociétés (utilisateurs, ensembles d''autorisations, profils, personnalisations...) sont exportées.';
                }
                field(IncludeLogsTables; IncludeLogsTables)
                {
                    Caption = 'Include Logs tables', Comment = 'Inclure les logs';
                    ToolTip = 'Specifies whether tables whose name contains "log" (such as the job queue log entries) are exported. Skipping them reduces file size and speeds up export for simple scenarios.', Comment = 'Spécifie si les tables dont le nom contient « log » (comme le journal de la file d''attente des tâches) sont exportées. Les ignorer réduit la taille du fichier et accélère l''export.';
                }
                field(IncludeArchiveTables; IncludeArchiveTables)
                {
                    Caption = 'Include Archives tables', Comment = 'Inclure les archives';
                    ToolTip = 'Specifies whether tables whose name contains "archive" (workflow event archives, purchase and sales document archives) are exported. Skipping them reduces file size and speeds up export for simple or test scenarios.', Comment = 'Spécifie si les tables dont le nom contient « archive » (archives d''événements de workflow, archives de documents d''achat et de vente) sont exportées. Les ignorer réduit la taille du fichier et accélère l''export.';
                }
            }
            #endregion

            #region Step 4 Tables
            group(Step4)
            {
                Caption = 'Tables to export', Comment = 'Tables a exporter';
                InstructionalText = 'Review and modify the list of table data to export.', Comment = 'Passer en revue la liste des tables a exporter et modifier la liste si besoin.';
                Visible = Step4Visible;

                part(TableList; "TOO Pipou Export Tables Sub")
                {
                    UpdatePropagation = Both;
                }
            }
            #endregion

            #region Step 5 Format
            group(Step5)
            {
                Caption = 'File Format', Comment = 'Format du fichier';
                InstructionalText = 'Specify the data format options and compression method. Default option are the best suited for most case.', Comment = 'Spécifiez les options de format de données et la méthode de compression. Les options par défaut sont optimales dans la plupart des cas.';
                Visible = Step5Visible;

                group(CompLevel)
                {
                    ShowCaption = false;
                    Visible = LevelVisible;

                    field(CompressionLevel; CompressionLevel)
                    {
                        Caption = 'Compression level', Comment = 'Niveau de compression';
                        ToolTip = 'Specifies the trade-off between export time and archive size. Fast and Medium archives can be imported anywhere, a High archive only on-premises (LibBSC).', Comment = 'Spécifie le compromis entre la durée de l''export et la taille de l''archive. Les archives Rapide et Moyen sont importables partout, une archive Élevé uniquement on-premise (LibBSC).';
#if not ONPREM
                        ValuesAllowed = Fast, Medium;
#endif

                        trigger OnValidate()
                        begin
                            ApplyLevel();
                        end;
                    }
                    group(OnPremOnly)
                    {
                        ShowCaption = false;
                        Visible = OnPremOnlyVisible;

                        field(OnPremOnlyWarning; OnPremOnlyLbl)
                        {
                            ToolTip = 'Warns that the High level uses LibBSC, an executable that exists on-premises only : the archive cannot be imported online.', Comment = 'Avertit que le niveau Élevé utilise LibBSC, un exécutable disponible uniquement on-premise : l''archive ne peut pas être importée en ligne.';
                            Editable = false;
                            ShowCaption = false;
                            Style = Unfavorable;
                        }
                    }
                    field(FastInfo; FastLbl)
                    {
                        ToolTip = 'Describes the Fast compression level: Gzip with dictionaries and column codecs, fastest export, importable anywhere.', Comment = 'Décrit le niveau de compression Rapide : Gzip avec dictionnaires et codecs de colonnes, export le plus rapide, importable partout.';
                        Editable = false;
                        ShowCaption = false;
                        MultiLine = true;
                    }
                    field(MediumInfo; MediumLbl)
                    {
                        ToolTip = 'Describes the Medium compression level: zStandard with dictionaries and column codecs, smaller archive, importable anywhere.', Comment = 'Décrit le niveau de compression Moyen : zStandard avec dictionnaires et codecs de colonnes, archive plus petite, importable partout.';
                        Editable = false;
                        ShowCaption = false;
                        MultiLine = true;
                    }
#if ONPREM
                    field(HighInfo; HighLbl)
                    {
                        ToolTip = 'Describes the High compression level: zStandard level 19 and LibBSC with dictionaries and column codecs, smallest archive, slowest, on-premises only.', Comment = 'Décrit le niveau de compression Élevé : zStandard niveau 19 et LibBSC avec dictionnaires et codecs de colonnes, archive la plus petite, le plus lent, on-premise uniquement.';
                        Editable = false;
                        ShowCaption = false;
                        MultiLine = true;
                    }
#endif
                }
                field(ShowManualOptions; ShowManualOptions)
                {
                    Caption = 'Set the format manually', Comment = 'Définir le format manuellement';
                    ToolTip = 'Specifies whether the compression method and the data options are chosen by hand instead of being set by the compression level.', Comment = 'Spécifie si la méthode de compression et les options de données sont choisies à la main plutôt que fixées par le niveau de compression.';

                    trigger OnValidate()
                    begin
                        // Back to automatic : the level is shown again and sets every option
                        if not ShowManualOptions then
                            ApplyLevel();
                        EnableFormatControls();
                    end;
                }
                group(Manual)
                {
                    Caption = 'Advanced Options', Comment = 'Options avancées';
                    Visible = ShowManualOptions;

                    field(PreferedCompressionMode; PreferedCompressionMode)
                    {
                        Caption = 'Prefered compression method', Comment = 'Méthode de compression préférée';
                        ToolTip = 'Specifies the compression of the data files: Gzip and zStandard can be read online, zStandard compresses better than Gzip, LibBSC compresses most but imports slower and is on-premises only.', Comment = 'Spécifie la compression des fichiers de données : Gzip et zStandard sont lisibles en ligne, zStandard compresse mieux que Gzip, LibBSC compresse le plus mais ralentit l''import et n''existe qu''en on-premise.';
#if ONPREM
                        ValuesAllowed = None, Gzip, zStandard, libbsc, "Auto (On-Premise)";
#else
                        ValuesAllowed = None, Gzip, zStandard;
#endif

                        trigger OnValidate()
                        begin
                            EnableFormatControls();
                        end;
                    }
                    group(ManualLevel)
                    {
                        // A group : the visibility of a lone field is not refreshed when the method changes
                        ShowCaption = false;
                        Visible = ManualLevelVisible;

                        field(ManualCompressionLevel; CompressionLevel)
                        {
                            Caption = 'zStandard level', Comment = 'Niveau zStandard';
                            ToolTip = 'Specifies the zStandard effort: Fast, Medium or High. A higher level gives a smaller archive but a slower export; the import speed is not affected.', Comment = 'Spécifie l''effort de zStandard : Rapide, Moyen ou Élevé. Un niveau plus élevé donne une archive plus petite mais un export plus lent ; la vitesse d''import n''est pas affectée.';
                        }
                    }
                    field(CloudCompatible; CloudCompatibleTxt)
                    {
                        Caption = 'Cloud compatible', Comment = 'Compatible cloud';
                        Editable = false;
                        StyleExpr = CloudCompatibleStyle;
                        ToolTip = 'Specifies whether the archive produced with these options can be imported in an online (SaaS) environment : anything but LibBSC.', Comment = 'Spécifie si l''archive produite avec ces options peut être importée dans un environnement en ligne (SaaS) : tout sauf LibBSC.';
                    }
                    field(IncludeAuditFields; IncludeAuditFields)
                    {
                        Caption = 'Include Audit Fields', Comment = 'Inclure champs d''audit';
                        ToolTip = 'Specifies whether audit fields (SystemCreatedAt/By, SystemModifiedAt/By) are exported; they can only be imported on-premises through SQL.', Comment = 'Spécifie si les champs d''audit (SystemCreatedAt/By, SystemModifiedAt/By) sont exportés ; ils ne peuvent être importés qu''en on-premise via SQL.';
                    }
                    field(EnableDict; EnableDict)
                    {
                        Caption = 'Enable Dictionnary Generation', Comment = 'Activer la génération de dictionnaire';
                        ToolTip = 'Specifies whether fields with many foreign key references are exported as a separate dictionary, replacing values by an index. This speeds up import, can reduce file size, and only Code or Text primary key fields qualify.', Comment = 'Spécifie si les champs référencés par de nombreuses clés étrangères sont exportés dans un dictionnaire séparé, les valeurs étant remplacées par un index. Cela accélère l''import et peut réduire la taille des fichiers ; seuls les champs de clé primaire de type Code ou Texte sont concernés.';
                    }
                    field(EnableCodecs; EnableCodecs)
                    {
                        Caption = 'Enable Column Codecs', Comment = 'Activer les codecs de colonnes';
                        ToolTip = 'Specifies whether columns are encoded with the CARC codecs (varint, delta, front coding, table dictionaries, same-as) before compression. The archive is about 15% smaller, the export barely slower.', Comment = 'Spécifie si les colonnes sont encodées avec les codecs CARC (varint, delta, front coding, dictionnaires de table, same-as) avant compression. L''archive est environ 15% plus petite, l''export à peine plus lent.';
                    }
                    field(MaxChunkSizeOption; MaxChunkSizeOption)
                    {
                        Caption = 'Max. Chunk size in MB', Comment = 'Taille max. du bloc en Mo';
                        OptionCaption = '50 MB,75 MB,100 MB,150 MB,200 MB', Comment = '50 Mo,75 Mo,100 Mo,150 Mo,200 Mo';
                        ToolTip = 'Specifies the maximum data size before it is compressed and a new file is created; a larger chunk uses more RAM but may slightly improve compression.', Comment = 'Spécifie la taille maximale des données avant leur compression et la création d''un nouveau fichier ; un bloc plus grand consomme plus de RAM mais peut légèrement améliorer la compression.';

                        trigger OnValidate()
                        begin
                            case MaxChunkSizeOption of
                                MaxChunkSizeOption::"50 MB":
                                    MaxChunkSize := 50 * 1024 * 1024;
                                MaxChunkSizeOption::"75 MB":
                                    MaxChunkSize := 75 * 1024 * 1024;
                                MaxChunkSizeOption::"100 MB":
                                    MaxChunkSize := 100 * 1024 * 1024;
                                MaxChunkSizeOption::"150 MB":
                                    MaxChunkSize := 150 * 1024 * 1024;
                                MaxChunkSizeOption::"200 MB":
                                    MaxChunkSize := 200 * 1024 * 1024;
                            end;
                        end;
                    }
                    field(BlobMaxSizeOption; BlobMaxSizeOption)
                    {
                        Caption = 'Max. Allowed Blob Size', Comment = 'Taille max. autorisée Blob';
                        OptionCaption = '5 MB,10 MB,25 MB,50 MB', Comment = '5 Mo,10 Mo,25 Mo,50 Mo';
                        ToolTip = 'Specifies the maximum Blob size exported; larger Blobs are exported as empty.', Comment = 'Spécifie la taille maximale des champs Blob exportés ; les Blob plus volumineux sont exportés vides.';

                        trigger OnValidate()
                        begin
                            case BlobMaxSizeOption of
                                BlobMaxSizeOption::"5 MB":
                                    BlobMaxSize := 5 * 1024 * 1024;
                                BlobMaxSizeOption::"10 MB":
                                    BlobMaxSize := 10 * 1024 * 1024;
                                BlobMaxSizeOption::"25 MB":
                                    BlobMaxSize := 25 * 1024 * 1024;
                                BlobMaxSizeOption::"50 MB":
                                    BlobMaxSize := 50 * 1024 * 1024;
                            end;
                        end;
                    }
                }
            }
            #endregion

            #region Step 6 Export

            group(Step6)
            {
                Caption = 'Run the export !', Comment = 'Lancer l''export !';
                InstructionalText = 'All parameters were set. You can review the information bellow. Click "Start Export" to launch the process of exporting all data in a file. The file will be downloaded in you your user downlaod folder once finished.',
                        Comment = 'Tous les paramètres ont été saisis. Cliquez sur "Lancer l''export" pour demarrer le processus d''export. Le fichier sera telecharger automatiquement dans votre repertoire Download en fin de traitement.';
                Visible = Step6Visible;

                group(Group61)
                {
                    Caption = 'Summary', Comment = 'Recapitulatif';

                    field("Export Companies"; ExportCompaniesTxt)
                    {
                        Caption = 'Companies', Comment = 'Sociétés';
                        ToolTip = 'Shows the names of the companies selected for export.', Comment = 'Affiche les noms des sociétés sélectionnées pour l''export.';
                        Editable = false;
                        MultiLine = true;
                    }
                    field(ClassifiedDataHandling2; Rec.ClassifiedDataHandling)
                    {
                        Caption = 'Classified Data Handling', Comment = 'Traitement des données sensibles';
                        Editable = false;
                    }
                    field(NoTables; CompanyTotalTables)
                    {
                        Caption = 'Total Number of Tables', Comment = 'Nombre total de tables';
                        ToolTip = 'Shows the total number of tables selected for export.', Comment = 'Affiche le nombre total de tables sélectionnées pour l''export.';
                        Editable = false;
                    }
                    field(NoRecs; CompanyTotalRecords)
                    {
                        Caption = 'Total Number of Records', Comment = 'Nombre total d''enregistrements';
                        ToolTip = 'Shows the total number of records in the tables selected for export.', Comment = 'Affiche le nombre total d''enregistrements des tables sélectionnées pour l''export.';
                        Editable = false;
                    }
                }
                group(Group62)
                {
                    Caption = 'Multithreading', Comment = 'Exécution parallèle';

                    field(MultiThreading; TempArchive."Number of Threads")
                    {
                        Caption = 'Number of Threads', Comment = 'Nombre de thread';
                        ToolTip = 'Specifies the number of parallel threads used to export the data.', Comment = 'Spécifie le nombre de threads parallèles utilisés pour exporter les données.';
                        MaxValue = 6;
                        MinValue = 1;
                        NotBlank = true;
                    }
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
                ToolTip = 'Go back to the previous step of the export assistant.', Comment = 'Revenez à l''étape précédente de l''assistant d''export.';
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
                ToolTip = 'Go to the next step of the export assistant.', Comment = 'Passez à l''étape suivante de l''assistant d''export.';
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
                Caption = 'Start Export 🚀', Comment = 'Lancer l''export 🚀';
                ToolTip = 'Create the archive metadata and start exporting the data of the selected companies, then open the archive list.', Comment = 'Créez les métadonnées de l''archive et lancez l''export des données des sociétés sélectionnées, puis ouvrez la liste des archives.';
                Enabled = FinishEnable;
                InFooterBar = true;

                trigger OnAction()
                begin
                    PressedExport := true;
                    StartExport();
                    Rec.SetRange("Archive ID", TempArchive."Archive ID");
                    Rec.FindFirst();
                    Page.Run(Page::"TOO Pipou Archives", Rec);
                    CurrPage.Close();
                end;
            }
        }
    }
    #endregion

    trigger OnInit()
    begin
        Step := 1;
        EnableControls();
        ArchiveGUID := CreateGuid();
        TempArchive."Archive ID" := ArchiveGUID;
        Rec.Init();
        Rec."Archive ID" := ArchiveGUID;
        TempArchive."Number of Threads" := 2;
        TempArchive.Insert();
        // Init Default option
        BlobMaxSize := 50 * 1024 * 1024; // 50 Mb
        BlobMaxSizeOption := BlobMaxSizeOption::"50 MB";
        Rec.ClassifiedDataHandling := Rec.ClassifiedDataHandling::Keep;
        CompressionLevel := CompressionLevel::Medium;
        ApplyLevel();
    end;

    trigger OnOpenPage()
    var
        ThreadMgt: Codeunit "TOO Pipou Threads Mgt.";
        WriteInsideTryFunctionEnabled: Codeunit "TOO WriteInsideTryEnabled";
        WriteInTryMustBeEnabledErr: Label 'The service instance does not allow transaction inside TryFunction, this must be enabled to run this process.\Use Business Central Administration Shell to set this configuration :\Powershell:\Set-NavServerConfiguration InstanceName -KeyName DisableWriteInsideTryFunctions -KeyValue false \-\Restarting Business Central service is required after this change.', Comment = 'L''instance de service n''autorise pas les transactions dans une TryFunction, cette option doit être activée pour exécuter ce traitement.\Utilisez l''interface d''administration de Business Central pour modifier cette configuration :\Powershell:\Set-NavServerConfiguration InstanceName -KeyName DisableWriteInsideTryFunctions -KeyValue false \-\Le redémarrage du service Business Central est nécessaire après cette modification.';
    begin
        if not WriteInsideTryFunctionEnabled.Run() then
            Error(WriteInTryMustBeEnabledErr);
        ThreadMgt.CheckThreadsRunning();
        CurrPage.Companies.Page.LoadCompanies();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        if (Step = 6) and PressedExport then begin
            // If export was pressed but Dialog closed, open the archive card
            Rec.SetRange("Archive ID", TempArchive."Archive ID");
            if Rec.FindFirst() then begin
                Page.RunModal(Page::"TOO Pipou Archive Card", Rec);
                CurrPage.Close();
            end;
        end;
    end;

    local procedure IsOnPremCompression(): Boolean
    begin
        exit(PreferedCompressionMode in [PreferedCompressionMode::"Auto (On-Premise)", PreferedCompressionMode::libbsc]); // LibBSC : an exe, on-premises only
    end;

    /// <summary>
    /// Applies the compression method and the data options behind the chosen level :
    ///   Fast   : Gzip everywhere, dictionaries, column codecs
    ///   Medium : zStandard everywhere (pure AL fast online, level 15 on-premises), dictionaries, column codecs
    ///   High   : zStandard level 19 + LibBSC (on-premises only), dictionaries, column codecs
    /// </summary>
    local procedure ApplyLevel()
    begin
#if not ONPREM
        // High needs LibBSC (an exe) : on-premises only
        if CompressionLevel = CompressionLevel::High then
            CompressionLevel := CompressionLevel::Medium;
#endif
        case CompressionLevel of
            CompressionLevel::Fast:
                PreferedCompressionMode := PreferedCompressionMode::Gzip;
            CompressionLevel::Medium:
                PreferedCompressionMode := PreferedCompressionMode::zStandard;
            else
                PreferedCompressionMode := PreferedCompressionMode::"Auto (On-Premise)";
        end;
        EnableDict := true;
        EnableCodecs := true; // every level : measured ~4 % of export time for ~15 % of archive size
        if IsOnPremCompression() then begin
            MaxChunkSize := 150 * 1024 * 1024; // below the 200 MB block of bsc
            MaxChunkSizeOption := MaxChunkSizeOption::"150 MB";
        end else begin
            MaxChunkSize := 200 * 1024 * 1024;
            MaxChunkSizeOption := MaxChunkSizeOption::"200 MB";
        end;
#if ONPREM
        // Only the on-premises SQL import restores them, any other import skips them : kept whatever the level
        IncludeAuditFields := true;
#else
        IncludeAuditFields := false;
#endif
        EnableFormatControls();
    end;

    /// <summary>What the archive shows as its compression : the level, or Manual. Travels in carc.json, so not translated.</summary>
    local procedure CompressionPresetName(): Text[30]
    var
        FastTok: Label 'Fast', Locked = true;
        HighTok: Label 'High', Locked = true;
        ManualTok: Label 'Manual', Locked = true;
        MediumTok: Label 'Medium', Locked = true;
    begin
        if ShowManualOptions then
            exit(ManualTok);
        case CompressionLevel of
            CompressionLevel::Fast:
                exit(FastTok);
            CompressionLevel::Medium:
                exit(MediumTok);
        end;
        exit(HighTok);
    end;

    /// <summary>Visibility of the compression levels and the cloud compatibility of the current options.</summary>
    local procedure EnableFormatControls()
    var
        NoLbl: Label 'No', Comment = 'Non';
        YesLbl: Label 'Yes', Comment = 'Oui';
    begin
        LevelVisible := not ShowManualOptions;
        OnPremOnlyVisible := LevelVisible and IsOnPremCompression();
        // Manual : the level only tunes zStandard (LibBSC has a single setting)
        ManualLevelVisible := PreferedCompressionMode in [PreferedCompressionMode::zStandard, PreferedCompressionMode::"Auto (On-Premise)"];
        // An online environment reads everything but LibBSC (an exe)
        CloudCompatible := PreferedCompressionMode in [PreferedCompressionMode::None, PreferedCompressionMode::Gzip, PreferedCompressionMode::zStandard, PreferedCompressionMode::"Auto (Cloud)"];
        if CloudCompatible then begin
            CloudCompatibleTxt := YesLbl;
            CloudCompatibleStyle := 'Favorable';
        end else begin
            CloudCompatibleTxt := NoLbl;
            CloudCompatibleStyle := 'Unfavorable';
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

    local procedure ShowStep3()
    begin
        Step3Visible := true;
        NextEnable := true;
        BackEnable := true;
    end;

    local procedure ShowStep4()
    var
        CurrentSetup: Text;
    begin
        // Regenerate the list whenever a step 2/3 parameter that drives it has changed
        CurrentSetup := StrSubstNo('%1|%2|%3|%4', ExportCompaniesTxt, IncludeGlobalData, IncludeLogsTables, IncludeArchiveTables);
        if CurrentSetup <> TableListSetup then begin
            TempArchiveTables.Reset();
            TempArchiveTables.DeleteAll();
            TempArchiveTableFields.Reset();
            TempArchiveTableFields.DeleteAll();
            CreateTablesLists();
            TableListSetup := CurrentSetup;
        end;

        Step4Visible := true;
        NextEnable := true;
        BackEnable := true;
    end;

    local procedure ShowStep5()
    begin
        Step5Visible := true;
        NextEnable := true;
        BackEnable := true;
    end;

    local procedure ShowStep6()
    begin
        // Refresh company total data size
        TempArchiveTables.SetFilter("No. of Records", '>0');
        CompanyTotalTables := TempArchiveTables.Count();
        CompanyTotalRecords := 0;
        TempArchiveTables.CalcSums("No. of Records");
        CompanyTotalRecords += TempArchiveTables."No. of Records";

        Step6Visible := true;
        BackEnable := true;
        FinishEnable := true;
    end;

    local procedure NextStep(Backwards: Boolean)
    var
        Name: Text;
        NoCompanyErr: Label 'Tick at least one company to export data from.', Comment = 'Cochez au moins une société dont exporter les données.';
    begin
        if (Step = 2) and not Backwards then begin
            CurrPage.Companies.Page.GetSelected(ExportCompanies);
            if ExportCompanies.Count() = 0 then
                Error(NoCompanyErr);
            ExportCompanyName := CopyStr(ExportCompanies.Get(1), 1, MaxStrLen(ExportCompanyName));
            ExportCompaniesTxt := '';
            foreach Name in ExportCompanies do
                if ExportCompaniesTxt = '' then
                    ExportCompaniesTxt := Name
                else
                    ExportCompaniesTxt += ', ' + Name;
        end;
        if Backwards then
            Step := Step - 1
        else
            Step := Step + 1;
        EnableControls();
    end;

    #region Gen.Tables
    local procedure CreateTablesLists()
    var
        TableMeta: Record "Table Metadata";
#if ONPREM
        TableInfo: Record "Table Information";
        GlobalTableMeta: Record "Table Metadata";
        GlobalTableInfo: Record "Table Information";
#else
        RecRef: RecordRef;
#endif
        Win: Dialog;
        I: Integer;
        TableNo: Integer;
        Name: Text;
        RowsByTable: Dictionary of [Integer, Integer];
#if ONPREM
        RemovedTables: Dictionary of [Integer, Boolean];
#endif
    begin
        Win.Open('Generating table and field definition list... \#1########');
        Clear(UnreadableTables);

        // Records per table, summed over the ticked companies : shared tables (DataPerCompany = false) count once
#if ONPREM
        // === ON-PREMISES: Use Table Information (faster record count) ===
        // Table Information lists the SQL tables, removed ones included (their data stays in the database) : they
        // are left out before anything opens them
        LoadRemovedTables(RemovedTables);
        FilterTableInfo(TableMeta, not IncludeLogsTables, not IncludeArchiveTables, true, false);
        foreach Name in ExportCompanies do begin
            TableInfo.Reset();
            TableInfo.SetLoadFields("No. of Records", "Table No.", "Table Name");
            TableInfo.SetRange("Company Name", Name);
            TableInfo.SetFilter("Table No.", TableMeta.GetFilter(ID));
            TableInfo.SetFilter("Table Name", TableMeta.GetFilter(Name));
            if TableInfo.FindSet() then
                repeat
                    if not RemovedTables.ContainsKey(TableInfo."Table No.") then begin
                        if TableInfo."No. of Records" > 0 then
                            CheckReadPermission(TableInfo."Table No.", Name);
                        AddRows(RowsByTable, TableInfo."Table No.", TableInfo."No. of Records");
                    end;
                until TableInfo.Next() = 0;
        end;
        if IncludeGlobalData then begin
            // Global tables have no company SQL prefix : Table Information lists them with a blank Company Name
            FilterTableInfo(GlobalTableMeta, not IncludeLogsTables, not IncludeArchiveTables, false, true);
            GlobalTableInfo.SetLoadFields("No. of Records", "Table No.", "Table Name");
            GlobalTableInfo.SetRange("Company Name", '');
            GlobalTableInfo.SetFilter("Table No.", GlobalTableMeta.GetFilter(ID));
            GlobalTableInfo.SetFilter("Table Name", GlobalTableMeta.GetFilter(Name));
            if GlobalTableInfo.FindSet() then
                repeat
                    if not RemovedTables.ContainsKey(GlobalTableInfo."Table No.") then begin
                        if GlobalTableInfo."No. of Records" > 0 then
                            CheckReadPermission(GlobalTableInfo."Table No.", '');
                        AddRows(RowsByTable, GlobalTableInfo."Table No.", GlobalTableInfo."No. of Records");
                    end;
                until GlobalTableInfo.Next() = 0;
        end;
#else
        // === CLOUD / SaaS: Use Table Metadata (only supported option) ===
        FilterTableInfo(TableMeta, not IncludeLogsTables, not IncludeArchiveTables, true, IncludeGlobalData);
        TableMeta.SetFilter(ObsoleteState, '%1|%2', TableMeta.ObsoleteState::No, TableMeta.ObsoleteState::Pending);
        TableMeta.SetFilter(ID, '<%1', 2000000000);
        if TableMeta.FindSet() then
            repeat
                foreach Name in ExportCompanies do
                    // A shared table holds the same rows in every company : counted once
                    if TableMeta.DataPerCompany or (Name = ExportCompanies.Get(1)) then
                        // Count() of a table the user cannot read throws : checked first
                        if CheckReadPermission(TableMeta.ID, Name) then begin
                            RecRef.Open(TableMeta.ID, false, Name);
                            AddRows(RowsByTable, TableMeta.ID, RecRef.Count());
                            RecRef.Close();
                        end;
            until TableMeta.Next() = 0;
#endif
        CompanyTotalTables := RowsByTable.Count();
        foreach TableNo in RowsByTable.Keys() do begin
            // The export reads a table in every ticked company : unreadable in one = left out entirely
            if not UnreadableTables.ContainsKey(TableNo) then
                StoreTableAndFields(TableNo, RowsByTable.Get(TableNo));
            I += 1;
            Win.Update(1, Rec.ProgressBar(I / CompanyTotalTables));
        end;
        AddMediaTables();
        if IncludeGlobalData then
            AddUserTables();
        CurrPage.TableList.Page.SetTempTables(TempArchiveTables);
        CurrPage.TableList.Page.SetTempFields(TempArchiveTableFields);
        Win.Close();
        ShowUnreadableTables();
    end;

#if ONPREM
    /// <summary>Tables marked ObsoleteState = Removed : no longer part of the schema, never exported.</summary>
    local procedure LoadRemovedTables(var RemovedTables: Dictionary of [Integer, Boolean])
    var
        TableMeta: Record "Table Metadata";
    begin
        TableMeta.SetLoadFields(ID);
        TableMeta.SetRange(ObsoleteState, TableMeta.ObsoleteState::Removed);
        if TableMeta.FindSet() then
            repeat
                RemovedTables.Set(TableMeta.ID, true);
            until TableMeta.Next() = 0;
    end;

#endif
    /// <summary>Read permission (license and permission sets) of the user on a table of a company. A denied table is recorded for the warning and left out of the list.</summary>
    local procedure CheckReadPermission(TableNo: Integer; Company: Text): Boolean
    var
        RecRef: RecordRef;
    begin
        if UnreadableTables.ContainsKey(TableNo) then
            exit(false);
        RecRef.Open(TableNo, false, Company);
        if RecRef.ReadPermission() then
            exit(true);
        if Company = '' then
            UnreadableTables.Add(TableNo, StrSubstNo('%1 %2', TableNo, RecRef.Name))
        else
            UnreadableTables.Add(TableNo, StrSubstNo('%1 %2 (%3)', TableNo, RecRef.Name, Company));
        exit(false);
    end;

    local procedure ShowUnreadableTables()
    var
        TableNo: Integer;
        Shown: Integer;
        TableListTxt: Text;
        UnreadableMsg: Label 'You have no read permission (license or permission sets) on %1 table(s) holding data. They are left out of the export :%2', Comment = 'Vous n''avez pas l''autorisation de lecture (licence ou ensembles d''autorisations) sur %1 table(s) contenant des données. Elles sont exclues de l''export :%2';
    begin
        if UnreadableTables.Count() = 0 then
            exit;
        foreach TableNo in UnreadableTables.Keys() do begin
            Shown += 1;
            if Shown <= 30 then
                TableListTxt += '\' + UnreadableTables.Get(TableNo);
        end;
        if Shown > 30 then
            TableListTxt += '\...';
        if GuiAllowed then
            Message(UnreadableMsg, UnreadableTables.Count(), TableListTxt);
    end;

    local procedure AddRows(var RowsByTable: Dictionary of [Integer, Integer]; TableNo: Integer; Rows: Integer)
    begin
        if RowsByTable.ContainsKey(TableNo) then
            RowsByTable.Set(TableNo, RowsByTable.Get(TableNo) + Rows)
        else
            RowsByTable.Set(TableNo, Rows);
    end;

    /// <summary>Media / MediaSet columns only hold a GUID : the payloads travel as rows of the tenant media tables (CARC.md §5).</summary>
    local procedure AddMediaTables()
    begin
        TempArchiveTableFields.Reset();
        TempArchiveTableFields.SetFilter("Field Type", '%1|%2', TempArchiveTableFields."Field Type"::Media, TempArchiveTableFields."Field Type"::MediaSet);
        if TempArchiveTableFields.IsEmpty() then begin
            TempArchiveTableFields.Reset();
            exit;
        end;
        TempArchiveTableFields.Reset();
        AddSystemTable(Database::"Tenant Media");
        AddSystemTable(Database::"Tenant Media Set");
    end;

    /// <summary>Users and their rights : system tables (ID >= 2000000000) are skipped by default, these ones are allowed explicitly with the global data.</summary>
    local procedure AddUserTables()
    begin
        AddSystemTable(Database::User);
#if ONPREM
        AddSystemTable(Database::"User Property"); // password hashes : on-premises scope
#endif
        AddSystemTable(Database::"User Personalization");
        AddSystemTable(Database::"Access Control");
        AddSystemTable(Database::"Tenant Permission Set");
        AddSystemTable(Database::"Tenant Permission");
    end;

    local procedure AddSystemTable(TableNo: Integer)
    var
        RecRef: RecordRef;
    begin
        if TempArchiveTables.Get(TempArchive."Archive ID", TableNo) then
            exit;
        if not CheckReadPermission(TableNo, '') then
            exit;
        RecRef.Open(TableNo);
        StoreTableAndFields(TableNo, RecRef.Count(), true);
        RecRef.Close();
    end;

    local procedure StoreTableAndFields(TableNo: Integer; NoOfRecords: Integer)
    begin
        StoreTableAndFields(TableNo, NoOfRecords, false);
    end;

    local procedure StoreTableAndFields(TableNo: Integer; NoOfRecords: Integer; AllowSystemTable: Boolean)
    var
        Fields: Record Field;
        TableMeta: Record "Table Metadata";
    begin
        if (TableNo >= 2000000000) and not AllowSystemTable then // Skip most system tables
            exit;
        if NoOfRecords <= 0 then
            exit;

        Fields.SetRange(TableNo, TableNo);
        // Audit fields always listed : the list is built at step 4, the format (and its audit default) is picked at
        // step 5. StartExport drops them when the option is off.
        Fields.SetFilter("No.", '<>2000000000'); // only exclude the systemID
        Fields.SetRange(Class, Fields.Class::Normal);
        Fields.SetRange(ObsoleteState, Fields.ObsoleteState::No);
        Fields.SetRange(Enabled, true);
        if not Fields.FindSet() then
            exit;

        TableMeta.Get(TableNo);
        StoreTableMeta(TableMeta, NoOfRecords);
        repeat
            StoreFieldMeta(Fields);
        until Fields.Next() = 0;
    end;

    local procedure FilterTableInfo(var Tables: Record "Table Metadata"; ExclLogsTables: Boolean; ExclArchiveTables: Boolean; InclCompanyData: Boolean; InclGlobalData: Boolean)
    var
        IDFilter: Text;
        NameFilter: Text;
    begin
        // Exclude Self
        IDFilter := StrSubstNo('<>%1&<>%2&<>%3&<>%4&<>%5&<>%6&<>%7&<>%8&<>%9&<>%10&<>%11&<>%12&<>%13&<>%14&<>%15', Database::"TOO Pipou Archive", Database::"TOO Pipou Archive Tables", Database::"TOO Pipou Archive Fields", Database::"TOO Pipou Archive Files", Database::"TOO Pipou Import Log", Database::"TOO Pipou Thread", Database::"Config. Package Data", Database::"Config. Package Error", Database::"Config. Package Record", Database::"Configuration Package File", Database::"Config. Record For Processing", Database::"Error Message", Database::"Data Migration Error", Database::Session, Database::"Session Event");
        IDFilter += StrSubstNo('&<>%1&<>%2', Database::"TOO Pipou Archive Dict.", Database::"TOO Pipou Archive Entity");
        // Exclude Buffers
        NameFilter := '<>* Buffer';
        // Exclude Logs
        if ExclLogsTables then begin
            NameFilter += '&<>* Log&<>* log&<>* Logs&<>* logs&<>*Log Entry';
            IDFilter += StrSubstNo('&<>%1&<>%2&<>%3', Database::"Config. Package Data", Database::"Config. Package Error", Database::"Config. Package Record");
        end;
        // Exclude Archive
        if ExclArchiveTables then begin
            NameFilter += '&<>* Archive*&<>* archive*&<>* Archives*&<>* archives*';
            IDFilter += StrSubstNo('&<>%1&<>%2&<>%3&<>%4', Database::"Sent Email", Database::"Sent Notification Entry", Database::"Posted Gen. Journal Batch", Database::"Posted Gen. Journal Line");
            IDFilter += StrSubstNo('&<>%1&<>%2&<>%3', Database::"Config. Package Data", Database::"Config. Package Error", Database::"Config. Package Record");
        end;
        // Exclude not importable systems/virtual tables
        IDFilter += StrSubstNo('&<>%1&<>%2&<>%3&<>%4', 150 /*"Signup Context Values"*/, 2000000255 /*"Signup Context"*/, 2610 /*"Feature Data Update Status"*/, 9999 /*"Upgrade Tags"*/);

        Tables.SetFilter(Name, NameFilter);
        Tables.SetFilter(ID, IDFilter);
        Tables.SetRange(DataIsExternal, false);
        case true of
            InclCompanyData and InclGlobalData:
                Tables.SetRange(DataPerCompany); // both
            InclCompanyData:
                Tables.SetRange(DataPerCompany, true); // company-scoped tables only
            InclGlobalData:
                Tables.SetRange(DataPerCompany, false); // global (per-database) tables only
        end;
    end;
    #endregion

    #region Launch Export
    local procedure StartExport()
    var
        ArchiveEntity: Record "TOO Pipou Archive Entity";
        ArchiveTablesFields: Record "TOO Pipou Archive Fields";
        ArchiveTables: Record "TOO Pipou Archive Tables";
        Codec: Codeunit "TOO CARC Codec";
        ExportCdu: Codeunit "TOO Pipou Export Data";
        ProcessingStart: DateTime;
        Win: Dialog;
        Name: Text;
        CreatingArchMsg: Label 'Creating archive metadata...', Comment = 'Création des métadonnées de l''archive...';
        ExportCompletedMsg: Label 'The export of %1 has been completed in %2.\ \Total Data Size : %3\Total Compressed Size : %4', Comment = 'L''export de %1 est terminé en %2.\ \Taille totale des données : %3\Taille totale compressée : %4';
        NothingToExportMsg: Label 'There were no data found to export in the given companies.', Comment = 'Aucune donnée à exporter n''a été trouvée dans les sociétés indiquées.';
    begin
        Win.Open(CreatingArchMsg);
        // Create archive record
        Rec.Init();
        Rec."Archive ID" := ArchiveGUID;
        Rec."Archive Sequence No." := 1;
        // date format 9 : 2025-09-13T18:20:54.1000000Z
        Name := ExportCompanyName;
        if ExportCompanies.Count() > 1 then
            Name += '+' + Format(ExportCompanies.Count() - 1);
        if IsOnPremCompression() then
            Rec."Archive Name" := CopyStr(Name + '-' + CopyStr(Format(CurrentDateTime, 0, 9), 1, 10).Replace(':', '.') + ' (OnPrem).carc', 1, MaxStrLen(Rec."Archive Name"))
        else
            Rec."Archive Name" := CopyStr(Name + '-' + CopyStr(Format(CurrentDateTime, 0, 9), 1, 10).Replace(':', '.') + '.carc', 1, MaxStrLen(Rec."Archive Name"));
        Rec."Exported From Company" := ExportCompanyName;
        Rec."Exported Date Time" := CurrentDateTime;
        Rec."Number of Threads" := TempArchive."Number of Threads";
        Rec."Prefered Compression Mode" := PreferedCompressionMode;
        Rec."Compression Level" := CompressionLevel;
        Rec."Compression Preset" := CompressionPresetName();
        Rec."Blob Max Size" := BlobMaxSize;
        Rec."Chunk Max Size" := MaxChunkSize;
        Rec.ClassifiedDataHandling := ClassifiedDataHandling;
        Rec."Process Status" := Rec."Process Status"::"⌛ Exporting";
        Rec."Enable Columns Transcoding" := EnableCodecs; // CARC column codecs (varint, delta, front, tabledict, sameAs)
        Rec."Enable Dictionaries" := EnableDict;
        // Set the actual number of tables and record after user selection
        TempArchiveTables.Reset();
        Rec."Total Tables" := TempArchiveTables.Count();
        TempArchiveTables.CalcSums("No. of Records");
        Rec."Total Records" := TempArchiveTables."No. of Records";

        // Store the archive informations
        if not Rec.Insert(true) then
            Rec.Modify(); // if second time pressing export

        // Companies : CARC entities 1..n, in tick order
        ArchiveEntity.SetRange("Archive ID", ArchiveGUID);
        ArchiveEntity.DeleteAll();
        foreach Name in ExportCompanies do begin
            ArchiveEntity.Init();
            ArchiveEntity."Archive ID" := ArchiveGUID;
            ArchiveEntity."Entity ID" += 1;
            ArchiveEntity."Company Name" := CopyStr(Name, 1, MaxStrLen(ArchiveEntity."Company Name"));
            ArchiveEntity.Insert();
        end;

        // Store Tables
        ArchiveTables.SetRange("Archive ID", ArchiveGUID); // a bare SetRange clears the filter : DeleteAll wiped every archive
        ArchiveTables.DeleteAll(); // if second time pressing export
        TempArchiveTables.FindSet();
        repeat
            ArchiveTables.TransferFields(TempArchiveTables, false);
            ArchiveTables."Archive ID" := ArchiveGUID;
            ArchiveTables."Table ID" := TempArchiveTables."Table ID";
            ArchiveTables.Insert();
        until TempArchiveTables.Next() = 0;

        // Store Fields
        ArchiveTablesFields.SetRange("Archive ID", ArchiveGUID);
        ArchiveTablesFields.DeleteAll(); // if second time pressing export
        TempArchiveTableFields.FindSet();
        repeat
            // Audit fields (SystemCreatedAt/By, SystemModifiedAt/By) only when the option is on at export time
            if IncludeAuditFields or (TempArchiveTableFields."Field ID" < 2000000000) then begin
                ArchiveTablesFields.TransferFields(TempArchiveTableFields, false);
                ArchiveTablesFields."Archive ID" := ArchiveGUID;
                ArchiveTablesFields."Table ID" := TempArchiveTableFields."Table ID";
                ArchiveTablesFields."Field ID" := TempArchiveTableFields."Field ID";
                ArchiveTablesFields.Kind := Codec.KindOf(TempArchiveTableFields."Field Type");
                ArchiveTablesFields.Insert();
            end;
        until TempArchiveTableFields.Next() = 0;
        Commit();
        Win.Close();

        // Run exports
        ProcessingStart := CurrentDateTime;
        ExportCdu.MultiThreadExport(Rec);
        Rec.Get(Rec."Archive Name", Rec."Archive ID");
        if Rec."No. Files" = 0 then
            Error(NothingToExportMsg);

        // Download
        Rec.DownloadArchiveFile();

        Message(ExportCompletedMsg, ExportCompaniesTxt, CurrentDateTime - ProcessingStart, Format(Round(Rec."Files Size (KB)" / 1024, 0.01)) + ' Mb', Format(Round(Rec."Files Compressed Size (KB)" / 1024, 0.01)) + ' Mb');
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
                ShowStep6();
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

    #region Store Meta
    procedure StoreTableMeta(var TableMeta: Record "Table Metadata"; NoOfRecords: Integer)
    begin
        TempArchiveTables.Init();
        TempArchiveTables."Archive ID" := TempArchive."Archive ID";
        TempArchiveTables.DataPerCompany := TableMeta.DataPerCompany;
        TempArchiveTables."Table DataClassification" := TableMeta.DataClassification;
        TempArchiveTables."No. of Records" := NoOfRecords;
        TempArchiveTables."Table Caption" := TableMeta.Caption;
        TempArchiveTables."Table Name" := TableMeta.Name;
        TempArchiveTables."Table ID" := TableMeta.ID;
        TempArchiveTables.Insert();
    end;

    procedure StoreFieldMeta(var FieldInfo: Record Field)
    begin
        TempArchiveTableFields.Init();
        TempArchiveTableFields."Archive ID" := TempArchive."Archive ID";
        TempArchiveTableFields."Table ID" := FieldInfo.TableNo;
        TempArchiveTableFields."Field ID" := FieldInfo."No.";
        TempArchiveTableFields."Field Caption" := FieldInfo."Field Caption";
        TempArchiveTableFields."Field Name" := FieldInfo.FieldName;
        TempArchiveTableFields."Field DataClassification" := FieldInfo.DataClassification;
        TempArchiveTableFields."Field Type" := Enum::"TOO Fields Types".FromInteger(FieldInfo.Type);
        TempArchiveTableFields."Field Type Name" := FieldInfo."Type Name";
        TempArchiveTableFields."Max Length" := FieldInfo.Len;
        TempArchiveTableFields."Part of Primary Key" := FieldInfo.IsPartOfPrimaryKey;
        TempArchiveTableFields.Insert();
    end;
    #endregion

    var
        TempArchive: Record "TOO Pipou Archive" temporary;
        TempArchiveTableFields: Record "TOO Pipou Archive Fields" temporary;
        TempArchiveTables: Record "TOO Pipou Archive Tables" temporary;
        BackEnable: Boolean;
        CloudCompatible: Boolean;
        EnableCodecs: Boolean;
        EnableDict: Boolean;
        LevelVisible: Boolean;
        ManualLevelVisible: Boolean;
        OnPremOnlyVisible: Boolean;
        ShowManualOptions: Boolean;
        CloudCompatibleStyle: Text;
        CloudCompatibleTxt: Text;
        FinishEnable: Boolean;
        IncludeArchiveTables: Boolean;
        IncludeAuditFields: Boolean;
        IncludeGlobalData: Boolean;
        IncludeLogsTables: Boolean;
        ClassifiedDataHandling: Option Keep,Empty;
        NextEnable: Boolean;
        PressedExport: Boolean;
        Step1Visible: Boolean;
        Step2Visible: Boolean;
        Step3Visible: Boolean;
        Step4Visible: Boolean;
        Step5Visible: Boolean;
        Step6Visible: Boolean;
        PreferedCompressionMode: Enum "TOO Compression Algo.";
        CompressionLevel: Enum "TOO Compression Level";
        FastLbl: Label 'Fast : Gzip + dictionaries + column codecs. Fastest export, importable anywhere.', Comment = 'Rapide : Gzip + dictionnaires + codecs de colonnes. Export le plus rapide, importable partout.';
        MediumLbl: Label 'Medium : zStandard + dictionaries + column codecs. Smaller archive, importable anywhere.', Comment = 'Moyen : zStandard + dictionnaires + codecs de colonnes. Archive plus petite, importable partout.';
#if ONPREM
        HighLbl: Label 'High : zStandard level 19 + LibBSC + dictionaries + column codecs. Smallest archive, slowest, On-Premise only.', Comment = 'Élevé : zStandard niveau 19 + LibBSC + dictionnaires + codecs de colonnes. Archive la plus petite, le plus lent, On-Premise uniquement.';
#endif
        OnPremOnlyLbl: Label '⚠ On-Premise only : an archive of this level cannot be imported in an online (SaaS) environment.', Comment = '⚠ On-Premise uniquement : une archive de ce niveau ne peut pas être importée dans un environnement en ligne (SaaS).';
        ArchiveGUID: Guid; // generate before Archive rec for table and field list
        BlobMaxSize: Integer;
        CompanyTotalRecords: Integer;
        CompanyTotalTables: Integer;
        MaxChunkSize: Integer; // in bytes, default is 200MB
        Step: Integer;
        BlobMaxSizeOption: Option "5 MB","10 MB","25 MB","50 MB";
        MaxChunkSizeOption: Option "50 MB","75 MB","100 MB","150 MB","200 MB";
        TableListSetup: Text; // parameters used for the last table list generation
        ExportCompanyName: Text[30]; // first ticked company : archive name, shared tables
        ExportCompanies: List of [Text];
        ExportCompaniesTxt: Text;
        UnreadableTables: Dictionary of [Integer, Text]; // table -> caption, no read permission in a ticked company
}
