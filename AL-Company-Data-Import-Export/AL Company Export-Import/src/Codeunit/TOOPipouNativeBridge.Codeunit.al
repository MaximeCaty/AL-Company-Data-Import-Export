#if ONPREM
codeunit 51050 "TOO Pipou Native Bridge"
{
    // On-prem native CARC import (Pipou.Native in BCBulkInsertHelper.dll). AL stays the metadata authority : it builds a
    // plan JSON (tables, SQL names, field mapping, entity, options) and hands the archive over as a CARC file, the engine
    // bulk loads the chunks on its own worker threads, AL polls its status every 500 ms and writes the result back into
    // the archive records. Archives are written by the AL engine only.

    #region Import
    procedure RunImport(var Archive: Record "TOO Pipou Archive"; Foreground: Boolean)
    var
        OtherArchive: Record "TOO Pipou Archive";
        MetaMgt: Codeunit "TOO Pipou Archive Meta Mgt.";
        TarBlob: Codeunit "Temp Blob";
        ArchEntity: Record "TOO Pipou Archive Entity";
        Engine: DotNet TOOPipouNativeEngine;
        DotNetStream: DotNet Stream;
        Result: JsonObject;
        InStr: InStream;
        HasErrors: Boolean;
        JobId: Text;
        PlanTxt: Text;
        State: Text;
    begin
        ThreadHelper.CheckThreadsRunning();
        Archive.TestField("Archive ID");
        Archive.TestField("Import Destination Company");
        if Archive."Process Status" = Archive."Process Status"::"⌛ Importing" then
            Archive.TestField("Process Status", Archive."Process Status"::" ");
        CheckThreadCount(Archive);

        OtherArchive.SetFilter("Archive ID", '<>%1', Archive."Archive ID");
        OtherArchive.ModifyAll("Process Status", OtherArchive."Process Status"::" ");

        PlanTxt := BuildImportPlan(Archive);
        Archive."Process Status" := Archive."Process Status"::"⌛ Importing";
        Archive."Process Started At" := CurrentDateTime();
        Archive.Modify();
        Commit();

        // The engine reads a CARC file (cpio container) : packed again from the archive records (chunks stay compressed)
        MetaMgt.CreateArchiveFile(Archive, TarBlob);
        TarBlob.CreateInStream(InStr);
        DotNetStream := InStr;
        JobId := Engine.StartImport(PlanTxt, DotNetStream); // copies the archive to a temp file before returning
        Clear(TarBlob);
        SetJobId(Archive, JobId);
        State := WaitForJob(Archive, JobId, Foreground and GuiAllowed());
        Result.ReadFrom(Engine.GetResult(JobId));
        HasErrors := ApplyImportResult(Archive, Result);

        Archive.Get(Archive."Archive Name", Archive."Archive ID");
        case true of
            State = 'failed':
                Archive."Process Status" := Archive."Process Status"::" ";
            HasErrors or (State <> 'done'):
                Archive."Process Status" := Archive."Process Status"::"✅ Partially Imported";
            else
                Archive."Process Status" := Archive."Process Status"::"✅ Imported";
        end;
        Archive."Import Duration" := CurrentDateTime() - Archive."Process Started At";
        Archive."Native Job ID" := '';
        Archive.Modify();
        if State <> 'failed' then
            ArchEntity.MarkImported(Archive);
        DeleteThreads();
        SelectLatestVersion(); // the bulk load bypassed the NST data cache
        Commit();
        if State = 'failed' then
            Error(ImportFailedErr, GetText(Result, 'message'));
    end;

    /// <summary>
    /// True when the native engine has tables to load : system tables (tenant media) and tables with a TableFilter
    /// field are left to the AL import.
    /// </summary>
    procedure HasNativeTables(var Archive: Record "TOO Pipou Archive"): Boolean
    var
        ArchiveTables: Record "TOO Pipou Archive Tables";
    begin
        ArchiveTables.SetRange("Archive ID", Archive."Archive ID");
        ArchiveTables.SetRange("Select For Import", true);
        ArchiveTables.SetFilter("Matched Table ID", '<>0&<%1', 2000000000);
        ArchiveTables.SetFilter("Match Status", '<>%1', ArchiveTables."Match Status"::Missing);
        ArchiveTables.SetLoadFields("Matched Table ID");
        if ArchiveTables.FindSet() then
            repeat
                if not HasTableFilterField(ArchiveTables."Matched Table ID") then
                    exit(true);
            until ArchiveTables.Next() = 0;
        exit(false);
    end;

    procedure BuildImportPlan(var Archive: Record "TOO Pipou Archive") PlanTxt: Text
    var
        ArchiveFields: Record "TOO Pipou Archive Fields";
        ArchiveTables: Record "TOO Pipou Archive Tables";
        DestField: Record Field;
        SqlHelper: Codeunit "TOO SQL Helper";
        AuditMapped: array[4] of Boolean;
        InExt: Boolean;
        I: Integer;
        Columns: JsonArray;
        Files: JsonArray;
        Tables: JsonArray;
        ColumnObj: JsonObject;
        Options: JsonObject;
        Plan: JsonObject;
        TableObj: JsonObject;
        Tools: JsonObject;
        BaseName: Text;
        ExtName: Text;
    begin
        Options.Add('threads', Archive."Number of Threads");
        Options.Add('deleteData', Archive.DeleteData);
        Options.Add('idxDisableMinRecords', Archive."Idx Disable Min. Records");
        Tools.Add('bscPath', AdvComp.FindExe('bsc.exe')); // bsc chunks are decompressed by the same exe
        Tools.Add('tempDir', '');
        Options.Add('tools', Tools);
        Plan.Add('connectionString', SqlHelper.GetSqlConnectionString(true));
        Plan.Add('options', Options);
        Plan.Add('entity', Archive."Import Entity ID");

        ArchiveTables.SetRange("Archive ID", Archive."Archive ID");
        ArchiveTables.SetRange("Select For Import", true);
        // System tables (tenant media) : no app SQL naming, loaded by the AL import after the native run
        ArchiveTables.SetFilter("Matched Table ID", '<>0&<%1', 2000000000);
        ArchiveTables.SetFilter("Match Status", '<>%1', ArchiveTables."Match Status"::Missing);
        if ArchiveTables.FindSet() then
            repeat
                Clear(Files);
                // A table already fully imported is left alone ; otherwise all its chunks are re-imported after the truncate.
                // TableFilter : the archive holds its text form, BC's stored binary form is unknown to the engine, so the
                // table stays pending for the AL import (Evaluate).
                if not IsSelfTable(ArchiveTables."Matched Table ID") and not HasTableFilterField(ArchiveTables."Matched Table ID") and
                   ChunkFiles(Archive, ArchiveTables, Files)
                then begin
                    ResolveTable(ArchiveTables."Matched Table ID", Archive."Import Destination Company", BaseName, ExtName);
                    Clear(Columns);
                    Clear(AuditMapped);
                    ArchiveFields.SetRange("Archive ID", Archive."Archive ID");
                    ArchiveFields.SetRange("Table ID", ArchiveTables."Table ID");
                    ArchiveFields.SetFilter("Matched Field ID", '<>0');
                    if ArchiveFields.FindSet() then
                        repeat
                            if DestField.Get(ArchiveTables."Matched Table ID", ArchiveFields."Matched Field ID") then
                                if (DestField.Class = DestField.Class::Normal) and (DestField.ObsoleteState <> DestField.ObsoleteState::Removed) then begin
                                    Clear(ColumnObj);
                                    ColumnObj.Add('sqlColumn', ColumnName(DestField."No.", DestField.FieldName, InExt));
                                    ColumnObj.Add('inExt', InExt);
                                    ColumnObj.Add('srcFieldNo', ArchiveFields."Field ID");
                                    if DestField.Type = DestField.Type::DateFormula then
                                        ColumnObj.Add('dateFormula', true); // native converts Format(DF, 0, 9) to BC's stored form
                                    if DestField.Type = DestField.Type::Blob then
                                        ColumnObj.Add('bcCompressed', IsBlobCompressed(ArchiveTables."Matched Table ID", DestField."No."));
                                    Columns.Add(ColumnObj);
                                    if (DestField."No." > 2000000000) and (DestField."No." <= 2000000004) then
                                        AuditMapped[DestField."No." - 2000000000] := true;
                                end;
                        until ArchiveFields.Next() = 0;
                    // Audit columns absent from the archive : stamped like a normal insert would
                    for I := 1 to 4 do
                        if not AuditMapped[I] then begin
                            Clear(ColumnObj);
                            ColumnObj.Add('sqlColumn', ColumnName(2000000000 + I, '', InExt));
                            if I in [1, 3] then
                                ColumnObj.Add('fill', 'now')
                            else begin
                                ColumnObj.Add('fill', 'user');
                                ColumnObj.Add('fillValue', Format(UserSecurityId(), 0, 4));
                            end;
                            Columns.Add(ColumnObj);
                        end;

                    Clear(TableObj);
                    TableObj.Add('srcId', ArchiveTables."Table ID");
                    TableObj.Add('srcName', ArchiveTables."Table Name");
                    TableObj.Add('sqlTable', BaseName);
                    TableObj.Add('sqlExtTable', ExtName);
                    TableObj.Add('expectedRows', ArchiveTables."No. of Records");
                    TableObj.Add('files', Files);
                    TableObj.Add('columns', Columns);
                    Tables.Add(TableObj);
                end;
            until ArchiveTables.Next() = 0;
        if Tables.Count() = 0 then
            Error(NothingToImportErr);
        Plan.Add('tables', Tables);
        Plan.WriteTo(PlanTxt);
    end;

    /// <summary>AL source of the first object matching the filters of AppObj, '' when none.</summary>
    local procedure GetUserALCode(var AppObj: Record "Application Object Metadata") Result: Text
    var
        InStr: InStream;
    begin
        if not AppObj.FindFirst() then
            exit('');
        AppObj.CalcFields("User AL Code");
        AppObj."User AL Code".CreateInStream(InStr, TextEncoding::UTF8);
        InStr.Read(Result);
    end;

    local procedure IsBlobCompressed(TableID: Integer; FieldID: Integer): Boolean
    var
        AppObj: Record "Application Object Metadata";
        FieldIndexOf: Integer;
        FieldIndexOfClose: Integer;
        NotCompressedIndexOf: Integer;
        Whitespace: Text[3];
    begin
        // Extract table AL source code (cached per table : called once per BLOB field)
        if TableID <> LastTableIDSourceCode then begin
            AppObj.SetRange("Object Type", AppObj."Object Type"::Table);
            AppObj.SetRange("Object ID", TableID);
            Whitespace[1] := 9;
            Whitespace[2] := 10;
            Whitespace[3] := 13;
            TableSourceCodeCompactLower := DelChr(GetUserALCode(AppObj), '=', ' ' + Whitespace).ToLower();
            LastTableIDSourceCode := TableID;
        end;
        // Find field : ';' so field(1 does not match field(10 ; format 9 so 1000 is not 1'000
        FieldIndexOf := TableSourceCodeCompactLower.IndexOf('field(' + Format(FieldID, 0, 9) + ';');
        if FieldIndexOf = 0 then
            exit(true); // no source stored, or field from a table extension : BC default (Compressed = true)
        FieldIndexOfClose := TableSourceCodeCompactLower.IndexOf('}', FieldIndexOf);
        // Find compressed property
        NotCompressedIndexOf := TableSourceCodeCompactLower.IndexOf('compressed=false', FieldIndexOf);
        if (NotCompressedIndexOf > 0) and (NotCompressedIndexOf < FieldIndexOfClose) then
            exit(false);
        exit(true);
        /* EG blob field definition with compression disabled :
        field(30; "my blob"; Blob)
        {
            Caption = 'System Prompt';
            DataClassification = SystemMetadata;
            ToolTip = 'Specify the system prompt passed to the agent to influence his behavior.';
            Compressed = false;
        }
        */
    end;

    local procedure ChunkFiles(var Archive: Record "TOO Pipou Archive"; var ArchiveTable: Record "TOO Pipou Archive Tables"; var Files: JsonArray) Pending: Boolean
    var
        ArchiveFile: Record "TOO Pipou Archive Files";
        ImportData: Codeunit "TOO Pipou Import Data";
        Names: Dictionary of [Integer, Text];
        I: Integer;
        MaxChunk: Integer;
        Name: Text;
    begin
        // Chunk order, not entry name order : "18-10" sorts before "18-2". Only the chunks holding rows of the imported
        // company. With truncate, every chunk of a table that still has pending ones is sent again (the table is
        // emptied first) ; without it, only the pending chunks.
        ArchiveFile.SetLoadFields("Chunk No.", "File Name", Imported, "Entity Runs", "Number Of Recs");
        ArchiveFile.SetRange("Archive Name", Archive."Archive Name");
        ArchiveFile.SetRange("Archive ID", Archive."Archive ID");
        ArchiveFile.SetRange("Table ID", ArchiveTable."Table ID");
        if ArchiveFile.FindSet() then
            repeat
                if ImportData.EntityRowCount(ArchiveFile, ArchiveTable.DataPerCompany, Archive."Import Entity ID") > 0 then begin
                    if Archive.DeleteData or not ArchiveFile.Imported then
                        Names.Set(ArchiveFile."Chunk No.", ArchiveFile."File Name");
                    if ArchiveFile."Chunk No." > MaxChunk then
                        MaxChunk := ArchiveFile."Chunk No.";
                    if not ArchiveFile.Imported then
                        Pending := true;
                end;
            until ArchiveFile.Next() = 0;
        if Pending then
            for I := 1 to MaxChunk do
                if Names.Get(I, Name) then
                    Files.Add(Name);
    end;

    local procedure ApplyImportResult(var Archive: Record "TOO Pipou Archive"; Result: JsonObject) HasErrors: Boolean
    var
        ArchiveFile: Record "TOO Pipou Archive Files";
        ArchiveTable: Record "TOO Pipou Archive Tables";
        FileObj: JsonObject;
        TableObj: JsonObject;
        ListToken: JsonToken;
        Token: JsonToken;
        WarningToken: JsonToken;
        StillDisabled: Integer;
    begin
        if Result.Get('files', ListToken) then
            foreach Token in ListToken.AsArray() do begin
                FileObj := Token.AsObject();
                if ArchiveFile.Get(Archive."Archive Name", Archive."Archive ID", CopyStr(GetText(FileObj, 'file'), 1, MaxStrLen(ArchiveFile."File Name"))) then begin
                    ArchiveFile.Imported := GetText(FileObj, 'status') = 'imported';
                    ArchiveFile.Modify();
                    if GetText(FileObj, 'status') = 'error' then begin
                        HasErrors := true;
                        PipouMgt.LogCommitErrorMessage(ArchiveFile, GetText(FileObj, 'message'));
                    end;
                end;
            end;

        if Result.Get('tables', ListToken) then
            foreach Token in ListToken.AsArray() do begin
                TableObj := Token.AsObject();
                if ArchiveTable.Get(Archive."Archive ID", GetInt(TableObj, 'srcId')) then begin
                    ArchiveTable."PreImport Truncated" := GetBool(TableObj, 'truncated');
                    ArchiveTable."Indexes Disabled" := TableObj.Contains('indexesDisabled');
                    ArchiveTable."Disabled Indexes Count" := GetInt(TableObj, 'indexesDisabled');
                    ArchiveTable.Modify();

                    // Log rows are keyed on a file : the table's warnings go on a file-less row of that table
                    Clear(ArchiveFile);
                    ArchiveFile."Archive Name" := Archive."Archive Name";
                    ArchiveFile."Archive ID" := Archive."Archive ID";
                    ArchiveFile."Table ID" := ArchiveTable."Table ID";
                    ArchiveFile."Table Name" := CopyStr(ArchiveTable."Table Name", 1, MaxStrLen(ArchiveFile."Table Name"));
                    if TableObj.Get('warnings', WarningToken) then
                        foreach WarningToken in WarningToken.AsArray() do
                            PipouMgt.LogParsingFieldWarningMessage(ArchiveFile, EmptyRecID, WarningToken.AsValue().AsText());
                    StillDisabled := GetInt(TableObj, 'indexesStillDisabled');
                    if StillDisabled > 0 then
                        PipouMgt.LogParsingFieldWarningMessage(ArchiveFile, EmptyRecID, StrSubstNo(IndexesStillDisabledMsg, StillDisabled, ArchiveTable."Table Name"));
                end;
            end;
    end;
    #endregion

    #region Job polling
    local procedure WaitForJob(var Archive: Record "TOO Pipou Archive"; JobId: Text; ShowDialog: Boolean) State: Text
    var
        Engine: DotNet TOOPipouNativeEngine;
        Status: JsonObject;
        Win: Dialog;
        StartDT: DateTime;
        Progress: Decimal;
        ElapsedTime: Duration;
        RemDuration: Duration;
        I: Integer;
        RecordsTotal: BigInteger;
        BytesTotal: BigInteger;
        Done: BigInteger;
        Total: BigInteger;
        Thread: Record "TOO Pipou Thread";
    begin
        DeleteThreads();
        StartDT := CurrentDateTime();
        if ShowDialog then begin
            Win.Open(ProgressLbl);
            Win.Update(1, StrSubstNo(ImportingLbl, Archive."Import Destination Company"));
        end;
        repeat
            Sleep(500);
            Clear(Status);
            Status.ReadFrom(Engine.GetStatus(JobId));
            State := GetText(Status, 'state');
            MirrorWorkers(Archive, Status);
            if ShowDialog then begin
                ElapsedTime := Round(CurrentDateTime() - StartDT, 1000);
                Win.Update(2, ElapsedTime);
                RecordsTotal := GetBigInt(Status, 'recordsTotal');
                BytesTotal := GetBigInt(Status, 'bytesTotal');
                // Import : on the archive bytes of the committed chunks (row width varies a lot), export : on records
                if BytesTotal > 0 then begin
                    Done := GetBigInt(Status, 'bytesCompressed');
                    Total := BytesTotal;
                end else begin
                    Done := GetBigInt(Status, 'recordsDone');
                    Total := RecordsTotal;
                end;
                if Total > 0 then begin
                    Progress := Done / Total;
                    if Progress > 1 then
                        Progress := 1;
                    Win.Update(4, PipouMgt.ProgressBar(Progress));
                    if Progress >= 0.01 then begin
                        RemDuration := Round(ElapsedTime * (1 - Progress) / Progress + 5000, 10000, '>');
                        Win.Update(3, RemDuration);
                    end;
                end;
                Win.Update(5, Format(GetBigInt(Status, 'recordsDone')) + ' / ' + Format(RecordsTotal));
                if BytesTotal > 0 then
                    Win.Update(6, Format(Round(GetDec(Status, 'bytesCompressed') / 1024, 1)) + ' / ' + Format(Round(BytesTotal / 1024, 1)))
                else
                    Win.Update(6, Format(Round(GetDec(Status, 'bytesCompressed') / 1024, 1)));
                // Two lines per worker (status, then table / file), read from the mirrored thread rows
                for I := 1 to 6 do
                    if Thread.Get(I) then begin
                        Win.Update(5 + 2 * I, StrSubstNo(ThreadStatusLbl, I, Thread.Status));
                        if Thread."Current Table" = '' then
                            Win.Update(6 + 2 * I, '')
                        else
                            if Thread."Current File" = '' then
                                Win.Update(6 + 2 * I, StrSubstNo(ThreadTableLbl, Thread."Current Table", Thread."Current Table Progress %"))
                            else
                                Win.Update(6 + 2 * I, StrSubstNo(ThreadFileLbl, Thread."Current Table", Thread."Current File", Thread."Current Table Progress %"));
                    end else begin
                        Win.Update(5 + 2 * I, '');
                        Win.Update(6 + 2 * I, '');
                    end;
            end;
        until State <> 'running';
        if ShowDialog then
            Win.Close();
    end;

    local procedure MirrorWorkers(var Archive: Record "TOO Pipou Archive"; Status: JsonObject)
    var
        Thread: Record "TOO Pipou Thread";
        Worker: JsonObject;
        WorkersToken: JsonToken;
        WorkerToken: JsonToken;
    begin
        // Engine workers mirrored on "TOO Pipou Thread" rows : the Threads page and the dialog work unchanged
        if not Status.Get('workers', WorkersToken) then
            exit;
        foreach WorkerToken in WorkersToken.AsArray() do begin
            Worker := WorkerToken.AsObject();
            if not Thread.Get(GetInt(Worker, 'no')) then begin
                Thread.Init();
                Thread."Thread No." := GetInt(Worker, 'no');
                Thread."Archive ID" := Archive."Archive ID";
                Thread."Archive Name" := Archive."Archive Name";
                Thread."Session ID" := SessionId(); // the foreground session : alive for the whole job
                Thread.Insert();
            end;
            Thread.Status := GetInt(Worker, 'status');
            Thread."Current Table" := CopyStr(GetText(Worker, 'table'), 1, MaxStrLen(Thread."Current Table"));
            Thread."Current File" := CopyStr(GetText(Worker, 'file'), 1, MaxStrLen(Thread."Current File"));
            Thread."Current Table Progress %" := GetInt(Worker, 'pct');
            Thread."Current File Progress %" := GetInt(Worker, 'pct');
            Thread."Total Rec. Proceed" := GetInt(Worker, 'recordsDone');
            Thread.Modify();
        end;
        Commit();
    end;

    local procedure SetJobId(var Archive: Record "TOO Pipou Archive"; JobId: Text)
    begin
        Archive."Native Job ID" := CopyStr(JobId, 1, MaxStrLen(Archive."Native Job ID"));
        Archive.Modify();
        Commit();
    end;

    local procedure DeleteThreads()
    var
        Thread: Record "TOO Pipou Thread";
    begin
        Thread.DeleteAll();
    end;

    local procedure CheckThreadCount(var Archive: Record "TOO Pipou Archive")
    begin
        if (Archive."Number of Threads" < 1) or (Archive."Number of Threads" > 6) then
            Error(ThreadRangeErr);
    end;
    #endregion

    #region SQL naming
    // Same rules as "TOO Pipou Import Data".SQLOpen / SQLAddBulkColumn : base table "Company$Table$appid", companion
    // "$ext" table, and a field lives in "$ext" as "Name$appid" when its app differs from the table's app and is installed.
    local procedure ResolveTable(TableID: Integer; Company: Text; var BaseName: Text; var ExtName: Text)
    var
        AllObj: Record AllObj;
        Fields: Record Field;
        FieldApp: Record "Published Application";
        TableApp: Record "Published Application";
        TableMeta: Record "Table Metadata";
    begin
        TableMeta.Get(TableID);
        AllObj.Get(AllObj."Object Type"::Table, TableID);
        TableApp.Get(AllObj."App Runtime Package ID");
        // BC escapes the company name like the table name ("CRONUS International Ltd." -> "CRONUS International Ltd_")
        if TableMeta.DataPerCompany then
            BaseName := StrSubstNo('%1$%2$%3', EscapeName(Company), EscapeName(TableMeta.Name), AppIdText(TableApp.ID))
        else
            BaseName := StrSubstNo('%1$%2', EscapeName(TableMeta.Name), AppIdText(TableApp.ID));
        ExtName := BaseName + '$ext';

        // Metadata only (no read) : the full field names for ColumnName
        if TableRef.Number() <> 0 then
            TableRef.Close();
        TableRef.Open(TableID);

        Clear(ExtFieldAppId);
        Fields.SetLoadFields("No.", "App Runtime Package ID");
        Fields.SetRange(TableNo, TableID);
        Fields.SetRange(Class, Fields.Class::Normal);
        Fields.SetFilter("App Runtime Package ID", '<>%1', EmptyGuid);
        if Fields.FindSet() then
            repeat
                FieldApp.SetLoadFields(ID);
                FieldApp.SetFilter(ID, '<>%1', TableApp.ID);
                FieldApp.SetRange("Runtime Package ID", Fields."App Runtime Package ID");
                FieldApp.SetRange(Installed, true);
                if FieldApp.FindFirst() then
                    ExtFieldAppId.Set(Fields."No.", AppIdText(FieldApp.ID));
            until Fields.Next() = 0;
    end;

    /// <summary>SQL column of a field of the table last passed to ResolveTable.</summary>
    local procedure ColumnName(FieldNo: Integer; FieldName: Text; var InExt: Boolean): Text
    var
        AppId: Text;
    begin
        // The SQL column carries the full AL name : Field.FieldName (and the archive copy of it) is cut at 30 characters,
        // FieldRef.Name is not. Same source as the AL engine's SQLAddBulkColumn.
        if TableRef.FieldExist(FieldNo) then
            FieldName := TableRef.Field(FieldNo).Name;
        InExt := ExtFieldAppId.Get(FieldNo, AppId);
        if InExt then
            exit(EscapeName(FieldName) + '$' + AppId);
        case FieldNo of
            2000000000:
                exit('$systemId');
            2000000001:
                exit('$systemCreatedAt');
            2000000002:
                exit('$systemCreatedBy');
            2000000003:
                exit('$systemModifiedAt');
            2000000004:
                exit('$systemModifiedBy');
        end;
        exit(EscapeName(FieldName));
    end;

    local procedure EscapeName(InputName: Text): Text
    begin
        exit(InputName.Replace('/', '_').Replace('\', '_').Replace('.', '_').Replace('''', '_').Replace('"', '_').Replace('[', '_').Replace(']', '_').Replace('%', '_'));
    end;

    local procedure AppIdText(AppId: Guid): Text
    begin
        exit(DelChr(Format(AppId), '=', '{}').ToLower());
    end;

    local procedure IsSelfTable(TableID: Integer): Boolean
    begin
        exit(TableID in [Database::"TOO Pipou Archive Files", Database::"TOO Pipou Archive", Database::"TOO Pipou Import Log",
                         Database::"TOO Pipou Archive Fields", Database::"TOO Pipou Archive Tables", Database::"TOO Pipou Thread",
                         Database::"TOO Pipou Archive Dict.", Database::"TOO Temp Blob"]);
    end;

    local procedure HasTableFilterField(TableID: Integer): Boolean
    var
        TableFilterField: Record Field;
    begin
        TableFilterField.SetRange(TableNo, TableID);
        TableFilterField.SetRange(Type, TableFilterField.Type::TableFilter);
        TableFilterField.SetRange(Class, TableFilterField.Class::Normal);
        exit(not TableFilterField.IsEmpty());
    end;
    #endregion

    #region JSON
    local procedure GetValue(Obj: JsonObject; KeyName: Text; var Value: JsonValue): Boolean
    var
        Token: JsonToken;
    begin
        if not Obj.Get(KeyName, Token) then
            exit(false);
        if not Token.IsValue() then
            exit(false);
        Value := Token.AsValue();
        exit(not Value.IsNull());
    end;

    local procedure GetText(Obj: JsonObject; KeyName: Text): Text
    var
        Value: JsonValue;
    begin
        if GetValue(Obj, KeyName, Value) then
            exit(Value.AsText());
    end;

    local procedure GetInt(Obj: JsonObject; KeyName: Text): Integer
    var
        Value: JsonValue;
    begin
        if GetValue(Obj, KeyName, Value) then
            exit(Value.AsInteger());
    end;

    local procedure GetBool(Obj: JsonObject; KeyName: Text): Boolean
    var
        Value: JsonValue;
    begin
        if GetValue(Obj, KeyName, Value) then
            exit(Value.AsBoolean());
    end;

    local procedure GetBigInt(Obj: JsonObject; KeyName: Text): BigInteger
    var
        Value: JsonValue;
    begin
        if GetValue(Obj, KeyName, Value) then
            exit(Value.AsBigInteger());
    end;

    local procedure GetDec(Obj: JsonObject; KeyName: Text): Decimal
    var
        Value: JsonValue;
    begin
        if GetValue(Obj, KeyName, Value) then
            exit(Value.AsDecimal());
    end;

    local procedure GetErrors(Result: JsonObject) Errors: Text
    var
        ErrorsToken: JsonToken;
        Token: JsonToken;
        ErrCount: Integer;
    begin
        if not Result.Get('errors', ErrorsToken) then
            exit;
        foreach Token in ErrorsToken.AsArray() do begin
            ErrCount += 1;
            if ErrCount <= 10 then
                Errors += '\' + GetText(Token.AsObject(), 'message');
        end;
        if ErrCount > 10 then
            Errors += '\' + StrSubstNo(MoreErrorsLbl, ErrCount - 10);
    end;
    #endregion

    var
        AdvComp: Codeunit "TOO Advanced Compression Mgt.";
        PipouMgt: Codeunit "TOO Pipou Mgt.";
        ThreadHelper: Codeunit "TOO Pipou Threads Mgt.";
        EmptyRecID: RecordId;
        ExtFieldAppId: Dictionary of [Integer, Text]; // field no -> lower case app id, fields stored in the $ext table
        EmptyGuid: Guid;
        TableRef: RecordRef; // table last passed to ResolveTable, for ColumnName
        ImportFailedErr: Label 'The native import failed : %1', Comment = 'L''import natif a échoué : %1';
        ImportingLbl: Label 'Importing data into company %1 (native engine)', Comment = 'Import des données dans la société %1 (moteur natif)';
        IndexesStillDisabledMsg: Label '%1 secondary indexes or SIFT views are still disabled on table "%2" after the rebuild.', Comment = '%1 index secondaires ou vues SIFT sont encore désactivés sur la table "%2" après la reconstruction.';
        MoreErrorsLbl: Label '... and %1 more errors (see the import log).', Comment = '... et %1 autres erreurs (voir le journal d''import).';
        NothingToImportErr: Label 'There is nothing left to import for the selected tables. Reset the archive import state to redo the import.', Comment = 'Il ne reste rien à importer pour les tables sélectionnées. Réinitialisez l''état d''import de l''archive pour refaire l''import.';
        ProgressLbl: Label '#1##########################\-\Elapsed time : #2########\Estimated duration : #3#######\-\Global progression :\#4#########\Records : #5######\Compressed Size (KB) : #6#######\-\#7######\#8######\-\#9######\#10######\-\#11######\#12######\-\#13######\#14######\-\#15######\#16######\-\#17######\#18######', Comment = '#1##########################\-\Temps écoulé : #2########\Durée estimée : #3#######\-\Progression globale :\#4#########\Enregistrements : #5######\Taille compressée (Ko) : #6#######\-\#7######\#8######\-\#9######\#10######\-\#11######\#12######\-\#13######\#14######\-\#15######\#16######\-\#17######\#18######';
        ThreadFileLbl: Label 'Current Table : %1 - File : %2 (%3%)', Comment = 'Table en cours : %1 - Fichier : %2 (%3%)';
        ThreadStatusLbl: Label 'Thread %1 : %2', Comment = 'Thread %1 : %2';
        ThreadTableLbl: Label 'Current Table : %1 (%2%)', Comment = 'Table en cours : %1 (%2%)';
        ThreadRangeErr: Label 'The number of threads to run the process must be within 1-6 range.', Comment = 'Le nombre de threads doit être compris entre 1 et 6.';
        LastTableIDSourceCode: Integer;
        TableSourceCodeCompactLower: Text;
}
#endif
