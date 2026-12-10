# HDR display info for HDR Valet: reads each HDR monitor's brightness (from its Windows HDR color
# profile, e.g. the one Windows HDR Calibration makes, otherwise from what the monitor reports to games)
# and suggests in-game HDR settings. Dot-source it; the window needs Watch-Hdr.ps1's Write-Log.

if (-not ('HdrLum' -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

public class HdrMonitorInfo {
    public string Name, Key, GdiName;
    public double DxgiMin = -1, DxgiMax = -1, DxgiFull = -1;   // what games are told (DXGI)
    public bool DxgiHdrActive;
    public string ProfileName;                                  // Windows HDR (advanced color) profile, if any
    public double ProfileMin = -1, ProfileMax = -1;
    public double EdidMax = -1, EdidFull = -1, EdidMin = -1;   // the monitor's own HDR info (EDID)
    public List<string> OtherProfiles = new List<string>();     // other HDR profiles for this monitor: "name|peak"
    public string Error;
}

public static class HdrLum {
    [StructLayout(LayoutKind.Sequential)] public struct LUID { public uint Low; public int High; }
    [StructLayout(LayoutKind.Sequential)] struct PSI { public LUID adapterId; public uint id; public uint modeInfoIdx; public uint statusFlags; }
    [StructLayout(LayoutKind.Sequential)] struct RAT { public uint N; public uint D; }
    [StructLayout(LayoutKind.Sequential)] struct PTI {
        public LUID adapterId; public uint id; public uint modeInfoIdx; public uint outputTechnology; public uint rotation;
        public uint scaling; public RAT refreshRate; public uint scanLineOrdering; public int targetAvailable; public uint statusFlags;
    }
    [StructLayout(LayoutKind.Sequential)] struct PATH { public PSI src; public PTI tgt; public uint flags; }
    [StructLayout(LayoutKind.Sequential, Size = 64)] struct MODE { public uint infoType; public uint id; public LUID adapterId; }
    [StructLayout(LayoutKind.Sequential)] struct HEADER { public uint type; public uint size; public LUID adapterId; public uint id; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct SOURCE_NAME {
        public HEADER header; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string gdiName;
    }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct TARGET_NAME {
        public HEADER header; public uint flags; public uint outputTechnology; public ushort edidManufactureId; public ushort edidProductCodeId;
        public uint connectorInstance;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string friendly;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string devicePath;
    }

    [DllImport("user32.dll")] static extern int GetDisplayConfigBufferSizes(uint flags, out uint np, out uint nm);
    [DllImport("user32.dll")] static extern int QueryDisplayConfig(uint flags, ref uint np, [Out] PATH[] p, ref uint nm, [Out] MODE[] m, IntPtr topo);
    [DllImport("user32.dll", EntryPoint = "DisplayConfigGetDeviceInfo")] static extern int GetSourceName(ref SOURCE_NAME p);
    [DllImport("user32.dll", EntryPoint = "DisplayConfigGetDeviceInfo")] static extern int GetTargetName(ref TARGET_NAME p);
    [DllImport("mscms.dll", CharSet = CharSet.Unicode)] static extern int ColorProfileGetDisplayDefault(int scope, LUID targetAdapterId, uint sourceId, int profileType, int profileSubType, out IntPtr profileName);
    [DllImport("kernel32.dll")] static extern IntPtr LocalFree(IntPtr p);
    [DllImport("dxgi.dll")] static extern int CreateDXGIFactory1(ref Guid riid, out IntPtr factory);

    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int EnumFn(IntPtr self, uint index, out IntPtr obj);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int QiFn(IntPtr self, ref Guid iid, out IntPtr obj);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate uint ReleaseFn(IntPtr self);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int Desc1Fn(IntPtr self, IntPtr desc);

    static T Slot<T>(IntPtr obj, int slot) where T : class {
        IntPtr vtbl = Marshal.ReadIntPtr(obj);
        return Marshal.GetDelegateForFunctionPointer(Marshal.ReadIntPtr(vtbl, slot * IntPtr.Size), typeof(T)) as T;
    }
    static void Release(IntPtr o) { if (o != IntPtr.Zero) Slot<ReleaseFn>(o, 2)(o); }

    class DxgiOut { public string Gdi; public double Min, Max, Full; public bool Hdr; }

    // IDXGIOutput6::GetDesc1 for every output: the luminance values games read.
    static List<DxgiOut> ReadDxgi() {
        var list = new List<DxgiOut>();
        Guid iidFactory1 = new Guid("770aae78-f26f-4dba-a829-253c83d1b387");
        Guid iidOutput6 = new Guid("068346e8-aaec-4b84-add7-137f513f77a1");
        IntPtr factory;
        if (CreateDXGIFactory1(ref iidFactory1, out factory) != 0) return list;
        try {
            for (uint a = 0; ; a++) {
                IntPtr adapter;
                if (Slot<EnumFn>(factory, 12)(factory, a, out adapter) != 0) break;      // EnumAdapters1
                try {
                    for (uint o = 0; ; o++) {
                        IntPtr output;
                        if (Slot<EnumFn>(adapter, 7)(adapter, o, out output) != 0) break; // EnumOutputs
                        try {
                            IntPtr out6;
                            if (Slot<QiFn>(output, 0)(output, ref iidOutput6, out out6) != 0) continue;
                            IntPtr buf = Marshal.AllocHGlobal(256);
                            try {
                                if (Slot<Desc1Fn>(out6, 27)(out6, buf) == 0) {              // GetDesc1
                                    var d = new DxgiOut();
                                    d.Gdi = Marshal.PtrToStringUni(buf, 32).TrimEnd('\0');
                                    d.Hdr = Marshal.ReadInt32(buf, 100) == 12;              // DXGI_COLOR_SPACE_RGB_FULL_G2084_NONE_P2020
                                    d.Min = BitConverter.ToSingle(BitConverter.GetBytes(Marshal.ReadInt32(buf, 136)), 0);
                                    d.Max = BitConverter.ToSingle(BitConverter.GetBytes(Marshal.ReadInt32(buf, 140)), 0);
                                    d.Full = BitConverter.ToSingle(BitConverter.GetBytes(Marshal.ReadInt32(buf, 144)), 0);
                                    list.Add(d);
                                }
                            } finally { Marshal.FreeHGlobal(buf); Release(out6); }
                        } finally { Release(output); }
                    }
                } finally { Release(adapter); }
            }
        } finally { Release(factory); }
        return list;
    }

    static int BE32(byte[] b, int i) { return (b[i] << 24) | (b[i + 1] << 16) | (b[i + 2] << 8) | b[i + 3]; }

    // Reads min/max luminance from an ICC profile's MHC2 tag (what Windows HDR Calibration writes).
    public static bool ReadProfileLuminance(string path, out double min, out double max) {
        min = -1; max = -1;
        byte[] b = File.ReadAllBytes(path);
        if (b.Length < 132) return false;
        int n = BE32(b, 128);
        for (int i = 0; i < n && 132 + 12 * i + 12 <= b.Length; i++) {
            int t = 132 + 12 * i;
            string sig = Encoding.ASCII.GetString(b, t, 4);
            int off = BE32(b, t + 4);
            if (sig == "MHC2" && off + 20 <= b.Length) {
                min = BE32(b, off + 12) / 65536.0;
                max = BE32(b, off + 16) / 65536.0;
                return max > 0;
            }
        }
        return false;
    }

    // The monitor's HDR static metadata block (CTA-861 extended tag 6) from its EDID in the registry.
    static void ReadEdid(string devicePath, HdrMonitorInfo m) {
        // \\?\DISPLAY#DELA1E2#5&abc&0&UID4352#{e6f07b5f-...}  ->  DISPLAY\DELA1E2\5&abc&0&UID4352
        if (string.IsNullOrEmpty(devicePath)) return;
        string[] parts = devicePath.Replace(@"\\?\", "").Split('#');
        if (parts.Length < 3) return;
        string key = @"SYSTEM\CurrentControlSet\Enum\" + parts[0] + @"\" + parts[1] + @"\" + parts[2] + @"\Device Parameters";
        using (var k = Microsoft.Win32.Registry.LocalMachine.OpenSubKey(key)) {
            byte[] e = k == null ? null : k.GetValue("EDID") as byte[];
            if (e == null) return;
            for (int blk = 128; blk + 128 <= e.Length; blk += 128) {
                if (e[blk] != 0x02) continue;                       // CTA extension
                int end = blk + e[blk + 2];
                for (int i = blk + 4; i < end && i < blk + 127; ) {
                    int tag = e[i] >> 5, len = e[i] & 31;
                    if (tag == 7 && len >= 3 && e[i + 1] == 6) {     // extended tag 6: HDR static metadata
                        if (len >= 4 && e[i + 4] != 0) m.EdidMax = 50 * Math.Pow(2, e[i + 4] / 32.0);
                        if (len >= 5 && e[i + 5] != 0) m.EdidFull = 50 * Math.Pow(2, e[i + 5] / 32.0);
                        if (len >= 6 && m.EdidMax > 0) m.EdidMin = m.EdidMax * Math.Pow(e[i + 6] / 255.0, 2) / 100;
                        return;
                    }
                    i += len + 1;
                }
            }
        }
    }

    // HDR (advanced color) profiles linked to the monitor: the ICMProfileAC list Windows keeps per
    // monitor driver key, per user (HKCU) or system-wide (the monitor's class key).
    static List<string> GetHdrProfileNames(string devicePath) {
        var names = new List<string>();
        if (string.IsNullOrEmpty(devicePath)) return names;
        string[] parts = devicePath.Replace(@"\\?\", "").Split('#');
        if (parts.Length < 3) return names;
        string driver;
        using (var k = Microsoft.Win32.Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Enum\" + parts[0] + @"\" + parts[1] + @"\" + parts[2]))
            driver = k == null ? null : k.GetValue("Driver") as string;
        if (string.IsNullOrEmpty(driver)) return names;
        var keys = new[] {
            Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows NT\CurrentVersion\ICM\ProfileAssociations\Display\" + driver),
            Microsoft.Win32.Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Control\Class\" + driver) };
        foreach (var k in keys) {
            if (k == null) continue;
            using (k) {
                object v = k.GetValue("ICMProfileAC");
                var list = v as string[];
                if (list == null && v is string) list = ((string)v).Split(new[] { '\0' }, StringSplitOptions.RemoveEmptyEntries);
                if (list != null) foreach (var s in list) if (!string.IsNullOrEmpty(s) && !names.Contains(s)) names.Add(s);
            }
        }
        return names;
    }

    public static List<HdrMonitorInfo> Read() {
        var result = new List<HdrMonitorInfo>();
        uint np, nm;
        if (GetDisplayConfigBufferSizes(2, out np, out nm) != 0) return result;
        var paths = new PATH[np]; var modes = new MODE[nm];
        if (QueryDisplayConfig(2, ref np, paths, ref nm, modes, IntPtr.Zero) != 0) return result;
        List<DxgiOut> dxgi;
        try { dxgi = ReadDxgi(); } catch { dxgi = new List<DxgiOut>(); }
        string colorDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), @"spool\drivers\color");
        var seen = new HashSet<string>();
        for (int i = 0; i < np; i++) {
            var p = paths[i];
            var m = new HdrMonitorInfo();
            m.Key = p.tgt.adapterId.Low + ":" + p.tgt.adapterId.High + ":" + p.tgt.id;
            if (!seen.Add(m.Key)) continue;
            try {
                var tn = new TARGET_NAME();
                tn.header.type = 2; tn.header.size = (uint)Marshal.SizeOf(typeof(TARGET_NAME)); tn.header.adapterId = p.tgt.adapterId; tn.header.id = p.tgt.id;
                bool named = GetTargetName(ref tn) == 0;
                m.Name = (named && !string.IsNullOrEmpty(tn.friendly)) ? tn.friendly : ("Display " + p.tgt.id);
                if (named) { try { ReadEdid(tn.devicePath, m); } catch { } }
                var sn = new SOURCE_NAME();
                sn.header.type = 1; sn.header.size = (uint)Marshal.SizeOf(typeof(SOURCE_NAME)); sn.header.adapterId = p.src.adapterId; sn.header.id = p.src.id;
                if (GetSourceName(ref sn) == 0) m.GdiName = sn.gdiName;
                foreach (var d in dxgi) {
                    if (string.Equals(d.Gdi, m.GdiName, StringComparison.OrdinalIgnoreCase)) {
                        m.DxgiMin = d.Min; m.DxgiMax = d.Max; m.DxgiFull = d.Full; m.DxgiHdrActive = d.Hdr;
                    }
                }
                // The display's default HDR (advanced color) profile: user setting first, then system-wide.
                foreach (int scope in new[] { 1, 0 }) {
                    IntPtr name;
                    try {
                        if (ColorProfileGetDisplayDefault(scope, p.tgt.adapterId, p.src.id, 0 /*ICC*/, 8 /*extended display color mode*/, out name) == 0 && name != IntPtr.Zero) {
                            m.ProfileName = Marshal.PtrToStringUni(name);
                            LocalFree(name);
                            break;
                        }
                    } catch (EntryPointNotFoundException) { break; }
                }
                if (!string.IsNullOrEmpty(m.ProfileName)) {
                    string f = Path.IsPathRooted(m.ProfileName) ? m.ProfileName : Path.Combine(colorDir, m.ProfileName);
                    double mn, mx;
                    if (File.Exists(f) && ReadProfileLuminance(f, out mn, out mx)) { m.ProfileMin = mn; m.ProfileMax = mx; }
                }
                // Other HDR calibration profiles added to this monitor (e.g. one per monitor HDR mode).
                if (named) {
                    foreach (string pn in GetHdrProfileNames(tn.devicePath)) {
                        if (string.Equals(pn, m.ProfileName, StringComparison.OrdinalIgnoreCase)) continue;
                        string f = Path.IsPathRooted(pn) ? pn : Path.Combine(colorDir, pn);
                        double mn, mx;
                        try {
                            if (File.Exists(f) && ReadProfileLuminance(f, out mn, out mx)) {
                                string entry = pn + "|" + mx;
                                if (!m.OtherProfiles.Contains(entry)) m.OtherProfiles.Add(entry);
                            }
                        } catch { }
                    }
                }
            } catch (Exception e) { m.Error = e.Message; }
            result.Add(m);
        }
        return result;
    }
}
'@
}

$script:hiForm = $null
$script:hiGame = $null
$HdrCalibrationPfn = 'MicrosoftCorporationII.WindowsHDRCalibration_8wekyb3d8bbwe'

# Per-game HDR settings, shown in HDR display info while that game is running.
#   Match     regex on the game's name in the game list (the first match wins)
#   Settings  rows of (setting name, value). In a value, {peak} {paper} {ui} are the nits suggested
#             for your monitor. A value can also be a scriptblock that gets the advice ($a.Peak etc.)
#             and returns the text, for settings that follow a table of display peaks.
#   Note      how to fine-tune it by eye, or anything else worth knowing.
#   Source    where the numbers come from, shown after the note.
# Sources: HDR Game Analysis (hdrgameanalysis.com), which measures what each game really outputs,
# where it covers the game; otherwise each game's HDR notes on PCGamingWiki.
$HdrGameTips = @(
    @{ Match = '^Alan Wake (2|II)\b'
       Settings = @(
           @('Peak brightness', 'Automatic, from Windows HDR Calibration'),
           @('Game brightness', '50 (the default, about 200 nits)'))
       Note = 'The game outputs exactly the peak you set in Windows HDR Calibration, so calibrate first. Raise brightness a little in a bright room (it goes up to about 500 nits).'
       Source = 'HDR Game Analysis' }
    @{ Match = '^CONTROL Resonant'
       Settings = @(
           @('Peak brightness', 'Automatic, from Windows HDR Calibration'),
           @('HDR brightness', '50 (the default)'),
           @('UI brightness', '50 (the default, about 180 nits)'))
       Note = 'Raising HDR brightness only lifts the foggy shadows and the already very bright highlights. On PC, the RenoDX HDR mod fixes the oversaturated colors and tames the brightest areas. Turn off lens distortion (chromatic aberration) and vignette.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Control( Ultimate Edition)?$'
       Settings = @(
           @('Peak brightness', 'Automatic, from Windows HDR Calibration'),
           @('m_eHDRPreset in renderer.ini', '2'))
       Note = "Control's menu HDR only reaches about 275 nits. The real HDR is hidden: close the game, open its renderer.ini settings file and set m_eHDRPreset to 2. The Game Pass version has no HDR."
       Source = 'HDR Game Analysis' }
    @{ Match = '^Cyberpunk 2077'
       # Patch 2.51 table, per display peak: Maximum Brightness, Tone-Mapping Midpoint, Paper White slider.
       # The game outputs about 1.25x the Maximum Brightness value, hence about 0.8x the display's peak.
       Settings = @(
           @('HDR mode', 'HDR10 PQ'),
           @('Maximum brightness', { param($a) if (-not $a.Peak) { return 'About 0.8x your peak' }; if ($a.Peak -lt 400) { return "$([int]([Math]::Round($a.Peak * 0.8 / 10) * 10))" }
                                     "$([int]([Math]::Round((Get-HdrTableValue $a.Peak @(400,330, 600,490, 800,640, 1000,800, 1250,1000, 1500,1190, 1750,1390, 2000,1590, 2500,1990, 3000,2390) -Interpolate) / 10) * 10))" }),
           @('Tone-mapping midpoint', { param($a) if (-not $a.Peak) { return '0.9' }
                                        (Get-HdrTableValue $a.Peak @(400,0.7, 600,0.8, 800,0.9, 1500,1.0)).ToString('0.0', [Globalization.CultureInfo]::InvariantCulture) }),
           @('Paper white (sets HUD brightness)', { param($a) if (-not $a.Peak) { return '200' }
                                                    "$(Get-HdrTableValue $a.Peak @(400,100, 600,140, 800,170, 1000,200))" }),
           @('HDR10 PQ saturation', '0'),
           @('Film grain', 'Off'))
       Note = "Maximum brightness is set below your peak because the game outputs about 1.25x what the slider says. If daytime looks too bright, lower the midpoint by 0.1. With film grain on, set maximum brightness to your full peak and the midpoint to 0.8."
       Source = 'HDR Game Analysis, patch 2.51' }
    @{ Match = '^DEATH STRANDING'
       Settings = @(, @('Luminosity', 'Match your peak, {peak} nits'))
       Note = "The HDR option only shows up in the game's settings while Windows HDR is on, which HDR Valet does as the game starts. Use the slider's on-screen guide."
       Source = 'PCGamingWiki' }
    @{ Match = '^FINAL FANTASY VII REBIRTH'
       # Measured HDR luminance steps: 1 = 330 nits ... 10 = 1000 nits.
       Settings = @(
           @('Brightness', '0 (1 or 2 in a bright room)'),
           @('HDR luminance', { param($a) if (-not $a.Peak) { return '10' }
                                $n = Get-HdrTableValue $a.Peak @(330,1, 400,2, 480,3, 550,4, 630,5, 700,6, 780,7, 850,8, 930,9, 1000,10)
                                "$n ($(@(330,400,480,550,630,700,780,850,930,1000)[$n - 1]) nits)" }))
       Note = 'Brightness raises the black level too, so keep it low. The game stops at 1000 nits; on PC the RenoDX HDR mod adds better settings and up to 4000 nits.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^FINAL FANTASY VII REMAKE'
       Settings = @()
       Note = "Use the game's own HDR brightness screen. Some indoor areas (Seventh Heaven, Cloud's apartment) look much brighter than the rest: that's the game, not your settings."
       Source = 'PCGamingWiki and player reports' }
    @{ Match = '^Monster Hunter Wilds'
       # Measured peak per Max Brightness value (with Highlight Brightness 20): 10 = 500, 15 = 600,
       # 25 = 700, 50 = 800, 100 = 885 nits. Pick the highest that the display can show.
       Settings = @(
           @('Max brightness', { param($a) if (-not $a.Peak) { return '100' }
                                 if ($a.Peak -lt 500) { return '10 or a little lower' }
                                 "$(Get-HdrTableValue $a.Peak @(500,10, 600,15, 700,25, 800,50, 885,100))" }),
           @('Highlight brightness', '20'),
           @('Overall brightness', { param($a) if ($a.Peak -and $a.Peak -lt 800) { '9 (or 8)' } else { '10 (the default)' } }),
           @('Shadow brightness', '8'),
           @('UI brightness', '10 (150 nits) or 11 (200 nits)'))
       Note = "Don't use the game's peak brightness setup screen: it shows much more than the game outputs. Wilds' HDR stops at about 885 nits. On PC, the RenoDX HDR mod is recommended. Measured in the demo."
       Source = 'HDR Game Analysis' }
)

# Looks up a value from a table of (display peak, value) pairs: the row for the highest peak the
# display reaches (the first row if it's below all of them), or with -Interpolate, in between rows.
function Get-HdrTableValue([double]$peak, [object[]]$pairs, [switch]$Interpolate) {
    $keys = @(for ($i = 0; $i -lt $pairs.Count; $i += 2) { [double]$pairs[$i] })
    $vals = @(for ($i = 1; $i -lt $pairs.Count; $i += 2) { $pairs[$i] })
    if ($peak -le $keys[0]) { return $vals[0] }
    for ($i = $keys.Count - 1; $i -ge 0; $i--) {
        if ($peak -ge $keys[$i]) {
            if (-not $Interpolate -or $i -eq $keys.Count - 1) { return $vals[$i] }
            $f = ($peak - $keys[$i]) / ($keys[$i + 1] - $keys[$i])
            return $vals[$i] + $f * ($vals[$i + 1] - $vals[$i])
        }
    }
}
$HdrSliderHelp = ('Some games have an extra slider such as tone-mapping midpoint, exposure or HDR brightness. Lower means ' +
    'darker mid-tones and deeper blacks; higher means brighter but flatter. Start at the default and adjust until dark ' +
    'scenes are dark but you can still see into the shadows.')

function Get-HdrGameTip([string]$game) {
    if (-not $game) { return $null }
    foreach ($t in $HdrGameTips) { if ($game -match $t.Match) { return $t } }
    $null
}

# Fills in {peak} {paper} {ui} from the monitor's advice ($null if it has none).
function Expand-HdrTipValue($v, $a) {
    if ($v -is [scriptblock]) { return [string](& $v $a) }
    if ($v -notmatch '\{') { return $v }
    if (-not $a -or -not $a.Peak) { return $null }
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $v.Replace('{peak}', "$($a.Peak)").Replace('{paper}', "$($a.PaperWhite)").Replace('{ui}', "$($a.UI)").
       Replace('{paper80}', ($a.PaperWhite / 80).ToString('0.0#', $inv)).Replace('{ui80}', ($a.UI / 80).ToString('0.0#', $inv))
}

# Turns a monitor's peak brightness into starting points for a game's HDR settings.
function Get-HdrAdvice($m) {
    $peak = $null; $cal = $false
    if ($m.ProfileMax -gt 0) {
        $peak = $m.ProfileMax; $cal = $true
        $src = "From your HDR calibration profile `"$([IO.Path]::GetFileNameWithoutExtension($m.ProfileName))`"."
    } elseif ($m.DxgiHdrActive -and $m.DxgiMax -gt 0) {
        $peak = $m.DxgiMax; $src = 'Reported by the monitor itself (not calibrated).'
    } elseif ($m.EdidMax -gt 0) {
        $peak = $m.EdidMax; $src = 'Reported by the monitor itself (not calibrated).'
    } else {
        $src = "This monitor doesn't report its HDR brightness."
    }
    if (-not $peak) { return [pscustomobject]@{ Peak = $null; PaperWhite = $null; UI = $null; Source = $src; Calibrated = $false; Tier = $null; TrueBlack = $false; Notes = @() } }
    $r10 = { param($v) [int]([Math]::Round($v / 10) * 10) }

    # Black level (calibration profile first, then the monitor's own report) and how bright it can
    # keep the whole screen. OLEDs report (near) 0 nits; LCDs report something above that.
    $black = if ($cal -and $m.ProfileMin -ge 0) { $m.ProfileMin } elseif ($m.EdidMin -ge 0) { $m.EdidMin } elseif ($m.DxgiHdrActive -and $m.DxgiMin -ge 0) { $m.DxgiMin } else { -1 }
    $full = if ($m.EdidFull -gt 0) { $m.EdidFull } elseif ($m.DxgiHdrActive -and $m.DxgiFull -gt 0 -and $m.DxgiFull -lt $m.DxgiMax) { $m.DxgiFull } else { -1 }
    $trueBlack = $black -ge 0 -and $black -le 0.005

    # Closest VESA DisplayHDR tier (displayhdr.org): 400, 500, 600, 1000, 1400, plain or True Black.
    $tierPeak = @(400, 500, 600, 1000, 1400 | Where-Object { $peak -ge $_ * 0.95 }) | Select-Object -Last 1
    $tier = if (-not $tierPeak) { 'Below DisplayHDR 400' }
            else { 'DisplayHDR ' + $(if ($trueBlack) { 'True Black ' } else { '' }) + $tierPeak + $(if ($peak -ge 1900) { ' or brighter' } else { '' }) }

    # Paper white: about a fifth of peak, kept between 100 and 250 nits (and at most half of peak),
    # so normal scenes look right and highlights still have room to shine. It also stays under what
    # the screen can hold full-screen (OLEDs dim big bright areas), so bright scenes don't dim.
    $paper = [Math]::Min([Math]::Min(250, [Math]::Max(100, $peak * 0.2)), $peak / 2)
    if ($full -gt 0) { $paper = [Math]::Max(100, [Math]::Min($paper, $full * 0.8)) }

    $notes = @()
    if (-not $trueBlack -and $peak -lt 500) {
        $notes += ("Screens in the DisplayHDR 400 class can't dim parts of the picture, so HDR often looks washed out " +
            "or grayer than SDR. If a game looks better without HDR, untick it in Edit game list.")
    } elseif (-not $trueBlack -and $peak -lt 1000) {
        $notes += ("Screens in this class dim the picture in zones, so bright things on a dark background can have a glow " +
            "(blooming). If it's distracting, try the monitor's local dimming setting.")
    }
    if ($full -gt 0 -and $full -lt $peak * 0.5) {
        $notes += ("The monitor reports it can keep about $(& $r10 $full) nits across the whole screen, so very bright " +
            "full-screen scenes dim a little. That's normal for screens like this.")
    }
    if ($peak -ge 1400) {
        $notes += "Some games' peak brightness sliders stop at 1000 nits or so. If one doesn't go up to $(& $r10 $peak), set it to its maximum."
    }
    [pscustomobject]@{
        Peak       = & $r10 $peak
        PaperWhite = & $r10 $paper
        UI         = & $r10 ($paper * 0.75)       # UI a bit dimmer than paper white: easier on the eyes and on OLEDs
        Source     = $src
        Calibrated = $cal
        Tier       = $tier
        TrueBlack  = $trueBlack
        Notes      = $notes
    }
}

function Show-HdrInfoWindow {
    if ($script:hiForm -and -not $script:hiForm.IsDisposed) {
        if ($script:hiForm.WindowState -eq 'Minimized') { $script:hiForm.WindowState = 'Normal' }
        $script:hiForm.Activate(); return
    }
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'HDR Valet - HDR display info'; $f.Font = New-Object System.Drawing.Font('Segoe UI', 9.75)
    $f.FormBorderStyle = 'FixedSingle'; $f.MaximizeBox = $false; $f.StartPosition = 'CenterScreen'
    $f.AutoSize = $true; $f.AutoSizeMode = 'GrowAndShrink'
    $ico = Join-Path $PSScriptRoot 'hdr-icon.ico'
    if (Test-Path $ico) { $f.Icon = New-Object System.Drawing.Icon $ico }
    $root = New-Object System.Windows.Forms.FlowLayoutPanel
    $root.FlowDirection = 'TopDown'; $root.WrapContents = $false; $root.AutoSize = $true
    $f.Controls.Add($root)
    $script:hiForm = $f; $script:hiRoot = $root
    $f.add_FormClosed({ $script:hiForm = $null })
    Update-HdrInfoContent
    $f.Show(); $f.Activate()
}

# Called every tick: rebuilds the window when a game starts or closes while it's open.
function Sync-HdrInfoWindow {
    if ($script:hiForm -and -not $script:hiForm.IsDisposed -and "$script:hiGame" -ne "$script:activeGame") { Update-HdrInfoContent }
}

function Update-HdrInfoContent {
    $root = $script:hiRoot; $f = $script:hiForm
    $game = $script:activeGame; $script:hiGame = $game
    $gfx = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $k = $gfx.DpiX / 96; $gfx.Dispose()
    $S = { param($n) [int]($n * $k) }
    $font = $f.Font
    $bold = New-Object System.Drawing.Font('Segoe UI', 9.75, [System.Drawing.FontStyle]::Bold)
    $head = New-Object System.Drawing.Font('Segoe UI Semibold', 13)
    $gray = [System.Drawing.Color]::FromArgb(64, 64, 64)   # secondary text: lighter than the main text, still easy to read
    $accent = [System.Drawing.Color]::FromArgb(0, 102, 204)
    $maxW = & $S 520
    $Pad = { param($l, $t, $r, $b) New-Object System.Windows.Forms.Padding (& $S $l), (& $S $t), (& $S $r), (& $S $b) }
    $Label = {
        param([string]$text, $fnt, $color, $margin)
        $l = New-Object System.Windows.Forms.Label
        $l.Text = $text; $l.AutoSize = $true; $l.MaximumSize = New-Object System.Drawing.Size $maxW, 0
        $l.Font = if ($fnt) { $fnt } else { $font }
        if ($color) { $l.ForeColor = $color }
        $l.Margin = if ($margin) { $margin } else { & $Pad 0 0 0 4 }
        $l
    }
    $Table = {
        param($rows, $margin)
        $t = New-Object System.Windows.Forms.TableLayoutPanel
        $t.AutoSize = $true; $t.ColumnCount = 2; $t.Margin = $margin
        foreach ($row in $rows) {
            $t.Controls.Add((& $Label $row[0] $null $null (& $Pad 0 2 24 2)))
            $t.Controls.Add((& $Label $row[1] $bold $null (& $Pad 0 2 0 2)))
        }
        $t
    }
    $mk = { param($text) $b = New-Object System.Windows.Forms.Button; $b.Text = $text; $b.AutoSize = $true; $b.Padding = & $Pad 6 2 6 2; $b }

    $root.SuspendLayout()
    $old = @($root.Controls); $root.Controls.Clear(); foreach ($c in $old) { $c.Dispose() }
    $root.Padding = & $Pad 16 12 16 12

    $hdrIds = @{}; foreach ($d in [HdrNative]::GetDisplays()) { if ($d.Supported) { $hdrIds[$d.Key] = $true } }
    $monitors = @([HdrLum]::Read() | Where-Object { $hdrIds.ContainsKey($_.Key) })
    $copy = New-Object System.Text.StringBuilder
    $items = @(foreach ($m in $monitors) { [pscustomobject]@{ M = $m; A = (Get-HdrAdvice $m) } })
    $needCal = @($items | Where-Object { -not $_.A.Calibrated }).Count -gt 0
    $calInstalled = [bool](Get-AppxPackage -Name 'MicrosoftCorporationII.WindowsHDRCalibration' -ErrorAction SilentlyContinue)
    $calClick = { try { Start-HdrCalibration } catch { Write-Log "Could not open Windows HDR Calibration: $($_.Exception.Message)" } }

    if (-not $monitors.Count) {
        $root.Controls.Add((& $Label 'No HDR monitors found.' $null $null $null))
    }
    if ($needCal) {
        # Most people don't know Windows has an HDR calibration app, so explain it up front.
        $box = New-Object System.Windows.Forms.FlowLayoutPanel
        $box.FlowDirection = 'TopDown'; $box.WrapContents = $false; $box.AutoSize = $true
        $box.BackColor = [System.Drawing.Color]::FromArgb(255, 244, 214); $box.Padding = & $Pad 12 10 12 10; $box.Margin = & $Pad 0 0 0 14
        $box.Controls.Add((& $Label 'Calibrate your monitor for accurate numbers' $bold $null (& $Pad 0 0 0 4)))
        $box.Controls.Add((& $Label ("Windows HDR Calibration is a free app from Microsoft. In about 5 minutes you adjust a few test " +
            "patterns, and it saves what your screen can really show as a color profile. HDR Valet reads that " +
            "profile, and many games use it too. HDR is turned on while it's open.") $null $null (& $Pad 0 0 0 8)))
        $bCalNow = & $mk $(if ($calInstalled) { 'Calibrate now' } else { 'Get it from the Microsoft Store (free)' })
        $bCalNow.add_Click($calClick)
        $box.Controls.Add($bCalNow)
        $root.Controls.Add($box)
    }

    if ($game -and $monitors.Count) {
        # The game that's running: its own settings first, since that's why the window was opened mid-game.
        $a = @($items | Where-Object { $_.A.Peak } | ForEach-Object { $_.A }) | Select-Object -First 1
        $tip = Get-HdrGameTip $game
        $root.Controls.Add((& $Label "Now playing: $game" $head $null (& $Pad 0 0 0 4)))
        if ($tip) {
            $rows = @(foreach ($r in $tip.Settings) { $v = Expand-HdrTipValue $r[1] $a; if ($v) { , @($r[0], $v) } })
            if ($rows.Count) {
                $root.Controls.Add((& $Label 'Set these in its HDR settings:' $null $null (& $Pad 0 0 0 4)))
                $root.Controls.Add((& $Table $rows (& $Pad 12 0 0 4)))
                foreach ($r in $rows) { [void]$copy.AppendLine("${game}: $($r[0].ToLower()) $($r[1])") }
            }
            $note = if ($a -and $a.Peak) { Expand-HdrTipValue $tip.Note $a } else { $tip.Note -replace '\{\w+\}', '?' }
            if ($a -and $a.Peak -ge 1400 -and @($tip.Settings | Where-Object { "$($_[1])" -match '\{peak\}' }).Count) {
                $note += " If a slider doesn't go up to $($a.Peak) nits, set it to its maximum."
            }
            if ($tip.Source) { $note += " Source: $($tip.Source)." }
            $root.Controls.Add((& $Label $note $null $gray (& $Pad 0 0 0 14)))
        } else {
            $root.Controls.Add((& $Label ("No tips for this game yet: use the numbers below for its peak brightness, paper white " +
                "and UI sliders.") $null $null (& $Pad 0 0 0 4)))
            $root.Controls.Add((& $Label $HdrSliderHelp $null $gray (& $Pad 0 0 0 14)))
        }
    } elseif ($monitors.Count) {
        $root.Controls.Add((& $Label 'Come back here while you are in a game to see the settings for that specific game.' $bold $accent (& $Pad 0 0 0 12)))
    }

    foreach ($it in $items) {
        $m = $it.M; $a = $it.A
        $root.Controls.Add((& $Label $m.Name $head $null (& $Pad 0 0 0 2)))
        if ($a.Peak) {
            $root.Controls.Add((& $Label "Peak brightness: $($a.Peak) nits" $bold $null (& $Pad 0 0 0 0)))
            $root.Controls.Add((& $Label $(if ($a.Tier -like 'Below*') { 'Performs below DisplayHDR 400 in its current mode' } else { "Performs like: $($a.Tier) (in its current mode, not its official rating)" }) $null $null (& $Pad 0 0 0 0)))
        }
        $root.Controls.Add((& $Label $a.Source $null $gray (& $Pad 0 0 0 10)))
        if ($a.Peak) {
            $root.Controls.Add((& $Label "Set these in a game's HDR settings:" $null $null (& $Pad 0 0 0 4)))
            $root.Controls.Add((& $Table @(
                    @('Peak brightness (max luminance)', "$($a.Peak) nits"),
                    @('Paper white', "$($a.PaperWhite) nits"),
                    @('UI / HUD brightness', "$($a.UI) nits")) (& $Pad 12 0 0 8)))
            [void]$copy.AppendLine("$($m.Name): peak brightness $($a.Peak) nits, paper white $($a.PaperWhite) nits, UI brightness $($a.UI) nits")
            $root.Controls.Add((& $Label ("Paper white sets how bright normal scenes look: go a little higher in a bright room, lower in a dark one. " +
                "If a game's sliders aren't in nits, use its own HDR calibration screen instead.") $null $gray (& $Pad 0 0 0 6)))
            foreach ($n in $a.Notes) { $root.Controls.Add((& $Label $n $null $null (& $Pad 0 0 0 6))) }
        }
        if ($m.OtherProfiles.Count) {
            $others = ($m.OtherProfiles | ForEach-Object { $n, $v = $_ -split '\|'; "$([IO.Path]::GetFileNameWithoutExtension($n)) ($([int][double]$v) nits)" }) -join ', '
            $root.Controls.Add((& $Label ("Other calibration profiles for this monitor: $others. If you switch the monitor's HDR mode, " +
                "switch to the matching profile in Settings > System > Display > HDR.") $null $gray (& $Pad 0 0 0 6)))
        }
        $root.Controls.Add((& $Label '' $null $null (& $Pad 0 0 0 4)))
    }
    $btns = New-Object System.Windows.Forms.FlowLayoutPanel
    $btns.AutoSize = $true; $btns.WrapContents = $false; $btns.Margin = & $Pad 0 4 0 0
    $bCopy = & $mk 'Copy'; $bClose = & $mk 'Close'
    $copyText = $copy.ToString().Trim()
    $bCopy.Enabled = [bool]$copyText
    $bCopy.add_Click({ [System.Windows.Forms.Clipboard]::SetText($copyText) }.GetNewClosure())
    $bClose.add_Click({ $script:hiForm.Close() })
    if (-not $needCal -and $monitors.Count -and $calInstalled) {
        $bCal = & $mk 'Recalibrate'; $bCal.add_Click($calClick); $btns.Controls.Add($bCal)
    }
    $btns.Controls.AddRange(@($bCopy, $bClose))
    $root.Controls.Add($btns)
    $f.CancelButton = $bClose
    $root.ResumeLayout()
}
