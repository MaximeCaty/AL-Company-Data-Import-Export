using System;
using System.Collections.Generic;
using Microsoft.Data.SqlClient;

namespace Pipou.Native
{
    /// <summary>Value family of a destination SQL column : what the bulk copy must be handed.</summary>
    public enum SqlKind { Int32, Int64, Int16, Byte, Bit, Decimal, DateTime, Guid, String, Binary }

    /// <summary>Physical column, as read from sys.columns.</summary>
    public sealed class SqlColumnInfo
    {
        public string Name;
        public string TypeName;   // sys.types name : "int", "nvarchar", "image"...
        public int MaxLength;     // bytes, -1 = max
        public bool Nullable;
        public bool HasDefault;
        public bool IsIdentity;   // $ext table "$extId" : numbered by SQL when no source feeds it
        public bool Skip;         // timestamp / computed / unsupported type : never written
        public SqlKind Kind;

        /// <summary>Max characters for a string column, 0 = unbounded.</summary>
        public int MaxChars => Kind != SqlKind.String || MaxLength <= 0 ? 0 : (TypeName.StartsWith("n") ? MaxLength / 2 : MaxLength);
        /// <summary>RecordId columns are bounded varbinary : their BC empty value is 6 zero bytes, not an empty array.</summary>
        public bool IsBoundedBinary => Kind == SqlKind.Binary && TypeName != "image" && MaxLength > 0;

        public static bool TryKind(string sqlTypeName, out SqlKind kind)
        {
            switch (sqlTypeName.ToLowerInvariant())
            {
                case "int": kind = SqlKind.Int32; return true;
                case "bigint": kind = SqlKind.Int64; return true;
                case "smallint": kind = SqlKind.Int16; return true;
                case "tinyint": kind = SqlKind.Byte; return true;
                case "bit": kind = SqlKind.Bit; return true;
                case "decimal": case "numeric": kind = SqlKind.Decimal; return true;
                case "datetime": case "datetime2": case "smalldatetime": case "date": kind = SqlKind.DateTime; return true;
                case "uniqueidentifier": kind = SqlKind.Guid; return true;
                case "nvarchar": case "varchar": case "nchar": case "char": case "ntext": case "text": case "sysname": kind = SqlKind.String; return true;
                case "varbinary": case "binary": case "image": kind = SqlKind.Binary; return true;
                default: kind = default; return false;
            }
        }

        /// <summary>BC empty value of the column : what a NOT NULL column gets when the archive has nothing for it.</summary>
        public object DefaultValue()
        {
            switch (Kind)
            {
                case SqlKind.Int32: return 0;
                case SqlKind.Int64: return 0L;
                case SqlKind.Int16: return (short)0;
                case SqlKind.Byte: return (byte)0;
                case SqlKind.Bit: return false;
                case SqlKind.Decimal: return 0m;
                case SqlKind.DateTime: return Carc.BlankDate;
                case SqlKind.Guid: return Guid.Empty;
                case SqlKind.String: return "";
                default: return IsBoundedBinary ? new byte[6] : Array.Empty<byte>();
            }
        }
    }

    /// <summary>Physical schema of one table, read from the catalog (sys.columns / sys.index_columns).</summary>
    public sealed class SqlTableSchema
    {
        public string Name;
        public bool Exists;
        public List<SqlColumnInfo> Columns = new List<SqlColumnInfo>();
        public Dictionary<string, SqlColumnInfo> ByName = new Dictionary<string, SqlColumnInfo>(StringComparer.OrdinalIgnoreCase);
        public List<string> ClusteredKey = new List<string>(); // key order of the clustered index = BC primary key

        public static SqlTableSchema Probe(SqlConnection cn, string table)
        {
            var s = new SqlTableSchema { Name = table };
            if (string.IsNullOrEmpty(table)) return s;
            const string sql = @"
DECLARE @oid int = OBJECT_ID(QUOTENAME(@table));
SELECT c.name, t.name, c.max_length, c.is_nullable,
       CAST(CASE WHEN c.default_object_id <> 0 THEN 1 ELSE 0 END AS bit),
       CAST(CASE WHEN c.is_computed = 1 OR t.name IN ('timestamp','rowversion') THEN 1 ELSE 0 END AS bit), c.is_identity
FROM sys.columns c JOIN sys.types t ON t.user_type_id = c.user_type_id
WHERE c.object_id = @oid ORDER BY c.column_id;
SELECT c.name FROM sys.indexes i
JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
WHERE i.object_id = @oid AND i.type = 1 AND ic.key_ordinal > 0 ORDER BY ic.key_ordinal;";
            using (var cmd = new SqlCommand(sql, cn))
            {
                cmd.Parameters.AddWithValue("@table", table);
                using (var r = cmd.ExecuteReader())
                {
                    while (r.Read())
                    {
                        var c = new SqlColumnInfo
                        {
                            Name = r.GetString(0),
                            TypeName = r.GetString(1).ToLowerInvariant(),
                            MaxLength = r.GetInt16(2),
                            Nullable = r.GetBoolean(3),
                            HasDefault = r.GetBoolean(4),
                            Skip = r.GetBoolean(5),
                            IsIdentity = r.GetBoolean(6),
                        };
                        if (!SqlColumnInfo.TryKind(c.TypeName, out c.Kind)) c.Skip = true;
                        s.Columns.Add(c);
                        s.ByName[c.Name] = c;
                    }
                    r.NextResult();
                    while (r.Read()) s.ClusteredKey.Add(r.GetString(0));
                }
            }
            s.Exists = s.Columns.Count > 0;
            return s;
        }
    }

    /// <summary>
    /// Secondary indexes and SIFT indexed views of a table, disabled for a bulk load so they are not maintained and logged
    /// row by row, then rebuilt. Each call opens its own connection : the rebuild runs in a finally, after a chunk failure
    /// that may have left the worker connection unusable.
    /// </summary>
    static class SqlIndexes
    {
        /// <summary>
        /// Disables the nonclustered indexes of a table, plus the clustered index of the SIFT views built on it.
        /// Never touches the clustered index (data unreachable), primary keys, unique constraints or unique indexes
        /// (uniqueness silently no longer enforced). Returns the number of indexes left disabled.
        /// </summary>
        public static int Disable(string connectionString, string table)
        {
            const string sql = @"
-- Resolve the object once and fail loudly : QUOTENAME returns NULL above 128 characters, which would turn this
-- whole batch into a silent no-op (empty command, count 0, no exception).
DECLARE @oid int = OBJECT_ID(QUOTENAME(@table));
IF @oid IS NULL
    THROW 50001, 'DisableSecondaryIndexes : table not found (name too long for QUOTENAME, or not in the current database).', 1;

DECLARE @cmd nvarchar(max) = N'';
SELECT @cmd = @cmd + N'ALTER INDEX ' + QUOTENAME(i.name) + N' ON '
            + QUOTENAME(OBJECT_SCHEMA_NAME(i.object_id)) + N'.' + QUOTENAME(OBJECT_NAME(i.object_id)) + N' DISABLE;'
FROM sys.indexes i
WHERE i.object_id = @oid
  AND i.type = 2                 -- nonclustered only
  AND i.is_disabled = 0
  AND i.is_primary_key = 0
  AND i.is_unique_constraint = 0
  AND i.is_unique = 0;

-- SIFT indexed views ($VSIFT$) are separate objects maintained synchronously on every insert, and on the
-- ledger tables they cost more than the insert itself. Disabling the clustered index of a VIEW only
-- de-materializes it (unlike on a table, no data is orphaned) : the rebuild re-materializes it.
SELECT @cmd = @cmd + N'ALTER INDEX ' + QUOTENAME(i.name) + N' ON '
            + QUOTENAME(SCHEMA_NAME(v.schema_id)) + N'.' + QUOTENAME(v.name) + N' DISABLE;'
FROM sys.views v
JOIN sys.indexes i ON i.object_id = v.object_id AND i.type = 1 AND i.is_disabled = 0
WHERE EXISTS (SELECT 1 FROM sys.sql_expression_dependencies d
              WHERE d.referencing_id = v.object_id AND d.referenced_id = @oid);

IF @cmd <> N'' EXEC sp_executesql @cmd;
" + CountDisabledSql;
            return Run(connectionString, table, sql);
        }

        /// <summary>
        /// Rebuilds every disabled nonclustered index of a table and every disabled SIFT view built on it (which is what
        /// re-enables them). Idempotent : works from the current is_disabled state, not a remembered list.
        /// Returns the number of indexes still disabled afterwards (0 when everything was rebuilt).
        /// </summary>
        public static int Rebuild(string connectionString, string table)
        {
            const string sql = @"
DECLARE @oid int = OBJECT_ID(QUOTENAME(@table));
IF @oid IS NULL
    THROW 50002, 'RebuildDisabledIndexes : table not found (name too long for QUOTENAME, or not in the current database).', 1;

DECLARE @cmd nvarchar(max) = N'';
SELECT @cmd = @cmd + N'ALTER INDEX ' + QUOTENAME(i.name) + N' ON '
            + QUOTENAME(OBJECT_SCHEMA_NAME(i.object_id)) + N'.' + QUOTENAME(OBJECT_NAME(i.object_id)) + N' REBUILD;'
FROM sys.indexes i
WHERE i.object_id = @oid
  AND i.type = 2
  AND i.is_disabled = 1;

-- While disabled, any BC query using WITH (NOEXPAND) on a SIFT view fails : they must be rebuilt too.
SELECT @cmd = @cmd + N'ALTER INDEX ' + QUOTENAME(i.name) + N' ON '
            + QUOTENAME(SCHEMA_NAME(v.schema_id)) + N'.' + QUOTENAME(v.name) + N' REBUILD;'
FROM sys.views v
JOIN sys.indexes i ON i.object_id = v.object_id AND i.type = 1 AND i.is_disabled = 1
WHERE EXISTS (SELECT 1 FROM sys.sql_expression_dependencies d
              WHERE d.referencing_id = v.object_id AND d.referenced_id = @oid);

IF @cmd <> N'' EXEC sp_executesql @cmd;
" + CountDisabledSql;
            return Run(connectionString, table, sql);
        }

        const string CountDisabledSql = @"
SELECT (SELECT COUNT(*) FROM sys.indexes
        WHERE object_id = @oid AND type = 2 AND is_disabled = 1)
     + (SELECT COUNT(*) FROM sys.views v
        JOIN sys.indexes i ON i.object_id = v.object_id AND i.type = 1 AND i.is_disabled = 1
        WHERE EXISTS (SELECT 1 FROM sys.sql_expression_dependencies d
                      WHERE d.referencing_id = v.object_id AND d.referenced_id = @oid));";

        static int Run(string connectionString, string table, string sql)
        {
            using (SqlConnection cn = SqlUtil.Open(connectionString))
            using (var cmd = new SqlCommand(sql, cn) { CommandTimeout = 0 }) // a rebuild on a large table can run for long
            {
                cmd.Parameters.AddWithValue("@table", table.Trim());
                object result = cmd.ExecuteScalar();
                return result == null || result == DBNull.Value ? 0 : Convert.ToInt32(result);
            }
        }
    }

    static class SqlUtil
    {
        public static string Q(string name) => "[" + name.Replace("]", "]]") + "]";

        public static SqlConnection Open(string connectionString)
        {
            var b = new SqlConnectionStringBuilder(connectionString) { ApplicationName = "Pipou.Native" };
            var cn = new SqlConnection(b.ConnectionString);
            cn.Open();
            return cn;
        }

        public static void Exec(SqlConnection cn, string sql, SqlTransaction tx = null)
        {
            using (var cmd = new SqlCommand(sql, cn, tx) { CommandTimeout = 0 })
                cmd.ExecuteNonQuery();
        }
    }
}
