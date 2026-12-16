page 51014 "TOO Upload File JS"
{
    ApplicationArea = All;
    Caption = 'Upload large file using JS addin', Comment = 'Upload fichier >350MB';
    PageType = Card;

    layout
    {
        area(Content)
        {
            // Visible seulement pendant l'upload ; la zone de dépôt (add-in) se replie côté JS
            group("File")
            {
                ShowCaption = false;
                Visible = Uploading;


                field(FileName; FileName)
                {
                    Caption = 'File Name', Comment = 'Nom du fichier';
                    ToolTip = 'Shows the name of the file being uploaded.', Comment = 'Affiche le nom du fichier en cours de téléversement.';
                    Editable = false;
                    ApplicationArea = All;
                }

                field(FileSize; FileSize)
                {
                    Caption = 'File Size', Comment = 'Taille fichier';
                    ToolTip = 'Shows the size of the file being uploaded.', Comment = 'Affiche la taille du fichier en cours de téléversement.';
                    Editable = false;
                    ApplicationArea = All;
                }
                field(Progression; Progression)
                {
                    Caption = 'Upload Progression', Comment = 'Progression upload';
                    ToolTip = 'Shows the progress of the upload.', Comment = 'Affiche l''avancement du téléversement.';
                    Editable = false;
                    Enabled = false;
                    ApplicationArea = All;
                }
                field(UploadSpeed; UploadSpeed)
                {
                    Caption = 'Upload Speed', Comment = 'Vitesse upload';
                    ToolTip = 'Shows the current upload speed.', Comment = 'Affiche la vitesse actuelle du téléversement.';
                    Editable = false;
                    Enabled = false;
                    ApplicationArea = All;
                }
                field(EstRemainingDur; EstRemainingDur)
                {
                    Caption = 'Est. Remaining time', Comment = 'Temps restant est.';
                    ToolTip = 'Shows the estimated time left before the upload completes.', Comment = 'Affiche le temps restant estimé avant la fin du téléversement.';
                    Editable = false;
                    Enabled = false;
                    ApplicationArea = All;
                }
                field(CancelUploadCtrl; CancelUploadTxt)
                {
                    ShowCaption = false;
                    ToolTip = 'Stop the upload and discard the data received so far.', Comment = 'Arrêtez le téléversement et abandonnez les données déjà reçues.';
                    Editable = false;
                    Style = Unfavorable;
                    ApplicationArea = All;

                    trigger OnDrillDown()
                    begin
                        CurrPage.ChunkedUploader.CancelUpload();
                        ResetUpload();
                    end;
                }
            }
            group(DropZone)
            {
                ShowCaption = false;

                usercontrol(ChunkedUploader; "TOO ChunkedFileUploader")
                {
                    ApplicationArea = All;

                    trigger StartUpload(UploadedFileName: Text; TotalSize: Integer)
                    begin
                        ResetUpload();
                        TempBlob.CreateOutStream(OutStr);
                        FileName := UploadedFileName;
                        FileSize := Format(TotalSize div (1024 * 1024)) + ' MB';
                        TotalSizeGlobal := TotalSize;
                        Progression := ProgressBar(0, 8);
                        StartDT := CurrentDateTime;
                        LastChunkDT := CurrentDateTime;
                        Uploading := true;
                    end;

                    trigger UploadChunk(Base64Chunk: Text; ChunkNumber: Integer)
                    var
                        ChunkBlob: Codeunit "Temp Blob";
                        ChunkInStr: InStream;
                        ChunkOutStr: OutStream;
                        ChunkSize: Integer;
                    begin
                        // Chunk déjà en vol au moment d'une annulation : ignoré
                        if not Uploading then
                            exit;

                        // Blob neuf par chunk : FromBase64 écrase au lieu d'ajouter sur un stream déjà écrit
                        ChunkBlob.CreateOutStream(ChunkOutStr);
                        Base64Convert.FromBase64(Base64Chunk, ChunkOutStr);
                        ChunkBlob.CreateInStream(ChunkInStr);
                        CopyStream(OutStr, ChunkInStr);
                        ChunkSize := ChunkBlob.Length();

                        ReceivedSizeGlobal += ChunkSize;

                        // speed / duration
                        EstRemainingDur := Round((TotalSizeGlobal / ReceivedSizeGlobal * (CurrentDateTime - StartDT)) - (CurrentDateTime - StartDT), 1000);
                        UploadSpeed := Format(Round(ChunkSize / (CurrentDateTime - LastChunkDT) * 1000 / (1024 * 1024), 0.01)) + ' MB/S';

                        // Update progression
                        Progression := ProgressBar(ReceivedSizeGlobal / TotalSizeGlobal, 8);
                        LastChunkDT := CurrentDateTime;
                    end;

                    trigger FinishUpload()
                    begin
                        if not Uploading then
                            exit;
                        Uploading := false;
                        UploadCompleted := true;
                        // Fermeture auto : l'appelant enchaîne l'import (cf. "TOO Pipou Archive".UploadArchiveFileDialog)
                        CurrPage.Close();
                    end;

                    trigger UploadError(ErrorMessage: Text)
                    begin
                        ResetUpload();
                        Error(ErrorMessage);
                    end;
                }
            }
        }
    }

    trigger OnOpenPage()
    begin
        CancelUploadTxt := CancelUploadLbl;
    end;

    procedure IsUploadCompleted(): Boolean
    begin
        exit(UploadCompleted);
    end;

    procedure GetInStream(var UploadedFileName: Text; var InStr: InStream)
    begin
        if not UploadCompleted then
            Error('No file were uploaded or completed.');
        UploadedFileName := FileName;
        //TempFile.Read(InStr);
        TempBlob.CreateInStream(InStr)
    end;

    local procedure ResetUpload()
    begin
        Clear(TempBlob);
        Uploading := false;
        UploadCompleted := false;
        FileName := '';
        FileSize := '';
        Progression := '';
        UploadSpeed := '';
        EstRemainingDur := 0;
        TotalSizeGlobal := 0;
        ReceivedSizeGlobal := 0;
    end;

    local procedure ProgressBar(ProgressPercent: Decimal; NbChar: Integer) AsciiResult: Text
    var
        i: Integer;
        ProgressChar: Integer;
    begin
        ProgressChar := Round(ProgressPercent * NbChar, 1, '<') + 1;
        for i := 1 to NbChar do begin
            if i < ProgressChar then
                AsciiResult += '▰'
            else
                if i = ProgressChar then
                    AsciiResult += '▴'
                else
                    AsciiResult += '▱';
            if i = NbChar div 2 then
                AsciiResult += Format(Round(ProgressPercent * 100, 1)).PadLeft(2, '0') + '%';
        end;
    end;

    var
        Base64Convert: Codeunit "Base64 Convert";
        TempBlob: Codeunit "Temp Blob";
        Uploading: Boolean;
        UploadCompleted: Boolean;
        LastChunkDT: DateTime;
        StartDT: DateTime;
        EstRemainingDur: Duration;
        ReceivedSizeGlobal: Integer;
        TotalSizeGlobal: Integer;
        OutStr: OutStream;
        CancelUploadTxt: Text;
        FileName: Text;
        FileSize: Text;
        Progression: Text;
        UploadSpeed: Text;
        CancelUploadLbl: Label 'Cancel upload', Comment = 'Annuler le téléversement';
}
