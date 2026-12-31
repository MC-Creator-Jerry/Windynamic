#requires -Version 5.1
# Windynamic brand lockup: 幻鹰重构 PHANTALCON × 锋刃奇点 BLADE SINGULARITY
# 资源：assets\brand-phantalcon.png（白色透明）、assets\brand-blade.png（白色透明）

$script:WdBrandDev = $null
$script:WdBrandBlade = $null
$script:WdBrandStreams = @()
$script:WdBrandLoaded = $false

function Get-WdBrandImages {
    if ($script:WdBrandLoaded) { return @{ Dev = $script:WdBrandDev; Blade = $script:WdBrandBlade } }
    $script:WdBrandLoaded = $true
    foreach ($pair in @(@('brand-phantalcon.png', 'dev'), @('brand-blade.png', 'blade'))) {
        try {
            $p = Join-Path $script:WdRoot ('assets\' + $pair[0])
            if (Test-Path -LiteralPath $p) {
                $bytes = [System.IO.File]::ReadAllBytes($p)
                $ms = New-Object System.IO.MemoryStream(, $bytes)
                $img = [System.Drawing.Image]::FromStream($ms)
                $script:WdBrandStreams += $ms
                if ($pair[1] -eq 'dev') { $script:WdBrandDev = $img } else { $script:WdBrandBlade = $img }
            }
        } catch {
            Write-WdLog ('brand image load failed: ' + $_.Exception.Message)
        }
    }
    return @{ Dev = $script:WdBrandDev; Blade = $script:WdBrandBlade }
}

function Get-WdBrandLockupMetrics {
    param([single]$Height = 24)
    if ($Height -lt 8) { $Height = 8 }
    $imgs = Get-WdBrandImages
    $dev = $imgs.Dev; $blade = $imgs.Blade
    $devH = $Height
    $bladeH = $Height * 1.10
    $gap = $Height * 0.40
    $devW = 0.0; $bladeW = 0.0
    if ($dev) { $devW = $devH * ($dev.Width / [double]$dev.Height) } else { $devW = $devH * 3.4 }
    if ($blade) { $bladeW = $bladeH * ($blade.Width / [double]$blade.Height) } else { $bladeW = $bladeH * 0.93 }
    return @{
        DevW = $devW; DevH = $devH; BladeW = $bladeW; BladeH = $bladeH
        Gap = $gap; W = ($devW + $gap + $bladeW); H = [Math]::Max($devH, $bladeH)
        HasDev = ($null -ne $dev); HasBlade = ($null -ne $blade)
    }
}

function Get-WdBrandLockupWidth {
    param([single]$Height = 24)
    return [double](Get-WdBrandLockupMetrics $Height).W
}

function Draw-WdBrandLockup {
    param(
        $G,
        [single]$X,
        [single]$Y,
        [single]$Height = 24,
        [string]$Align = 'Center',     # Center | Near | Far
        [single]$Brightness = 0.92
    )
    if (-not $G) { return }
    $m = Get-WdBrandLockupMetrics $Height
    $sx = $X - $m.W / 2.0
    if ($Align -eq 'Near') { $sx = $X }
    elseif ($Align -eq 'Far') { $sx = $X - $m.W }
    $cy = $Y

    $imgs = Get-WdBrandImages
    $oldI = $G.InterpolationMode
    $oldP = $G.PixelOffsetMode
    $oldC = $G.CompositingQuality
    try {
        $G.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $G.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $G.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
        $ia = New-Object System.Drawing.Imaging.ImageAttributes
        $cm = New-Object System.Drawing.Imaging.ColorMatrix
        $cm.Matrix00 = $Brightness; $cm.Matrix11 = $Brightness; $cm.Matrix22 = $Brightness
        $cm.Matrix33 = 1.0; $cm.Matrix44 = 1.0
        $ia.SetColorMatrix($cm)

        if ($m.HasDev) {
            $dx = [int][Math]::Round($sx)
            $dy = [int][Math]::Round($cy - $m.DevH / 2.0)
            $dw = [int][Math]::Round($m.DevW)
            $dh = [int][Math]::Round($m.DevH)
            $r = New-Object System.Drawing.Rectangle($dx, $dy, $dw, $dh)
            $G.DrawImage($imgs.Dev, $r, 0, 0, $imgs.Dev.Width, $imgs.Dev.Height, [System.Drawing.GraphicsUnit]::Pixel, $ia)
        }
        if ($m.HasBlade) {
            $bx = [int][Math]::Round($sx + $m.DevW + $m.Gap)
            $by = [int][Math]::Round($cy - $m.BladeH / 2.0)
            $bw = [int][Math]::Round($m.BladeW)
            $bh = [int][Math]::Round($m.BladeH)
            $r2 = New-Object System.Drawing.Rectangle($bx, $by, $bw, $bh)
            $G.DrawImage($imgs.Blade, $r2, 0, 0, $imgs.Blade.Width, $imgs.Blade.Height, [System.Drawing.GraphicsUnit]::Pixel, $ia)
        }
        $ia.Dispose()

        # 图片缺失时的文字兜底
        if (-not $m.HasDev -or -not $m.HasBlade) {
            $th = $script:WdTheme
            $col = $(if ($th) { $th.Sub } else { [System.Drawing.Color]::FromArgb(255, 148, 163, 184) })
            $b = New-Object System.Drawing.SolidBrush($col)
            $f = New-Object System.Drawing.Font('Microsoft YaHei UI', [single]($Height * 0.42), [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
            if (-not $m.HasDev) { Draw-WdText $G '幻鹰重构' $f $b $sx $cy ($m.DevW + 6) $Height 'Near' 'Center' }
            if (-not $m.HasBlade) { Draw-WdText $G '锋刃奇点' $f $b ($sx + $m.DevW + $m.Gap) $cy ($m.BladeW + 6) $Height 'Near' 'Center' }
            $f.Dispose(); $b.Dispose()
        }
    } finally {
        try {
            $G.InterpolationMode = $oldI
            $G.PixelOffsetMode = $oldP
            $G.CompositingQuality = $oldC
        } catch { }
    }
}

function New-WdBrandLockupBitmap {
    param([single]$Height = 34, [single]$Brightness = 0.92)
    $m = Get-WdBrandLockupMetrics $Height
    $w = [int][Math]::Ceiling($m.W) + 4
    $h = [int][Math]::Ceiling($m.H) + 4
    $bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::Transparent)
    Draw-WdBrandLockup $g 2 ([single]($h / 2.0)) $Height 'Near' $Brightness
    $g.Dispose()
    return @{ Bitmap = $bmp; W = $w; H = $h }
}
