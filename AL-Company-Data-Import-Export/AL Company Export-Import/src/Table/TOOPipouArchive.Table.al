table 51006 "TOO Pipou Archive"
{
    DataCaptionFields = "Archive Name";
    DataClassification = CustomerContent;
    DataPerCompany = false;
    DrillDownPageId = "TOO Pipou Archive Card";
    LookupPageId = "TOO Pipou Archive Card";


    fields
    {
        field(1; "Entry No."; Integer) {
            ToolTip = 'Specifies the unique number that identifies this archive entry.', Comment = 'Spécifie le numéro unique qui identifie cette entrée d''archive.';
        }
        field(10; "Archive Name"; Text[150]) {
            ToolTip = 'Specifies the name of the archive, usually the name of the exported file.', Comment = 'Spécifie le nom de l''archive, généralement celui du fichier exporté.';
        }
        field(15; "Archive ID"; Guid) {
            ToolTip = 'Specifies the unique identifier generated for this archive, which links it to its tables, files and logs.', Comment = 'Spécifie l''identifiant unique généré pour cette archive, qui la relie à ses tables, fichiers et journaux.';
        }
        field(16; "Version"; Integer) {
            ToolTip = 'Shows the version of the archive format, which determines how the archive is read.', Comment = 'Affiche la version du format de l''archive, qui détermine la manière dont elle est lue.';
        }
        field(20; "Archive Sequence No."; Integer) {
            ToolTip = 'Shows the sequence number of this archive among the archives exported from the same source.', Comment = 'Affiche le numéro d''ordre de cette archive parmi les archives exportées depuis la même source.';
        }
        field(25; "Exported Date Time"; DateTime) {
            ToolTip = 'Shows the date and time at which the archive was exported.', Comment = 'Affiche la date et l''heure auxquelles l''archive a été exportée.';
        }
        field(26; "Exported From Company"; Text[30]) {
            ToolTip = 'Shows the name of the company from which the data of this archive was exported.', Comment = 'Affiche le nom de la société à partir de laquelle les données de cette archive ont été exportées.';
        }
        field(35; "Import Destination Company"; Text[30])
        {
            ToolTip = 'Specifies the company that receives the imported data; a new name creates the company during the import.', Comment = 'Spécifie la société qui reçoit les données importées ; un nouveau nom crée la société lors de l''import.';
            TableRelation = Company.Name;
            ValidateTableRelation = false; // a new company name can be entered, it is created by the import assistant

            trigger OnValidate()
            var
                Chunks: Record "TOO Pipou Archive Files";
            begin
                Chunks.SetRange("Archive Name", Rec."Archive Name");
                Chunks.SetRange("Archive ID", Rec."Archive ID");
                Chunks.SetRange(Imported, true);
                if not Chunks.IsEmpty() then
                    Error('You can not change the destination company when data were already marked as imported.');
            end;
        }
        field(200; "Files Compressed Size (KB)"; Decimal) {
            ToolTip = 'Shows the total size, in KB, of the archive files after compression.', Comment = 'Affiche la taille totale, en Ko, des fichiers de l''archive après compression.';
        }
        field(210; "Files Size (KB)"; Decimal) {
            ToolTip = 'Shows the total size, in KB, of the archive data before compression.', Comment = 'Affiche la taille totale, en Ko, des données de l''archive avant compression.';
        }
        field(220; "Compression Ratio (%)"; Decimal) {
            ToolTip = 'Shows the percentage by which the compressed files are smaller than the original data.', Comment = 'Affiche le pourcentage de réduction de taille des fichiers compressés par rapport aux données d''origine.';
        }
        field(230; "Total Records"; Integer) {
            ToolTip = 'Shows the total number of records contained in the archive.', Comment = 'Affiche le nombre total d''enregistrements contenus dans l''archive.';
        }
        field(240; "Total Tables"; Integer) {
            ToolTip = 'Shows the total number of tables contained in the archive.', Comment = 'Affiche le nombre total de tables contenues dans l''archive.';
        }
        field(320; "Enable Columns Transcoding"; Boolean) {
            ToolTip = 'Specifies whether column values are transcoded into a more compact form during the export, which reduces the archive size.', Comment = 'Spécifie si les valeurs des colonnes sont transcodées sous une forme plus compacte lors de l''export, ce qui réduit la taille de l''archive.';
        }
        field(330; "Enable Dictionaries"; Boolean) {
            ToolTip = 'Specifies whether repeated values are replaced by dictionary references during the export, which reduces the archive size.', Comment = 'Spécifie si les valeurs répétées sont remplacées par des références de dictionnaire lors de l''export, ce qui réduit la taille de l''archive.';
        }
        field(340; "Enable Bin. Precoding"; Boolean) {
            ToolTip = 'Indicates whether binary precoding was applied to the data; this setting is no longer used.', Comment = 'Indique si un précodage binaire a été appliqué aux données ; ce paramètre n''est plus utilisé.';
        } // ponytail: unused since CARC, dropped at the next schema-breaking deploy
        field(400; "Metadata Json Content"; Blob) {
            ToolTip = 'Contains the JSON description of the archive, with its tables, fields and options, read when the archive is imported.', Comment = 'Contient la description JSON de l''archive, avec ses tables, champs et options, lue lors de l''import de l''archive.'; Compressed = false;
        }
        field(450; "No. Tables"; Integer)
        {
            ToolTip = 'Shows the number of tables described in this archive.', Comment = 'Affiche le nombre de tables décrites dans cette archive.';
            CalcFormula = count("TOO Pipou Archive Tables" where("Archive ID" = field("Archive ID")));
            Editable = false;
            FieldClass = FlowField;
        }
        field(500; "No. Files"; Integer) {
            ToolTip = 'Shows the number of data files that make up this archive.', Comment = 'Affiche le nombre de fichiers de données qui composent cette archive.';
        }
        field(510; "Imported Files"; Integer)
        {
            ToolTip = 'Shows the number of data files of this archive that have already been imported.', Comment = 'Affiche le nombre de fichiers de données de cette archive qui ont déjà été importés.';
            CalcFormula = count("TOO Pipou Archive Files" where("Archive Name" = field("Archive Name"), "Archive ID" = field("Archive ID"), Imported = const(true)));
            Editable = false;
            FieldClass = FlowField;
        }
        field(600; "Import Warning / Error"; Integer)
        {
            ToolTip = 'Shows the number of warnings and errors logged while this archive was imported.', Comment = 'Affiche le nombre d''avertissements et d''erreurs consignés lors de l''import de cette archive.';
            CalcFormula = count("TOO Pipou Import Log" where("Archive Name" = field("Archive Name"), "Archive ID" = field("Archive ID")));
            Editable = false;
            FieldClass = FlowField;
        }

        field(1000; "Process Status"; Option)
        {
            ToolTip = 'Shows the progress of the archive: Exporting, Importing, Partially Imported, Imported or Exported.', Comment = 'Affiche l''avancement de l''archive : Exporting, Importing, Partially Imported, Imported ou Exported.';
            OptionMembers = " ","⌛ Exporting","⌛ Importing","✅ Partially Imported","✅ Imported","✅ Exported";
        }
        field(1001; "Process Started At"; DateTime) {
            ToolTip = 'Shows the date and time at which the current or last export or import started.', Comment = 'Affiche la date et l''heure de début de l''export ou de l''import en cours ou du dernier exécuté.';
        }
        field(1002; "Size To Process (KB)"; Integer) {
            ToolTip = 'Shows the volume of data, in KB, that the current export or import has to process.', Comment = 'Affiche le volume de données, en Ko, que l''export ou l''import en cours doit traiter.';
        }
        field(1003; "Export Duration"; Duration)
        {
            Caption = 'Export Duration', Comment = 'Durée de l''export';
            ToolTip = 'Shows how long the last export of this archive took.', Comment = 'Affiche la durée du dernier export de cette archive.';
            Editable = false;
        }
        field(1004; "Import Duration"; Duration)
        {
            Caption = 'Import Duration', Comment = 'Durée de l''import';
            ToolTip = 'Shows how long the last import of this archive took.', Comment = 'Affiche la durée du dernier import de cette archive.';
            Editable = false;
        }
        field(1090; "Number of Threads"; Integer) {
            ToolTip = 'Specifies how many threads run in parallel for the export or import of this archive; more threads are faster but load the server more.', Comment = 'Spécifie le nombre de threads exécutés en parallèle pour l''export ou l''import de cette archive ; plus de threads est plus rapide mais charge davantage le serveur.'; InitValue = 2;
        }

        #region Native engine
        field(1130; "Native Job ID"; Text[50])
        {
            Caption = 'Native Job ID', Comment = 'ID du job natif';
            ToolTip = 'Shows the identifier of the job run by the native engine for this archive.', Comment = 'Affiche l''identifiant du job exécuté par le moteur natif pour cette archive.';
            Editable = false;
        }
        #endregion

        #region Export Options
        field(700; ClassifiedDataHandling; Option)
        {
            ToolTip = 'Determines what happens to classified (personal) data during the export: Keep exports it as is, Empty exports the fields without their content.', Comment = 'Détermine le sort des données classifiées (personnelles) lors de l''export : Keep les exporte telles quelles, Empty exporte les champs sans leur contenu.';
            OptionMembers = Keep,Empty;
        }
        field(710; "Blob Max Size"; Integer) {
            ToolTip = 'Specifies the maximum size of a blob value kept in the archive; larger values are handled separately.', Comment = 'Spécifie la taille maximale d''une valeur blob conservée dans l''archive ; les valeurs plus grandes sont traitées séparément.';
        }
        field(720; "Chunk Max Size"; Integer) {
            ToolTip = 'Specifies the maximum size of a data chunk written to the archive; the data is split into chunks of this size.', Comment = 'Spécifie la taille maximale d''un bloc de données écrit dans l''archive ; les données sont découpées en blocs de cette taille.';
        }
        field(730; "Prefered Compression Mode"; Enum "TOO Compression Algo.") {
            ToolTip = 'Specifies the compression algorithm used for the export: None, Gzip, zStandard, libbsc, or Auto (On-Premise) / Auto (Cloud) to let the system choose.', Comment = 'Spécifie l''algorithme de compression utilisé pour l''export : None, Gzip, zStandard, libbsc, ou Auto (On-Premise) / Auto (Cloud) pour laisser le système choisir.';
        }
        field(735; "Compression Level"; Enum "TOO Compression Level")
        {
            Caption = 'Compression Level', Comment = 'Niveau de compression';
            ToolTip = 'Determines the compression effort when exporting: Fast is quickest, Medium balances speed and size, High gives the smallest archive but takes longer.', Comment = 'Détermine l''effort de compression lors de l''export : Rapide est le plus rapide, Moyen équilibre vitesse et taille, Élevé donne l''archive la plus petite mais est plus long.';
            InitValue = Medium;
        }
        field(736; "Compression Preset"; Text[30])
        {
            // Informative : what the export assistant was set to, carried in carc.json ("compressionPreset")
            Caption = 'Compression', Comment = 'Compression';
            ToolTip = 'Specifies the compression chosen in the export assistant: Fast, Medium, High, or Manual when the format was set by hand.', Comment = 'Spécifie la compression choisie dans l''assistant d''export : Fast, Medium, High, ou Manual lorsque le format a été défini à la main.';
            Editable = false;
        }
        #endregion

        #region Import Option
        field(800; DeleteData; Boolean)
        {
            Caption = 'Truncate Table', Comment = 'Vider la table';
            ToolTip = 'Specifies whether existing table data is deleted before importing. The import fails if an inserted record already exists, so keep it on unless you import a differential data file.', Comment = 'Spécifie si les données existantes des tables sont supprimées avant l''import. L''import échoue si un enregistrement inséré existe déjà : laissez l''option activée sauf pour un fichier de données différentiel.';
        }
        field(830; "Import Use SQL Bulk"; Boolean) {
            ToolTip = 'Specifies that the native engine loads the archive with SQL bulk copy, which is much faster than record-by-record insertion.', Comment = 'Spécifie que le moteur natif charge l''archive par copie en masse SQL, ce qui est bien plus rapide qu''une insertion enregistrement par enregistrement.';
        } // OnPrem : the native (.NET) engine bulk loads the archive
        field(850; "Import Entity ID"; Integer)
        {
            // Company of the archive to import (CARC entity) : one per import run
            Caption = 'Import Source Company', Comment = 'Société source à importer';
            ToolTip = 'Specifies which company of the archive is imported; an archive can hold several companies and one is imported per run.', Comment = 'Spécifie quelle société de l''archive est importée ; une archive peut contenir plusieurs sociétés et une seule est importée par exécution.';
            TableRelation = "TOO Pipou Archive Entity"."Entity ID" where("Archive ID" = field("Archive ID"));
        }
        field(860; "Import Entity Name"; Text[30])
        {
            Caption = 'Import Source Company Name', Comment = 'Nom de la société source';
            ToolTip = 'Specifies which company of the archive is imported : an archive can hold several companies, one is imported per run.', Comment = 'Spécifie quelle société de l''archive est importée : une archive peut contenir plusieurs sociétés, une seule est importée par exécution.';
            TableRelation = "TOO Pipou Archive Entity"."Entity ID" where("Archive ID" = field("Archive ID"));
            ValidateTableRelation = false;
        }
        field(840; "Idx Disable Min. Records"; Integer)
        {
            Caption = 'Disable Indexes From (Records)', Comment = 'Désactiver les index à partir de (enregistrements)';
            ToolTip = 'Specifies the number of records from which the indexes of a table are disabled during the import to speed it up; -1 never disables them.', Comment = 'Spécifie le nombre d''enregistrements à partir duquel les index d''une table sont désactivés pendant l''import pour l''accélérer ; -1 ne les désactive jamais.';
            InitValue = 10000;
            MinValue = -1;
        }
        #endregion
    }

    keys
    {
        key(Key1; "Archive Name", "Archive ID")
        {
            Clustered = true;
        }
    }

    trigger OnDelete()
    var
        ArchDict: Record "TOO Pipou Archive Dict.";
        ArchEntity: Record "TOO Pipou Archive Entity";
        ArchFields: Record "TOO Pipou Archive Fields";
        ArchFile: Record "TOO Pipou Archive Files";
        ArchTable: Record "TOO Pipou Archive Tables";
        ArchLogs: Record "TOO Pipou Import Log";
        ConfirmLbl: Label 'Archive %1 have been partially imported, removing it will erase the logs and pending data that were not imported yet. Continue ?', Comment = 'L’archive %1 a été partiellement importée, sa suppression effacera les journaux et les données en attente qui n’ont pas encore été importés. Continuer?';
    begin
        if GuiAllowed then
            if Rec."Process Status" = Rec."Process Status"::"✅ Partially Imported" then
                if not Confirm(StrSubstNo(ConfirmLbl, Rec."Archive Name")) then
                    Error('');

        if not Rec.IsTemporary then begin
            ArchFile.SetRange("Archive ID", Rec."Archive ID");
            ArchFile.DeleteAll();
            ArchLogs.SetRange("Archive ID", Rec."Archive ID");
            ArchLogs.DeleteAll();
            ArchTable.SetRange("Archive ID", Rec."Archive ID");
            ArchTable.DeleteAll();
            ArchFields.SetRange("Archive ID", Rec."Archive ID");
            ArchFields.DeleteAll();
            ArchDict.SetRange("Archive ID", Rec."Archive ID");
            ArchDict.DeleteAll();
            ArchEntity.SetRange("Archive ID", Rec."Archive ID");
            ArchEntity.DeleteAll();
        end;
    end;

    #region Import Archive
    procedure UploadArchiveFileDialog(): Boolean
    var
        TempBlob: Codeunit "Temp Blob";
#if ONPREM
        FileNameHelper: Codeunit "File Management";
        SelectFilePage: Page "TOO Select File Path";
#endif
        UploadJS: Page "TOO Upload File JS";
#if ONPREM
        File: File;
#endif
        DataArchiveInStr: InStream;
        ImportedfileName: Text;
        ChooseUploadLbl: Label 'Select an uploading option according the archive file size', Comment = 'Sélectionnez une option de téléchargement en fonction de la taille du fichier d''archive';
#if ONPREM
        UploadOptionLbl: Label 'Quick upload from client (Fast. Up to 350 MB), Large file upload from client (Slow. Up to 2 GB), Large file upload from server system path file (Fast. Up to 2 GB)', Comment = 'Téléchargement rapide depuis le client (Rapide. Jusqu''à 350 Mo),Téléchargement d''un gros fichier depuis le client (Lent. Jusqu''à 2 Go),Téléchargement d''un gros fichier depuis un chemin système du serveur (Rapide. Jusqu''à 2 Go)';
#else
        UploadOptionLbl: Label 'Quick upload from client (Fast. Up to 350 MB), Large file upload from client (Slow. Up to 2 GB)', Comment = 'Téléchargement rapide depuis le client (Rapide. Jusqu''à 350 Mo),Téléchargement d''un gros fichier depuis le client (Lent. Jusqu''à 2 Go)';
#endif
    begin
        case StrMenu(UploadOptionLbl, 0, ChooseUploadLbl) of
            1:// Normal upload
                begin
                    // Upload file (Max 350 MB)
                    TempBlob.CreateInStream(DataArchiveInStr);
                    UploadIntoStream('Import', '', '', ImportedfileName, DataArchiveInStr);
                    exit(Rec.ImportArchiveFile(ImportedfileName, DataArchiveInStr));
                end;

            2:// JS Chunk Upload
                begin
                    // Upload file (Max 2 GB) : la page se ferme seule à la fin de l'upload
                    UploadJS.RunModal();
                    if not UploadJS.IsUploadCompleted() then
                        exit;
                    // Import
                    UploadJS.GetInStream(ImportedfileName, DataArchiveInStr);
                    exit(Rec.ImportArchiveFile(ImportedfileName, DataArchiveInStr));
                end;
#if ONPREM

            3: // file system upload (server path : on-premises only)
                begin
                    // Select file path
                    SelectFilePage.LookupMode(true);
                    if not (SelectFilePage.RunModal() in [Action::LookupOK, Action::OK, Action::Yes]) then
                        exit;

                    // Open File
                    File.Open(SelectFilePage.GetFilePath());
                    ImportedfileName := FileNameHelper.GetFileName(SelectFilePage.GetFilePath());
                    File.CreateInStream(DataArchiveInStr);

                    // Import
                    exit(Rec.ImportArchiveFile(ImportedfileName, DataArchiveInStr));
                    File.Close();
                end;
#endif
        end;
    end;

    procedure ImportArchiveFile(ArchiveName: Text; var DataArchiveInStr: InStream): Boolean
    var
        ArchDict: Record "TOO Pipou Archive Dict.";
        ArchEntity: Record "TOO Pipou Archive Entity";
        ChunkData: Record "TOO Pipou Archive Files";
        AdvCompress: Codeunit "TOO Advanced Compression Mgt.";
        ZipMgt: Codeunit "Data Compression";
        TempBlob: Codeunit "Temp Blob";
        ArchiveMgt: Codeunit "TOO Pipou Archive Meta Mgt.";
        CpioArchiveMgt: Codeunit "TOO CPIO Mgt.";
        TarArchiveMgt: Codeunit "TOO TAR Mgt."; // read only : archives written before the cpio container
        Window: Dialog;
        InStr: InStream;
        FileNo: Integer;
        ProgressLbl: Label 'Extracting data files from archive... \ #1######## \ #2##########', Comment = 'Extraction des fichiers de l’archive... \ #1######## \ #2##########';
        ReadingMetaLbl: Label 'Reading archive meta data...', Comment = 'Lecture des métadonnées de l’archive...';
        NotArchiveErr: Label 'The file format is not recognized : a CARC archive is a cpio file.', Comment = 'Format de fichier non reconnu : une archive CARC est un fichier cpio.';
        NotCarcErr: Label 'The archive does not contain "carc.json.gz" : it is not a CARC archive (archives of the former Pipou formats can no longer be imported).', Comment = 'L''archive ne contient pas "carc.json.gz" : ce n''est pas une archive CARC (les archives des anciens formats Pipou ne peuvent plus être importées).';
        EntryList: List of [Text];
        IsCpioArchive: Boolean;
        OutStr: OutStream;
    begin
        // Container told apart from its first bytes : cpio (CARC.md §1.1), TAR for the former archives
        IsCpioArchive := CpioArchiveMgt.IsCpio(DataArchiveInStr);
        if not IsCpioArchive then
            if not TarArchiveMgt.IsTAR(DataArchiveInStr) then
                Error(NotArchiveErr);

        // Open Archive
        if GuiAllowed then
            Window.Open(ReadingMetaLbl);
        if IsCpioArchive then begin
            CpioArchiveMgt.OpenCpioArchive(DataArchiveInStr);
            CpioArchiveMgt.GetEntryList(EntryList);
        end else begin
            TarArchiveMgt.OpenTarArchive(DataArchiveInStr);
            TarArchiveMgt.GetEntryList(EntryList);
        end;
        if not EntryList.Contains('carc.json.gz') then
            Error(NotCarcErr);

        // Metadata : gunzipped into the archive record
        Rec.Init();
        Rec."Archive Name" := CopyStr(ArchiveName, 1, MaxStrLen(Rec."Archive Name"));
        TempBlob.CreateOutStream(OutStr);
        ExtractArchiveEntry(IsCpioArchive, CpioArchiveMgt, TarArchiveMgt, 'carc.json.gz', OutStr);
        TempBlob.CreateInStream(InStr);
        Rec."Metadata Json Content".CreateOutStream(OutStr);
        ZipMgt.GZipDecompress(InStr, OutStr);

        // Default import options
        Rec."Number of Threads" := 2;
        Rec.DeleteData := true;
#if ONPREM
        Rec."Import Use SQL Bulk" := true; // fastest OnPrem import : the native engine
#endif

        // Parse metadata : archive, entities, tables, fields, files, dictionaries
        ArchiveMgt.ParseJsonMetaData(Rec);
        Rec.TestField("Archive ID"); // Must be imported from the json metadata
        ArchEntity.SetRange("Archive ID", Rec."Archive ID");
        if ArchEntity.FindFirst() then
            Rec."Import Entity ID" := ArchEntity."Entity ID";
        SetSingleEntityAsSource();
        if not Rec.Insert(true) then
            Rec.Modify(true);

        // Archive dictionaries : small, stored decompressed so any import thread reads them straight away
        ArchDict.SetRange("Archive ID", Rec."Archive ID");
        if ArchDict.FindSet() then
            repeat
                Clear(TempBlob);
                TempBlob.CreateOutStream(OutStr);
                ExtractArchiveEntry(IsCpioArchive, CpioArchiveMgt, TarArchiveMgt, ArchDict."Entry Name", OutStr);
                TempBlob.CreateInStream(InStr);
                ArchDict.Data.CreateOutStream(OutStr);
                AdvCompress.Decompress(InStr, OutStr, ArchDict."Compression Mode");
                ArchDict.Modify();
            until ArchDict.Next() = 0;

        // Chunks : stored compressed, each import thread decompresses its own
        if GuiAllowed then
            Window.Open(ProgressLbl);
        ChunkData.SetRange("Archive ID", Rec."Archive ID");
        ChunkData.SetRange("Archive Name", Rec."Archive Name");
        if not ChunkData.FindSet() then // Shall be loaded from the json, above in ParseJsonMetaData()
            Error('There is no files defined in the archive metadata.');
        FileNo := 1;
        repeat
            if (ChunkData."File Name" = '') or (ChunkData."Compressed Length" <= 0) then
                Error('Archive metadata corrupted, missing file informations.');
            ChunkData.Data.CreateOutStream(OutStr);
            ExtractArchiveEntry(IsCpioArchive, CpioArchiveMgt, TarArchiveMgt, ChunkData."File Name", OutStr);
            ChunkData.Modify();

            if GuiAllowed then begin
                Window.Update(1, ProgressBar(FileNo / Rec."No. Files"));
                Window.Update(2, Format(FileNo) + ' / ' + Format(Rec."No. Files"));
            end;
            FileNo += 1;
        until ChunkData.Next() = 0;
        Clear(CpioArchiveMgt);
        Clear(TarArchiveMgt);

        if GuiAllowed then
            Window.Close();
        exit(true);
    end;

    /// <summary>An archive holding one company : it is the import source, nothing to pick. True when the archive has a single company.</summary>
    procedure SetSingleEntityAsSource(): Boolean
    var
        ArchEntity: Record "TOO Pipou Archive Entity";
    begin
        ArchEntity.SetRange("Archive ID", Rec."Archive ID");
        if ArchEntity.Count() <> 1 then
            exit(false);
        ArchEntity.FindFirst();
        Rec."Import Entity ID" := ArchEntity."Entity ID";
        Rec."Import Entity Name" := ArchEntity."Company Name";
        exit(true);
    end;

    local procedure ExtractArchiveEntry(IsCpioArchive: Boolean; var CpioArchiveMgt: Codeunit "TOO CPIO Mgt."; var TarArchiveMgt: Codeunit "TOO TAR Mgt."; EntryName: Text; OutStr: OutStream)
    begin
        if IsCpioArchive then
            CpioArchiveMgt.ExtractEntry(EntryName, OutStr)
        else
            TarArchiveMgt.ExtractEntry(EntryName, OutStr);
    end;

    procedure ProgressBar(ProgressPercent: Decimal) AsciiResult: Text
    var
        i: Integer;
        ProgressChar: Integer;
    begin
        ProgressChar := Round(ProgressPercent * 24, 1, '<') + 1;
        for i := 1 to 24 do begin
            if i < ProgressChar then
                AsciiResult += '▰'
            else
                if i = ProgressChar then
                    AsciiResult += '▴'
                else
                    AsciiResult += '▱';
            if i = 12 then // half of 25
                AsciiResult += Format(Round(ProgressPercent * 100, 1)).PadLeft(2, '0') + '%';
        end;
    end;
    #endregion


    procedure DownloadArchiveFile()
    var
        TempBlob: Codeunit "Temp Blob";
        ArchMgt: Codeunit "TOO Pipou Archive Meta Mgt.";
        TarInStream: InStream;
        FileName: Text;
    begin
        // Chunks, dictionaries and carc.json.gz packed into one TAR
        ArchMgt.CreateArchiveFile(Rec, TempBlob);
        TempBlob.CreateInStream(TarInStream);
        FileName := Rec."Archive Name";
        DownloadFromStream(TarInStream, '', '', '', FileName);
    end;
}
