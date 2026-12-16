controladdin "TOO ChunkedFileUploader"
{
    MinimumHeight = 180;
    MinimumWidth = 380;
    RequestedHeight = 180;
    RequestedWidth = 380;
    StartupScript = 'uploader.js';
    StyleSheets = 'uploader.css';

    // Événements déclenchés par JS
    event StartUpload(UploadedFileName: Text; TotalSize: Integer);
    event UploadChunk(Base64Chunk: Text; ChunkNumber: Integer);
    event FinishUpload();
    event UploadError(ErrorMessage: Text);

    // Stoppe l'envoi des chunks et réaffiche la zone de dépôt
    procedure CancelUpload();
}
