// HDRAutoSwitch.exe: starts Watch-Hdr.ps1 with no window at all.
// (Windows Terminal ignores PowerShell's -WindowStyle Hidden and shows an empty window, and closing
// that window closes the app. Starting PowerShell from this windowless program avoids both.)
// Built by Install-HdrWatcher.ps1.
using System;
using System.Diagnostics;
using System.IO;

static class HdrAutoSwitchLauncher
{
    [STAThread]
    static int Main(string[] args)
    {
        string dir = AppDomain.CurrentDomain.BaseDirectory;
        string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System),
                                 @"WindowsPowerShell\v1.0\powershell.exe");
        string arguments = "-NoProfile -STA -ExecutionPolicy Bypass -File \"" + Path.Combine(dir, "Watch-Hdr.ps1") + "\"";
        foreach (string a in args) arguments += " \"" + a.Replace("\"", "") + "\"";

        var si = new ProcessStartInfo(ps, arguments);
        si.UseShellExecute = false;
        si.CreateNoWindow = true;
        si.WorkingDirectory = dir;
        using (Process p = Process.Start(si))
        {
            p.WaitForExit();   // stays alive with the app, so Task Scheduler knows it's running
            return p.ExitCode;
        }
    }
}
