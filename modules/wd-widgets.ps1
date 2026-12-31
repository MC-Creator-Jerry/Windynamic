#requires -Version 5.1
# Windynamic desktop widget (dot-sourced): clock + system monitor + net speed, draggable, remembers position.

$script:WdgForm = $null
$script:WdgTimer = $null
$script:WdgSnap = $null
$script:WdgDrag = $false
$script:WdgDragOffset = $null
$script:WdgLastRefresh = [DateTime]::MinValue
$script:WdgLastClickAt = [DateTime]::MinValue
$script:WdgLastClickPt = $null
$script:WdgLastPin = [DateTime]::MinValue
$script:WdgGameHidden = $false

function Set-WdWidgetsGameHidden {
    # 全屏游戏时隐藏小组件（保留窗口，退出游戏后恢复显示）
    param([bool]$Hidden)
    $script:WdgGameHidden = $Hidden
    try {
        $f = $script:WdgForm
        if (-not $f -or $f.IsDisposed) { return }
        if ($Hidden) {
            if ($f.Visible) { $f.Hide() }
        } else {
            if ($script:WdCfg -and $script:WdCfg.widgets -and [bool]$script:WdCfg.widgets.enabled) {
                if (-not $f.Visible) { $f.Show(); Pin-WdWidgetToDesktop; $f.Invalidate() }
            }
        }
    } catch { }
}

function Pin-WdWidgetToDesktop {
    # 把小组件压到桌面层（z-order 最底）：普通窗口都在它上面，仅桌面可见
    try {
        $f = $script:WdgForm
        if (-not $f -or $f.IsDisposed) { return }
        if ((Initialize-WdNative) -and ('WdNative' -as [type])) { [void][WdNative]::PinToBottom($f.Handle) }
    } catch { }
}

function Get-WdWidgetsLogicalSize {
    return @{ W = 290.0; H = 200.0 }
}

function Get-WdWidgetsBounds {
    $s = $script:WdScale
    $sz = Get-WdWidgetsLogicalSize
    $w = [int][Math]::Round($sz.W * $s)
    $h = [int][Math]::Round($sz.H * $s)
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $x = 0; $y = 0
    if ($script:WdCfg.widgets.x -ge 0 -and $script:WdCfg.widgets.y -ge 0) {
        $x = [int]($script:WdCfg.widgets.x * $s)
        $y = [int]($script:WdCfg.widgets.y * $s)
    } else {
        $x = $wa.Right - $w - [int](24 * $s)
        $y = $wa.Top + [int](80 * $s)
    }
    # keep on screen
    if ($x -lt $wa.Left) { $x = $wa.Left }
    if ($y -lt $wa.Top) { $y = $wa.Top }
    if ($x + $w -gt $wa.Right) { $x = $wa.Right - $w }
    if ($y + $h -gt $wa.Bottom) { $y = $wa.Bottom - $h }
    return @{ X = $x; Y = $y; W = $w; H = $h }
}

function Draw-WdWidgets {
    param($G, [single]$W, [single]$H)
    $th = $script:WdTheme
    $snap = $script:WdgSnap
    $G.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $G.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit

    $path = New-WdRoundRectPath 0 0 $W $H 24
    $rect = New-Object System.Drawing.RectangleF(0, 0, $W, $H)
    $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $th.BgTop, $th.BgBottom, [System.Drawing.Drawing2D.LinearGradientMode]::Vertical)
    $G.FillPath($bg, $path); $bg.Dispose()
    $pen = New-Object System.Drawing.Pen($th.Border, 1)
    $G.DrawPath($pen, $path); $pen.Dispose()
    $path.Dispose()

    # 顶部左侧强调条 + 状态点
    $gp = New-WdRoundRectPath 22 0 44.0 3.0 1.5
    $gb = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(210, $th.Accent.R, $th.Accent.G, $th.Accent.B))
    $G.FillPath($gb, $gp); $gb.Dispose(); $gp.Dispose()
    $ring = New-Object System.Drawing.SolidBrush($th.AccentDim)
    $G.FillEllipse($ring, $W - 34, 18, 16, 16); $ring.Dispose()
    $dot = New-Object System.Drawing.SolidBrush($th.Accent)
    $G.FillEllipse($dot, $W - 29.5, 22.5, 7, 7); $dot.Dispose()

    $now = Get-Date
    $ftime = New-WdFont 38 'Bold'
    $bt = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G $now.ToString('HH:mm') $ftime $bt 22 12 190 46 'Near' 'Center'
    $bt.Dispose(); $ftime.Dispose()

    $fdate = New-WdFont 12
    $bs = New-Object System.Drawing.SolidBrush($th.Sub)
    $dateText = ('{0}月{1}日 周{2}' -f $now.Month, $now.Day, ('日一二三四五六'[[int]$now.DayOfWeek]))
    Draw-WdText $G $dateText $fdate $bs 24 58 190 20 'Near' 'Center'
    $bs.Dispose(); $fdate.Dispose()

    # 分隔线
    $ln = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(90, $th.Border.R, $th.Border.G, $th.Border.B), 1)
    $G.DrawLine($ln, 22, 84, $W - 22, 84)
    $ln.Dispose()

    if ($snap) {
        $fl = New-WdFont 11
        $fv = New-WdFont 11 'Bold'
        $rows = @(
            @{ Label = 'CPU';  Pct = [int]$snap.CpuPct;  A = $th.Accent;  B = $th.Accent2 },
            @{ Label = '内存'; Pct = [int]$snap.MemPct;  A = $th.Accent2; B = $th.Accent },
            @{ Label = '磁盘'; Pct = [int]$snap.DiskPct; A = $th.Good;    B = $th.Accent }
        )
        $y = 94.0
        foreach ($r in $rows) {
            $b1 = New-Object System.Drawing.SolidBrush($th.Sub)
            Draw-WdText $G $r.Label $fl $b1 22 $y 42 19 'Near' 'Center'
            $b1.Dispose()
            Draw-WdGradBar $G 64 ($y + 6.0) ($W - 64 - 58) 6.0 $r.Pct $r.A $r.B
            $b2 = New-Object System.Drawing.SolidBrush($th.Text)
            Draw-WdText $G ([string]$r.Pct + '%') $fv $b2 ($W - 56) $y 40 19 'Far' 'Center'
            $b2.Dispose()
            $y += 23.0
        }
        $fl.Dispose(); $fv.Dispose()

        # 底部：网速 + 电池徽标
        $ff = New-WdFont 10.5
        $bf = New-Object System.Drawing.SolidBrush($th.Sub)
        $battW = 0.0
        if ([int]$snap.BatteryPct -ge 0) { $battW = 82.0 }
        Draw-WdText $G (Format-WdNetLine $snap) $ff $bf 22 172 ($W - 44 - $battW) 18 'Near' 'Center'
        if ([int]$snap.BatteryPct -ge 0) {
            $btxt = ('电池 {0}%' -f [int]$snap.BatteryPct)
            if ($snap.BatteryCharging) { $btxt = ('充电 {0}%' -f [int]$snap.BatteryPct) }
            $bx = $W - 22.0 - $battW + 8.0
            Draw-WdCard $G $bx 169 ($battW - 8.0) 22.0 11.0 $th.Card $th.Border 110
            $bb = New-Object System.Drawing.SolidBrush($th.Text)
            Draw-WdText $G $btxt $ff $bb $bx 169 ($battW - 8.0) 22.0 'Center' 'Center'
            $bb.Dispose()
        }
        $bf.Dispose(); $ff.Dispose()
    }
}

function Update-WdWidgets {
    try {
        $f = $script:WdgForm
        if (-not $f -or $f.IsDisposed) { return }
        if ($script:WdgGameHidden) { return }
        $now = Get-Date
        if (($now - $script:WdgLastRefresh).TotalMilliseconds -ge 900) {
            $script:WdgLastRefresh = $now
            $script:WdgSnap = Get-WdSystemSnapshot
            $f.Invalidate()
        }
        if (($now - $script:WdgLastPin).TotalMilliseconds -ge 2000) {
            $script:WdgLastPin = $now
            Pin-WdWidgetToDesktop
            # 分辨率 / 任务栏 / 多屏变化或位置被拖出屏幕时，自动拉回可见区域
            try {
                $need = Get-WdWidgetsBounds
                $cur = $f.Bounds
                if ($cur.X -ne [int]$need.X -or $cur.Y -ne [int]$need.Y) {
                    $f.SetBounds([int]$need.X, [int]$need.Y, $cur.Width, $cur.Height)
                }
            } catch { }
        }
    } catch { Write-WdLog ("widget tick: " + $_.Exception.Message) }
}

function Start-WdWidgets {
    if ($script:WdgForm -and -not $script:WdgForm.IsDisposed) { return }
    $th = $script:WdTheme
    $s = $script:WdScale
    $f = New-Object System.Windows.Forms.Form
    $f.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
    $f.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
    $f.ShowInTaskbar = $false
    $f.TopMost = $false
    $f.Text = 'Windynamic Widgets'
    $f.BackColor = $th.BgBottom
    $f.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None
    $f.MinimizeBox = $false
    $f.MaximizeBox = $false
    if (-not (Enable-WdDoubleBuffered $f)) { Write-WdLog 'widgets: double buffer unavailable' }
    # 不设 Opacity：不透明普通窗口 + 原生圆角，无分层窗口重绘闪烁
    $f.Opacity = 1.0

    $f.Add_Paint({
        param($s2, $e)
        try {
            $g = $e.Graphics
            $g.ScaleTransform([single]$script:WdScale, [single]$script:WdScale)
            $w = $s2.ClientSize.Width / $script:WdScale
            $h = $s2.ClientSize.Height / $script:WdScale
            Draw-WdWidgets $g $w $h
        } catch { Write-WdLog ("widget paint: " + $_.Exception.Message) }
    })
    $f.Add_MouseDown({
        param($s2, $e)
        try {
            if ($e.Button -ne [System.Windows.Forms.MouseButtons]::Left) { return }
            $now = [DateTime]::Now
            $pt = New-Object System.Drawing.Point(($s2.Left + $e.X), ($s2.Top + $e.Y))
            $dbl = $false
            if ($script:WdgLastClickAt -ne [DateTime]::MinValue -and $script:WdgLastClickPt) {
                $dt = ($now - $script:WdgLastClickAt).TotalMilliseconds
                $dx = [Math]::Abs($pt.X - $script:WdgLastClickPt.X)
                $dy = [Math]::Abs($pt.Y - $script:WdgLastClickPt.Y)
                if ($dt -le [System.Windows.Forms.SystemInformation]::DoubleClickTime -and $dx -le 6 -and $dy -le 6) { $dbl = $true }
            }
            if ($dbl) {
                $script:WdgLastClickAt = [DateTime]::MinValue
                $script:WdgLastClickPt = $null
                Show-WdIslandPanel
                return
            }
            $bx = $s2.Left; $by = $s2.Top
            if ((Initialize-WdNative) -and ('WdNative' -as [type])) {
                $script:WdgDrag = $true
                [WdNative]::DragMove($s2.Handle)
                $script:WdgDrag = $false
            }
            $moved = ([Math]::Abs($s2.Left - $bx) -ge 3) -or ([Math]::Abs($s2.Top - $by) -ge 3)
            if ($moved) {
                $sc = $script:WdScale
                $script:WdCfg.widgets.x = [int][Math]::Round($s2.Left / $sc)
                $script:WdCfg.widgets.y = [int][Math]::Round($s2.Top / $sc)
                try { Save-WdConfig $script:WdCfg } catch { }
                $script:WdgLastClickAt = [DateTime]::MinValue
                $script:WdgLastClickPt = $null
            } else {
                $script:WdgLastClickAt = $now
                $script:WdgLastClickPt = $pt
            }
            Pin-WdWidgetToDesktop
        } catch { Write-WdLog ("widget mouse: " + $_.Exception.Message) }
    })

    $script:WdgForm = $f
    $b = Get-WdWidgetsBounds
    $f.SetBounds($b.X, $b.Y, $b.W, $b.H)
    $f.Show()
    $script:WdgGameHidden = [bool]$script:IslGameMode
    if ($script:WdgGameHidden) { try { $f.Hide() } catch { } }
    $script:WdgLastClickAt = [DateTime]::MinValue
    $script:WdgLastClickPt = $null

    # 不抢焦点、不占 Alt+Tab（拖动/双击不受影响）
    try {
        if ((Initialize-WdNative) -and ('WdNative' -as [type])) {
            $ex = [WdNative]::GetWindowLong($f.Handle, -20)
            $newEx = $ex -bor 0x80 -bor 0x08000000
            if ($newEx -ne $ex) { [void][WdNative]::SetWindowLong($f.Handle, -20, $newEx) }
            [WdNative]::SetRoundRegion($f.Handle, $b.W, $b.H, [int][Math]::Round(24 * $s))
            [void][WdNative]::PinToBottom($f.Handle)
        }
    } catch { }
    $script:WdgLastPin = Get-Date

    if (-not $script:WdgTimer) {
        $script:WdgTimer = New-Object System.Windows.Forms.Timer
        $script:WdgTimer.Interval = 1000
        $script:WdgTimer.Add_Tick({ Update-WdWidgets })
    }
    $script:WdgTimer.Start()
    $script:WdgLastRefresh = [DateTime]::MinValue
    Update-WdWidgets
}

function Stop-WdWidgets {
    try { if ($script:WdgTimer) { $script:WdgTimer.Stop() } } catch { }
    try { if ($script:WdgForm -and -not $script:WdgForm.IsDisposed) { $script:WdgForm.Close(); $script:WdgForm.Dispose() } } catch { }
    $script:WdgForm = $null
    $script:WdgGameHidden = $false
}

function Toggle-WdWidgets {
    if ($script:WdgForm -and -not $script:WdgForm.IsDisposed) { Stop-WdWidgets; return $false }
    Start-WdWidgets
    return $true
}

function Test-WdWidgetsVisible {
    return ($null -ne $script:WdgForm -and -not $script:WdgForm.IsDisposed)
}
