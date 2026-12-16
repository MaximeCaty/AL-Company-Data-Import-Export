/*
    A/B benchmark of the built-in Gzip (codeunit "Data Compression") against the pure-AL zStandard codec
    (codeunit "TOO ZSTD Data Compression") on an uploaded file : compressed size, ratio, encode / decode time and
    throughput, round-trip check (length + SHA-256). Results index : 1 = Gzip, 2 = Zstd.
    Times are the average of Iterations runs (CurrentDateTime, ms resolution : use several iterations on small files).
*/
page 51032 "TOO Compression Benchmark"
{
    ApplicationArea = All;
    Caption = 'Compression Benchmark (Gzip / Zstd)', Comment = 'Banc d''essai compression (Gzip / Zstd)';
    PageType = Card;
    UsageCategory = Tasks;

    layout
    {
        area(Content)
        {
            group(Input)
            {
                Caption = 'Input', Comment = 'Entrée';
                field(FileNameCtrl; FileName)
                {
                    Caption = 'File Name', Comment = 'Nom du fichier';
                    Editable = false;
                    ToolTip = 'Specifies the uploaded file.', Comment = 'Spécifie le fichier chargé.';
                }
                field(OriginalSizeCtrl; OriginalSize)
                {
                    Caption = 'Original Size (bytes)', Comment = 'Taille d''origine (octets)';
                    Editable = false;
                    ToolTip = 'Specifies the size of the uploaded file.', Comment = 'Spécifie la taille du fichier chargé.';
                }
                field(ZstdLevelCtrl; ZstdLevel)
                {
                    Caption = 'Zstd Level', Comment = 'Niveau Zstd';
                    ToolTip = 'Specifies the pure-AL zStandard compression level.', Comment = 'Spécifie le niveau de compression zStandard pur AL.';
                }
                field(IterationsCtrl; Iterations)
                {
                    Caption = 'Iterations', Comment = 'Itérations';
                    MinValue = 1;
                    ToolTip = 'Specifies how many times each compression and decompression runs; times are averaged.', Comment = 'Spécifie le nombre d''exécutions de chaque compression et décompression ; les temps sont moyennés.';
                }
            }
            group(Gzip)
            {
                Caption = 'Gzip (built-in)', Comment = 'Gzip (standard)';
                field(GzipSizeCtrl; CompSize[1])
                {
                    Caption = 'Compressed Size (bytes)', Comment = 'Taille compressée (octets)';
                    Editable = false;
                    ToolTip = 'Specifies the Gzip compressed size.', Comment = 'Spécifie la taille compressée Gzip.';
                }
                field(GzipRatioCtrl; Ratio(1))
                {
                    Caption = 'Ratio %', Comment = 'Ratio %';
                    DecimalPlaces = 2 : 2;
                    Editable = false;
                    ToolTip = 'Specifies the compressed size as a percentage of the original size.', Comment = 'Spécifie la taille compressée en pourcentage de la taille d''origine.';
                }
                field(GzipCompMsCtrl; AvgMs(CompMs[1]))
                {
                    Caption = 'Compress (ms)', Comment = 'Compression (ms)';
                    DecimalPlaces = 0 : 1;
                    Editable = false;
                    ToolTip = 'Specifies the average compression time.', Comment = 'Spécifie le temps moyen de compression.';
                }
                field(GzipCompSpeedCtrl; Speed(CompMs[1]))
                {
                    Caption = 'Compress (MB/s)', Comment = 'Compression (Mo/s)';
                    DecimalPlaces = 2 : 2;
                    Editable = false;
                    ToolTip = 'Specifies the compression throughput on the original size.', Comment = 'Spécifie le débit de compression rapporté à la taille d''origine.';
                }
                field(GzipDecMsCtrl; AvgMs(DecMs[1]))
                {
                    Caption = 'Decompress (ms)', Comment = 'Décompression (ms)';
                    DecimalPlaces = 0 : 1;
                    Editable = false;
                    ToolTip = 'Specifies the average decompression time.', Comment = 'Spécifie le temps moyen de décompression.';
                }
                field(GzipDecSpeedCtrl; Speed(DecMs[1]))
                {
                    Caption = 'Decompress (MB/s)', Comment = 'Décompression (Mo/s)';
                    DecimalPlaces = 2 : 2;
                    Editable = false;
                    ToolTip = 'Specifies the decompression throughput on the original size.', Comment = 'Spécifie le débit de décompression rapporté à la taille d''origine.';
                }
                field(GzipRoundTripCtrl; RoundTripOK[1])
                {
                    Caption = 'Round Trip OK', Comment = 'Aller-retour OK';
                    Editable = false;
                    ToolTip = 'Specifies whether the decompressed data equals the original (length and SHA-256).', Comment = 'Spécifie si les données décompressées sont identiques à l''origine (longueur et SHA-256).';
                }
            }
            group(Zstd)
            {
                Caption = 'Zstd (pure AL)', Comment = 'Zstd (pur AL)';
                field(ZstdSizeCtrl; CompSize[2])
                {
                    Caption = 'Compressed Size (bytes)', Comment = 'Taille compressée (octets)';
                    Editable = false;
                    ToolTip = 'Specifies the Zstd compressed size.', Comment = 'Spécifie la taille compressée Zstd.';
                }
                field(ZstdRatioCtrl; Ratio(2))
                {
                    Caption = 'Ratio %', Comment = 'Ratio %';
                    DecimalPlaces = 2 : 2;
                    Editable = false;
                    ToolTip = 'Specifies the compressed size as a percentage of the original size.', Comment = 'Spécifie la taille compressée en pourcentage de la taille d''origine.';
                }
                field(ZstdCompMsCtrl; AvgMs(CompMs[2]))
                {
                    Caption = 'Compress (ms)', Comment = 'Compression (ms)';
                    DecimalPlaces = 0 : 1;
                    Editable = false;
                    ToolTip = 'Specifies the average compression time.', Comment = 'Spécifie le temps moyen de compression.';
                }
                field(ZstdCompSpeedCtrl; Speed(CompMs[2]))
                {
                    Caption = 'Compress (MB/s)', Comment = 'Compression (Mo/s)';
                    DecimalPlaces = 2 : 2;
                    Editable = false;
                    ToolTip = 'Specifies the compression throughput on the original size.', Comment = 'Spécifie le débit de compression rapporté à la taille d''origine.';
                }
                field(ZstdDecMsCtrl; AvgMs(DecMs[2]))
                {
                    Caption = 'Decompress (ms)', Comment = 'Décompression (ms)';
                    DecimalPlaces = 0 : 1;
                    Editable = false;
                    ToolTip = 'Specifies the average decompression time.', Comment = 'Spécifie le temps moyen de décompression.';
                }
                field(ZstdDecSpeedCtrl; Speed(DecMs[2]))
                {
                    Caption = 'Decompress (MB/s)', Comment = 'Décompression (Mo/s)';
                    DecimalPlaces = 2 : 2;
                    Editable = false;
                    ToolTip = 'Specifies the decompression throughput on the original size.', Comment = 'Spécifie le débit de décompression rapporté à la taille d''origine.';
                }
                field(ZstdRoundTripCtrl; RoundTripOK[2])
                {
                    Caption = 'Round Trip OK', Comment = 'Aller-retour OK';
                    Editable = false;
                    ToolTip = 'Specifies whether the decompressed data equals the original (length and SHA-256).', Comment = 'Spécifie si les données décompressées sont identiques à l''origine (longueur et SHA-256).';
                }
            }
            group(Comparison)
            {
                Caption = 'Zstd vs Gzip', Comment = 'Zstd vs Gzip';
                field(SizeDeltaCtrl; SizeDelta())
                {
                    Caption = 'Size Delta %', Comment = 'Écart de taille %';
                    DecimalPlaces = 2 : 2;
                    Editable = false;
                    ToolTip = 'Specifies the Zstd size relative to Gzip; negative means Zstd is smaller.', Comment = 'Spécifie la taille Zstd par rapport à Gzip ; négatif = Zstd plus petit.';
                }
                field(CompFactorCtrl; TimeFactor(CompMs[2], CompMs[1]))
                {
                    Caption = 'Compress Time Factor (x)', Comment = 'Facteur temps compression (x)';
                    DecimalPlaces = 2 : 2;
                    Editable = false;
                    ToolTip = 'Specifies the Zstd compression time divided by the Gzip one; above 1 means Zstd is slower.', Comment = 'Spécifie le temps de compression Zstd divisé par celui de Gzip ; au-dessus de 1 = Zstd plus lent.';
                }
                field(DecFactorCtrl; TimeFactor(DecMs[2], DecMs[1]))
                {
                    Caption = 'Decompress Time Factor (x)', Comment = 'Facteur temps décompression (x)';
                    DecimalPlaces = 2 : 2;
                    Editable = false;
                    ToolTip = 'Specifies the Zstd decompression time divided by the Gzip one; above 1 means Zstd is slower.', Comment = 'Spécifie le temps de décompression Zstd divisé par celui de Gzip ; au-dessus de 1 = Zstd plus lent.';
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(UploadAndRun)
            {
                Caption = 'Upload File and Run', Comment = 'Charger un fichier et lancer';
                Image = Import;
                ToolTip = 'Upload a file and run the benchmark on it.', Comment = 'Charger un fichier et lancer le banc d''essai.';

                trigger OnAction()
                begin
                    if UploadSource() then
                        RunBenchmark();
                end;
            }
            action(RunAgain)
            {
                Caption = 'Run Again', Comment = 'Relancer';
                Image = Start;
                ToolTip = 'Run the benchmark again on the uploaded file, e.g. after changing the level or iterations.', Comment = 'Relancer le banc d''essai sur le fichier chargé, p. ex. après changement du niveau ou des itérations.';

                trigger OnAction()
                begin
                    RunBenchmark();
                end;
            }
        }
        area(Promoted)
        {
            actionref(UploadAndRun_Promoted; UploadAndRun) { }
            actionref(RunAgain_Promoted; RunAgain) { }
        }
    }

    trigger OnOpenPage()
    begin
        Iterations := 1;
        ZstdLevel := ZstdLevel::Fast;
    end;

    var
        // Globals : streams kept past a local Temp Blob turn empty
        SourceBlob: Codeunit "Temp Blob";
        PackedBlob: Codeunit "Temp Blob";
        UnpackedBlob: Codeunit "Temp Blob";
        ZstdLevel: Enum "TOO ZSTD Level";
        FileName: Text;
        OriginalHash: Text;
        OriginalSize: BigInteger;
        Iterations: Integer;
        RanIterations: Integer;
        CompSize: array[2] of BigInteger;
        CompMs: array[2] of BigInteger;
        DecMs: array[2] of BigInteger;
        RoundTripOK: array[2] of Boolean;

    local procedure UploadSource(): Boolean
    var
        InStr: InStream;
        OutStr: OutStream;
        UploadedName: Text;
        UploadTitleLbl: Label 'Select a file to benchmark', Comment = 'Sélectionner un fichier à tester';
        AllFilesLbl: Label 'All files (*.*)|*.*', Locked = true;
    begin
        if not UploadIntoStream(UploadTitleLbl, '', AllFilesLbl, UploadedName, InStr) then
            exit(false);
        Clear(SourceBlob);
        SourceBlob.CreateOutStream(OutStr);
        CopyStream(OutStr, InStr);
        FileName := UploadedName;
        OriginalSize := SourceBlob.Length();
        exit(true);
    end;

    local procedure RunBenchmark()
    var
        Window: Dialog;
        NoFileErr: Label 'Upload a file first.', Comment = 'Chargez d''abord un fichier.';
        RunningMsg: Label 'Benchmark running...', Comment = 'Banc d''essai en cours...';
    begin
        if OriginalSize = 0 then
            Error(NoFileErr);
        if Iterations < 1 then
            Iterations := 1;
        if GuiAllowed then
            Window.Open(RunningMsg);
        OriginalHash := Sha256(SourceBlob);
        RanIterations := Iterations;
        Bench(1);
        Bench(2);
        if GuiAllowed then
            Window.Close();
        CurrPage.Update(false);
    end;

    /// <summary>Times Iterations compressions then Iterations decompressions with codec Idx (1 = Gzip, 2 = Zstd).</summary>
    local procedure Bench(Idx: Integer)
    var
        DataCompression: Codeunit "Data Compression";
        ZstdCompression: Codeunit "TOO ZSTD Data Compression";
        InStr: InStream;
        OutStr: OutStream;
        Start: DateTime;
        i: Integer;
    begin
        CompMs[Idx] := 0;
        DecMs[Idx] := 0;
        for i := 1 to Iterations do begin
            Clear(PackedBlob);
            SourceBlob.CreateInStream(InStr);
            PackedBlob.CreateOutStream(OutStr);
            Start := CurrentDateTime();
            if Idx = 1 then
                DataCompression.GZipCompress(InStr, OutStr)
            else
                ZstdCompression.Compress(InStr, OutStr, ZstdLevel);
            CompMs[Idx] += CurrentDateTime() - Start;
        end;
        CompSize[Idx] := PackedBlob.Length();

        for i := 1 to Iterations do begin
            Clear(UnpackedBlob);
            PackedBlob.CreateInStream(InStr);
            UnpackedBlob.CreateOutStream(OutStr);
            Start := CurrentDateTime();
            if Idx = 1 then
                DataCompression.GZipDecompress(InStr, OutStr)
            else
                ZstdCompression.Decompress(InStr, OutStr);
            DecMs[Idx] += CurrentDateTime() - Start;
        end;
        RoundTripOK[Idx] := UnpackedBlob.Length() = OriginalSize;
        if RoundTripOK[Idx] then
            RoundTripOK[Idx] := Sha256(UnpackedBlob) = OriginalHash;
    end;

    local procedure Sha256(var TempBlob: Codeunit "Temp Blob"): Text
    var
        CryptographyManagement: Codeunit "Cryptography Management";
        InStr: InStream;
        HashAlgorithmType: Option MD5,SHA1,SHA256,SHA384,SHA512;
    begin
        TempBlob.CreateInStream(InStr);
        exit(CryptographyManagement.GenerateHash(InStr, HashAlgorithmType::SHA256));
    end;

    local procedure Ratio(Idx: Integer): Decimal
    begin
        if OriginalSize = 0 then
            exit(0);
        exit(CompSize[Idx] * 100 / OriginalSize);
    end;

    local procedure AvgMs(TotalMs: BigInteger): Decimal
    begin
        if RanIterations = 0 then
            exit(0);
        exit(TotalMs / RanIterations);
    end;

    /// <summary>Throughput in MB/s on the original size (0 when below the timer resolution).</summary>
    local procedure Speed(TotalMs: BigInteger): Decimal
    begin
        if TotalMs = 0 then
            exit(0);
        exit(OriginalSize * RanIterations / 1048576 / (TotalMs / 1000));
    end;

    local procedure SizeDelta(): Decimal
    begin
        if CompSize[1] = 0 then
            exit(0);
        exit((CompSize[2] - CompSize[1]) * 100 / CompSize[1]);
    end;

    local procedure TimeFactor(ZstdMs: BigInteger; GzipMs: BigInteger): Decimal
    begin
        if GzipMs = 0 then
            exit(0);
        exit(ZstdMs / GzipMs);
    end;
}
