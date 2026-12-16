using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Data;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text.Json.Nodes;
using System.Threading;
using Microsoft.Data.SqlClient;

namespace Pipou.Native
{
    /// <summary>
    /// CARC archive -> SQL. One worker owns every chunk of a table, in chunk order, so the bulk copy holds TableLock and
    /// loads sorted rows. Parallelism is across tables, heaviest first. Only the rows of the plan's entity are loaded
    /// (shared tables : all rows).
    /// </summary>
    sealed class ImportJob : Job
    {
        sealed class FieldMeta { public int No; public Kind Kind; public string Dict; public bool DateFormula; }
        sealed class TableMeta { public int Id; public bool PerEntity; public Dictionary<int, FieldMeta> Fields = new Dictionary<int, FieldMeta>(); }
        sealed class FileMeta
        {
            public string Entry; public int Table; public int Chunk; public int Rows; public string Compression; public string Md5;
            public List<(int entity, int rows)> Runs = new List<(int, int)>();
        }
        sealed class DictMeta { public string Name, Entry, Compression, Md5; public Kind Kind; public int CodeSize; }

        readonly ImportPlan plan;
        readonly string archivePath;
        Dictionary<string, (long offset, long size)> entries;
        readonly Dictionary<int, TableMeta> tables = new Dictionary<int, TableMeta>();
        readonly Dictionary<string, FileMeta> files = new Dictionary<string, FileMeta>(StringComparer.Ordinal);
        readonly Dictionary<int, List<FileMeta>> filesByTable = new Dictionary<int, List<FileMeta>>();
        readonly Dictionary<string, DictMeta> dictMeta = new Dictionary<string, DictMeta>(StringComparer.Ordinal);
        readonly ConcurrentDictionary<string, Lazy<GlobalDict>> dicts = new ConcurrentDictionary<string, Lazy<GlobalDict>>(StringComparer.Ordinal);
        readonly ConcurrentBag<JsonObject> fileResults = new ConcurrentBag<JsonObject>();
        readonly ConcurrentBag<JsonObject> tableResults = new ConcurrentBag<JsonObject>();

        public ImportJob(ImportPlan plan, string archivePath) { this.plan = plan; this.archivePath = archivePath; plan.Options.Tools.Apply(); }

        public override void Cleanup() => TryDelete(archivePath);

        protected override void Run()
        {
            IndexArchive();
            RecordsTotal = plan.Tables.SelectMany(t => t.Files).Sum(f => files.TryGetValue(f, out FileMeta m) ? SelectedRows(m).Sum(r => r.count) : 0);
            // Global progression on the compressed bytes of the chunks processed : a row count ignores the row width
            BytesTotal = plan.Tables.SelectMany(t => t.Files).Sum(f => entries.TryGetValue(f, out var e) ? e.size : 0);
            var ordered = plan.Tables.OrderByDescending(t => t.ExpectedRows * Math.Max(1, t.Columns.Count));
            RunWorkers(ordered, plan.Options.Threads, ImportTable);
        }

        protected override JsonObject Result()
        {
            var arr = new JsonArray();
            foreach (JsonObject f in fileResults) arr.Add(f.DeepClone());
            var tarr = new JsonArray();
            foreach (JsonObject t in tableResults) tarr.Add(t.DeepClone());
            return new JsonObject { ["files"] = arr, ["tables"] = tarr };
        }

        #region Archive
        void IndexArchive()
        {
            using (FileStream fs = File.OpenRead(archivePath))
                entries = Carc.IndexContainer(fs);
            if (!entries.ContainsKey("carc.json.gz"))
                throw new InvalidDataException("The archive does not contain carc.json.gz : it is not a CARC archive.");
            JsonNode meta = JsonNode.Parse(Carc.Gunzip(ReadEntry("carc.json.gz")));
            if ((string)meta["format"] != Carc.Format)
                throw new InvalidDataException($"Unknown archive format \"{(string)meta["format"]}\" : CARC expected.");
            if ((int?)meta["version"] != Carc.Version)
                throw new InvalidDataException($"CARC version {(int?)meta["version"]} is not supported (this reader : {Carc.Version}).");

            foreach (JsonNode t in meta["tables"]?.AsArray() ?? new JsonArray())
            {
                var tm = new TableMeta { Id = (int)t["id"], PerEntity = (bool?)t["perEntity"] ?? true };
                foreach (JsonNode f in t["fields"]?.AsArray() ?? new JsonArray())
                {
                    if ((bool?)f["masked"] == true) continue; // never present : empty value
                    // A kind this reader does not know only fails the fields using it (minor version, CARC.md §2)
                    Kind kind;
                    try { kind = Carc.ParseKind((string)f["kind"]); } catch (NotSupportedException) { continue; }
                    // type = enum name (no caption, never translated) : the archive alone tells the DateFormula fields, whatever the AL plan sends
                    tm.Fields[(int)f["no"]] = new FieldMeta
                    {
                        No = (int)f["no"], Kind = kind, Dict = (string)f["dict"],
                        DateFormula = string.Equals((string)f["type"], "DateFormula", StringComparison.OrdinalIgnoreCase)
                    };
                }
                tables[tm.Id] = tm;
            }
            foreach (JsonNode d in meta["dictionaries"]?.AsArray() ?? new JsonArray())
            {
                var dm = new DictMeta
                {
                    Name = (string)d["name"], Entry = (string)d["entry"], Compression = (string)d["compression"] ?? "none",
                    Md5 = (string)d["md5"] ?? "", Kind = Carc.ParseKind((string)d["kind"]), CodeSize = (int?)d["codeSize"] ?? 4
                };
                dictMeta[dm.Name] = dm;
            }
            foreach (JsonNode f in meta["files"]?.AsArray() ?? new JsonArray())
            {
                var fm = new FileMeta
                {
                    Entry = (string)f["entry"], Table = (int)f["table"], Chunk = (int)f["chunk"], Rows = (int)f["rows"],
                    Compression = (string)f["compression"] ?? "none", Md5 = (string)f["md5"] ?? ""
                };
                foreach (JsonNode run in f["entities"]?.AsArray() ?? new JsonArray())
                    fm.Runs.Add(((int)run[0], (int)run[1]));
                files[fm.Entry] = fm;
                if (!filesByTable.TryGetValue(fm.Table, out var list)) filesByTable[fm.Table] = list = new List<FileMeta>();
                list.Add(fm);
            }
            foreach (var list in filesByTable.Values) list.Sort((a, b) => a.Chunk.CompareTo(b.Chunk));
        }

        byte[] ReadEntry(string name)
        {
            if (!entries.TryGetValue(name, out var e)) throw new InvalidDataException($"File \"{name}\" is not in the archive.");
            var buf = new byte[e.size];
            using (var fs = new FileStream(archivePath, FileMode.Open, FileAccess.Read, FileShare.Read))
            {
                fs.Position = e.offset;
                fs.ReadExactly(buf, 0, buf.Length);
            }
            return buf;
        }

        /// <summary>Entry decompressed and checked against its MD5.</summary>
        byte[] ReadPacked(string entry, string compression, string md5)
        {
            byte[] raw = Carc.Decompress(ReadEntry(entry), compression);
            if (!string.IsNullOrEmpty(md5) && !string.Equals(md5, Carc.Md5Hex(raw), StringComparison.OrdinalIgnoreCase))
                throw new InvalidDataException($"\"{entry}\" : decompression integrity check failed (MD5 mismatch).");
            return raw;
        }

        GlobalDict Dict(string name)
        {
            if (string.IsNullOrEmpty(name) || !dictMeta.TryGetValue(name, out DictMeta dm)) return null;
            return dicts.GetOrAdd(name, _ => new Lazy<GlobalDict>(() =>
                GlobalDict.Read(dm.Name, dm.Kind, dm.CodeSize, ReadPacked(dm.Entry, dm.Compression, dm.Md5)))).Value;
        }

        /// <summary>Row ranges of the chunk to load : the plan's entity, or every row of a shared table.</summary>
        List<(int start, int count)> SelectedRows(FileMeta fm)
        {
            var res = new List<(int, int)>();
            bool perEntity = !tables.TryGetValue(fm.Table, out TableMeta tm) || tm.PerEntity;
            if (!perEntity || fm.Runs.Count == 0) { res.Add((0, fm.Rows)); return res; }
            int start = 0;
            foreach (var (entity, rows) in fm.Runs)
            {
                if (entity == plan.Entity) res.Add((start, rows));
                start += rows;
            }
            return res;
        }

        /// <summary>CARC.md §3.4 : same table, next chunk, both holding one and the same entity.</summary>
        static bool Continues(FileMeta prev, FileMeta cur) =>
            prev.Chunk == cur.Chunk - 1 && prev.Runs.Count == 1 && cur.Runs.Count == 1 && prev.Runs[0].entity == cur.Runs[0].entity;
        #endregion

        #region Table
        void ImportTable(Worker w, ImportTable t)
        {
            w.Table = t.SrcName; w.File = ""; w.Pct = 0; w.Status = WorkerStatus.Importing;
            var warnings = new JsonArray();
            var tres = new JsonObject { ["srcId"] = t.SrcId, ["table"] = t.SrcName, ["warnings"] = warnings };
            var done = new HashSet<string>();
            try
            {
                if (!tables.TryGetValue(t.SrcId, out TableMeta tm)) throw new InvalidDataException($"table {t.SrcId} is not described in carc.json.");
                using (SqlConnection cn = SqlUtil.Open(plan.ConnectionString))
                    ImportTable(w, t, tm, cn, tres, warnings, done);
            }
            catch (Exception ex) when (!(ex is OperationCanceledException))
            {
                string msg = $"Table {t.SrcName} : {Flatten(ex)}";
                AddError(t.SrcName, w.File, msg);
                foreach (string f in t.Files.Where(f => !done.Contains(f)))
                    fileResults.Add(FileResult(t, f, 0, "error", msg));
            }
            tableResults.Add(tres);
        }

        void ImportTable(Worker w, ImportTable t, TableMeta tm, SqlConnection cn, JsonObject tres, JsonArray warnings, HashSet<string> done)
        {
            SqlTableSchema bs = SqlTableSchema.Probe(cn, t.SqlTable);
            if (!bs.Exists) throw new InvalidOperationException($"SQL table [{t.SqlTable}] not found.");
            SqlTableSchema es = string.IsNullOrEmpty(t.SqlExtTable) ? null : SqlTableSchema.Probe(cn, t.SqlExtTable);
            if (es != null && !es.Exists) es = null;

            // BC29+ : table extension fields live in the base table as "Name$appid", before in the "$ext" companion table.
            // Resolved per column from the catalog already probed : no version switch, survives a partially upgraded database.
            foreach (ImportColumn c in t.Columns)
                if (c.InExt && bs.ByName.ContainsKey(c.SqlColumn))
                {
                    if (es != null && es.ByName.ContainsKey(c.SqlColumn))
                        warnings.Add($"Column [{c.SqlColumn}] exists in both [{bs.Name}] and [{es.Name}] : loaded into the base table.");
                    c.InExt = false;
                }

            var baseCols = t.Columns.Where(c => !c.InExt).ToDictionary(c => c.SqlColumn, StringComparer.OrdinalIgnoreCase);
            var extCols = t.Columns.Where(c => c.InExt).ToDictionary(c => c.SqlColumn, StringComparer.OrdinalIgnoreCase);
            foreach (ImportColumn c in t.Columns)
                if (!(c.InExt ? es : bs)?.ByName.ContainsKey(c.SqlColumn) ?? true)
                    warnings.Add($"Column [{c.SqlColumn}] not found in the destination table : not imported.");

            List<Target> baseTargets = BuildTargets(t, tm, bs, name => baseCols.GetValueOrDefault(name), warnings);
            // $ext rows : primary key columns take the same source as in the base table
            List<Target> extTargets = es == null ? null
                : BuildTargets(t, tm, es, name => extCols.GetValueOrDefault(name) ?? (bs.ClusteredKey.Contains(name, StringComparer.OrdinalIgnoreCase) ? baseCols.GetValueOrDefault(name) : null), warnings);
            foreach (string k in bs.ClusteredKey)
                if (!baseTargets.Any(x => x.SrcField >= 0 && string.Equals(x.Col.Name, k, StringComparison.OrdinalIgnoreCase)))
                    throw new InvalidOperationException($"primary key column [{k}] is not mapped : the table is skipped.");

            int threshold = plan.Options.IdxDisableMinRecords == 0 ? 10000 : plan.Options.IdxDisableMinRecords;
            bool disableIdx = threshold > 0 && t.ExpectedRows >= threshold;
            try
            {
                // Indexes first : SIFT views (schema bound) make TRUNCATE fail, and a DELETE fallback is much cheaper without them
                if (disableIdx)
                {
                    w.Status = WorkerStatus.Rebuilding;
                    tres["indexesDisabled"] = SqlIndexes.Disable(plan.ConnectionString, bs.Name) + (es == null ? 0 : SqlIndexes.Disable(plan.ConnectionString, es.Name));
                }
                if (plan.Options.DeleteData)
                {
                    w.Status = WorkerStatus.Truncating;
                    Truncate(cn, bs.Name);
                    if (es != null) Truncate(cn, es.Name);
                    tres["truncated"] = true;
                }

                long tableRows = 0;
                bool ordered = true; // clustered key order hints, dropped for the rest of the table once SQL refuses them
                var chains = new Dictionary<int, TableDictState>(); // field no -> tabledict state of the current chain
                foreach (string file in t.Files)
                {
                    Cts.Token.ThrowIfCancellationRequested();
                    w.File = file;
                    long size = entries.TryGetValue(file, out var e) ? e.size : 0;
                    w.ChunkBytes = 0;
                    try
                    {
                        int rows = ImportChunk(w, t, tm, cn, file, size, bs, es, baseTargets, extTargets, tableRows, chains, ref ordered, warnings);
                        tableRows += rows;
                        fileResults.Add(FileResult(t, file, rows, "imported", ""));
                    }
                    catch (Exception ex) when (!(ex is OperationCanceledException))
                    {
                        string msg = $"Table {t.SrcName}, file {file} : {Flatten(ex)}";
                        AddError(t.SrcName, file, msg);
                        fileResults.Add(FileResult(t, file, 0, "error", msg));
                        chains.Clear(); // the next chunk replays its chain if it needs it
                    }
                    done.Add(file);
                    // Whole chunk counted once processed, committed or failed : the batches only counted their share
                    Interlocked.Add(ref BytesCompressed, size - w.ChunkBytes);
                }
            }
            finally
            {
                // Always, also after a failed chunk or a cancel : until rebuilt the table has no secondary index at all
                if (disableIdx)
                {
                    w.Status = WorkerStatus.Rebuilding;
                    tres["indexesStillDisabled"] = SqlIndexes.Rebuild(plan.ConnectionString, bs.Name) + (es == null ? 0 : SqlIndexes.Rebuild(plan.ConnectionString, es.Name));
                }
            }
        }

        static JsonObject FileResult(ImportTable t, string file, int rows, string status, string message) =>
            new JsonObject { ["file"] = file, ["srcId"] = t.SrcId, ["table"] = t.SrcName, ["rows"] = rows, ["status"] = status, ["message"] = message };

        static void Truncate(SqlConnection cn, string table)
        {
            // TRUNCATE is refused on a table referenced by a schema bound (SIFT) view : DELETE then
            try { SqlUtil.Exec(cn, "TRUNCATE TABLE " + SqlUtil.Q(table)); }
            catch (SqlException) { SqlUtil.Exec(cn, "DELETE FROM " + SqlUtil.Q(table)); }
        }
        #endregion

        #region Chunk
        /// <summary>Decoded columns of one chunk, decoded once and cached ; sources of the modifiers pulled first.</summary>
        sealed class ChunkDecoder
        {
            readonly ImportJob job;
            readonly TableMeta tm;
            readonly FileMeta fm;
            readonly Dictionary<int, ChunkColumn> columns;
            readonly Dictionary<int, TableDictState> chains;
            readonly Dictionary<int, Array> cache = new Dictionary<int, Array>();
            public readonly int Rows;

            public ChunkDecoder(ImportJob job, TableMeta tm, FileMeta fm, byte[] raw, Dictionary<int, TableDictState> chains)
            {
                this.job = job; this.tm = tm; this.fm = fm; this.chains = chains;
                (Rows, columns) = Carc.ReadColumnFile(raw, fm.Entry);
                if (Rows != fm.Rows) throw new InvalidDataException($"columns.json holds {Rows} rows, carc.json {fm.Rows}.");
            }

            public bool Has(int field) => columns.ContainsKey(field);

            public Array Get(int field)
            {
                if (cache.TryGetValue(field, out Array a)) return a;
                if (!tm.Fields.TryGetValue(field, out FieldMeta f)) throw new InvalidDataException($"field {field} is not described in carc.json.");
                if (!columns.TryGetValue(field, out ChunkColumn c)) return cache[field] = Carc.NewArray(f.Kind, Rows); // all empty
                GlobalDict g = c.Codec == "global" ? job.Dict(f.Dict) ?? throw new InvalidDataException($"field {field} : dictionary \"{f.Dict}\" not found.") : null;
                TableDictState td = c.Codec == "tabledict" ? job.ChainState(tm, fm, field, chains) : null;
                if (c.SameAs != 0)
                {
                    if (f.Kind == Kind.Blob || f.Kind == Kind.Ref) throw new InvalidDataException($"field {field} : sameAs is not allowed on {f.Kind}.");
                    ReadOnlySpan<byte> flags = c.Data.AsSpan(0, Rows);
                    Array own = Carc.Decode(c.Data.AsSpan(Rows), f.Kind, c.Codec, Carc.CountOwn(flags), g, td);
                    a = Carc.MergeSameAs(flags, Source(c.SameAs, field, "sameAs"), own, f.Kind);
                }
                else a = Carc.Decode(c.Data, f.Kind, c.Codec, Rows, g, td);
                if (td != null) td.LastChunk = fm.Chunk;
                if (c.DiffOf != 0)
                {
                    if (f.Kind != Kind.Dec) throw new InvalidDataException($"field {field} : diffOf is only allowed on dec.");
                    var d = (decimal[])a;
                    var src = (decimal[])Source(c.DiffOf, field, "diffOf");
                    for (int i = 0; i < Rows; i++) d[i] += src[i];
                }
                return cache[field] = a;
            }

            Array Source(int source, int field, string what)
            {
                if (!columns.ContainsKey(source)) throw new InvalidDataException($"field {field} : {what} source {source} is missing from the chunk.");
                return Get(source);
            }
        }

        /// <summary>
        /// tabledict state of <paramref name="field"/> for chunk <paramref name="fm"/> : the current chain's state, rebuilt by
        /// replaying the chain's earlier chunks when the import joins it in the middle (partial import, failed chunk).
        /// </summary>
        TableDictState ChainState(TableMeta tm, FileMeta fm, int field, Dictionary<int, TableDictState> chains)
        {
            List<FileMeta> all = filesByTable[fm.Table];
            int pos = all.IndexOf(fm);
            int start = pos;
            while (start > 0 && Continues(all[start - 1], all[start])) start--;
            if (!chains.TryGetValue(field, out TableDictState st) || st.ChainStart != all[start].Chunk || st.LastChunk >= fm.Chunk)
                chains[field] = st = new TableDictState { ChainStart = all[start].Chunk };
            // Earlier chunks of the chain this state has not seen yet : only their headers are read
            for (int i = start; i < pos; i++)
            {
                if (all[i].Chunk <= st.LastChunk) continue;
                byte[] raw = ReadPacked(all[i].Entry, all[i].Compression, all[i].Md5);
                var (rows, cols) = Carc.ReadColumnFile(raw, all[i].Entry);
                if (cols.TryGetValue(field, out ChunkColumn c))
                {
                    if (c.Codec != "tabledict") throw new InvalidDataException($"field {field} : chunk {all[i].Chunk} is not tabledict, the chain cannot be replayed.");
                    Carc.FeedTableDict(c.Data, c.SameAs != 0 ? rows : 0, st);
                }
                st.LastChunk = all[i].Chunk;
            }
            return st;
        }

        int ImportChunk(Worker w, ImportTable t, TableMeta tm, SqlConnection cn, string file, long size, SqlTableSchema bs, SqlTableSchema es,
            List<Target> baseTargets, List<Target> extTargets, long tableRowsBefore, Dictionary<int, TableDictState> chains, ref bool ordered, JsonArray warnings)
        {
            w.Status = WorkerStatus.Decompressing;
            if (!files.TryGetValue(file, out FileMeta fm)) throw new InvalidDataException("file not described in carc.json.");
            List<(int start, int count)> ranges = SelectedRows(fm);
            int rows = ranges.Sum(r => r.count);
            if (rows == 0) return 0;

            var chunk = new ChunkDecoder(this, tm, fm, ReadPacked(file, fm.Compression, fm.Md5), chains);
            var arrays = new Dictionary<int, Array>();
            foreach (Target x in extTargets == null ? baseTargets : baseTargets.Concat(extTargets))
                if (x.SrcField >= 0 && !arrays.ContainsKey(x.SrcField))
                    arrays[x.SrcField] = chunk.Get(x.SrcField);
            // Rows of the entity, in chunk order (the runs are sorted by primary key inside each entity)
            var rowIndex = new int[rows];
            int k = 0;
            foreach (var (start, count) in ranges)
                for (int r = 0; r < count; r++) rowIndex[k++] = start + r;

            // Progress while the base table bulk copy runs (the $ext copy follows, same rows) : the counters move with
            // the batches loaded, and the rows a failed chunk had counted are taken back after its rollback.
            long counted = 0;
            void Progress(long copied)
            {
                long d = copied - counted;
                counted = copied;
                Interlocked.Add(ref RecordsDone, d);
                Interlocked.Add(ref w.RecordsDone, d);
                if (t.ExpectedRows > 0) w.Pct = (int)Math.Min(100, (tableRowsBefore + copied) * 100 / t.ExpectedRows);
                long b = rows > 0 ? size * copied / rows : 0;
                if (b > w.ChunkBytes)
                {
                    Interlocked.Add(ref BytesCompressed, b - w.ChunkBytes);
                    w.ChunkBytes = b;
                }
            }

            while (true)
            {
                w.Status = WorkerStatus.Importing;
                try
                {
                    // One transaction per chunk (base + $ext) : a failed chunk does not roll back the previous ones
                    using (SqlTransaction tx = cn.BeginTransaction())
                    {
                        Bulk(cn, tx, bs.Name, baseTargets, arrays, rowIndex, ordered ? bs.ClusteredKey : null, Progress, () => w.Status = WorkerStatus.Committing);
                        if (es != null) Bulk(cn, tx, es.Name, extTargets, arrays, rowIndex, ordered ? es.ClusteredKey : null);
                        tx.Commit();
                    }
                    break;
                }
                catch (Exception ex) when (ordered && IsSortOrderError(ex))
                {
                    // Rows not in the destination key order (other collation...) : the chunk again, SQL sorting it
                    Progress(0);
                    ordered = false;
                    warnings.Add($"Rows not in the key order of the destination table : loaded unsorted ({Flatten(ex)}).");
                }
                catch
                {
                    Progress(0);
                    throw;
                }
            }
            Progress(rows);
            return rows;
        }

        // Progress step only. No BatchSize : one bulk load per chunk. 10k-row batches made 100 bulk statements per chunk,
        // each after the first into a non-empty table (no empty-table fast path, enabled indexes maintained per batch).
        const int NotifyRows = 10000;

        static bool IsSortOrderError(Exception ex)
        {
            for (Exception i = ex; i != null; i = i.InnerException)
                if (i is SqlException se && se.Number == 4819) return true; // "bulk data stream was incorrectly specified as sorted"
            return false;
        }

        static void Bulk(SqlConnection cn, SqlTransaction tx, string table, List<Target> targets, Dictionary<int, Array> arrays, int[] rowIndex,
            List<string> orderKey, Action<long> progress = null, Action sent = null)
        {
            if (rowIndex.Length == 0 || targets.Count == 0) return;
            var getters = targets.Select(x => x.Getter(arrays)).ToArray();
            using (var bulk = new SqlBulkCopy(cn, SqlBulkCopyOptions.KeepIdentity | SqlBulkCopyOptions.TableLock, tx))
            {
                bulk.DestinationTableName = SqlUtil.Q(table);
                bulk.BulkCopyTimeout = 0;
                for (int i = 0; i < targets.Count; i++) bulk.ColumnMappings.Add(i, targets[i].Col.Name);
                // Rows come in primary key order : hinted, SQL skips the sort and inserts rows as they come
                if (orderKey != null)
                    foreach (string k in orderKey)
                        if (targets.Any(x => string.Equals(x.Col.Name, k, StringComparison.OrdinalIgnoreCase)))
                            bulk.ColumnOrderHints.Add(k, SortOrder.Ascending);
                if (progress != null)
                {
                    bulk.NotifyAfter = NotifyRows;
                    bulk.SqlRowsCopied += (_, e) => progress(e.RowsCopied);
                }
                try { bulk.WriteToServer(new ColumnarReader(targets, getters, rowIndex, sent)); }
                catch (Exception ex)
                {
                    throw new InvalidOperationException($"bulk copy into [{table}] failed : {ex.Message}", ex);
                }
            }
        }
        #endregion

        #region Column mapping
        /// <summary>One destination column fed by the bulk copy.</summary>
        sealed class Target
        {
            public SqlColumnInfo Col;
            public int SrcField = -1;             // archive field no, -1 = constant
            public Kind SrcKind;
            public Func<object, object> Convert;  // CARC value -> destination value
            public object Constant;
            public bool NewGuid;

            public Func<int, object> Getter(Dictionary<int, Array> arrays)
            {
                if (NewGuid) return _ => Guid.NewGuid();
                if (SrcField < 0) return _ => Constant;
                Array a = arrays[SrcField];
                return i => Convert(a.GetValue(i));
            }
        }

        List<Target> BuildTargets(ImportTable t, TableMeta tm, SqlTableSchema s, Func<string, ImportColumn> planFor, JsonArray warnings)
        {
            var list = new List<Target>();
            bool isBase = s.Name == t.SqlTable;
            foreach (SqlColumnInfo col in s.Columns.Where(c => !c.Skip))
            {
                ImportColumn pc = planFor(col.Name);
                var x = new Target { Col = col };
                if (pc?.SrcFieldNo != null)
                {
                    if (!tm.Fields.TryGetValue(pc.SrcFieldNo.Value, out FieldMeta f))
                        warnings.Add($"Field {pc.SrcFieldNo} is not in the archive (or masked, or of an unknown kind) : [{col.Name}] gets its default value.");
                    else if ((x.Convert = Conversion(f.Kind, col, pc.DateFormula || f.DateFormula, pc.BcCompressed)) == null)
                        warnings.Add($"Field {pc.SrcFieldNo} ({f.Kind}) cannot be converted to [{col.Name}] ({col.TypeName}) by the native engine : default value used.");
                    else
                    {
                        x.SrcField = f.No;
                        x.SrcKind = f.Kind;
                    }
                }
                if (x.SrcField < 0)
                {
                    if (pc?.Fill == "now") x.Constant = DateTime.UtcNow;
                    else if (pc?.Fill == "user") x.Constant = Guid.TryParse(pc.FillValue, out Guid g) ? g : Guid.Empty;
                    else if (col.Nullable || col.HasDefault || col.IsIdentity) continue; // SQL fills it (NULL / DEFAULT / IDENTITY)
                    else if (isBase && col.Name == "$systemId" && col.Kind == SqlKind.Guid) x.NewGuid = true;
                    else x.Constant = col.DefaultValue(); // BC columns are NOT NULL without DEFAULT
                }
                list.Add(x);
            }
            return list;
        }

        /// <summary>CARC value (kind array element) -> destination column value, null when the types are not compatible.</summary>
        static Func<object, object> Conversion(Kind src, SqlColumnInfo dst, bool dateFormula = false, bool bcCompressed = true)
        {
            switch (dst.Kind)
            {
                case SqlKind.Int32:
                    if (src == Kind.I32) return v => v;
                    if (src == Kind.Bool) return v => (int)(byte)v;
                    break;
                case SqlKind.Int64:
                    if (src == Kind.I64) return v => v;
                    if (src == Kind.I32) return v => (long)(int)v;
                    break;
                case SqlKind.Int16:
                    if (src == Kind.Bool) return v => (short)(byte)v;
                    break;
                case SqlKind.Byte:
                    if (src == Kind.Bool) return v => v;
                    break;
                case SqlKind.Bit:
                    if (src == Kind.Bool) return v => (byte)v != 0;
                    break;
                case SqlKind.Decimal:
                    if (src == Kind.Dec) return v => v;
                    if (src == Kind.I32) return v => (decimal)(int)v;
                    if (src == Kind.I64) return v => (decimal)(long)v;
                    break;
                case SqlKind.DateTime:
                    if (src == Kind.Date) return v => Carc.DateToSql((int)v);
                    if (src == Kind.Time) return v => Carc.TimeToSql((int)v);
                    if (src == Kind.DateTime) return v => Carc.DateTimeToSql((long)v);
                    break;
                case SqlKind.Guid:
                    if (src == Kind.Guid) return v => v;
                    break;
                case SqlKind.String:
                    // DateFormula : the archive holds Format(DF, 0, 9) ("CM+1D"), BC reads only its own stored form
                    if (src == Kind.Text && dateFormula) return v => Carc.DateFormulaToSql((string)v);
                    if (src == Kind.Text)
                    {
                        int max = dst.MaxChars;
                        return max <= 0 ? (v => v) : (v => { var s = (string)v; return s.Length <= max ? s : s.Substring(0, max); });
                    }
                    break;
                case SqlKind.Binary:
                    // BLOB content -> BC's stored form, depending on destination field compression setting
                    if (src == Kind.Blob && !dst.IsBoundedBinary)
                        return v =>
                        {
                            byte[] content = (byte[])v;
                            if (content.Length == 0)
                                return dst.Nullable ? DBNull.Value : content;
                            return bcCompressed ? DeflateBlob(content) : content;
                        };
                    // RecordID : CARC ref holds BC's own binary form, copied as is ; empty = BC's empty RecordID (6 zero bytes)
                    if (src == Kind.Ref)
                        return v => ((byte[])v).Length == 0 ? EmptyRecordId : v;
                    break;
            }
            return null;
        }

        /// <summary>Header BC puts in front of a stored BLOB, raw deflate follows (same rule as the legacy bulk importer).</summary>
        static readonly byte[] BlobMagic = { 2, 69, 125, 91 };
        static readonly byte[] EmptyRecordId = new byte[6];

        static byte[] DeflateBlob(byte[] content)
        {
            var ms = new MemoryStream(content.Length / 2 + 16);
            ms.Write(BlobMagic);
            using (var d = new DeflateStream(ms, CompressionLevel.Optimal, true)) d.Write(content);
            return ms.ToArray();
        }

        /// <summary>IDataReader over the decoded column arrays : Read advances over the selected rows, GetValue projects them.</summary>
        sealed class ColumnarReader : IDataReader
        {
            readonly List<Target> targets;
            readonly Func<int, object>[] getters;
            readonly int[] rowIndex;
            readonly Action sent; // called once the last row is read
            int pos = -1;

            public ColumnarReader(List<Target> targets, Func<int, object>[] getters, int[] rowIndex, Action sent)
            { this.targets = targets; this.getters = getters; this.rowIndex = rowIndex; this.sent = sent; }

            public int FieldCount => targets.Count;
            public bool Read()
            {
                if (++pos < rowIndex.Length) return true;
                sent?.Invoke();
                return false;
            }
            public object GetValue(int i) => getters[i](rowIndex[pos]);
            public bool IsDBNull(int i) => GetValue(i) == DBNull.Value;
            public string GetName(int i) => targets[i].Col.Name;
            public int GetOrdinal(string name) => targets.FindIndex(x => string.Equals(x.Col.Name, name, StringComparison.OrdinalIgnoreCase));
            public object this[int i] => GetValue(i);
            public object this[string name] => GetValue(GetOrdinal(name));
            public int GetValues(object[] values) { int n = Math.Min(values.Length, FieldCount); for (int i = 0; i < n; i++) values[i] = GetValue(i); return n; }
            public Type GetFieldType(int i) => typeof(object);
            public string GetDataTypeName(int i) => targets[i].Col.TypeName;
            public bool GetBoolean(int i) => (bool)GetValue(i);
            public byte GetByte(int i) => (byte)GetValue(i);
            public char GetChar(int i) => throw new NotSupportedException();
            public long GetBytes(int i, long fieldOffset, byte[] buffer, int bufferoffset, int length) => throw new NotSupportedException();
            public long GetChars(int i, long fieldoffset, char[] buffer, int bufferoffset, int length) => throw new NotSupportedException();
            public IDataReader GetData(int i) => throw new NotSupportedException();
            public DateTime GetDateTime(int i) => (DateTime)GetValue(i);
            public decimal GetDecimal(int i) => (decimal)GetValue(i);
            public double GetDouble(int i) => throw new NotSupportedException();
            public float GetFloat(int i) => throw new NotSupportedException();
            public Guid GetGuid(int i) => (Guid)GetValue(i);
            public short GetInt16(int i) => (short)GetValue(i);
            public int GetInt32(int i) => (int)GetValue(i);
            public long GetInt64(int i) => (long)GetValue(i);
            public string GetString(int i) => (string)GetValue(i);
            public int Depth => 0;
            public bool IsClosed => pos >= rowIndex.Length;
            public int RecordsAffected => -1;
            public void Close() { }
            public DataTable GetSchemaTable() => null;
            public bool NextResult() => false;
            public void Dispose() { }
        }
        #endregion
    }
}
