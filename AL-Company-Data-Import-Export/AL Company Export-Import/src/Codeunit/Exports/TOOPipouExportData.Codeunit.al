codeunit 51005 "TOO Pipou Export Data"
{
    TableNo = "TOO Pipou Thread";


    #region MultiThrd Exp
    procedure MultiThreadExport(var Archive: Record "TOO Pipou Archive")
    var
        OtherArchive: Record "TOO Pipou Archive";
        ArchiveTables: Record "TOO Pipou Archive Tables";
        Thread: Record "TOO Pipou Thread";
        AllThreadCompleted: Boolean;
        ErrorThrown: Boolean;
        GlobalProgress: Decimal;
        RemProgress: Decimal;
        TotCompSize: Decimal;
        TotFileSize: Decimal;
        Win: Dialog;
        ElapsedTime: Duration;
        RemDuration: Duration;
        ArchTotalRecSize: Integer;
        RecProceed: Integer;
        SessionID: Integer;
        NothingToImportLbl: Label 'There is nothing left to import for selected table. Reset the archive import state to redo the import.', Comment = 'Il ne reste rien à importer pour la table sélectionnée. Réinitialisez l''état d''import de l''archive pour refaire l''import.';
        ProgressMsg: Label 'Exporting Data from company #1####\-\Elapsed time : #2########\ Estimated duration : #3#######\-\Global progression :\#4#########\Records : #6######\Compressed Size (KB) : #7#######-\#8######\-\#9######\-\#10######\-\#11######\-\#12######\-\#13######', Comment = 'Exportation des données de la société #1####\-\Temps écoulé : #2########\ Durée estimée : #3#######\-\Progression globale :\#4#########\Enregistrements : #6######\Taille compressée (Ko) : #7#######-\#8######\-\#9######\-\#10######\-\#11######\-\#12######\-\#13######';
        ErrorCallStack, ErrorMessage : Text;
        ThreadTxt: Text;
    begin
        ThreadHelper.CheckThreadsRunning();

        // Verify Archive
        Archive.TestField("Archive ID");
        Archive.TestField("Number of Threads");
        Archive.CalcFields("No. Tables");
        Archive.TestField("No. Tables");
        Archive.TestField("Total Records");
        Archive.TestField("Process Status", Archive."Process Status"::"⌛ Exporting");
        if (Archive."Number of Threads" < 1) or (Archive."Number of Threads" > 6) then
            Error('The number of threads to run the process must be within 1-6 range.');

        // Remove any other pending/failed export
        OtherArchive.SetFilter("Archive ID", '<>%1', Archive."Archive ID");
        OtherArchive.SetRange("Process Status", OtherArchive."Process Status"::"⌛ Exporting");
        OtherArchive.DeleteAll(true);

        // Reset other archive process state
        OtherArchive.SetFilter("Archive ID", '<>%1', Archive."Archive ID");
        OtherArchive.ModifyAll("Process Status", OtherArchive."Process Status"::" ");

        // Split tables ranges across threads
        ThreadHelper.CreateExportThreads(Archive);

        // FK dictionaries : eligibility needs the thread assignment above (the gate prices the per-thread build).
        // Planning only - metadata, no parent table is read here. Each thread builds the dictionaries planned on
        // its own tables when it starts, and waits on the ones another thread owns when it first needs them.
        if Archive."Enable Dictionaries" then begin
            Win.Open('Detecting dictionaries candidat...');
            DictRec.DetectDictionariesFields(Archive);
            // No option dictionary : an Option column is a plain varint (same compressed size as an ordinal map on a
            // real archive, without the per cell member scan nor the shared "opt$" rows).
            Win.Close();
        end;

        // Calc total rec to export based on selected tables
        ArchiveTables.SetRange("Archive ID", Archive."Archive ID");
        ArchiveTables.CalcSums("No. of Records");
        ArchTotalRecSize := ArchiveTables."No. of Records";
        if ArchTotalRecSize = 0 then
            Error(NothingToImportLbl);

        // Set state to exporting
        Archive."Process Status" := Archive."Process Status"::"⌛ Exporting";
        Archive.Version := PipouMgt.ArchiveFormatVersion(); // tells the import how to read the encoding flags
        Archive."Process Started At" := CurrentDateTime;
        Archive.Modify();
        Commit();

        if Archive."Number of Threads" = 1 then begin
            // Debug purpose - foreground run
            Win.Open('Exporting...');
            Thread.Get(1);
            Run(Thread);
            RecProceed := Thread."Total Rec. Proceed";
            TotFileSize := Thread."Files Size (KB)";
            TotCompSize := Thread."Files Compressed Size (KB)";
            Win.Close();
            // OnRun logs a table error on the thread row and exits : without this the caller only saw "no data found"
            if Thread.Get(1) then
                if Thread.Status = Thread.Status::"❌ Error" then
                    ThrowError(Archive, Thread."Error Message", Thread."Error CallStack");
        end else begin
            Win.Open('Starting Threads...');
            // Start sessions
            Thread.Get(1);
            StartSession(SessionID, Codeunit::"TOO Pipou Export Data", CompanyName, Thread);
            if Archive."Number of Threads" > 1 then begin
                Thread.Get(2);
                StartSession(SessionID, Codeunit::"TOO Pipou Export Data", CompanyName, Thread);
            end;
            if Archive."Number of Threads" > 2 then begin
                Thread.Get(3);
                StartSession(SessionID, Codeunit::"TOO Pipou Export Data", CompanyName, Thread);
            end;
            if Archive."Number of Threads" > 3 then begin
                Thread.Get(4);
                StartSession(SessionID, Codeunit::"TOO Pipou Export Data", CompanyName, Thread);
            end;
            if Archive."Number of Threads" > 4 then begin
                Thread.Get(5);
                StartSession(SessionID, Codeunit::"TOO Pipou Export Data", CompanyName, Thread);
            end;
            if Archive."Number of Threads" > 5 then begin
                Thread.Get(6);
                StartSession(SessionID, Codeunit::"TOO Pipou Export Data", CompanyName, Thread);
            end;
            Win.Close();

            StartDT := CurrentDateTime;

            // Monitor thread until all data proceed
            Win.Open(ProgressMsg);
            Win.Update(1, Archive."Exported From Company");

            while (not AllThreadCompleted) do begin
                Sleep(500);

                AllThreadCompleted := true; // false if any thread not completed
                RecProceed := 0;
                TotFileSize := 0;
                TotCompSize := 0;
                SelectLatestVersion();

                // Thread 1 :
                ThreadTxt := ThreadHelper.UpdateThreadUIProgress(1, AllThreadCompleted, ErrorThrown, ErrorMessage, ErrorCallStack, RecProceed, TotFileSize, TotCompSize, Archive);
                Win.Update(8, ThreadTxt);
                if ErrorThrown then
                    ThrowError(Archive, ErrorMessage, ErrorCallStack);

                // Thread 2 :
                if Archive."Number of Threads" > 1 then begin
                    ThreadTxt := ThreadHelper.UpdateThreadUIProgress(2, AllThreadCompleted, ErrorThrown, ErrorMessage, ErrorCallStack, RecProceed, TotFileSize, TotCompSize, Archive);
                    Win.Update(9, ThreadTxt);
                    if ErrorThrown then
                        ThrowError(Archive, ErrorMessage, ErrorCallStack);
                end;
                // Thread 3 :
                if Archive."Number of Threads" > 2 then begin
                    ThreadTxt := ThreadHelper.UpdateThreadUIProgress(3, AllThreadCompleted, ErrorThrown, ErrorMessage, ErrorCallStack, RecProceed, TotFileSize, TotCompSize, Archive);
                    Win.Update(10, ThreadTxt);
                    if ErrorThrown then
                        ThrowError(Archive, ErrorMessage, ErrorCallStack);
                end;
                // Thread 4 :
                if Archive."Number of Threads" > 3 then begin
                    ThreadTxt := ThreadHelper.UpdateThreadUIProgress(4, AllThreadCompleted, ErrorThrown, ErrorMessage, ErrorCallStack, RecProceed, TotFileSize, TotCompSize, Archive);
                    Win.Update(11, ThreadTxt);
                    if ErrorThrown then
                        ThrowError(Archive, ErrorMessage, ErrorCallStack);
                end;
                // Thread 5 :
                if Archive."Number of Threads" > 4 then begin
                    ThreadTxt := ThreadHelper.UpdateThreadUIProgress(5, AllThreadCompleted, ErrorThrown, ErrorMessage, ErrorCallStack, RecProceed, TotFileSize, TotCompSize, Archive);
                    Win.Update(12, ThreadTxt);
                    if ErrorThrown then
                        ThrowError(Archive, ErrorMessage, ErrorCallStack);
                end;
                // Thread 6 :
                if Archive."Number of Threads" > 5 then begin
                    ThreadTxt := ThreadHelper.UpdateThreadUIProgress(6, AllThreadCompleted, ErrorThrown, ErrorMessage, ErrorCallStack, RecProceed, TotFileSize, TotCompSize, Archive);
                    Win.Update(13, ThreadTxt);
                    if ErrorThrown then
                        ThrowError(Archive, ErrorMessage, ErrorCallStack);
                end;

                // Global progression
                GlobalProgress := ((RecProceed / ArchTotalRecSize) + (RecProceed / Archive."Total Records")) / 2;
                Win.Update(4, PipouMgt.ProgressBar(GlobalProgress));
                Win.Update(6, Format(RecProceed) + ' / ' + Format(Archive."Total Records"));
                Win.Update(7, Format(Round(TotCompSize, 1)));

                // Elapsed time
                ElapsedTime := Round(CurrentDateTime - StartDT, 1000);
                Win.Update(2, ElapsedTime);
                // Estimate remaining (after 1% progress)
                if (GlobalProgress >= 0.01) and (ArchTotalRecSize > 0) then begin
                    // multiply elapsed time by remaining % progression (if 25% = x3, 50% = x1, if 75% = x0.33)
                    RemProgress := (1 - GlobalProgress) / GlobalProgress;
                    // round by 10s
                    RemDuration := Round(ElapsedTime * RemProgress + 5000, 10000, '>');
                    Win.Update(3, RemDuration);
                end;
            end;
        end;

        // Finished
    end;

    local procedure ThrowError(var Archive: Record "TOO Pipou Archive"; Msg: Text; ErrorCallStack: Text)
    var
        ActiveSession: Record "Active Session";
        Thread: Record "TOO Pipou Thread";
        ErrorWithStackErr: Label '%1\-\CallStack :\%2', Locked = true;
    begin
        // Kill all other threads
        Thread.SetRange("Archive ID", Archive."Archive ID");
        if Thread.FindSet() then
            repeat
                if (Thread."Session ID" <> 0) and (Thread.Status <> Thread.Status::"Completed ✅") then begin
                    ActiveSession.SetRange("Session ID", Thread."Session ID");
                    if not ActiveSession.IsEmpty then
                        StopSession(Thread."Session ID", 'Stopped by mutex error in another thread');
                end;
            until Thread.Next() = 0;
        // Stop the process and remove partially created archive (along with sub file and meta)
        if Archive.Get(Archive."Archive Name", Archive."Archive ID") then begin
            Archive.Delete(true);
            Commit();
        end;
        Error(ErrorWithStackErr, Msg, ErrorCallStack);
    end;
    #endregion

    #region OnRun (Thread)
    trigger OnRun()
    var
        Archive: Record "TOO Pipou Archive";
        ArchEntity: Record "TOO Pipou Archive Entity";
        ArchFiles: Record "TOO Pipou Archive Files";
        ArchiveTables: Record "TOO Pipou Archive Tables";
        OtherThreads: Record "TOO Pipou Thread";
    begin
        // Everything before the first table, guarded like the export itself : an unguarded error here killed the
        // session outright, and all the foreground could report was the closing comment of the session - a bare
        // platform message, no call stack, nothing pointing at the statement that failed.
        if not PrepareThread(Rec, Archive) then begin
            ReportThreadError(Rec);
            exit;
        end;
        BlobMaxSize := Archive."Blob Max Size";
        OneByte := 1;
        EscapeByte := 255; // CARC dictionary code : the value follows in the escapes (CARC.md §6.7)
        // datetime v = ms since 1753-01-01T00:00:00Z ; taken from the next day, 1753-01-01 itself is 0DT (TOO CARC Codec)
        Evaluate(CarcBaseDT, '1753-01-02T00:00:00Z', 9);
        LoadEntities(Archive);

        // Table range to proceed. Ordered by "Export Order" : the dictionary sources of this thread first, then the
        // tables that depend on no foreign dictionary, then the ones that read a dictionary another thread builds.
        // Nothing ever blocks on a dictionary : a thread that reaches an unbuilt one builds it itself, and the
        // order above only makes that rebuild rare.
        ArchiveTables.ReadIsolation := ArchiveTables.ReadIsolation::ReadUncommitted;
        ArchiveTables.SetCurrentKey("Archive ID", "Affected Thread", "Export Order", "Table ID");
        ArchiveTables.SetRange("Archive ID", Rec."Archive ID");
        if Rec."Thread No." in [0, 1] then
            // Thread 1 or unaffected
            ArchiveTables.SetRange("Affected Thread", 0, Rec."Thread No.")
        else
            // Thread 2+
            ArchiveTables.SetRange("Affected Thread", Rec."Thread No.");


        // Init
        PipouMgt.Initialize(Archive."Blob Max Size", Archive.ClassifiedDataHandling);

        // Loop tables
        LastThreadUpdateDT := CurrentDateTime;
        if ArchiveTables.FindSet() then
            repeat
                if not ExportTableData(Rec, Archive, ArchiveTables) then begin
                    PipouMgt.LogALErrorMessage(ArchiveFile, GetLastErrorText(), GetLastErrorCallStack());
                    Rec.Status := Rec.Status::"❌ Error";
                    Rec."Error Message" := CopyStr(GetLastErrorText(), 1, MaxStrLen(Rec."Error Message"));
                    Rec."Error CallStack" := CopyStr(GetLastErrorCallStack(), 1, MaxStrLen(Rec."Error CallStack"));
                    Rec.Modify();
                    Commit();
                    exit;
                end;
                // A table that was supposed to fill its dictionaries inline but ended before its record loop leaves
                // them unbuilt : read here rather than letting another thread wait for something that never comes.
                if InlineDictTables.ContainsKey(ArchiveTables."Table ID") then
                    DictRec.PublishPendingDictionaries(Archive, ArchiveTables."Table ID");
            until ArchiveTables.Next() = 0;

        // All thread completed, update archive + remove threads
        OtherThreads.SetRange("Archive ID", Archive."Archive ID");
        OtherThreads.SetFilter("Thread No.", '<>%1', Rec."Thread No.");
        OtherThreads.SetFilter(Status, '<>%1', OtherThreads.Status::"Completed ✅");
        if OtherThreads.IsEmpty() then begin
            Archive.Get(Archive."Archive Name", Archive."Archive ID");
            Archive."Process Status" := Archive."Process Status"::"✅ Exported";
            if Archive."Process Started At" <> 0DT then
                Archive."Export Duration" := CurrentDateTime - Archive."Process Started At";
            // Count files
            ArchFiles.SetRange("Archive ID", Archive."Archive ID");
            ArchFiles.SetRange("Archive Name", Archive."Archive Name");
            Archive."No. Files" := ArchFiles.Count();
            // Count records and file size
            OtherThreads.Reset();
            OtherThreads.SetRange("Archive ID", Archive."Archive ID");
            OtherThreads.SetRange(Status);
            OtherThreads.CalcSums("Total Rec. Proceed", "Files Size (KB)", "Files Compressed Size (KB)");
            Archive."Total Records" := OtherThreads."Total Rec. Proceed";
            Archive."Files Size (KB)" := OtherThreads."Files Size (KB)";
            Archive."Files Compressed Size (KB)" := OtherThreads."Files Compressed Size (KB)";
            if Archive."Files Size (KB)" > 0 then
                Archive."Compression Ratio (%)" := 100 * (1 - (Archive."Files Compressed Size (KB)" / Archive."Files Size (KB)"));
            Archive.Modify();
            ArchEntity.UpdateTotalRecords(Archive."Archive ID");
            Commit();
            // Remove all threads  1sec later (in case GUI waiting for Completed state)
            Sleep(1000);
            OtherThreads.Reset();
            OtherThreads.SetRange("Archive ID", Archive."Archive ID");
            OtherThreads.DeleteAll();
        end else begin
            // Mark thread as completed
            Rec.Status := Rec.Status::"Completed ✅";
            Rec.Modify();
        end;
        Commit();
    end;

    [TryFunction]
    local procedure PrepareThread(var Rec: Record "TOO Pipou Thread"; var Archive: Record "TOO Pipou Archive")
    begin
        // Set thread status as started. The record travelled through StartSession as a snapshot taken by the
        // foreground before the session existed : re-read before writing it, a Modify on the snapshot is a write
        // against a row version this session never observed.
        Rec.Get(Rec."Thread No.");
        Rec."Session ID" := SessionId();
        Rec.Status := Rec.Status::"Exporting Data";
        Rec.Modify();
        Commit();

        // Initialize
        Archive.Get(Rec."Archive Name", Rec."Archive ID");
        // Read here and not in OnRun : the gate below is the first use of the flag, and an assignment sitting after
        // this call left it false for the whole build, which silently disabled every dictionary of the archive.
        EnableArchiveDict := Archive."Enable Dictionaries";
        EnableCodecs := Archive."Enable Columns Transcoding";

        // FK dictionaries : build the ones planned on the tables of this thread, then export straight away. The
        // preparation is split across the threads instead of being a sequential barrier, and a column encoded
        // against a parent owned by another thread waits for that dictionary on its first cell.
        // Most of them are not read here at all : "InlineDictTables" carries the parents whose dictionary is filled
        // from their own export loop below, which is a full read of the parent this thread was going to do anyway.
        if EnableArchiveDict then begin
            Rec.Status := Rec.Status::"Building Dictionaries";
            Rec.Modify();
            Commit();
            DictRec.BuildThreadDictionaries(Archive, Rec."Thread No.", InlineDictTables);
            Rec.Get(Rec."Thread No."); // the build commits, and a foreign thread may have written this row meanwhile
            Rec.Status := Rec.Status::"Exporting Data";
            Rec.Modify();
            Commit();
        end;
    end;

    local procedure ReportThreadError(var Rec: Record "TOO Pipou Thread")
    var
        ErrCallStack: Text;
        ErrText: Text;
    begin
        // Same reporting path as an error raised inside ExportTableData : the log row carries the call stack, the
        // thread row carries the message the foreground dialog reads.
        ErrText := GetLastErrorText();
        ErrCallStack := GetLastErrorCallStack();
        Clear(ArchiveFile);
        ArchiveFile."Archive Name" := Rec."Archive Name";
        ArchiveFile."Archive ID" := Rec."Archive ID";
        ArchiveFile."Affected Thread" := Rec."Thread No.";
        ArchiveFile."File Name" := 'preparing thread...';
        PipouMgt.LogALErrorMessage(ArchiveFile, ErrText, ErrCallStack);
        if Rec.Get(Rec."Thread No.") then begin
            Rec.Status := Rec.Status::"❌ Error";
            Rec."Error Message" := CopyStr(ErrText, 1, MaxStrLen(Rec."Error Message"));
            Rec."Error CallStack" := CopyStr(ErrCallStack, 1, MaxStrLen(Rec."Error CallStack"));
            Rec.Modify();
        end;
        Commit();
    end;
    #endregion


    #region ExportTbleData
    // CARC writer (CARC.md). Every column gets a codec decided once per table from the field metadata (CARC.md §10.1,
    // no trial) and kept in ColMode, one write branch per cell :
    //   1 bool plain        2 i32 varint       3 i32 delta (key)   4 i64 varint       5 i64 delta (key)
    //   6 dec plain         7 date delta (key) 8 time varint       9 datetime delta   10 guid plain
    //   11 text plain       12 text front      13 text tabledict   14 text global (FK) 20 date plain
    //   16 dateformula text 17 recordid ref    18 blob plain       19 tablefilter text
    //   Codecs off ("Enable Columns Transcoding" = false) : 21 i32 plain, 22 i64 plain, 23 time plain, 24 datetime
    //   plain, 20 for every date, 11 for every text but the FK dictionaries (14) ; no sample plan.
    // The first rows of the table then refine the plan (PlanFromSample) : front for the text columns ordered like the
    // key, sameAs (CARC.md §8.1) for the columns equal to another one on most rows.
    // Measured 2026-11-05 on a real archive (3.3 GB raw, bsc) : date plain -0.9 %, front -4.8 %, sameAs -3.6 % and
    // -17 % of compressor input ; datetime planes / plain / varint and guid planes were all larger than below.
    // The rows of a table are exported company after company (CARC entities), in primary key order : small companies
    // share a chunk ("mixed chunk", whole entities only), a company that does not fit gets chunks of its own.
    [TryFunction]
    procedure ExportTableData(var Thread: Record "TOO Pipou Thread"; var Archive: Record "TOO Pipou Archive"; var Table: Record "TOO Pipou Archive Tables")
    var
        E: Integer;
        EntityRows: Integer;
        EstBytes: Decimal;
    begin
        // Ignore export of it self
        if Table."Table ID" in [Database::"TOO Pipou Archive Files", Database::"TOO Pipou Archive", Database::"TOO Pipou Import Log", Database::"TOO Pipou Archive Fields", Database::"TOO Pipou Archive Tables", Database::"TOO Pipou Thread", Database::"TOO Pipou Archive Dict.", Database::"TOO Pipou Archive Entity"] then
            exit;
        if Table."No. of Records" = 0 then
            exit;

        // reset
        TableRecPos := 0;
        UnCheckedPos := 0;
        TableChunkNo := 0;
        TableClosedBytes := 0;
        InlineDictCount := 0;
        if not SetupColumns(Thread, Archive, Table) then
            exit; // nothing exported for this table

        SetupInlineDictionaries(Archive, Table);

        // Shared table (DataPerCompany = false) : one pass, entity 0
        if Table.DataPerCompany then
            TableEntityCount := EntityIds.Count()
        else
            TableEntityCount := 1;

        PlanFromSample(Archive, Table);

        StartChunk();
        LastThreadUpdateDT := CurrentDateTime;
        for E := 1 to TableEntityCount do begin
            if Table.DataPerCompany then begin
                CurEntityID := EntityIds.Get(E);
                OpenEntity(Table, EntityNames.Get(E), true);
            end else begin
                CurEntityID := 0;
                OpenEntity(Table, Archive."Exported From Company", true);
            end;

            EntityRows := RecRef.Count();
            if EntityRows > 0 then begin
                // Mixed chunk rule (CARC.md §3.3) : a company joins the open chunk only whole and within the mixed
                // budget, estimated from the bytes per row the table has written so far
                if ChunkRows > 0 then begin
                    EstBytes := 0;
                    if TableRecPos > 0 then
                        EstBytes := (TableClosedBytes + CurrentChunkBytes()) / TableRecPos * EntityRows;
                    if ChunkOwn or (CurrentChunkBytes() + EstBytes > PipouMgt.MixedChunkMaxSize()) then begin
                        CloseChunk(Thread, Archive, Table);
                        StartChunk();
                    end;
                end;
                RunBegin(CurEntityID);
                ExportEntityRows(Thread, Archive, Table);
                RunFlush();
                // A company split over several chunks owns them : the next company starts a fresh one
                if ChunkOwn and (ChunkRows > 0) and (E < TableEntityCount) then begin
                    CloseChunk(Thread, Archive, Table);
                    StartChunk();
                end;
            end;
            RecRef.Close();
        end;
        TableRecPos += UnCheckedPos;
        ThreadRecProceed += UnCheckedPos;
        UnCheckedPos := 0;

        // Dictionaries filled by the loops above (every company) : published before the last chunk is compressed,
        // so a thread that reaches one of them finds it built instead of rebuilding it itself.
        if InlineDictCount > 0 then
            DictRec.WriteDictionaries(Archive, Table."Table ID", InlineFileNames, InlineValues);

        if ChunkRows > 0 then
            CloseChunk(Thread, Archive, Table);

        // Dictionaries this table really used : "FieldAllEmpty" means "column never written to a chunk" (CloseChunk).
        // A dictionary no table marks here is left out of the archive.
        for I := 1 to FieldsCount do
            if (ColMode[I] = 14) and not FieldAllEmpty[I] then begin
                Tablefields.Get(Archive."Archive ID", Table."Table ID", FieldIDList[I]);
                DictRec.MarkUsed(Archive."Archive ID", Tablefields."Dictionary File Name");
            end;
    end;

    /// <summary>Column plan of the table : codec per field, masked and dictionary flags stamped for carc.json.</summary>
    local procedure SetupColumns(var Thread: Record "TOO Pipou Thread"; var Archive: Record "TOO Pipou Archive"; var Table: Record "TOO Pipou Archive Tables"): Boolean
    var
        Kind: Integer;
        IsPK: Boolean;
        Masked: Boolean;
    begin
        FieldsCount := 0;
        LocDictCount := 0;
        Clear(LocDictList);
        Clear(LocValList);
        Clear(LoadFieldIds);
        Tablefields.ReadIsolation := Tablefields.ReadIsolation::ReadUncommitted;
        Tablefields.SetRange("Archive ID", Archive."Archive ID");
        Tablefields.SetRange("Table ID", Table."Table ID");
        if not Tablefields.FindSet(false) then
            exit(false);
        repeat
            Kind := Codec.KindOf(Tablefields."Field Type");
            Masked := (Kind = 0) or PipouMgt.IsFieldAnonymized(Tablefields, Archive.ClassifiedDataHandling);
            // Dictionary : only Code/Text (FK) columns, never a masked one. Gated on the archive flag too : a stale
            // "Use Dictionary" would otherwise name a dictionary nobody builds. Options are plain varints.
            FieldIsDict := EnableArchiveDict and Tablefields."Use Dictionary" and not Masked and (Tablefields."Field Type" <> Tablefields."Field Type"::Option);
            // Stamp what the column actually gets : carc.json is written from these flags
            if (Tablefields."Use Dictionary" <> FieldIsDict) or (Tablefields.Masked <> Masked) or (Tablefields.Kind <> Kind) then begin
                StampedFields.Get(Tablefields."Archive ID", Tablefields."Table ID", Tablefields."Field ID");
                StampedFields."Use Dictionary" := FieldIsDict;
                StampedFields.Masked := Masked;
                StampedFields.Kind := Kind;
                StampedFields.Modify();
            end;
            if not Masked then begin
                FieldsCount += 1;
                FieldIDList[FieldsCount] := Tablefields."Field ID";
                LoadFieldIds.Add(Tablefields."Field ID");
                FieldAllEmpty[FieldsCount] := true;
                SameSrc[FieldsCount] := 0;
                IsSameSrc[FieldsCount] := false;
                IsPK := Tablefields."Part of Primary Key";
                case Tablefields."Field Type" of
                    Tablefields."Field Type"::Boolean:
                        ColMode[FieldsCount] := 1;
                    Tablefields."Field Type"::Integer, Tablefields."Field Type"::Option:
                        if IsPK then
                            ColMode[FieldsCount] := 3
                        else
                            ColMode[FieldsCount] := 2;
                    Tablefields."Field Type"::BigInteger, Tablefields."Field Type"::Duration:
                        if IsPK then
                            ColMode[FieldsCount] := 5
                        else
                            ColMode[FieldsCount] := 4;
                    Tablefields."Field Type"::Decimal:
                        ColMode[FieldsCount] := 6;
                    Tablefields."Field Type"::Date:
                        // delta only pays on a key ; an unordered date only adds noise to its differences
                        if IsPK then
                            ColMode[FieldsCount] := 7
                        else
                            ColMode[FieldsCount] := 20;
                    Tablefields."Field Type"::Time:
                        ColMode[FieldsCount] := 8;
                    Tablefields."Field Type"::DateTime:
                        ColMode[FieldsCount] := 9;
                    Tablefields."Field Type"::GUID, Tablefields."Field Type"::Media, Tablefields."Field Type"::MediaSet:
                        ColMode[FieldsCount] := 10;
                    Tablefields."Field Type"::DateFormula:
                        ColMode[FieldsCount] := 16;
                    Tablefields."Field Type"::RecordID:
                        ColMode[FieldsCount] := 17;
                    Tablefields."Field Type"::BLOB:
                        ColMode[FieldsCount] := 18;
                    Tablefields."Field Type"::TableFilter:
                        ColMode[FieldsCount] := 19;
                    else // Code, Text
                        if FieldIsDict then
                            ColMode[FieldsCount] := 14
                        else
                            if IsPK then
                                ColMode[FieldsCount] := 12
                            else
                                ColMode[FieldsCount] := 13;
                end;
                // Codecs off : the plain layout of the kind (CARC.md §5). FK dictionaries (14) have their own option.
                if not EnableCodecs then
                    case ColMode[FieldsCount] of
                        2, 3:
                            ColMode[FieldsCount] := 21;
                        4, 5:
                            ColMode[FieldsCount] := 22;
                        7:
                            ColMode[FieldsCount] := 20;
                        8:
                            ColMode[FieldsCount] := 23;
                        9:
                            ColMode[FieldsCount] := 24;
                        12, 13:
                            ColMode[FieldsCount] := 11;
                    end;
                case ColMode[FieldsCount] of
                    13: // tabledict, one dictionary per chunk (reset bit) : no state across chunks, any thread imports any chunk
                        begin
                            LocDictCount += 1;
                            LocSlot[FieldsCount] := LocDictList.Count() + 1;
                            LocDictList.Add(NewLocDict());
                            LocValList.Add(NewInlineValues());
                            LocCount[FieldsCount] := 0;
                        end;
                    14: // FK archive dictionary : one hashtable per parent, reached by index from the hot loop
                        begin
                            DictFileName := Tablefields."Dictionary File Name";
                            if not DictIdxByName.Get(DictFileName, DictIdx) then begin
                                ExpDictList.Add(DictRec.LoadExportDictionary(Archive, DictFileName, Thread."Thread No."));
                                DictIdx := ExpDictList.Count();
                                // Only a resolved dictionary is cached : an empty one is not built yet (its parent is
                                // this very table), the tables exported later must get the real hashtable.
                                if ExpDictList.Get(DictIdx).Count() > 0 then
                                    DictIdxByName.Set(DictFileName, DictIdx);
                            end;
                            FieldDictIdx[FieldsCount] := DictIdx;
                        end;
                end;
            end;
        until Tablefields.Next() = 0;
        exit(FieldsCount > 0);
    end;

    /// <summary>The primary key column a dictionary holds is read by the export loop : planned dictionaries are filled from it.</summary>
    local procedure SetupInlineDictionaries(var Archive: Record "TOO Pipou Archive"; var Table: Record "TOO Pipou Archive Tables")
    begin
        if not EnableArchiveDict then
            exit;
        if not InlineDictTables.ContainsKey(Table."Table ID") then
            exit;
        if not DictRec.GetInlineDictionaries(Archive."Archive ID", Table."Table ID", InlineFileNames, InlineFieldNos, InlineDedup) then
            exit;
        // Several companies : the same key value comes back once per company, the dictionary keeps it once
        if Table.DataPerCompany and (EntityIds.Count() > 1) then
            InlineDedup := true;
        Clear(InlineValues);
        InlineDictCount := InlineFileNames.Count();
        if InlineDictCount > ArrayLen(InlineCapIdx) then
            InlineDictCount := ArrayLen(InlineCapIdx);
        InlineColumnMissing := false;
        for K := 1 to InlineDictCount do begin
            // A primary key field is never masked, so it is always a column
            InlineCapIdx[K] := 0;
            for I := 1 to FieldsCount do
                if FieldIDList[I] = InlineFieldNos.Get(K) then
                    InlineCapIdx[K] := I;
            if InlineCapIdx[K] = 0 then
                InlineColumnMissing := true;
            InlineValues.Add(NewInlineValues()); // fresh instance : AL collections are reference types
        end;
        // A planned column that this table does not export : leave the whole table to PublishPendingDictionaries
        if InlineColumnMissing then
            InlineDictCount := 0;
    end;

    /// <summary>
    /// Refines the column plan from the first rows of the table (CARC.md §10.1 "decided once per table from the schema
    /// and the first rows") : front for the text columns sorted like the key, sameAs for the columns equal to an
    /// earlier one on most rows. Decided once, kept for every chunk and company of the table.
    /// </summary>
    local procedure PlanFromSample(var Archive: Record "TOO Pipou Archive"; var Table: Record "TOO Pipou Archive Tables")
    var
        SampleCol: array[200] of Integer;  // sampled column -> column index (FieldRefArr)
        SampleGrp: array[200] of Integer;  // value kind : 1 dec, 2 datetime, 3 guid, 4 text
        SampleNE: array[200] of Integer;   // non empty rows of the sample
        SampleRole: array[200] of Integer; // 0 none, 1 sameAs source, 2 sameAs target
        PairA: array[1000] of Integer;
        PairB: array[1000] of Integer;
        PairScore: array[1000] of Integer;
        SampleDec: Decimal;
        SampleDT: DateTime;
        SampleGuid: Guid;
        SampleText: Text;
        SamplePrev: Text;
        Best, C, CA, CB, Checked, E, Eq, EqNE, Hits, L, M, P, PairCount, R, Rows, SampleCount, Shared, Total : Integer;
    begin
        // Codecs off : no front, no sameAs
        if not EnableCodecs then
            exit;
        // Small tables : the read and the pair search cost more than the few bytes they could save
        if Table."No. of Records" < 1000 then
            exit;
        // Candidates : the kinds where sameAs or front measured a gain. The SystemId is unique per record, never
        // equal to another column of its own row.
        SampleCount := 0;
        for C := 1 to FieldsCount do
            if (ColMode[C] in [6, 9, 10, 11, 12, 13, 14]) and (FieldIDList[C] <> SystemIdFieldNo()) then
                if SampleCount < ArrayLen(SampleCol) then begin
                    SampleCount += 1;
                    SampleCol[SampleCount] := C;
                    case ColMode[C] of
                        6:
                            SampleGrp[SampleCount] := 1;
                        9:
                            SampleGrp[SampleCount] := 2;
                        10:
                            SampleGrp[SampleCount] := 3;
                        else
                            SampleGrp[SampleCount] := 4;
                    end;
                end;
        if SampleCount = 0 then
            exit;

        // First rows of the first company holding some, every value as text ('' = empty value of its kind)
        E := 0;
        Rows := 0;
        while (Rows = 0) and (E < TableEntityCount) do begin
            E += 1;
            if Table.DataPerCompany then
                OpenEntity(Table, EntityNames.Get(E), false)
            else
                OpenEntity(Table, Archive."Exported From Company", false);
            if RecRef.FindSet(false) then
                repeat
                    Rows += 1;
                    for C := 1 to SampleCount do
                        case SampleGrp[C] of
                            1:
                                begin
                                    SampleDec := FieldRefArr[SampleCol[C]].Value;
                                    if SampleDec = 0 then
                                        SampleVal[C, Rows] := ''
                                    else
                                        SampleVal[C, Rows] := Format(SampleDec, 0, 9);
                                end;
                            2:
                                begin
                                    SampleDT := FieldRefArr[SampleCol[C]].Value;
                                    if SampleDT = 0DT then
                                        SampleVal[C, Rows] := ''
                                    else
                                        SampleVal[C, Rows] := Format(SampleDT, 0, 9);
                                end;
                            3:
                                begin
                                    SampleGuid := FieldRefArr[SampleCol[C]].Value;
                                    if IsNullGuid(SampleGuid) then
                                        SampleVal[C, Rows] := ''
                                    else
                                        SampleVal[C, Rows] := Format(SampleGuid);
                                end;
                            else
                                SampleVal[C, Rows] := FieldRefArr[SampleCol[C]].Value;
                        end;
                until (RecRef.Next() = 0) or (Rows >= ArrayLen(SampleVal, 2));
            RecRef.Close();
        end;
        if Rows < 100 then
            exit;

        for C := 1 to SampleCount do begin
            for R := 1 to Rows do
                if SampleVal[C, R] <> '' then
                    SampleNE[C] += 1;

            // front for a text column whose values share at least 30 % of their characters with the previous one
            // (ordered like the key : document numbers, codes numbered in sequence). Below that it loses to plain.
            if ColMode[SampleCol[C]] = 13 then begin
                Shared := 0;
                Total := 0;
                SamplePrev := '';
                for R := 1 to Rows do begin
                    SampleText := SampleVal[C, R];
                    L := StrLen(SampleText);
                    M := StrLen(SamplePrev);
                    if M > L then
                        M := L;
                    P := 0;
                    while P < M do begin
                        if SampleText[P + 1] <> SamplePrev[P + 1] then
                            break;
                        P += 1;
                    end;
                    Shared += P;
                    Total += L;
                    SamplePrev := SampleText;
                end;
                if (Total > 0) and (Shared * 10 >= Total * 3) then begin
                    ColMode[SampleCol[C]] := 12;
                    LocDictCount -= 1;
                end;
            end;
        end;

        // sameAs candidates : B equal to an earlier column A (same kind) on >= 70 % of the rows, and on half of the
        // rows where B holds a value (two mostly empty columns are equal for nothing). A is earlier in the column
        // order, so WriteRow has its value of the row when it reaches B.
        PairCount := 0;
        for CB := 2 to SampleCount do
            if SampleNE[CB] * 20 >= Rows then
                for CA := 1 to CB - 1 do
                    if (SampleGrp[CA] = SampleGrp[CB]) and (PairCount < ArrayLen(PairA)) then begin
                        // Quick reject on the first 32 values of B : unrelated columns cost 32 compares, not a full pass
                        Checked := 0;
                        Hits := 0;
                        R := 0;
                        while (R < Rows) and (Checked < 32) do begin
                            R += 1;
                            if SampleVal[CB, R] <> '' then begin
                                Checked += 1;
                                if SampleVal[CA, R] = SampleVal[CB, R] then
                                    Hits += 1;
                            end;
                        end;
                        if Hits * 2 >= Checked then begin
                            Eq := 0;
                            EqNE := 0;
                            for R := 1 to Rows do
                                if SampleVal[CA, R] = SampleVal[CB, R] then begin
                                    Eq += 1;
                                    if SampleVal[CB, R] <> '' then
                                        EqNE += 1;
                                end;
                            if (Eq * 10 >= Rows * 7) and (EqNE * 2 >= SampleNE[CB]) then begin
                                PairCount += 1;
                                PairA[PairCount] := CA;
                                PairB[PairCount] := CB;
                                PairScore[PairCount] := Eq;
                            end;
                        end;
                    end;

        // Best pairs first ; a source is never a target itself and a target has one source (CARC.md §8)
        repeat
            Best := 0;
            for P := 1 to PairCount do
                if PairScore[P] > 0 then
                    if Best = 0 then
                        Best := P
                    else
                        if PairScore[P] > PairScore[Best] then
                            Best := P;
            if Best <> 0 then begin
                CA := PairA[Best];
                CB := PairB[Best];
                if (SampleRole[CB] = 0) and (SampleRole[CA] <> 2) then begin
                    SampleRole[CB] := 2;
                    SampleRole[CA] := 1;
                    SameSrc[SampleCol[CB]] := SampleCol[CA];
                    IsSameSrc[SampleCol[CA]] := true;
                end;
                PairScore[Best] := 0;
            end;
        until Best = 0;

        // Audit fields left free : SystemModifiedAt / By sameAs SystemCreatedAt / By. Equal on every record never
        // modified, often below 70 % on the first rows (old records, modified since) while far above it later in the
        // table. A fallback only : a better pair found above wins (measured, e.g. EndedOn = SystemModifiedAt).
        PairAuditFields(SampleCount, SampleCol, SampleNE, SampleRole, 2000000003, 2000000001);
        PairAuditFields(SampleCount, SampleCol, SampleNE, SampleRole, 2000000004, 2000000002);
        Clear(SampleVal); // free RAM
    end;

    /// <summary>Field <paramref name="TargetNo"/> sameAs field <paramref name="SourceNo"/> when both are sampled, free, and the target holds values.</summary>
    local procedure PairAuditFields(SampleCount: Integer; var SampleCol: array[200] of Integer; var SampleNE: array[200] of Integer; var SampleRole: array[200] of Integer; TargetNo: Integer; SourceNo: Integer)
    var
        C, CA, CB : Integer;
    begin
        for C := 1 to SampleCount do
            case FieldIDList[SampleCol[C]] of
                TargetNo:
                    CB := C;
                SourceNo:
                    CA := C;
            end;
        // CA < CB : created before modified in field order, the source is written first
        if (CA = 0) or (CB = 0) or (CA > CB) then
            exit;
        if (SampleNE[CB] = 0) or (SampleRole[CB] <> 0) or (SampleRole[CA] = 2) then
            exit;
        SampleRole[CB] := 2;
        SampleRole[CA] := 1;
        SameSrc[SampleCol[CB]] := SampleCol[CA];
        IsSameSrc[SampleCol[CA]] := true;
    end;

    local procedure SystemIdFieldNo(): Integer
    begin
        exit(2000000000);
    end;

    /// <summary>Opens the table in one company, loads only the exported columns and binds the field references.</summary>
    /// <param name="LoadBlobs">Also loads the BLOB contents (export pass) ; the sample pass never reads them.</param>
    local procedure OpenEntity(var Table: Record "TOO Pipou Archive Tables"; CompanyName: Text; LoadBlobs: Boolean)
    var
        FieldNo: Integer;
        First: Boolean;
    begin
        RecRef.Open(Table."Table ID", false, CompanyName);
        RecRef.ReadIsolation := RecRef.ReadIsolation::ReadUncommitted;
        First := true;
        foreach FieldNo in LoadFieldIds do
            if First then begin
                RecRef.SetLoadFields(FieldNo);
                First := false;
            end else
                RecRef.AddLoadFields(FieldNo);
        if LoadBlobs then
            SetBlobAutoCalcFields(Table);
        // Media payloads of the exported companies only : the tenant media tables are shared by every company
        if Table."Table ID" in [Database::"Tenant Media", Database::"Tenant Media Set"] then
            SetMediaCompanyFilter();
        for I := 1 to FieldsCount do begin
            FieldRefArr[I] := RecRef.Field(FieldIDList[I]);
            FieldRefTypeArr[I] := FieldRefArr[I].Type; // constant per column : read once, not once per record
        end;
    end;

    /// <summary>
    /// BLOB contents fetched by the FindSet itself. SetLoadFields alone leaves a BLOB empty (its value needs a
    /// CalcFields), so every blob was exported empty and its column dropped. Never a CalcField per row : one SQL round
    /// trip per blob cell. SetAutoCalcFields has no list overload and each call replaces the previous set : one call
    /// with up to 16 BLOB columns (5 at most in ECA), more is an explicit error rather than silently empty blobs.
    /// </summary>
    local procedure SetBlobAutoCalcFields(var Table: Record "TOO Pipou Archive Tables")
    var
        BlobNo: array[16] of Integer;
        BlobCount: Integer;
        TooManyBlobsErr: Label 'Table %1 has %2 BLOB fields, the export loads at most %3 of them per table.', Comment = 'La table %1 a %2 champs BLOB, l''export en charge au plus %3 par table.';
    begin
        for I := 1 to FieldsCount do
            if ColMode[I] = 18 then begin
                BlobCount += 1;
                if BlobCount <= ArrayLen(BlobNo) then
                    BlobNo[BlobCount] := FieldIDList[I];
            end;
        case BlobCount of
            0:
                exit;
            1:
                RecRef.SetAutoCalcFields(BlobNo[1]);
            2:
                RecRef.SetAutoCalcFields(BlobNo[1], BlobNo[2]);
            3:
                RecRef.SetAutoCalcFields(BlobNo[1], BlobNo[2], BlobNo[3]);
            4:
                RecRef.SetAutoCalcFields(BlobNo[1], BlobNo[2], BlobNo[3], BlobNo[4]);
            5:
                RecRef.SetAutoCalcFields(BlobNo[1], BlobNo[2], BlobNo[3], BlobNo[4], BlobNo[5]);
            6:
                RecRef.SetAutoCalcFields(BlobNo[1], BlobNo[2], BlobNo[3], BlobNo[4], BlobNo[5], BlobNo[6]);
            7:
                RecRef.SetAutoCalcFields(BlobNo[1], BlobNo[2], BlobNo[3], BlobNo[4], BlobNo[5], BlobNo[6], BlobNo[7]);
            8:
                RecRef.SetAutoCalcFields(BlobNo[1], BlobNo[2], BlobNo[3], BlobNo[4], BlobNo[5], BlobNo[6], BlobNo[7], BlobNo[8]);
            9:
                RecRef.SetAutoCalcFields(BlobNo[1], BlobNo[2], BlobNo[3], BlobNo[4], BlobNo[5], BlobNo[6], BlobNo[7], BlobNo[8],
                    BlobNo[9]);
            10:
                RecRef.SetAutoCalcFields(BlobNo[1], BlobNo[2], BlobNo[3], BlobNo[4], BlobNo[5], BlobNo[6], BlobNo[7], BlobNo[8],
                    BlobNo[9], BlobNo[10]);
            11:
                RecRef.SetAutoCalcFields(BlobNo[1], BlobNo[2], BlobNo[3], BlobNo[4], BlobNo[5], BlobNo[6], BlobNo[7], BlobNo[8],
                    BlobNo[9], BlobNo[10], BlobNo[11]);
            12:
                RecRef.SetAutoCalcFields(BlobNo[1], BlobNo[2], BlobNo[3], BlobNo[4], BlobNo[5], BlobNo[6], BlobNo[7], BlobNo[8],
                    BlobNo[9], BlobNo[10], BlobNo[11], BlobNo[12]);
            13:
                RecRef.SetAutoCalcFields(BlobNo[1], BlobNo[2], BlobNo[3], BlobNo[4], BlobNo[5], BlobNo[6], BlobNo[7], BlobNo[8],
                    BlobNo[9], BlobNo[10], BlobNo[11], BlobNo[12], BlobNo[13]);
            14:
                RecRef.SetAutoCalcFields(BlobNo[1], BlobNo[2], BlobNo[3], BlobNo[4], BlobNo[5], BlobNo[6], BlobNo[7], BlobNo[8],
                    BlobNo[9], BlobNo[10], BlobNo[11], BlobNo[12], BlobNo[13], BlobNo[14]);
            15:
                RecRef.SetAutoCalcFields(BlobNo[1], BlobNo[2], BlobNo[3], BlobNo[4], BlobNo[5], BlobNo[6], BlobNo[7], BlobNo[8],
                    BlobNo[9], BlobNo[10], BlobNo[11], BlobNo[12], BlobNo[13], BlobNo[14], BlobNo[15]);
            16:
                RecRef.SetAutoCalcFields(BlobNo[1], BlobNo[2], BlobNo[3], BlobNo[4], BlobNo[5], BlobNo[6], BlobNo[7], BlobNo[8],
                    BlobNo[9], BlobNo[10], BlobNo[11], BlobNo[12], BlobNo[13], BlobNo[14], BlobNo[15], BlobNo[16]);
            else
                Error(TooManyBlobsErr, Table."Table ID", BlobCount, ArrayLen(BlobNo));
        end;
    end;

    local procedure SetMediaCompanyFilter()
    var
        CompanyFilter: Text;
        Name: Text;
    begin
        for I := 1 to RecRef.FieldCount() do
            if RecRef.FieldIndex(I).Name = 'Company Name' then begin
                CompanyFilter := '''''';
                foreach Name in EntityNames do
                    CompanyFilter += '|''' + Name.Replace('''', '''''') + '''';
                RecRef.FieldIndex(I).SetFilter(CompanyFilter);
                exit;
            end;
    end;

    local procedure ExportEntityRows(var Thread: Record "TOO Pipou Thread"; var Archive: Record "TOO Pipou Archive"; var Table: Record "TOO Pipou Archive Tables")
    begin
        if not RecRef.FindSet(false) then
            exit;
        repeat
            // Chunk/Progress handling (every 1000 Rec + every 1s)
            if UnCheckedPos >= 1000 then begin
                TableRecPos += UnCheckedPos;
                ThreadRecProceed += UnCheckedPos;
                UnCheckedPos := 0;
                if CurrentDateTime - LastThreadUpdateDT > 1000 then begin
                    UpdateThreadProgress(Thread, Table."Table Name", Round(TableRecPos / Table."No. of Records" * 100, 1, '<'), ThreadRecProceed);
                    LastThreadUpdateDT := CurrentDateTime;
                end;
                // Table dictionaries that do not pay off are dropped early, before they cost a whole chunk of lookups
                if LocDictCount > 0 then
                    CheckLocalDicts(ChunkRows);
                // Only a chunk this company has to itself may be split : a mixed chunk holds whole companies
                if ChunkEntityCount = 1 then
                    if (ChunkRows >= PipouMgt.ChunkMaxRows()) or (CurrentChunkBytes() > Archive."Chunk Max Size") then begin
                        RunFlush();
                        CloseChunk(Thread, Archive, Table);
                        StartChunk();
                        RunBegin(CurEntityID);
                        ChunkOwn := true;
                    end;
            end;

            WriteRow();

            // Inline dictionary capture : the parent read in primary key order gives the ordinals a dedicated read would
            if InlineDictCount > 0 then
                for K := 1 to InlineDictCount do begin
                    EvalDictText := FieldRefArr[InlineCapIdx[K]].Value;
                    if InlineDedup then begin
                        if (EvalDictText <> '') and not InlineValues.Get(K).Contains(EvalDictText) then
                            InlineValues.Get(K).Add(EvalDictText);
                    end else
                        InlineValues.Get(K).Add(EvalDictText);
                end;
            UnCheckedPos += 1;
            ChunkRows += 1;
            RunRows += 1;
        until RecRef.Next() = 0;
    end;

    /// <summary>One record, every column. Integer kinds land in EvalBig and share the svarint tail, the others "continue".</summary>
    local procedure WriteRow()
    begin
        for I := 1 to FieldsCount do begin
            // sameAs (CARC.md §8.1) : the source's value of this row costs one flag byte and no encoding at all. The
            // source is an earlier column, its value of the row is in Row*. An own value is read again by its branch
            // below : those are the minority of the rows (>= 70 % equal on the sample).
            if SameSrc[I] <> 0 then begin
                case ColMode[I] of
                    6:
                        begin
                            EvalDec := FieldRefArr[I].Value;
                            SameHit := EvalDec = RowDec[SameSrc[I]];
                            if SameHit and ColEmpty[I] then
                                ColEmpty[I] := EvalDec = 0;
                        end;
                    9:
                        begin
                            EvalDT := FieldRefArr[I].Value;
                            SameHit := EvalDT = RowDT[SameSrc[I]];
                            if SameHit and ColEmpty[I] then
                                ColEmpty[I] := EvalDT = 0DT;
                        end;
                    10:
                        begin
                            EvalGuid := FieldRefArr[I].Value;
                            SameHit := EvalGuid = RowGuid[SameSrc[I]];
                            if SameHit and ColEmpty[I] then
                                ColEmpty[I] := IsNullGuid(EvalGuid);
                        end;
                    else begin
                        EvalText := FieldRefArr[I].Value;
                        SameHit := EvalText = RowText[SameSrc[I]];
                        if SameHit and ColEmpty[I] then
                            ColEmpty[I] := EvalText = '';
                    end;
                end;
                if SameHit then begin
                    FlagOutStrArr[I].Write(ZeroByte);
                    continue;
                end;
                FlagOutStrArr[I].Write(OneByte);
            end;
            case ColMode[I] of
                1:
                    begin
                        EvalBool := FieldRefArr[I].Value;
                        if EvalBool then begin
                            ColumnOutStrArr[I].Write(OneByte);
                            ColEmpty[I] := false;
                        end else
                            ColumnOutStrArr[I].Write(ZeroByte);
                        continue;
                    end;
                2, 3:
                    begin
                        EvalInt := FieldRefArr[I].Value;
                        EvalBig := EvalInt;
                    end;
                4, 5:
                    if FieldRefTypeArr[I] = FieldType::Duration then begin
                        EvalDur := FieldRefArr[I].Value;
                        EvalBig := EvalDur;
                    end else
                        EvalBig := FieldRefArr[I].Value;
                6:
                    begin
                        // dec : scale byte + svarint mantissa. Scale search : integral and 2 decimals first (quantities,
                        // amounts), then one decimal at a time. Arithmetic, no Format.
                        EvalDec := FieldRefArr[I].Value;
                        if IsSameSrc[I] then
                            RowDec[I] := EvalDec;
                        if EvalDec = 0 then begin
                            ColumnOutStrArr[I].Write(ZeroByte);
                            ColumnOutStrArr[I].Write(ZeroByte);
                            continue;
                        end;
                        ColEmpty[I] := false;
                        EvalScale := 0;
                        EvalDecX := EvalDec;
                        if Round(EvalDecX, 1) <> EvalDecX then
                            if (EvalDec < 40000000000000000.0) and (EvalDec > -40000000000000000.0) then begin
                                EvalScale := 2;
                                EvalDecX := EvalDec * 100;
                                while (EvalScale < 18) and (EvalDecX < 4000000000000000000.0) and (EvalDecX > -4000000000000000000.0) and (Round(EvalDecX, 1) <> EvalDecX) do begin
                                    EvalDecX := EvalDecX * 10;
                                    EvalScale += 1;
                                end;
                            end;
                        // Beyond a BigInteger mantissa or 18 decimals : the general writer (decimal arithmetic)
                        if (EvalDecX > 4000000000000000000.0) or (EvalDecX < -4000000000000000000.0) or (Round(EvalDecX, 1) <> EvalDecX) then begin
                            Codec.WriteDecimal(ColumnOutStrArr[I], EvalDec);
                            continue;
                        end;
                        EvalByte := EvalScale;
                        ColumnOutStrArr[I].Write(EvalByte);
                        EvalBig := EvalDecX;
                    end;
                7:
                    begin
                        // date p = days since 1753-01-01 << 1 | closing
                        EvalDate := FieldRefArr[I].Value;
                        if EvalDate = 0D then
                            EvalBig := 0
                        else
                            if EvalDate <> NormalDate(EvalDate) then
                                EvalBig := (NormalDate(EvalDate) - 17530101D) * 2 + 1
                            else
                                EvalBig := (EvalDate - 17530101D) * 2;
                    end;
                20:
                    begin
                        // date plain (non key) : i32 p, one write, no difference nor varint loop
                        EvalDate := FieldRefArr[I].Value;
                        if EvalDate = 0D then
                            EvalInt := 0
                        else
                            if EvalDate <> NormalDate(EvalDate) then
                                EvalInt := (NormalDate(EvalDate) - 17530101D) * 2 + 1
                            else
                                EvalInt := (EvalDate - 17530101D) * 2;
                        ColumnOutStrArr[I].Write(EvalInt);
                        if ColEmpty[I] then
                            if EvalInt <> 0 then
                                ColEmpty[I] := false;
                        continue;
                    end;
                8:
                    begin
                        // time p = ms since midnight + 1, 0 = 0T
                        EvalTime := FieldRefArr[I].Value;
                        if EvalTime = 0T then
                            EvalBig := 0
                        else
                            EvalBig := EvalTime - 000000T + 1;
                    end;
                9:
                    begin
                        // datetime v = ms since 1753-01-01T00:00:00Z, UTC on both sides
                        EvalDT := FieldRefArr[I].Value;
                        if IsSameSrc[I] then
                            RowDT[I] := EvalDT;
                        if EvalDT = 0DT then
                            EvalBig := 0
                        else begin
                            EvalDur := EvalDT - CarcBaseDT;
                            EvalBig := EvalDur;
                            EvalBig += 86400000;
                        end;
                    end;
                10:
                    begin
                        EvalGuid := FieldRefArr[I].Value;
                        if IsSameSrc[I] then
                            RowGuid[I] := EvalGuid;
                        ColumnOutStrArr[I].Write(EvalGuid);
                        if ColEmpty[I] then
                            if not IsNullGuid(EvalGuid) then
                                ColEmpty[I] := false;
                        continue;
                    end;
                11:
                    begin
                        EvalText := FieldRefArr[I].Value;
                        if IsSameSrc[I] then
                            RowText[I] := EvalText;
                        ColumnOutStrArr[I].Write(EvalText);
                        if ColEmpty[I] then
                            if EvalText <> '' then
                                ColEmpty[I] := false;
                        continue;
                    end;
                12:
                    begin
                        // front (CARC.md §4) : UTF-8 bytes shared with the previous value, whole characters, at most 127
                        // so the count is one byte (same bytes as "TOO CARC Codec".WriteFront). Inlined : the call with
                        // its OutStream / Text parameters and its two Utf8Length passes cost more than this loop.
                        EvalText := FieldRefArr[I].Value;
                        if IsSameSrc[I] then
                            RowText[I] := EvalText;
                        EvalPrev := PrevText[I];
                        EvalLen := StrLen(EvalText);
                        EvalMax := StrLen(EvalPrev);
                        if EvalMax > EvalLen then
                            EvalMax := EvalLen;
                        EvalK := 0;
                        EvalKBytes := 0;
                        while EvalK < EvalMax do begin
                            EvalChar := EvalText[EvalK + 1];
                            if EvalChar <> EvalPrev[EvalK + 1] then
                                break;
                            // UTF-8 length : 1 below U+0080, 2 below U+0800 and per surrogate half (4 per pair), else 3
                            if EvalChar < 128 then
                                EvalCharBytes := 1
                            else
                                if (EvalChar < 2048) or ((EvalChar >= 55296) and (EvalChar <= 57343)) then
                                    EvalCharBytes := 2
                                else
                                    EvalCharBytes := 3;
                            if EvalKBytes + EvalCharBytes > 127 then
                                break;
                            EvalKBytes += EvalCharBytes;
                            EvalK += 1;
                        end;
                        // Never split a surrogate pair : the shared part ends on a whole character
                        if EvalK > 0 then
                            if (EvalText[EvalK] >= 55296) and (EvalText[EvalK] <= 56319) then begin
                                EvalK -= 1;
                                EvalKBytes -= 2;
                            end;
                        EvalByte := EvalKBytes;
                        ColumnOutStrArr[I].Write(EvalByte);
                        case EvalK of
                            0:
                                ColumnOutStrArr[I].Write(EvalText);
                            EvalLen:
                                ColumnOutStrArr[I].Write('');
                            else
                                ColumnOutStrArr[I].Write(EvalText.Substring(EvalK + 1));
                        end;
                        PrevText[I] := EvalText;
                        if ColEmpty[I] then
                            if EvalText <> '' then
                                ColEmpty[I] := false;
                        continue;
                    end;
                13:
                    begin
                        // tabledict : code 0 = '', k = entry k of this chunk, entries in first-seen order
                        EvalText := FieldRefArr[I].Value;
                        if IsSameSrc[I] then
                            RowText[I] := EvalText;
                        if EvalText = '' then
                            EvalInt := 0
                        else begin
                            ColEmpty[I] := false;
                            if not LocDictList.Get(LocSlot[I]).Get(EvalText, EvalInt) then begin
                                LocCount[I] += 1;
                                EvalInt := LocCount[I];
                                LocDictList.Get(LocSlot[I]).Add(EvalText, EvalInt);
                                LocValList.Get(LocSlot[I]).Add(EvalText);
                            end;
                        end;
                        while EvalInt >= 128 do begin
                            EvalByte := EvalInt mod 128 + 128;
                            ColumnOutStrArr[I].Write(EvalByte);
                            EvalInt := EvalInt div 128;
                        end;
                        EvalByte := EvalInt;
                        ColumnOutStrArr[I].Write(EvalByte);
                        continue;
                    end;
                14:
                    begin
                        // global (FK) : 1 byte code, blank is 0 without any lookup (most FK columns are mostly blank),
                        // a value missing from the dictionary or past code 254 escapes (dangling FK, union overflow)
                        EvalDictText := FieldRefArr[I].Value;
                        if IsSameSrc[I] then
                            RowText[I] := EvalDictText;
                        if EvalDictText = '' then
                            ColumnOutStrArr[I].Write(ZeroByte)
                        else begin
                            ColEmpty[I] := false;
                            if not ExpDictList.Get(FieldDictIdx[I]).Get(EvalDictText, EvalDictOrd) then
                                EvalDictOrd := 255;
                            if EvalDictOrd > 254 then begin
                                ColumnOutStrArr[I].Write(EscapeByte);
                                EscOutStrArr[I].Write(EvalDictText);
                            end else begin
                                EvalDictByte := EvalDictOrd;
                                ColumnOutStrArr[I].Write(EvalDictByte);
                            end;
                        end;
                        continue;
                    end;
                16:
                    begin
                        EvalText := Format(FieldRefArr[I].Value, 0, 9);
                        ColumnOutStrArr[I].Write(EvalText);
                        if ColEmpty[I] then
                            if EvalText <> '' then
                                ColEmpty[I] := false;
                        continue;
                    end;
                17:
                    begin
                        // ref : BC's own binary RecordID (a reference to a table not installed is written empty)
                        if Codec.WriteRef(ColumnOutStrArr[I], FieldRefArr[I]) then
                            ColEmpty[I] := false;
                        continue;
                    end;
                18:
                    begin
                        // blob (CARC.md §5) : uvarint length + content, empty above BlobMaxSize. Inlined : FieldRef and
                        // OutStream parameters cost far more than the call. Loaded by the FindSet (SetBlobAutoCalcFields) :
                        // never a CalcField here, it is one SQL round trip per cell.
                        TempExpBlob.Blob := FieldRefArr[I].Value;
                        EvalBig := TempExpBlob.Blob.Length;
                        if (EvalBig = 0) or (EvalBig > BlobMaxSize) then begin
                            ColumnOutStrArr[I].Write(ZeroByte);
                            continue;
                        end;
                        ColEmpty[I] := false;
                        TempExpBlob.Blob.CreateInStream(BlobInStr);
                        while EvalBig >= 128 do begin
                            EvalByte := EvalBig mod 128 + 128;
                            ColumnOutStrArr[I].Write(EvalByte);
                            EvalBig := EvalBig div 128;
                        end;
                        EvalByte := EvalBig;
                        ColumnOutStrArr[I].Write(EvalByte);
                        CopyStream(ColumnOutStrArr[I], BlobInStr);
                        continue;
                    end;
                19:
                    begin
                        // TableFilter : Format writes the field captions of the session language ("G/L Entry: Global
                        // Dimension 1 Code=13*"), pinned to en-US so any importer Evaluates it back (TOO CARC Codec)
                        EvalLang := GlobalLanguage();
                        GlobalLanguage(Codec.TableFilterLanguage());
                        EvalText := Format(FieldRefArr[I].Value, 0, 9);
                        GlobalLanguage(EvalLang);
                        ColumnOutStrArr[I].Write(EvalText);
                        if ColEmpty[I] then
                            if EvalText <> '' then
                                ColEmpty[I] := false;
                        continue;
                    end;
                21, 23:
                    begin
                        // i32 / time plain (codecs off) : 4 bytes little endian, time p = ms since midnight + 1
                        if ColMode[I] = 21 then
                            EvalInt := FieldRefArr[I].Value
                        else begin
                            EvalTime := FieldRefArr[I].Value;
                            if EvalTime = 0T then
                                EvalInt := 0
                            else begin
                                EvalBig := EvalTime - 000000T + 1;
                                EvalInt := EvalBig;
                            end;
                        end;
                        ColumnOutStrArr[I].Write(EvalInt);
                        if ColEmpty[I] then
                            if EvalInt <> 0 then
                                ColEmpty[I] := false;
                        continue;
                    end;
                22, 24:
                    begin
                        // i64 / datetime plain (codecs off) : 8 bytes little endian, same values as modes 4 and 9
                        if ColMode[I] = 24 then begin
                            EvalDT := FieldRefArr[I].Value;
                            if EvalDT = 0DT then
                                EvalBig := 0
                            else begin
                                EvalDur := EvalDT - CarcBaseDT;
                                EvalBig := EvalDur;
                                EvalBig += 86400000;
                            end;
                        end else
                            if FieldRefTypeArr[I] = FieldType::Duration then begin
                                EvalDur := FieldRefArr[I].Value;
                                EvalBig := EvalDur;
                            end else
                                EvalBig := FieldRefArr[I].Value;
                        ColumnOutStrArr[I].Write(EvalBig);
                        if ColEmpty[I] then
                            if EvalBig <> 0 then
                                ColEmpty[I] := false;
                        continue;
                    end;
            end;

            // Integer kinds : 0 is the empty value of every one of them (checked before the delta)
            if ColEmpty[I] then
                if EvalBig <> 0 then
                    ColEmpty[I] := false;
            if ColMode[I] in [3, 5, 7, 9] then begin
                EvalBigPrev := EvalBig;
                EvalBig -= PrevBig[I];
                PrevBig[I] := EvalBigPrev;
            end;
            // svarint : sign-split zigzag LEB128, same bytes as zigzag, but -(v + 1) never overflows a BigInteger
            if EvalBig < 0 then begin
                EvalBig := -(EvalBig + 1);
                EvalByte := (EvalBig mod 64) * 2 + 1;
            end else
                EvalByte := (EvalBig mod 64) * 2;
            EvalBig := EvalBig div 64;
            while EvalBig > 0 do begin
                EvalByte += 128; // continuation bit
                ColumnOutStrArr[I].Write(EvalByte);
                EvalByte := EvalBig mod 128;
                EvalBig := EvalBig div 128;
            end;
            ColumnOutStrArr[I].Write(EvalByte);
        end;
    end;
    #endregion

    local procedure UpdateThreadProgress(var Thread: Record "TOO Pipou Thread"; CurrTableName: Text; CurrTableProgg: Integer; ProceedRecs: Integer)
    begin
        Thread.Status := Thread.Status::"Exporting Data";
        Thread."Current Table" := CopyStr(CurrTableName, 1, MaxStrLen(Thread."Current Table"));
        Thread."Current Table Progress %" := CurrTableProgg;
        Thread."Total Rec. Proceed" := ProceedRecs;
        Thread.Modify();
        Commit();
    end;

    /// <summary>Companies of the archive (CARC entities), entity order, read once per thread.</summary>
    local procedure LoadEntities(var Archive: Record "TOO Pipou Archive")
    var
        Entity: Record "TOO Pipou Archive Entity";
    begin
        Clear(EntityIds);
        Clear(EntityNames);
        Entity.SetRange("Archive ID", Archive."Archive ID");
        if Entity.FindSet() then
            repeat
                EntityIds.Add(Entity."Entity ID");
                EntityNames.Add(Entity."Company Name");
            until Entity.Next() = 0;
        if EntityIds.Count() = 0 then begin
            // Archive created without an entity list : the exported company alone, entity 1
            EntityIds.Add(1);
            EntityNames.Add(Archive."Exported From Company");
        end;
    end;

    #region Chunks
    /// <summary>Fresh column buffers : every codec restarts at each chunk (CARC.md §3.4, tabledict with its reset bit).</summary>
    local procedure StartChunk()
    begin
        for I := 1 to FieldsCount do begin
            Clear(ColumnBlobArr[I]);
            ColumnOutStrArr[I] := ColumnBlobArr[I].CreateOutStream(TextEncoding::UTF8);
            if ColMode[I] = 14 then begin
                Clear(EscBlobArr[I]);
                EscOutStrArr[I] := EscBlobArr[I].CreateOutStream(TextEncoding::UTF8);
            end;
            if SameSrc[I] <> 0 then begin
                Clear(FlagBlobArr[I]);
                FlagOutStrArr[I] := FlagBlobArr[I].CreateOutStream(TextEncoding::UTF8);
            end;
            if ColMode[I] = 13 then begin
                LocDictList.Set(LocSlot[I], NewLocDict());
                LocValList.Set(LocSlot[I], NewInlineValues());
                LocCount[I] := 0;
            end;
            ColEmpty[I] := true;
            PrevBig[I] := 0;
            PrevText[I] := '';
        end;
        ChunkRows := 0;
        ChunkStartIndex := TableRecPos + UnCheckedPos;
        ChunkRuns := '';
        ChunkEntityCount := 0;
        ChunkOwn := false;
        RunRows := 0;
    end;

    local procedure RunBegin(EntityID: Integer)
    begin
        RunEntity := EntityID;
        RunRows := 0;
        ChunkEntityCount += 1;
    end;

    local procedure RunFlush()
    begin
        if RunRows > 0 then
            ChunkRuns += Format(RunEntity, 0, 9) + ':' + Format(RunRows, 0, 9) + ';';
        RunRows := 0;
    end;

    local procedure CurrentChunkBytes() Bytes: BigInteger
    begin
        for I := 1 to FieldsCount do begin
            Bytes += ColumnBlobArr[I].Length();
            if ColMode[I] = 14 then
                Bytes += EscBlobArr[I].Length();
            if SameSrc[I] <> 0 then
                Bytes += FlagBlobArr[I].Length();
        end;
    end;

    /// <summary>Every 1000 rows : more than one distinct value out of two so far, or past 65535, is not worth a dictionary.</summary>
    local procedure CheckLocalDicts(Rows: Integer)
    begin
        for I := 1 to FieldsCount do
            if ColMode[I] = 13 then
                if (LocCount[I] * 2 > Rows) or (LocCount[I] > 65535) then
                    AbandonLocalDict(I);
    end;

    /// <summary>Rewrites the codes written so far as plain text : the column stays plain for the rest of the table.</summary>
    local procedure AbandonLocalDict(C: Integer)
    var
        PlainBlob: Codeunit "Temp Blob";
        InS: InStream;
        OutS: OutStream;
        B: Byte;
        Code, Mul : Integer;
        Vals: List of [Text];
    begin
        Vals := LocValList.Get(LocSlot[C]);
        ColumnBlobArr[C].CreateInStream(InS);
        PlainBlob.CreateOutStream(OutS, TextEncoding::UTF8);
        while not InS.EOS do begin
            InS.Read(B);
            Code := B mod 128;
            Mul := 128;
            while B >= 128 do begin
                InS.Read(B);
                Code += (B mod 128) * Mul;
                Mul *= 128;
            end;
            if Code = 0 then
                OutS.Write('')
            else
                OutS.Write(Vals.Get(Code));
        end;
        Clear(ColumnBlobArr[C]);
        ColumnOutStrArr[C] := ColumnBlobArr[C].CreateOutStream(TextEncoding::UTF8);
        PlainBlob.CreateInStream(InS);
        CopyStream(ColumnOutStrArr[C], InS);
        ColMode[C] := 11;
        LocDictCount -= 1;
        LocDictList.Set(LocSlot[C], NewLocDict()); // free RAM
        LocValList.Set(LocSlot[C], NewInlineValues());
    end;

    local procedure NewLocDict(): Dictionary of [Text, Integer]
    begin
    end;

    local procedure CloseChunk(var Thread: Record "TOO Pipou Thread"; var Archive: Record "TOO Pipou Archive"; var Table: Record "TOO Pipou Archive Tables")
    var
        Hash: Codeunit "Cryptography Management";
        AdvCompress: Codeunit "TOO Advanced Compression Mgt.";
        ColStoreMgt: Codeunit "TOO CARC colstore Mgt.";
        HeaderBlob: Codeunit "Temp Blob";
        InStr: InStream;
        Rank: Integer;
        Value: Text;
        HashAlgorithmType: Option MD5,SHA1,SHA256,SHA384,SHA512;
        OutStr: OutStream;
    begin
        RunFlush();
        // Update thread status
        if Table."No. of Records" > 100 then begin
            Thread."Current Table Progress %" := Round((TableRecPos + UnCheckedPos) / Table."No. of Records" * 100, 1, '<');
            Thread."Total Rec. Proceed" := ThreadRecProceed + UnCheckedPos;
            Thread.Status := Thread.Status::"Compressing - Storing";
            Thread.Modify();
            Commit();
        end;

        // A sameAs source is written whenever its target is, even when all empty : the target's flags point at it
        for I := 1 to FieldsCount do
            if SameSrc[I] <> 0 then
                if not ColEmpty[I] then
                    ColEmpty[SameSrc[I]] := false;

        // Table dictionaries with too few repeats over the whole chunk : back to plain text before they are written
        for I := 1 to FieldsCount do
            if (ColMode[I] = 13) and not ColEmpty[I] then
                if LocCount[I] * 4 > ChunkRows then
                    AbandonLocalDict(I);

        TableClosedBytes += CurrentChunkBytes();
        TableChunkNo += 1;
        ColStoreMgt.CreateColStore();
        // Columns of the same kind next to each other : the compressor then sees similar bytes close together. The
        // import reads columns by field (columns.json), so the order on disk is free.
        for Rank := 1 to MaxColumnKindRank() do
            for I := 1 to FieldsCount do
                if ColumnKindRank(FieldRefTypeArr[I]) = Rank then begin
                    if not ColEmpty[I] then
                        case ColMode[I] of
                            13:
                                begin
                                    // tabledict header : reset bit (h = 1, base 0), the chunk's entries, then the codes
                                    Clear(HeaderBlob);
                                    HeaderBlob.CreateOutStream(OutStr, TextEncoding::UTF8);
                                    Codec.WriteUVarint(OutStr, 1);
                                    Codec.WriteUVarint(OutStr, LocValList.Get(LocSlot[I]).Count());
                                    foreach Value in LocValList.Get(LocSlot[I]) do
                                        OutStr.Write(Value);
                                    ColumnBlobArr[I].CreateInStream(InStr);
                                    CopyStream(OutStr, InStr);
                                    AddChunkColumn(ColStoreMgt, I, HeaderBlob);
                                end;
                            14:
                                begin
                                    // Written with codec global : the dictionary must reach carc.json, even when no own
                                    // value is a non blank code (sameAs target equal to its source on every row, or
                                    // all blank sameAs source forced out above). Readers need its code size either way.
                                    FieldAllEmpty[I] := false;
                                    // global : the codes, then the escaped values in row order
                                    EscBlobArr[I].CreateInStream(InStr);
                                    CopyStream(ColumnOutStrArr[I], InStr);
                                    AddChunkColumn(ColStoreMgt, I, ColumnBlobArr[I]);
                                end;
                            else
                                AddChunkColumn(ColStoreMgt, I, ColumnBlobArr[I]);
                        end;
                    Clear(ColumnBlobArr[I]); // free RAM gradualy
                    if ColMode[I] = 14 then
                        Clear(EscBlobArr[I]);
                    if SameSrc[I] <> 0 then
                        Clear(FlagBlobArr[I]);
                end;

        // Create the file
        ColStoreMgt.WriteColstoreTo(ChunkRows, InStr);
        Clear(ArchiveFile);
        ArchiveFile."Archive Name" := Archive."Archive Name";
        ArchiveFile."Archive ID" := Archive."Archive ID";
        ArchiveFile."Table ID" := Table."Table ID";
        ArchiveFile."Table Name" := CopyStr(Table."Table Name", 1, MaxStrLen(ArchiveFile."Table Name"));
        ArchiveFile."Chunk No." := TableChunkNo;
        ArchiveFile."Column Storage" := true;
        ArchiveFile."Start Index" := ChunkStartIndex;
        ArchiveFile."End Index" := ChunkStartIndex + ChunkRows;
        ArchiveFile."Number Of Recs" := ChunkRows;
        ArchiveFile."Entity Runs" := CopyStr(ChunkRuns.TrimEnd(';'), 1, MaxStrLen(ArchiveFile."Entity Runs"));

        // Uncompressed signature for integrity check
        ArchiveFile."Uncompressed MD5 Hash" := CopyStr(Hash.GenerateHash(InStr, HashAlgorithmType::MD5), 1, MaxStrLen(ArchiveFile."Uncompressed MD5 Hash"));
        InStr.ResetPosition();
        ArchiveFile."Uncompressed Length" := InStr.Length();

        // Compress the whole column file
        ArchiveFile."Compression Mode" := DetectBestCompression(Archive, InStr);
        ArchiveFile.Data.CreateOutStream(OutStr);
        AdvCompress.Compress(InStr, OutStr, ArchiveFile."Compression Mode", Archive."Compression Level");
        Clear(ColStoreMgt); // free ram

        // Entry name (CARC.md §1.1) : ASCII, table number, table name and chunk number ("chunks/17-G_L_Entry-1.col")
        ArchiveFile."File Name" := 'chunks/' + Format(Table."Table ID", 0, 9) + '-' + EntryNamePart(Table."Table Name") + '-' + Format(TableChunkNo, 0, 9) + '.col';
        case ArchiveFile."Compression Mode" of
            ArchiveFile."Compression Mode"::Gzip:
                ArchiveFile."File Name" += '.gz';
            ArchiveFile."Compression Mode"::zStandard:
                ArchiveFile."File Name" += '.zst';
            ArchiveFile."Compression Mode"::libbsc:
                ArchiveFile."File Name" += '.bsc';
        end;
        ArchiveFile."Compressed Length" := ArchiveFile.Data.Length();
        if ArchiveFile."Compressed Length" = 0 then
            Error('Error while compressing data stream, received empty result for : File %1, Compression Mode : %2', ArchiveFile."File Name", ArchiveFile."Compression Mode");
        ArchiveFile."Comp. Ratio" := Round(100 * (1 - (ArchiveFile."Compressed Length" / ArchiveFile."Uncompressed Length")), 0.01);
        ArchiveFile.Exported := true;
        ArchiveFile.Insert(false);

        // Update thread progression
        Thread."Files Compressed Size (KB)" += ArchiveFile."Compressed Length" / 1024;
        Thread."Files Size (KB)" += ArchiveFile."Uncompressed Length" / 1024;
        Thread.Modify();
        Commit();
    end;

    /// <summary>Adds column C to the chunk ; a sameAs column is its flag bytes, then <paramref name="DataBlob"/> (its own values).</summary>
    local procedure AddChunkColumn(var ColStoreMgt: Codeunit "TOO CARC colstore Mgt."; C: Integer; var DataBlob: Codeunit "Temp Blob")
    var
        InStr: InStream;
    begin
        if SameSrc[C] = 0 then begin
            ColStoreMgt.AddColumn(FieldIDList[C], ModeCodecName(ColMode[C]), DataBlob);
            exit;
        end;
        // CARC.md §8.1 : rows x u8 flag, then the own values (none when every row took the source's value)
        if DataBlob.Length() > 0 then begin
            DataBlob.CreateInStream(InStr);
            CopyStream(FlagOutStrArr[C], InStr);
        end;
        ColStoreMgt.AddColumn(FieldIDList[C], ModeCodecName(ColMode[C]), FlagBlobArr[C], FieldIDList[SameSrc[C]]);
    end;

    /// <summary>Table name as a TAR entry name part : ASCII letters and digits kept, anything else "_", 30 chars max.</summary>
    local procedure EntryNamePart(Name: Text) Part: Text
    var
        AllowedTok: Label 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789', Locked = true;
        Allowed: Text;
        P: Integer;
    begin
        // "/" would open a folder in the TAR, accents are not ASCII. Readers never parse names (CARC.md §1.1).
        Allowed := AllowedTok;
        Name := CopyStr(Name, 1, 30);
        for P := 1 to StrLen(Name) do
            if StrPos(Allowed, Name[P]) > 0 then
                Part += Name[P]
            else
                Part += '_';
    end;

    /// <summary>CARC codec name written in columns.json for a write mode (see ExportTableData).</summary>
    local procedure ModeCodecName(Mode: Integer): Text
    begin
        case Mode of
            2, 4, 8:
                exit('varint');
            3, 5, 7, 9:
                exit('delta');
            12:
                exit('front');
            13:
                exit('tabledict');
            14:
                exit('global');
        end;
        exit('plain');
    end;
    #endregion

    #region Detect Compr
    procedure DetectBestCompression(var Archive: Record "TOO Pipou Archive"; var InStr: InStream) CompressionMode: Enum "TOO Compression Algo."
    var
        AdvCompress: Codeunit "TOO Advanced Compression Mgt.";
    begin
        if InStr.Length() < 256 then
            // Bellow < 256 B : No compresion
            exit(CompressionMode::None);
        if Archive."Prefered Compression Mode" = Archive."Prefered Compression Mode"::"Auto (Cloud)" then begin
            // Auto (Cloud) : zStandard is pure AL on SaaS (ZstdNet on-premises : same frames, readable everywhere)
            //   Fast   : Gzip everywhere
            //   Medium : Gzip below 10 KB, zStandard fast above
            //   High   : zStandard fast below 10 KB, zStandard medium above (level by size : see
            //            PureALZstdLevel of "TOO Advanced Compression Mgt.")
            case Archive."Compression Level" of
                Archive."Compression Level"::Fast:
                    exit(CompressionMode::Gzip);
                Archive."Compression Level"::Medium:
                    if InStr.Length() < AdvCompress.SmallInputSize() then
                        exit(CompressionMode::Gzip);
            end;
            exit(CompressionMode::zStandard);
        end;
        if Archive."Prefered Compression Mode" <> Archive."Prefered Compression Mode"::"Auto (On-Premise)" then
            exit(Archive."Prefered Compression Mode");
#if ONPREM
        // Auto (On-Premise) : zStandard below 256 KB (the exe start costs more than it saves) and for Fast,
        // libbsc -e2 otherwise : the best size / speed compromise on relational table data
        if (InStr.Length() < 256 * 1024) or (Archive."Compression Level" = Archive."Compression Level"::Fast) then
            exit(CompressionMode::zStandard);
        if IsExeAvailable('bsc.exe') then
            exit(CompressionMode::libbsc);
        exit(CompressionMode::zStandard);
#else
        exit(CompressionMode::Gzip);
#endif
    end;

    /// <summary>Write order of the columns inside a chunk : same kind together, so their bytes look alike to the compressor.</summary>
    local procedure ColumnKindRank(FldType: FieldType): Integer
    begin
        case FldType of
            FieldType::Boolean:
                exit(1);
            FieldType::Option, FieldType::Integer:
                exit(2);
            FieldType::BigInteger, FieldType::Duration:
                exit(3);
            FieldType::Decimal:
                exit(4);
            FieldType::Date, FieldType::Time, FieldType::DateTime:
                exit(5);
            FieldType::DateFormula, FieldType::TableFilter:
                exit(6);
            FieldType::Guid:
                exit(7);
            FieldType::Code:
                exit(8);
            FieldType::Text:
                exit(9);
            FieldType::RecordId:
                exit(10);
            FieldType::Blob:
                exit(11);
            FieldType::Media, FieldType::MediaSet:
                exit(12);
        end;
        exit(MaxColumnKindRank()); // anything else last, in field order
    end;

    local procedure MaxColumnKindRank(): Integer
    begin
        exit(13);
    end;


#if ONPREM
    local procedure IsExeAvailable(ExeName: Text): Boolean
    begin
        exit(Exists(System.ApplicationPath() + 'Add-ins\' + ExeName) or Exists(System.ApplicationPath() + ExeName));
    end;
#endif
    #endregion

    local procedure NewInlineValues(): List of [Text]
    begin
    end;

    var // ExportTableData variables - 15% faster access via globals
        Tablefields: Record "TOO Pipou Archive Fields";
        StampedFields: Record "TOO Pipou Archive Fields"; // written copy : Tablefields is the unlocked read of the grouping loop
        TempExpBlob: Record "TOO Temp Blob" temporary; // blob column value, one buffer for every cell
        ColumnBlobArr: array[500] of Codeunit "Temp Blob";
        EscBlobArr: array[500] of Codeunit "Temp Blob";   // global codec : escaped values, appended after the codes
        FlagBlobArr: array[500] of Codeunit "Temp Blob"; // sameAs flags, written before the own values
        RecRef: RecordRef;
        FieldRefArr: array[500] of FieldRef;
        FieldRefTypeArr: array[500] of FieldType;
        FieldIDList: array[500] of Integer;
        ColMode: array[500] of Integer;        // write mode of the column (codec + value type), see ExportTableData
        ColEmpty: array[500] of Boolean;       // every value of the current chunk is empty : the column is left out
        FieldAllEmpty: array[500] of Boolean;  // column not written to any chunk of the table so far : FK dictionary "Used" marking
        PrevBig: array[500] of BigInteger;     // delta codecs : previous value of the chunk
        PrevText: array[500] of Text;          // front codec : previous value of the chunk
        ColumnOutStrArr: array[500] of OutStream;
        EscOutStrArr: array[500] of OutStream;
        // sameAs (CARC.md §8.1), planned by PlanFromSample
        SameSrc: array[500] of Integer;        // column -> its sameAs source column, 0 = none
        IsSameSrc: array[500] of Boolean;      // column is the source of a sameAs : its value of the row is kept below
        RowDec: array[500] of Decimal;
        RowDT: array[500] of DateTime;
        RowGuid: array[500] of Guid;
        RowText: array[500] of Text;
        FlagOutStrArr: array[500] of OutStream;
        SameHit: Boolean;
        SampleVal: array[200, 1000] of Text;   // PlanFromSample : first rows, sampled column x row
        // front, inlined in WriteRow
        EvalPrev: Text;
        EvalChar: Char;
        EvalCharBytes, EvalK, EvalKBytes, EvalLen, EvalMax : Integer;
        LoadFieldIds: List of [Integer];
        FieldIsDict: Boolean;
        FieldsCount: Integer;
        I: Integer;
        K: Integer;
        EvalBig, EvalBigPrev : BigInteger;
        EvalBool: Boolean;
        EvalByte: Byte;
        EvalDate: Date;
        EvalDT: DateTime;
        EvalDec, EvalDecX : Decimal;
        EvalDur: Duration;
        EvalGuid: Guid;
        EvalInt, EvalScale : Integer;
        EvalLang: Integer;
        EvalTime: Time;
        EvalText: Text;
        BlobInStr: InStream;
        CarcBaseDT: DateTime;
        // Table dictionaries (codec tabledict) of the Code/Text columns, reset every chunk
        LocCount: array[500] of Integer; // entries of the current chunk = last code
        LocSlot: array[500] of Integer;  // column -> index in the two lists below
        LocDictCount: Integer;           // columns still dictionary encoded
        LocDictList: List of [Dictionary of [Text, Integer]];
        LocValList: List of [List of [Text]];
        // Companies (CARC entities) and the chunk being filled
        EntityIds: List of [Integer];
        EntityNames: List of [Text];
        TableEntityCount: Integer;
        CurEntityID: Integer;
        RunEntity: Integer;
        RunRows: Integer;
        ChunkRows: Integer;
        ChunkStartIndex: Integer;
        ChunkEntityCount: Integer;
        ChunkOwn: Boolean;                // the chunk belongs to one company split over several chunks
        ChunkRuns: Text;
        TableClosedBytes: BigInteger;
        TableRecPos: Integer;
        UnCheckedPos: Integer;
        DictIdx: Integer;
        DictFileName: Text[70];
    // ----------------------------

    var
        DictRec: Record "TOO Pipou Archive Dict.";
        ArchiveFile: Record "TOO Pipou Archive Files";
        Codec: Codeunit "TOO CARC Codec";
        PipouMgt: Codeunit "TOO Pipou Mgt.";
        ThreadHelper: Codeunit "TOO Pipou Threads Mgt.";
        InlineColumnMissing: Boolean;
        InlineDedup: Boolean;
        EnableArchiveDict: Boolean;
        EnableCodecs: Boolean; // false : every column plain (global dictionaries kept), no sample plan
        EscapeByte, OneByte, ZeroByte : Byte;
        EvalDictByte: Byte;
        LastThreadUpdateDT: DateTime;
        StartDT: DateTime;
        // FK dictionaries filled by the export loop of their own parent : no dedicated read of the parent at all
        InlineDictTables: Dictionary of [Integer, Boolean]; // tables of this thread that carry that job
        DictIdxByName: Dictionary of [Text, Integer];       // dictionary file name -> its index in ExpDictList
        BlobMaxSize: Integer;
        EvalDictOrd: Integer;
        FieldDictIdx: array[500] of Integer;
        InlineCapIdx: array[100] of Integer;  // index in FieldRefArr of the primary key column each dictionary holds
        InlineDictCount: Integer;
        TableChunkNo: Integer;
        ThreadRecProceed: Integer;
        // FK dictionaries : one hashtable for every parent
        ExpDictList: List of [Dictionary of [Text, Integer]];
        InlineFieldNos: List of [Integer];
        InlineValues: List of [List of [Text]];             // one value list per dictionary of the table being exported
        InlineFileNames: List of [Text];
        EvalDictText: Text;
}
