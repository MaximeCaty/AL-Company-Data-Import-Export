using System;
using System.Formats.Tar;
using System.IO;
using System.Linq;
using System.Text;
using Pipou.Native;

/// <summary>Offline self-check of the CARC reader against the test vectors of CARC.md §11 : dotnet run.</summary>
static class Program
{
    static int failures;

    static void Check(bool ok, string what)
    {
        if (!ok) { failures++; Console.WriteLine("FAIL " + what); }
    }

    static byte[] Hex(string hex) => hex.Split(' ', StringSplitOptions.RemoveEmptyEntries).Select(h => Convert.ToByte(h, 16)).ToArray();

    static Array D(string hex, Kind kind, string codec, int n, GlobalDict g = null, TableDictState td = null) =>
        Carc.Decode(Hex(hex), kind, codec, n, g, td);

    static bool Seq<T>(Array a, params T[] expected) => ((T[])a).SequenceEqual(expected);

    static int Main(string[] args)
    {
        if (args.Length > 0)
            return CheckArchive(args[0]);

        // Primitives (svarint)
        foreach (var (hex, v) in new[] { ("00", 0L), ("01", -1L), ("02", 1L), ("05", -3L), ("7E", 63L), ("80 01", 64L), ("A0 06", 400L) })
        {
            int p = 0;
            Check(Carc.ReadSVarint(Hex(hex), ref p) == v, $"svarint {hex} = {v}");
        }

        // Integers i32 [10, 11, 13]
        Check(Seq(D("0A 00 00 00 0B 00 00 00 0D 00 00 00", Kind.I32, "plain", 3), 10, 11, 13), "i32 plain");
        Check(Seq(D("14 16 1A", Kind.I32, "varint", 3), 10, 11, 13), "i32 varint");
        Check(Seq(D("14 02 04", Kind.I32, "delta", 3), 10, 11, 13), "i32 delta");

        // Decimals
        Check(Seq(D("00 00 00 01 01 FA 01 03 02", Kind.Dec, "plain", 4), 0m, -1m, 12.5m, 0.001m), "dec plain");
        // 96-bit mantissa, the widest a dec holds : decimal.MaxValue
        {
            var big = new byte[] { 0 }.Concat(ZigZagVarint128(decimal.MaxValue)).ToArray();
            Check((decimal)Carc.Decode(big, Kind.Dec, "plain", 1).GetValue(0) == decimal.MaxValue, "dec 96-bit mantissa");
        }

        // Date 2026-09-26 = day 99 979
        Check(Seq(D("16 0D 03 00", Kind.Date, "plain", 1), 199958), "date plain");
        Check(Seq(D("AC B4 18", Kind.Date, "varint", 1), 199958), "date varint");
        Check(Seq(D("17 0D 03 00", Kind.Date, "plain", 1), 199959), "closing date plain");
        Check(Carc.DateToSql(199958) == new DateTime(2026, 9, 26, 0, 0, 0, DateTimeKind.Utc), "date -> SQL");
        Check(Carc.DateToSql(199959) == new DateTime(2026, 9, 26, 23, 59, 59, DateTimeKind.Utc), "closing date -> SQL 23:59:59");
        Check(Carc.DateToSql(0) == Carc.BlankDate, "0D -> 1753-01-01");

        // Time 13:34:31.137 -> p = 48 871 138
        Check(Seq(D("E2 B6 E9 02", Kind.Time, "plain", 1), 48871138), "time plain");
        Check(Carc.TimeToSql(48871138) == new DateTime(1753, 1, 1, 13, 34, 31, 137, DateTimeKind.Utc), "time -> SQL");
        Check(Carc.TimeToSql(0) == Carc.BlankDate && Carc.TimeToSql(1) == Carc.BlankDate, "0T and midnight -> 1753-01-01");

        // DateTime 2026-09-26T13:34:31.137Z
        Check(Seq(D("8B 86 01 00 E1 B6 E9 02", Kind.DateTime, "planes", 1), 8638234471137L), "datetime planes");
        Check(Carc.DateTimeToSql(8638234471137L) == new DateTime(2026, 9, 26, 13, 34, 31, 137, DateTimeKind.Utc), "datetime -> SQL");

        // GUID, .NET byte order
        var g0 = Guid.Parse("00112233-4455-6677-8899-AABBCCDDEEFF");
        Check(Seq(D("33 22 11 00 55 44 77 66 88 99 AA BB CC DD EE FF", Kind.Guid, "plain", 1), g0), "guid plain");
        {
            var g1 = Guid.Parse("437dbf0e-84ff-417a-965d-ed2bb9650972");
            byte[] a = g0.ToByteArray(), b = g1.ToByteArray();
            var planes = Enumerable.Range(0, 16).SelectMany(k => new[] { a[k], b[k] }).ToArray();
            Check(((Guid[])Carc.Decode(planes, Kind.Guid, "planes", 2)).SequenceEqual(new[] { g0, g1 }), "guid planes");
        }

        // ref : opaque bytes, empty and a 6-byte value
        {
            var r = (byte[][])D("00 06 12 00 00 00 00 00", Kind.Ref, "plain", 2);
            Check(r[0].Length == 0 && r[1].SequenceEqual(Hex("12 00 00 00 00 00")), "ref plain");
            Check(Throws(() => D("00", Kind.Ref, "varint", 1)), "varint on ref rejected");
        }

        // Text
        Check(Seq(D("41 42 00 00", Kind.Text, "plain", 2), "AB", ""), "text plain");
        Check(Seq(D("00 43 30 30 30 30 31 00 05 32 00", Kind.Text, "front", 2), "C00001", "C00002"), "text front");
        Check(Seq(D("02 45 55 52 00 43 48 46 00 01 00 01 02", Kind.Text, "dict", 4), "EUR", "", "EUR", "CHF"), "text dict");
        Check(Seq(D("C3 A9 E2 82 AC 00", Kind.Text, "plain", 1), "é€"), "text UTF-8");
        Check(Seq(D("01 07 00 00 00 01 FF 05 00 00 00", Kind.I32, "dict", 2), 7, 5), "i32 dict with escape");

        // Archive dictionaries
        var gtext1 = GlobalDict.Read("d", Kind.Text, 1, Hex("02 00 43 48 46 00 00 45 55 52 00"));
        var gtext4 = GlobalDict.Read("d", Kind.Text, 4, Hex("02 00 43 48 46 00 00 45 55 52 00"));
        Check(gtext1.Texts.SequenceEqual(new[] { "CHF", "EUR" }), "global text entries");
        Check(Seq(D("02 00 FF 58 58 58 00", Kind.Text, "global", 3, gtext1), "EUR", "", "XXX"), "global codeSize 1");
        Check(Seq(D("04 03 01 58 58 58 00", Kind.Text, "global", 3, gtext4), "EUR", "", "XXX"), "global codeSize 4");
        var gint = GlobalDict.Read("o", Kind.I32, 1, Hex("04 00 02 02 10"));
        Check(gint.Ints.SequenceEqual(new[] { 0, 1, 2, 10 }), "global i32 entries");
        Check(Seq(D("04 01 FF 2A 00 00 00", Kind.I32, "global", 3, gint), 10, 0, 42), "global i32 column");

        // tabledict : one chain of two chunks, then the same chain joined at chunk 2 (replay of chunk 1's header)
        {
            var st = new TableDictState();
            Check(Seq(D("00 02 41 00 42 00 01 02 01", Kind.Text, "tabledict", 3, td: st), "A", "B", "A"), "tabledict chunk 1");
            Check(Seq(D("04 01 43 00 02 03", Kind.Text, "tabledict", 2, td: st), "B", "C"), "tabledict chunk 2");
            var replay = new TableDictState();
            Carc.FeedTableDict(Hex("00 02 41 00 42 00 01 02 01"), 0, replay);
            Check(Seq(D("04 01 43 00 02 03", Kind.Text, "tabledict", 2, td: replay), "B", "C"), "tabledict replayed chain");
            bool threw = false;
            try { D("04 01 43 00 02 03", Kind.Text, "tabledict", 2, td: new TableDictState()); } catch (InvalidDataException) { threw = true; }
            Check(threw, "tabledict out of step detected");
            var reset = new TableDictState();
            reset.Entries.Add("old");
            Check(Seq(D("01 01 5A 00 01", Kind.Text, "tabledict", 1, td: reset), "Z"), "tabledict reset bit");
        }

        // Modifiers
        {
            byte[] b = Hex("00 01 00 07 00 00 00");
            ReadOnlySpan<byte> flags = b.AsSpan(0, 3);
            Array own = Carc.Decode(b.AsSpan(3), Kind.I32, "plain", Carc.CountOwn(flags));
            Check(Seq(Carc.MergeSameAs(flags, new[] { 5, 5, 5 }, own, Kind.I32), 5, 7, 5), "sameAs");
            var dcol = (decimal[])D("01 9A 01", Kind.Dec, "plain", 1);
            Check(100.00m + dcol[0] == 107.70m, "diffOf");
        }

        // Rejections : unknown codec, codec not allowed on the kind
        Check(Throws(() => D("00", Kind.I32, "rle", 1)), "unknown codec rejected");
        Check(Throws(() => D("00", Kind.Text, "varint", 1)), "varint on text rejected");

        // DateFormula : stored form read back from SQL (Payment Terms) for each unit
        foreach (var (src, hex) in new[] {
            ("1D", "31 02"), ("<1W>", "31 04"), ("1M", "31 05"), ("1Q", "31 06"), ("1Y", "31 07"), ("CD", "01 02"), ("CW", "01 04"),
            ("CM", "01 05"), ("CQ", "01 06"), ("CY", "01 07"), ("WD1", "03 31"), ("WD7", "03 37"), ("-1M", "2D 31 05"),
            ("CM+1D", "01 05 2B 31 02"), ("-CM-1D", "2D 01 05 2D 31 02"), ("<1M+CM-1W>", "31 05 2B 01 05 2D 31 04"),
            ("0D", "30 02"), ("10D+2W", "31 30 02 2B 32 04"), ("40D", "34 30 02"), ("", "") })
            Check(Carc.DateFormulaToSql(src).Select(ch => (byte)ch).SequenceEqual(Hex(hex)), $"dateformula {src}");
        Check(Carc.DateFormulaToSql("\u0001\u0005") == "\u0001\u0005", "dateformula stored form passes through");
        Check(Throws(() => Carc.DateFormulaToSql("1X")), "dateformula unknown unit rejected");

        // Column file : columns.json + entries inside a TAR, with the pax header the AL writer puts first
        {
            var ms = new MemoryStream();
            using (var tar = new TarWriter(ms, TarEntryFormat.Pax, true))
            {
                tar.WriteEntry(new PaxGlobalExtendedAttributesTarEntry(new System.Collections.Generic.Dictionary<string, string> { ["comment"] = "AL" }));
                Add(tar, "F1", Hex("14 02 04"));
                Add(tar, "columns.json", Encoding.UTF8.GetBytes("{\"rows\":3,\"columns\":[{\"field\":1,\"entry\":\"F1\",\"codec\":\"delta\"}]}"));
            }
            var (rows, cols) = Carc.ReadColumnFile(ms.ToArray(), "test");
            Check(rows == 3 && cols[1].Codec == "delta" && Seq(Carc.Decode(cols[1].Data, Kind.I32, cols[1].Codec, rows), 10, 11, 13), "column file");
            ms.Position = 0;
            var idx = Carc.IndexContainer(ms);
            Check(idx.ContainsKey("F1") && idx.ContainsKey("columns.json") && idx.Count == 2, "outer TAR index skips the pax header");
        }

        // Column file and outer archive in cpio "newc", laid out like "TOO CPIO Mgt." writes them
        {
            var ms = new MemoryStream();
            int ino = 0;
            CpioAdd(ms, ++ino, "F1", Hex("14 02 04"));
            CpioAdd(ms, ++ino, "columns.json", Encoding.UTF8.GetBytes("{\"rows\":3,\"columns\":[{\"field\":1,\"entry\":\"F1\",\"codec\":\"delta\"}]}"));
            CpioAdd(ms, 0, "TRAILER!!!", Array.Empty<byte>());
            var (rows, cols) = Carc.ReadColumnFile(ms.ToArray(), "test");
            Check(rows == 3 && cols[1].Codec == "delta" && Seq(Carc.Decode(cols[1].Data, Kind.I32, cols[1].Codec, rows), 10, 11, 13), "cpio column file");
            ms.Position = 0;
            var idx = Carc.IndexContainer(ms);
            Check(idx.Count == 2 && idx["F1"].size == 3 && idx["F1"].offset == 116, "cpio index");
        }

        Console.WriteLine(failures == 0 ? "All checks passed." : $"{failures} check(s) failed.");
        return failures == 0 ? 0 : 1;
    }

    /// <summary>dotnet run -- archive.carc : indexes a real archive, reads carc.json.gz and every gzip column file.</summary>
    static int CheckArchive(string path)
    {
        using var fs = File.OpenRead(path);
        var idx = Carc.IndexContainer(fs);
        Console.WriteLine($"{idx.Count} entries.");
        byte[] Entry(string name)
        {
            var (offset, size) = idx[name];
            var b = new byte[size];
            fs.Position = offset;
            fs.ReadExactly(b, 0, b.Length);
            return b;
        }
        if (!idx.ContainsKey("carc.json.gz")) { Console.WriteLine("FAIL carc.json.gz missing"); return 1; }
        Console.WriteLine($"carc.json : {Carc.Gunzip(Entry("carc.json.gz")).Length} bytes.");
        int files = 0;
        foreach (string name in idx.Keys.Where(n => n.StartsWith("chunks/") && n.EndsWith(".gz")))
            try { Carc.ReadColumnFile(Carc.Gunzip(Entry(name)), name); files++; }
            catch (Exception e) { failures++; Console.WriteLine($"FAIL {name} : {e.Message}"); }
        Console.WriteLine($"{files} gzip column files read, {failures} failure(s).");
        return failures == 0 ? 0 : 1;
    }

    static bool Throws(Action a)
    {
        try { a(); return false; } catch (Exception) { return true; }
    }

    /// <summary>One cpio "newc" entry as "TOO CPIO Mgt." writes it : header + name + NUL padded to 4, data padded to 4.</summary>
    static void CpioAdd(MemoryStream ms, int ino, string name, byte[] data)
    {
        string h = "070701" + ino.ToString("X8") + (ino == 0 ? "00000000" : "000081A4") + "00000000" + "00000000" + "00000001"
            + "00000000" + data.Length.ToString("X8") + "00000000" + "00000000" + "00000000" + "00000000"
            + (name.Length + 1).ToString("X8") + "00000000" + name;
        ms.Write(Encoding.ASCII.GetBytes(h));
        ms.Write(new byte[1 + (4 - (110 + name.Length + 1) % 4) % 4]);
        ms.Write(data);
        ms.Write(new byte[(4 - data.Length % 4) % 4]);
    }

    static void Add(TarWriter tar, string name, byte[] data) =>
        tar.WriteEntry(new PaxTarEntry(TarEntryType.RegularFile, name) { DataStream = new MemoryStream(data) });

    /// <summary>scale 0 + svarint of a 96-bit mantissa, written the long way (test only).</summary>
    static byte[] ZigZagVarint128(decimal v)
    {
        int[] bits = decimal.GetBits(v);
        UInt128 m = (UInt128)(uint)bits[2] << 64 | (UInt128)(uint)bits[1] << 32 | (uint)bits[0];
        UInt128 z = bits[3] < 0 ? m * 2 - 1 : m * 2;
        var o = new System.Collections.Generic.List<byte>();
        while (z >= 0x80) { o.Add((byte)((byte)(z & 0x7F) | 0x80)); z >>= 7; }
        o.Add((byte)z);
        return o.ToArray();
    }
}
