const invoke = (name, args) => new Promise(resolve =>
    Microsoft.Dynamics.NAV.InvokeExtensibilityMethod(name, args, false, resolve));

// Base64 natif via readAsDataURL (on retire le préfixe "data:...;base64,").
// Base64 = 1.33x sur le fil sans échappement JSON ; l'ancien TextDecoder('iso-8859-1')
// était en réalité windows-1252 (~2x sur le fil, octets 0x80-0x9F corrompus en '?' côté AL).
const readChunkBase64 = (blob) => new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result.slice(reader.result.indexOf(',') + 1));
    reader.onerror = () => reject(reader.error);
    reader.readAsDataURL(blob);
});

// Incrémenté à chaque upload et à chaque annulation : une boucle dont l'id n'est plus
// le courant s'arrête (annulation depuis AL, ou nouvel upload après annulation).
let currentUploadId = 0;

// Zone de dépôt visible seulement hors upload. Pendant l'upload, AL affiche fichier/progression ;
// on replie l'iframe au lieu de masquer le usercontrol côté AL (Visible = false détruirait
// l'iframe, donc la boucle d'upload).
function showDropZone(visible) {
    const dropContainer = document.getElementById('dropcontainer');
    if (dropContainer) dropContainer.style.display = visible ? '' : 'none';
    try {
        if (window.frameElement) window.frameElement.style.height = visible ? '' : '0px';
    } catch (e) { /* ignore */ }
    if (visible) {
        const input = document.getElementById('uploadFile');
        if (input) input.value = '';   // permet de re-sélectionner le même fichier
    }
}

// Fonction principale pour uploader le fichier en chunks
async function uploadFileInChunks(file, chunkSize = 1024 * 1024 * 4) {  // default chunk size (4 MB)
    const uploadId = ++currentUploadId;
    const cancelled = () => uploadId !== currentUploadId;
    showDropZone(false);
    try {
        await invoke('StartUpload', [file.name, file.size]);
        let next = readChunkBase64(file.slice(0, chunkSize));
        for (let offset = 0, chunkNumber = 0; offset < file.size; offset += chunkSize, chunkNumber++) {
            const data = await next;
            if (cancelled()) return;
            // Lecture du chunk suivant pendant que AL traite le courant
            if (offset + chunkSize < file.size)
                next = readChunkBase64(file.slice(offset + chunkSize, offset + 2 * chunkSize));
            await invoke('UploadChunk', [data, chunkNumber]);
            if (cancelled()) return;
        }
        await invoke('FinishUpload', []);
        console.log('File Upload finished sucessfully');
    } catch (e) {
        if (cancelled()) return;
        currentUploadId++;
        showDropZone(true);
        Microsoft.Dynamics.NAV.InvokeExtensibilityMethod('UploadError', [String(e)]);
    }
}

// Appelée depuis AL (CurrPage.ChunkedUploader.CancelUpload)
function CancelUpload() {
    currentUploadId++;
    showDropZone(true);
}

// Fonction d'initialisation (appelée au startup, ex: dans startup.js)
function initUploader() {

    var addin = document.getElementById('controlAddIn');

    addin.innerHTML = '<label for="images" class="drop-container card" id="dropcontainer">Upload-Max<span class="drop-title">Drop a file here</span><input type="file" id="uploadFile"><span id="status"></span></label>';

    // Styling
    const dropContainer = document.getElementById("dropcontainer")
    const fileInput = document.getElementById("uploadFile")


    dropContainer.addEventListener("dragover", (e) => {
      // prevent default to allow drop
      e.preventDefault()
    }, false)

    dropContainer.addEventListener("dragenter", () => {
      dropContainer.classList.add("drag-active")
    })

    dropContainer.addEventListener("dragleave", () => {
      dropContainer.classList.remove("drag-active")
    })

    dropContainer.addEventListener("drop", (e) => {
        e.preventDefault()
        dropContainer.classList.remove("drag-active")
        let files = e.dataTransfer.files;
        if (files.length == 1) {
            uploadFileInChunks(files[0]);
        }
    })

    fileInput.addEventListener("change", async (e) => {
        let file = e.target.files[0];
        if (file) {
            uploadFileInChunks(file);
        }
    });
}

// Appel initial (dans startup.js ou directement)
initUploader();
