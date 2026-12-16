table 51020 "TOO Pipou Archive Dict."
{
    // FK dictionary : the primary key values of a parent table are exported once here, and every child Code/Text
    // column that has an unconditional TableRelation to that parent stores a 1-based ordinal into this stream
    // instead of the literal value. Ordinal 0 = blank, negative/255 = sentinel meaning "literal follows inline".
    // Import reads the stream once into a flat List of [Text] : List.Get is roughly 8x faster than reading the
    // literal back from the column stream, and the archive is ~10 bytes per FK cell smaller.
    Caption = 'Pipou Archive Dictionary', Comment = 'Dictionnaire d''archive Pipou';
    DataClassification = SystemMetadata;
    DataPerCompany = false;

    fields
    {
        field(1; "Archive ID"; Guid) {
            ToolTip = 'Specifies the archive that contains this foreign key dictionary.', Comment = 'Spécifie l''archive qui contient ce dictionnaire de clés étrangères.';
        }
        field(10; "File Name"; Text[70]) {
            ToolTip = 'Contains the sanitized name of the dictionary, made of the parent table and its primary key field.', Comment = 'Contient le nom normalisé du dictionnaire, composé de la table parente et de son champ de clé primaire.';
        } // sanitized "<ParentTable>$<ParentPKField>", matches "TOO Pipou Archive Fields"."Dictionary File Name"
        field(15; "Field No."; Integer) {
            ToolTip = 'Specifies the number of the primary key field of the parent table whose values the dictionary holds.', Comment = 'Spécifie le numéro du champ de clé primaire de la table parente dont le dictionnaire contient les valeurs.';
        }  // parent primary key field whose values the dictionary holds
        field(20; "Table No."; Integer) {
            ToolTip = 'Specifies the number of the parent table whose primary key values the dictionary holds.', Comment = 'Spécifie le numéro de la table parente dont le dictionnaire contient les valeurs de clé primaire.';
        }  // parent table : the build groups by it, and it is what the rebuild reads
        field(25; "Dedup Values"; Boolean) {
            ToolTip = 'Indicates that the parent primary key has several fields, so only the distinct values are kept in the dictionary.', Comment = 'Indique que la clé primaire de la table parente comporte plusieurs champs, de sorte que seules les valeurs distinctes sont conservées dans le dictionnaire.';
        } // parent primary key has several fields : the column repeats, only distinct values are kept
        field(30; "Entry Count"; Integer) {
            ToolTip = 'Shows the number of values stored in the dictionary.', Comment = 'Affiche le nombre de valeurs stockées dans le dictionnaire.';
        }
        field(40; "Built At"; DateTime) {
            ToolTip = 'Shows when the dictionary was built; it stays empty while the dictionary is planned but not built yet.', Comment = 'Affiche quand le dictionnaire a été construit ; il reste vide tant que le dictionnaire est planifié mais pas encore construit.';
        } // 0DT = planned but not built yet : the reader builds it itself
        field(45; Used; Boolean) {
            ToolTip = 'Indicates that at least one column encoded a value against this dictionary; unused ones are left out of the archive.', Comment = 'Indique qu''au moins une colonne a encodé une valeur à l''aide de ce dictionnaire ; les dictionnaires inutilisés sont exclus de l''archive.';
        }        // a column actually encoded a value against it : the others are left out of the archive
        field(50; "Thread No."; Integer) {
            ToolTip = 'Specifies the number of the export thread that builds the dictionary, which is the one exporting the parent table.', Comment = 'Spécifie le numéro du thread d''export qui construit le dictionnaire, soit celui qui exporte la table parente.';
        } // export thread that builds it : the one that exports the parent table
        field(55; "Inline Build"; Boolean) {
            ToolTip = 'Indicates that the dictionary is filled while the parent table is exported, instead of by a separate read of the table.', Comment = 'Indique que le dictionnaire est rempli pendant l''export de la table parente, au lieu d''une lecture distincte de la table.';
        } // filled from the export loop of the parent instead of a read of its own
        field(60; "Option Map"; Boolean) {
            ToolTip = 'Indicates that the dictionary maps the member ordinals of an enum, so no parent table stands behind it.', Comment = 'Indique que le dictionnaire associe les numéros de membres d''une énumération, sans table parente derrière lui.';
        } // member ordinals of one enum (CARC i32 dictionary) : pure metadata, no parent table behind it
        field(70; "Entry Name"; Text[100]) {
            ToolTip = 'Contains the name under which the dictionary is written in the archive manifest.', Comment = 'Contient le nom sous lequel le dictionnaire est inscrit dans le manifeste de l''archive.';
        } // archive entry, as written in carc.json
        field(80; "Compression Mode"; Enum "TOO Compression Algo.") {
            ToolTip = 'Specifies the compression algorithm of the archive entry holding the dictionary; the data itself is stored decompressed.', Comment = 'Spécifie l''algorithme de compression de l''entrée d''archive qui contient le dictionnaire ; les données elles-mêmes sont stockées décompressées.';
        } // of the archive entry ; Data itself is always stored decompressed
        field(100; Data; Blob) {
            ToolTip = 'Contains the decompressed content of the dictionary, which lists the primary key values of the parent table.', Comment = 'Contient le contenu décompressé du dictionnaire, qui liste les valeurs de clé primaire de la table parente.'; Compressed = false;
        } // CARC dictionary content (CARC.md §7), decompressed
    }

    keys
    {
        key(Key1; "Archive ID", "File Name")
        {
            Clustered = true;
        }
        key(ThreadKey; "Archive ID", "Thread No.", "Built At") { }
    }

    var
        Codec: Codeunit "TOO CARC Codec";

    #region Naming
    /// <summary>Archive entry of the dictionary (CARC.md §1.1) : ASCII only, the name keeps letters, digits, '.', '-', '_'.</summary>
    procedure ArchiveEntryName(): Text
    var
        C: Char;
        I: Integer;
        Name: Text;
    begin
        for I := 1 to StrLen(Rec."File Name") do begin
            C := Rec."File Name"[I];
            if ((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z')) or ((C >= '0') and (C <= '9')) or (C in ['.', '-', '_']) then
                Name += Format(C)
            else
                Name += '_';
        end;
        exit('dicts/' + Name + '.bin');
    end;

    /// <summary>Companies of the archive (CARC entities), entity order : every dictionary is the union over them.</summary>
    procedure EntityCompanies(ArchiveID: Guid) Companies: List of [Text]
    var
        Entity: Record "TOO Pipou Archive Entity";
    begin
        Entity.SetRange("Archive ID", ArchiveID);
        if Entity.FindSet() then
            repeat
                Companies.Add(Entity."Company Name");
            until Entity.Next() = 0;
    end;

    local procedure SanitizeName(Name: Text): Text
    begin
        // AL object and field names allow characters that are illegal in file and zip entry names
        exit(Name.Replace('/', '_').Replace('\', '_').Replace(':', '_').Replace('*', '_')
                 .Replace('?', '_').Replace('"', '_').Replace('<', '_').Replace('>', '_')
                 .Replace('|', '_').TrimEnd('.'));
    end;
    #endregion

    #region Eligibility + Flag
    procedure DetectDictionariesFields(var Archive: Record "TOO Pipou Archive")
    begin
        // AL export engine : byte indexed dictionaries only, see the row cap in pass 2a
        DetectDictionariesFields(Archive, 253);
    end;

    procedure DetectDictionariesFields(var Archive: Record "TOO Pipou Archive"; MaxSourceRows: Integer)
    var
        Dict: Record "TOO Pipou Archive Dict.";
        ArchField: Record "TOO Pipou Archive Fields";
        ArchTable: Record "TOO Pipou Archive Tables";
        ParentTable: Record "TOO Pipou Archive Tables";
        FldKey: BigInteger;
        ColStoreEnabled: Boolean;
        RelFieldOf: Dictionary of [BigInteger, Integer];  // FieldKey -> RelationFieldNo, whole database
        RelParentOf: Dictionary of [BigInteger, Integer]; // FieldKey -> RelationTableNo, whole database
        FlagDictName: Dictionary of [BigInteger, Text];     // FieldKey -> dictionary file name, the flags of pass 3
        OwnerThreadHasChild: Dictionary of [Integer, Boolean]; // parent -> a consumer table other than itself sits on the owner's thread
        SourceSeen: Dictionary of [Integer, Boolean];       // parent tables already ranked, they are planned once per target
        ParentFirstPK: Dictionary of [Integer, Integer];  // parent table -> first PK field, what RelationFieldNo 0 means
        ParentPKCount: Dictionary of [Integer, Integer];  // parent table -> PK field count, -1 = not usable as a source
        TableRows: Dictionary of [Integer, Integer];
        TableThread: Dictionary of [Integer, Integer];
        ChildRows: Dictionary of [Text, Integer];      // target key -> N, child rows referencing it
        ChildThreads: Dictionary of [Text, Text];      // target key -> ',1,3,' set of exporting threads
        DictNameByTarget: Dictionary of [Text, Text];  // target key -> dictionary file name, built targets only
        IndexSizeByName: Dictionary of [Text, Integer]; // dictionary file name -> bytes per ordinal (1 or 4)
        TargetFieldName: Dictionary of [Text, Text];   // target key -> parent field name, for the dictionary file name
        ChildTableID: Integer;
        D: Integer;
        I: Integer;
        N: Integer;
        ParentID: Integer;
        T: Integer;
        TargetFieldNo: Integer;
        CandField: List of [Integer];                  // pass 1 hits, replayed by pass 3 instead of scanning again
        CandTable: List of [Integer];
        PassField: List of [Integer];                  // targets that cleared the amortisation gate
        PassParent: List of [Integer];
        CandTarget: List of [Text];
        DictName: Text;
        TargetKeyTxt: Text;
        ThreadMarks: Text;
    begin
        // CARC chunks are always column stored. "Enable Columns Transcoding" only drives the column codecs of the
        // export (varint, delta, front, tabledict, sameAs) : dictionaries have their own flag.
        ColStoreEnabled := true;

        // Table metadata cached up front : the passes below need row counts and thread numbers for tables they
        // never position on, and one lookup per candidate field against SQL is what made this slow.
        ArchTable.SetRange("Archive ID", Archive."Archive ID");
        ArchTable.SetLoadFields("Table ID", "No. of Records", "Affected Thread");
        if ArchTable.FindSet() then
            repeat
                TableRows.Set(ArchTable."Table ID", ArchTable."No. of Records");
                TableThread.Set(ArchTable."Table ID", ArchTable."Affected Thread");
            until ArchTable.Next() = 0;

        LoadRelations(RelParentOf, RelFieldOf);

        // Pass 1 : candidate child columns, aggregated per (parent table, parent PK field).
        // One scan of the whole archive field set instead of one filtered scan per table, against relation metadata
        // that was read in a single pass.
        ArchField.SetRange("Archive ID", Archive."Archive ID");
        ArchField.SetFilter("Field Type", '%1|%2', ArchField."Field Type"::Code, ArchField."Field Type"::Text);
        ArchField.SetLoadFields("Table ID", "Field ID");
        if ArchField.FindSet() then
            repeat
                ChildTableID := ArchField."Table ID";
                if IsColumnStored(ColStoreEnabled, TableRows, ChildTableID) then
                    // Missing key = no TableRelation, or a conditional one : RelationTableNo is 0 on those. Any value
                    // that still fails to resolve at export time falls back to the inline literal.
                    if RelParentOf.Get(FieldKey(ChildTableID, ArchField."Field ID"), ParentID) then begin
                        if not ParentPKCount.ContainsKey(ParentID) then
                            CacheParentPK(Archive, ParentID, TableRows, ParentPKCount, ParentFirstPK, TargetFieldName);
                        if ParentPKCount.Get(ParentID) > 0 then begin
                            // The dictionary holds one primary key column of the parent : a relation pointing at any
                            // other field would never resolve. RelationFieldNo 0 = implicit relation to the first PK field.
                            TargetFieldNo := RelFieldOf.Get(FieldKey(ChildTableID, ArchField."Field ID"));
                            if TargetFieldNo = 0 then
                                TargetFieldNo := ParentFirstPK.Get(ParentID);
                            TargetKeyTxt := TargetKey(ParentID, TargetFieldNo);
                            if TargetFieldName.ContainsKey(TargetKeyTxt) then begin
                                if not ChildRows.Get(TargetKeyTxt, N) then
                                    N := 0;
                                ChildRows.Set(TargetKeyTxt, N + TableRows.Get(ChildTableID));
                                if not ChildThreads.Get(TargetKeyTxt, ThreadMarks) then
                                    ThreadMarks := ',';
                                ChildThreads.Set(TargetKeyTxt, AddThreadMark(ThreadMarks, TableThread.Get(ChildTableID)));
                                CandTable.Add(ChildTableID);
                                CandField.Add(ArchField."Field ID");
                                CandTarget.Add(TargetKeyTxt);
                            end;
                        end;
                    end;
            until ArchField.Next() = 0;

        // Pass 2a : amortisation gate
        foreach TargetKeyTxt in ChildRows.Keys() do begin
            SplitTargetKey(TargetKeyTxt, ParentID, TargetFieldNo);
            D := TableRows.Get(ParentID);
            N := ChildRows.Get(TargetKeyTxt);
            T := CountThreadMarks(ChildThreads.Get(TargetKeyTxt));
            // Build cost is paid once per thread that touches the parent (~2720 ns/entry), the import read gain
            // is ~1919 ns/row : profitable above N / (T x D) = 1.42, set conservative x2 to ensure multithread also win
            // Row cap : a dictionary is byte indexed only (MaxDictSourceRows), a bigger parent is never planned.
            // Raise as 1.85 ensure speed gain even for multithreaded and sentinel byte

            // Parent row count above which no dictionary is planned. The ordinal is a single byte : 255 is the sentinel
            // (literal follows inline), 0 is blank, so 254 addressable entries. The synthetic entries add at most one,
            // hence 253 source rows. In AL a wider ordinal was measured to cost more than it saves : the AL engine
            // passes 253 and every dictionary stays byte indexed. The native engine builds its dictionaries in SQL
            // and indexes them on 4 bytes above 253 rows, so it passes a far higher cap (MaxSourceRows).
            if (D > 0) and (D <= MaxSourceRows) and (T > 0) and (N >= 1.86 * T * D) then begin
                PassParent.Add(ParentID);
                PassField.Add(TargetFieldNo);
            end;
        end;

        // Pass 2b : plan one dictionary row per target, do not build any of them here. Reading the parent tables is
        // the whole cost of the preparation and it parallelises : every export thread builds the dictionaries whose
        // parent it exports itself (BuildThreadDictionaries), then starts exporting straight away. A thread that
        // reaches a column encoded against another thread's parent waits for that dictionary on first use.
        for I := 1 to PassParent.Count() do begin
            ParentID := PassParent.Get(I);
            TargetFieldNo := PassField.Get(I);
            if ParentTable.Get(Archive."Archive ID", ParentID) then begin
                TargetKeyTxt := TargetKey(ParentID, TargetFieldNo);

                // "$" as separator : BC's own convention for joining object names in SQL, and it avoids the doubled dot
                // of "Customer.No." + ".bin". Trailing dots are dropped for the same reason.
                DictName := CopyStr(SanitizeName(ParentTable."Table Name") + '$' + SanitizeName(TargetFieldName.Get(TargetKeyTxt)), 1, 70);
                PlanDictionary(Archive, ParentID, TargetFieldNo, CopyStr(DictName, 1, 70),
                                ParentPKCount.Get(ParentID) > 1, BuildingThreadOf(TableThread, ParentID));
                DictNameByTarget.Set(TargetKeyTxt, DictName);
                if TableRows.Get(ParentID) <= 253 then
                    IndexSizeByName.Set(DictName, 1)
                else
                    IndexSizeByName.Set(DictName, 4);
                if not ParentTable."Is Dictionary Source" then begin
                    ParentTable."Is Dictionary Source" := true;
                    ParentTable.Modify();
                end;
            end;
        end;

        // Pass 3a : collect the flags in memory and take the consumer census of each parent. Replays the pass 1
        // hits, so pass 1 and pass 3 can never select a different column set.
        for I := 1 to CandTable.Count() do begin
            TargetKeyTxt := CandTarget.Get(I);
            if DictNameByTarget.Get(TargetKeyTxt, DictName) then
                if DictName <> '' then begin
                    ChildTableID := CandTable.Get(I);
                    FldKey := FieldKey(ChildTableID, CandField.Get(I));
                    FlagDictName.Set(FldKey, DictName);
                    // Consumer census : a dictionary is filled inline only when a consumer sits on the owner's own
                    // thread and reads it right after the parent. A self referencing column is no consumer here,
                    // its dictionary cannot exist while its own table exports.
                    SplitTargetKey(TargetKeyTxt, ParentID, TargetFieldNo);
                    if ChildTableID <> ParentID then
                        if BuildingThreadOf(TableThread, ChildTableID) = BuildingThreadOf(TableThread, ParentID) then
                            OwnerThreadHasChild.Set(ParentID, true);
                end;
        end;

        // Inline build : a dictionary whose parent is exported column oriented and in full is filled straight from
        // the export loop of that parent, so it costs no read of its own, and its table is exported first so it is
        // published as early as possible. No thread ever waits for one : a consumer that finds it unbuilt reads the
        // parent itself, which is at most MaxDictSourceRows rows.
        ArchTable.Reset(); // drops the SetLoadFields of the metadata cache : the rows below are read to be modified
        for I := 1 to PassParent.Count() do begin
            ParentID := PassParent.Get(I);
            // A parent reached through two of its primary key columns is planned twice, it is still one table
            if not SourceSeen.ContainsKey(ParentID) then begin
                SourceSeen.Set(ParentID, true);
                if (TableRows.Get(ParentID) > 100) and OwnerThreadHasChild.ContainsKey(ParentID) then begin
                    Dict.SetRange("Archive ID", Archive."Archive ID");
                    Dict.SetRange("Table No.", ParentID);
                    Dict.SetRange("Option Map", false); // an option map has no parent read to move around
                    Dict.ModifyAll("Inline Build", true);
                    if ArchTable.Get(Archive."Archive ID", ParentID) then begin
                        ArchTable."Export Order" := -1;
                        ArchTable.Modify();
                    end;
                end;
            end;
        end;

        // Pass 3b : flag the child columns whose target got a dictionary. One filtered scan under the pass 1 filter
        // instead of one Get per candidate : the flags are reached by (table, field) in memory.
        if FlagDictName.Count() = 0 then
            exit;
        ArchField.Reset(); // drops the SetLoadFields of pass 1 : the rows below are read to be modified
        ArchField.SetRange("Archive ID", Archive."Archive ID");
        ArchField.SetFilter("Field Type", '%1|%2', ArchField."Field Type"::Code, ArchField."Field Type"::Text);
        if ArchField.FindSet(true) then
            repeat
                FldKey := FieldKey(ArchField."Table ID", ArchField."Field ID");
                if FlagDictName.Get(FldKey, DictName) then begin
                    ArchField."Use Dictionary" := true;
                    ArchField."Dictionary File Name" := CopyStr(DictName, 1, 70);
                    ArchField."Dict Index Size" := IndexSizeByName.Get(DictName);
                    ArchField.Modify();
                end;
            until ArchField.Next() = 0;
    end;

    local procedure PlanDictionary(var Archive: Record "TOO Pipou Archive"; ParentTableID: Integer; ParentFieldNo: Integer; FileName: Text[70]; NeedDedup: Boolean; ThreadNo: Integer)
    var
        Dict: Record "TOO Pipou Archive Dict.";
    begin
        // "Built At" stays 0DT : that is what tells the owning thread it still has to build it, and the other
        // threads that it is not readable yet.
        Dict.Init();
        Dict."Archive ID" := Archive."Archive ID";
        Dict."File Name" := FileName;
        Dict."Table No." := ParentTableID;
        Dict."Field No." := ParentFieldNo;
        Dict."Dedup Values" := NeedDedup;
        Dict."Thread No." := ThreadNo;
        if Dict.Insert() then;
    end;

    local procedure BuildingThreadOf(var TableThread: Dictionary of [Integer, Integer]; ParentTableID: Integer): Integer
    var
        ThreadNo: Integer;
    begin
        // The thread that exports the parent builds its dictionary : it is the one whose table range already
        // covers that table, so nothing else has to be balanced.
        if not TableThread.Get(ParentTableID, ThreadNo) then
            exit(1);
        if ThreadNo = 0 then
            exit(1); // single thread export leaves "Affected Thread" at 0
        exit(ThreadNo);
    end;

    local procedure IsColumnStored(ColStoreEnabled: Boolean; var TableRows: Dictionary of [Integer, Integer]; TableID: Integer): Boolean
    var
        Rows: Integer;
    begin
        // Below 100 records neither the size nor the read gain is worth a dictionary
        if not ColStoreEnabled then
            exit(false);
        if not TableRows.Get(TableID, Rows) then
            exit(false);
        exit(Rows > 100);
    end;

    local procedure LoadRelations(var RelParentOf: Dictionary of [BigInteger, Integer]; var RelFieldOf: Dictionary of [BigInteger, Integer])
    var
        FieldDef: Record Field;
        FldKey: BigInteger;
    begin
        // Every relation of the database in one pass. Filtering the virtual Field table per child table cost one
        // round trip per table of the archive, which is where most of the preparation time went.
        Clear(RelParentOf);
        Clear(RelFieldOf);
        FieldDef.SetRange(Class, FieldDef.Class::Normal);
        FieldDef.SetFilter(RelationTableNo, '<>0');
        // Only a Code or Text child column is ever dictionary encoded (pass 1 filters on the same types) : every
        // other relation of the database is streamed out of the virtual table for nothing.
        FieldDef.SetFilter(Type, '%1|%2|%3|%4', FieldDef.Type::Code, FieldDef.Type::Text, FieldDef.Type::OemCode, FieldDef.Type::OemText);
        if FieldDef.FindSet() then
            repeat
                FldKey := FieldKey(FieldDef.TableNo, FieldDef."No.");
                RelParentOf.Set(FldKey, FieldDef.RelationTableNo);
                RelFieldOf.Set(FldKey, FieldDef.RelationFieldNo);
            until FieldDef.Next() = 0;
    end;

    local procedure FieldKey(TableID: Integer; FieldID: Integer): BigInteger
    begin
        // Field numbers stay below 2^31, so this packs the pair without any collision and without a text allocation
        exit(TableID * 2147483648L + FieldID);
    end;

    local procedure CacheParentPK(var Archive: Record "TOO Pipou Archive"; ParentTableID: Integer; var TableRows: Dictionary of [Integer, Integer]; var ParentPKCount: Dictionary of [Integer, Integer]; var ParentFirstPK: Dictionary of [Integer, Integer]; var TargetFieldName: Dictionary of [Text, Text])
    var
        ParentRef: RecordRef;
        FldRef: FieldRef;
        I: Integer;
        Rows: Integer;
        PrimaryKeyRef: KeyRef;
    begin
        ParentPKCount.Set(ParentTableID, -1);
        ParentFirstPK.Set(ParentTableID, 0);
        // The dictionary is built from the exported company : the parent has to be part of the export set
        if not TableRows.Get(ParentTableID, Rows) then
            exit;
        if Rows = 0 then
            exit;
        ParentRef.Open(ParentTableID, false, Archive."Exported From Company");
        PrimaryKeyRef := ParentRef.KeyIndex(1);
        for I := 1 to PrimaryKeyRef.FieldCount do begin
            FldRef := PrimaryKeyRef.FieldIndex(I);
            if I = 1 then
                ParentFirstPK.Set(ParentTableID, FldRef.Number);
            // Integer PK field : the ordinal is as wide as the value it replaces, zero gain
            if FldRef.Type in [FieldType::Code, FieldType::Text] then
                TargetFieldName.Set(TargetKey(ParentTableID, FldRef.Number), FldRef.Name);
        end;
        ParentPKCount.Set(ParentTableID, PrimaryKeyRef.FieldCount);
        ParentRef.Close();
    end;

    local procedure TargetKey(ParentTableID: Integer; ParentFieldNo: Integer): Text
    begin
        exit(Format(ParentTableID) + '|' + Format(ParentFieldNo));
    end;

    local procedure SplitTargetKey(TargetKeyTxt: Text; var ParentTableID: Integer; var ParentFieldNo: Integer)
    var
        SepPos: Integer;
    begin
        SepPos := StrPos(TargetKeyTxt, '|');
        Evaluate(ParentTableID, CopyStr(TargetKeyTxt, 1, SepPos - 1));
        Evaluate(ParentFieldNo, CopyStr(TargetKeyTxt, SepPos + 1));
    end;

    local procedure AddThreadMark(Marks: Text; ThreadNo: Integer): Text
    begin
        if ThreadNo = 0 then
            ThreadNo := 1; // single thread export leaves "Affected Thread" at 0
        if not Marks.Contains(',' + Format(ThreadNo) + ',') then
            Marks += Format(ThreadNo) + ',';
        exit(Marks);
    end;

    local procedure CountThreadMarks(Marks: Text): Integer
    begin
        exit(StrLen(Marks) - StrLen(DelChr(Marks, '=', ',')) - 1);
    end;

    local procedure SyntheticEntries(var Archive: Record "TOO Pipou Archive"; ParentTableID: Integer) Values: List of [Text]
    var
        Currency: Record Currency;
        GLSetup: Record "General Ledger Setup";
        CompanyName: Text;
    begin
        // Add here any value a child column legitimately holds while having no row in the parent table.
        // Must stay deterministic : a dictionary can be rebuilt by any thread that finds it unbuilt, and the two
        // builds have to produce the same ordinals.
        if ParentTableID <> Database::Currency then
            exit;
        // The local currency has no Currency record, but entries store its code literally
        // (Credit Transfer Entry."Currency Code" is almost entirely LCY). One per company of the archive.
        foreach CompanyName in EntityCompanies(Archive."Archive ID") do begin
            GLSetup.ChangeCompany(CompanyName);
            Currency.ChangeCompany(CompanyName);
            if GLSetup.Get() then
                if GLSetup."LCY Code" <> '' then
                    if not Currency.Get(GLSetup."LCY Code") then // set up as a real currency here : already an entry
                        if not Values.Contains(GLSetup."LCY Code") then
                            Values.Add(GLSetup."LCY Code");
        end;
    end;

    #region BuildDict
    procedure BuildThreadDictionaries(var Archive: Record "TOO Pipou Archive"; ThreadNo: Integer; var InlineTables: Dictionary of [Integer, Boolean])
    var
        Dict: Record "TOO Pipou Archive Dict.";
        ParentTable: Record "TOO Pipou Archive Tables";
        NeedDedup: Boolean;
        ParentID: Integer;
        FieldNos: List of [Integer];
        ParentIDs: List of [Integer];
        FileNames: List of [Text];
    begin
        // Called by an export thread before it exports anything : it builds the dictionaries planned on its own
        // tables. Threads therefore split the preparation between them instead of waiting on a single sequential
        // build, and each dictionary is read from the parent exactly once for the whole export.
        // The ones flagged "Inline Build" are not read here at all : their parent fills them from its own export
        // loop. They are only reported back, so the caller knows which of its tables carry that job.
        Clear(InlineTables);
        Dict.SetCurrentKey("Archive ID", "Thread No.", "Built At");
        Dict.SetRange("Archive ID", Archive."Archive ID");
        Dict.SetRange("Thread No.", ThreadNo);
        Dict.SetRange("Built At", 0DT);
        if not Dict.FindSet() then
            exit;
        repeat
            if Dict."Inline Build" then
                InlineTables.Set(Dict."Table No.", true)
            else
                if not ParentIDs.Contains(Dict."Table No.") then
                    ParentIDs.Add(Dict."Table No.");
        until Dict.Next() = 0;

        // Grouped by parent : a parent feeding several dictionaries is read once
        foreach ParentID in ParentIDs do begin
            Clear(FieldNos);
            Clear(FileNames);
            NeedDedup := false;
            Dict.SetRange("Table No.", ParentID);
            if Dict.FindSet() then
                repeat
                    FieldNos.Add(Dict."Field No.");
                    FileNames.Add(Dict."File Name");
                    NeedDedup := NeedDedup or Dict."Dedup Values";
                until Dict.Next() = 0;
            Dict.SetRange("Table No.");

            // Guarded : a parent that is not part of the archive has no rows to read here
            if ParentTable.Get(Archive."Archive ID", ParentID) then
                BuildDictionaries(Archive, ParentID, NeedDedup, FieldNos, FileNames);
        end;
    end;

    procedure GetInlineDictionaries(ArchiveID: Guid; ParentTableID: Integer; var FileNames: List of [Text]; var FieldNos: List of [Integer]; var NeedDedup: Boolean): Boolean
    var
        Dict: Record "TOO Pipou Archive Dict.";
    begin
        // The dictionaries the export loop of this parent has to fill itself. Same shape as the lists BuildDictionaries
        // takes, so both builds write through the same code.
        Clear(FileNames);
        Clear(FieldNos);
        NeedDedup := false;
        Dict.SetRange("Archive ID", ArchiveID);
        Dict.SetRange("Table No.", ParentTableID);
        Dict.SetRange("Inline Build", true);
        Dict.SetRange("Built At", 0DT);
        if not Dict.FindSet() then
            exit(false);
        repeat
            FileNames.Add(Dict."File Name");
            FieldNos.Add(Dict."Field No.");
            NeedDedup := NeedDedup or Dict."Dedup Values";
        until Dict.Next() = 0;
        exit(true);
    end;

    procedure PublishPendingDictionaries(var Archive: Record "TOO Pipou Archive"; ParentTableID: Integer)
    var
        Dict: Record "TOO Pipou Archive Dict.";
        NeedDedup: Boolean;
        FieldNos: List of [Integer];
        FileNames: List of [Text];
    begin
        // Safety net of the inline build : a table whose export ended before its record loop (nothing left to export,
        // no exported field, a planned column that turned out not to be exported) never filled its dictionaries.
        // Built here from a read of its own, so no other thread waits for something that is never going to come.
        Dict.SetRange("Archive ID", Archive."Archive ID");
        Dict.SetRange("Table No.", ParentTableID);
        Dict.SetRange("Built At", 0DT);
        if not Dict.FindSet() then
            exit;
        repeat
            FieldNos.Add(Dict."Field No.");
            FileNames.Add(Dict."File Name");
            NeedDedup := NeedDedup or Dict."Dedup Values";
        until Dict.Next() = 0;
        BuildDictionaries(Archive, ParentTableID, NeedDedup, FieldNos, FileNames);
    end;

    procedure BuildDictionaries(var Archive: Record "TOO Pipou Archive"; ParentTableID: Integer; NeedDedup: Boolean; FieldNos: List of [Integer]; FileNames: List of [Text]) TotalEntries: Integer
    var
        ParentRef: RecordRef;
        FldRefArr: array[100] of FieldRef;
        Cnt: Integer;
        I: Integer;
        Values: List of [List of [Text]];
        Companies: List of [Text];
        CompanyName: Text;
        Value: Text;
    begin
        // All the dictionaries of one parent are filled by a single pass over it : a parent referenced through
        // several of its primary key columns used to cost one full read each.
        // No size budget : MaxDictSourceRows caps the parent at 253 rows, so the widest possible dictionary is
        // 254 Text[250] values, well under a hundred kilobytes on every export and import thread.
        Cnt := FieldNos.Count();
        if Cnt > ArrayLen(FldRefArr) then
            Cnt := ArrayLen(FldRefArr);
        for I := 1 to Cnt do
            Values.Add(NewValueList()); // fresh instance : AL collections are reference types, a reused variable
                                        // would have every list entry point at the same one

        // Union over the companies of the archive, entity order : a value met again in the next company is kept once
        Companies := EntityCompanies(Archive."Archive ID");
        if Companies.Count() > 1 then
            NeedDedup := true;
        foreach CompanyName in Companies do begin
            ParentRef.Open(ParentTableID, false, CompanyName);
            ParentRef.ReadIsolation := ParentRef.ReadIsolation::ReadUncommitted;
            for I := 1 to Cnt do begin
                ParentRef.AddLoadFields(FieldNos.Get(I));
                FldRefArr[I] := ParentRef.Field(FieldNos.Get(I));
            end;
            // Primary key order : that order is the contract between export and import, both derive it from this stream
            if ParentRef.FindSet(false) then
                repeat
                    for I := 1 to Cnt do begin
                        Value := FldRefArr[I].Value;
                        // A primary key column that is not the whole key repeats : the dictionary only needs the
                        // distinct values. Linear Contains rather than a seen-set : a parent is capped at 253 rows.
                        if NeedDedup then begin
                            if (Value <> '') and not Values.Get(I).Contains(Value) then
                                Values.Get(I).Add(Value);
                        end else
                            Values.Get(I).Add(Value);
                    end;
                until ParentRef.Next() = 0;
            ParentRef.Close();
        end;

        TotalEntries := WriteDictionaries(Archive, ParentTableID, FileNames, Values);
    end;

    procedure WriteDictionaries(var Archive: Record "TOO Pipou Archive"; ParentTableID: Integer; FileNames: List of [Text]; Values: List of [List of [Text]]) TotalEntries: Integer
    var
        Dict: Record "TOO Pipou Archive Dict.";
        ArchTable: Record "TOO Pipou Archive Tables";
        Cnt: Integer;
        EntryCount: Integer;
        I: Integer;
        Synthetic: List of [Text];
        ValuesOne: List of [Text];
        OutStr: OutStream;
        Value: Text;
    begin
        // Shared tail of both builds : the dedicated read above, and the export loop of the parent when the
        // dictionary is filled inline. Same stream framing and same publication protocol either way.
        Cnt := FileNames.Count();
        if Cnt > Values.Count() then
            Cnt := Values.Count();

        // Values that are legitimately referenced but have no row in the parent, appended after the real ones so
        // the ordinals above keep matching the primary key order
        Synthetic := SyntheticEntries(Archive, ParentTableID);

        // The rows were planned by DetectDictionariesFields : filled here, never inserted.
        // Locked at read time : two threads may rebuild the same parent (ResolveDictionary lets them, the bytes
        // are identical), but an unlocked Get followed by a Modify seconds later - the blob write - fails on the
        // row version the other thread has committed meanwhile, which errors the whole export. The rival now
        // waits on the row and overwrites it after, which is the idempotent outcome that was intended.
        // Lock order is the FileNames order, the same primary key order on both build paths, then the parent
        // table row : no two threads can take them in opposite orders.
        // LockTable alone is not enough : the rows were already read unlocked earlier in this transaction
        // (BuildThreadDictionaries / GetInlineDictionaries / PublishPendingDictionaries), so the Get below is served
        // from the service cache, takes no lock and carries a row version a rival thread has already replaced.
        Dict.LockTable();
        SelectLatestVersion();
        for I := 1 to Cnt do begin
            EntryCount := 0;
            ValuesOne := Values.Get(I);
            Dict.Get(Archive."Archive ID", CopyStr(FileNames.Get(I), 1, 70));
            if ValuesOne.Count() > 0 then begin
                foreach Value in Synthetic do
                    if not ValuesOne.Contains(Value) then
                        ValuesOne.Add(Value);
                // CARC text dictionary (CARC.md §7) : code k = entry k, in primary key order then the synthetic ones
                Dict.Data.CreateOutStream(OutStr, TextEncoding::UTF8);
                Codec.WriteTextDict(OutStr, ValuesOne);
                EntryCount := ValuesOne.Count();
            end else begin
                // Count 0 still stored (CARC.md §7) : a 0 byte entry breaks readers that expect the count
                Dict.Data.CreateOutStream(OutStr);
                Codec.WriteUVarint(OutStr, 0);
            end;
            // ponytail: a dictionary that came out empty (its parent was emptied between the plan and the build)
            // stays at 0 entry instead of unflagging its columns, every cell then falls back on the inline literal.
            Dict."Entry Count" := EntryCount;
            Dict.Modify();
            TotalEntries += EntryCount;
        end;
        if TotalEntries > 0 then begin
            ArchTable.LockTable(); // same rival rebuild, same stale Modify
            SelectLatestVersion(); // the export loop read this row unlocked
            if ArchTable.Get(Archive."Archive ID", ParentTableID) then begin
                ArchTable."Dictionary Entry Count" := TotalEntries;
                ArchTable.Modify();
            end;
        end;
        Commit(); // the data has to be committed before "Built At" tells the other threads it is readable

        // "Built At" in its own commit : the other threads probe it uncommitted, so it must never become visible
        // ahead of the blob it announces.
        // Re-locked : the Commit above released the locks of the first loop, and the rows just written are in the
        // cache with the version this transaction wrote, which a rival rebuild has replaced by the time we get here.
        Dict.LockTable();
        SelectLatestVersion();
        for I := 1 to Cnt do begin
            Dict.Get(Archive."Archive ID", CopyStr(FileNames.Get(I), 1, 70));
            Dict."Built At" := CurrentDateTime;
            Dict.Modify();
        end;
        Commit();
    end;
    #endregion

    local procedure NewValueList(): List of [Text]
    begin
    end;
    #endregion

    procedure MarkUsed(ArchiveID: Guid; FileName: Text[70])
    var
        Dict: Record "TOO Pipou Archive Dict.";
    begin
        // Re-read under lock : another thread can flag the same dictionary between the test above and the write,
        // and the Modify then fails on a row version that is no longer the one that was read. The cache has to be
        // dropped with it, otherwise the Get below returns the unlocked read above and locks nothing at all.
        Dict.LockTable();
        SelectLatestVersion();
        if not Dict.Get(ArchiveID, FileName) then
            exit;
        if not Dict.Used then begin
            Dict.Used := true;
            Dict.Modify();
        end;
        Commit(); // one row at a time : the caller marks several dictionaries in a column order that differs per
                  // table, holding them all would deadlock four threads against each other (the "opt$" case)
    end;

    #region Load
    procedure LoadExportDictionary(var Archive: Record "TOO Pipou Archive"; FileName: Text[70]; ThreadNo: Integer) CodeToOrdinal: Dictionary of [Text, Integer]
    var
        Dict: Record "TOO Pipou Archive Dict.";
        InStr: InStream;
        Ordinal: Integer;
        Values: List of [Text];
        Value: Text;
    begin
        // One hashtable per parent, returned as a fresh instance so the caller can hold several of them in a list.
        // Returning it rather than filling a var parameter matters : AL collections are reference types, reusing
        // one variable to build several dictionaries would have every list entry point at the same instance.
        ResolveDictionary(Archive, FileName, ThreadNo);
        Dict.SetAutoCalcFields(Data); // faster than calcfield : 1 SQL round trip saved
        if not Dict.Get(Archive."Archive ID", FileName) then
            exit; // never planned : every cell of the column is an escape
        Dict.Data.CreateInStream(InStr); // raw : ReadTextDict decodes the UTF-8 itself
        Codec.ReadTextDict(InStr, Values);
        foreach Value in Values do begin
            Ordinal += 1;
            CodeToOrdinal.Set(Value, Ordinal);
        end;
    end;

    local procedure ResolveDictionary(var Archive: Record "TOO Pipou Archive"; FileName: Text[70]; ThreadNo: Integer)
    var
        Dict: Record "TOO Pipou Archive Dict.";
    begin
        Dict.ReadIsolation := Dict.ReadIsolation::ReadUncommitted;
        if not Dict.Get(Archive."Archive ID", FileName) then
            exit; // never planned : every cell of the column falls back on the inline literal
        if Dict."Built At" <> 0DT then
            exit;

        // Not built yet : read the parent and build it here, whoever owns it. A dictionary parent is capped at 253
        // rows (MaxDictSourceRows), so a rebuild is a handful of milliseconds - cheaper than any wait, and cheaper
        // than the machinery that decided whether to wait (progress sampling, rent-or-buy budgets).
        // ponytail: two threads reaching the same unbuilt dictionary both read the parent, and the second overwrites
        // the first with the same bytes. Idempotent (same primary key order, same values, so the same ordinals),
        // and cheaper than a lock, which would let two threads deadlock on each other's parent.
        //
        // One exception : filled inline by this very thread, which means the parent is the table being exported
        // right now (a column pointing at its own table, "Bill-to Customer No." and the like). Its ordinals are
        // positions in primary key order and the loop has not reached the higher keys yet, so nothing can be built
        // early. Left unresolved : the caller gets an empty hashtable and sentinels the column, every non blank cell
        // carrying its literal inline, which the import already decodes cell by cell. Blank cells, the bulk of an
        // optional FK column, are ordinal 0 and never look anything up.
        if Dict."Inline Build" and (Dict."Thread No." = ThreadNo) then
            exit;

        PublishPendingDictionaries(Archive, Dict."Table No.");
    end;


    procedure LoadImportDictionary(ArchiveID: Guid; FileName: Text[70]; var FlatValues: List of [Text]) BaseOffset: Integer
    var
        Dict: Record "TOO Pipou Archive Dict.";
        InStr: InStream;
    begin
        // Read by code is a direct index : a flat List with a per dictionary base offset gives one List.Get per cell,
        // no hashing at all. All dictionaries touched by the thread share the list.
        Dict.SetAutoCalcFields(Data); // faster then CalcFields : only one sql roundtrip
        Dict.Get(ArchiveID, FileName);
        Dict.Data.CreateInStream(InStr); // raw : ReadTextDict decodes the UTF-8 itself
        BaseOffset := FlatValues.Count();
        Codec.ReadTextDict(InStr, FlatValues);
    end;

    /// <summary>i32 archive dictionary (option map) into a flat list : code k = FlatValues.Get(BaseOffset + k).</summary>
    procedure LoadImportIntDictionary(ArchiveID: Guid; FileName: Text[70]; var FlatValues: List of [Integer]) BaseOffset: Integer
    var
        Dict: Record "TOO Pipou Archive Dict.";
        InStr: InStream;
    begin
        Dict.SetAutoCalcFields(Data);
        Dict.Get(ArchiveID, FileName);
        Dict.Data.CreateInStream(InStr);
        BaseOffset := FlatValues.Count();
        Codec.ReadIntDict(InStr, FlatValues);
    end;
    #endregion
}
