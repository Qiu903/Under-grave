# 通用立绘裁切：找 alpha 包围盒 -> 最近邻缩放 -> 脚底贴底居中 -> 硬化 alpha -> 派生动画帧。
# 纯 PowerShell + System.Drawing，不依赖 Pillow。
#
# 用法：
#   pwsh tools/fit_art.ps1 -Src raw.png -OutDir art -Prefix player_knight
#   pwsh tools/fit_art.ps1 -Src raw.png -OutDir art -Prefix enemy_slime -Canvas 96 -MaxH 92 -SplitY 58 -FrameStyle f
#   pwsh tools/fit_art.ps1 -Src raw.png -OutDir art -Prefix boss_guardian -Canvas 128 -MaxH 124 -SplitY 74 -FrameStyle f
param(
    [Parameter(Mandatory = $true)][string]$Src,
    [Parameter(Mandatory = $true)][string]$OutDir,
    [Parameter(Mandatory = $true)][string]$Prefix,
    [int]$Canvas = 96,
    [int]$MaxH = 92,
    [int]$SplitY = 58,
    [ValidateSet("player", "f")][string]$FrameStyle = "player"
)

Add-Type -AssemblyName System.Drawing

function Get-AlphaBounds([System.Drawing.Bitmap]$bmp) {
    $minX = $bmp.Width; $minY = $bmp.Height; $maxX = -1; $maxY = -1
    for ($y = 0; $y -lt $bmp.Height; $y++) {
        for ($x = 0; $x -lt $bmp.Width; $x++) {
            if ($bmp.GetPixel($x, $y).A -gt 24) {
                if ($x -lt $minX) { $minX = $x }
                if ($x -gt $maxX) { $maxX = $x }
                if ($y -lt $minY) { $minY = $y }
                if ($y -gt $maxY) { $maxY = $y }
            }
        }
    }
    return @{ minX = $minX; minY = $minY; maxX = $maxX; maxY = $maxY }
}

$srcImg = [System.Drawing.Bitmap]::new((Resolve-Path $Src).Path)

# 先在 192 缩略图上找 alpha 包围盒，再按比例还原，避免 1536² 全图逐像素扫描
$thumbSize = 192
$thumb = [System.Drawing.Bitmap]::new($thumbSize, $thumbSize)
$tg = [System.Drawing.Graphics]::FromImage($thumb)
$tg.Clear([System.Drawing.Color]::Transparent)
$tg.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$tg.DrawImage($srcImg, 0, 0, $thumbSize, $thumbSize)
$tg.Dispose()
$tb = Get-AlphaBounds $thumb
$sx = [double]$srcImg.Width / $thumbSize
$sy = [double]$srcImg.Height / $thumbSize
$minX = [int][math]::Floor($tb.minX * $sx)
$minY = [int][math]::Floor($tb.minY * $sy)
$maxX = [int][math]::Ceiling(($tb.maxX + 1) * $sx) - 1
$maxY = [int][math]::Ceiling(($tb.maxY + 1) * $sy) - 1
$minX = [math]::Max(0, $minX); $minY = [math]::Max(0, $minY)
$maxX = [math]::Min($srcImg.Width - 1, $maxX); $maxY = [math]::Min($srcImg.Height - 1, $maxY)
$thumb.Dispose()

$cw = $maxX - $minX + 1
$ch = $maxY - $minY + 1
$scale = [math]::Min([double]$MaxH / $ch, [double]($Canvas - 4) / $cw)
$tw = [int][math]::Max(1, [math]::Round($cw * $scale))
$th = [int][math]::Max(1, [math]::Round($ch * $scale))

$outBmp = [System.Drawing.Bitmap]::new($Canvas, $Canvas)
$g = [System.Drawing.Graphics]::FromImage($outBmp)
$g.Clear([System.Drawing.Color]::Transparent)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
$g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
$dstRect = [System.Drawing.Rectangle]::new([int](($Canvas - $tw) / 2), $Canvas - $th, $tw, $th)
$srcRect = [System.Drawing.Rectangle]::new($minX, $minY, $cw, $ch)
$g.DrawImage($srcImg, $dstRect, $srcRect, [System.Drawing.GraphicsUnit]::Pixel)
$g.Dispose()
$srcImg.Dispose()

# 硬化 alpha：去掉半透明边缘，保留像素硬边
for ($y = 0; $y -lt $Canvas; $y++) {
    for ($x = 0; $x -lt $Canvas; $x++) {
        $c = $outBmp.GetPixel($x, $y)
        if ($c.A -lt 96) {
            $outBmp.SetPixel($x, $y, [System.Drawing.Color]::FromArgb(0, 0, 0, 0))
        } elseif ($c.A -lt 255) {
            $outBmp.SetPixel($x, $y, [System.Drawing.Color]::FromArgb(255, $c.R, $c.G, $c.B))
        }
    }
}

$mainPath = Join-Path $OutDir "$Prefix.png"
$outBmp.Save($mainPath, [System.Drawing.Imaging.ImageFormat]::Png)
$outBmp.Dispose()

function New-Frame([string]$srcPath, [string]$dstPath, [int]$dy, [int]$legShift) {
    $b = [System.Drawing.Bitmap]::new((Resolve-Path $srcPath).Path)
    $w = $b.Width; $h = $b.Height
    $o = [System.Drawing.Bitmap]::new($w, $h)
    $gg = [System.Drawing.Graphics]::FromImage($o)
    $gg.Clear([System.Drawing.Color]::Transparent)
    $gg.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
    $gg.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
    $gg.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
    $gg.DrawImage($b, [System.Drawing.Rectangle]::new(0, $dy, $w, $SplitY),
        [System.Drawing.Rectangle]::new(0, 0, $w, $SplitY), [System.Drawing.GraphicsUnit]::Pixel)
    $gg.DrawImage($b, [System.Drawing.Rectangle]::new($legShift, $SplitY + $dy, $w, $h - $SplitY),
        [System.Drawing.Rectangle]::new(0, $SplitY, $w, $h - $SplitY), [System.Drawing.GraphicsUnit]::Pixel)
    $gg.Dispose()
    $o.Save($dstPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $o.Dispose()
    $b.Dispose()
}

if ($FrameStyle -eq "player") {
    New-Frame $mainPath (Join-Path $OutDir "${Prefix}_idle0.png") 0 0
    New-Frame $mainPath (Join-Path $OutDir "${Prefix}_idle1.png") 1 0
    New-Frame $mainPath (Join-Path $OutDir "${Prefix}_run0.png") -1 -1
    New-Frame $mainPath (Join-Path $OutDir "${Prefix}_run1.png") 0 2
    New-Frame $mainPath (Join-Path $OutDir "${Prefix}_run2.png") 0 -2
    New-Frame $mainPath (Join-Path $OutDir "${Prefix}_run3.png") -1 1
} else {
    New-Frame $mainPath (Join-Path $OutDir "${Prefix}_f0.png") 0 0
    New-Frame $mainPath (Join-Path $OutDir "${Prefix}_f1.png") 2 0
    New-Frame $mainPath (Join-Path $OutDir "${Prefix}_f2.png") 0 0
    New-Frame $mainPath (Join-Path $OutDir "${Prefix}_f3.png") -2 0
}

Write-Output "fit: $Prefix -> $OutDir ($tw x $th in $Canvas, style=$FrameStyle)"
