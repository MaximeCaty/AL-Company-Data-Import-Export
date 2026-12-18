codeunit 51015 "TOO Pipou Threads Mgt."
{

    #region Export Thread
    procedure CreateExportThreads(var Archive: Record "TOO Pipou Archive")
    var
        ArchiveTables: Record "TOO Pipou Archive Tables";
        Threads: Record "TOO Pipou Thread";
        FieldCount: Dictionary of [Integer, Integer];
        I: Integer;
        MinSum: Integer;
        MinThread: Integer;
        ThreadTotalRecSize: array[6] of Integer;
        ThreadWeight: array[6] of Integer;
    begin
        // Create thread information record and split table range across threads
        Threads.DeleteAll();

        // Split threads
        // Loop through table in decreasing size order for better splitting
        ArchiveTables.ReadIsolation := ArchiveTables.ReadIsolation::ReadUncommitted;
        ArchiveTables.SetRange("Archive ID", Archive."Archive ID");

        if Archive."Number of Threads" = 1 then begin
            // Single thread
            Threads.Init();
            Threads."Thread No." := 1;
            Threads."Archive ID" := Archive."Archive ID";
            Threads."Archive Name" := Archive."Archive Name";
            ArchiveTables.FindLast();
            Threads."Total Rec. To Process" := Archive."Total Records";
            Threads.Insert();
        end else begin
            // Multiple thread
            // Determine data size per thread

            // Init threads
            for I := 1 to Archive."Number of Threads" do begin
                Threads.Init();
                Threads."Thread No." := I;
                Threads."Archive ID" := Archive."Archive ID";
                Threads."Archive Name" := Archive."Archive Name";
                Threads."Total Rec. To Process" := 0;
                Threads.Insert();
            end;

            // Weight the tables before splitting : the cost of a table is its number of values (records * fields),
            // not its record count. A 300 fields table costs 30 times more per record than a 10 fields one.
            BuildFieldCountPerTable(Archive."Archive ID", FieldCount);
            ArchiveTables.FindSet();
            repeat
                ArchiveTables."Thread Weight" := ComputeWeight(ArchiveTables."No. of Records", ArchiveTables."Table ID", FieldCount);
                ArchiveTables.Modify();
            until (ArchiveTables.Next() = 0);

            // Loop tables in decreasing weight order
            ArchiveTables.SetCurrentKey("Archive ID", "Thread Weight");
            ArchiveTables.SetAscending("Thread Weight", false);
            ArchiveTables.FindSet();
            repeat
                // Find thread with smallest current weight
                MinSum := ThreadWeight[1];
                MinThread := 1;
                for I := 2 to Archive."Number of Threads" do
                    if ThreadWeight[I] < MinSum then begin
                        MinSum := ThreadWeight[I];
                        MinThread := I;
                    end;

                ThreadWeight[MinThread] += ArchiveTables."Thread Weight"; // balancing measure

                ThreadTotalRecSize[MinThread] += ArchiveTables."No. of Records"; // UI progress stays counted in records

                ArchiveTables."Affected Thread" := MinThread;
                ArchiveTables.Modify();

            until (ArchiveTables.Next() = 0);

            // Update threads Size
            Threads.Reset();
            if Threads.FindSet(true) then
                repeat
                    Threads."Total Rec. To Process" := ThreadTotalRecSize[Threads."Thread No."];
                    Threads.Modify();
                until Threads.Next() = 0;
        end;
        Commit(); // need to store the thread for sub sessions
    end;
    #endregion

    #region Import Threads
    procedure CreateImportThreads(var Archive: Record "TOO Pipou Archive")
    var
        ArchiveFiles: Record "TOO Pipou Archive Files";
        ArchiveTables: Record "TOO Pipou Archive Tables";
        Threads: Record "TOO Pipou Thread";
        ImportData: Codeunit "TOO Pipou Import Data"; // one instance for the whole split (EntityRowCount)
        I: Integer;
        MinThread: Integer;
        ThreadTotalRecSize: array[6] of Integer;
        ThreadTotalWeight: array[6] of BigInteger;
        ThreadTotalCost: array[6] of BigInteger;
        Weight: BigInteger;
        Rows: Integer;
        RowWeight: Integer;
        RowFixedCost: Integer;
        KeyWeightCache: Dictionary of [Integer, Integer];
        PerCompany: Dictionary of [Integer, Boolean];
        ThreadWeight: array[6] of Integer;
        NoMetadataErr: Label 'The archive "%1" holds no table metadata.', Comment = 'L''archive "%1" ne contient aucune métadonnée de table.';
    begin
        // Create thread information record and split table range across threads
        Threads.DeleteAll();

        // Split threads
        // Loop through table in decreasing size order for better splitting
        ArchiveFiles.ReadIsolation := ArchiveFiles.ReadIsolation::ReadUncommitted;
        ArchiveFiles.SetRange("Archive ID", Archive."Archive ID");
        ArchiveFiles.ModifyAll("Affected Thread", 0);
        ArchiveFiles.SetRange(Imported, false);
        ArchiveFiles.SetRange("Table Selected For Import", true);
        ArchiveFiles.SetFilter("Matched Table ID", '<>0');
        // Exclude itself
        ArchiveFiles.SetFilter("Table ID", '<>%1&<>%2&<>%3&<>%4&<>%5&<>%6', Database::"TOO Pipou Archive", Database::"TOO Pipou Archive Fields", Database::"TOO Pipou Archive Tables", Database::"TOO Pipou Archive Files", Database::"TOO Pipou Thread", Database::"TOO Temp Blob");

        RowFixedCost := ArchiveRowFixedCost(Archive."Archive ID");
        if Archive."Number of Threads" = 1 then begin
            ArchiveFiles.ModifyAll("Affected Thread", 1);
            // Verify metadata exists
            ArchiveTables.SetRange("Archive ID", Archive."Archive ID");
            if ArchiveTables.IsEmpty() then
                Error(NoMetadataErr, Archive."Archive Name");
            // Weight to process (progress measure of the AL import)
            ArchiveFiles.SetLoadFields("Table ID", "Number Of Recs", "Entity Runs", "Uncompressed Length");
            if ArchiveFiles.FindSet() then
                repeat
                    Rows := EntityRows(Archive, ArchiveFiles, PerCompany, ImportData);
                    RowWeight := ChunkRowWeight(ArchiveFiles."Uncompressed Length", ArchiveFiles."Number Of Recs");
                    ThreadTotalWeight[1] += ChunkWeight(Rows, RowWeight);
                    ThreadTotalCost[1] += ChunkWeight(Rows, ChunkRowCost(RowWeight, RowFixedCost, TableKeyWeight(Archive."Archive ID", ArchiveFiles."Table ID", KeyWeightCache)));
                until ArchiveFiles.Next() = 0;
            ArchiveFiles.SetLoadFields();
            // Create single thread
            Threads.Init();
            Threads."Thread No." := 1;
            Threads."Archive ID" := Archive."Archive ID";
            Threads."Archive Name" := Archive."Archive Name";
            Threads."Total Rec. To Process" := Archive."Total Records";
            Threads."Weight To Process" := ThreadTotalWeight[1];
            Threads."Cost To Process" := ThreadTotalCost[1];
            Threads.Insert();
        end else begin
            // Multiple thread
            // Determine data size per thread

            // Init threads
            for I := 1 to Archive."Number of Threads" do begin
                Threads.Init();
                Threads."Thread No." := I;
                Threads."Archive ID" := Archive."Archive ID";
                Threads."Archive Name" := Archive."Archive Name";
                Threads."Total Rec. To Process" := 0;
                Threads.Insert();
            end;

            // Split per chunk, not per table : a single huge table used to pin one thread while the others idled.
            // Several threads on one table is safe : truncate and index disabling are lock-guarded and done once
            // (see "PreImport Truncated" / "Indexes Disabled" in "TOO Pipou Import Data"), the index rebuild waits
            // for the "Import Completed" flowfield, and the bulk insert drops TABLOCK for row locks when the table
            // is fed by several threads (see TableImportedByMultipleThreads) - measured faster than the table lock.
            // A split per table was tried for the AL import (2026-11-27) : no measurable effect, not kept.
            // Chunks sorted by decreasing uncompressed size (existing SizeSort key, SQL does the sorting) so the
            // greedy split places the heavy chunks first (LPT).
            ArchiveFiles.SetCurrentKey("Archive ID", "Uncompressed Length");
            ArchiveFiles.SetAscending("Uncompressed Length", false);
            ArchiveFiles.SetAutoCalcFields("Matched Table ID");
            if ArchiveFiles.FindSet(true) then
                repeat
                    // System tables (users, access control...) all on one thread : users are imported first and their
                    // security ID map, kept in the session, is applied to the tables keyed by user
                    if ArchiveFiles."Matched Table ID" >= 2000000000 then
                        MinThread := 1
                    else
                        MinThread := LightestThread(ThreadWeight, Archive."Number of Threads");
                    ArchiveFiles."Affected Thread" := MinThread;
                    ArchiveFiles.Modify();
                    // Rows of the imported company : their bytes are the progress measure, their time cost (bytes, fixed
                    // cost per row, keys of the table) the measure of the balancing and of the remaining duration
                    Rows := EntityRows(Archive, ArchiveFiles, PerCompany, ImportData);
                    RowWeight := ChunkRowWeight(ArchiveFiles."Uncompressed Length", ArchiveFiles."Number Of Recs");
                    Weight := ChunkWeight(Rows, ChunkRowCost(RowWeight, RowFixedCost, TableKeyWeight(Archive."Archive ID", ArchiveFiles."Table ID", KeyWeightCache)));
                    ThreadWeight[MinThread] += Weight div 1024 + 1; // in KB, a tiny chunk never weighs 0
                    ThreadTotalRecSize[MinThread] += ArchiveFiles."Number Of Recs";
                    ThreadTotalWeight[MinThread] += ChunkWeight(Rows, RowWeight);
                    ThreadTotalCost[MinThread] += Weight;
                until ArchiveFiles.Next() = 0;

            // Update threads Size
            Threads.Reset();
            if Threads.FindSet(true) then
                repeat
                    Threads."Total Rec. To Process" := ThreadTotalRecSize[Threads."Thread No."];
                    Threads."Weight To Process" := ThreadTotalWeight[Threads."Thread No."];
                    Threads."Cost To Process" := ThreadTotalCost[Threads."Thread No."];
                    Threads.Modify();
                until Threads.Next() = 0;
        end;
        Commit(); // need to store the thread for sub sessions
    end;
    #endregion

    #region Thread Weighting
    local procedure LightestThread(var ThreadWeight: array[6] of Integer; NoOfThreads: Integer) MinThread: Integer
    var
        I: Integer;
        MinSum: Integer;
    begin
        MinSum := ThreadWeight[1];
        MinThread := 1;
        for I := 2 to NoOfThreads do
            if ThreadWeight[I] < MinSum then begin
                MinSum := ThreadWeight[I];
                MinThread := I;
            end;
    end;

    /// <summary>Rows of the chunk the import will insert : those of the imported company (all of them for a shared table).</summary>
    local procedure EntityRows(var Archive: Record "TOO Pipou Archive"; var ArchiveFiles: Record "TOO Pipou Archive Files"; var PerCompany: Dictionary of [Integer, Boolean]; var ImportData: Codeunit "TOO Pipou Import Data"): Integer
    var
        ArchiveTables: Record "TOO Pipou Archive Tables";
        IsPerCompany: Boolean;
    begin
        if not PerCompany.Get(ArchiveFiles."Table ID", IsPerCompany) then begin
            ArchiveTables.SetLoadFields(DataPerCompany);
            if ArchiveTables.Get(ArchiveFiles."Archive ID", ArchiveFiles."Table ID") then
                IsPerCompany := ArchiveTables.DataPerCompany;
            PerCompany.Set(ArchiveFiles."Table ID", IsPerCompany);
        end;
        exit(ImportData.EntityRowCount(ArchiveFiles, IsPerCompany, Archive."Import Entity ID"));
    end;

    /// <summary>
    /// Weight of one row of a chunk, the progress measure of the AL import : the bytes of the decoded chunk per row, so
    /// that long texts and blobs weigh what they carry. From the archive metadata (rawLength, rows) : nothing else is
    /// needed from the writer. 0 when the archive does not state the decoded size : the progress is then in records.
    /// </summary>
    procedure ChunkRowWeight(UncompressedLength: Integer; NoOfRecords: Integer): Integer
    begin
        if NoOfRecords <= 0 then
            exit(0);
        exit(UncompressedLength div NoOfRecords);
    end;

    /// <summary>
    /// Weight of rows of a chunk : rows x ChunkRowWeight, in bytes. Same count on both sides : the total per thread
    /// here, the weight done in "TOO Pipou Import Data".
    /// </summary>
    procedure ChunkWeight(NoOfRecords: Integer; RowWeight: Integer) Weight: BigInteger
    begin
        Weight := NoOfRecords;
        Weight := Weight * RowWeight;
    end;

    /// <summary>
    /// Time cost of one row of a chunk, in bytes of decoded chunk : its bytes (ChunkRowWeight), a fixed cost for the
    /// insert itself (ArchiveRowFixedCost) and a small cost per secondary key of the destination table
    /// (TableKeyWeight). Used where time is at stake (remaining duration, thread balancing), not for the displayed
    /// progress, which stays in real bytes.
    /// </summary>
    procedure ChunkRowCost(RowWeight: Integer; RowFixedCost: Integer; KeyWeight: Integer): Integer
    begin
        exit(RowWeight + RowFixedCost + KeyWeight);
    end;

    /// <summary>
    /// Fixed cost of a row of an archive : twice its average row in bytes, so that over the whole archive the time
    /// cost is 2/3 record count and 1/3 bytes. Measured on the AL import : an insert costs about the same time
    /// whatever the row carries, the bytes only come second. Same value for the split and for every import thread :
    /// taken over all the files of the archive.
    /// </summary>
    procedure ArchiveRowFixedCost(ArchiveID: Guid) RowFixedCost: Integer
    var
        ArchiveFiles: Record "TOO Pipou Archive Files";
        Bytes: Decimal;
        Rows: Decimal;
    begin
        // Summed in AL, not CalcSums : SQL SUM over an Integer column is an int and overflows past 2 GB of archive
        ArchiveFiles.ReadIsolation := ArchiveFiles.ReadIsolation::ReadUncommitted;
        ArchiveFiles.SetRange("Archive ID", ArchiveID);
        ArchiveFiles.SetLoadFields("Uncompressed Length", "Number Of Recs");
        if ArchiveFiles.FindSet() then
            repeat
                Bytes += ArchiveFiles."Uncompressed Length";
                Rows += ArchiveFiles."Number Of Recs";
            until ArchiveFiles.Next() = 0;
        if (Rows <= 0) or (Bytes <= 0) then
            exit(200); // no size in the metadata : the cost is then the record count alone
        RowFixedCost := Round(2 * Bytes / Rows, 1, '>');
    end;

    /// <summary>
    /// Cost of the secondary keys of the destination table of an archive table, per inserted row : 20 per enabled
    /// secondary key kept in SQL, as much again when the key holds SIFT totals (an indexed view updated on every
    /// insert). Measured on the AL import : narrow ledger tables with many keys cost about 3 times more per insert
    /// than wide tables with few. Kept low on purpose : a correction, not the main term. Cached per table.
    /// </summary>
    procedure TableKeyWeight(ArchiveID: Guid; TableID: Integer; var KeyWeightCache: Dictionary of [Integer, Integer]) KeyWeight: Integer
    var
        ArchiveTables: Record "TOO Pipou Archive Tables";
        TableKey: Record "Key";
    begin
        if KeyWeightCache.Get(TableID, KeyWeight) then
            exit;
        ArchiveTables.ReadIsolation := ArchiveTables.ReadIsolation::ReadUncommitted;
        ArchiveTables.SetLoadFields("Matched Table ID");
        if ArchiveTables.Get(ArchiveID, TableID) then
            if ArchiveTables."Matched Table ID" > 0 then begin
                TableKey.SetRange(TableNo, ArchiveTables."Matched Table ID");
                TableKey.SetFilter("No.", '>1'); // the primary key is part of the fixed cost
                TableKey.SetRange(Enabled, true);
                if TableKey.FindSet() then
                    repeat
                        if TableKey.MaintainSQLIndex then
                            KeyWeight += 20;
                        if TableKey.MaintainSIFTIndex and (TableKey.SumIndexFields <> '') then
                            KeyWeight += 20;
                    until TableKey.Next() = 0;
            end;
        KeyWeightCache.Set(TableID, KeyWeight);
    end;

    /// <summary>
    /// Estimated remaining duration of a running process, all threads together. Not rated per thread : threads slow
    /// each other down on the database, a late one speeds up once the others are done.
    /// With a time cost (AL import : "Cost Proceed" / "Cost To Process" of the threads) : what is left at the rate of
    /// the last 3 minutes, so that the estimate follows what the process is doing now (heavy tables, busy server)
    /// instead of the average since the start. Samples are kept in this codeunit instance : the caller keeps the same
    /// one from call to call. Without enough history, or without cost : elapsed time x what is left / what is done.
    /// </summary>
    procedure EstRemainingDuration(Elapsed: Duration; GlobalProgress: Decimal; CostDone: BigInteger; CostTotal: BigInteger) Remaining: Duration
    var
        Now: DateTime;
        Span: Decimal;
        Rate: Decimal;
    begin
        if CostTotal > 0 then begin
            GlobalProgress := CostDone / CostTotal;
            Now := CurrentDateTime();
            // New run : restart the history
            // (two ifs : AL evaluates both sides of an "and", Get on the empty list would throw)
            if RateTimes.Count() > 0 then
                if CostDone < RateCosts.Get(RateCosts.Count()) then begin
                    Clear(RateTimes);
                    Clear(RateCosts);
                end;
            // One sample every 10 s at most, 3 minutes kept
            if RateTimes.Count() = 0 then begin
                RateTimes.Add(Now);
                RateCosts.Add(CostDone);
            end else
                if Now - RateTimes.Get(RateTimes.Count()) >= 10000 then begin
                    RateTimes.Add(Now);
                    RateCosts.Add(CostDone);
                    while (RateTimes.Count() > 2) and (Now - RateTimes.Get(2) >= 180000) do begin
                        RateTimes.RemoveAt(1);
                        RateCosts.RemoveAt(1);
                    end;
                end;
            // Rate over the window, once it spans a minute
            Span := Now - RateTimes.Get(1);
            if (Span >= 60000) and (CostDone > RateCosts.Get(1)) then begin
                Rate := (CostDone - RateCosts.Get(1)) / Span; // cost per ms
                if CostDone >= CostTotal then
                    exit(0);
                exit(Round((CostTotal - CostDone) / Rate + 5000, 10000, '>')); // by 10 s
            end;
        end;
        if GlobalProgress <= 0 then
            exit(0);
        if GlobalProgress > 1 then
            GlobalProgress := 1;
        Remaining := Round(Elapsed * (1 - GlobalProgress) / GlobalProgress + 5000, 10000, '>'); // by 10 s
    end;


    /// <summary>Fields per table of the archive, masked ones left out.</summary>
    local procedure BuildFieldCountPerTable(ArchiveID: Guid; var FieldCount: Dictionary of [Integer, Integer])
    var
        ArchiveFields: Record "TOO Pipou Archive Fields";
        TableFields: Integer;
    begin
        // Single pass over the field metadata instead of one CalcFields per table : the split loops then only do dictionary lookups
        Clear(FieldCount);
        ArchiveFields.ReadIsolation := ArchiveFields.ReadIsolation::ReadUncommitted;
        ArchiveFields.SetRange("Archive ID", ArchiveID);
        ArchiveFields.SetRange(Masked, false); // never present in a chunk : costs nothing to decode
        ArchiveFields.SetLoadFields("Table ID");
        if ArchiveFields.FindSet() then
            repeat
                if not FieldCount.Get(ArchiveFields."Table ID", TableFields) then
                    TableFields := 0;
                FieldCount.Set(ArchiveFields."Table ID", TableFields + 1);
            until ArchiveFields.Next() = 0;
    end;

    local procedure ComputeWeight(NoOfRecords: Integer; TableID: Integer; var FieldCount: Dictionary of [Integer, Integer]) Weight: Integer
    var
        Values: Decimal;
        NoOfFields: Integer;
    begin
        // Weight = values to process, counted in thousands. Decimal intermediate : records * fields overflows an Integer before the division.
        if not FieldCount.Get(TableID, NoOfFields) then
            NoOfFields := 1; // no field metadata : fall back on the record count alone
        Values := NoOfRecords;
        Weight := Round(Values * NoOfFields / 1000, 1, '>'); // rounded up : a small table must not weigh 0 and pile up on thread 1
    end;
    #endregion

    #region Thread Progression
    procedure UpdateThreadUIProgress(ThreadNo: Integer; var AllThreadCompleted: Boolean; var ErrorThrown: Boolean; var ErrorMsg: Text; var ErrorCallStack: Text; var RecProceed: Integer; var TotFileSize: Decimal; var Archive: Record "TOO Pipou Archive") ThreadTxt: Text

    var
        TotCompSize: Decimal;
    begin
        exit(UpdateThreadUIProgress(ThreadNo, AllThreadCompleted, ErrorThrown, ErrorMsg, ErrorCallStack, RecProceed, TotFileSize, TotCompSize, Archive));
    end;

    procedure UpdateThreadUIProgress(ThreadNo: Integer; var AllThreadCompleted: Boolean; var ErrorThrown: Boolean; var ErrorMsg: Text; var ErrorCallStack: Text; var RecProceed: Integer; var TotFileSize: Decimal; var TotCompSize: Decimal; var Archive: Record "TOO Pipou Archive") ThreadTxt: Text
    var
        ActiveSession: Record "Active Session";
        SessionEvent: Record "Session Event";
        Thread: Record "TOO Pipou Thread";
        Mgt: Codeunit "TOO Pipou Mgt.";
        ThreadClosedErr: Label 'Unhandled error in thread %1, thread closed unexpectedly at %2.\Session ID %3 \ Closing comment : %4', Comment = 'Erreur non gérée dans le thread %1, thread fermé de manière inattendue à %2.\ID de session %3 \ Commentaire de fermeture : %4';
    begin
        if not Thread.Get(ThreadNo) then
            exit; // process may be fully completed
        AllThreadCompleted := AllThreadCompleted and (Thread.Status = Thread.Status::"Completed ✅");
        RecProceed += Thread."Total Rec. Proceed";
        TotFileSize += Thread."Files Size (KB)";
        TotCompSize += Thread."Files Compressed Size (KB)";
        if (Thread.Status <> Thread.Status::"Completed ✅") then begin
            // Check for handled Error :
            if Thread.Status = Thread.Status::"❌ Error" then begin
                ErrorThrown := true;
                ErrorMsg := Thread."Error Message";
                ErrorCallStack := Thread."Error CallStack";
            end;
            // Check for time-out and unhandled error
            ActiveSession.SetRange("Session ID", Thread."Session ID");
            if ActiveSession.IsEmpty then begin
                // Look for the closing event error
                SessionEvent.SetRange("Session ID", Thread."Session ID");
                SessionEvent.SetFilter("Event Datetime", '>%1', Thread.SystemCreatedAt);
                SessionEvent.SetFilter("Event Type", '%1|%2|%3', SessionEvent."Event Type"::Logoff, SessionEvent."Event Type"::Stop, SessionEvent."Event Type"::Close);
                if SessionEvent.FindLast() then
                    if SessionEvent.Comment <> '' then begin
                        // Close other threads
                        Thread.SetFilter("Thread No.", '<>%1', ThreadNo);
                        Thread.SetFilter(Status, '<>%1', Thread.Status::"Completed ✅");
                        if Thread.FindSet() then
                            repeat
                                StopSession(Thread."Session ID");
                            until Thread.Next() = 0;
                        // Remove exporting archive residual file partially created
                        if Archive."Process Status" = Archive."Process Status"::"⌛ Exporting" then begin
                            Sleep(500);
                            if Archive.Delete(true) then;
                        end;
                        ErrorThrown := true;
                        ErrorMsg := StrSubstNo(ThreadClosedErr, ThreadNo, SessionEvent."Event Datetime", Thread."Session ID", SessionEvent.Comment);
                    end;
            end;

            // Update UI
            ThreadTxt := 'Thread ' + Format(ThreadNo) + ' : ' + Format(Thread.Status);
            if Thread.Status <> Thread.Status::"Completed ✅" then begin
                if Thread."Weight To Process" > 0 then // AL import : counted in decoded bytes
                    ThreadTxt += '  [' + Mgt.ProgressBar(Thread."Weight Proceed" / Thread."Weight To Process") + ']  '
                else
                    if Thread."Total Rec. To Process" > 0 then
                        ThreadTxt += '  [' + Mgt.ProgressBar(Thread."Total Rec. Proceed" / Thread."Total Rec. To Process") + ']  ';
                if Thread.Status in [Thread.Status::"Exporting Data", Thread.Status::"Compressing - Storing"] then begin
                    ThreadTxt += 'Current Table : ';
                    ThreadTxt += Format(Thread."Current Table") + ' (' + Format(Thread."Current Table Progress %") + '%)';
                end;
                if Thread.Status in [Thread.Status::"Decompressing - Decoding", Thread.Status::"Importing Data", Thread.Status::"Truncating Table", Thread.Status::Commiting] then begin
                    ThreadTxt += 'Current File : ';
                    ThreadTxt += Format(Thread."Current File").Substring(8) + ' (' + Format(Thread."Current File Progress %") + '%)';
                end;
            end;
        end;
    end;
    #endregion


    #region Check Running
    procedure CheckThreadsRunning()
    var
        ActiveSession: Record "Active Session";
        Archive: Record "TOO Pipou Archive";
        Thread: Record "TOO Pipou Thread";
        CanNotRunTwoExportErr: Label 'An another import or export has been detected and is running by user "%1", started at %2.\ Please wait for this process to finish or force kill the session to start over.', Comment = 'Une autre importation ou exportation a été détectée et est en cours d’exécution par l’utilisateur « %1 », démarrant à %2.\ Veuillez attendre la fin de ce processus ou forcer la fermeture de la session pour recommencer.';
    begin
        // Check if another export is running
        Thread.SetFilter(Status, '<>%1&<>%2', Thread.Status::"Completed ✅", Thread.Status::"❌ Error");
        if Thread.FindSet() then
            repeat
                ActiveSession.SetRange("Session ID", Thread."Session ID");
                if not ActiveSession.FindFirst() then begin
                    // Session is not running - remove "exporting" archive
                    Thread.Delete();
                    if Archive.Get(Thread."Archive Name", Thread."Archive ID") then
                        if Archive."Process Status" = Archive."Process Status"::"⌛ Exporting" then
                            Archive.Delete(true);
                end else
                    // Session running - check Archive exists
                    if Archive.Get(Thread."Archive Name", Thread."Archive ID") then
                        Error(CanNotRunTwoExportErr, ActiveSession."User ID", Thread.SystemCreatedAt)
                    else
                        Thread.Delete();
            until Thread.Next() = 0;
    end;
    #endregion

    var
        RateTimes: List of [DateTime];   // EstRemainingDuration : samples of the last minutes
        RateCosts: List of [BigInteger];
}
