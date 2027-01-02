#requires -Version 5.1
# Windynamic AI 底部窗口（dot-sourced）：类千问的屏幕底部悬浮 AI 窗口。
# 快捷键 Win+Shift+W 唤起/收起；支持多轮对话、对话历史、可点击建议、滚轮滚动、Enter 发送 / Shift+Enter 换行。

$script:DockForm = $null
$script:DockTimer = $null
$script:DockInput = $null
$script:DockButtons = @()
$script:DockHover = ''
$script:DockView = 'chat'          # chat | history
$script:DockBuf = $null
$script:DockBufW = 0
$script:DockBufH = 0
$script:DockBufG = $null
$script:DockScroll = 0.0
$script:DockMaxScroll = 0.0
$script:DockAutoScroll = $true
$script:DockHistScroll = 0
$script:DockSig = ''
$script:DockClosing = $false
$script:DockSuggest = @('查一下我电脑现在的状态', '打开记事本', '你能帮我做什么？')
$script:DockW = 720.0
$script:DockH = 392.0

function Test-WdAiDockVisible {
    return ($null -ne $script:DockForm -and -not $script:DockForm.IsDisposed -and $script:DockForm.Visible)
}

function Get-WdDockBounds {
    $s = $script:WdScale
    $w = [int][Math]::Round($script:DockW * $s)
    $h = [int][Math]::Round($script:DockH * $s)
    $scr = [System.Windows.Forms.Screen]::FromPoint([System.Windows.Forms.Cursor]::Position)
    $wa = $scr.WorkingArea
    $x = $wa.Left + [int](($wa.Width - $w) / 2)
    $y = $wa.Bottom - $h - [int](14 * $s)
    if ($x -lt $wa.Left) { $x = $wa.Left }
    if ($y -lt $wa.Top) { $y = $wa.Top }
    return @{ X = $x; Y = $y; W = $w; H = $h }
}

function Update-WdDockChildren {
    $f = $script:DockForm
    $tb = $script:DockInput
    if (-not $f -or $f.IsDisposed -or -not $tb) { return }
    $s = $script:WdScale
    $tb.Visible = ($script:DockView -eq 'chat')
    # 输入框内嵌在圆角输入槽里：逻辑坐标 (36, H-94, 554, 34)
    $tb.SetBounds([int](36 * $s), [int](($script:DockH - 94) * $s), [int](554 * $s), [int](34 * $s))
    if ($tb.Visible) { $tb.BringToFront() }
}

function Set-WdDockView {
    param([string]$View)
    if ($View -ne 'chat' -and $View -ne 'history') { $View = 'chat' }
    $script:DockView = $View
    if ($View -eq 'history') { $script:DockHistScroll = 0 }
    if ($View -eq 'chat') { $script:DockAutoScroll = $true }
    Update-WdDockChildren
    if ($script:DockForm -and -not $script:DockForm.IsDisposed) { $script:DockForm.Invalidate() }
}

function Get-WdDockHit {
    param([int]$Px, [int]$Py)
    $x = $Px / $script:WdScale
    $y = $Py / $script:WdScale
    for ($i = $script:DockButtons.Count - 1; $i -ge 0; $i--) {
        $b = $script:DockButtons[$i]
        if ($x -ge $b.X -and $x -le ($b.X + $b.W) -and $y -ge $b.Y -and $y -le ($b.Y + $b.H)) { return [string]$b.Id }
    }
    return ''
}

function Draw-WdDockPill {
    param($G, [single]$X, [single]$Y, [single]$W, [single]$H, [string]$Label, [string]$Id, [bool]$Primary = $false)
    $th = $script:WdTheme
    $script:DockButtons += @{ Id = $Id; X = $X; Y = $Y; W = $W; H = $H }
    $hov = ($script:DockHover -eq $Id)
    $r = [single]($H / 2.0)
    $p = New-WdRoundRectPath $X $Y $W $H $r
    $bg = if ($hov -and $Primary) { $th.Accent2 } elseif ($hov) { $th.Accent } elseif ($Primary) { $th.Accent } else { $th.Btn }
    $b = New-Object System.Drawing.SolidBrush($bg)
    $G.FillPath($b, $p); $b.Dispose()
    if (-not $hov -and -not $Primary) {
        $pen = New-Object System.Drawing.Pen($th.Border, 1)
        $G.DrawPath($pen, $p); $pen.Dispose()
    }
    $p.Dispose()
    $fg = if ($hov -or $Primary) { $th.BgBottom } else { $th.Text }
    $font = New-WdFont 11
    $tb = New-Object System.Drawing.SolidBrush($fg)
    Draw-WdText $G $Label $font $tb $X $Y $W $H 'Center' 'Center'
    $tb.Dispose(); $font.Dispose()
}

function Draw-WdDockInputBar {
    param($G, [single]$W, [single]$H)
    $th = $script:WdTheme
    $x = 22.0; $y = $H - 98.0; $wellW = $W - 22.0 - 84.0 - 10.0 - 22.0; $wellH = 46.0
    # 输入槽
    $p = New-WdRoundRectPath $x $y $wellW $wellH 15
    $b = New-Object System.Drawing.SolidBrush($th.Card)
    $G.FillPath($b, $p); $b.Dispose()
    $pen = New-Object System.Drawing.Pen($th.Border, 1)
    $G.DrawPath($pen, $p); $pen.Dispose(); $p.Dispose()
    # 发送按钮
    $busy = [bool]$script:AiBusy
    $script:DockButtons += @{ Id = 'send'; X = ($W - 22.0 - 84.0); Y = $y; W = 84.0; H = $wellH }
    $hov = ($script:DockHover -eq 'send')
    $p2 = New-WdRoundRectPath ($W - 22.0 - 84.0) $y 84.0 $wellH 23.0
    $bg = if ($busy) { $th.Track } elseif ($hov) { $th.Accent2 } else { $th.Accent }
    $b2 = New-Object System.Drawing.SolidBrush($bg)
    $G.FillPath($b2, $p2); $b2.Dispose(); $p2.Dispose()
    $fg = if ($busy) { $th.Sub } elseif ($hov) { $th.Text } else { $th.BgBottom }
    $fbtn = New-WdFont 12 'Bold'
    $tbb = New-Object System.Drawing.SolidBrush($fg)
    Draw-WdText $G $(if ($busy) { '思考中' } else { '发送  ⏎' }) $fbtn $tbb ($W - 22.0 - 84.0) $y 84.0 $wellH 'Center' 'Center'
    $tbb.Dispose(); $fbtn.Dispose()
    # 底部品牌标志
    Draw-WdBrandLockup $G ([single]($W / 2.0)) ([single]($H - 21.0)) 19 'Center' 0.85
}

function Draw-WdDockWelcome {
    param($G, [single]$W, [single]$ContentY, [single]$ContentH)
    $th = $script:WdTheme
    $cy = $ContentY + 20.0
    $ft = New-WdFont 21 'Bold'
    $bt = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G '有什么可以帮你？' $ft $bt 22 $cy ($W - 44) 34 'Center' 'Center'
    $bt.Dispose(); $ft.Dispose()
    $fs = New-WdFont 11.5
    $bs = New-Object System.Drawing.SolidBrush($th.Sub)
    Draw-WdText $G '写作 · 改代码 · 查资料 · 做计划 · 也能直接帮你操作电脑' $fs $bs 22 ($cy + 38) ($W - 44) 22 'Center' 'Center'
    $bs.Dispose(); $fs.Dispose()

    # 建议胶囊
    $fy = $cy + 78.0
    $gap = 10.0
    $h = 32.0
    $widths = @()
    $total = 0.0
    $fc = New-WdFont 11.5
    foreach ($sug in $script:DockSuggest) {
        $tw = Get-WdTextWidth $sug 11.5 'Regular'
        if ($tw -lt 10) { $tw = ($sug.Length * 12.5) }
        $cw = [Math]::Min(280.0, [Math]::Max(84.0, $tw + 30.0))
        $widths += $cw
        $total += $cw
    }
    $total += $gap * ($script:DockSuggest.Count - 1)
    $x = ($W - $total) / 2.0
    for ($i = 0; $i -lt $script:DockSuggest.Count; $i++) {
        $id = ('sug:' + $i)
        $cw = [double]$widths[$i]
        $script:DockButtons += @{ Id = $id; X = $x; Y = $fy; W = $cw; H = $h }
        $hov = ($script:DockHover -eq $id)
        $p = New-WdRoundRectPath $x $fy $cw $h 16.0
        $b = New-Object System.Drawing.SolidBrush($(if ($hov) { $th.Accent } else { $th.Btn }))
        $G.FillPath($b, $p); $b.Dispose()
        if (-not $hov) {
            $pen = New-Object System.Drawing.Pen($th.Border, 1)
            $G.DrawPath($pen, $p); $pen.Dispose()
        }
        $p.Dispose()
        $tc = New-Object System.Drawing.SolidBrush($(if ($hov) { $th.BgBottom } else { $th.Text }))
        Draw-WdText $G ([string]$script:DockSuggest[$i]) $fc $tc $x $fy $cw $h 'Center' 'Center'
        $tc.Dispose()
        $x += $cw + $gap
    }
    $fc.Dispose()

    $fh = New-WdFont 10.5
    $bh = New-Object System.Drawing.SolidBrush($th.Sub)
    Draw-WdText $G 'Shift+Win+W 随时唤起 ｜ Enter 发送 · Shift+Enter 换行 ｜ 滚轮滚动回答' $fh $bh 22 ($ContentY + $ContentH - 26) ($W - 44) 20 'Center' 'Center'
    $bh.Dispose(); $fh.Dispose()
}

function Draw-WdDockChat {
    param($G, [single]$W, [single]$H)
    $th = $script:WdTheme
    $x0 = 22.0
    $contentY = 58.0
    $contentH = $H - 58.0 - 116.0
    $contentW = $W - 44.0
    $tr = Get-WdAiTranscript

    if ($tr.Count -eq 0 -and -not $script:AiBusy) {
        Draw-WdDockWelcome $G $W $contentY $contentH
        return
    }

    $fq = New-WdFont 12.5
    $fa = New-WdFont 12.5
    $flabel = New-WdFont 10.5 'Bold'
    $blocks = @()
    foreach ($m in $tr) {
        if ([string]$m.role -eq 'user') {
            $txt = [string]$m.content
            $maxW = [Math]::Min(500.0, $contentW * 0.80)
            $innerW = $maxW - 30.0
            $thgt = Get-WdWrappedTextHeight $G $txt $fq $innerW
            if ($thgt -lt 18) { $thgt = 18 }
            $oneLine = 0.0
            $txtOne = $txt -replace '\r?\n', ' '
            try { $oneLine = $G.MeasureString($txtOne, $fq).Width } catch { $oneLine = 0 }
            $bw = [Math]::Min($maxW, [Math]::Max(64.0, $oneLine + 32.0))
            $bh = $thgt + 20.0
            $blocks += @{ kind = 'user'; text = $txt; x = ($x0 + $contentW - $bw); y = 0.0; w = $bw; h = $bh; innerW = ($bw - 30.0) }
        } else {
            $txt = [string]$m.content
            $thgt = Get-WdWrappedTextHeight $G $txt $fa ($contentW - 4.0)
            if ($thgt -lt 18) { $thgt = 18 }
            $blocks += @{ kind = 'assistant'; text = $txt; x = $x0; y = 0.0; w = $contentW; h = ($thgt + 26.0); innerW = ($contentW - 4.0) }
        }
    }
    if ($script:AiBusy) {
        $st = Get-WdAiStatusText
        $txt = '● ' + $st
        $thgt = Get-WdWrappedTextHeight $G $txt $fa ($contentW - 4.0)
        if ($thgt -lt 18) { $thgt = 18 }
        $blocks += @{ kind = 'thinking'; text = $txt; x = $x0; y = 0.0; w = $contentW; h = ($thgt + 26.0); innerW = ($contentW - 4.0) }
    }
    $total = 0.0
    for ($i = 0; $i -lt $blocks.Count; $i++) {
        $blocks[$i].y = $total
        $total += $blocks[$i].h + 6.0
    }
    $total += 4.0
    $script:DockMaxScroll = [Math]::Max(0.0, $total - $contentH)
    if ($script:DockAutoScroll) { $script:DockScroll = [double]$script:DockMaxScroll }
    if ($script:DockScroll -lt 0) { $script:DockScroll = 0.0 }
    if ($script:DockScroll -gt $script:DockMaxScroll) { $script:DockScroll = [double]$script:DockMaxScroll }

    $clipX = $x0 - 4.0
    $clipW = $contentW + 8.0
    $clip = New-Object System.Drawing.RectangleF($clipX, $contentY, $clipW, $contentH)
    $G.SetClip($clip)
    foreach ($b in $blocks) {
        $y = $contentY + $b.y - $script:DockScroll
        if (($y + $b.h) -lt ($contentY - 8) -or $y -gt ($contentY + $contentH + 8)) { continue }
        if ($b.kind -eq 'user') {
            $p = New-WdRoundRectPath $b.x $y $b.w $b.h 14.0
            $fill = [System.Drawing.Color]::FromArgb(46, $th.Accent.R, $th.Accent.G, $th.Accent.B)
            $bb = New-Object System.Drawing.SolidBrush($fill)
            $G.FillPath($bb, $p); $bb.Dispose()
            $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(120, $th.Accent.R, $th.Accent.G, $th.Accent.B), 1)
            $G.DrawPath($pen, $p); $pen.Dispose(); $p.Dispose()
            $tb = New-Object System.Drawing.SolidBrush($th.Text)
            Draw-WdText $G ([string]$b.text) $fq $tb ($b.x + 15) ($y + 9) $b.innerW ($b.h - 16) 'Near' 'Near' $true
            $tb.Dispose()
        } else {
            $lab = 'Windynamic AI'
            $col = $th.Accent
            if ($b.kind -eq 'thinking') { $lab = 'Windynamic AI · 进行中'; $col = $th.Accent }
            $lb = New-Object System.Drawing.SolidBrush($col)
            Draw-WdText $G $lab $flabel $lb ($b.x + 2) $y $b.w 18 'Near' 'Center'
            $lb.Dispose()
            $tb = New-Object System.Drawing.SolidBrush($(if ($b.kind -eq 'thinking') { $th.Sub } else { $th.Text }))
            Draw-WdText $G ([string]$b.text) $fa $tb ($b.x + 2) ($y + 20) $b.innerW ($b.h - 20) 'Near' 'Near' $true
            $tb.Dispose()
        }
    }
    $G.ResetClip()
    $fq.Dispose(); $fa.Dispose(); $flabel.Dispose()

    # 滚动条
    if ($script:DockMaxScroll -gt 1.0) {
        $trackH = $contentH - 12.0
        $ty = $contentY + 6.0
        $tp = New-WdRoundRectPath ($W - 12.0) $ty 3.0 $trackH 1.5
        $tbk = New-Object System.Drawing.SolidBrush($th.Track)
        $G.FillPath($tbk, $tp); $tbk.Dispose(); $tp.Dispose()
        $thumbH = [Math]::Max(24.0, $trackH * $contentH / ($total + 0.01))
        $thumbY = $ty + ($trackH - $thumbH) * ($script:DockScroll / $script:DockMaxScroll)
        $tp2 = New-WdRoundRectPath ($W - 12.0) $thumbY 3.0 $thumbH 1.5
        $tth = New-Object System.Drawing.SolidBrush($th.AccentDim)
        $G.FillPath($tth, $tp2); $tth.Dispose(); $tp2.Dispose()
    }
}

function Draw-WdDockHistory {
    param($G, [single]$W, [single]$H)
    $th = $script:WdTheme
    $sessions = Get-WdAiSessions
    $n = $sessions.Count
    $x0 = 22.0
    $fw = New-WdFont 12 'Bold'
    $bsub = New-Object System.Drawing.SolidBrush($th.Sub)
    $fa = New-Object System.Drawing.SolidBrush($th.Accent)
    Draw-WdText $G '对话历史' $fw $fa $x0 56 120 24 'Near' 'Center'
    $fw.Dispose(); $fa.Dispose()
    $fmeta = New-WdFont 10.5
    Draw-WdText $G ('共 ' + $n + ' 条 · 点击载入，删除不可恢复') $fmeta $bsub $x0 56 ($W - 44) 24 'Far' 'Center'
    $fmeta.Dispose()

    $listY = 86.0
    $listBottom = $H - 74.0
    $rowH = 46.0; $gap = 5.0
    $visible = [int][Math]::Floor(($listBottom - $listY + $gap) / ($rowH + $gap))
    if ($visible -lt 1) { $visible = 1 }
    if ($script:DockHistScroll -gt [Math]::Max(0, $n - $visible)) { $script:DockHistScroll = [Math]::Max(0, $n - $visible) }
    if ($script:DockHistScroll -lt 0) { $script:DockHistScroll = 0 }

    if ($n -eq 0) {
        $ft = New-WdFont 13
        $bts = New-Object System.Drawing.SolidBrush($th.Sub)
        Draw-WdText $G '还没有历史记录' $ft $bts $x0 $listY ($W - 44) 60 'Center' 'Center'
        $bts.Dispose(); $ft.Dispose()
    } else {
        $ft = New-WdFont 12.5 'Bold'
        $fm = New-WdFont 10.5
        $fbtn = New-WdFont 10.5
        for ($r = 0; $r -lt $visible; $r++) {
            $idx = $script:DockHistScroll + $r
            if ($idx -ge $n) { break }
            $s = $sessions[$idx]
            $y = $listY + $r * ($rowH + $gap)
            $rowId = ('hrow:' + $idx)
            $delId = ('hdel:' + $idx)
            $hovRow = ($script:DockHover -eq $rowId)
            $p = New-WdRoundRectPath $x0 $y ($W - 44.0) $rowH 13.0
            $bgc = if ($hovRow) { $th.BtnHover } else { [System.Drawing.Color]::FromArgb(255, 20, 27, 44) }
            $bb = New-Object System.Drawing.SolidBrush($bgc)
            $G.FillPath($bb, $p); $bb.Dispose()
            $pen = New-Object System.Drawing.Pen($th.Border, 1)
            $G.DrawPath($pen, $p); $pen.Dispose(); $p.Dispose()
            # 当前会话左侧强调条
            if ([string]$s.id -eq [string]$script:AiSessionId) {
                $bp = New-WdRoundRectPath $x0 $y 4.0 $rowH 2.0
                $bab = New-Object System.Drawing.SolidBrush($th.Accent)
                $G.FillPath($bab, $bp); $bab.Dispose(); $bp.Dispose()
            }
            $btxt = New-Object System.Drawing.SolidBrush($th.Text)
            $title = [string]$s.title
            if (-not $title) { $title = '新对话' }
            Draw-WdText $G $title $ft $btxt ($x0 + 18) ($y + 5) ($W - 44 - 18 - 64) 20 'Near' 'Center'
            $btxt.Dispose()
            $meta = (Format-WdAiTimeText ([string]$s.updated)) + ' · ' + (Get-WdAiSessionMessageCount $s) + ' 轮对话'
            $bm = New-Object System.Drawing.SolidBrush($th.Sub)
            Draw-WdText $G $meta $fm $bm ($x0 + 18) ($y + 24) ($W - 44 - 18 - 64) 16 'Near' 'Center'
            $bm.Dispose()
            # 删除按钮
            $dx = $W - 22.0 - 12.0 - 48.0
            $dy = $y + ($rowH - 26.0) / 2.0
            $script:DockButtons += @{ Id = $delId; X = $dx; Y = $dy; W = 48.0; H = 26.0 }
            $dh = ($script:DockHover -eq $delId)
            $dp = New-WdRoundRectPath $dx $dy 48.0 26.0 13.0
            $db = New-Object System.Drawing.SolidBrush($(if ($dh) { $th.Danger } else { $th.Btn }))
            $G.FillPath($db, $dp); $db.Dispose(); $dp.Dispose()
            $dc = New-Object System.Drawing.SolidBrush($(if ($dh) { $th.BgBottom } else { $th.Sub }))
            Draw-WdText $G '删除' $fbtn $dc $dx $dy 48.0 26.0 'Center' 'Center'
            $dc.Dispose()
            # 整行可点击区域（在删除之后加入列表，点击命中测试优先最后一个，所以把行注册到删除后面）
            $script:DockButtons += @{ Id = $rowId; X = $x0; Y = $y; W = ($W - 44.0); H = $rowH }
            # 修正命中顺序：希望删除优先 → 交换最后两项
            $cnt = $script:DockButtons.Count
            if ($cnt -ge 2) {
                $tmp = $script:DockButtons[$cnt - 2]
                $script:DockButtons[$cnt - 2] = $script:DockButtons[$cnt - 1]
                $script:DockButtons[$cnt - 1] = $tmp
            }
        }
        $ft.Dispose(); $fm.Dispose(); $fbtn.Dispose()
    }

    # 底部操作
    $by = $H - 62.0
    if ($n -gt 0) {
        $script:DockButtons += @{ Id = 'histclear'; X = $x0; Y = $by; W = 92.0; H = 30.0 }
        $hov = ($script:DockHover -eq 'histclear')
        $p = New-WdRoundRectPath $x0 $by 92.0 30.0 15.0
        $b = New-Object System.Drawing.SolidBrush($(if ($hov) { $th.Danger } else { $th.Btn }))
        $G.FillPath($b, $p); $b.Dispose(); $p.Dispose()
        $fc = New-WdFont 11
        $tb = New-Object System.Drawing.SolidBrush($(if ($hov) { $th.BgBottom } else { $th.Text }))
        Draw-WdText $G '清空全部' $fc $tb $x0 $by 92.0 30.0 'Center' 'Center'
        $tb.Dispose(); $fc.Dispose()
    }
    Draw-WdDockPill $G ($W - 22.0 - 96.0) $by 96.0 30.0 '返回对话' 'histback' $true
}

function Draw-WdAiDock {
    param($G, [single]$W, [single]$H)
    $th = $script:WdTheme
    $G.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $G.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit
    $script:DockButtons = @()

    $rad = 24.0
    $path = New-WdRoundRectPath 0 0 $W $H $rad
    $rect = New-Object System.Drawing.RectangleF(0, 0, $W, $H)
    $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $th.BgTop, $th.BgBottom, [System.Drawing.Drawing2D.LinearGradientMode]::Vertical)
    $G.FillPath($bg, $path); $bg.Dispose()
    $pen = New-Object System.Drawing.Pen($th.Border, 1)
    $G.DrawPath($pen, $path); $pen.Dispose()
    $path.Dispose()

    # 顶部中央强调线
    $gx = ($W - 150.0) / 2.0
    $gp = New-WdRoundRectPath $gx 0 150.0 3.5 2.0
    $gb = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(210, $th.Accent.R, $th.Accent.G, $th.Accent.B))
    $G.FillPath($gb, $gp); $gb.Dispose(); $gp.Dispose()

    # ---- 头部 ----
    $ring = New-Object System.Drawing.SolidBrush($th.AccentDim)
    $G.FillEllipse($ring, 26, 15, 20, 20); $ring.Dispose()
    $dot = New-Object System.Drawing.SolidBrush($th.Accent)
    $G.FillEllipse($dot, 31.5, 20.5, 9, 9); $dot.Dispose()

    $ft = New-WdFont 14 'Bold'
    $bt = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G 'Windynamic AI' $ft $bt 54 10 170 30 'Near' 'Center'
    $bt.Dispose(); $ft.Dispose()

    # 右侧按钮：历史 / 新对话 / 复制 / 收起
    $bx = $W - 22.0
    $wClose = 48.0; $wCopy = 48.0; $wNew = 62.0; $wHist = 54.0; $gapB = 6.0; $bh = 28.0; $byB = 13.0
    $xClose = $bx - $wClose
    $xCopy = $xClose - $gapB - $wCopy
    $xNew = $xCopy - $gapB - $wNew
    $xHist = $xNew - $gapB - $wHist
    $histLabel = $(if ($script:DockView -eq 'history') { '对话' } else { '历史' })
    Draw-WdDockPill $G $xHist $byB $wHist $bh $histLabel 'history' ($script:DockView -eq 'history')
    Draw-WdDockPill $G $xNew $byB $wNew $bh '新对话' 'newchat'
    Draw-WdDockPill $G $xCopy $byB $wCopy $bh '复制' 'copy'
    Draw-WdDockPill $G $xClose $byB $wClose $bh '收起' 'close'

    # 状态胶囊（在按钮组左侧右对齐）
    $status = Get-WdAiStatusText
    $fs = New-WdFont 10.5
    $tw = Get-WdTextWidth $status 10.5 'Regular'
    if ($tw -lt 10) { $tw = $status.Length * 11.0 }
    $pillW = [Math]::Min(210.0, [Math]::Max(64.0, $tw + 22.0))
    $pillX = $xHist - 10.0 - $pillW
    if ($pillX -lt 232.0) { $pillX = 232.0 }
    $pp = New-WdRoundRectPath $pillX 18.0 $pillW 22.0 11.0
    $pbg = if ($script:AiBusy) { [System.Drawing.Color]::FromArgb(60, $th.Accent.R, $th.Accent.G, $th.Accent.B) } else { $th.Card }
    $pb = New-Object System.Drawing.SolidBrush($pbg)
    $G.FillPath($pb, $pp); $pb.Dispose(); $pp.Dispose()
    $pc = if ($script:AiBusy) { $th.Accent } else { $th.Sub }
    $pt = New-Object System.Drawing.SolidBrush($pc)
    Draw-WdText $G $status $fs $pt $pillX 18.0 $pillW 22.0 'Center' 'Center'
    $pt.Dispose(); $fs.Dispose()

    # 分隔线
    $ln = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(120, $th.Border.R, $th.Border.G, $th.Border.B), 1)
    $G.DrawLine($ln, 22, 52, $W - 22, 52)
    $ln.Dispose()

    if ($script:DockView -eq 'history') {
        Draw-WdDockHistory $G $W $H
    } else {
        Draw-WdDockChat $G $W $H
        Draw-WdDockInputBar $G $W $H
    }
}

# ---------- actions ----------
function Send-WdDockInput {
    if (-not $script:DockInput) { return }
    $t = [string]$script:DockInput.Text
    if (-not $t.Trim()) { return }
    $script:DockInput.Text = ''
    $script:DockView = 'chat'
    $script:DockAutoScroll = $true
    Update-WdDockChildren
    [void](Send-WdAiPrompt $t)
    if ($script:DockInput -and $script:DockInput.Visible) { try { $script:DockInput.Focus() } catch { } }
}

function Invoke-WdDockClick {
    param([int]$X, [int]$Y)
    $hit = Get-WdDockHit $X $Y
    if (-not $hit) { return }
    if ($hit -eq 'close') { Hide-WdAiDock; return }
    if ($hit -eq 'history') {
        if ($script:DockView -eq 'history') { Set-WdDockView 'chat' } else { Set-WdDockView 'history' }
        return
    }
    if ($hit -eq 'newchat') {
        Reset-WdAiChat
        Set-WdDockView 'chat'
        if ($script:DockInput) { try { $script:DockInput.Focus() } catch { } }
        return
    }
    if ($hit -eq 'copy') { Copy-WdAiAnswer; return }
    if ($hit -eq 'send') { Send-WdDockInput; return }
    if ($hit -eq 'histback') { Set-WdDockView 'chat'; return }
    if ($hit -eq 'histclear') {
        Clear-WdAiSessions
        $script:DockHistScroll = 0
        if ($script:DockForm -and -not $script:DockForm.IsDisposed) { $script:DockForm.Invalidate() }
        return
    }
    if ($hit -like 'sug:*') {
        $idx = 0
        try { $idx = [int]$hit.Substring(4) } catch { return }
        if ($idx -ge 0 -and $idx -lt $script:DockSuggest.Count) {
            $script:DockAutoScroll = $true
            [void](Send-WdAiPrompt ([string]$script:DockSuggest[$idx]))
        }
        return
    }
    if ($hit -like 'hrow:*') {
        $idx = -1
        try { $idx = [int]$hit.Substring(5) } catch { }
        $sessions = Get-WdAiSessions
        if ($idx -ge 0 -and $idx -lt $sessions.Count) {
            $id = [string]$sessions[$idx].id
            if (Open-WdAiSession $id) {
                Set-WdDockView 'chat'
                $script:DockAutoScroll = $true
                if ($script:DockForm -and -not $script:DockForm.IsDisposed) { $script:DockForm.Invalidate() }
            } else {
                $script:AiFlash.Text = 'AI 正在思考，稍候再切换对话'
                $script:AiFlash.Until = (Get-Date).AddMilliseconds(1800)
                if ($script:DockForm -and -not $script:DockForm.IsDisposed) { $script:DockForm.Invalidate() }
            }
        }
        return
    }
    if ($hit -like 'hdel:*') {
        $idx = -1
        try { $idx = [int]$hit.Substring(5) } catch { }
        $sessions = Get-WdAiSessions
        if ($idx -ge 0 -and $idx -lt $sessions.Count) {
            $id = [string]$sessions[$idx].id
            $wasCurrent = ($id -eq [string]$script:AiSessionId)
            Remove-WdAiSession $id
            if ($wasCurrent) {
                # 当前会话被删除：清空当前聊天上下文
                if (-not $script:AiBusy) { Reset-WdAiChat }
            }
            if ($script:DockForm -and -not $script:DockForm.IsDisposed) { $script:DockForm.Invalidate() }
        }
        return
    }
}

function Get-WdDockVisualSig {
    $trCount = 0
    try { $trCount = $script:AiHistory.Count } catch { }
    $sessSig = ''
    if ($script:DockView -eq 'history') {
        try {
            $ss = Get-WdAiSessions
            $ids = @()
            foreach ($s in $ss) { $ids += ([string]$s.id + ':' + [string]$s.title + ':' + [string]$s.updated) }
            $sessSig = ($ids -join '|') + '#' + $script:DockHistScroll + '#' + [string]$script:AiSessionId
        } catch { }
    }
    return ('{0}|{1}|{2}|{3}|{4}|{5}|{6}|{7}|{8}|{9}' -f $script:DockView, [int]$script:AiBusy, $script:AiQuestion, $script:AiAnswer, $script:AiActivity, $trCount, [int]($script:DockScroll * 2), [int]($script:DockMaxScroll * 2), $script:DockHover, $sessSig)
}

function Update-WdAiDock {
    try {
        if (-not (Test-WdAiDockVisible)) { return }
        [void](Update-WdAiWork)
        # 定时器节奏：思考中 120ms，其余 350ms
        if ($script:DockTimer) {
            $want = $(if ($script:AiBusy) { 120 } else { 350 })
            if ($script:DockTimer.Interval -ne $want) { $script:DockTimer.Interval = $want }
        }
        $sig = Get-WdDockVisualSig
        if ($sig -ne $script:DockSig) {
            $script:DockSig = $sig
            $script:DockForm.Invalidate()
        }
    } catch { Write-WdLog ("ai dock tick: " + $_.Exception.Message) }
}

function Update-WdDockGeometry {
    $f = $script:DockForm
    if (-not $f -or $f.IsDisposed) { return }
    $b = Get-WdDockBounds
    $f.SetBounds($b.X, $b.Y, $b.W, $b.H)
    try {
        if ((Initialize-WdNative) -and ('WdNative' -as [type])) {
            [WdNative]::SetRoundRegion($f.Handle, $b.W, $b.H, [int][Math]::Round(24 * $script:WdScale))
        }
    } catch { }
    Update-WdDockChildren
}

function Start-WdAiDock {
    if ($script:DockForm -and -not $script:DockForm.IsDisposed) { return }
    $th = $script:WdTheme
    $s = $script:WdScale
    $f = New-Object System.Windows.Forms.Form
    $f.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
    $f.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
    $f.ShowInTaskbar = $false
    $f.TopMost = $true
    $f.Text = 'Windynamic AI'
    $f.BackColor = $th.BgBottom
    $f.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None
    $f.MinimizeBox = $false
    $f.MaximizeBox = $false
    $f.KeyPreview = $true
    if (-not (Enable-WdDoubleBuffered $f)) { Write-WdLog 'ai dock: double buffer unavailable' }

    $tb = New-Object System.Windows.Forms.TextBox
    $tb.BorderStyle = [System.Windows.Forms.BorderStyle]::None
    $tb.BackColor = $th.Card
    $tb.ForeColor = $th.Text
    $tb.Font = New-WdFont 12
    $tb.Multiline = $true
    $tb.AcceptsReturn = $true
    $tb.WordWrap = $true
    $tb.ScrollBars = [System.Windows.Forms.ScrollBars]::None
    $tb.MaxLength = 4000
    $tb.AutoSize = $false
    $tb.Visible = $false
    $tb.Add_KeyDown({
        param($s2, $e)
        try {
            if ($e.KeyCode -eq [System.Windows.Forms.Keys]::Enter -and -not $e.Shift) {
                $e.SuppressKeyPress = $true
                Send-WdDockInput
            } elseif ($e.KeyCode -eq [System.Windows.Forms.Keys]::Escape) {
                $e.SuppressKeyPress = $true
                Hide-WdAiDock
            }
        } catch { }
    })
    $f.Controls.Add($tb)
    $script:DockInput = $tb

    $f.Add_HandleCreated({
        param($s2, $e)
        try {
            if ((Initialize-WdNative) -and ('WdNative' -as [type])) {
                $ex = [WdNative]::GetWindowLong($s2.Handle, -20)
                $newEx = $ex -bor 0x80
                if ($newEx -ne $ex) { [void][WdNative]::SetWindowLong($s2.Handle, -20, $newEx) }
            }
            Set-WdFormCueBanner $script:DockInput '问我任何事…  Enter 发送，Shift+Enter 换行'
        } catch { }
    })

    $f.Add_Paint({
        param($s2, $e)
        $ErrorActionPreference = 'Stop'
        try {
            $cw = $s2.ClientSize.Width
            $ch = $s2.ClientSize.Height
            if ($cw -le 0 -or $ch -le 0) { return }
            if (-not $script:DockBuf -or $script:DockBufW -ne $cw -or $script:DockBufH -ne $ch) {
                if ($script:DockBufG) { try { $script:DockBufG.Dispose() } catch { } }
                if ($script:DockBuf) { try { $script:DockBuf.Dispose() } catch { } }
                $script:DockBuf = New-Object System.Drawing.Bitmap($cw, $ch, [System.Drawing.Imaging.PixelFormat]::Format32bppPArgb)
                $script:DockBufG = [System.Drawing.Graphics]::FromImage($script:DockBuf)
                $script:DockBufW = $cw
                $script:DockBufH = $ch
            }
            $g = $script:DockBufG
            $g.ResetTransform()
            $g.Clear($script:WdTheme.BgBottom)
            $g.ScaleTransform([single]$script:WdScale, [single]$script:WdScale)
            Draw-WdAiDock $g ($cw / $script:WdScale) ($ch / $script:WdScale)
            $e.Graphics.DrawImageUnscaled($script:DockBuf, 0, 0)
        } catch { Write-WdLog ("ai dock paint: " + $_.Exception.Message) }
    })
    $f.Add_MouseMove({
        param($s2, $e)
        try {
            $hit = Get-WdDockHit $e.X $e.Y
            $want = $(if ($hit) { [System.Windows.Forms.Cursors]::Hand } else { [System.Windows.Forms.Cursors]::Default })
            if ($s2.Cursor -ne $want) { $s2.Cursor = $want }
            if ($hit -ne $script:DockHover) { $script:DockHover = $hit; $s2.Invalidate() }
        } catch { }
    })
    $f.Add_MouseLeave({
        param($s2, $e)
        try { if ($script:DockHover -ne '') { $script:DockHover = ''; $s2.Invalidate() } } catch { }
    })
    $f.Add_MouseClick({
        param($s2, $e)
        try {
            if ($e.Button -ne [System.Windows.Forms.MouseButtons]::Left) { return }
            Invoke-WdDockClick $e.X $e.Y
        } catch { Write-WdLog ("ai dock click: " + $_.Exception.Message) }
    })
    $f.Add_MouseWheel({
        param($s2, $e)
        try {
            $steps = $e.Delta / 120.0
            if ($script:DockView -eq 'history') {
                $script:DockHistScroll -= [int]$steps
                if ($script:DockHistScroll -lt 0) { $script:DockHistScroll = 0 }
                $s2.Invalidate()
            } else {
                $script:DockScroll -= $steps * 56.0
                if ($script:DockScroll -lt 0) { $script:DockScroll = 0.0 }
                if ($script:DockScroll -gt $script:DockMaxScroll) { $script:DockScroll = [double]$script:DockMaxScroll }
                $script:DockAutoScroll = ($script:DockScroll -ge ($script:DockMaxScroll - 1.0))
                $s2.Invalidate()
            }
        } catch { }
    })
    $f.Add_KeyDown({
        param($s2, $e)
        try {
            if ($e.KeyCode -eq [System.Windows.Forms.Keys]::Escape) { $e.SuppressKeyPress = $true; Hide-WdAiDock }
        } catch { }
    })
    $f.Add_Deactivate({
        param($s2, $e)
        try {
            if ($script:DockClosing) { return }
            if ($script:AiBusy) { return }
            $hasText = ($script:DockInput -and ([string]$script:DockInput.Text).Trim() -ne '')
            if (-not $hasText) { Hide-WdAiDock }
        } catch { }
    })
    $f.Add_FormClosing({
        param($s2, $e)
        try {
            if (-not $script:DockClosing) { $e.Cancel = $true; Hide-WdAiDock }
        } catch { }
    })

    $script:DockForm = $f
    $script:DockClosing = $false
    Update-WdDockGeometry
    if (-not $script:DockTimer) {
        $script:DockTimer = New-Object System.Windows.Forms.Timer
        $script:DockTimer.Interval = 120
        $script:DockTimer.Add_Tick({ Update-WdAiDock })
    }
    Write-WdLog 'ai dock created'
}

function Show-WdAiDock {
    param([string]$View = 'chat')
    if ((Get-Command Test-WdAiEnabled -ErrorAction SilentlyContinue) -and -not (Test-WdAiEnabled)) {
        try { if (Get-Command Show-WdToast -ErrorAction SilentlyContinue) { Show-WdToast 'AI 助手已禁用：设置 → AI 助手 → 启用' 3200 } } catch { }
        return
    }
    if ($script:IslHiddenFs) { $script:IslHiddenFs = $false }
    if (-not $script:DockForm -or $script:DockForm.IsDisposed) { Start-WdAiDock }
    if (-not $script:DockForm -or $script:DockForm.IsDisposed) { return }
    $script:DockView = $(if ($View -eq 'history') { 'history' } else { 'chat' })
    if ($script:DockView -eq 'chat') { $script:DockAutoScroll = $true }
    $script:DockClosing = $false
    # 灵动岛 AI 面板让位：收起，避免两个 AI 界面同时显示
    if ($script:IslForm -and -not $script:IslForm.IsDisposed -and $script:IslState -eq 'ai') {
        try { Set-WdIslandState (Get-WdIdleState) } catch { }
    }
    Update-WdDockGeometry
    $script:DockSig = ''
    $script:DockHover = ''
    try { $script:DockForm.Show() } catch { }
    try {
        if ((Initialize-WdNative) -and ('WdNative' -as [type])) { [void][WdNative]::BringTopMost($script:DockForm.Handle) }
    } catch { }
    try { $script:DockForm.Activate(); if ($script:DockInput -and $script:DockInput.Visible) { $script:DockInput.Focus() } } catch { }
    if ($script:DockTimer) { try { $script:DockTimer.Start() } catch { } }
    Update-WdAiGlowMode
    try { $script:DockForm.Invalidate() } catch { }
    Write-WdLog ('ai dock shown (' + $script:DockView + ')')
}

function Hide-WdAiDock {
    $f = $script:DockForm
    if ($script:DockTimer) { try { $script:DockTimer.Stop() } catch { } }
    if ($f -and -not $f.IsDisposed -and $f.Visible) {
        try { $f.Hide() } catch { }
    }
    $script:DockHover = ''
    Update-WdAiGlowMode
}

function Toggle-WdAiDock {
    if (Test-WdAiDockVisible) { Hide-WdAiDock } else { Show-WdAiDock 'chat' }
}

function Stop-WdAiDock {
    $script:DockClosing = $true
    if ($script:DockTimer) { try { $script:DockTimer.Stop(); $script:DockTimer.Dispose() } catch { } }
    $script:DockTimer = $null
    try { if ($script:DockForm -and -not $script:DockForm.IsDisposed) { $script:DockForm.Close(); $script:DockForm.Dispose() } } catch { }
    $script:DockForm = $null
    $script:DockInput = $null
    try { if ($script:DockBufG) { $script:DockBufG.Dispose() } } catch { }
    try { if ($script:DockBuf) { $script:DockBuf.Dispose() } } catch { }
    $script:DockBufG = $null; $script:DockBuf = $null; $script:DockBufW = 0; $script:DockBufH = 0
    $script:DockView = 'chat'
    $script:DockSig = ''
}
