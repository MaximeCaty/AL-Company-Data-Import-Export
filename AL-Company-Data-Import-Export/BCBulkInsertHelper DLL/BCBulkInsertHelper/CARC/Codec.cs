using System;
using System.Buffers.Binary;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json.Nodes;

namespace Pipou.Native
{
    /// <summary>CARC value kind (CARC.md §5) : drives the column layout, whatever the source or destination type.</summary>
    public enum Kind { Bool, I32, I64, Dec, Date, Time, DateTime, Guid, Text, Blob, Ref }

    /// <summary>One column of a chunk, as listed in its columns.json manifest (CARC.md §1.3).</summary>
    public sealed class ChunkColumn
    {
        public int Field;
        public string Entry;
        public string Codec;
        public int SameAs;   // 0 = none
        public int DiffOf;   // 0 = none
        public byte[] Data;
    }

    /// <summary>Archive dictionary (CARC.md §7) : text or i32 entries, code k = entry k (1-based).</summary>
    public sealed class GlobalDict
    {
        public string Name;
        public Kind Kind;
        public int CodeSize;
        public string[] Texts;
        public int[] Ints;

        public int Count => Kind == Kind.Text ? Texts.Length : Ints.Length;

        /// <summary>Entry content : uvarint count, then front-coded texts or delta svarint i32 values.</summary>
        public static GlobalDict Read(string name, Kind kind, int codeSize, ReadOnlySpan<byte> s)
        {
            var d = new GlobalDict { Name = name, Kind = kind, CodeSize = codeSize };
            int p = 0;
            int count = checked((int)Carc.ReadUVarint(s, ref p));
            if (kind == Kind.Text)
            {
                d.Texts = new string[count];
                var front = new FrontState();
                for (int i = 0; i < count; i++) d.Texts[i] = front.Read(s, ref p);
            }
            else if (kind == Kind.I32)
            {
                d.Ints = new int[count];
                long prev = 0;
                for (int i = 0; i < count; i++) d.Ints[i] = (int)(prev += Carc.ReadSVarint(s, ref p));
            }
            else throw new InvalidDataException($"dictionary \"{name}\" : kind {kind} is not allowed (text or i32 only).");
            return d;
        }
    }

    /// <summary>
    /// State of one tabledict column across a chain of chunks (CARC.md §6.8). One instance per table and field,
    /// fed chunk after chunk in order.
    /// </summary>
    public sealed class TableDictState
    {
        public readonly List<string> Entries = new List<string>();
        /// <summary>First chunk of the chain this state belongs to.</summary>
        public int ChainStart;
        /// <summary>Chunk number last applied, 0 = none : the import replays a chain it joins in the middle.</summary>
        public int LastChunk;
    }

    /// <summary>Previous value of a front-coded stream : UTF-8 bytes, so the shared prefix is a byte count.</summary>
    sealed class FrontState
    {
        byte[] prev = new byte[64];
        int len;

        public string Read(ReadOnlySpan<byte> s, ref int p)
        {
            int k = checked((int)Carc.ReadUVarint(s, ref p));
            if (k > len) throw new InvalidDataException($"front coding : {k} shared bytes, the previous value has {len}.");
            int n = s.Slice(p).IndexOf((byte)0);
            if (n < 0) throw new InvalidDataException("front coding : missing 0x00 terminator.");
            if (prev.Length < k + n) Array.Resize(ref prev, Math.Max(k + n, prev.Length * 2));
            s.Slice(p, n).CopyTo(prev.AsSpan(k));
            p += n + 1;
            len = k + n;
            return len == 0 ? "" : Carc.Utf8.GetString(prev, 0, len);
        }
    }

    /// <summary>CARC primitives, codecs and container (CARC.md). Decoding only : the AL engine writes the archives.</summary>
    public static class Carc
    {
        public const string Format = "CARC";
        public const int Version = 1;
        public const long DayMs = 86_400_000;
        public static readonly DateTime BlankDate = new DateTime(1753, 1, 1, 0, 0, 0, DateTimeKind.Utc);
        public static readonly UTF8Encoding Utf8 = new UTF8Encoding(false, true);

        #region Kinds
        public static Kind ParseKind(string kind) => kind switch
        {
            "bool" => Kind.Bool, "i32" => Kind.I32, "i64" => Kind.I64, "dec" => Kind.Dec, "date" => Kind.Date,
            "time" => Kind.Time, "datetime" => Kind.DateTime, "guid" => Kind.Guid, "text" => Kind.Text, "blob" => Kind.Blob, "ref" => Kind.Ref,
            _ => throw new NotSupportedException($"CARC kind \"{kind}\" is not supported by this reader.")
        };

        /// <summary>Typed array of the kind : the empty value is the array default except for text and blob.</summary>
        public static Array NewArray(Kind kind, int n)
        {
            switch (kind)
            {
                case Kind.Bool: return new byte[n];
                case Kind.I32: case Kind.Date: case Kind.Time: return new int[n];
                case Kind.I64: case Kind.DateTime: return new long[n];
                case Kind.Dec: return new decimal[n];
                case Kind.Guid: return new Guid[n];
                case Kind.Text: { var a = new string[n]; Array.Fill(a, ""); return a; }
                default: { var a = new byte[n][]; Array.Fill(a, Array.Empty<byte>()); return a; }
            }
        }

        /// <summary>Empty value of the kind (CARC.md §5), boxed.</summary>
        public static object Empty(Kind kind) => NewArray(kind, 1).GetValue(0);

        /// <summary>date p = days &lt;&lt; 1 | closing ; BC stores a closing date with time 23:59:59.</summary>
        public static DateTime DateToSql(int p) =>
            p == 0 ? BlankDate : BlankDate.AddDays(p >> 1).AddSeconds((p & 1) != 0 ? 86399 : 0);

        /// <summary>time p = ms since midnight + 1, 0 = 0T : BC stores a time on 1753-01-01.</summary>
        public static DateTime TimeToSql(int p) => p <= 0 ? BlankDate : BlankDate.AddMilliseconds(p - 1);

        /// <summary>datetime v = ms since 1753-01-01T00:00:00Z, 0 = 0DT.</summary>
        public static DateTime DateTimeToSql(long v) => BlankDate.AddMilliseconds(v);

        /// <summary>DateFormula text (Format(DF, 0, 9), with or without &lt;&gt;) -> BC's stored form : no angle brackets, each unit
        /// a control char (C 01, D 02, WD 03, W 04, M 05, Q 06, Y 07), digits and signs as is. "&lt;CM+1D&gt;" -> 01 05 2B 31 02.</summary>
        public static string DateFormulaToSql(string text)
        {
            if (string.IsNullOrEmpty(text)) return "";
            var sb = new StringBuilder(text.Length);
            for (int i = 0; i < text.Length; i++)
            {
                char c = char.ToUpperInvariant(text[i]);
                switch (c)
                {
                    case '<': case '>': case ' ': break;
                    case 'C': sb.Append('\u0001'); break;
                    case 'D': sb.Append('\u0002'); break;
                    case 'W':
                        if (i + 1 < text.Length && char.ToUpperInvariant(text[i + 1]) == 'D') { sb.Append('\u0003'); i++; } // WD = weekday
                        else sb.Append('\u0004');
                        break;
                    case 'M': sb.Append('\u0005'); break;
                    case 'Q': sb.Append('\u0006'); break;
                    case 'Y': sb.Append('\u0007'); break;
                    default:
                        // already stored form (01..07) passes through ; anything else would be stored unreadable by BC
                        if ((c >= '0' && c <= '9') || c == '+' || c == '-' || (c >= '\u0001' && c <= '\u0007')) sb.Append(c);
                        else throw new InvalidDataException($"DateFormula \"{text}\" : unexpected character '{text[i]}'.");
                        break;
                }
            }
            return sb.ToString();
        }
        #endregion

        #region Primitives
        public static ulong ReadUVarint(ReadOnlySpan<byte> s, ref int p)
        {
            ulong v = 0;
            for (int shift = 0; ; shift += 7)
            {
                if (shift > 63) throw new InvalidDataException("varint longer than 64 bits.");
                byte b = s[p++];
                v |= (ulong)(b & 0x7F) << shift;
                if (b < 0x80) return v;
            }
        }

        public static long UnZigZag(ulong v) => (long)(v >> 1) ^ -(long)(v & 1);
        public static long ReadSVarint(ReadOnlySpan<byte> s, ref int p) => UnZigZag(ReadUVarint(s, ref p));

        /// <summary>Decimal mantissa : zigzag varint of a signed value up to 96 bits of magnitude (14 bytes).</summary>
        static Int128 ReadSVarint128(ReadOnlySpan<byte> s, ref int p)
        {
            UInt128 v = 0;
            for (int shift = 0; ; shift += 7)
            {
                if (shift > 98) throw new InvalidDataException("decimal mantissa longer than 96 bits.");
                byte b = s[p++];
                v |= (UInt128)(b & 0x7F) << shift;
                if (b < 0x80) break;
            }
            return (Int128)(v >> 1) ^ -(Int128)(v & 1);
        }

        public static decimal ReadDecimal(ReadOnlySpan<byte> s, ref int p)
        {
            byte scale = s[p++];
            if (scale > 28) throw new InvalidDataException($"decimal scale {scale} above 28.");
            Int128 m = ReadSVarint128(s, ref p);
            bool neg = m < 0;
            UInt128 u = (UInt128)(neg ? -m : m);
            if (u >> 96 != 0) throw new InvalidDataException("decimal mantissa above 96 bits.");
            return new decimal((int)(uint)u, (int)(uint)(u >> 32), (int)(uint)(u >> 64), neg, scale);
        }

        public static string ReadUtf8z(ReadOnlySpan<byte> s, ref int p)
        {
            int n = s.Slice(p).IndexOf((byte)0);
            if (n < 0) throw new InvalidDataException("text value without 0x00 terminator.");
            string v = n == 0 ? "" : Utf8.GetString(s.Slice(p, n));
            p += n + 1;
            return v;
        }

        static int ReadI32(ReadOnlySpan<byte> s, ref int p) { int v = BinaryPrimitives.ReadInt32LittleEndian(s.Slice(p)); p += 4; return v; }
        static long ReadI64(ReadOnlySpan<byte> s, ref int p) { long v = BinaryPrimitives.ReadInt64LittleEndian(s.Slice(p)); p += 8; return v; }
        #endregion

        #region Codecs
        /// <summary>
        /// Decodes <paramref name="n"/> values of a column (CARC.md §6), from <paramref name="s"/> start. <paramref name="global"/>
        /// is the field's archive dictionary (codec global), <paramref name="tableDict"/> the chain state (codec tabledict).
        /// </summary>
        public static Array Decode(ReadOnlySpan<byte> s, Kind kind, string codec, int n, GlobalDict global = null, TableDictState tableDict = null)
        {
            int p = 0;
            Array a = NewArray(kind, n);
            switch (codec)
            {
                case "plain":
                    for (int i = 0; i < n; i++) SetPlain(a, kind, i, s, ref p);
                    break;

                case "varint":
                case "delta":
                    {
                        RequireInteger(kind, codec);
                        bool delta = codec == "delta";
                        long prev = 0;
                        for (int i = 0; i < n; i++)
                        {
                            long v = ReadSVarint(s, ref p);
                            if (delta) v = prev += v;
                            SetInteger(a, kind, i, v);
                        }
                        break;
                    }

                case "planes":
                    if (kind == Kind.DateTime)
                    {
                        var v = (long[])a;
                        for (int i = 0; i < n; i++)
                            v[i] = BinaryPrimitives.ReadInt32LittleEndian(s.Slice(i * 4)) * DayMs + BinaryPrimitives.ReadInt32LittleEndian(s.Slice((n + i) * 4));
                        p = n * 8;
                    }
                    else if (kind == Kind.Guid)
                    {
                        var g = (Guid[])a;
                        Span<byte> b = stackalloc byte[16];
                        for (int i = 0; i < n; i++)
                        {
                            for (int k = 0; k < 16; k++) b[k] = s[k * n + i];
                            g[i] = new Guid(b);
                        }
                        p = n * 16;
                    }
                    else throw Unsupported(kind, codec);
                    break;

                case "front":
                    {
                        if (kind != Kind.Text) throw Unsupported(kind, codec);
                        var t = (string[])a;
                        var front = new FrontState();
                        for (int i = 0; i < n; i++) t[i] = front.Read(s, ref p);
                        break;
                    }

                case "dict":
                    {
                        if (kind != Kind.Text && kind != Kind.I32) throw Unsupported(kind, codec);
                        int e = checked((int)ReadUVarint(s, ref p));
                        if (e > 254) throw new InvalidDataException($"dict codec : {e} entries, at most 254.");
                        Array entries = NewArray(kind, e);
                        for (int i = 0; i < e; i++) SetPlain(entries, kind, i, s, ref p);
                        int q = p + n; // escapes follow the codes
                        for (int i = 0; i < n; i++)
                        {
                            byte c = s[p + i];
                            if (c == 255) SetPlain(a, kind, i, s, ref q);
                            else if (c != 0) a.SetValue(entries.GetValue(c - 1), i);
                        }
                        p = q;
                        break;
                    }

                case "global":
                    {
                        if (global == null) throw new InvalidDataException("global codec on a field without archive dictionary.");
                        if (global.Kind != kind) throw new InvalidDataException($"dictionary \"{global.Name}\" is {global.Kind}, the field is {kind}.");
                        var codes = new int[n];
                        if (global.CodeSize == 1)
                        {
                            for (int i = 0; i < n; i++) codes[i] = s[p + i] == 255 ? -1 : s[p + i];
                            p += n;
                        }
                        else
                        {
                            long prev = 0;
                            for (int i = 0; i < n; i++) codes[i] = (int)(prev += ReadSVarint(s, ref p));
                        }
                        for (int i = 0; i < n; i++)
                        {
                            int c = codes[i];
                            if (c < 0) SetPlain(a, kind, i, s, ref p); // escapes follow the codes, in row order
                            else if (c > 0)
                            {
                                if (c > global.Count) throw new InvalidDataException($"dictionary \"{global.Name}\" : code {c} above its {global.Count} entries.");
                                if (kind == Kind.Text) ((string[])a)[i] = global.Texts[c - 1];
                                else ((int[])a)[i] = global.Ints[c - 1];
                            }
                        }
                        break;
                    }

                case "tabledict":
                    {
                        if (kind != Kind.Text) throw Unsupported(kind, codec);
                        if (tableDict == null) throw new InvalidOperationException("tabledict codec without chain state.");
                        ApplyTableDictHeader(s, ref p, tableDict);
                        var t = (string[])a;
                        for (int i = 0; i < n; i++)
                        {
                            int c = checked((int)ReadUVarint(s, ref p));
                            if (c > tableDict.Entries.Count) throw new InvalidDataException($"tabledict : code {c} above its {tableDict.Entries.Count} entries.");
                            t[i] = c == 0 ? "" : tableDict.Entries[c - 1];
                        }
                        break;
                    }

                default:
                    throw new NotSupportedException($"CARC codec \"{codec}\" is not supported by this reader.");
            }
            return a;
        }

        /// <summary>tabledict header : reset bit, base check, entries added by the chunk (CARC.md §6.8).</summary>
        public static void ApplyTableDictHeader(ReadOnlySpan<byte> s, ref int p, TableDictState state)
        {
            ulong h = ReadUVarint(s, ref p);
            if ((h & 1) != 0) state.Entries.Clear();
            if ((long)(h >> 1) != state.Entries.Count)
                throw new InvalidDataException($"tabledict out of step : {state.Entries.Count} entries held, the chunk expects {h >> 1} (a chunk of the chain is missing).");
            int e = checked((int)ReadUVarint(s, ref p));
            for (int i = 0; i < e; i++) state.Entries.Add(ReadUtf8z(s, ref p));
        }

        /// <summary>Same as <see cref="Decode"/> for a tabledict column, without reading the codes : replay of a chain.</summary>
        public static void FeedTableDict(ReadOnlySpan<byte> column, int sameAsRows, TableDictState state)
        {
            int p = sameAsRows; // a sameAs column holds its flag bytes first
            ApplyTableDictHeader(column, ref p, state);
        }

        static void RequireInteger(Kind kind, string codec)
        {
            if (kind != Kind.I32 && kind != Kind.I64 && kind != Kind.Date && kind != Kind.Time && kind != Kind.DateTime)
                throw Unsupported(kind, codec);
        }

        static Exception Unsupported(Kind kind, string codec) => new InvalidDataException($"codec \"{codec}\" is not allowed on kind {kind}.");

        static void SetInteger(Array a, Kind kind, int i, long v)
        {
            if (kind == Kind.I64 || kind == Kind.DateTime) ((long[])a)[i] = v;
            else ((int[])a)[i] = checked((int)v);
        }

        static void SetPlain(Array a, Kind kind, int i, ReadOnlySpan<byte> s, ref int p)
        {
            switch (kind)
            {
                case Kind.Bool: ((byte[])a)[i] = s[p++]; break;
                case Kind.I32: case Kind.Date: case Kind.Time: ((int[])a)[i] = ReadI32(s, ref p); break;
                case Kind.I64: case Kind.DateTime: ((long[])a)[i] = ReadI64(s, ref p); break;
                case Kind.Dec: ((decimal[])a)[i] = ReadDecimal(s, ref p); break;
                case Kind.Guid: ((Guid[])a)[i] = new Guid(s.Slice(p, 16)); p += 16; break;
                case Kind.Text: ((string[])a)[i] = ReadUtf8z(s, ref p); break;
                default:
                    {
                        int len = checked((int)ReadUVarint(s, ref p));
                        ((byte[][])a)[i] = len == 0 ? Array.Empty<byte>() : s.Slice(p, len).ToArray();
                        p += len;
                        break;
                    }
            }
        }

        /// <summary>sameAs (CARC.md §8.1) : B = A where the flag is 0, B's own values elsewhere.</summary>
        public static Array MergeSameAs(ReadOnlySpan<byte> flags, Array source, Array own, Kind kind)
        {
            int rows = flags.Length;
            Array res = NewArray(kind, rows);
            for (int r = 0, k = 0; r < rows;)
            {
                int start = r;
                bool fromOwn = flags[r] != 0;
                while (r < rows && (flags[r] != 0) == fromOwn) r++;
                if (fromOwn) { Array.Copy(own, k, res, start, r - start); k += r - start; }
                else Array.Copy(source, start, res, start, r - start);
            }
            return res;
        }

        public static int CountOwn(ReadOnlySpan<byte> flags) => flags.Length - flags.Count((byte)0);
        #endregion

        #region Compression
        public static byte[] Decompress(byte[] data, string mode)
        {
            switch ((mode ?? "").Trim().ToLowerInvariant())
            {
                case "none": return data;
                case "gzip":
                    {
                        var ms = new MemoryStream();
                        using (var gz = new GZipStream(new MemoryStream(data), CompressionMode.Decompress)) gz.CopyTo(ms);
                        return ms.ToArray();
                    }
                case "zstd":
                    using (var d = new ZstdNet.Decompressor())
                        return d.Unwrap(data);
                case "bsc":
                    return ExternalCodec.BscDecompress(data);
                default: throw new NotSupportedException($"CARC compression \"{mode}\" is not supported by this reader.");
            }
        }

        public static string Md5Hex(byte[] data) => Convert.ToHexString(MD5.HashData(data));

        public static byte[] Gunzip(byte[] data) => Decompress(data, "gzip");
        #endregion

        #region Container
        /// <summary>
        /// Entry name -> (data offset, size) of a CARC container on a seekable stream, without reading the data.
        /// cpio "newc" (CARC.md §1.1) ; TAR for the archives written before the cpio container, told apart from the
        /// first bytes.
        /// </summary>
        public static Dictionary<string, (long offset, long size)> IndexContainer(Stream s)
        {
            long start = s.Position;
            var magic = new byte[6];
            int read = s.Read(magic, 0, 6);
            s.Position = start;
            return read == 6 && IsCpioMagic(magic, 0) ? IndexCpio(s) : IndexTar(s);
        }

        static bool IsCpioMagic(byte[] h, int at) =>
            h[at] == '0' && h[at + 1] == '7' && h[at + 2] == '0' && h[at + 3] == '7' && h[at + 4] == '0'
            && (h[at + 5] == '1' || h[at + 5] == '2');

        /// <summary>cpio "newc" header walk : 110 ASCII bytes, c_filesize at 54 and c_namesize at 94 (8 hex digits
        /// each), name then data both padded to a multiple of 4 bytes, ends at the entry "TRAILER!!!".</summary>
        static Dictionary<string, (long offset, long size)> IndexCpio(Stream s)
        {
            var result = new Dictionary<string, (long, long)>(StringComparer.Ordinal);
            long origin = s.Position; // padding is counted from the archive start
            var h = new byte[110];
            while (true)
            {
                long at = s.Position;
                if (s.Read(h, 0, 110) != 110)
                    throw new InvalidDataException($"cpio archive : it ends before its trailer entry (offset {at}).");
                if (!IsCpioMagic(h, 0))
                    throw new InvalidDataException($"cpio archive : bad entry header at offset {at}.");
                long size = Hex8(h, 54, at);
                int nameSize = (int)Hex8(h, 94, at);
                if (nameSize < 1 || nameSize > 4096)
                    throw new InvalidDataException($"cpio archive : bad entry header at offset {at}.");
                var nameBytes = new byte[nameSize];
                if (s.Read(nameBytes, 0, nameSize) != nameSize)
                    throw new InvalidDataException($"cpio archive : it ends before its trailer entry (offset {at}).");
                string name = Encoding.ASCII.GetString(nameBytes, 0, nameSize - 1); // without its ending NUL
                if (name == "TRAILER!!!") return result;
                long data = origin + Align4(at - origin + 110 + nameSize);
                if (!result.TryAdd(name, (data, size)))
                    throw new InvalidDataException($"cpio archive : entry \"{name}\" is present twice.");
                s.Position = origin + Align4(data - origin + size);
            }
        }

        static long Align4(long n) => (n + 3) & ~3L;

        static long Hex8(byte[] h, int start, long at)
        {
            long v = 0;
            for (int i = start; i < start + 8; i++)
            {
                int c = h[i];
                int d = c >= '0' && c <= '9' ? c - '0' : c >= 'A' && c <= 'F' ? c - 'A' + 10 : c >= 'a' && c <= 'f' ? c - 'a' + 10 : -1;
                if (d < 0) throw new InvalidDataException($"cpio archive : bad entry header at offset {at}.");
                v = v * 16 + d;
            }
            return v;
        }

        /// ponytail: plain ustar header walk (TarEntry.DataOffset is .NET 9+). CARC names are ASCII under 100 bytes,
        /// so the prefix field and PAX long names are not decoded ; non regular entries (pax headers) are skipped.
        static Dictionary<string, (long offset, long size)> IndexTar(Stream s)
        {
            var result = new Dictionary<string, (long, long)>(StringComparer.Ordinal);
            var h = new byte[512];
            while (s.Read(h, 0, 512) == 512 && h[0] != 0)
            {
                string name = Ascii(h, 0, 100);
                string octal = Ascii(h, 124, 12).Trim();
                foreach (char c in octal)
                    if (c < '0' || c > '7') throw new InvalidDataException($"The archive is neither a cpio (newc) nor a TAR container : bad header at offset {s.Position - 512}.");
                long size = octal == "" ? 0 : Convert.ToInt64(octal, 8);
                if (h[156] == '0' || h[156] == 0) result[name] = (s.Position, size);
                s.Position += (size + 511) / 512 * 512;
            }
            return result;
        }

        static string Ascii(byte[] b, int start, int len)
        {
            int end = Array.IndexOf(b, (byte)0, start, len);
            return Encoding.ASCII.GetString(b, start, (end < 0 ? start + len : end) - start);
        }

        /// <summary>Every entry of a small in-memory container (a column file), cpio or former TAR.</summary>
        public static Dictionary<string, byte[]> ReadAllEntries(Stream s)
        {
            var result = new Dictionary<string, byte[]>(StringComparer.Ordinal);
            foreach (var e in IndexContainer(s))
            {
                var data = new byte[e.Value.size];
                s.Position = e.Value.offset;
                s.ReadExactly(data, 0, data.Length);
                result[e.Key] = data;
            }
            return result;
        }

        /// <summary>Column file (CARC.md §1.3) : rows + field -> column, every listed entry present.</summary>
        public static (int rows, Dictionary<int, ChunkColumn> columns) ReadColumnFile(byte[] raw, string fileName)
        {
            var entries = ReadAllEntries(new MemoryStream(raw, false));
            if (!entries.TryGetValue("columns.json", out byte[] manifest))
                throw new InvalidDataException($"chunk \"{fileName}\" : missing columns.json.");
            JsonNode m = JsonNode.Parse(manifest);
            int rows = (int)m["rows"];
            var result = new Dictionary<int, ChunkColumn>();
            foreach (JsonNode c in m["columns"]?.AsArray() ?? new JsonArray())
            {
                var col = new ChunkColumn
                {
                    Field = (int)c["field"], Entry = (string)c["entry"], Codec = (string)c["codec"],
                    SameAs = (int?)c["sameAs"] ?? 0, DiffOf = (int?)c["diffOf"] ?? 0
                };
                if (!entries.TryGetValue(col.Entry ?? "", out col.Data))
                    throw new InvalidDataException($"chunk \"{fileName}\" : column entry \"{col.Entry}\" is missing.");
                result[col.Field] = col;
            }
            return (rows, result);
        }
        #endregion
    }
}
