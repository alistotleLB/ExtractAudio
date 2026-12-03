// Tiny windowless launcher so no console window flashes when you use the menu.
//
//   ExtractAudioLauncher.exe <Original|Mp3|Wav> "<video file>"
//     Explorer starts one launcher per selected video, all at about the same moment. The first
//     one gathers the others' files (they hand them over through a named pipe), then starts
//     ExtractAudio.ps1 once for the whole batch: videos are done one after another, with one
//     summary at the end.
//
//   ExtractAudioLauncher.exe Show "extractaudio-show:<file>"
//     Clicking the "done" notification: shows the new audio file in its folder.
//
// Tests set EXTRACTAUDIO_TEST_LOG to a file: Show then writes what it would open there instead
// of opening an Explorer window.
//
// Compiled at install time by the C# compiler that ships with Windows (C# 5: no $"" strings).
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Pipes;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

static class Launcher
{
    const int QuietMs = 800;          // the batch is complete once no file has arrived for this long
    const int MaxGatherMs = 60000;    // never gather for longer than this
    const int HandOverTries = 30;     // tries to reach (or become) the gathering launcher
    const string ShowScheme = "extractaudio-show:";

    static int Main(string[] args)
    {
        if (args.Length < 2) return 1;
        if (args[0] == "Show") return ShowInFolder(args[1]);

        string mode = args[0];
        if (mode != "Original" && mode != "Mp3" && mode != "Wav") return 1;
        List<string> batch = GatherBatch(mode, args[1]);
        if (batch == null) return 0;   // handed to the launcher that is gathering
        return StartScript(mode, batch);
    }

    // One channel per Windows session, menu option and install folder, so a test copy never
    // mixes with the installed one. FNV-1a gives the same number in every process.
    static string ChannelName(string mode)
    {
        string dir = AppDomain.CurrentDomain.BaseDirectory.ToLowerInvariant();
        uint h = 2166136261;
        foreach (char c in dir) { h ^= c; h *= 16777619; }
        return "ExtractAudio-" + Process.GetCurrentProcess().SessionId + "-" + mode + "-" + h.ToString("x8");
    }

    // Returns the whole batch if this launcher gathered it, or null if it handed its file over.
    static List<string> GatherBatch(string mode, string file)
    {
        string name = ChannelName(mode);
        for (int i = 0; i < HandOverTries; i++)
        {
            using (Mutex gate = new Mutex(false, @"Local\" + name))
            {
                bool gatherer;
                try { gatherer = gate.WaitOne(0); }
                catch (AbandonedMutexException) { gatherer = true; }
                if (gatherer)
                {
                    try { return Collect(name, file); }
                    finally { gate.ReleaseMutex(); }
                }
            }
            if (HandOver(name, file)) return null;
        }
        return new List<string> { file };   // could not reach the gatherer: do this one alone
    }

    // Accepts files from the other launchers until none has arrived for QuietMs.
    static List<string> Collect(string name, string first)
    {
        List<string> files = new List<string> { first };
        Stopwatch quiet = Stopwatch.StartNew();
        Stopwatch total = Stopwatch.StartNew();
        while (quiet.ElapsedMilliseconds < QuietMs && total.ElapsedMilliseconds < MaxGatherMs)
        {
            using (NamedPipeServerStream server = new NamedPipeServerStream(name, PipeDirection.InOut, 1,
                PipeTransmissionMode.Byte, PipeOptions.Asynchronous))
            {
                IAsyncResult waiting = server.BeginWaitForConnection(null, null);
                int wait = (int)Math.Max(1, QuietMs - quiet.ElapsedMilliseconds);
                if (!waiting.AsyncWaitHandle.WaitOne(wait)) break;   // closing the pipe ends the wait
                try
                {
                    server.EndWaitForConnection(waiting);
                    string file = ReadMessage(server);
                    if (file == null) continue;
                    if (!files.Contains(file)) files.Add(file);
                    server.WriteByte(1);   // tells the sender its file is in this batch
                    server.Flush();
                    server.WaitForPipeDrain();
                    quiet.Restart();
                }
                catch (IOException) { }   // the sender gave up; it will try again
            }
        }
        return files;
    }

    static bool HandOver(string name, string file)
    {
        try
        {
            using (NamedPipeClientStream pipe = new NamedPipeClientStream(".", name, PipeDirection.InOut))
            {
                pipe.Connect(1000);
                byte[] data = Encoding.UTF8.GetBytes(file);
                pipe.Write(BitConverter.GetBytes(data.Length), 0, 4);
                pipe.Write(data, 0, data.Length);
                pipe.Flush();
                return pipe.ReadByte() == 1;
            }
        }
        catch (Exception) { return false; }
    }

    static string ReadMessage(Stream s)
    {
        byte[] len = ReadExactly(s, 4);
        if (len == null) return null;
        int n = BitConverter.ToInt32(len, 0);
        if (n <= 0 || n > 200000) return null;
        byte[] data = ReadExactly(s, n);
        return data == null ? null : Encoding.UTF8.GetString(data);
    }

    static byte[] ReadExactly(Stream s, int n)
    {
        byte[] buf = new byte[n];
        int got = 0;
        while (got < n)
        {
            int r = s.Read(buf, got, n - got);
            if (r <= 0) return null;
            got += r;
        }
        return buf;
    }

    [DllImport("shlwapi.dll", CharSet = CharSet.Unicode)]
    static extern int StrCmpLogicalW(string a, string b);   // Explorer's own name order

    static int StartScript(string mode, List<string> files)
    {
        files.Sort(delegate(string a, string b) { return StrCmpLogicalW(a, b); });
        string dir = AppDomain.CurrentDomain.BaseDirectory;
        string script = Path.Combine(dir, "ExtractAudio.ps1");
        string powershell = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
        string list;
        try
        {
            list = Path.Combine(Path.GetTempPath(), "ExtractAudio-" + Guid.NewGuid().ToString("N") + ".txt");
            File.WriteAllLines(list, files.ToArray(), new UTF8Encoding(false));
        }
        catch (Exception) { return 2; }

        ProcessStartInfo psi = new ProcessStartInfo();
        psi.FileName = powershell;
        psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File \"" + script + "\" -Mode " + mode +
            " -ListFile \"" + list + "\"";
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        try { Process.Start(psi); }
        catch (Exception) { return 2; }
        return 0;
    }

    // Opens Explorer on the file named in the link, and does nothing else.
    static int ShowInFolder(string link)
    {
        if (!link.StartsWith(ShowScheme, StringComparison.OrdinalIgnoreCase)) return 1;
        string args;
        try
        {
            string path = Uri.UnescapeDataString(link.Substring(ShowScheme.Length)).TrimEnd('/');
            if (path.IndexOf('"') >= 0 || !Path.IsPathRooted(path)) return 1;
            path = Path.GetFullPath(path);
            string folder = Path.GetDirectoryName(path);
            if (File.Exists(path)) args = "/select,\"" + path + "\"";
            else if (folder != null && Directory.Exists(folder)) args = "\"" + folder + "\"";
            else return 1;
        }
        catch (Exception) { return 1; }

        string testLog = Environment.GetEnvironmentVariable("EXTRACTAUDIO_TEST_LOG");
        if (!string.IsNullOrEmpty(testLog))
        {
            File.AppendAllText(testLog, "SHOW: explorer.exe " + args + Environment.NewLine, Encoding.UTF8);
            return 0;
        }
        try { Process.Start("explorer.exe", args); }
        catch (Exception) { return 2; }
        return 0;
    }
}
