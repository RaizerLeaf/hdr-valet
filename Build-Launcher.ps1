# Builds HDRValet.exe (the windowless launcher, from Launcher.cs) with the app icon: the tray
# icon's green "HDR" letters, drawn sharp at every standard icon size. Also writes hdr-icon.ico.
# Run by Install-HdrWatcher.ps1 under Windows PowerShell 5.1.
Add-Type -AssemblyName System.Drawing

$exe = Join-Path $PSScriptRoot 'HDRValet.exe'
$ico = Join-Path $PSScriptRoot 'hdr-icon.ico'

# Same pixel letters as the tray icon in Watch-Hdr.ps1 (4 wide x 9 tall, scaled by whole pixels).
$glyphs = @(
    @('X..X', 'X..X', 'X..X', 'X..X', 'XXXX', 'X..X', 'X..X', 'X..X', 'X..X'),  # H
    @('XXX.', 'X..X', 'X..X', 'X..X', 'X..X', 'X..X', 'X..X', 'X..X', 'XXX.'),  # D
    @('XXX.', 'X..X', 'X..X', 'X..X', 'XXX.', 'X.X.', 'X..X', 'X..X', 'X..X')   # R
)
$green = [System.Drawing.Color]::FromArgb(80, 220, 100)   # the tray icon's "HDR on" green
# The notification picture is made by the app from the same color; remove the old one so it's redrawn.
Remove-Item (Join-Path $PSScriptRoot 'hdr-icon.png') -ErrorAction SilentlyContinue

function Get-IconPng([int]$size) {
    $bmp = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try {
        $k = [Math]::Max(1, [Math]::Floor($size / 16))
        $total = (3 * 4 + 2) * $k
        $x0 = [Math]::Floor(($size - $total) / 2); $y0 = [Math]::Floor(($size - 9 * $k) / 2)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $br = New-Object System.Drawing.SolidBrush $green
        $g.Clear([System.Drawing.Color]::Transparent)
        for ($i = 0; $i -lt 3; $i++) { for ($y = 0; $y -lt 9; $y++) { for ($x = 0; $x -lt 4; $x++) {
            if ($glyphs[$i][$y][$x] -eq 'X') { $g.FillRectangle($br, $x0 + ($i * 5 + $x) * $k, $y0 + $y * $k, $k, $k) }
        } } }
        $br.Dispose(); $g.Dispose()
        $ms = New-Object IO.MemoryStream
        if ($size -ge 256) {
            # Large size as PNG (keeps the file small).
            $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
        } else {
            # Smaller sizes as a classic 32-bit bitmap, which every Windows component can read:
            # BITMAPINFOHEADER (height doubled for the mask), bottom-up BGRA pixels, empty AND mask.
            $w = New-Object IO.BinaryWriter $ms
            $w.Write([uint32]40); $w.Write([int32]$size); $w.Write([int32]($size * 2))
            $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]0); $w.Write([uint32]0)
            $w.Write([int32]0); $w.Write([int32]0); $w.Write([uint32]0); $w.Write([uint32]0)
            $rect = New-Object System.Drawing.Rectangle 0, 0, $size, $size
            $data = $bmp.LockBits($rect, 'ReadOnly', [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
            $px = New-Object byte[] ($data.Stride * $size)
            [Runtime.InteropServices.Marshal]::Copy($data.Scan0, $px, 0, $px.Length)
            $bmp.UnlockBits($data)
            for ($y = $size - 1; $y -ge 0; $y--) { $w.Write($px, $y * $data.Stride, $size * 4) }
            $w.Write((New-Object byte[] ([Math]::Ceiling($size / 32) * 4 * $size)))
            $w.Flush()
        }
        return , $ms.ToArray()
    } finally { $bmp.Dispose() }
}

# .ico file: header, one directory entry per size, then the PNG images.
$sizes = 16, 20, 24, 32, 40, 48, 64, 128, 256
$images = foreach ($s in $sizes) { , (Get-IconPng $s) }
$ms = New-Object IO.MemoryStream
$w = New-Object IO.BinaryWriter $ms
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $d = $sizes[$i] % 256                         # 256 is written as 0
    $w.Write([byte]$d); $w.Write([byte]$d); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32)
    $w.Write([uint32]$images[$i].Length); $w.Write([uint32]$offset)
    $offset += $images[$i].Length
}
foreach ($img in $images) { $w.Write($img) }
$w.Flush()
[IO.File]::WriteAllBytes($ico, $ms.ToArray())
$w.Dispose()

# Compile the launcher with the icon built in.
Remove-Item -LiteralPath $exe -ErrorAction SilentlyContinue
$cp = New-Object System.CodeDom.Compiler.CompilerParameters
$cp.GenerateExecutable = $true
$cp.OutputAssembly = $exe
$cp.ReferencedAssemblies.Add('System.dll') | Out-Null
$cp.CompilerOptions = "/target:winexe /optimize /win32icon:`"$ico`""
Add-Type -TypeDefinition ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Launcher.cs'))) -CompilerParameters $cp
