using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

namespace Pipou.Native
{
    /// <summary>
    /// AL entry point of the native (on-prem) CARC import engine. AL builds a plan JSON, starts a job, polls GetStatus
    /// every 500 ms and reads GetResult once the job is over. Jobs run on their own worker threads inside the NST
    /// process : static state of an add-in survives the AL call, so a job outlives the call that started it.
    /// Archives are written by the AL engine only.
    /// </summary>
    public static class Engine
    {
        static readonly ConcurrentDictionary<string, Job> Jobs = new ConcurrentDictionary<string, Job>();
        internal static readonly JsonSerializerOptions Json = new JsonSerializerOptions { PropertyNameCaseInsensitive = true, IncludeFields = true };

        public static string Version => "carc-1.0";

        /// <summary>Starts an import (non-blocking). The archive stream is copied to a temp file before returning.</summary>
        public static string StartImport(string planJson, Stream archive)
        {
            var plan = JsonSerializer.Deserialize<ImportPlan>(planJson, Json);
            string path = Job.NewTempFile();
            using (var f = File.Create(path)) archive.CopyTo(f);
            return Register(new ImportJob(plan, path));
        }

        public static string GetStatus(string jobId)
        {
            if (!Jobs.TryGetValue(jobId ?? "", out Job job)) return "{\"state\":\"unknown\"}";
            job.LastPolled = DateTime.UtcNow;
            return job.StatusJson();
        }

        /// <summary>Blocks until the job is over and returns its result. An import job is dropped here.</summary>
        public static string GetResult(string jobId)
        {
            Job job = Get(jobId) ?? throw new InvalidOperationException($"Job {jobId} not found.");
            job.Task.Wait();
            string json = job.ResultJson();
            if (job is ImportJob) Drop(job);
            return json;
        }

        /// <summary>Asks the workers to stop at the next chunk. A finished job is dropped.</summary>
        public static void Cancel(string jobId)
        {
            if (!Jobs.TryGetValue(jobId ?? "", out Job job)) return;
            job.CancelRequested = true;
            job.Cts.Cancel();
            if (job.Task.IsCompleted) Drop(job);
        }

        static Job Get(string jobId) => Jobs.TryGetValue(jobId ?? "", out Job job) ? job : null;

        static string Register(Job job)
        {
            // Housekeeping : a job nobody polled for 30 min after completion is dropped with its temp file
            foreach (Job old in Jobs.Values)
                if (old.Task.IsCompleted && DateTime.UtcNow - old.LastPolled > TimeSpan.FromMinutes(30)) Drop(old);
            Jobs[job.Id] = job;
            job.Start();
            return job.Id;
        }

        static void Drop(Job job)
        {
            Jobs.TryRemove(job.Id, out _);
            job.Cleanup();
        }
    }

    /// <summary>Thread status ordinals : same members as the AL option "TOO Pipou Thread".Status.</summary>
    static class WorkerStatus
    {
        public const int Idle = 0, Starting = 1, Exporting = 2, Compressing = 3, Importing = 4, Committing = 5,
            Decompressing = 6, Completed = 7, Error = 8, Truncating = 9, Rebuilding = 10;
    }

    sealed class Worker
    {
        public int No;
        public volatile int Status = WorkerStatus.Starting;
        public volatile string Table = "";
        public volatile string File = "";
        public volatile int Pct;
        public long RecordsDone;
        public long ChunkBytes; // import : bytes of the current chunk already counted in BytesCompressed
    }

    abstract class Job
    {
        public readonly string Id = Guid.NewGuid().ToString("N");
        public readonly CancellationTokenSource Cts = new CancellationTokenSource();
        public readonly ConcurrentQueue<JsonObject> Errors = new ConcurrentQueue<JsonObject>();
        protected readonly Stopwatch Clock = new Stopwatch();
        protected DateTime StartedAt;
        public Task Task;
        public volatile string State = "running";
        public volatile bool CancelRequested; // Engine.Cancel only : Cts is also cancelled on internal failures
        public string FailMessage = "";
        public DateTime LastPolled = DateTime.UtcNow;
        public Worker[] Workers = Array.Empty<Worker>();
        public long RecordsDone, RecordsTotal, BytesRaw, BytesCompressed, BytesTotal; // BytesTotal : import only (archive bytes to load)

        protected abstract void Run();
        protected abstract JsonObject Result();
        public virtual void Cleanup() { }

        public void Start()
        {
            StartedAt = DateTime.UtcNow;
            Clock.Start();
            Task = Task.Factory.StartNew(() =>
            {
                try
                {
                    Run();
                    State = CancelRequested ? "cancelled" : "done";
                }
                catch (Exception ex)
                {
                    FailMessage = Flatten(ex);
                    State = CancelRequested ? "cancelled" : "failed";
                }
                finally
                {
                    Clock.Stop();
                    LastPolled = DateTime.UtcNow;
                }
            }, TaskCreationOptions.LongRunning);
        }

        /// <summary>Runs <paramref name="work"/> on <paramref name="count"/> threads, each pulling items from the queue in order.</summary>
        protected void RunWorkers<T>(IEnumerable<T> itemsInOrder, int count, Action<Worker, T> work)
        {
            var queue = new ConcurrentQueue<T>(itemsInOrder);
            count = Math.Max(1, Math.Min(count, Math.Max(1, queue.Count)));
            Workers = Enumerable.Range(1, count).Select(n => new Worker { No = n }).ToArray();
            var threads = Workers.Select(w => new Thread(() =>
            {
                while (!Cts.IsCancellationRequested && queue.TryDequeue(out T item))
                {
                    // Never let an exception escape a thread : an unhandled one terminates the whole NST process
                    try { work(w, item); }
                    catch (OperationCanceledException) { }
                    catch (Exception ex) { AddError(w.Table, w.File, Flatten(ex)); }
                }
                w.Status = WorkerStatus.Completed;
                w.Table = ""; w.File = "";
            }) { IsBackground = true, Name = "Pipou.Native worker " + w.No }).ToList();
            threads.ForEach(t => t.Start());
            threads.ForEach(t => t.Join());
        }

        protected void AddError(string table, string file, string message) =>
            Errors.Enqueue(new JsonObject { ["table"] = table ?? "", ["file"] = file ?? "", ["message"] = message });

        public string StatusJson()
        {
            var workers = new JsonArray();
            foreach (Worker w in Workers)
                workers.Add(new JsonObject
                {
                    ["no"] = w.No, ["status"] = w.Status, ["table"] = w.Table, ["file"] = w.File, ["pct"] = w.Pct,
                    ["recordsDone"] = Interlocked.Read(ref w.RecordsDone)
                });
            return new JsonObject
            {
                ["state"] = State, ["message"] = FailMessage, ["started"] = StartedAt.ToString("o"), ["elapsedMs"] = Clock.ElapsedMilliseconds,
                ["recordsDone"] = Interlocked.Read(ref RecordsDone), ["recordsTotal"] = RecordsTotal,
                ["bytesRaw"] = Interlocked.Read(ref BytesRaw), ["bytesCompressed"] = Interlocked.Read(ref BytesCompressed), ["bytesTotal"] = BytesTotal,
                ["workers"] = workers, ["errors"] = ErrorsArray()
            }.ToJsonString();
        }

        public string ResultJson()
        {
            JsonObject r = Result();
            r["state"] = State;
            r["message"] = FailMessage;
            r["durationMs"] = Clock.ElapsedMilliseconds;
            r["recordsDone"] = Interlocked.Read(ref RecordsDone);
            r["bytesRaw"] = Interlocked.Read(ref BytesRaw);
            r["bytesCompressed"] = Interlocked.Read(ref BytesCompressed);
            r["errors"] = ErrorsArray();
            return r.ToJsonString();
        }

        JsonArray ErrorsArray()
        {
            var a = new JsonArray();
            foreach (JsonObject e in Errors) a.Add(e.DeepClone());
            return a;
        }

        public static string NewTempFile()
        {
            string dir = Path.Combine(Path.GetTempPath(), "Pipou.Native");
            Directory.CreateDirectory(dir);
            return Path.Combine(dir, Guid.NewGuid().ToString("N") + ".tar");
        }

        protected static void TryDelete(string path)
        {
            try { if (!string.IsNullOrEmpty(path)) File.Delete(path); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }

        public static string Flatten(Exception ex)
        {
            if (ex is AggregateException ag && ag.InnerExceptions.Count == 1) ex = ag.InnerExceptions[0];
            string msg = ex.Message;
            for (Exception i = ex.InnerException; i != null; i = i.InnerException) msg += " -> " + i.Message;
            return msg;
        }
    }
}
