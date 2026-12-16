# AL Company Data Import / Export

[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue.svg)](LICENSE.md)
[![Latest release](https://img.shields.io/github/v/release/MaximeCaty/AL-Company-Data-Import-Export?label=release)](https://github.com/MaximeCaty/AL-Company-Data-Import-Export/releases)
[![Business Central 23.0+](https://img.shields.io/badge/Business%20Central-23.0%2B-0078D4.svg)](#install)
[![Cloud & On-Premise](https://img.shields.io/badge/target-Cloud%20%7C%20OnPrem-green.svg)](#5-saas-vs-on-premise)

**Copy companies between Business Central environments — any version, any schema.**
Export a company to a compressed archive, import it into another instance: different BC version, different extensions, different tenant. Compatible On-premise or SaaS.

The modern replacement for NAV's *"Import / Export Data File"* — without the frozen client, the all-or-nothing rollback, or the failure on the first schema difference.

<img src="AL-Company-Data-Import-Export/Images/AL-Export-UI.png" alt="Assisted company data export wizard" width="100%"/>

**8.6 million records · 45 GB mdf database → 166 MB archive → imported in 5 minutes.** *(on-premise, 4 threads — full numbers in [Performance](#4-performance))*

- **Pick what you copy** — per-table selection, with or without logs, archives, global data, system fields.
- **Schema mismatch is handled** — tables and fields are auto-matched across versions; you review and override the mapping before import.
- **Nothing freezes** — multithreaded, progress per thread, errors logged and skipped instead of rolling back everything.
- **Small archives** — highly efficient data codec and compression, make archive tiny and fast to process - see archive format : [CARC file format](https://github.com/MaximeCaty/CARC-File-Format)

## Install

1. Download the `.app` from **[Releases](https://github.com/MaximeCaty/AL-Company-Data-Import-Export/releases)** — SaaS or On-Premise version.
2. On-premise: optionally add the SQL bulk-insert DLL and the compressor executables for ~3× faster imports and ~40% smaller files → [On-Premise setup](#on-premise-setup).
3. In the web client, search **"Assisted company data export"** / **"Assisted company data import"**.

Requires Business Central **23.0 or later**.

## Whats new in V3

> ⚠️ V3 can not import archive built with older version. If you need to import older archive format, please install the matching release version from this repository.

- Support several companies in one archive
- Support BC 29 direct sql import for OnPrem (no companion tables)
- Include User-related system tables such as permissions and personalizations
- New archive data format : [CARC file format](https://github.com/MaximeCaty/CARC-File-Format), open spec any tool can read or write
   - Per column codecs (VarInt, Delta, Front coding, Same As) reduce raw data length up to 25%
   - New container format : cpio instead of TAR, 512 bytes alignment reduced to 4 bytes
- Dictionaries reworked : foreign-key dictionaries built in parallel with no extra table read
    - New per-chunk dictionary also covers any repeated text column
- SaaS compatible zStd compression in pure AL (5-10% gain over gzip)
- One compression level to pick (Fast / Medium / High) : only High is OnPrem-only
- Faster export, Faster On-Prem import
- Bug fixs : JS uploader (for archive >350MB), license restricted table issue

## Contents

1. [How to use](#1-how-to-use)
2. [Why not the legacy NAV tool](#2-why-not-the-legacy-nav-tool)
3. [Screenshots](#3-screenshots)
4. [Performance](#4-performance)
5. [SaaS vs On-Premise](#5-saas-vs-on-premise)
6. [Installation details](#6-installation-details)
7. [Archive format internals](#7-archive-format-internals)
8. [License & feedback](#8-license--feedback)

---

## 1. How to use

### Export

Search for the page **"Assisted company data export"**:

1. Select companies to export
2. Choose the data scope: classified data, system fields, include global data / logs / archives
3. Review the list of tables included. Remove tables manually if you want
4. Pick the compression level or leave the default **Medium** — see [Compression modes](#compression-modes)
5. Review the summary and start

> 💡 Use at most **2 threads** when the service is in use — exporting competes with your users for performance.

### Import

1. Upload an archive — the system reads its metadata and prepares the import
2. Select source and destination company to import
3. Review the table list and the matching (see mapping screenshot below)
4. Review the summary and start

Same advice: 2 threads max on a live instance.

**Table & field mapping.** At step 3 you can change any table mapping with the column *Matched Table ID*. Drill down on the *No. fields* column to adjust field mapping for a table.
- ⚠️ **Partial** — some fields are not mapped to the destination table.
- ⛔ **Missing** — the table is not mapped to any destination table.

Progress shows either in a foreground dialog or on a separate page listing every thread, with an action to stop all threads.

> 💡 V3 can not import archive built with older version. If you need to import older archive format, please install the matching release version from this repository.

---

## 2. Why not the legacy NAV tool

If you ever watched NAV's *Export Data* lock a client for an hour and then roll back on one bad field — this is for you.

| | Legacy NAV "Import / Export Data File" | This extension |
|---|---|---|
| Data selection | Whole database, global data Y/N | ✅ Per table, per scope |
| Schema differences | ❌ Fails on the first mismatch | ✅ Auto-match + manual mapping |
| Client during the run | ❌ Frozen | ✅ Assisted setup, per-thread progress |
| Error in the data | ❌ Full rollback | ✅ Logged, continues with the next chunk |
| Threads | ❌ Single | ✅ Multithreaded |
| Archive size | No compression - plain rows binary data from SQL | ✅ Column-oriented + shared dictionaries + frontier compression |
| Several companies in one archive | ✅ | ✅ |

<table>
<tr>
<th>NAV — Export Data File</th>
<th>This extension — Assisted export</th>
</tr>
<tr>
<td><img src="AL-Company-Data-Import-Export/Images/NavExportData.png" alt="Legacy NAV Export Data File form" width="100%"/></td>
<td><img src="AL-Company-Data-Import-Export/Images/AL-Export-UI.png" alt="Assisted company data export wizard" width="80%"/></td>
</tr>
</table>

---

## 3. Screenshots

<img src="AL-Company-Data-Import-Export/Images/AL-Import-Match.png" alt="Import wizard — table matching step with Matched Table ID column and mapping status" width="75%"/>

*Import step 3: every source table matched to a destination table. Override the mapping per table, drill down to remap fields.*

<img src="AL-Company-Data-Import-Export/Images/AL-Import-Progress-Page.png" alt="Import progress page listing each thread" width="75%"/>

*Import progress per thread, with a stop-all action, displayed if the foreground dialog is closed.*

---

## 4. Performance

Version 3.0.0.0, 4 threads, compression medium, default format

| | Cronus W1 (BC 23) | Real company |
|---|---|---|
| Database size (MDF) | 1 GB | 45 GB |
| Tables with data | 548 | 365 |
| Records | 43 783 | 8 662 740 |
| **Export** | 3.6 s | 4 min |
| **Archive size**  | 2.68 MB | 166 MB  (with system fields) |
| **Import**\* (native AL) | 7.2 s | 49 min |
| **Import**\* (OnPrem DLL) | 0.8 s | 5 min |

\* duration of archive upload and creating new empty company are not in import measurement

<details>
<summary>Compared v3 with v2</summary>

| | Cronus W1 | Real company |
|---|---|---|
| Export duration | 4.1 s → 3.6 s (−13%) | 6 min → 4 min (−33%) |
| Archive size (medium) | 3.2 MB → 2.68 MB (−19%) | 252 MB → 163 MB (−35%) |
| Archive size (on-prem high) | 2.8 MB → 2.67 MB (−8%) | 220 MB → 166 MB (−24%) |
| Import duration (SaaS) | 7.8 S → 7.2 S (-8%) | unchanged |
| Import duration (OnPrem DLL) | 7.0 s → 0.8 s (−90%) | 14 min → 5 min (−65%) |

</details>

<details>
<summary>Compared v2 with v1</summary>

| | Cronus W1 | Real company |
|---|---|---|
| Export duration | 4.4 s → 4.1 s (−6%) | 12 min → 6 min (−50%) |
| Archive size (GZip) | 3.5 MB → 3.2 MB (−8%) | 357 MB → 252 MB (−30%) |
| Archive size (on-prem max) | — → 2.8 MB (−20%) | — → 220 MB (−43%) |
| Import duration | 9.3 s → 7.8 s (−16%) | 53 min → 49 min (−7.5%) |
| Import duration (OnPrem DLL) | 8.3 s → 7.0 s (−15%) | 17 min → 14 min (−17%) |

</details>

---

## 5. SaaS vs On-Premise

Everything works on both. When exporting from OnPremise you may select a data format to use :
> 💡 On-premise can use DLL and external compressors for faster and smaller archive, which SaaS cannot import.

| | Cloud format | OnPrem-Only format |
|---|---|---|
| Compression | GZip & zStd fast | zStd high + libbsc, ~15% smaller  |
| Import speed | Native AL, very slow on large tables | SQL bulk insert via DLL — 3-5× faster |
| System fields (`SystemCreatedAt/By`, `SystemModifiedAt/By`) | Original values losts | Original values restored via SQL |

---

## 6. Installation details

Both `.app` files and the on-premise DLL / compressor bundle are on the [Releases](https://github.com/MaximeCaty/AL-Company-Data-Import-Export/releases) page.

### On-Premise setup

1. Allow writes inside `TryFunction` on the service instance:
   ```powershell
   Set-NAVServerConfiguration -ServerInstance <Instance> -KeyName DisableWriteInsideTryFunctions -KeyValue false
   ```
2. **BC 27+** — allow the app to reach the DLL and compressor executables:
   ```powershell
   Set-NAVServerConfiguration -ServerInstance <Instance> -KeyName EnforceUserPathForAlFileOperations -KeyValue false
   ```
3. Copy the DLLs from [`AL Company Export-Import/.netpackages/`](AL-Company-Data-Import-Export/AL%20Company%20Export-Import/.netpackages/) (also in the release zip) into the Business Central `Service/Add-ins` folder.
4. Restart the service instance.
5. Publish the app.

Source of the DLL under [`BCBulkInsertHelper DLL/`](BCBulkInsertHelper%20DLL/).

**❗ Recommended for smaller archives:** put `bsc.exe` in the same `Add-ins` folder. The app uses them automatically when present, available in the release zip; originals:
- [libbsc by Ilya Grebnov](https://github.com/IlyaGrebnov/libbsc/releases/tag/v3.3.12)

### Cloud

Upload the SaaS `.app` from Releases. No DLL, no compressor executables — nothing else to do.

To build it yourself from source, two edits in [`app.json`](AL-Company-Data-Import-Export/AL%20Company%20Export-Import/app.json):

1. Remove the `ONPREM` preprocessor symbol:
   ```json
   "preprocessorSymbols": [
     "ONPREM"   <- remove
   ]
   ```
2. Set `"target": "Cloud"`.

That's it — the extension compiles for SaaS.

---

## 7. Archive format internals

How data is laid out inside the archive. Not needed to use the tool — read on if you're curious why the files are small.

### Compression modes

The export wizard asks for one thing only: a **compression level**. Each level sets the algorithm and the encoding options behind it.

| Level | Algorithm | Column-oriented | Dictionaries | Column codecs | Table max chunk | Importable on |
|---|---|---|---|---|---|---|
| **Fast** | GZip | ✅ | ✅ | ✅ | 200 MB | SaaS & On-Premise |
| **Medium** (default) | zStandard \* | ✅ | ✅ | ✅ | 200 MB | SaaS & On-Premise |
| **High** | zStandard 19 → libbsc \** | ✅ | ✅ | ✅ | 150 MB | ⚠ On-Premise only |

\* zStandard level 15 when exporting from On-Premise (DotNet), pure-AL zStandard "fast" when exporting from SaaS — same frames, readable everywhere  
\** zStandard level 19 for small files (< 256 KB), then libbsc for larger ones. libbsc is an executable, so **High** is only offered on On-Premise and the wizard warns that the archive cannot be imported online

Files below 256 bytes are stored uncompressed at every level.

System fields (`SystemCreatedAt/By`, `SystemModifiedAt/By`) are included by default when exporting from On-Premise, at every level. Only the On-Premise SQL import restores them; any other import skips them.

<details>
<summary><b>Manual format</b></summary>

Tick **"Set the format manually"** to choose each option yourself instead of a level. Unticking it brings the level back and resets every option to that level's preset.

| Option | Values |
|---|---|
| Compression method | None, GZip, zStandard — plus libbsc and Auto (zStandard → libbsc) on On-Premise |
| zStandard level | Fast / Medium / High (12 / 15 / 19 on On-Premise) — shown when the method uses zStandard |
| Include audit fields | System fields exported or not |
| Enable dictionary generation | Foreign-key dictionaries, see *Dictionaries* below |
| Enable column codecs | VarInt, Delta, Front coding, Table dictionary, Same As. Off: every column is written in its plain layout — export ~4% faster, archive ~15% larger |
| Max. chunk size | 50 – 200 MB |
| Max. allowed blob size | 5 – 50 MB, larger blobs are exported empty |

A "Cloud compatible" indicator tells whether the resulting archive can be imported on SaaS (anything but libbsc).

</details>

## 8. Archive structure

Archive are cpio files ("newc" format) that contains metadata as JSON, table data as compressed binaries, and dictionnary binaries illustrated by the following.

```
archive.carc                         outer cpio container
├── chunks/18-Customer-1.col.zst     one chunk of table 18, compressed as a whole
│     └── (after decompression)      inner cpio = column file
│         ├── columns.json           rows + one line per column: field, entry, codec, modifier
│         ├── F1                     column bytes with codec layout over values
│         └── F3 …
├── dicts/3.bin.zst                  archive dictionary, compressed as a whole
└── carc.json.gz                     metadata: schema, entities, dictionaries, file list (written last)
```

cpio replaced TAR as the container: a 110-byte header and 4-byte alignment per entry instead of TAR's 512-byte blocks, which matters with thousands of small column entries. It is a standard format — 7-Zip, `tar.exe` (bsdtar) and GNU cpio can list and extract an archive. Archives written before the switch (TAR) are still recognized on import.

### How data is encoded

Data is written in binary, which parses faster and packs smaller than text formats like CSV. Streams contain raw table data only — no headers, no separators.
- All tables are exported in **Column-oriented** format, this give overall better compression, faster import, and empty columns are skipped entirely (detected by comparing to BC default values).
Column oriented file are stored as a compressed cpio: one stream per column + a JSON with column definitions.
- The export detect the best **codec** to apply per columns values to gain further size before compression : there is 7 codecs to choose form like "Dictionnary", "Same As", "VarInt", ect. Column codecs are on at every level: they cost less than 5% of export time while deliverying archive 15% smaller and reduce RAM usage. Alway ON by default, can be turned off in the manual format.
- **MD5 check** after each file is decompressed, to guarantee integrity.

<img src="AL-Company-Data-Import-Export/Images/row-vs-column-format.png" alt="Row-oriented vs column-oriented layout" width="100%"/>

### Dictionaries

Compressors are great at squeezing repeated values, but when a field holds a small fixed set of values referenced thousands of times across tables, it's cheaper to write the list once and store a single-byte index everywhere else. Smaller files, faster read and write.

<img src="AL-Company-Data-Import-Export/Images/dict-encoding.png" alt="Dictionary encoding of repeated field values" width="40%"/>

Candidates are detected automatically:
- **Option / Enum fields** — whenever the option has fewer than 256 ordinals (almost all of them): the 4-byte AL ordinal becomes a 1-byte index. The index → ordinal map lives in `optionset.bin` (usually ~1 KB).
- **Text / Code fields** — when the field is a table relation (foreign key) with ≤ 254 distinct values, and the referencing table has at least 1.86× more rows than the parent, so the dictionary pays for itself (e.g. 100 vendors referenced by 500 vendor ledger entries).


### Table chunking

Each file has a size limit, to bound RAM while reading / writing and to spread database commits during import. When a stream reaches the limit, the file is closed and compressed and a new stream starts for the remaining records.

On import, a commit happens at the end of each chunk. A large table may be imported by two or more threads at the same time.

> Libbsc need a lot of free RAM — roughly **5× the file size, per thread**.


---

## 8. License & feedback

Free and open source under the [GPL-3.0 license](LICENSE.md).
Bug reports, feature requests and benchmark numbers from your own databases are welcome in [Issues](https://github.com/MaximeCaty/AL-Company-Data-Import-Export/issues).
