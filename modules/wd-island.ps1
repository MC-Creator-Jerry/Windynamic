#requires -Version 5.1
# Windynamic island: floating capsule HUD fixed to the top/bottom-center of the primary screen.
# 状态：compact（时间+CPU/内存 或 网速轮播；播放媒体时变音乐胶囊）、focus（专注倒计时）、
#       toast（临时提示）、panel（时钟+指标+音乐控制+按钮）、ai（多轮对话）。

$script:IslForm = $null
$script:IslState = 'compact'
$script:IslTarget = @{ W = 306.0; H = 44.0 }
$script:IslCur = @{ W = 306.0; H = 44.0 }
$script:IslButtons = @()
$script:IslHover = ''
$script:IslToast = ''
$script:IslToastW = 400.0
$script:IslToastUntil = [DateTime]::MinValue
$script:IslTimer = $null
$script:IslSnap = $null
$script:IslLastRefresh = [DateTime]::MinValue
$script:IslLastMediaSig = ''
$script:IslLastFullscreenCheck = [DateTime]::MinValue
$script:IslHiddenFs = $false
$script:IslLastAutoMemCheck = [DateTime]::MinValue
$script:IslOutSince = $null
$script:IslTime = ''
$script:IslCompactAlt = $false
$script:IslAltAt = [DateTime]::Now
$script:IslAiBox = $null
$script:IslAiBoxW = 0
$script:WdFocus = @{ Active = $false; EndAt = [DateTime]::MinValue; Text = '专注' }
$script:IslGameMode = $false
$script:IslLastFsCheck = [DateTime]::MinValue
$script:IslDimTarget = 255
$script:IslLayered = $false
$script:IslLastCoverCheck = [DateTime]::MinValue
$script:IslLastClipCheck = $null
$script:IslLastTopCheck = [DateTime]::MinValue
$script:IslDimDirty = $false
$script:IslAiSuggest = @('查一下电脑状态', '打开记事本', '写一段元旦祝福')

# ---------- layout constants (logical px) ----------
$script:IslWCompact = 306.0
$script:IslWMedia = 330.0
$script:IslWFocus = 200.0
$script:IslWToast = 400.0
$script:IslWPanel = 480.0
$script:IslHPanelBase = 258.0
$script:IslHPanelMedia = 288.0
$script:IslWAi = 480.0
$script:IslHAi = 402.0
# 固定窗口尺寸（所有状态的最大值；动画只改 Region，不再 resize 窗口）
$script:IslWinWMax = 640.0   # toast 最宽 640
$script:IslWinHMax = 402.0   # AI 面板最高 402
$script:IslLastGeoKey = ''
$script:IslBuf = $null
$script:IslBufW = 0
$script:IslBufH = 0
$script:IslBufG = $null
$script:IslLastSig = ''

# ---------- geometry ----------
function Get-WdIslandBounds {
    $s = $script:WdScale
    $w = [int][Math]::Round($script:IslCur.W * $s)
    $h = [int][Math]::Round($script:IslCur.H * $s)
    $scr = [System.Windows.Forms.Screen]::PrimaryScreen
    $b = $scr.Bounds
    $x = $b.X + [int](($b.Width - $w) / 2)
    $margin = [int]($script:WdCfg.island.topMargin * $s)
    if ($script:IslGameMode) {
        # 游戏 / 全屏应用时吸顶：顶部中央小胶囊
        $y = $b.Y + [int](6 * $s)
    } elseif ([string]$script:WdCfg.island.position -eq 'bottom') {
        $wa = $scr.WorkingArea
        $y = $wa.Bottom - $h - $margin
    } else {
        $y = $b.Y + $margin
    }
    return @{ X = $x; Y = $y; W = $w; H = $h }
}

function Get-WdIslandWindowRect {
    # 窗口固定为最大态尺寸（AI 面板），动画只改 Region 与重绘内容，不再 resize —— 根治动画闪烁
    $s = $script:WdScale
    $scr = [System.Windows.Forms.Screen]::PrimaryScreen
    $b = $scr.Bounds
    $w = [int][Math]::Ceiling($script:IslWinWMax * $s)
    $h = [int][Math]::Ceiling($script:IslWinHMax * $s)
    $margin = [int]($script:WdCfg.island.topMargin * $s)
    if ($script:IslGameMode) {
        $y = $b.Y + [int](6 * $s)
    } elseif ([string]$script:WdCfg.island.position -eq 'bottom') {
        $wa = $scr.WorkingArea
        $y = $wa.Bottom - $margin - $h
    } else {
        $y = $b.Y + $margin
    }
    $x = $b.X + [int](($b.Width - $w) / 2)
    return @{ X = $x; Y = $y; W = $w; H = $h }
}

function Apply-WdIslandGeometry {
    $f = $script:IslForm
    if (-not $f -or $f.IsDisposed) { return }
    $g = Get-WdIslandBounds
    $w = Get-WdIslandWindowRect
    $s = $script:WdScale
    $st = $script:IslState
    if ($st -eq 'compact' -or $st -eq 'toast' -or $st -eq 'focus') { $rad = [int][Math]::Round($g.H / 2.0) }
    else { $rad = [int][Math]::Round(26.0 * $s) }
    # 视觉块在固定窗口内的偏移：水平居中；底部锚定时贴窗口底
    $script:IslOffX = [int][Math]::Round((($w.W - $g.W) / 2.0))
    if ($script:IslGameMode -or [string]$script:WdCfg.island.position -ne 'bottom') {
        $script:IslOffY = 0
    } else {
        $script:IslOffY = [int]($w.H - $g.H)
    }
    # 几何 + 圆角 + 偏移都没变就不动窗口（避免无谓重绘）
    $key = ('{0}|{1}|{2}|{3}|{4}|{5}|{6}' -f $w.X, $w.Y, $g.W, $g.H, $rad, $script:IslOffX, $script:IslOffY)
    if ($key -eq $script:IslLastGeoKey) {
        Update-WdIslandChildren
        return
    }
    $script:IslLastGeoKey = $key
    $h = $f.Handle
    if ($h -ne [IntPtr]::Zero) { [void][WdNative]::BeginUpdate($h) }
    try {
        $f.SetBounds($w.X, $w.Y, $w.W, $w.H)
        if ($h -ne [IntPtr]::Zero) { [WdNative]::SetRoundRegionAt($h, $script:IslOffX, $script:IslOffY, $g.W, $g.H, $rad) }
        Update-WdIslandChildren
    } finally {
        if ($h -ne [IntPtr]::Zero) { [WdNative]::EndUpdate($h) }
    }
}

function Update-WdIslandChildren {
    $f = $script:IslForm
    if (-not $f -or $f.IsDisposed) { return }
    $tb = $script:IslAiBox
    if (-not $tb) { return }
    if ($script:IslState -eq 'ai') {
        $s = $script:WdScale
        $w = $script:IslCur.W
        $h = $script:IslCur.H
        $tb.Visible = $true
        # 与自绘输入槽对齐：槽 (22, H-98, W-124, 42)，文本内边距 12 / 6；窗口固定尺寸后需加视觉块偏移
        $tb.SetBounds([int]((34 * $s) + $script:IslOffX), [int]((($h - 92) * $s) + $script:IslOffY), [int](($w - 44 - 70 - 10 - 24) * $s), [int](30 * $s))
        $tb.BringToFront()
    } else {
        $tb.Visible = $false
    }
}

function Get-WdIdleState {
    if ($script:WdFocus.Active) { return 'focus' }
    return 'compact'
}

function Update-WdIslandTarget {
    $st = $script:IslState
    switch ($st) {
        'compact' {
            if ($script:IslGameMode) { $script:IslTarget = @{ W = 136.0; H = 26.0 }; break }
            $w = if (Test-WdMediaActive) { $script:IslWMedia } else { $script:IslWCompact }
            $script:IslTarget = @{ W = $w; H = 44.0 }
        }
        'focus' { $script:IslTarget = @{ W = $script:IslWFocus; H = 44.0 } }
        'toast' { $script:IslTarget = @{ W = $script:IslToastW; H = 44.0 } }
        'panel' {
            $h = if (Test-WdMediaActive) { $script:IslHPanelMedia } else { $script:IslHPanelBase }
            $script:IslTarget = @{ W = $script:IslWPanel; H = $h }
        }
        'ai' { $script:IslTarget = @{ W = $script:IslWAi; H = $script:IslHAi } }
        'otp'  { $script:IslTarget = @{ W = $script:IslWPanel; H = $script:IslHPanelBase } }
    }
}

function Set-WdIslandState {
    param([string]$State)
    $script:IslState = $State
    Update-WdIslandTarget
    $script:IslOutSince = $null
    $script:IslHover = ''
    Update-WdIslandChildren
    if ($script:IslTimer) { try { $script:IslTimer.Interval = 33 } catch { } }
    if ($script:IslForm -and -not $script:IslForm.IsDisposed) { $script:IslForm.Invalidate() }
    # AI 屏幕流光：AI 面板 / 底部 AI 窗口可见时柔和显示，思考中提亮
    Update-WdAiGlowMode
}

function Show-WdToast {
    param([string]$Message, [int]$Ms = 2600)
    if ($null -eq $Message) { $Message = '' }
    if ($Message.Length -gt 46) { $Message = $Message.Substring(0, 46) + '…' }
    $script:IslToast = $Message
    $tw = (Get-WdTextWidth $Message 12 'Regular') + 84
    if ($tw -lt $script:IslWToast) { $tw = $script:IslWToast }
    if ($tw -gt 640) { $tw = 640 }
    $script:IslToastW = [double]$tw
    $script:IslToastUntil = (Get-Date).AddMilliseconds($Ms)
    Set-WdIslandState 'toast'
}

# ---------- drawing primitives ----------
function Draw-WdBar {
    param($G, [single]$X, [single]$Y, [single]$W, [single]$H, [int]$Pct, $Color)
    $th = $script:WdTheme
    $tp = New-WdRoundRectPath $X $Y $W $H ($H / 2)
    $tb = New-Object System.Drawing.SolidBrush($th.Track)
    $G.FillPath($tb, $tp); $tb.Dispose(); $tp.Dispose()
    if ($Pct -lt 1) { $Pct = 1 }
    if ($Pct -gt 100) { $Pct = 100 }
    $fw = $W * $Pct / 100
    if ($fw -lt $H) { $fw = $H }
    $fp = New-WdRoundRectPath $X $Y $fw $H ($H / 2)
    $fb = New-Object System.Drawing.SolidBrush($Color)
    $G.FillPath($fb, $fp); $fb.Dispose(); $fp.Dispose()
}

function Draw-WdPillButton {
    param($G, [single]$X, [single]$Y, [single]$W, [single]$H, [string]$Label, [string]$Id, [bool]$Hover, [bool]$Primary = $false)
    $th = $script:WdTheme
    $script:IslButtons += @{ Id = $Id; X = $X; Y = $Y; W = $W; H = $H }
    $p = New-WdRoundRectPath $X $Y $W $H ($H / 2.0)
    if ($Hover) { $col = $th.Accent } elseif ($Primary) { $col = $th.Accent } else { $col = $th.Btn }
    $b = New-Object System.Drawing.SolidBrush($col)
    $G.FillPath($b, $p); $b.Dispose()
    if (-not $Hover -and -not $Primary) {
        $pen = New-Object System.Drawing.Pen($th.Border, 1)
        $G.DrawPath($pen, $p); $pen.Dispose()
    }
    $p.Dispose()
    $f = New-WdFont 11
    $tc = if ($Hover -or $Primary) { $th.BgBottom } else { $th.Text }
    $tb = New-Object System.Drawing.SolidBrush($tc)
    Draw-WdText $G $Label $f $tb $X $Y $W $H 'Center' 'Center'
    $tb.Dispose(); $f.Dispose()
}

function Draw-WdIconButton {
    param($G, [single]$X, [single]$Y, [single]$W, [single]$H, [string]$Glyph, [string]$Id, [bool]$Hover, [bool]$Active = $false)
    $th = $script:WdTheme
    $script:IslButtons += @{ Id = $Id; X = $X; Y = $Y; W = $W; H = $H }
    $p = New-WdRoundRectPath $X $Y $W $H 10.0
    $col = if ($Hover -or $Active) { $th.Accent } else { $th.Btn }
    $b = New-Object System.Drawing.SolidBrush($col)
    $G.FillPath($b, $p); $b.Dispose()
    if (-not $Hover -and -not $Active) {
        $pen = New-Object System.Drawing.Pen($th.Border, 1)
        $G.DrawPath($pen, $p); $pen.Dispose()
    }
    $p.Dispose()
    $f = New-WdIconFont 10.5
    $tc = if ($Hover -or $Active) { $th.BgBottom } else { $th.Text }
    $tb = New-Object System.Drawing.SolidBrush($tc)
    Draw-WdText $G $Glyph $f $tb $X $Y $W $H 'Center' 'Center'
    $tb.Dispose(); $f.Dispose()
}

function Draw-WdBarRow {
    param($G, [single]$Y, [string]$Label, [int]$Pct, $Color, [single]$W)
    $th = $script:WdTheme
    $f = New-WdFont 12
    $bs = New-Object System.Drawing.SolidBrush($th.Sub)
    Draw-WdText $G $Label $f $bs 22 $Y 46 22 'Near' 'Center'
    $bs.Dispose()
    Draw-WdBar $G 72 ($Y + 8) ($W - 72 - 62) 6 $Pct $Color
    $bt = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G ('{0}%' -f $Pct) $f $bt ($W - 60) $Y 40 22 'Far' 'Center'
    $bt.Dispose(); $f.Dispose()
}

function Draw-WdTextRow {
    param($G, [single]$Y, [string]$Label, [string]$Value, [single]$W)
    $th = $script:WdTheme
    $f = New-WdFont 12
    $bs = New-Object System.Drawing.SolidBrush($th.Sub)
    Draw-WdText $G $Label $f $bs 22 $Y 46 22 'Near' 'Center'
    $bs.Dispose()
    $bt = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G $Value $f $bt 72 $Y ($W - 94) 22 'Far' 'Center'
    $bt.Dispose(); $f.Dispose()
}

# ---------- state painters ----------
function Draw-WdIslandMediaCompact {
    param($G, [single]$W, [single]$H)
    $th = $script:WdTheme
    $fi = New-WdIconFont 11
    $ba = New-Object System.Drawing.SolidBrush($th.Accent)
    Draw-WdText $G (Get-WdGlyph 'music') $fi $ba 14 0 22 $H 'Near' 'Center'
    $ba.Dispose(); $fi.Dispose()

    $label = Get-WdMediaLabel
    $f = New-WdFont 11.5
    $bt = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G $label $f $bt 38 0 ($W - 38 - 42) $H 'Near' 'Center'
    $bt.Dispose(); $f.Dispose()

    $glyph = if ($script:WdMedia.Playing) { Get-WdGlyph 'pause' } else { Get-WdGlyph 'play' }
    $script:IslButtons += @{ Id = 'media_toggle'; X = ($W - 38); Y = 6; W = 32; H = 32 }
    $fi2 = New-WdIconFont 10.5
    $col = if ($script:IslHover -eq 'media_toggle') { $th.Accent } else { $th.Sub }
    $bc = New-Object System.Drawing.SolidBrush($col)
    Draw-WdText $G $glyph $fi2 $bc ($W - 38) 6 32 32 'Center' 'Center'
    $bc.Dispose(); $fi2.Dispose()
}

function Draw-WdIslandGamePill {
    param($G, [single]$W, [single]$H)
    $th = $script:WdTheme
    $hb = New-Object System.Drawing.SolidBrush($th.AccentDim)
    $G.FillEllipse($hb, 10, ($H / 2.0 - 5.5), 11, 11); $hb.Dispose()
    $db = New-Object System.Drawing.SolidBrush($th.Accent)
    $G.FillEllipse($db, 14.2, ($H / 2.0 - 1.3), 4.6, 4.6); $db.Dispose()
    $f = New-WdFont 10.5 'Bold'
    $bt = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G $script:IslTime $f $bt 26 0 48 $H 'Near' 'Center'
    $bt.Dispose(); $f.Dispose()
    $f2 = New-WdFont 9
    $b2 = New-Object System.Drawing.SolidBrush($th.Accent)
    Draw-WdText $G '游戏' $f2 $b2 ($W - 44) 0 34 $H 'Far' 'Center'
    $b2.Dispose(); $f2.Dispose()
}

function Draw-WdIslandCompact {
    param($G, [single]$W, [single]$H)
    if (Test-WdMediaActive) { Draw-WdIslandMediaCompact $G $W $H; return }
    if ($script:IslGameMode) { Draw-WdIslandGamePill $G $W $H; return }
    $th = $script:WdTheme
    $hb = New-Object System.Drawing.SolidBrush($th.AccentDim)
    $G.FillEllipse($hb, 13, ($H / 2.0 - 9), 18, 18); $hb.Dispose()
    $db = New-Object System.Drawing.SolidBrush($th.Accent)
    $G.FillEllipse($db, 18, ($H / 2.0 - 4), 8, 8); $db.Dispose()

    $ft = New-WdFont 15.5 'Bold'
    $bt = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G $script:IslTime $ft $bt 36 0 70 $H 'Near' 'Center'
    $bt.Dispose(); $ft.Dispose()

    $fs = New-WdFont 10.8
    $bs = New-Object System.Drawing.SolidBrush($th.Sub)
    $st = ''
    if ($script:IslSnap) {
        if ([bool]$script:WdCfg.island.compactCycle -and $script:IslCompactAlt) {
            $st = Format-WdNetLine $script:IslSnap
        } else {
            $st = ('CPU {0}% · 内存 {1}%' -f $script:IslSnap.CpuPct, $script:IslSnap.MemPct)
        }
    }
    Draw-WdText $G $st $fs $bs 108 0 ($W - 122) $H 'Far' 'Center'
    $bs.Dispose(); $fs.Dispose()
}

function Draw-WdIslandFocus {
    param($G, [single]$W, [single]$H)
    $th = $script:WdTheme
    $hb = New-Object System.Drawing.SolidBrush($th.AccentDim)
    $G.FillEllipse($hb, 15, ($H / 2.0 - 8), 16, 16); $hb.Dispose()
    $db = New-Object System.Drawing.SolidBrush($th.Accent)
    $G.FillEllipse($db, 20, ($H / 2.0 - 3), 6, 6); $db.Dispose()
    $f = New-WdFont 13 'Bold'
    $bt = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G $script:WdFocus.Text $f $bt 40 0 ($W - 54) $H 'Near' 'Center'
    $bt.Dispose(); $f.Dispose()
}

function Draw-WdIslandToast {
    param($G, [single]$W, [single]$H)
    $th = $script:WdTheme
    $hb = New-Object System.Drawing.SolidBrush($th.AccentDim)
    $G.FillEllipse($hb, 15, ($H / 2.0 - 7), 14, 14); $hb.Dispose()
    $db = New-Object System.Drawing.SolidBrush($th.Accent)
    $G.FillEllipse($db, 20.5, ($H / 2.0 - 3.5), 7, 7); $db.Dispose()
    $f = New-WdFont 11.8
    $bt = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G $script:IslToast $f $bt 38 0 ($W - 54) $H 'Near' 'Center'
    $bt.Dispose(); $f.Dispose()
}

function Draw-WdIslandPanel {
    param($G, [single]$W, [single]$H)
    $th = $script:WdTheme
    $snap = $script:IslSnap
    $hasMedia = Test-WdMediaActive

    # 顶部强调线
    $gp = New-WdRoundRectPath (($W - 72.0) / 2.0) 0 72.0 3.0 1.5
    $gb = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(200, $th.Accent.R, $th.Accent.G, $th.Accent.B))
    $G.FillPath($gb, $gp); $gb.Dispose(); $gp.Dispose()

    # 时钟 + 日期
    $fd = New-WdFont 30 'Bold'
    $bt = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G $script:IslTime $fd $bt 22 12 168 38 'Near' 'Center'
    $bt.Dispose(); $fd.Dispose()

    $fsub = New-WdFont 11.5
    $bs = New-Object System.Drawing.SolidBrush($th.Sub)
    if ($snap) {
        $dateLine = [string]$snap.DateText
        if ([int]$snap.BatteryPct -ge 0) {
            if ($snap.BatteryCharging) { $dateLine += (' · 充电 ' + $snap.BatteryPct + '%') }
            else { $dateLine += (' · 电池 ' + $snap.BatteryPct + '%') }
        }
        Draw-WdText $G $dateLine $fsub $bs 24 51 196 18 'Near' 'Center'
    }
    $bs.Dispose(); $fsub.Dispose()

    # 右侧指标卡：CPU / 内存 + 已运行
    if ($snap) {
        $chipW = 104.0; $chipH = 44.0; $chipY = 13.0
        $cx1 = $W - 20.0 - $chipW * 2 - 8.0
        $cx2 = $W - 20.0 - $chipW
        $cards = @(
            @{ X = $cx1; Label = 'CPU'; Val = ([string]$snap.CpuPct + '%'); Color = $th.Accent },
            @{ X = $cx2; Label = '内存'; Val = ([string]$snap.MemPct + '%'); Color = $th.Accent2 }
        )
        $fcl = New-WdFont 9.5
        $fcv = New-WdFont 16 'Bold'
        foreach ($c in $cards) {
            Draw-WdCard $G $c.X $chipY $chipW $chipH 12.0 $th.Card $th.Border 110
            $lb = New-Object System.Drawing.SolidBrush($th.Sub)
            Draw-WdText $G $c.Label $fcl $lb ($c.X + 12) ($chipY + 4) ($chipW - 20) 14 'Near' 'Center'
            $lb.Dispose()
            $vb = New-Object System.Drawing.SolidBrush($c.Color)
            Draw-WdText $G $c.Val $fcv $vb ($c.X + 12) ($chipY + 17) ($chipW - 20) 24 'Near' 'Center'
            $vb.Dispose()
        }
        $fb = New-Object System.Drawing.SolidBrush($th.Sub)
        Draw-WdText $G ('已运行 ' + $snap.UptimeText) $fcl $fb ($W - 240) 62 220 16 'Far' 'Center'
        $fb.Dispose(); $fcl.Dispose(); $fcv.Dispose()
    }

    $y = 86.0
    if ($hasMedia) {
        Draw-WdCard $G 20 74 ($W - 40.0) 34 12.0 $th.Card $th.Border 100
        $fi = New-WdIconFont 10
        $bm = New-Object System.Drawing.SolidBrush($th.Accent)
        Draw-WdText $G (Get-WdGlyph 'music') $fi $bm 32 74 18 34 'Near' 'Center'
        $bm.Dispose(); $fi.Dispose()
        $fm = New-WdFont 11.5
        $bmt = New-Object System.Drawing.SolidBrush($th.Text)
        Draw-WdText $G (Get-WdMediaLabel) $fm $bmt 52 74 ($W - 52 - 132) 34 'Near' 'Center'
        $bmt.Dispose(); $fm.Dispose()
        $glyph = if ($script:WdMedia.Playing) { Get-WdGlyph 'pause' } else { Get-WdGlyph 'play' }
        Draw-WdIconButton $G ($W - 122) 77 32 28 (Get-WdGlyph 'prev') 'media_prev' ($script:IslHover -eq 'media_prev')
        Draw-WdIconButton $G ($W - 88) 77 32 28 $glyph 'media_toggle' ($script:IslHover -eq 'media_toggle')
        Draw-WdIconButton $G ($W - 54) 77 32 28 (Get-WdGlyph 'next') 'media_next' ($script:IslHover -eq 'media_next')
        $y = 116.0
    }

    if ($snap) {
        $rows = @(
            @{ Label = 'CPU';  Pct = [int]$snap.CpuPct;  A = $th.Accent;  B = $th.Accent2 },
            @{ Label = '内存'; Pct = [int]$snap.MemPct;  A = $th.Accent2; B = $th.Accent },
            @{ Label = '磁盘'; Pct = [int]$snap.DiskPct; A = $th.Good;    B = $th.Accent }
        )
        $fl = New-WdFont 11.5
        $fv = New-WdFont 11.5 'Bold'
        foreach ($r in $rows) {
            $lb = New-Object System.Drawing.SolidBrush($th.Sub)
            Draw-WdText $G $r.Label $fl $lb 24 $y 44 20 'Near' 'Center'
            $lb.Dispose()
            Draw-WdGradBar $G 72 ($y + 6.5) ($W - 72 - 70) 7.0 ([int]$r.Pct) $r.A $r.B
            $vb = New-Object System.Drawing.SolidBrush($th.Text)
            Draw-WdText $G ([string]$r.Pct + '%') $fv $vb ($W - 66) $y 42 20 'Far' 'Center'
            $vb.Dispose()
            $y += 25.0
        }
        $lb = New-Object System.Drawing.SolidBrush($th.Sub)
        Draw-WdText $G '网速' $fl $lb 24 $y 44 20 'Near' 'Center'
        $lb.Dispose()
        $nv = New-Object System.Drawing.SolidBrush($th.Accent)
        Draw-WdText $G (Format-WdNetLine $snap) $fl $nv 72 $y ($W - 94) 20 'Far' 'Center'
        $nv.Dispose()
        $fl.Dispose(); $fv.Dispose()
        $y += 22.0
    }
    $by = $y + 12.0

    $focusLabel = if ($script:WdFocus.Active) { '结束专注' } else { '专注' }
    $labels = @(
        @('ai', 'AI 助手'), @('opt', '一键优化'), @('focus', $focusLabel),
        @('otp', '验证码'), @('settings', '设置'), @('update', '更新'), @('collapse', '收起')
    )
    $n = $labels.Count
    $gap = 6.0; $x0 = 20.0
    $bw = ($W - 40.0 - $gap * ($n - 1)) / $n
    for ($i = 0; $i -lt $n; $i++) {
        $bx = $x0 + $i * ($bw + $gap)
        $id = [string]$labels[$i][0]
        Draw-WdPillButton $G $bx $by $bw 34 ([string]$labels[$i][1]) $id ($script:IslHover -eq $id) ($id -eq 'ai')
    }
}

function Draw-WdIslandAi {
    param($G, [single]$W, [single]$H)
    $th = $script:WdTheme

    # 顶部强调线
    $gp = New-WdRoundRectPath (($W - 72.0) / 2.0) 0 72.0 3.0 1.5
    $gb = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(200, $th.Accent.R, $th.Accent.G, $th.Accent.B))
    $G.FillPath($gb, $gp); $gb.Dispose(); $gp.Dispose()

    # 标题
    $ring = New-Object System.Drawing.SolidBrush($th.AccentDim)
    $G.FillEllipse($ring, 20, 15, 18, 18); $ring.Dispose()
    $dot = New-Object System.Drawing.SolidBrush($th.Accent)
    $G.FillEllipse($dot, 25, 20, 8, 8); $dot.Dispose()
    $ft = New-WdFont 12.5 'Bold'
    $bt = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G 'Windynamic AI' $ft $bt 46 10 142 28 'Near' 'Center'
    $bt.Dispose(); $ft.Dispose()

    # 右侧按钮：历史 / 新对话 / 复制 / 返回
    $xBack = $W - 20.0 - 54.0
    $xCopy = $xBack - 6.0 - 32.0
    $xNew = $xCopy - 6.0 - 32.0
    $xHist = $xNew - 6.0 - 32.0
    # 状态胶囊
    $status = Get-WdAiStatusText
    $fs = New-WdFont 10.5
    $tw = Get-WdTextWidth $status 10.5 'Regular'
    if ($tw -lt 10) { $tw = $status.Length * 11.0 }
    $pillW = [Math]::Min(140.0, [Math]::Max(52.0, $tw + 18.0))
    $pillX = $xHist - 8.0 - $pillW
    if ($pillX -lt 192.0) { $pillX = 192.0; $pillW = $xHist - 8.0 - $pillX }
    if ($pillW -lt 30.0) { $pillW = 30.0 }
    $pp = New-WdRoundRectPath $pillX 17.0 $pillW 22.0 11.0
    $pbg = if ($script:AiBusy) { [System.Drawing.Color]::FromArgb(60, $th.Accent.R, $th.Accent.G, $th.Accent.B) } else { $th.Card }
    $pb = New-Object System.Drawing.SolidBrush($pbg)
    $G.FillPath($pb, $pp); $pb.Dispose(); $pp.Dispose()
    $pc = if ($script:AiBusy) { $th.Accent } else { $th.Sub }
    $pt = New-Object System.Drawing.SolidBrush($pc)
    Draw-WdText $G $status $fs $pt $pillX 17.0 $pillW 22.0 'Center' 'Center'
    $pt.Dispose(); $fs.Dispose()

    Draw-WdIconButton $G $xHist 14 32 28 (Get-WdGlyph 'history') 'history' ($script:IslHover -eq 'history')
    Draw-WdIconButton $G $xNew 14 32 28 (Get-WdGlyph 'new') 'newchat' ($script:IslHover -eq 'newchat')
    Draw-WdIconButton $G $xCopy 14 32 28 (Get-WdGlyph 'copy') 'copy' ($script:IslHover -eq 'copy')
    Draw-WdPillButton $G $xBack 14 54 28 '返回' 'back' ($script:IslHover -eq 'back')

    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(120, $th.Border.R, $th.Border.G, $th.Border.B), 1)
    $G.DrawLine($pen, 22, 50, $W - 22, 50)
    $pen.Dispose()

    $tran = Get-WdAiTranscript
    $hasChat = (($tran.Count -gt 0) -or [bool]$script:AiQuestion -or [bool]$script:AiAnswer -or [bool]$script:AiBusy)

    if (-not $hasChat) {
        # 欢迎态：标题 + 建议胶囊
        $fw = New-WdFont 18 'Bold'
        $bw = New-Object System.Drawing.SolidBrush($th.Text)
        Draw-WdText $G '有什么可以帮你？' $fw $bw 22 92 ($W - 44) 30 'Center' 'Center'
        $bw.Dispose(); $fw.Dispose()
        $fs2 = New-WdFont 11
        $bs2 = New-Object System.Drawing.SolidBrush($th.Sub)
        Draw-WdText $G '写作 · 改代码 · 查资料 · 做计划 · 也能帮你操作电脑' $fs2 $bs2 22 124 ($W - 44) 20 'Center' 'Center'
        $bs2.Dispose(); $fs2.Dispose()
        $chipH = 32.0; $gapC = 8.0
        $cw = @()
        $tot = 0.0
        foreach ($sug in $script:IslAiSuggest) {
            $w0 = [Math]::Max(80.0, (Get-WdTextWidth $sug 11 'Regular') + 24.0)
            $cw += $w0; $tot += $w0
        }
        $tot += $gapC * ($script:IslAiSuggest.Count - 1)
        $cx = ($W - $tot) / 2.0
        $fc = New-WdFont 11
        for ($i = 0; $i -lt $script:IslAiSuggest.Count; $i++) {
            $id = 'sug:' + $i
            $w0 = [double]$cw[$i]
            $script:IslButtons += @{ Id = $id; X = $cx; Y = 158.0; W = $w0; H = $chipH }
            $hov = ($script:IslHover -eq $id)
            $p = New-WdRoundRectPath $cx 158.0 $w0 $chipH 16.0
            $cb = New-Object System.Drawing.SolidBrush($(if ($hov) { $th.Accent } else { $th.Btn }))
            $G.FillPath($cb, $p); $cb.Dispose()
            if (-not $hov) { $pen2 = New-Object System.Drawing.Pen($th.Border, 1); $G.DrawPath($pen2, $p); $pen2.Dispose() }
            $p.Dispose()
            $tc = New-Object System.Drawing.SolidBrush($(if ($hov) { $th.BgBottom } else { $th.Text }))
            Draw-WdText $G ([string]$script:IslAiSuggest[$i]) $fc $tc $cx 158.0 $w0 $chipH 'Center' 'Center'
            $tc.Dispose()
            $cx += $w0 + $gapC
        }
        $fc.Dispose()
        $fh = New-WdFont 10
        $bh2 = New-Object System.Drawing.SolidBrush($th.Sub)
        Draw-WdText $G 'Win+Shift+W 打开底部大窗口 · 支持对话历史' $fh $bh2 22 204 ($W - 44) 18 'Center' 'Center'
        $bh2.Dispose(); $fh.Dispose()
    } else {
        # 对话态：问题气泡 + 回答
        $fq = New-WdFont 12
        $qy = 60.0
        if ($script:AiQuestion) {
            $qtxt = [string]$script:AiQuestion
            $qth = Get-WdWrappedTextHeight $G $qtxt $fq ($W - 44 - 26)
            if ($qth -lt 18) { $qth = 18 }
            if ($qth -gt 42) { $qth = 42 }
            $qh = $qth + 12.0
            Draw-WdCard $G 22 $qy ($W - 44) $qh 10.0 ([System.Drawing.Color]::FromArgb(40, $th.Accent.R, $th.Accent.G, $th.Accent.B)) $th.Accent 120
            $qb = New-Object System.Drawing.SolidBrush($th.Text)
            Draw-WdText $G $qtxt $fq $qb 35 ($qy + 6) ($W - 44 - 26) $qth 'Near' 'Near' $true
            $qb.Dispose()
            $qy += $qh + 8.0
        }
        $ans = ''
        if ($script:AiBusy -and -not $script:AiAnswer) { $ans = Get-WdAiStatusText }
        elseif ($script:AiAnswer) { $ans = [string]$script:AiAnswer }
        $ay = $qy
        $ah = ($H - 106.0) - $ay
        if ($ah -lt 20) { $ah = 20 }
        if ($ans) {
            $col = if ($script:AiBusy -and -not $script:AiAnswer) { $th.Accent } else { $th.Text }
            $fa = New-WdFont 12.5
            $ba = New-Object System.Drawing.SolidBrush($col)
            Draw-WdText $G $ans $fa $ba 22 $ay ($W - 44) $ah 'Near' 'Near' $true
            $ba.Dispose(); $fa.Dispose()
        }
        $fq.Dispose()
    }

    # 输入槽（自绘底 + 原生 TextBox 覆盖其上）
    $wellY = $H - 98.0; $wellW = $W - 22.0 - 70.0 - 10.0 - 22.0
    Draw-WdCard $G 22 $wellY $wellW 42 15.0 $th.Card $th.Border 160

    # 发送按钮（主按钮）
    $sendLabel = if ($script:AiBusy) { '…' } else { '发送' }
    Draw-WdPillButton $G ($W - 92.0) ($H - 94.0) 70 34 $sendLabel 'send' ($script:IslHover -eq 'send') (-not $script:AiBusy)

    # 窗口最下方：幻鹰重构 × 锋刃奇点 品牌标志
    Draw-WdBrandLockup $G ([single]($W / 2.0)) ([single]($H - 21.0)) 22 'Center' 0.9
}

function Draw-WdIsland {
    param($G, [single]$W, [single]$H)
    $th = $script:WdTheme
    $G.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $G.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit
    $script:IslButtons = @()

    $st = $script:IslState
    $rad = [single](26.0)
    if ($st -eq 'compact' -or $st -eq 'toast' -or $st -eq 'focus') { $rad = [single]($H / 2.0) }
    if ($rad -gt $H / 2.0) { $rad = [single]($H / 2.0) }
    $path = New-WdRoundRectPath 0 0 $W $H $rad
    $rect = New-Object System.Drawing.RectangleF(0, 0, $W, $H)
    $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $th.BgTop, $th.BgBottom, [System.Drawing.Drawing2D.LinearGradientMode]::Vertical)
    $G.FillPath($bg, $path); $bg.Dispose()
    $pen = New-Object System.Drawing.Pen($th.Border, 1)
    $G.DrawPath($pen, $path); $pen.Dispose()
    $path.Dispose()

    switch ($st) {
        'compact' { Draw-WdIslandCompact $G $W $H }
        'toast'   { Draw-WdIslandToast $G $W $H }
        'focus'   { Draw-WdIslandFocus $G $W $H }
        'panel'   { Draw-WdIslandPanel $G $W $H }
        'ai'      { Draw-WdIslandAi $G $W $H }
        'otp'     { Draw-WdIslandOtp $G $W $H }
    }
}

# ---------- hit testing & actions ----------
function Get-WdHit {
    param([int]$Px, [int]$Py)
    $x = $Px / $script:WdScale
    $y = $Py / $script:WdScale
    foreach ($b in $script:IslButtons) {
        if ($x -ge $b.X -and $x -le ($b.X + $b.W) -and $y -ge $b.Y -and $y -le ($b.Y + $b.H)) { return [string]$b.Id }
    }
    return ''
}

function Enter-WdAiMode {
    Set-WdIslandState 'ai'
    if ($script:IslAiBox) {
        try { $script:IslForm.Activate(); $script:IslAiBox.Focus() } catch { }
    }
}

function Show-WdIslandAi {
    if (-not $script:IslForm -or $script:IslForm.IsDisposed) { Start-WdIsland }
    Enter-WdAiMode
}

function Start-WdAiQuestion {
    if (-not $script:IslAiBox) { return }
    $q = ([string]$script:IslAiBox.Text).Trim()
    if (-not $q) { return }
    if (-not (Test-WdAiConfigured)) { Show-WdToast 'AI 未配置：托盘 → 设置 → 填 API Key'; return }
    if ($script:AiBusy) { return }
    $script:IslAiBox.Text = ''
    [void](Send-WdAiPrompt $q)
    if ($script:IslAiBox -and $script:IslAiBox.Enabled) { try { $script:IslAiBox.Focus() } catch { } }
}

function Update-WdFocusText {
    $rem = $script:WdFocus.EndAt - (Get-Date)
    if ($rem.TotalSeconds -lt 0) { $rem = [TimeSpan]::Zero }
    $secs = [int][Math]::Ceiling($rem.TotalSeconds)
    $mm = [int][Math]::Floor($secs / 60)
    $ss = $secs % 60
    $script:WdFocus.Text = ('专注 {0}:{1:00}' -f $mm, $ss)
}

function Start-WdFocus {
    $min = [int]$script:WdCfg.focus.minutes
    if ($min -lt 1) { $min = 1 }
    if ($min -gt 180) { $min = 180 }
    $script:WdFocus.Active = $true
    $script:WdFocus.EndAt = (Get-Date).AddMinutes($min)
    Update-WdFocusText
    Show-WdToast ('专注开始：' + $min + ' 分钟，点灵动岛可结束') 2400
}

function Stop-WdFocus {
    param([bool]$Silent = $false)
    $script:WdFocus.Active = $false
    $script:WdFocus.EndAt = [DateTime]::MinValue
    if ($script:IslState -eq 'focus') { Set-WdIslandState 'compact' }
    if (-not $Silent) { Show-WdToast '已结束专注' 1600 }
}

function Toggle-WdFocus {
    if ($script:WdFocus.Active) { Stop-WdFocus } else { Start-WdFocus }
}

function Invoke-WdOptimizeAction {
    try {
        if ($script:IslForm -and -not $script:IslForm.IsDisposed) { $script:IslForm.Cursor = [System.Windows.Forms.Cursors]::WaitCursor }
        $r = Invoke-WdOptimize
        $parts = @()
        $tfiles = [int]$r.TempFiles + [int]$r.BrowserFiles + [int]$r.ThumbFiles
        $tmb = [double]$r.TempMB + [double]$r.BrowserMB + [double]$r.ThumbMB
        if ($tfiles -gt 0 -or $tmb -gt 0) {
            $parts += ('清理 {0} 个文件（{1} MB）' -f $tfiles, [Math]::Round($tmb, 1))
        }
        if ($r.MemMB -gt 0) { $parts += ('释放内存 {0} MB' -f [int]$r.MemMB) }
        if ($r.BrowserSkipped -and @($r.BrowserSkipped).Count -gt 0) { $parts += ('浏览器运行中，跳过 ' + (@($r.BrowserSkipped) -join '/')) }
        if ($r.Notes) { foreach ($n in $r.Notes) { $parts += [string]$n } }
        $msg = ''
        if ($parts.Count -gt 0) { $msg = '优化完成：' + ($parts -join '，') } else { $msg = '系统已经很干净，无需优化' }
        Show-WdToast $msg 3600
    } catch {
        Show-WdToast ('优化失败：' + $_.Exception.Message)
    } finally {
        try { if ($script:IslForm -and -not $script:IslForm.IsDisposed) { $script:IslForm.Cursor = [System.Windows.Forms.Cursors]::Default } } catch { }
    }
}

function Invoke-WdUpdateAction {
    try {
        Show-WdToast '正在检查更新…' 20000
        $r = Invoke-WdCheckUpdate
        if ($r.Status -eq 'available' -and $r.AssetUrl) {
            Show-WdToast ('发现 ' + $r.Latest + '，正在下载…') 60000
            $a = Invoke-WdApplyUpdate $r.AssetUrl
            if ($a.ok) {
                Show-WdToast ('更新完成（' + $r.Latest + '），即将重启') 2500
                Restart-WdApp
                Stop-WdApp
            } else { Show-WdToast $a.message 3500 }
        } else {
            Show-WdToast $r.Message 3500
        }
    } catch { Show-WdToast ('更新失败：' + $_.Exception.Message) }
}

function Start-WdDeferredSettings {
    # 先让灵动岛收起动画播完（约 7 帧 / 230ms），再构建设置窗口；
    # 设置窗口控件多、构建慢，若与动画同帧执行会把 UI 线程堵住，动画冻在半路。
    try {
        if ($script:IslSettingsTimer) { try { $script:IslSettingsTimer.Stop(); $script:IslSettingsTimer.Dispose() } catch { } }
        $script:IslSettingsTimer = New-Object System.Windows.Forms.Timer
        $script:IslSettingsTimer.Interval = 320
        $script:IslSettingsTimer.Add_Tick({
            try { $script:IslSettingsTimer.Stop(); $script:IslSettingsTimer.Dispose() } catch { }
            $script:IslSettingsTimer = $null
            Open-WdSettings
        })
        $script:IslSettingsTimer.Start()
    } catch { Open-WdSettings }
}

function Invoke-WdIslandClick {
    param([int]$X, [int]$Y)
    $hit = Get-WdHit $X $Y
    $st = $script:IslState
    if ($st -eq 'compact') {
        if ($hit -eq 'media_toggle') { Send-WdMediaCommand 'toggle'; return }
        Set-WdIslandState 'panel'; return
    }
    if ($st -eq 'focus') { Set-WdIslandState 'panel'; return }
    if ($st -eq 'toast') { Set-WdIslandState 'panel'; return }
    if ($st -eq 'ai') {
        switch ($hit) {
            'back'    { Set-WdIslandState 'panel' }
            'send'    { Start-WdAiQuestion }
            'copy'    { Copy-WdAiAnswer }
            'newchat' { Reset-WdAiChat }
            'history' { Show-WdAiDock 'history' }
        }
        if ($hit -like 'sug:*') {
            $idx = -1
            try { $idx = [int]$hit.Substring(4) } catch { }
            if ($idx -ge 0 -and $idx -lt $script:IslAiSuggest.Count) {
                if ($script:IslAiBox) { $script:IslAiBox.Text = '' }
                [void](Send-WdAiPrompt ([string]$script:IslAiSuggest[$idx]))
            }
        }
        return
    }
    if ($st -eq 'otp') {
        switch ($hit) {
            'back'      { Set-WdIslandState 'panel' }
            'otp_clear' { Clear-WdOtpItems; Show-WdToast '验证码列表已清空' 1600 }
        }
        if ($hit -like 'otp_copy:*') {
            $idx = -1
            try { $idx = [int]$hit.Substring(9) } catch { }
            if ($idx -ge 0) { Copy-WdOtpItem $idx }
        }
        return
    }
    if ($st -eq 'panel') {
        switch ($hit) {
            'ai'           { Enter-WdAiMode }
            'opt'          { Invoke-WdOptimizeAction }
            'focus'        { Toggle-WdFocus }
            'settings'     { Set-WdIslandState (Get-WdIdleState); Start-WdDeferredSettings }
            'update'       { Invoke-WdUpdateAction }
            'otp'          { Set-WdIslandState 'otp' }
            'collapse'     { Set-WdIslandState (Get-WdIdleState) }
            'media_prev'   { Send-WdMediaCommand 'previous' }
            'media_toggle' { Send-WdMediaCommand 'toggle' }
            'media_next'   { Send-WdMediaCommand 'next' }
        }
    }
}

# ---------- timer loop ----------
function Draw-WdIslandOtp {
    param($G, [single]$W, [single]$H)
    $th = $script:WdTheme

    # 顶部强调线
    $gp = New-WdRoundRectPath (($W - 72.0) / 2.0) 0 72.0 3.0 1.5
    $gb = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(200, $th.Accent.R, $th.Accent.G, $th.Accent.B))
    $G.FillPath($gb, $gp); $gb.Dispose(); $gp.Dispose()

    Draw-WdPillButton $G 14 10 54 28 '返回' 'back' ($script:IslHover -eq 'back')

    $ft = New-WdFont 14 'Bold'
    $bt = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G '验证码助手' $ft $bt 78 11 110 26 'Near' 'Center'
    $bt.Dispose(); $ft.Dispose()

    $items = Get-WdOtpItems
    $cnt = $items.Count
    $fs = New-WdFont 10.5
    $ps = New-Object System.Drawing.SolidBrush($th.Sub)
    $status = if ($cnt -gt 0) { ('共 ' + $cnt + ' 条 · 点卡片复制') } else { '等待捕获…' }
    Draw-WdText $G $status $fs $ps ($W - 170) 11 156 26 'Far' 'Center'
    $ps.Dispose(); $fs.Dispose()

    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(120, $th.Border.R, $th.Border.G, $th.Border.B), 1)
    $G.DrawLine($pen, 22, 44, $W - 22, 44)
    $pen.Dispose()

    if ($cnt -eq 0) {
        $fh = New-WdFont 11.5
        $bh = New-Object System.Drawing.SolidBrush($th.Sub)
        Draw-WdText $G '复制含验证码的文本会自动捕获；手机装「短信转发」类 App 推送到本机端口、或在设置里配置邮箱后也能自动收。' $fh $bh 26 62 ($W - 52) 40 'Near' 'Near'
        $port = [int]$script:WdCfg.otp.httpPort
        Draw-WdText $G ('推送地址：http://127.0.0.1:' + $port + '/?code=123456  ｜  邮箱：设置 → 验证码 填 IMAP + 授权码') $fh $bh 26 106 ($W - 52) 22 'Near' 'Near'
        $bh.Dispose(); $fh.Dispose()
    } else {
        $y = 52.0
        $rowH = 34.0; $gap = 6.0
        $rows = [Math]::Floor(($H - $y - 40.0) / ($rowH + $gap))
        $shown = [Math]::Min($cnt, [Math]::Max(1, [int]$rows))
        for ($i = 0; $i -lt $shown; $i++) {
            $it = $items[$i]
            $hover = ($script:IslHover -eq ('otp_copy:' + $i))
            Draw-WdCard $G 20 $y ($W - 40.0) $rowH 12.0 $th.Card $th.Border $(if ($hover) { 200 } else { 110 })
            $fl = New-WdFont 10.5
            $bl = New-Object System.Drawing.SolidBrush($th.Sub)
            $meta = [string]$it.Source + ' · ' + $it.Time.ToString('HH:mm')
            Draw-WdText $G $meta $fl $bl 34 $y 118 $rowH 'Near' 'Center'
            $bl.Dispose(); $fl.Dispose()
            $fc = New-WdFont 16 'Bold'
            $bc = New-Object System.Drawing.SolidBrush($th.Accent)
            Draw-WdText $G ([string]$it.Code) $fc $bc 154 $y ($W - 154 - 100) $rowH 'Near' 'Center'
            $bc.Dispose(); $fc.Dispose()
            $fh = New-WdFont 10
            $bh = New-Object System.Drawing.SolidBrush($(if ($hover) { $th.Accent } else { $th.Sub }))
            Draw-WdText $G '点击复制' $fh $bh ($W - 102) $y 80 $rowH 'Far' 'Center'
            $bh.Dispose(); $fh.Dispose()
            $script:IslButtons += @{ Id = ('otp_copy:' + $i); X = 20; Y = $y; W = ($W - 40.0); H = $rowH }
            $y += $rowH + $gap
        }
        $clearY = $H - 40.0
        Draw-WdPillButton $G 20 $clearY 64 28 '清空' 'otp_clear' ($script:IslHover -eq 'otp_clear')
        $fh2 = New-WdFont 10
        $bh2 = New-Object System.Drawing.SolidBrush($th.Sub)
        $latest = Get-WdOtpLatest
        Draw-WdText $G ('最新 ' + $latest + ' · 10 分钟内同码去重') $fh2 $bh2 96 $clearY ($W - 116) 28 'Near' 'Center'
        $bh2.Dispose(); $fh2.Dispose()
    }
}

function Get-WdOtpSig {
    try { return ((Get-WdOtpLatest) + '|' + (Get-WdOtpItems).Count) } catch { return '' }
}

function Get-WdIslandVisualSig {
    $s = $script:IslSnap
    $snapSig = ''
    if ($s) {
        $snapSig = ('{0}|{1}|{2}|{3}|{4}|{5}|{6}|{7}|{8}' -f $s.CpuPct, $s.MemPct, $s.DiskPct, $s.NetUp, $s.NetDown, $s.BatteryPct, [int]$s.BatteryCharging, $s.UptimeText, $s.DateText)
    }
    $m = $script:WdMedia
    $mediaSig = ''
    if ($m) { $mediaSig = ('{0}|{1}|{2}|{3}' -f [int]$m.Active, [int]$m.Playing, $m.Title, $m.Artist) }
    $foc = ('{0}|{1}' -f [int]$script:WdFocus.Active, $script:WdFocus.Text)
    $ai = ('{0}|{1}|{2}|{3}|{4}|{5}' -f [int]$script:AiBusy, $script:AiRound, $script:AiQuestion, $script:AiAnswer, $script:AiFlash.Text, (Get-WdAiStatusText))
    $otpSig = Get-WdOtpSig
    return ('{0}|{1}|{2}|{3}|{4}|{5}|{6}|{7}|{8}|{9}|{10}|{11}|{12}' -f $script:IslState, [int]($script:IslCur.W * 4), [int]($script:IslCur.H * 4), $script:IslTime, $script:IslHover, [int]$script:IslCompactAlt, $snapSig, $mediaSig, $foc, $ai, $script:IslToast, [int]$script:IslGameMode, $otpSig)
}

function Update-WdFullscreenMode {
    # 全屏 / 游戏检测（每 500ms 最多一次）；与灵动岛是否存在解耦，返回 $true 表示游戏模式状态发生变化
    try {
        $now = Get-Date
        if (($now - $script:IslLastFsCheck).TotalMilliseconds -lt 500) { return $false }
        $script:IslLastFsCheck = $now
        $f = $script:IslForm
        if ($f -and $f.IsDisposed) { $f = $null }
        if (-not [bool]$script:WdCfg.island.autoHideFullscreen) {
            if (-not $script:IslGameMode) { return $false }
            $script:IslGameMode = $false
            try { if (Get-Command Set-WdWidgetsGameHidden -ErrorAction SilentlyContinue) { Set-WdWidgetsGameHidden $false } } catch { }
            if ($f) { try { Update-WdIslandTarget } catch { } }
            return $true
        }
        $own = [IntPtr]::Zero
        if ($f) { try { $own = $f.Handle } catch { } }
        $fs = $false
        try {
            if ((Initialize-WdNative) -and ('WdNative' -as [type])) {
                $fs = [WdNative]::IsFullscreenForeground($own, [uint32]$PID)
            }
        } catch { }
        if ($fs -eq $script:IslGameMode) { return $false }
        $script:IslGameMode = $fs
        if ($fs) {
            if ($f) {
                try {
                    if ($script:IslState -eq 'panel' -or $script:IslState -eq 'toast' -or $script:IslState -eq 'ai') {
                        Set-WdIslandState (Get-WdIdleState)
                    }
                } catch { }
            }
            try { if (Get-Command Hide-WdAiDock -ErrorAction SilentlyContinue) { Hide-WdAiDock } } catch { }
            try { if (Get-Command Set-WdWidgetsGameHidden -ErrorAction SilentlyContinue) { Set-WdWidgetsGameHidden $true } } catch { }
            Write-WdLog 'game mode on: island -> top mini pill, widgets hidden'
        } else {
            try { if (Get-Command Set-WdWidgetsGameHidden -ErrorAction SilentlyContinue) { Set-WdWidgetsGameHidden $false } } catch { }
            Write-WdLog 'game mode off'
        }
        if ($f) { try { Update-WdIslandTarget } catch { } }
        return $true
    } catch { return $false }
}

function Update-WdIsland {
    try {
        $f = $script:IslForm
        if (-not $f -or $f.IsDisposed) { return }
        $now = Get-Date
        $redraw = $false

        if (($now - $script:IslLastRefresh).TotalMilliseconds -ge 900) {
            $script:IslLastRefresh = $now
            $script:IslTime = $now.ToString('HH:mm')
            $script:IslSnap = Get-WdSystemSnapshot
            $redraw = $true
        }

        # 媒体状态变化 → 尺寸/内容跟着变（音乐胶囊 / 面板音乐条）
        $msig = ''
        if ($script:WdMedia) {
            $msig = ('{0}|{1}|{2}|{3}' -f $script:WdMedia.Active, $script:WdMedia.Playing, $script:WdMedia.Title, $script:WdMedia.Artist)
        }
        if ($msig -ne $script:IslLastMediaSig) {
            $script:IslLastMediaSig = $msig
            if ($script:IslState -eq 'compact' -or $script:IslState -eq 'panel') {
                $oldW = $script:IslTarget.W; $oldH = $script:IslTarget.H
                Update-WdIslandTarget
                if ($script:IslTarget.W -ne $oldW -or $script:IslTarget.H -ne $oldH) {
                    if ($script:IslTimer) { try { $script:IslTimer.Interval = 33 } catch { } }
                }
            }
            $redraw = $true
        }

        # 收起态网速轮播（4 秒一换）
        if ($script:IslState -eq 'compact' -and -not (Test-WdMediaActive) -and [bool]$script:WdCfg.island.compactCycle) {
            if (($now - $script:IslAltAt).TotalMilliseconds -ge 4000) {
                $script:IslAltAt = $now
                $script:IslCompactAlt = -not $script:IslCompactAlt
                $redraw = $true
            }
        } else {
            $script:IslAltAt = $now
        }

        # 专注倒计时
        if ($script:WdFocus.Active) {
            if ($now -ge $script:WdFocus.EndAt) {
                $script:WdFocus.Active = $false
                Show-WdToast '专注完成，休息一下' 4000
                $redraw = $true
            } else {
                $before = $script:WdFocus.Text
                Update-WdFocusText
                if ($before -ne $script:WdFocus.Text) { $redraw = $true }
            }
        }

        # AI 任务推进（多轮 / 工具调用循环在 wd-ai.ps1 的 Update-WdAiWork 里统一处理）
        if ($script:AiBusy -and $script:AiJob) {
            if (Update-WdAiWork) { $redraw = $true }
        }

        # 验证码助手：推送/轮询结果汇入 + 剪贴板识别（1.2s 节流）
        if ([bool]$script:WdCfg.otp.enabled) {
            if (Update-WdOtp) {
                $redraw = $true
                if (-not $script:IslGameMode) { Show-WdToast ('收到验证码 ' + (Get-WdOtpLatest) + ' · 点击面板可复制') 3000 }
            }
            if ($null -eq $script:IslLastClipCheck) { $script:IslLastClipCheck = $now }
                if (($now - $script:IslLastClipCheck).TotalMilliseconds -ge 1200) {
                    $script:IslLastClipCheck = $now
                    if (Test-WdOtpClipboard) {
                        $redraw = $true
                        if (-not $script:IslGameMode) { Show-WdToast ('检测到验证码 ' + (Get-WdOtpLatest) + '（来自剪贴板）') 3000 }
                    }
                }
        }

        # AI 状态闪示过期
        if ($script:AiFlash.Text -ne '' -and $now -ge $script:AiFlash.Until) {
            $script:AiFlash.Text = ''
            if ($script:IslState -eq 'ai') { $redraw = $true }
        }

        if ($script:IslState -eq 'toast' -and $now -ge $script:IslToastUntil) {
            Set-WdIslandState (Get-WdIdleState)
            $redraw = $true
        }

        if ($script:IslState -eq 'panel') {
            $mp = [System.Windows.Forms.Cursor]::Position
            if ($f.Bounds.Contains($mp)) { $script:IslOutSince = $null }
            else {
                if ($null -eq $script:IslOutSince) { $script:IslOutSince = $now }
                elseif (($now - $script:IslOutSince).TotalMilliseconds -gt $script:WdCfg.island.autoCollapseMs) {
                    Set-WdIslandState (Get-WdIdleState)
                    $redraw = $true
                }
            }
        } elseif ($script:IslState -eq 'ai') {
            $mp = [System.Windows.Forms.Cursor]::Position
            $typing = ($script:IslAiBox -and $script:IslAiBox.Focused) -or -not [string]::IsNullOrEmpty([string]$script:IslAiBox.Text)
            if (-not $f.Bounds.Contains($mp) -and -not $typing -and -not $script:AiBusy) {
                if ($null -eq $script:IslOutSince) { $script:IslOutSince = $now }
                elseif (($now - $script:IslOutSince).TotalMilliseconds -gt 20000) {
                    Set-WdIslandState (Get-WdIdleState)
                    $redraw = $true
                }
            } else { $script:IslOutSince = $null }
        }

        # 游戏 / 全屏应用：自动收起到顶部小胶囊，隐藏小组件与底部 AI 窗口；退出后自动恢复
        # 检测逻辑在 Update-WdFullscreenMode 里，灵动岛关闭时主循环仍会调用它，所以小组件和底部窗口照样避让
        if (Update-WdFullscreenMode) { $redraw = $true }

        # 智能半透明：收起态胶囊被其他程序窗口压住、且鼠标不在胶囊上时自动变半透明，鼠标移上来立刻恢复
        if ([bool]$script:WdCfg.island.smartFade -and ($script:IslState -eq 'compact' -or $script:IslState -eq 'focus')) {
            if (($now - $script:IslLastCoverCheck).TotalMilliseconds -ge 320) {
                $script:IslLastCoverCheck = $now
                $tgt = 255
                try {
                    # 窗口固定为最大尺寸，遮挡判定必须用当前视觉矩形（Region 内真正可见的部分）
                    $vr = New-Object System.Drawing.Rectangle(
                        ($f.Left + [int]$script:IslOffX), ($f.Top + [int]$script:IslOffY),
                        [int][Math]::Round($script:IslCur.W * $script:WdScale),
                        [int][Math]::Round($script:IslCur.H * $script:WdScale))
                    $cursorIn = $vr.Contains([System.Windows.Forms.Cursor]::Position)
                    if (-not $cursorIn) {
                        $b = $vr
                        $covered = [WdNative]::IsCoveredByOtherApp($b.Left, $b.Top, $b.Right, $b.Bottom, [uint32]$PID)
                        if ($covered) {
                            $tgt = [int]$script:WdCfg.island.fadeAlpha
                            if ($tgt -lt 60) { $tgt = 60 }
                            if ($tgt -gt 245) { $tgt = 245 }
                        }
                    }
                } catch { }
                if ($tgt -ne $script:IslDimTarget) { $script:IslDimTarget = $tgt; $script:IslDimDirty = $true }
            }
        } elseif ($script:IslDimTarget -ne 255) {
            $script:IslDimTarget = 255
            $script:IslDimDirty = $true
        }
        if ($script:IslDimDirty) {
            $script:IslDimDirty = $false
            try {
                [WdNative]::SetLayeredAlpha($f.Handle, [byte]$script:IslDimTarget)
                if ($script:IslDimTarget -lt 255) { $script:IslLayered = $true }
            } catch { }
        }

        # 置顶守护：全屏程序 / 资源管理器重启后可能把灵动岛挤下去，定期确认并恢复置顶
        if (-not $script:IslLastTopCheck -or (($now - $script:IslLastTopCheck).TotalMilliseconds -ge 1600)) {
            $script:IslLastTopCheck = $now
            try {
                if ($f.Visible -and -not $script:IslGameMode) {
                    $h = $f.Handle
                    if ($h -ne [IntPtr]::Zero -and -not [WdNative]::IsTopMost($h)) {
                        [void][WdNative]::BringTopMost($h)
                        Write-WdLog 'island topmost restored'
                    }
                }
            } catch { }
        }

        # 智能加速（可选，默认关闭）
        if ([bool]$script:WdCfg.optimize.autoMemory -and ($now - $script:IslLastAutoMemCheck).TotalSeconds -ge 5) {
            $script:IslLastAutoMemCheck = $now
            if (Test-WdAutoMemDue $script:IslSnap) { Invoke-WdAutoMem }
        }

        # 尺寸动画（缓动收敛快：约 7 帧到位）
        $c = $script:IslCur; $t = $script:IslTarget
        $animating = $false
        $geoApplied = $false
        if ([Math]::Abs($t.W - $c.W) -gt 0.4 -or [Math]::Abs($t.H - $c.H) -gt 0.4) {
            $animating = $true
            $c.W += ($t.W - $c.W) * 0.48
            $c.H += ($t.H - $c.H) * 0.48
            if ([Math]::Abs($t.W - $c.W) -lt 0.8) { $c.W = $t.W }
            if ([Math]::Abs($t.H - $c.H) -lt 0.8) { $c.H = $t.H }
            Apply-WdIslandGeometry
            $geoApplied = $true
            $redraw = $true
        }

        # 自适应计时器：动画 33ms；展开态 100ms；收起态 500ms（降 CPU / 省电）
        $want = 500
        if ($animating) { $want = 33 }
        elseif ($script:IslState -eq 'panel' -or $script:IslState -eq 'ai' -or $script:IslState -eq 'toast') { $want = 100 }
        if ($script:IslTimer -and $script:IslTimer.Interval -ne $want) {
            try { $script:IslTimer.Interval = $want } catch { }
        }

        # 只有画面内容确实变化才重绘（空转不重画，降低 CPU 与闪烁）
        if ($redraw -and -not $script:IslHiddenFs) {
            $sig = Get-WdIslandVisualSig
            if ($sig -ne $script:IslLastSig) {
                $script:IslLastSig = $sig
                if (-not $geoApplied) { $f.Invalidate() }
            }
        }
    } catch { Write-WdLog ("island tick: " + $_.Exception.Message) }
}

# ---------- lifecycle ----------
function Start-WdIsland {
    if ($script:IslForm -and -not $script:IslForm.IsDisposed) { return }
    $th = $script:WdTheme
    $f = New-Object System.Windows.Forms.Form
    $f.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
    $f.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
    $f.ShowInTaskbar = $false
    $f.TopMost = $true
    $f.Text = 'Windynamic'
    $f.BackColor = $th.BgBottom
    $f.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None
    $f.MinimizeBox = $false
    $f.MaximizeBox = $false
    if (-not (Enable-WdDoubleBuffered $f)) { Write-WdLog 'island: double buffer unavailable' }

    $tb = New-Object System.Windows.Forms.TextBox
    $tb.BorderStyle = [System.Windows.Forms.BorderStyle]::None
    $tb.BackColor = $th.Card
    $tb.ForeColor = $th.Text
    $tb.Font = New-WdUiFont 11.5
    $tb.MaxLength = 2000
    $tb.AutoSize = $false
    $tb.Visible = $false
    $tb.Add_KeyDown({
        param($s, $e)
        if ($e.KeyCode -eq [System.Windows.Forms.Keys]::Enter) {
            $e.SuppressKeyPress = $true
            try { Start-WdAiQuestion } catch { }
        }
    })
    $f.Controls.Add($tb)
    $script:IslAiBox = $tb

    $f.Add_Paint({
        param($s, $e)
        $ErrorActionPreference = 'Stop'
        try {
            $cw = $s.ClientSize.Width
            $ch = $s.ClientSize.Height
            if ($cw -le 0 -or $ch -le 0) { return }
            # 自绘双缓冲：先画进内存位图，再一次性贴到窗口（杜绝动画/重绘时半帧闪烁）
            if (-not $script:IslBuf -or $script:IslBufW -ne $cw -or $script:IslBufH -ne $ch) {
                if ($script:IslBufG) { try { $script:IslBufG.Dispose() } catch { } }
                if ($script:IslBuf) { try { $script:IslBuf.Dispose() } catch { } }
                $script:IslBuf = New-Object System.Drawing.Bitmap($cw, $ch, [System.Drawing.Imaging.PixelFormat]::Format32bppPArgb)
                $script:IslBufG = [System.Drawing.Graphics]::FromImage($script:IslBuf)
                $script:IslBufW = $cw
                $script:IslBufH = $ch
            }
            $g = $script:IslBufG
            $g.ResetTransform()
            $g.Clear($script:WdTheme.BgBottom)
            $g.ScaleTransform([single]$script:WdScale, [single]$script:WdScale)
            # 视觉块在固定窗口内的偏移（动画不 resize 窗口，只平移内容 + Region）
            $g.TranslateTransform([single]($script:IslOffX / $script:WdScale), [single]($script:IslOffY / $script:WdScale))
            Draw-WdIsland $g ([single]$script:IslCur.W) ([single]$script:IslCur.H)
            $e.Graphics.DrawImageUnscaled($script:IslBuf, 0, 0)
        } catch { Write-WdLog ("paint: " + $_.Exception.Message) }
    })
    $f.Add_MouseMove({
        param($s, $e)
        try {
            $hit = Get-WdHit ($e.X - [int]$script:IslOffX) ($e.Y - [int]$script:IslOffY)
            if ($hit -ne $script:IslHover) { $script:IslHover = $hit; $s.Invalidate() }
            # 鼠标移到半透明的胶囊上：立刻恢复不透明
            if ($script:IslLayered -and $script:IslDimTarget -lt 255) {
                $script:IslDimTarget = 255
                $script:IslDimDirty = $false
                try { [WdNative]::SetLayeredAlpha($s.Handle, [byte]255) } catch { }
            }
        } catch { }
    })
    $f.Add_MouseClick({
        param($s, $e)
        try {
            if ($e.Button -ne [System.Windows.Forms.MouseButtons]::Left) { return }
            Invoke-WdIslandClick ($e.X - [int]$script:IslOffX) ($e.Y - [int]$script:IslOffY)
        } catch { Write-WdLog ("click: " + $_.Exception.Message) }
    })

    $script:IslForm = $f
    $script:IslCur = @{ W = 306.0; H = 44.0 }
    $script:IslTarget = @{ W = 306.0; H = 44.0 }
    $script:IslState = 'compact'
    $script:IslHiddenFs = $false
    $script:IslGameMode = $false
    $script:IslDimTarget = 255
    $script:IslLayered = $false
    $script:IslDimDirty = $false
    $script:IslOffX = 0
    $script:IslOffY = 0
    $script:IslLastFsCheck = [DateTime]::MinValue
    $script:IslLastCoverCheck = [DateTime]::MinValue
$script:IslLastClipCheck = $null
$script:IslLastTopCheck = [DateTime]::MinValue
    $script:IslLastGeoKey = ''
    $script:IslLastSig = ''
    $script:IslLastRefresh = [DateTime]::MinValue
    $script:IslLastMediaSig = ''
    $script:IslTime = (Get-Date).ToString('HH:mm')
    Apply-WdIslandGeometry
    $f.Show()
    Set-WdFormCueBanner $tb '问我任何事…  Enter 发送'
    $f.Invalidate()

    # 不占 Alt+Tab：加 WS_EX_TOOLWINDOW（防闪烁靠 DoubleBuffered + 原生重绘锁）
    try {
        if ((Initialize-WdNative) -and ('WdNative' -as [type])) {
            $ex = [WdNative]::GetWindowLong($f.Handle, -20)
            $newEx = $ex -bor 0x80
            if ($newEx -ne $ex) { [void][WdNative]::SetWindowLong($f.Handle, -20, $newEx) }
        }
    } catch { }

    if (-not $script:IslTimer) {
        $script:IslTimer = New-Object System.Windows.Forms.Timer
        $script:IslTimer.Interval = 500
        $script:IslTimer.Add_Tick({ Update-WdIsland })
    }
    $script:IslTimer.Start()
}

function Stop-WdIsland {
    Stop-WdGlow -Immediate $true
    try { if ($script:IslTimer) { $script:IslTimer.Stop() } } catch { }    try { if ($script:IslForm -and -not $script:IslForm.IsDisposed) { $script:IslForm.Close(); $script:IslForm.Dispose() } } catch { }
    try { if ($script:IslSettingsTimer) { $script:IslSettingsTimer.Stop(); $script:IslSettingsTimer.Dispose() } } catch { }
    $script:IslSettingsTimer = $null
    $script:IslForm = $null
    $script:IslHiddenFs = $false
    $script:IslGameMode = $false
    $script:IslDimTarget = 255
    $script:IslLayered = $false
    $script:IslDimDirty = $false
    $script:IslLastGeoKey = ''
    $script:IslLastSig = ''
    $script:IslLastClipCheck = $null
    try { if ($script:IslBufG) { $script:IslBufG.Dispose() } } catch { }
    try { if ($script:IslBuf) { $script:IslBuf.Dispose() } } catch { }
    $script:IslBufG = $null; $script:IslBuf = $null; $script:IslBufW = 0; $script:IslBufH = 0
}

function Show-WdIslandPanel {
    if (-not $script:IslForm -or $script:IslForm.IsDisposed) { Start-WdIsland }
    if ($script:IslHiddenFs) { $script:IslHiddenFs = $false; try { $script:IslForm.Show() } catch { } }
    Set-WdIslandState 'panel'
}
