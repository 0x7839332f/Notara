<#
    Draws the Notara icon from code and writes:
      assets\notara.ico   (16-256 px; 256 as PNG, the rest as 32-bit bitmaps for older Windows APIs)
      assets\icon.png     (256 px preview used in the README)
#>
$root = Split-Path $PSScriptRoot -Parent
$ico  = Join-Path $root 'assets\notara.ico'
$png  = Join-Path $root 'assets\icon.png'
New-Item -ItemType Directory -Force -Path (Join-Path $root 'assets') | Out-Null
Add-Type -AssemblyName System.Drawing

function New-RoundedRect($x, $y, $w, $h, $r) {
    $p = New-Object Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $p.AddArc($x, $y, $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure(); $p
}
function C($a, $r, $g, $b) { [Drawing.Color]::FromArgb($a, $r, $g, $b) }
function P($x, $y) { New-Object Drawing.Point($x, $y) }

function Draw-Icon([int]$size) {
    $bmp = New-Object Drawing.Bitmap $size, $size, ([Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'
    $g.Clear([Drawing.Color]::Transparent)
    $g.ScaleTransform($size / 256, $size / 256)

    # dark rounded tile
    $tile = New-RoundedRect 8 8 240 240 58
    $g.FillPath((New-Object Drawing.Drawing2D.LinearGradientBrush((P 0 8), (P 0 248), (C 255 46 49 62), (C 255 20 21 27))), $tile)
    $g.DrawPath((New-Object Drawing.Pen((C 45 255 255 255), 3)), $tile)

    # slightly tilted amber note with a soft shadow
    $g.TranslateTransform(128, 130); $g.RotateTransform(-7); $g.TranslateTransform(-128, -130)
    $g.TranslateTransform(0, 8); $g.FillPath((New-Object Drawing.SolidBrush (C 90 0 0 0)), (New-RoundedRect 66 64 124 148 20)); $g.TranslateTransform(0, -8)
    $g.FillPath((New-Object Drawing.Drawing2D.LinearGradientBrush((P 0 56), (P 0 204), (C 255 255 214 150), (C 255 242 172 88))), (New-RoundedRect 66 56 124 148 20))

    # text lines: fewer and bolder at tiny sizes so they stay readable
    $pen = New-Object Drawing.Pen((C 200 74 52 24), $(if ($size -le 24) { 20 } else { 12 }))
    $pen.StartCap = 'Round'; $pen.EndCap = 'Round'
    if ($size -le 24) {
        $g.DrawLine($pen, 96, 108, 160, 108); $g.DrawLine($pen, 96, 152, 140, 152)
    } else {
        $g.DrawLine($pen, 94, 98, 162, 98); $g.DrawLine($pen, 94, 130, 162, 130); $g.DrawLine($pen, 94, 162, 134, 162)
    }
    $g.Dispose(); $bmp
}

function ConvertTo-Dib($bmp) {
    $s = $bmp.Width
    $ms = New-Object IO.MemoryStream; $w = New-Object IO.BinaryWriter($ms)
    # BITMAPINFOHEADER (height is doubled: XOR image + AND mask)
    $w.Write([uint32]40); $w.Write([int32]$s); $w.Write([int32]($s * 2)); $w.Write([uint16]1); $w.Write([uint16]32)
    $w.Write([uint32]0); $w.Write([uint32]0); $w.Write([int32]0); $w.Write([int32]0); $w.Write([uint32]0); $w.Write([uint32]0)
    $lock = $bmp.LockBits((New-Object Drawing.Rectangle(0, 0, $s, $s)), 'ReadOnly', ([Drawing.Imaging.PixelFormat]::Format32bppArgb))
    $row = New-Object byte[] ($s * 4)
    for ($y = $s - 1; $y -ge 0; $y--) {   # bottom-up
        [Runtime.InteropServices.Marshal]::Copy([IntPtr]($lock.Scan0.ToInt64() + $y * $lock.Stride), $row, 0, $s * 4)
        $w.Write($row)
    }
    $bmp.UnlockBits($lock)
    $w.Write((New-Object byte[] ([int]([math]::Ceiling($s / 32) * 4) * $s)))   # empty AND mask
    $w.Flush(); $ms.ToArray()
}

$sizes = 16, 20, 24, 32, 40, 48, 64, 128, 256
$images = foreach ($s in $sizes) {
    $b = Draw-Icon $s
    if ($s -eq 256) {
        $b.Save($png, [Drawing.Imaging.ImageFormat]::Png)
        $ms = New-Object IO.MemoryStream; $b.Save($ms, [Drawing.Imaging.ImageFormat]::Png); $data = $ms.ToArray()
    } else { $data = ConvertTo-Dib $b }
    $b.Dispose(); , $data
}

$fs = [IO.File]::Create($ico); $w = New-Object IO.BinaryWriter($fs)
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $d = if ($sizes[$i] -ge 256) { 0 } else { $sizes[$i] }
    $w.Write([byte]$d); $w.Write([byte]$d); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$images[$i].Length); $w.Write([uint32]$offset)
    $offset += $images[$i].Length
}
foreach ($d in $images) { $w.Write([byte[]]$d) }
$w.Close()
Write-Host "Wrote $ico and $png"
