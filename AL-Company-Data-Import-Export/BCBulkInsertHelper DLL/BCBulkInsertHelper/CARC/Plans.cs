using System.Collections.Generic;

namespace Pipou.Native
{
    // Import plan JSON sent by AL ("TOO Pipou Native Bridge"). Keys are matched case-insensitively.

    public sealed class ImportPlan
    {
        public string ConnectionString;
        public ImportOptions Options = new ImportOptions();
        /// <summary>Entity (company) of the archive to import : its rows only, shared tables (entity 0) whole.</summary>
        public int Entity = 1;
        public List<ImportTable> Tables = new List<ImportTable>();
    }

    public sealed class ImportOptions
    {
        public int Threads = 2;
        public bool DeleteData = true;
        public int IdxDisableMinRecords = 10000;  // <= 0 : never
        public ExternalTools Tools = new ExternalTools();
    }

    /// <summary>bsc.exe as resolved by AL (service Add-ins folder).</summary>
    public sealed class ExternalTools
    {
        public string BscPath = "";
        public string TempDir = "";           // AL's RAM disk (R:\Temp) when present, "" = system temp

        public void Apply() => ExternalCodec.Configure(BscPath, TempDir);
    }

    public sealed class ImportTable
    {
        public int SrcId;
        public string SrcName;
        public string SqlTable;
        public string SqlExtTable;
        public long ExpectedRows;
        public List<string> Files = new List<string>();   // chunk entries, chunk order
        public List<ImportColumn> Columns = new List<ImportColumn>();
    }

    public sealed class ImportColumn
    {
        public string SqlColumn;
        public bool InExt;
        public int? SrcFieldNo;              // archive field no, null = not in the archive
        public bool DateFormula;             // destination is a BC DateFormula : text converted to BC's stored form
        public bool BcCompressed = true;        // destination BLOB field compression
        public string Fill;                  // "now" | "user" | null
        public string FillValue;
    }
}
