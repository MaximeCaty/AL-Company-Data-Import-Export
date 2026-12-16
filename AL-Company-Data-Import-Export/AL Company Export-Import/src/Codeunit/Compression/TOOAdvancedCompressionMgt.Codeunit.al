codeunit 51002 "TOO Advanced Compression Mgt."
{
    // CARC chunk codecs (CARC.md §1.2) : none, gzip, zstd (mandatory) and bsc (optional, OnPrem exe).
    SingleInstance = true;

    /// <summary>CARC compression name of a mode (carc.json "compression").</summary>
    procedure CarcName(CompressMode: Enum "TOO Compression Algo."): Text
    begin
        case CompressMode of
            CompressMode::Gzip:
                exit('gzip');
            CompressMode::zStandard:
                exit('zstd');
            CompressMode::libbsc:
                exit('bsc');
        end;
        exit('none');
    end;

    procedure FromCarcName(Name: Text) CompressMode: Enum "TOO Compression Algo."
    var
        UnsupportedErr: Label 'CARC compression "%1" is not supported by this application.', Comment = 'La compression CARC "%1" n''est pas prise en charge par cette application.';
    begin
        case Name.ToLower().Trim() of
            'none', '':
                exit(CompressMode::None);
            'gzip':
                exit(CompressMode::Gzip);
            'zstd':
                exit(CompressMode::zStandard);
            'bsc':
                exit(CompressMode::libbsc);
        end;
        Error(UnsupportedErr, Name);
    end;

    #region Gen Comp/Dec
    procedure Compress(InputStream: InStream; OutputStream: OutStream; CompressMode: Enum "TOO Compression Algo.")
    var
        CompressLevel: Enum "TOO Compression Level";
    begin
        Compress(InputStream, OutputStream, CompressMode, CompressLevel::Medium);
    end;

    procedure Compress(InputStream: InStream; OutputStream: OutStream; CompressMode: Enum "TOO Compression Algo."; CompressLevel: Enum "TOO Compression Level")
    var
        CompressMgt: Codeunit "Data Compression";
    begin
        case CompressMode of
            CompressMode::None:
                CopyStream(OutputStream, InputStream);

            CompressMode::Gzip:
                CompressMgt.GZipCompress(InputStream, OutputStream);

#if ONPREM
            CompressMode::zStandard:
                ZstandardCompressStream(InputStream, OutputStream, ZstandardLevel(CompressLevel)); // 1 - 22 : 3 = "very fast", 9 = "optimal", 19-22 = ultra

            CompressMode::libbsc:
                LibbscCompressStream(InputStream, OutputStream, LibbscArguments());
#else
            CompressMode::zStandard:
                PureALZstd.Compress(InputStream, OutputStream, PureALZstdLevel(CompressLevel, InputStream.Length()));
#endif
            else
                Error('Compression method "%1" is not supported', CompressMode);
        end
    end;

    /// <summary>Size (bytes) below which an input is "small" : cheaper codec or level (10 KB).</summary>
    procedure SmallInputSize(): Integer
    begin
        exit(10 * 1024);
    end;

#if ONPREM
    /// <summary>zStandard compression level used for each compression level preset.</summary>
    procedure ZstandardLevel(CompressLevel: Enum "TOO Compression Level") Level: Integer
    begin
        case CompressLevel of
            CompressLevel::Fast:
                exit(12);
            CompressLevel::Medium:
                exit(15);
            else
                exit(19);
        end;
    end;

    /// <summary>bsc.exe compression arguments (block size is added by the caller).</summary>
    procedure LibbscArguments() Arguments: Text
    begin
        // Measured on a real archive (505 MB of chunks) : -e2 -p 86.9 MB in 28 s, -e2 -r -s 89.3 MB in 59 s.
        // Our chunks are columnar, so bsc's record reordering and its LZP pass fight the layout more often than they help.
        exit('-e2 -p');
    end;
#else
    /// <summary>Pure AL zStandard level (SaaS) per compression level preset : Medium only for High, above the small input size.</summary>
    procedure PureALZstdLevel(CompressLevel: Enum "TOO Compression Level"; InputLength: Integer): Enum "TOO ZSTD Level"
    begin
        if (CompressLevel = CompressLevel::High) and (InputLength >= SmallInputSize()) then
            exit(Enum::"TOO ZSTD Level"::Medium);
        exit(Enum::"TOO ZSTD Level"::Fast);
    end;
#endif

    procedure Decompress(InputStream: InStream; OutputStream: OutStream; CompressMode: Enum "TOO Compression Algo.")
    var
        CompressMgt: Codeunit "Data Compression";
    begin
        InputStream.ResetPosition();
        case CompressMode of
            CompressMode::None:
                CopyStream(OutputStream, InputStream);

            CompressMode::Gzip:
                CompressMgt.GZipDecompress(InputStream, OutputStream);

#if ONPREM
            CompressMode::zStandard:
                ZstandardDecompressStream(InputStream, OutputStream);

            CompressMode::libbsc:
                LibbscDecompressStream(InputStream, OutputStream);
#else
            CompressMode::zStandard:
                PureALZstd.Decompress(InputStream, OutputStream);
#endif
            else
                Error('Compression method "%1" is not supported', CompressMode);
        end
    end;
    #endregion


    #region Libbsc
#if ONPREM
    procedure LibbscCompressStream(InStream: InStream; OutStream: OutStream; CompressionLevel: Integer) CompressedSize: Integer
    begin
        // Entropy coder level only (0, 1 or 2), 2 has the best ratio, 0 and 1 have no significant speed difference
        exit(LibbscCompressStream(InStream, OutStream, StrSubstNo('-e%1 -r', CompressionLevel)));
    end;

    procedure LibbscCompressStream(InStream: InStream; OutStream: OutStream; CompressionArguments: Text) CompressedSize: Integer
    var
        CompressedFile: File;
        FileOutStr: OutStream;
    begin
        InitBsc();

        // Save the stream to a temp file on the server
        if Erase(TempFileName) then;
        CompressedFile.WriteMode(true);
        if not CompressedFile.Create(TempFileName) then
            Error('Unable to create file %1', TempFileName);
        CompressedFile.CreateOutStream(FileOutStr);
        InStream.ResetPosition();
        CopyStream(FileOutStr, InStream);
        CompressedFile.Close();

        // Prepare bsc compression command
        ExeProcessStartInfo.Arguments := StrSubstNo('e "%1" "%2" %3 -b200', TempFileName, TempFileName + '.bsc', CompressionArguments);
        ExeProcess.StartInfo := ExeProcessStartInfo;

        // Start process and wait
        if not ExeProcess.Start() then begin
            if Erase(TempFileName) then;
            Error('Failed to start bsc.exe process.');
        end;
        ExeProcess.WaitForExit();

        // Remove input file
        if Erase(TempFileName) then;

        if ExeProcess.ExitCode() <> 0 then begin
            if Erase(TempFileName + '.bsc') then; // remove output if any
            Error('Compression process failed. Exit code: %1', ExeProcess.ExitCode());
        end;
        ExeProcess.Close();

        // Read the output file in blob
        CompressedFile.Open(TempFileName + '.bsc');
        CompressedFile.CreateInStream(InStream);
        CopyStream(OutStream, InStream);
        CompressedFile.Close();
        if Erase(TempFileName + '.bsc') then;
    end;

    procedure LibbscDecompressStream(InStream: InStream; OutStream: OutStream) DecompressedSize: Integer
    var
        DecompressedFile: File;
        FileOutStr: OutStream;
    begin
        InitBsc();

        // Save the stream to a temp file on the server
        if Erase(TempFileName) then;
        DecompressedFile.WriteMode(true);
        if not DecompressedFile.Create(TempFileName) then
            Error('Unable to create file %1', TempFileName);
        DecompressedFile.CreateOutStream(FileOutStr);
        InStream.ResetPosition();
        CopyStream(FileOutStr, InStream);
        DecompressedFile.Close();

        // Run bsc decompression command
        ExeProcessStartInfo.Arguments := StrSubstNo('d "%1" "%2"', TempFileName, TempFileName + '.dec');
        ExeProcess.StartInfo := ExeProcessStartInfo;

        // Start process and wait
        if not ExeProcess.Start() then begin
            if Erase(TempFileName) then;
            Error('Failed to start bsc.exe process.');
        end;

        ExeProcess.WaitForExit();

        if Erase(TempFileName) then;

        if ExeProcess.ExitCode() <> 0 then begin
            if Erase(TempFileName + '.dec') then;
            Error('Decompression process failed. Exit code: %1', ExeProcess.ExitCode());
        end;
        ExeProcess.Close();

        // Read decompressed file into OutStream
        DecompressedFile.Open(TempFileName + '.dec');
        DecompressedFile.CreateInStream(InStream);
        CopyStream(OutStream, InStream);
        DecompressedFile.Close();
        if Erase(TempFileName + '.dec') then;
    end;

    local procedure InitBsc()
    begin
        InitExe('bsc.exe');
    end;

    /// <summary>Full path of a compression executable of the service (Add-ins folder first), '' when not deployed.</summary>
    procedure FindExe(ExeName: Text): Text
    begin
        if Exists(System.ApplicationPath() + 'Add-ins\' + ExeName) then
            exit(System.ApplicationPath() + 'Add-ins\' + ExeName);
        if Exists(System.ApplicationPath() + ExeName) then
            exit(System.ApplicationPath() + ExeName);
        exit('');
    end;

    local procedure InitExe(ExeName: Text)
    var
        fileMgt: Codeunit "File Management";
    begin
        ExePath := FindExe(ExeName);
        if ExePath = '' then
            Error('Unable to locate the executable %1. The program should be placed in addin folder : %2', ExeName, System.ApplicationPath() + 'Add-ins\');

        TempFileName := fileMgt.ServerTempFileName('');
        if Erase(TempFileName) then; // in case last batch bugged

        ExeProcess := ExeProcess.Process();
        ExeProcessStartInfo := ExeProcessStartInfo.ProcessStartInfo();
        ExeProcessStartInfo.FileName := ExePath;
        ExeProcessStartInfo.UseShellExecute := false;
        ExeProcessStartInfo.CreateNoWindow := true;
        ExeProcess.StartInfo := ExeProcessStartInfo;
        //end;
    end;
#endif
    #endregion

    #region ZStandard
#if ONPREM
    procedure ZstandardCompressStream(InStream: InStream; OutStream: OutStream; CompressionLevel: Integer)
    var
        Compressed: DotNet Array;
        DotNetArray: DotNet Array;
        DotNetByte: DotNet Byte;
        CompressedStream: DotNet MemoryStream;
        DotNetStream: DotNet Stream;
        CompressionOptions: DotNet TOOZstdCompressionOptions;
        Compressor: DotNet TOOZstdCompressor;
    begin
        DotNetStream := InStream;
        DotNetByte := 0;
        DotNetArray := DotNetArray.CreateInstance(DotNetByte.GetType(), InStream.Length());
        DotNetStream.Position := 0;
        DotNetStream.Read(DotNetArray, 0, InStream.Length());

        CompressionOptions := CompressionOptions.CompressionOptions(CompressionLevel);
        Compressor := Compressor.Compressor(CompressionOptions);
        Compressed := Compressor.Wrap(DotNetArray);
        Compressor.Dispose();
        Clear(DotNetArray);

        // Wrap compressed data into .NET MemoryStream
        CompressedStream := CompressedStream.MemoryStream(Compressed);

        // Reset position before copy
        CompressedStream.Position := 0;
        CompressedStream.CopyTo(OutStream);
    end;

    procedure ZstandardDecompressStream(InStream: InStream; OutStream: OutStream)
    var
        Decompressed: DotNet Array;
        DotNetArray: DotNet Array;
        DotNetByte: DotNet Byte;
        OutMemStream: DotNet MemoryStream;
        DotNetStream: DotNet Stream;
        Decompressor: DotNet TOOZstdDecompressor;
    begin
        DotNetByte := 0;
        DotNetStream := InStream;

        // Convert InStream to byte[]
        DotNetArray := DotNetArray.CreateInstance(DotNetByte.GetType(), InStream.Length);
        DotNetStream.Position := 0;
        DotNetStream.Read(DotNetArray, 0, InStream.Length);
        DotNetStream.Dispose();

        // Deocmpress
        Decompressor := Decompressor.Decompressor();
        Decompressed := Decompressor.Unwrap(DotNetArray);

        // Wrap decompressed array into a stream
        OutMemStream := OutMemStream.MemoryStream(Decompressed);
        Decompressor.Dispose(); // Dispose compressor
        OutMemStream.CopyTo(OutStream);
    end;
#endif
    #endregion

    var
#if ONPREM
        ExePath: Text;
        TempFileName: Text;
        ExeProcess: DotNet TOOProcess;
        ExeProcessStartInfo: DotNet TOOProcessStartInfo;
#else
        PureALZstd: Codeunit "TOO ZSTD Data Compression";
#endif
}
