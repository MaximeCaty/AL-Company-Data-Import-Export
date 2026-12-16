# BCBulkInsertHelper — Pipou.Native CARC import engine

On-prem add-in used by *Company Import-Export* (ECA Tools): `Pipou.Native.Engine`, the only type AL sees — native
import: CARC archive → SQL (`SqlBulkCopy`), on its own worker threads. Driven by codeunit 51050
`TOO Pipou Native Bridge`. Archives are written by the AL engine only (no native export).

The archive format is specified in [`ECA Tools/Company Import-Export/CARC.md`](../../Company%20Import-Export/CARC.md).

## Build / deploy

```
dotnet build -c Release                                  # net8.0 (BC 27 NST runs on .NET 8)
dotnet run -c Release --project ..\CARCNativeCheck      # offline check of the CARC reader (CARC.md §11 test vectors)
```

Copy `bin\Release\net8.0\BCBulkInsertHelper.dll` to:
- the service `Add-ins` folder (restart the NST), and
- `ECA Tools\.netpackages\` (AL compile symbols).

Runtime dependencies are the ones the NST already loads: `Microsoft.Data.SqlClient` (service folder), `ZstdNet.dll` +
native `libzstd.dll`. `bsc.exe` (Add-ins folder) only for archives holding `bsc` chunks.

## AL ↔ engine

| Call | Notes |
|---|---|
| `StartImport(planJson, Stream)` → jobId | the CARC TAR (packed by AL from the archive records) is copied to a temp file, then non-blocking |
| `GetStatus(jobId)` | polled every 500 ms; `state` = running / done / failed / cancelled / unknown |
| `GetResult(jobId)` | blocks until the job is over; drops the job |
| `Cancel(jobId)` | workers stop at the next chunk; drops a finished job |

Plan: connection string, options (threads, truncate, index threshold, bsc path), `entity` (the CARC entity = company
to import), tables with their SQL names, chunk entries (chunk order) and column mapping. Jobs live in a static registry
(NST process); a finished job nobody polls for 30 min is dropped with its temp file.

## Reader (`Pipou/Codec.cs`, `Pipou/ImportJob.cs`)

- Every CARC codec and modifier is decoded (`plain`, `varint`, `delta`, `planes`, `front`, `dict`, `global`,
  `tabledict`, `sameAs`, `diffOf`), whatever the AL writer emits today.
- One worker owns all the chunks of a table, in chunk order: the bulk copy holds `TableLock` and loads sorted rows.
  A `tabledict` chain joined in the middle (partial import, failed chunk) is replayed from its first chunk.
- Table extension fields (`Name$appid`) go where the catalog has them: base table (BC29+) or `$ext` companion table
  (before), resolved per column from `sys.columns` — no platform version switch.
- Secondary indexes and SIFT views of big tables are disabled before the load and rebuilt after it (`SqlIndexes`).
- Only the rows of the plan's entity are loaded (CARC.md §3.2); shared tables load all their rows.
- CARC values → SQL: date / time / datetime as BC stores them (closing date at 23:59:59, time on 1753-01-01), BLOB
  content deflated with BC's `02 45 7D 5B` header.
- RecordID (CARC kind `ref`): BC's own binary form, copied as is into the varbinary column (empty = 6 zero bytes).
  Layout, written by `TOO CARC Codec`.WriteRef: int32 table no, per primary key field a uint16 NavType code + the
  value as AL `OutStream.Write` writes it, then `00 00`.

## Known limits

- System tables (tenant media) are not loaded by the native engine: the AL import runs after it for what is left.
