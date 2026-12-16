using System;
using System.Diagnostics;
using System.IO;
using System.Threading.Tasks;

namespace Pipou.Native
{
    /// <summary>bsc.exe (libbsc) : the optional CARC codec "bsc" (CARC.md §1.2), decompression only.</summary>
    static class ExternalCodec
    {
        // ponytail: process-wide settings, set by each job from its plan. Every job of one NST gets the same values
        // (AL resolves them from the service folder), so the last writer wins without harm.
        public static string BscPath = "", TempDir = "";

        public static void Configure(string bscPath, string tempDir)
        {
            BscPath = bscPath ?? "";
            TempDir = tempDir ?? "";
        }

        /// <summary>bsc reads the input size by seeking : files only, a pipe breaks it.</summary>
        public static byte[] BscDecompress(byte[] data)
        {
            string dir = TempDir != "" && Directory.Exists(TempDir) ? TempDir : Path.Combine(Path.GetTempPath(), "Pipou.Native");
            Directory.CreateDirectory(dir);
            string inFile = Path.Combine(dir, Guid.NewGuid().ToString("N") + ".tmp"), outFile = inFile + ".out";
            try
            {
                // Temporary attribute before the data lands : the cache manager keeps the file in RAM instead of flushing
                // it, it lives for the few seconds the exe needs
                using (var fs = new FileStream(inFile, FileMode.CreateNew, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete, 1 << 20))
                {
                    File.SetAttributes(inFile, FileAttributes.Temporary);
                    fs.Write(data, 0, data.Length);
                }
                Run($"d \"{inFile}\" \"{outFile}\"");
                return File.ReadAllBytes(outFile);
            }
            finally
            {
                TryDelete(inFile);
                TryDelete(outFile);
            }
        }

        static void Run(string args)
        {
            if (string.IsNullOrEmpty(BscPath) || !File.Exists(BscPath))
                throw new FileNotFoundException($"bsc.exe not found (expected in the service Add-ins folder) : '{BscPath}'. Chunks compressed with \"bsc\" cannot be read without it.");
            var psi = new ProcessStartInfo(BscPath, args)
            {
                UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true
            };
            using (Process p = Process.Start(psi))
            {
                Task<string> err = p.StandardError.ReadToEndAsync();
                p.StandardOutput.ReadToEnd(); // bsc prints its progress there : drained, never shown
                p.WaitForExit();
                if (p.ExitCode != 0)
                    throw new InvalidOperationException($"bsc.exe failed (exit code {p.ExitCode}) : {err.Result.Trim()}");
            }
        }

        static void TryDelete(string path)
        {
            try { File.Delete(path); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }
    }
}
