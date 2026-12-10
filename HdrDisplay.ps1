# Shared helpers: read/switch Windows HDR per display, and find running game processes.
# Dot-source this file:  . "$PSScriptRoot\HdrDisplay.ps1"

if (-not ('HdrNative' -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

public class HdrDisplayInfo {
    public uint AdapterLow;
    public int AdapterHigh;
    public uint TargetId;
    public string Name;
    public bool Supported;
    public bool On;
    public bool NewApi;
    public string Key { get { return AdapterLow + ":" + AdapterHigh + ":" + TargetId; } }
}

public static class HdrNative {
    [StructLayout(LayoutKind.Sequential)] public struct LUID { public uint Low; public int High; }
    [StructLayout(LayoutKind.Sequential)] public struct PATH_SOURCE_INFO { public LUID adapterId; public uint id; public uint modeInfoIdx; public uint statusFlags; }
    [StructLayout(LayoutKind.Sequential)] public struct RATIONAL { public uint Numerator; public uint Denominator; }
    [StructLayout(LayoutKind.Sequential)] public struct PATH_TARGET_INFO {
        public LUID adapterId; public uint id; public uint modeInfoIdx; public uint outputTechnology; public uint rotation;
        public uint scaling; public RATIONAL refreshRate; public uint scanLineOrdering; public int targetAvailable; public uint statusFlags;
    }
    [StructLayout(LayoutKind.Sequential)] public struct PATH_INFO { public PATH_SOURCE_INFO sourceInfo; public PATH_TARGET_INFO targetInfo; public uint flags; }
    [StructLayout(LayoutKind.Sequential, Size = 64)] public struct MODE_INFO { public uint infoType; public uint id; public LUID adapterId; }
    [StructLayout(LayoutKind.Sequential)] public struct HEADER { public uint type; public uint size; public LUID adapterId; public uint id; }
    // DISPLAYCONFIG_GET_ADVANCED_COLOR_INFO (type 9)
    [StructLayout(LayoutKind.Sequential)] public struct GET_ACI { public HEADER header; public uint value; public uint colorEncoding; public uint bitsPerColorChannel; }
    // DISPLAYCONFIG_GET_ADVANCED_COLOR_INFO_2 (type 15, Windows 11 24H2+)
    [StructLayout(LayoutKind.Sequential)] public struct GET_ACI2 { public HEADER header; public uint value; public uint colorEncoding; public uint bitsPerColorChannel; public uint activeColorMode; }
    // DISPLAYCONFIG_SET_ADVANCED_COLOR_STATE (type 10) / DISPLAYCONFIG_SET_HDR_STATE (type 16)
    [StructLayout(LayoutKind.Sequential)] public struct SET_STATE { public HEADER header; public uint value; }
    // DISPLAYCONFIG_TARGET_DEVICE_NAME (type 2)
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] public struct TARGET_NAME {
        public HEADER header; public uint flags; public uint outputTechnology; public ushort edidManufactureId; public ushort edidProductCodeId;
        public uint connectorInstance;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string monitorFriendlyDeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string monitorDevicePath;
    }

    [DllImport("user32.dll")] static extern int GetDisplayConfigBufferSizes(uint flags, out uint numPaths, out uint numModes);
    [DllImport("user32.dll")] static extern int QueryDisplayConfig(uint flags, ref uint numPaths, [Out] PATH_INFO[] paths, ref uint numModes, [Out] MODE_INFO[] modes, IntPtr topologyId);
    [DllImport("user32.dll", EntryPoint = "DisplayConfigGetDeviceInfo")] static extern int GetAci(ref GET_ACI p);
    [DllImport("user32.dll", EntryPoint = "DisplayConfigGetDeviceInfo")] static extern int GetAci2(ref GET_ACI2 p);
    [DllImport("user32.dll", EntryPoint = "DisplayConfigGetDeviceInfo")] static extern int GetName(ref TARGET_NAME p);
    [DllImport("user32.dll", EntryPoint = "DisplayConfigSetDeviceInfo")] static extern int SetState(ref SET_STATE p);

    [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr h, uint flags, StringBuilder sb, ref uint size);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);

    const uint QDC_ONLY_ACTIVE_PATHS = 2;

    public static List<HdrDisplayInfo> GetDisplays() {
        var result = new List<HdrDisplayInfo>();
        PATH_INFO[] paths = null; MODE_INFO[] modes = null; uint np = 0, nm = 0; int rc = 122;
        for (int attempt = 0; attempt < 5 && rc == 122; attempt++) {
            rc = GetDisplayConfigBufferSizes(QDC_ONLY_ACTIVE_PATHS, out np, out nm);
            if (rc != 0) return result;
            paths = new PATH_INFO[np]; modes = new MODE_INFO[nm];
            rc = QueryDisplayConfig(QDC_ONLY_ACTIVE_PATHS, ref np, paths, ref nm, modes, IntPtr.Zero);
        }
        if (rc != 0) return result;
        var seen = new HashSet<string>();
        for (int i = 0; i < np; i++) {
            var t = paths[i].targetInfo;
            var d = new HdrDisplayInfo { AdapterLow = t.adapterId.Low, AdapterHigh = t.adapterId.High, TargetId = t.id };
            if (!seen.Add(d.Key)) continue;

            var n = new TARGET_NAME();
            n.header.type = 2; n.header.size = (uint)Marshal.SizeOf(typeof(TARGET_NAME)); n.header.adapterId = t.adapterId; n.header.id = t.id;
            d.Name = (GetName(ref n) == 0 && !string.IsNullOrEmpty(n.monitorFriendlyDeviceName)) ? n.monitorFriendlyDeviceName : ("Display " + t.id);

            var a2 = new GET_ACI2();
            a2.header.type = 15; a2.header.size = (uint)Marshal.SizeOf(typeof(GET_ACI2)); a2.header.adapterId = t.adapterId; a2.header.id = t.id;
            if (GetAci2(ref a2) == 0) {
                d.NewApi = true;
                d.Supported = (a2.value & (1u << 4)) != 0;                      // highDynamicRangeSupported
                d.On = (a2.value & (1u << 5)) != 0 || a2.activeColorMode == 2;  // highDynamicRangeUserEnabled / HDR mode
            } else {
                var a = new GET_ACI();
                a.header.type = 9; a.header.size = (uint)Marshal.SizeOf(typeof(GET_ACI)); a.header.adapterId = t.adapterId; a.header.id = t.id;
                if (GetAci(ref a) == 0) {
                    d.Supported = (a.value & 1u) != 0;          // advancedColorSupported
                    d.On = (a.value & 2u) != 0;                 // advancedColorEnabled
                }
            }
            result.Add(d);
        }
        return result;
    }

    // Returns 0 on success, otherwise a Win32 error code.
    public static int SetHdr(HdrDisplayInfo d, bool on) {
        var s = new SET_STATE();
        s.header.type = d.NewApi ? 16u : 10u;
        s.header.size = (uint)Marshal.SizeOf(typeof(SET_STATE));
        s.header.adapterId = new LUID { Low = d.AdapterLow, High = d.AdapterHigh };
        s.header.id = d.TargetId;
        s.value = on ? 1u : 0u;
        int rc = SetState(ref s);
        if (rc != 0 && d.NewApi) {           // fall back to the older call
            s.header.type = 10;
            rc = SetState(ref s);
        }
        return rc;
    }

    [DllImport("psapi.dll", SetLastError = true)] static extern bool EnumProcesses([Out] uint[] ids, uint bytes, out uint bytesReturned);
    [DllImport("psapi.dll")] static extern bool EmptyWorkingSet(IntPtr process);

    // Program path per process id, so each process is looked up once instead of every second.
    static readonly Dictionary<uint, string> pathCache = new Dictionary<uint, string>();
    static uint[] pidBuffer = new uint[1024];
    static int findCalls;

    static string QueryPath(uint pid, StringBuilder sb) {
        IntPtr h = OpenProcess(0x1000, false, (int)pid);     // PROCESS_QUERY_LIMITED_INFORMATION
        if (h == IntPtr.Zero) return null;
        try {
            uint size = (uint)sb.Capacity; sb.Length = 0;
            return QueryFullProcessImageName(h, 0, sb, ref size) ? sb.ToString() : null;
        } finally { CloseHandle(h); }
    }

    static bool IsMatch(string path, string[] folders, string[] excludes) {
        foreach (var f in folders) {
            if (!path.StartsWith(f, StringComparison.OrdinalIgnoreCase)) continue;
            foreach (var x in excludes) { if (path.IndexOf(x, StringComparison.OrdinalIgnoreCase) >= 0) return false; }
            return true;
        }
        return false;
    }

    // Process ids of every matching process found by the last FindProcessUnder call.
    public static uint[] HitPids = new uint[0];

    // Returns the full path of the first running process that lives under one of the folders
    // (each must end with a backslash) and contains none of the excluded fragments; null if none.
    public static string FindProcessUnder(string[] folders, string[] excludes) {
        HitPids = new uint[0];
        if (folders == null || folders.Length == 0) return null;
        uint bytes;
        while (true) {
            if (!EnumProcesses(pidBuffer, (uint)(pidBuffer.Length * 4), out bytes)) return null;
            if (bytes < pidBuffer.Length * 4) break;
            pidBuffer = new uint[pidBuffer.Length * 2];
        }
        if (++findCalls >= 60) { findCalls = 0; pathCache.Clear(); }   // full recheck once a minute
        int n = (int)(bytes / 4);
        var alive = new HashSet<uint>();
        var sb = new StringBuilder(1024);
        string hit = null;
        var hits = new List<uint>();
        for (int i = 0; i < n; i++) {
            uint pid = pidBuffer[i];
            if (pid <= 4) continue;
            alive.Add(pid);
            string path;
            if (!pathCache.TryGetValue(pid, out path)) { path = QueryPath(pid, sb); pathCache[pid] = path; }
            if (path != null && IsMatch(path, folders, excludes)) {
                // A game: confirm it's still the same program (process ids can be reused).
                string now = QueryPath(pid, sb);
                pathCache[pid] = now;
                if (now != null && IsMatch(now, folders, excludes)) { if (hit == null) hit = now; hits.Add(pid); }
            }
        }
        if (pathCache.Count > alive.Count) {
            var gone = new List<uint>();
            foreach (var k in pathCache.Keys) if (!alive.Contains(k)) gone.Add(k);
            foreach (var k in gone) pathCache.Remove(k);
        }
        HitPids = hits.ToArray();
        return hit;
    }

    // Whether any of these processes shows a window: visible, not cloaked, not a tool window, with a
    // size. A game that's quitting usually closes its window seconds before its process ends.
    delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumWindowsProc cb, IntPtr lParam);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int index);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int attr, out int value, int size);
    public static bool HasWindow(uint[] pids) {
        if (pids == null || pids.Length == 0) return false;
        var set = new HashSet<uint>(pids);
        bool found = false;
        EnumWindows((h, l) => {
            uint pid;
            if (!IsWindowVisible(h)) return true;
            GetWindowThreadProcessId(h, out pid);
            if (!set.Contains(pid)) return true;
            if ((GetWindowLong(h, -20) & 0x80) != 0) return true;                 // WS_EX_TOOLWINDOW
            int cloaked;
            if (DwmGetWindowAttribute(h, 14, out cloaked, 4) == 0 && cloaked != 0) return true;   // DWMWA_CLOAKED
            RECT r;   // a minimized game still counts
            if (!IsIconic(h) && (!GetWindowRect(h, out r) || r.Right - r.Left < 64 || r.Bottom - r.Top < 64)) return true;
            found = true; return false;
        }, IntPtr.Zero);
        return found;
    }

    // Frees memory the app isn't using: tidies the .NET heap and hands idle pages back to Windows.
    public static void TrimMemory() {
        GC.Collect(); GC.WaitForPendingFinalizers(); GC.Collect();
        using (var me = Process.GetCurrentProcess()) EmptyWorkingSet(me.Handle);
    }
}
'@
}

function Get-HdrDisplays { [HdrNative]::GetDisplays() }
