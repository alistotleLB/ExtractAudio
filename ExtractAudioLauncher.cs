// Tiny windowless launcher so no console window flashes when you click the menu item.
// Usage: ExtractAudioLauncher.exe <Original|Mp3|Wav> "<video file>"
using System;
using System.Diagnostics;
using System.IO;

static class Launcher
{
    static int Main(string[] args)
    {
        if (args.Length < 2) return 1;

        string mode = args[0];
        string file = args[1];
        string script = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "ExtractAudio.ps1");
        string powershell = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");

        ProcessStartInfo psi = new ProcessStartInfo();
        psi.FileName = powershell;
        psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File \"" + script + "\" -Mode " + mode + " -Path \"" + file + "\"";
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;

        try { Process.Start(psi); }
        catch { return 2; }
        return 0;
    }
}
