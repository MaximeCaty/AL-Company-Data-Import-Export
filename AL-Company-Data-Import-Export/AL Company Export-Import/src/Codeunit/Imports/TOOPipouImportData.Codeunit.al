codeunit 51009 "TOO Pipou Import Data"
{

    // force permission on protected tables to write into
    Permissions = tabledata "Approval Entry" = rimd,
     tabledata "Bank Account Ledger Entry" = rimd,
     tabledata "Bank Account Statement Line" = rimd,
tabledata "Batch Processing Parameter" = rimd,
tabledata "Cancelled Document" = rmid,
     tabledata "Capacity Ledger Entry" = rimd,
tabledata "Change Log Entry" = rimd,
tabledata "Check Ledger Entry" = rimd,
tabledata "Cust. Ledger Entry" = rimd,
tabledata "Detailed Cust. Ledg. Entry" = rimd,
tabledata "Detailed Employee Ledger Entry" = rimd,
tabledata "Detailed Vendor Ledg. Entry" = rimd,
tabledata "Dimension Set Entry" = rimd,
tabledata "Dimension Set Tree Node" = rmid,
tabledata "Employee Ledger Entry" = rimd,
tabledata "FA Ledger Entry" = rimd,
tabledata "FA Register" = rimd,
tabledata "G/L Entry" = rimd,
     tabledata "G/L Entry - VAT Entry Link" = rimd,
tabledata "G/L Register" = rimd,
tabledata "Ins. Coverage Ledger Entry" = rimd,
     tabledata "Invt. Receipt Header" = rimd,
tabledata "Invt. Receipt Line" = rimd,
tabledata "Invt. Shipment Header" = rimd,
tabledata "Invt. Shipment Line" = rimd,
tabledata "Issued Fin. Charge Memo Header" = rimd,
tabledata "Issued Reminder Header" = rimd,
tabledata "Issued Reminder Line" = rimd,
tabledata "Item Application Entry" = rimd,
tabledata "Item Application Entry History" = rimd,
tabledata "Item Ledger Entry" = rimd,
tabledata "Item Register" = rimd,
tabledata "Job Ledger Entry" = rimd,
     tabledata "Job Register" = rimd,
tabledata "Maintenance Ledger Entry" = rimd,
     tabledata "Payable Employee Ledger Entry" = rimd,
tabledata "Payable Vendor Ledger Entry" = rimd,
tabledata "Phys. Inventory Ledger Entry" = rimd,
tabledata "Posted Approval Comment Line" = rmid,
tabledata "Posted Approval Entry" = rimd,
tabledata "Post Value Entry to G/L" = rimd,
tabledata "Pstd. Phys. Invt. Order Hdr" = rimd,
tabledata "Pstd. Phys. Invt. Order Line" = rimd,
     tabledata "Pstd. Phys. Invt. Record Hdr" = rimd,
tabledata "Pstd. Phys. Invt. Record Line" = rimd,
tabledata "Purch. Comment Line Archive" = rimd,
tabledata "Purch. Cr. Memo Hdr." = rimd,
tabledata "Purch. Cr. Memo Line" = rimd,
     tabledata "Purch. Inv. Header" = rimd,
tabledata "Purch. Inv. Line" = rimd,
tabledata "Purch. Rcpt. Header" = rimd,
tabledata "Purch. Rcpt. Line" = rimd,
     tabledata "Purchase Header Archive" = rimd,
tabledata "Purchase Line Archive" = rimd,
tabledata "Reminder/Fin. Charge Entry" = rmid,
     tabledata "Res. Ledger Entry" = rimd,
tabledata "Return Receipt Header" = rimd,
tabledata "Return Receipt Line" = rimd,
     tabledata "Return Shipment Header" = rimd,
tabledata "Return Shipment Line" = rimd,
     tabledata "Sales Comment Line Archive" = rimd,
     tabledata "Sales Cr.Memo Header" = rimd,
tabledata "Sales Cr.Memo Line" = rimd,
tabledata "Sales Header Archive" = rimd,
     tabledata "Sales Invoice Header" = rimd,
tabledata "Sales Invoice Line" = rimd,
tabledata "Sales Line Archive" = rimd,
tabledata "Sales Shipment Header" = rimd,
tabledata "Sales Shipment Line" = rimd,
tabledata "Service Cr.Memo Header" = rimd,
     tabledata "Service Invoice Header" = rimd,
tabledata "Service Ledger Entry" = rimd,
     tabledata "Value Entry" = rimd,
tabledata "VAT Entry" = rimd,
tabledata "Vendor Ledger Entry" = rimd,
tabledata "Warehouse Entry" = rimd,
tabledata "Warranty Ledger Entry" = rimd,
tabledata "Workflow Record Change Archive" = rimd,
tabledata "Workflow Step Argument Archive" = rimd,
     tabledata "Workflow Step Instance Archive" = rimd;
    // multi thread data import from pipou archive
    TableNo = "TOO Pipou Thread";

    #region OnRun
    trigger OnRun()
    var
        Archive: Record "TOO Pipou Archive";
        ArchEntity: Record "TOO Pipou Archive Entity";
        ArchiveFile: Record "TOO Pipou Archive Files";
        OtherThreads: Record "TOO Pipou Thread";
        IgnoreEvents: Codeunit "TOO Pipou Import Events";
    begin
        // Set thread status as started
        Rec."Session ID" := SessionId();
        Rec.Status := Rec.Status::"Importing Data";
        Rec.Modify();
        Commit();

        // Table range to proceed
        ArchiveFile.SetAutoCalcFields("Matched Table ID");
        ArchiveFile.SetRange("Archive ID", Rec."Archive ID");
        ArchiveFile.SetRange("Affected Thread", Rec."Thread No.");
        ArchiveFile.SetRange(Imported, false);

        Archive.Get(Rec."Archive Name", Rec."Archive ID");
        PipouMgt.Initialize(1024 * 1024 * 100, Archive.ClassifiedDataHandling); // 100 MB max blob import
        BindSubscription(IgnoreEvents);
        IgnoreEvents.SuspendStandardSubscribers();
        TotalProceedWeight := 0;
        TotalProceedCost := 0;
        RowFixedCost := ThreadsMgt.ArchiveRowFixedCost(Archive."Archive ID");

        LastThreadUpdateDT := CurrentDateTime;
        // Users first : their rows build the security ID map applied to the tables keyed by user (access control...),
        // all on the same thread (see CreateImportThreads)
        ArchiveFile.SetRange("Matched Table ID", Database::User);
        ImportFiles(Rec, Archive, ArchiveFile, IgnoreEvents);
        ArchiveFile.SetFilter("Matched Table ID", '<>%1', Database::User);
        ImportFiles(Rec, Archive, ArchiveFile, IgnoreEvents);
        ArchiveFile.SetRange("Matched Table ID");

        IgnoreEvents.ResumeStandardSubscribers();
        UnbindSubscription(IgnoreEvents);

        // All thread completed, update archive status + remove threads
        OtherThreads.SetRange("Archive ID", Archive."Archive ID");
        OtherThreads.SetFilter("Thread No.", '<>%1', Rec."Thread No.");
        OtherThreads.SetFilter(Status, '<>%1', OtherThreads.Status::"Completed ✅");
        if OtherThreads.IsEmpty() then begin
            Archive.Get(Archive."Archive Name", Archive."Archive ID");
            // Detect if fully or partialy imported
            ArchiveFile.SetRange("Archive ID", Rec."Archive ID");
            ArchiveFile.SetRange("Affected Thread", Rec."Thread No.");
            ArchiveFile.SetRange(Imported, false);
            if ArchiveFile.IsEmpty then
                Archive."Process Status" := Archive."Process Status"::"✅ Imported"
            else
                Archive."Process Status" := Archive."Process Status"::"✅ Partially Imported";
            if Archive."Process Started At" <> 0DT then
                Archive."Import Duration" := CurrentDateTime - Archive."Process Started At";
            Archive.Modify();
            ArchEntity.MarkImported(Archive);
            if Archive."Import Use SQL Bulk" then
                SelectLatestVersion(); // clear instance cache to force SQL table re-read
            // Remove all threads later
            Sleep(250);
            OtherThreads.Reset();
            OtherThreads.SetRange("Archive ID", Archive."Archive ID");
            OtherThreads.DeleteAll();
            Commit();
        end else begin
            // Mark thread as completed
            Rec.Status := Rec.Status::"Completed ✅";
            Rec.Modify();
            Commit();
        end;
    end;

    local procedure ImportFiles(var Thread: Record "TOO Pipou Thread"; var Archive: Record "TOO Pipou Archive"; var ArchiveFile: Record "TOO Pipou Archive Files"; var IgnoreEvents: Codeunit "TOO Pipou Import Events")
    var
        ArchiveTables: Record "TOO Pipou Archive Tables";
        ChunkStartedAt: DateTime;
        EntityRows: Integer;
    begin
        if ArchiveFile.FindSet() then
            repeat
                ArchiveTables.ReadIsolation := ArchiveTables.ReadIsolation::ReadUncommitted;
                ArchiveTables.Get(ArchiveFile."Archive ID", ArchiveFile."Table ID");
                IgnoreEvents.SetCurrentTableNo(ArchiveFile."Table ID");
                // Progress in row weight (bytes of the decoded chunk per row, as "TOO Pipou Threads Mgt." totals it) :
                // counted batch by batch by ImportTableData on the rows of the imported company, the rest of a chunk
                // skipped or failed is added once it is over, so that the thread ends on its total
                RowWeight := ThreadsMgt.ChunkRowWeight(ArchiveFile."Uncompressed Length", ArchiveFile."Number Of Recs");
                RowCost := ThreadsMgt.ChunkRowCost(RowWeight, RowFixedCost, ThreadsMgt.TableKeyWeight(ArchiveFile."Archive ID", ArchiveFile."Table ID", KeyWeightCache)); // time cost, for the remaining duration
                ChunkWeightDone := 0;
                ChunkCostDone := 0;
                ChunkStartedAt := CurrentDateTime();
                if not ImportTableData(Thread, Archive, ArchiveFile, ArchiveTables) then
                    PipouMgt.LogALErrorMessage(ArchiveFile, GetLastErrorText(), GetLastErrorCallStack());
                LogChunkTiming(ArchiveFile, ChunkStartedAt);
                EntityRows := EntityRowCount(ArchiveFile, ArchiveTables.DataPerCompany, Archive."Import Entity ID");
                TotalProceedWeight += ThreadsMgt.ChunkWeight(EntityRows, RowWeight) - ChunkWeightDone;
                TotalProceedCost += ThreadsMgt.ChunkWeight(EntityRows, RowCost) - ChunkCostDone;
            until ArchiveFile.Next() = 0;
        Thread."Weight Proceed" := TotalProceedWeight;
        Thread."Cost Proceed" := TotalProceedCost;
    end;
    #endregion

    #region Import Table
    // CARC reader (CARC.md). Every column of the chunk the import needs gets a decoder slot : the mapped fields, plus the
    // sources of their sameAs / diffOf modifiers, sources first. Rows are decoded in order (every codec is sequential),
    // only the rows of the imported company are inserted.
    [TryFunction]
    local procedure ImportTableData(var Thread: Record "TOO Pipou Thread"; var Archive: Record "TOO Pipou Archive"; var ArchiveFile: Record "TOO Pipou Archive Files"; var Table: Record "TOO Pipou Archive Tables")
    var
        Fields: Record Field;
        TableMeta: Record "Table Metadata";
        ArchiveFields: Record "TOO Pipou Archive Fields";
        ArchiveTable: Record "TOO Pipou Archive Tables";
        ArchEntity: Record "TOO Pipou Archive Entity";
        EmptyRecID: RecordId;
        RecordRef: RecordRef;
        IsMediaTable: Boolean;
        IsUserTable: Boolean;
        FileRecordPosition: Integer;
        PkFieldsMapped: Integer;
        RecorsNbUnChecked: Integer;
        RowFrom: Integer;
        RowCount: Integer;
        Row: Integer;
        LastRow: Integer;
        Cnt: Integer;
        M: Integer;
        D: Integer;
        S: Integer;
        InRange: Boolean;
        NothingMappedErr: Label 'Unable to match any field of the archive in table "%1".', Comment = 'Aucun champ de l''archive n''a pu être associé dans la table "%1".';
        PkNotMappedErr: Label 'Primary key not mapped or partialy mapped for table "%1". The primary key must be mapped to import data.', Comment = 'Clé primaire non associée ou partiellement associée pour la table "%1". La clé primaire doit être associée pour importer les données.';
        TableNotFoundMsg: Label 'Unable to find table ID %1 : "%2".', Comment = 'Impossible de trouver la table ID %1 : "%2".';
        RowsMismatchErr: Label 'Chunk "%1" holds %2 rows, the archive metadata announces %3.', Comment = 'Le bloc "%1" contient %2 lignes, les métadonnées de l''archive en annoncent %3.';
    begin
        // Skip retention setup tables throwing errors
        if ArchiveFile."Table ID" in [Database::"Retention Policy Setup", Database::"Retention Period", Database::"Retention Policy Setup Line", 3903, 9008, 8903] then
            exit;

        #region Check Table
        if not TableMeta.Get(ArchiveFile."Matched Table ID") then begin
            if ArchiveFile."Chunk No." = 1 then // log only first attempt
                PipouMgt.LogParsingFieldWarningMessage(ArchiveFile, EmptyRecID, StrSubstNo(TableNotFoundMsg, ArchiveFile."Matched Table ID", ArchiveFile."Table Name"));
            exit;
        end;
        #endregion

        // Rows of the imported company : none in this chunk, it is done
        EntityRange(ArchiveFile, Table.DataPerCompany, Archive."Import Entity ID", RowFrom, RowCount);
        if RowCount = 0 then begin
            MarkImported(ArchiveFile);
            exit;
        end;

        #region Fields
        // Matched fields : the record buffer is opened once per chunk and reused for every record, every present
        // matched column rewrites its value on each record, absent ones keep their initial blank.
        RecordRef.Open(ArchiveFile."Matched Table ID", false, Archive."Import Destination Company");
        MatchedCount := 0;
        ArchiveFields.SetRange("Archive ID", Archive."Archive ID");
        ArchiveFields.SetRange("Table ID", ArchiveFile."Table ID");
        if ArchiveFields.FindSet() then
            repeat
                if (ArchiveFields."Matched Field ID" > 0) and not ArchiveFields.Masked and (ArchiveFields.Kind <> 0) then
                    if Fields.Get(ArchiveFile."Matched Table ID", ArchiveFields."Matched Field ID") then
                        // System fields are set by the platform on an AL insert
                        if Fields."No." < 2000000000 then begin
                            MatchedCount += 1;
                            MSrcField[MatchedCount] := ArchiveFields."Field ID";
                            MLen[MatchedCount] := Fields.Len;
                            MFieldRef[MatchedCount] := RecordRef.Field(Fields."No.");
                            MType[MatchedCount] := MFieldRef[MatchedCount].Type;
                            MSlot[MatchedCount] := 0;
                            if Fields.IsPartOfPrimaryKey then
                                PkFieldsMapped += 1;
                        end;
            until ArchiveFields.Next() = 0;
        if MatchedCount = 0 then
            Error(NothingMappedErr, TableMeta.Name);
        Fields.SetRange(TableNo, ArchiveFile."Matched Table ID");
        Fields.SetRange(IsPartOfPrimaryKey, true);
        if Fields.Count() <> PkFieldsMapped then
            Error(PkNotMappedErr, TableMeta.Name);
        #endregion

        #region Truncate
        // Tenant media is shared by every company of the tenant : never emptied, existing payloads are kept
        IsMediaTable := ArchiveFile."Matched Table ID" in [Database::"Tenant Media", Database::"Tenant Media Set"];
        // Users and their rights : merged row by row into the existing ones (WriteUserRow)
        IsUserTable := ArchiveFile."Matched Table ID" in [Database::User, Database::"User Property", Database::"User Personalization", Database::"Access Control", Database::"Tenant Permission Set", Database::"Tenant Permission"];
        if IsUserTable then begin
            UserDestCompany := Archive."Import Destination Company";
            UserSrcCompany := '';
            if ArchEntity.Get(Archive."Archive ID", Archive."Import Entity ID") then
                UserSrcCompany := ArchEntity."Company Name";
        end;
        ArchiveTable.LockTable();
        ArchiveTable.Get(Archive."Archive ID", ArchiveFile."Table ID");
        // Same for every system table (users, access control...) : emptying them would lock everyone out, the running session included
        if Archive.DeleteData and not ArchiveTable."PreImport Truncated" and (ArchiveFile."Matched Table ID" < 2000000000) then begin
            Thread."Current Table" := CopyStr(Table."Table Name", 1, MaxStrLen(Thread."Current Table"));
            Thread."Current File" := ArchiveFile."File Name";
            Thread."Current File Progress %" := 0;
            Thread."Total Rec. Proceed" := TotalProceedRec;
            Thread."Weight Proceed" := TotalProceedWeight;
            Thread."Cost Proceed" := TotalProceedCost;
            Thread.Status := Thread.Status::"Truncating Table";
            Thread.Modify();
            Commit();
            if not TryClearTableContent(RecordRef) then begin
                PipouMgt.LogClearTableErrorMessage(ArchiveFile, GetLastErrorText());
                ClearLastError();
                exit;
            end;
            ArchiveTable.Get(Archive."Archive ID", ArchiveFile."Table ID");
            if not ArchiveTable."PreImport Truncated" then begin // in case two thread were truncating at same time
                ArchiveTable."PreImport Truncated" := true;
                ArchiveTable.Modify();
            end;
        end;
        Commit();
        #endregion

        #region Decode setup
        Thread."Current Table" := CopyStr(Table."Table Name", 1, MaxStrLen(Thread."Current Table"));
        Thread."Current File" := ArchiveFile."File Name";
        Thread."Current File Progress %" := 0;
        Thread."Total Rec. Proceed" := TotalProceedRec;
        Thread."Weight Proceed" := TotalProceedWeight;
        Thread."Cost Proceed" := TotalProceedCost;
        Thread.Status := Thread.Status::"Decompressing - Decoding";
        Thread.Modify();
        Commit();

        ColStoreMgt.OpenColStore(ArchiveFile);
        ChunkRows := ColStoreMgt.RowCount();
        if ChunkRows <> ArchiveFile."Number Of Recs" then
            Error(RowsMismatchErr, ArchiveFile."File Name", ChunkRows, ArchiveFile."Number Of Recs");
        SlotCount := 0;
        Clear(ChunkTexts);
        Clear(ChunkInts);
        Clear(ChunkCodes);
        for M := 1 to MatchedCount do
            MSlot[M] := EnsureSlot(Archive, ArchiveFile, MSrcField[M]);
        for D := 1 to SlotCount do
            SlotMatched[D] := 0;
        for M := 1 to MatchedCount do
            if MSlot[M] <> 0 then
                SlotMatched[MSlot[M]] := M;
        // One action per matched field (archive kind x destination type, see InsertBatch) and the offset of its slot's
        // values in the batch arrays : the row loop runs a single case per cell
        for M := 1 to MatchedCount do begin
            MAct[M] := 0;
            S := MSlot[M];
            if S <> 0 then begin
                MBase[M] := (S - 1) * 256;
                case SlotKind[S] of
                    1:
                        MAct[M] := 6;
                    2, 3:
                        case MType[M] of
                            FieldType::Option:
                                MAct[M] := 3;
                            FieldType::Integer:
                                MAct[M] := 2;
                            FieldType::Duration:
                                MAct[M] := 11;
                            FieldType::Decimal:
                                MAct[M] := 12;
                            else
                                MAct[M] := 10;
                        end;
                    4:
                        MAct[M] := 4;
                    5:
                        MAct[M] := 5;
                    6:
                        MAct[M] := 9;
                    7:
                        MAct[M] := 7;
                    8:
                        MAct[M] := 8;
                    9:
                        case MType[M] of
                            FieldType::DateFormula:
                                MAct[M] := 13;
                            FieldType::TableFilter:
                                MAct[M] := 14;
                            else
                                MAct[M] := 1;
                        end;
                    10: // blob, ref : read from the column straight into the field, row by row
                        if SlotCodec[S] = 1 then
                            MAct[M] := 15;
                    11:
                        if SlotCodec[S] = 1 then
                            MAct[M] := 16;
                end;
            end;
        end;
        #endregion

        #region Parse Records
        if ImportBaseDT = 0DT then
            Evaluate(ImportBaseDT, '1753-01-02T00:00:00Z', 9); // datetime v base, one day later : 1753-01-01 is 0DT (TOO CARC Codec)
        if not P10Ready then begin
            P10[1] := 1;
            for D := 2 to ArrayLen(P10) do
                P10[D] := P10[D - 1] * 10;
            P10Ready := true;
        end;
        // Rows by batches of at most 256 : every slot decodes its values of the batch in one tight loop (DecodeBatch), then
        // the rows are built and inserted (InsertBatch). A procedure call per cell costs ~450 ns : here one call per slot
        // and per batch. Every codec is sequential : the rows before the imported company are decoded too, in batches of
        // their own (never inserted, their blobs are skipped).
        LastRow := RowFrom + RowCount - 1;
        Row := 0;
        while Row <= LastRow do begin
            InRange := Row >= RowFrom;
            if InRange then
                Cnt := LastRow - Row + 1
            else
                Cnt := RowFrom - Row;
            if Cnt > 256 then
                Cnt := 256;
            for D := 1 to SlotCount do
                DecodeBatch(D, Cnt, InRange);
            if InRange then begin
                InsertBatch(RecordRef, ArchiveFile, Cnt, IsUserTable, IsMediaTable);
                RecorsNbUnChecked += Cnt;
                ChunkWeightDone += Cnt * RowWeight;
                TotalProceedWeight += Cnt * RowWeight;
                ChunkCostDone += Cnt * RowCost;
                TotalProceedCost += Cnt * RowCost;
                if RecorsNbUnChecked >= 1000 then
                    UpdateImportProgress(RecorsNbUnChecked, FileRecordPosition, Table, ArchiveFile, Thread);
            end;
            Row += Cnt;
        end;
        FileRecordPosition += RecorsNbUnChecked;
        TotalProceedRec += RecorsNbUnChecked;
        #endregion

        // Free RAM
        RecordRef.Close();
        Clear(ColStoreMgt);
        Clear(SlotBlob);
        Clear(SlotOwnBlob);
        Clear(SlotMainBlob);
        Clear(SlotAuxBlob);
        Clear(SlotFlagBlob);

        #region Commit
        Thread."Current File Progress %" := 100;
        Thread."Total Rec. Proceed" := TotalProceedRec;
        Thread."Weight Proceed" := TotalProceedWeight;
        Thread."Cost Proceed" := TotalProceedCost;
        Thread.Status := Thread.Status::Commiting;
        Thread.Modify();
        Commit();
        ClearLastError();
        if TryCommit() then
            MarkImported(ArchiveFile)
        else
            PipouMgt.LogCommitErrorMessage(ArchiveFile, GetLastErrorText());
        #endregion
    end;

    /// <summary>Start and duration of the import of a chunk, kept on its file record : the data to calibrate the remaining duration estimate.</summary>
    local procedure LogChunkTiming(var ArchiveFile: Record "TOO Pipou Archive Files"; StartedAt: DateTime)
    var
        LockedArchiveFile: Record "TOO Pipou Archive Files";
        DurationMs: Integer;
    begin
        DurationMs := CurrentDateTime() - StartedAt;
        // Same row-level update as MarkImported
        LockedArchiveFile.LockTable(true);
        LockedArchiveFile.SetRange("Archive Name", ArchiveFile."Archive Name");
        LockedArchiveFile.SetRange("Archive ID", ArchiveFile."Archive ID");
        LockedArchiveFile.SetRange("File Name", ArchiveFile."File Name");
        LockedArchiveFile.ModifyAll("Import Started At", StartedAt, false);
        LockedArchiveFile.ModifyAll("Import Duration (ms)", DurationMs, false);
        Commit();
    end;

    local procedure MarkImported(var ArchiveFile: Record "TOO Pipou Archive Files")
    var
        LockedArchiveFile: Record "TOO Pipou Archive Files";
    begin
        // LockTable + filter by PK = row-level UPDLOCK, avoids table/range lock for BC < 23 (before tri-state lock versions)
        LockedArchiveFile.LockTable(true);
        LockedArchiveFile.SetRange("Archive Name", ArchiveFile."Archive Name");
        LockedArchiveFile.SetRange("Archive ID", ArchiveFile."Archive ID");
        LockedArchiveFile.SetRange("File Name", ArchiveFile."File Name");
        LockedArchiveFile.ModifyAll(Imported, true, false); // Avoid double sql round trip get + modify
        Commit();
    end;

    [TryFunction]
    local procedure TryCommit()
    begin
        Commit();
    end;
    #endregion

    #region Entities
    /// <summary>
    /// Rows of the chunk belonging to <paramref name="EntityID"/> (CARC.md §3.2) : one run per company, so one range.
    /// A shared table (DataPerCompany = false, entity 0) imports all its rows.
    /// </summary>
    procedure EntityRange(var ArchiveFile: Record "TOO Pipou Archive Files"; PerEntity: Boolean; EntityID: Integer; var RowFrom: Integer; var RowCount: Integer)
    var
        Part: Text;
        Sep: Integer;
        RunEntity: Integer;
        RunRows: Integer;
        Start: Integer;
    begin
        RowFrom := 0;
        RowCount := 0;
        if (not PerEntity) or (ArchiveFile."Entity Runs" = '') then begin
            RowCount := ArchiveFile."Number Of Recs";
            exit;
        end;
        Start := 0;
        foreach Part in ArchiveFile."Entity Runs".Split(';') do
            if Part <> '' then begin
                Sep := StrPos(Part, ':');
                Evaluate(RunEntity, CopyStr(Part, 1, Sep - 1));
                Evaluate(RunRows, CopyStr(Part, Sep + 1));
                if RunEntity = EntityID then begin
                    RowFrom := Start;
                    RowCount := RunRows;
                    exit;
                end;
                Start += RunRows;
            end;
    end;

    procedure EntityRowCount(var ArchiveFile: Record "TOO Pipou Archive Files"; PerEntity: Boolean; EntityID: Integer): Integer
    var
        RowFrom: Integer;
        RowCount: Integer;
    begin
        EntityRange(ArchiveFile, PerEntity, EntityID, RowFrom, RowCount);
        exit(RowCount);
    end;
    #endregion

    #region Decoder slots
    /// <summary>
    /// Decoder slot of a field for the current chunk, 0 when its column is absent (every value empty). Sources of a
    /// sameAs / diffOf column get their slot first : DecodeSlot runs the slots in creation order.
    /// </summary>
    local procedure EnsureSlot(var Archive: Record "TOO Pipou Archive"; var ArchiveFile: Record "TOO Pipou Archive Files"; FieldNo: Integer): Integer
    var
        ArchField: Record "TOO Pipou Archive Fields";
        Col: Integer;
        D: Integer;
        SameSlot: Integer;
        DiffSlot: Integer;
        Kind: Integer;
        CodecNo: Integer;
        N: Integer;
        RawIn: InStream;
        FlagsOut: OutStream;
        DataOut: OutStream;
        FlagIn: InStream;
        B: Byte;
        R: Integer;
        UnknownCodecErr: Label 'Chunk "%1", field %2 : codec "%3" is not supported by this application (newer CARC minor version).', Comment = 'Bloc "%1", champ %2 : le codec "%3" n''est pas pris en charge par cette application (version mineure CARC plus récente).';
        TooManyErr: Label 'Chunk "%1" : too many columns to decode.', Comment = 'Bloc "%1" : trop de colonnes à décoder.';
        SourceErr: Label 'Chunk "%1", field %2 : modifier source %3 is not a field of the archive.', Comment = 'Bloc "%1", champ %2 : la source %3 du modificateur n''est pas un champ de l''archive.';
        SameAsKindErr: Label 'Chunk "%1", field %2 : sameAs is not allowed on kind "%3".', Comment = 'Bloc "%1", champ %2 : sameAs n''est pas autorisé sur le type "%3".';
    begin
        for D := 1 to SlotCount do
            if SlotField[D] = FieldNo then
                exit(D);
        Col := ColStoreMgt.ColumnIndexOf(FieldNo);
        if Col = 0 then
            exit(0);
        if not ArchField.Get(Archive."Archive ID", ArchiveFile."Table ID", FieldNo) then
            Error(SourceErr, ArchiveFile."File Name", FieldNo, FieldNo);
        Kind := ArchField.Kind;
        CodecNo := Codec.CodecFromName(ColStoreMgt.ColumnCodec(Col));
        if CodecNo = 0 then
            Error(UnknownCodecErr, ArchiveFile."File Name", FieldNo, ColStoreMgt.ColumnCodec(Col));
        // Sources first
        if ColStoreMgt.ColumnSameAs(Col) <> 0 then begin
            if Kind in [Codec.KindBlob(), Codec.KindRef()] then
                Error(SameAsKindErr, ArchiveFile."File Name", FieldNo, Codec.KindName(Kind));
            SameSlot := EnsureSlot(Archive, ArchiveFile, ColStoreMgt.ColumnSameAs(Col));
            if SameSlot = 0 then
                Error(SourceErr, ArchiveFile."File Name", FieldNo, ColStoreMgt.ColumnSameAs(Col));
        end;
        if ColStoreMgt.ColumnDiffOf(Col) <> 0 then begin
            DiffSlot := EnsureSlot(Archive, ArchiveFile, ColStoreMgt.ColumnDiffOf(Col));
            if DiffSlot = 0 then
                Error(SourceErr, ArchiveFile."File Name", FieldNo, ColStoreMgt.ColumnDiffOf(Col));
        end;
        if SlotCount >= ArrayLen(SlotField) then
            Error(TooManyErr, ArchiveFile."File Name");
        SlotCount += 1;
        D := SlotCount;
        SlotField[D] := FieldNo;
        SlotKind[D] := Kind;
        case Kind of
            4:
                SlotStore[D] := 2;
            9:
                SlotStore[D] := 3;
            8:
                SlotStore[D] := 4;
            10, 11:
                SlotStore[D] := 0;
            else
                SlotStore[D] := 1;
        end;
        SlotCodec[D] := CodecNo;
        SlotSame[D] := SameSlot;
        SlotDiff[D] := DiffSlot;
        SlotPrevBig[D] := 0;
        SlotPrevText[D] := '';
        SlotPrevAscii[D] := 0;
        SlotCodePos[D] := 0;

        // Column bytes. A sameAs column : the flag bytes go to their own stream, the own values are decoded like a column.
        ColStoreMgt.GetColumnBlob(Col, SlotBlob[D]);
        N := ChunkRows;
        if SameSlot <> 0 then begin
            SlotBlob[D].CreateInStream(RawIn);
            Clear(SlotFlagBlob[D]);
            SlotFlagBlob[D].CreateOutStream(FlagsOut);
            CopyStream(FlagsOut, RawIn, ChunkRows);
            Clear(SlotOwnBlob[D]);
            SlotOwnBlob[D].CreateOutStream(DataOut);
            CopyStream(DataOut, RawIn);
            // Own values : the non zero flags
            SlotFlagBlob[D].CreateInStream(FlagIn);
            N := 0;
            for R := 1 to ChunkRows do begin
                FlagIn.Read(B);
                if B <> 0 then
                    N += 1;
            end;
            SlotFlagBlob[D].CreateInStream(SlotFlags[D]);
            SlotOwnBlob[D].CreateInStream(SlotIn[D]);
        end else
            SlotBlob[D].CreateInStream(SlotIn[D]); // raw : on a UTF-8 InStream Read(Byte) decodes a character (SetupCodec reopens the text codecs)
        SetupCodec(Archive, ArchiveFile, D, N);
        exit(D);
    end;

    /// <summary>Per codec preparation (CARC.md §6) : header, dictionary entries, secondary streams.</summary>
    local procedure SetupCodec(var Archive: Record "TOO Pipou Archive"; var ArchiveFile: Record "TOO Pipou Archive Files"; D: Integer; N: Integer)
    var
        ArchField: Record "TOO Pipou Archive Fields";
        PlaneBlob: array[16] of Codeunit "Temp Blob";
        PlaneIn: array[16] of InStream;
        PlaneOut: OutStream;
        RowOut: OutStream;
        AuxOut: OutStream;
        MainOut: OutStream;
        B: Byte;
        E: Integer;
        I: Integer;
        K: Integer;
        IntValue: Integer;
        Code: BigInteger;
        KindCodecErr: Label 'Chunk "%1", field %2 : codec "%3" is not allowed on kind "%4".', Comment = 'Bloc "%1", champ %2 : le codec "%3" n''est pas autorisé sur le type "%4".';
        NoDictErr: Label 'Chunk "%1", field %2 : the archive dictionary "%3" is missing.', Comment = 'Bloc "%1", champ %2 : le dictionnaire d''archive "%3" est manquant.';
    begin
        // SlotIn[D] : the column's value bytes (its own values for a sameAs column). A codec with several regions
        // moves them into SlotMainBlob / SlotAuxBlob and re-points the streams there.
        case SlotCodec[D] of
            Codec.CodecPlain():
                if SlotKind[D] = Codec.KindText() then
                    OpenSlotUtf8(D);
            Codec.CodecVarint(), Codec.CodecDelta():
                if not (SlotKind[D] in [Codec.KindI32(), Codec.KindI64(), Codec.KindDate(), Codec.KindTime(), Codec.KindDateTime()]) then
                    Error(KindCodecErr, ArchiveFile."File Name", SlotField[D], Codec.CodecName(SlotCodec[D]), Codec.KindName(SlotKind[D]));
            Codec.CodecPlanes():
                case SlotKind[D] of
                    Codec.KindDateTime():
                        begin
                            // n x i32 days, then n x i32 ms : the second plane gets its own stream
                            Clear(SlotMainBlob[D]);
                            SlotMainBlob[D].CreateOutStream(MainOut);
                            CopyStream(MainOut, SlotIn[D], N * 4);
                            Clear(SlotAuxBlob[D]);
                            SlotAuxBlob[D].CreateOutStream(AuxOut);
                            CopyStream(AuxOut, SlotIn[D]);
                            SlotMainBlob[D].CreateInStream(SlotIn[D]);
                            SlotAuxBlob[D].CreateInStream(SlotAux[D]);
                        end;
                    Codec.KindGuid():
                        begin
                            // 16 byte planes transposed back to 16 bytes per row, then read as plain GUIDs
                            for K := 1 to 16 do begin
                                PlaneBlob[K].CreateOutStream(PlaneOut);
                                CopyStream(PlaneOut, SlotIn[D], N);
                                PlaneBlob[K].CreateInStream(PlaneIn[K]);
                            end;
                            Clear(SlotMainBlob[D]);
                            SlotMainBlob[D].CreateOutStream(RowOut);
                            for I := 1 to N do
                                for K := 1 to 16 do begin
                                    PlaneIn[K].Read(B);
                                    RowOut.Write(B);
                                end;
                            SlotMainBlob[D].CreateInStream(SlotIn[D]);
                            SlotCodec[D] := Codec.CodecPlain();
                        end;
                    else
                        Error(KindCodecErr, ArchiveFile."File Name", SlotField[D], Codec.CodecName(SlotCodec[D]), Codec.KindName(SlotKind[D]));
                end;
            Codec.CodecFront():
                begin
                    if SlotKind[D] <> Codec.KindText() then
                        Error(KindCodecErr, ArchiveFile."File Name", SlotField[D], Codec.CodecName(SlotCodec[D]), Codec.KindName(SlotKind[D]));
                    // The shared byte count is a single varint byte < 128 (WriteFront caps it) : readable as UTF-8
                    OpenSlotUtf8(D);
                end;
            Codec.CodecDict():
                begin
                    // entries (chunk local), then n code bytes, then the escapes : codes and escapes get their own stream
                    E := Codec.ReadUVarint(SlotIn[D]);
                    case SlotKind[D] of
                        Codec.KindText():
                            begin
                                SlotBase[D] := ChunkTexts.Count();
                                for I := 1 to E do
                                    ChunkTexts.Add(Codec.ReadUtf8Z(SlotIn[D]));
                            end;
                        Codec.KindI32():
                            begin
                                SlotBase[D] := ChunkInts.Count();
                                for I := 1 to E do begin
                                    SlotIn[D].Read(IntValue);
                                    ChunkInts.Add(IntValue);
                                end;
                            end;
                        else
                            Error(KindCodecErr, ArchiveFile."File Name", SlotField[D], Codec.CodecName(SlotCodec[D]), Codec.KindName(SlotKind[D]));
                    end;
                    SplitCodesAndEscapes(D, N);
                end;
            Codec.CodecGlobal():
                begin
                    if not ArchField.Get(Archive."Archive ID", ArchiveFile."Table ID", SlotField[D]) then
                        Error(NoDictErr, ArchiveFile."File Name", SlotField[D], '');
                    if not ArchiveDict.Get(Archive."Archive ID", ArchField."Dictionary File Name") then
                        Error(NoDictErr, ArchiveFile."File Name", SlotField[D], ArchField."Dictionary File Name");
                    // Archive dictionary : loaded once per thread into a flat list, a code is a direct index
                    case SlotKind[D] of
                        Codec.KindText():
                            if not DictBaseByName.Get(ArchiveDict."File Name", SlotBase[D]) then begin
                                SlotBase[D] := ArchiveDict.LoadImportDictionary(Archive."Archive ID", ArchiveDict."File Name", DictFlat);
                                DictBaseByName.Set(ArchiveDict."File Name", SlotBase[D]);
                            end;
                        Codec.KindI32():
                            if not IntDictBaseByName.Get(ArchiveDict."File Name", SlotBase[D]) then begin
                                SlotBase[D] := ArchiveDict.LoadImportIntDictionary(Archive."Archive ID", ArchiveDict."File Name", IntDictFlat);
                                IntDictBaseByName.Set(ArchiveDict."File Name", SlotBase[D]);
                            end;
                        else
                            Error(KindCodecErr, ArchiveFile."File Name", SlotField[D], Codec.CodecName(SlotCodec[D]), Codec.KindName(SlotKind[D]));
                    end;
                    SlotDictCount[D] := ArchiveDict."Entry Count";
                    SlotGlobalSize[D] := ArchField."Dict Index Size";
                    if SlotGlobalSize[D] = 4 then begin
                        // varint delta codes : the escapes start after the last code, only known once decoded
                        SlotCodeBase[D] := ChunkCodes.Count();
                        Code := 0;
                        for I := 1 to N do begin
                            Code += Codec.ReadSVarint(SlotIn[D]);
                            IntValue := Code;
                            ChunkCodes.Add(IntValue);
                        end;
                        // the rest of the stream : the escapes, text ones decoded through their own UTF-8 stream
                        if SlotKind[D] = Codec.KindText() then begin
                            Clear(SlotAuxBlob[D]);
                            SlotAuxBlob[D].CreateOutStream(AuxOut);
                            CopyStream(AuxOut, SlotIn[D]);
                            SlotAuxBlob[D].CreateInStream(SlotAux[D], TextEncoding::UTF8);
                        end else
                            SlotAux[D] := SlotIn[D];
                    end else begin
                        SlotGlobalSize[D] := 1;
                        SplitCodesAndEscapes(D, N);
                    end;
                end;
            Codec.CodecTableDict():
                begin
                    if SlotKind[D] <> Codec.KindText() then
                        Error(KindCodecErr, ArchiveFile."File Name", SlotField[D], Codec.CodecName(SlotCodec[D]), Codec.KindName(SlotKind[D]));
                    SlotBase[D] := TableDictState(ArchiveFile, SlotField[D], SlotIn[D]);
                end;
        end;
    end;

    /// <summary>dict / global size 1 : the n code bytes and the escapes after them, each on its own stream.</summary>
    local procedure SplitCodesAndEscapes(D: Integer; N: Integer)
    var
        CodesOut: OutStream;
        EscOut: OutStream;
    begin
        Clear(SlotMainBlob[D]);
        SlotMainBlob[D].CreateOutStream(CodesOut);
        CopyStream(CodesOut, SlotIn[D], N);
        Clear(SlotAuxBlob[D]);
        SlotAuxBlob[D].CreateOutStream(EscOut);
        CopyStream(EscOut, SlotIn[D]);
        SlotMainBlob[D].CreateInStream(SlotIn[D]);
        if SlotKind[D] = Codec.KindText() then
            SlotAuxBlob[D].CreateInStream(SlotAux[D], TextEncoding::UTF8)
        else
            SlotAuxBlob[D].CreateInStream(SlotAux[D]); // i32 escapes : Read(Integer), raw
    end;

    /// <summary>Text only columns (plain, front) : the column bytes reopened as UTF-8, nothing read from them yet.</summary>
    local procedure OpenSlotUtf8(D: Integer)
    begin
        if SlotSame[D] <> 0 then
            SlotOwnBlob[D].CreateInStream(SlotIn[D], TextEncoding::UTF8)
        else
            SlotBlob[D].CreateInStream(SlotIn[D], TextEncoding::UTF8);
    end;

    /// <summary>
    /// Rows of a decoded batch into the record buffer, then inserted. HOT loop first and alone in its procedure (the JIT
    /// inlines the runtime hooks of a method in source order until a budget is spent). One case per cell on the action
    /// resolved once per chunk (ImportTableData), most frequent ones first : 1 text, 2 integer, 3 option, 4 decimal,
    /// 5 date, 6 boolean, 7 datetime, 8 guid, 9 time, 10 integer kind as is (BigInteger...), 11 duration, 12 integer
    /// kind into a decimal, 13 date formula, 14 table filter, 15 blob, 16 record ID.
    /// </summary>
    local procedure InsertBatch(var RecordRef: RecordRef; var ArchiveFile: Record "TOO Pipou Archive Files"; Cnt: Integer; IsUserTable: Boolean; IsMediaTable: Boolean)
    var
        R: Integer;
        M: Integer;
        I: Integer;
        EvalLang: Integer;
        EvalOk: Boolean;
        TableFilterErr: Label 'Table filter "%1" of field "%2" cannot be evaluated in this database.', Comment = 'Le filtre de table "%1" du champ "%2" ne peut pas être évalué dans cette base de données.';
    begin
        for R := 1 to Cnt do begin
            for M := 1 to MatchedCount do begin
                I := MBase[M] + R;
                case MAct[M] of
                    1:
                        MFieldRef[M].Value := CopyStr(BatText[I], 1, MLen[M]);
                    2:
                        begin
                            EvalInt := BatBig[I];
                            MFieldRef[M].Value := EvalInt;
                        end;
                    3:
                        begin
                            EvalInt := BatBig[I];
                            EvalOption := EvalInt;
                            MFieldRef[M].Value := EvalOption;
                        end;
                    4:
                        MFieldRef[M].Value := BatDec[I];
                    5:
                        begin
                            // date p = days since 1753-01-01 << 1 | closing, 0 = 0D
                            EvalInt := BatBig[I];
                            if EvalInt <= 0 then
                                EvalDate := 0D
                            else
                                if EvalInt mod 2 = 1 then
                                    EvalDate := ClosingDate(17530101D + EvalInt div 2)
                                else
                                    EvalDate := 17530101D + EvalInt div 2;
                            MFieldRef[M].Value := EvalDate;
                        end;
                    6:
                        MFieldRef[M].Value := BatBig[I] <> 0;
                    7:
                        begin
                            // datetime v = ms since 1753-01-01T00:00:00Z, 0 = 0DT
                            if BatBig[I] = 0 then
                                EvalDateTime := 0DT
                            else
                                EvalDateTime := ImportBaseDT + (BatBig[I] - 86400000);
                            MFieldRef[M].Value := EvalDateTime;
                        end;
                    8:
                        MFieldRef[M].Value := BatGuid[I];
                    9:
                        begin
                            // time p = ms since midnight + 1, 0 = 0T
                            EvalInt := BatBig[I];
                            if EvalInt <= 0 then
                                EvalTime := 0T
                            else
                                EvalTime := 000000T + (EvalInt - 1);
                            MFieldRef[M].Value := EvalTime;
                        end;
                    10:
                        MFieldRef[M].Value := BatBig[I];
                    11:
                        begin
                            EvalDuration := BatBig[I];
                            MFieldRef[M].Value := EvalDuration;
                        end;
                    12:
                        begin
                            EvalDec := BatBig[I];
                            MFieldRef[M].Value := EvalDec;
                        end;
                    13:
                        begin
                            if (BatText[I] <> '') and not BatText[I].StartsWith('<') then
                                Evaluate(EvalDateFormula, '<' + BatText[I] + '>')
                            else
                                Evaluate(EvalDateFormula, BatText[I]);
                            MFieldRef[M].Value := EvalDateFormula;
                        end;
                    14:
                        begin
                            // en-US field captions, as the export wrote them (TOO CARC Codec). Never left
                            // empty on failure : a permission without its security filter grants more.
                            EvalLang := GlobalLanguage();
                            GlobalLanguage(Codec.TableFilterLanguage());
                            EvalOk := Evaluate(MFieldRef[M], BatText[I]);
                            GlobalLanguage(EvalLang);
                            if not EvalOk then
                                Error(TableFilterErr, BatText[I], MFieldRef[M].Name);
                        end;
                    15:
                        BlobMgt.ReadBlob(SlotIn[MSlot[M]], MFieldRef[M]);
                    16: // BC binary RecordID, parsed only for the rows inserted (rare type)
                        Codec.ReadRef(SlotIn[MSlot[M]], MFieldRef[M]);
                end;
            end;
            if IsUserTable then
                WriteUserRow(RecordRef, ArchiveFile)
            else
                if not TryInsertRecRef(RecordRef) then
                    if not IsMediaTable then // a media payload already in the tenant : kept
                        PipouMgt.LogInsertRecErrorMessage(ArchiveFile, RecordRef.RecordId, GetLastErrorText());
        end;
    end;

    /// <summary>
    /// Next Cnt values of slot D into its part of the batch arrays (BatBig / BatDec / BatText / BatGuid, at
    /// (D - 1) x 256 + row of the batch). Codec and kind codes are literals : a Codec.CodecX() / KindX() case label is a
    /// cross codeunit call per evaluation. Codecs : 1 plain, 2 varint, 3 delta, 4 planes, 5 front, 6 dict, 7 global,
    /// 8 tabledict. Kinds : 1 bool, 2 i32, 3 i64, 4 dec, 5 date, 6 time, 7 datetime, 8 guid, 9 text, 10 blob, 11 ref.
    /// sameAs : flag 0 = the source's value of this row, else an own value from the column's codec. The K own values are
    /// decoded packed at the start of the slot's part, then spread to their rows from the last one (ExpandSameAs).
    /// </summary>
    local procedure DecodeBatch(D: Integer; Cnt: Integer; InRange: Boolean)
    var
        B: Byte;
        K: Integer;
        R: Integer;
        Base: Integer;
        Src: Integer;
    begin
        K := Cnt;
        if SlotSame[D] <> 0 then begin
            K := 0;
            for R := 1 to Cnt do begin
                SlotFlags[D].Read(B);
                BatFlag[R] := B;
                if B <> 0 then
                    K += 1;
            end;
        end;
        if K > 0 then
            case SlotCodec[D] of
                1:
                    DecodePlain(D, K, InRange);
                2, 3:
                    DecodeVarint(D, K);
                4:
                    DecodePlanes(D, K);
                5:
                    DecodeFront(D, K);
                6:
                    DecodeDict(D, K);
                7:
                    DecodeGlobal(D, K);
                8:
                    DecodeTableDict(D, K);
            end;
        if SlotSame[D] <> 0 then
            ExpandSameAs(D, Cnt, K);
        // diffOf : the column holds the difference to its source (own values only)
        if SlotDiff[D] <> 0 then
            if (SlotStore[D] = 2) and (SlotStore[SlotDiff[D]] = 2) then begin
                Base := (D - 1) * 256;
                Src := (SlotDiff[D] - 1) * 256;
                if SlotSame[D] = 0 then
                    for R := 1 to Cnt do
                        BatDec[Base + R] += BatDec[Src + R]
                else
                    for R := 1 to Cnt do
                        if BatFlag[R] <> 0 then
                            BatDec[Base + R] += BatDec[Src + R];
            end;
    end;

    /// <summary>sameAs : the K packed own values to the rows flagged in BatFlag, from the last row (in place), the others take the source's value.</summary>
    local procedure ExpandSameAs(D: Integer; Cnt: Integer; K: Integer)
    var
        R: Integer;
        Base: Integer;
        Src: Integer;
    begin
        Base := (D - 1) * 256;
        Src := (SlotSame[D] - 1) * 256;
        case SlotStore[D] of
            1:
                for R := Cnt downto 1 do
                    if BatFlag[R] <> 0 then begin
                        BatBig[Base + R] := BatBig[Base + K];
                        K -= 1;
                    end else
                        BatBig[Base + R] := BatBig[Src + R];
            2:
                for R := Cnt downto 1 do
                    if BatFlag[R] <> 0 then begin
                        BatDec[Base + R] := BatDec[Base + K];
                        K -= 1;
                    end else
                        BatDec[Base + R] := BatDec[Src + R];
            3:
                for R := Cnt downto 1 do
                    if BatFlag[R] <> 0 then begin
                        BatText[Base + R] := BatText[Base + K];
                        K -= 1;
                    end else
                        BatText[Base + R] := BatText[Src + R];
            4:
                for R := Cnt downto 1 do
                    if BatFlag[R] <> 0 then begin
                        BatGuid[Base + R] := BatGuid[Base + K];
                        K -= 1;
                    end else
                        BatGuid[Base + R] := BatGuid[Src + R];
        end;
    end;

    /// <summary>plain : K values as CARC.md §5 writes them. Blobs and refs of inserted rows are read by InsertBatch, the others skipped here.</summary>
    local procedure DecodePlain(D: Integer; K: Integer; InRange: Boolean)
    var
        B: Byte;
        Scale: Byte;
        I: Integer;
        Last: Integer;
        Code: Integer;
        Hi: Integer;
        Count: Integer;
        Neg: Boolean;
        Big: BigInteger;
        MulBig: BigInteger;
        Value: Decimal;
        Mul: Decimal;
        ScaleErr: Label 'CARC decimal scale %1 above 28.', Comment = 'Échelle décimale CARC %1 supérieure à 28.';
    begin
        I := (D - 1) * 256;
        Last := I + K;
        case SlotKind[D] of
            9:
                while I < Last do begin
                    I += 1;
                    SlotIn[D].Read(BatText[I]);
                end;
            2, 5, 6:
                while I < Last do begin
                    I += 1;
                    SlotIn[D].Read(Code);
                    BatBig[I] := Code;
                end;
            1:
                while I < Last do begin
                    I += 1;
                    SlotIn[D].Read(B);
                    BatBig[I] := B;
                end;
            4:
                // dec : scale byte + svarint mantissa. BigInteger while the mantissa fits (8 bytes = 55 bits), decimal
                // beyond : amounts take the fast path (same as TOO CARC Codec.ReadDecimal)
                while I < Last do begin
                    I += 1;
                    SlotIn[D].Read(Scale);
                    SlotIn[D].Read(B);
                    Neg := B mod 2 = 1;
                    Big := (B mod 128) div 2;
                    MulBig := 64;
                    Count := 0;
                    while (B >= 128) and (Count < 7) do begin
                        SlotIn[D].Read(B);
                        Big += (B mod 128) * MulBig;
                        MulBig *= 128;
                        Count += 1;
                    end;
                    Value := Big;
                    if B >= 128 then begin
                        // Beyond 55 bits : decimal arithmetic, the multiplier only grows while bytes follow (2^97 would overflow)
                        Mul := MulBig;
                        repeat
                            SlotIn[D].Read(B);
                            Value += (B mod 128) * Mul;
                            if B >= 128 then
                                Mul *= 128;
                        until B < 128;
                    end;
                    if Neg then
                        Value := -Value - 1;
                    if Scale > 0 then begin
                        if Scale > 28 then
                            Error(ScaleErr, Scale);
                        Value := Value / P10[Scale + 1];
                    end;
                    BatDec[I] := Value;
                end;
            3, 7:
                // i64 little endian : two i32 reads, the low one taken unsigned
                while I < Last do begin
                    I += 1;
                    SlotIn[D].Read(Code);
                    SlotIn[D].Read(Hi);
                    Big := Hi;
                    Big := Big * 4294967296L + Code;
                    if Code < 0 then
                        Big += 4294967296L;
                    BatBig[I] := Big;
                end;
            8:
                while I < Last do begin
                    I += 1;
                    SlotIn[D].Read(BatGuid[I]);
                end;
            10:
                if not (InRange and (SlotMatched[D] <> 0)) then
                    for I := 1 to K do
                        BlobMgt.SkipBlob(SlotIn[D]);
            11:
                if not (InRange and (SlotMatched[D] <> 0)) then
                    for I := 1 to K do
                        Codec.SkipRef(SlotIn[D]);
        end;
    end;

    /// <summary>varint (2) and delta (3) : K zigzag varints, inlined (TOO CARC Codec.ReadSVarint), delta adds them up.</summary>
    local procedure DecodeVarint(D: Integer; K: Integer)
    var
        B: Byte;
        I: Integer;
        Last: Integer;
        Neg: Boolean;
        Delta: Boolean;
        Value: BigInteger;
        Mul: BigInteger;
        Prev: BigInteger;
    begin
        I := (D - 1) * 256;
        Last := I + K;
        Delta := SlotCodec[D] = 3;
        Prev := SlotPrevBig[D];
        while I < Last do begin
            I += 1;
            SlotIn[D].Read(B);
            Neg := B mod 2 = 1;
            Value := (B mod 128) div 2;
            if B >= 128 then begin
                Mul := 64;
                repeat
                    SlotIn[D].Read(B);
                    Value += (B mod 128) * Mul;
                    if B >= 128 then
                        Mul *= 128;
                until B < 128;
            end;
            if Neg then
                Value := -Value - 1;
            if Delta then begin
                Prev += Value;
                BatBig[I] := Prev;
            end else
                BatBig[I] := Value;
        end;
        SlotPrevBig[D] := Prev;
    end;

    /// <summary>planes, datetime : day plane + ms plane.</summary>
    local procedure DecodePlanes(D: Integer; K: Integer)
    var
        I: Integer;
        Last: Integer;
        Days: Integer;
        Ms: Integer;
        Big: BigInteger;
    begin
        I := (D - 1) * 256;
        Last := I + K;
        while I < Last do begin
            I += 1;
            SlotIn[D].Read(Days);
            SlotAux[D].Read(Ms);
            Big := Days;
            BatBig[I] := Big * 86400000 + Ms;
        end;
    end;

    /// <summary>front (CARC.md §4) : count of UTF-8 bytes shared with the previous value, then the rest (TOO CARC Codec.ReadFront inlined).</summary>
    local procedure DecodeFront(D: Integer; K: Integer)
    var
        B: Byte;
        I: Integer;
        Last: Integer;
        Bytes: Integer;
        Mul: Integer;
        Chars: Integer;
        Done: Integer;
        Len: Integer;
        C: Integer;
        Asc: Integer;
        AllAscii: Boolean;
        Prev: Text;
        Suffix: Text;
        NotOnBoundaryErr: Label 'CARC front coding : %1 shared bytes do not end on a character boundary of "%2".', Comment = 'Codage front CARC : %1 octets partagés ne tombent pas sur une limite de caractère de "%2".';
    begin
        I := (D - 1) * 256;
        Last := I + K;
        Prev := SlotPrevText[D];
        Asc := SlotPrevAscii[D];
        while I < Last do begin
            I += 1;
            SlotIn[D].Read(B);
            Bytes := B mod 128;
            if B >= 128 then begin
                Mul := 128;
                repeat
                    SlotIn[D].Read(B);
                    Bytes += (B mod 128) * Mul;
                    if B >= 128 then
                        Mul *= 128;
                until B < 128;
            end;
            // shared bytes to shared characters (UTF-16 units) of the previous value. Asc = leading characters of Prev
            // known to be ASCII (1 byte each) : within them the count is the same, no scan. Sorted keys share a stable
            // prefix : the scan only runs over the few characters past it.
            Len := StrLen(Prev);
            if Bytes <= Asc then
                Chars := Bytes
            else begin
                Chars := Asc;
                Done := Asc;
                AllAscii := true;
                while (Done < Bytes) and (Chars < Len) do begin
                    Chars += 1;
                    C := Prev[Chars];
                    if C < 128 then begin
                        Done += 1;
                        if AllAscii then
                            Asc := Chars;
                    end else begin
                        AllAscii := false;
                        if (C < 2048) or ((C >= 55296) and (C <= 57343)) then
                            Done += 2 // 2 bytes, or half of a 4-byte surrogate pair
                        else
                            Done += 3;
                    end;
                end;
                if Done <> Bytes then
                    Error(NotOnBoundaryErr, Bytes, Prev);
            end;
            SlotIn[D].Read(Suffix);
            case Chars of
                0:
                    Prev := Suffix;
                Len:
                    Prev += Suffix;
                else
                    Prev := CopyStr(Prev, 1, Chars) + Suffix;
            end;
            // the new value keeps the first Chars characters of the previous one : nothing is known past them
            if Chars < Asc then
                Asc := Chars;
            BatText[I] := Prev;
        end;
        SlotPrevText[D] := Prev;
        SlotPrevAscii[D] := Asc;
    end;

    /// <summary>dict : one code byte per value, 0 = empty, 255 = escape (next value of the escape stream), else an entry of the chunk.</summary>
    local procedure DecodeDict(D: Integer; K: Integer)
    var
        B: Byte;
        I: Integer;
        Last: Integer;
        DBase: Integer;
        Code: Integer;
    begin
        I := (D - 1) * 256;
        Last := I + K;
        DBase := SlotBase[D];
        if SlotKind[D] = 9 then
            while I < Last do begin
                I += 1;
                SlotIn[D].Read(B);
                if B = 0 then
                    BatText[I] := ''
                else
                    if B < 255 then
                        BatText[I] := ChunkTexts.Get(DBase + B)
                    else
                        SlotAux[D].Read(BatText[I]);
            end
        else
            while I < Last do begin
                I += 1;
                SlotIn[D].Read(B);
                if B = 0 then
                    BatBig[I] := 0
                else
                    if B < 255 then
                        BatBig[I] := ChunkInts.Get(DBase + B)
                    else begin
                        SlotAux[D].Read(Code);
                        BatBig[I] := Code;
                    end;
            end;
    end;

    /// <summary>global : code into the archive dictionary (1 byte, 255 = escape ; or the chunk's pre-decoded codes, negative = escape), 0 = empty.</summary>
    local procedure DecodeGlobal(D: Integer; K: Integer)
    var
        B: Byte;
        I: Integer;
        Last: Integer;
        DBase: Integer;
        DCount: Integer;
        Code: Integer;
        Pos: Integer;
        IsText: Boolean;
        Wide: Boolean;
        DictCodeErr: Label 'Archive dictionary code %1 above its %2 entries (field %3).', Comment = 'Code de dictionnaire d''archive %1 supérieur à ses %2 entrées (champ %3).';
    begin
        I := (D - 1) * 256;
        Last := I + K;
        DBase := SlotBase[D];
        DCount := SlotDictCount[D];
        IsText := SlotKind[D] = 9;
        Wide := SlotGlobalSize[D] = 4;
        Pos := SlotCodeBase[D] + SlotCodePos[D];
        while I < Last do begin
            I += 1;
            if Wide then begin
                Pos += 1;
                Code := ChunkCodes.Get(Pos);
            end else begin
                SlotIn[D].Read(B);
                Code := B;
                if Code = 255 then
                    Code := -1;
            end;
            if Code > 0 then begin
                if Code > DCount then
                    Error(DictCodeErr, Code, DCount, SlotField[D]);
                if IsText then
                    BatText[I] := DictFlat.Get(DBase + Code)
                else
                    BatBig[I] := IntDictFlat.Get(DBase + Code);
            end else
                if Code = 0 then begin
                    if IsText then
                        BatText[I] := ''
                    else
                        BatBig[I] := 0;
                end else
                    if IsText then
                        SlotAux[D].Read(BatText[I])
                    else begin
                        SlotAux[D].Read(Code);
                        BatBig[I] := Code;
                    end;
        end;
        if Wide then
            SlotCodePos[D] += K;
    end;

    /// <summary>tabledict (CARC.md §6.8) : varint code into the entries of the field's chain state, 0 = empty.</summary>
    local procedure DecodeTableDict(D: Integer; K: Integer)
    var
        Entries: List of [Text];
        B: Byte;
        I: Integer;
        Last: Integer;
        Code: Integer;
        Mul: Integer;
    begin
        I := (D - 1) * 256;
        Last := I + K;
        Entries := TableDictEntries.Get(SlotBase[D]);
        while I < Last do begin
            I += 1;
            SlotIn[D].Read(B);
            Code := B mod 128;
            if B >= 128 then begin
                Mul := 128;
                repeat
                    SlotIn[D].Read(B);
                    Code += (B mod 128) * Mul;
                    if B >= 128 then
                        Mul *= 128;
                until B < 128;
            end;
            if Code = 0 then
                BatText[I] := ''
            else
                BatText[I] := Entries.Get(Code);
        end;
    end;
    #endregion

    #region Table dictionaries
    /// <summary>
    /// tabledict (CARC.md §6.8) : applies the chunk header to the state of the field's chain and returns the state index.
    /// The AL export resets every chunk ; an archive carrying a chain over is replayed from the chain start when this
    /// thread did not decode the previous chunk itself (chunks of a table are spread over the import threads).
    /// </summary>
    local procedure TableDictState(var ArchiveFile: Record "TOO Pipou Archive Files"; FieldNo: Integer; var InS: InStream) StateIdx: Integer
    var
        H: BigInteger;
        StateKey: Text;
        OutOfStepErr: Label 'Chunk "%1", field %2 : table dictionary out of step (%3 entries held, the chunk expects %4).', Comment = 'Bloc "%1", champ %2 : dictionnaire de table désynchronisé (%3 entrées, le bloc en attend %4).';
    begin
        StateKey := Format(ArchiveFile."Table ID") + '|' + Format(FieldNo);
        if not TableDictIdx.Get(StateKey, StateIdx) then begin
            TableDictEntries.Add(NewTextList());
            StateIdx := TableDictEntries.Count();
            TableDictIdx.Set(StateKey, StateIdx);
            TableDictLastChunk.Add(0);
        end;
        H := Codec.ReadUVarint(InS);
        // Reset bit, or a writer holding no entry (a new chain) : the state starts empty
        if (H mod 2 = 1) or (H div 2 = 0) then
            TableDictEntries.Set(StateIdx, NewTextList())
        else
            if TableDictLastChunk.Get(StateIdx) <> ArchiveFile."Chunk No." - 1 then
                ReplayChain(ArchiveFile, FieldNo, StateIdx);
        if H div 2 <> TableDictEntries.Get(StateIdx).Count() then
            Error(OutOfStepErr, ArchiveFile."File Name", FieldNo, TableDictEntries.Get(StateIdx).Count(), H div 2);
        ReadTableDictEntries(InS, TableDictEntries.Get(StateIdx));
        TableDictLastChunk.Set(StateIdx, ArchiveFile."Chunk No.");
    end;

    local procedure ReadTableDictEntries(var InS: InStream; Entries: List of [Text])
    var
        E: Integer;
        I: Integer;
    begin
        // Raw stream : varints >= 128 around the entries, the UTF-8 is decoded by the codec
        E := Codec.ReadUVarint(InS);
        for I := 1 to E do
            Entries.Add(Codec.ReadUtf8Z(InS));
    end;

    /// <summary>Rebuilds a chain state from the chain's first chunk up to the one before the current (headers only).</summary>
    local procedure ReplayChain(var ArchiveFile: Record "TOO Pipou Archive Files"; FieldNo: Integer; StateIdx: Integer)
    var
        Chain: Record "TOO Pipou Archive Files";
        Prev: Record "TOO Pipou Archive Files";
        ReplayStore: Codeunit "TOO CARC colstore Mgt.";
        ColBlob: Codeunit "Temp Blob";
        InS: InStream;
        Skip: Byte;
        ChainStart: Integer;
        ChunkNo: Integer;
        Col: Integer;
        H: BigInteger;
        R: Integer;
    begin
        TableDictEntries.Set(StateIdx, NewTextList());
        // Chain start : walk back while the previous chunk holds the same single company
        ChainStart := ArchiveFile."Chunk No.";
        Chain := ArchiveFile;
        while FindChunk(Chain, ChainStart - 1, Prev) and ContinuesChunk(Prev, Chain) do begin
            ChainStart -= 1;
            Chain := Prev;
        end;
        for ChunkNo := ChainStart to ArchiveFile."Chunk No." - 1 do
            if FindChunk(ArchiveFile, ChunkNo, Chain) then begin
                Clear(ReplayStore);
                ReplayStore.OpenColStore(Chain);
                Col := ReplayStore.ColumnIndexOf(FieldNo);
                if Col <> 0 then begin
                    ReplayStore.GetColumnBlob(Col, ColBlob);
                    ColBlob.CreateInStream(InS); // raw, as the slot streams
                    if ReplayStore.ColumnSameAs(Col) <> 0 then
                        for R := 1 to ReplayStore.RowCount() do
                            InS.Read(Skip);
                    H := Codec.ReadUVarint(InS);
                    if H mod 2 = 1 then
                        TableDictEntries.Set(StateIdx, NewTextList());
                    ReadTableDictEntries(InS, TableDictEntries.Get(StateIdx));
                end;
            end;
    end;

    local procedure FindChunk(var Any: Record "TOO Pipou Archive Files"; ChunkNo: Integer; var Found: Record "TOO Pipou Archive Files"): Boolean
    begin
        if ChunkNo < 1 then
            exit(false);
        Found.Reset();
        Found.SetRange("Archive Name", Any."Archive Name");
        Found.SetRange("Archive ID", Any."Archive ID");
        Found.SetRange("Table ID", Any."Table ID");
        Found.SetRange("Chunk No.", ChunkNo);
        exit(Found.FindFirst());
    end;

    /// <summary>CARC.md §3.4 : both chunks hold one and the same company.</summary>
    local procedure ContinuesChunk(var Prev: Record "TOO Pipou Archive Files"; var Cur: Record "TOO Pipou Archive Files"): Boolean
    begin
        if (Prev."Entity Runs".Contains(';')) or (Cur."Entity Runs".Contains(';')) then
            exit(false);
        exit(Prev."Entity Runs".Split(':').Get(1) = Cur."Entity Runs".Split(':').Get(1));
    end;

    local procedure NewTextList(): List of [Text]
    begin
    end;
    #endregion

    #region Misc
    local procedure UpdateImportProgress(var RecorsNbUnChecked: Integer; var FileRecordPosition: Integer; var Table: Record "TOO Pipou Archive Tables"; var ArchiveFile: Record "TOO Pipou Archive Files"; var Thread: Record "TOO Pipou Thread")
    begin
        FileRecordPosition += RecorsNbUnChecked;
        TotalProceedRec += RecorsNbUnChecked;
        RecorsNbUnChecked := 0;
        if CurrentDateTime - LastThreadUpdateDT > 1000 then begin
            UpdateThreadProgress(Thread, Table."Table Name", ArchiveFile."File Name", Round(FileRecordPosition / ArchiveFile."Number Of Recs" * 100, 1, '<'), TotalProceedRec);
            LastThreadUpdateDT := CurrentDateTime;
        end;
    end;

    local procedure UpdateThreadProgress(var Thread: Record "TOO Pipou Thread"; CurrTableName: Text; CurrFileName: Text[150]; CurrFileProgg: Integer; ProceedRecs: Integer)
    begin
        Thread.Status := Thread.Status::"Importing Data";
        Thread."Current Table" := CopyStr(CurrTableName, 1, MaxStrLen(Thread."Current Table"));
        Thread."Current File" := CurrFileName;
        Thread."Current File Progress %" := CurrFileProgg;
        Thread."Total Rec. Proceed" := ProceedRecs;
        Thread."Weight Proceed" := TotalProceedWeight;
        Thread."Cost Proceed" := TotalProceedCost;
        Thread.Modify();
        Commit();
    end;
    #endregion

    [TryFunction()]
    procedure TryClearTableContent(var RecReftoClear: RecordRef)
    begin
        RecReftoClear.DeleteAll();
    end;

    [TryFunction()]
    procedure TryInsertRecRef(var RecRef: RecordRef)
    begin
        RecRef.Insert(false);
    end;

    #region Users and rights
    /// <summary>
    /// Users and their rights are shared by every company and never emptied : each row is merged into the existing ones.
    /// User, User Personalization, Tenant Permission : the archive wins (existing row overwritten). User Property (password
    /// hashes), Access Control, Tenant Permission Set : existing row kept, missing one added. The user running the import
    /// is never touched. A user already known here under another security ID (same User Name) keeps its ID : the rows of
    /// the tables keyed by user are moved to it. Company of the rights : exported company renamed to the destination one.
    /// </summary>
    local procedure WriteUserRow(var RecRef: RecordRef; var ArchiveFile: Record "TOO Pipou Archive Files")
    var
        AccessControl: Record "Access Control";
        User: Record User;
        UserPers: Record "User Personalization";
#if ONPREM
        UserProperty: Record "User Property";
#endif
        SidRef: FieldRef;
        Overwrite: Boolean;
        Replace: Boolean;
        SkipCurrentUser: Boolean;
        Sid: Guid;
        UserName: Text;
    begin
        case RecRef.Number of
            Database::User:
                begin
                    SidRef := RecRef.Field(User.FieldNo("User Security ID"));
                    Sid := SidRef.Value;
                    UserName := RecRef.Field(User.FieldNo("User Name")).Value;
                    User.SetLoadFields("User Security ID");
                    User.SetRange("User Name", UserName);
                    if User.FindFirst() then
                        if User."User Security ID" <> Sid then begin
                            UserSidMap.Set(Sid, User."User Security ID");
                            SidRef.Value := User."User Security ID";
                        end;
                    Overwrite := true;
                    SkipCurrentUser := true;
                end;
#if ONPREM
            Database::"User Property":
                begin
                    SidRef := RecRef.Field(UserProperty.FieldNo("User Security ID"));
                    MapUserSid(SidRef);
                    SkipCurrentUser := true;
                end;
#endif
            Database::"User Personalization":
                begin
                    SidRef := RecRef.Field(UserPers.FieldNo("User SID"));
                    MapUserSid(SidRef);
                    RenameUserCompany(RecRef, UserPers.FieldNo(Company));
                    Overwrite := true;
                    SkipCurrentUser := true;
                end;
            Database::"Access Control":
                begin
                    SidRef := RecRef.Field(AccessControl.FieldNo("User Security ID"));
                    MapUserSid(SidRef);
                    RenameUserCompany(RecRef, AccessControl.FieldNo("Company Name"));
                end;
            Database::"Tenant Permission":
                begin
                    Overwrite := true;
                    Replace := true; // security filter (TableFilter) : not copied field by field
                end;
        end;
        if SkipCurrentUser then begin
            Sid := SidRef.Value;
            if Sid = UserSecurityId() then
                exit;
        end;

        if UserExistingNo <> RecRef.Number then begin
            if UserExistingNo <> 0 then
                UserExistingRef.Close();
            UserExistingRef.Open(RecRef.Number);
            UserExistingNo := RecRef.Number;
        end;
        UserExistingRef.SetPosition(RecRef.GetPosition(false));
        if not UserExistingRef.Find('=') then begin
            if not TryInsertRecRef(RecRef) then
                PipouMgt.LogInsertRecErrorMessage(ArchiveFile, RecRef.RecordId, GetLastErrorText());
            exit;
        end;
        if Overwrite then
            if not TryOverwriteRecRef(RecRef, UserExistingRef, Replace) then
                PipouMgt.LogInsertRecErrorMessage(ArchiveFile, RecRef.RecordId, GetLastErrorText());
    end;

    local procedure MapUserSid(var SidRef: FieldRef)
    var
        Sid: Guid;
        NewSid: Guid;
    begin
        if UserSidMap.Count() = 0 then
            exit;
        Sid := SidRef.Value;
        if UserSidMap.Get(Sid, NewSid) then
            SidRef.Value := NewSid;
    end;

    local procedure RenameUserCompany(var RecRef: RecordRef; CompanyFieldNo: Integer)
    var
        CompanyRef: FieldRef;
        CompanyTxt: Text;
    begin
        if (UserSrcCompany = '') or (UserSrcCompany = UserDestCompany) then
            exit;
        CompanyRef := RecRef.Field(CompanyFieldNo);
        CompanyTxt := CompanyRef.Value;
        if CompanyTxt = UserSrcCompany then
            CompanyRef.Value := UserDestCompany;
    end;

    /// <param name="Replace">Existing row deleted and the archive one inserted, instead of the matched fields copied over it.</param>
    [TryFunction()]
    local procedure TryOverwriteRecRef(var RecRef: RecordRef; var Existing: RecordRef; Replace: Boolean)
    var
        M: Integer;
    begin
        if Replace then begin
            Existing.Delete(false);
            RecRef.Insert(false);
            exit;
        end;
        // Fields absent from the archive keep their current value
        for M := 1 to MatchedCount do
            Existing.Field(MFieldRef[M].Number).Value := MFieldRef[M].Value;
        Existing.Modify(false);
    end;
    #endregion

    var
        ArchiveDict: Record "TOO Pipou Archive Dict.";
        ThreadsMgt: Codeunit "TOO Pipou Threads Mgt.";
        PipouMgt: Codeunit "TOO Pipou Mgt.";
        ColStoreMgt: Codeunit "TOO CARC colstore Mgt.";
        BlobMgt: Codeunit "TOO CARC Blob Mgt.";
        Codec: Codeunit "TOO CARC Codec";
        SlotBlob: array[500] of Codeunit "Temp Blob";      // column bytes as extracted
        SlotOwnBlob: array[500] of Codeunit "Temp Blob";   // sameAs : the own values after the flag bytes
        SlotMainBlob: array[500] of Codeunit "Temp Blob";  // codes / first plane, split out of a multi region column
        SlotAuxBlob: array[500] of Codeunit "Temp Blob";   // escapes / second plane
        SlotFlagBlob: array[500] of Codeunit "Temp Blob";  // sameAs flags
        EvalDateFormula: DateFormula;
        UserExistingRef: RecordRef;
        MFieldRef: array[500] of FieldRef;
        // Users and rights merge (WriteUserRow) : archive user security ID -> the one of the same user in this database
        UserSidMap: Dictionary of [Guid, Guid];
        UserExistingNo: Integer;
        UserSrcCompany: Text;
        UserDestCompany: Text;
        TotalProceedRec: Integer;
        // Progress in field values (records x fields), see ImportFiles
        TotalProceedWeight: BigInteger;
        ChunkWeightDone: BigInteger;
        RowWeight: Integer;
        TotalProceedCost: BigInteger;
        ChunkCostDone: BigInteger;
        RowCost: Integer;
        RowFixedCost: Integer;
        KeyWeightCache: Dictionary of [Integer, Integer];
        LastThreadUpdateDT: DateTime;
        // Matched fields of the chunk : destination field, its archive field and decoder slot
        MatchedCount: Integer;
        MType: array[500] of FieldType;
        MSrcField: array[500] of Integer;
        MLen: array[500] of Integer;
        MSlot: array[500] of Integer;
        // Decoder slots of the chunk (CARC columns being decoded), creation order = decode order
        ChunkRows: Integer;
        SlotCount: Integer;
        SlotField: array[500] of Integer;
        SlotKind: array[500] of Integer;
        SlotCodec: array[500] of Integer;
        SlotSame: array[500] of Integer;
        SlotDiff: array[500] of Integer;
        SlotMatched: array[500] of Integer;
        SlotBase: array[500] of Integer;       // offset of the slot's entries in ChunkTexts / ChunkInts / DictFlat / IntDictFlat, or its tabledict state
        SlotDictCount: array[500] of Integer;
        SlotGlobalSize: array[500] of Integer;
        SlotCodeBase: array[500] of Integer;   // global size 4 : offset of the slot's codes in ChunkCodes
        SlotCodePos: array[500] of Integer;
        SlotPrevBig: array[500] of BigInteger;
        SlotPrevText: array[500] of Text;
        SlotPrevAscii: array[500] of Integer;  // front : leading characters of SlotPrevText known to be ASCII
        SlotIn: array[500] of InStream;        // main stream of the slot
        SlotAux: array[500] of InStream;       // escapes, or the ms plane of a datetime
        SlotFlags: array[500] of InStream;     // sameAs flags
        SlotStore: array[500] of Integer;      // batch array of the slot's kind : 1 BatBig, 2 BatDec, 3 BatText, 4 BatGuid, 0 none (blob, ref)
        // Decoded values of the current batch (<= 256 rows) : slot D, row R of the batch at (D - 1) x 256 + R
        BatBig: array[128000] of BigInteger;   // bool, i32, i64, date p, time p, datetime v
        BatDec: array[128000] of Decimal;
        BatText: array[128000] of Text;
        BatGuid: array[128000] of Guid;
        BatFlag: array[256] of Integer;        // sameAs flags of the slot being decoded
        MAct: array[500] of Integer;           // matched field : action of InsertBatch
        MBase: array[500] of Integer;          // matched field : offset of its slot in the batch arrays
        P10: array[29] of Decimal;             // P10[S + 1] = 10^S, exact (Power goes through floating point)
        P10Ready: Boolean;
        ChunkTexts: List of [Text];            // dict codec entries of the chunk
        ChunkInts: List of [Integer];
        ChunkCodes: List of [Integer];         // global size 4 codes of the chunk
        // Archive dictionaries loaded by this thread : one flat list each, looked up by base offset + code
        DictFlat: List of [Text];
        DictBaseByName: Dictionary of [Text, Integer];
        IntDictFlat: List of [Integer];
        IntDictBaseByName: Dictionary of [Text, Integer];
        // tabledict chain states of this thread, by "table|field"
        TableDictIdx: Dictionary of [Text, Integer];
        TableDictEntries: List of [List of [Text]];
        TableDictLastChunk: List of [Integer];
        EvalInt: Integer;
        EvalDec: Decimal;
        EvalOption: Option;
        EvalDuration: Duration;
        EvalDate: Date;
        EvalTime: Time;
        EvalDateTime: DateTime;
        ImportBaseDT: DateTime; // datetime v base (CARC.md §5), set once per thread
}
