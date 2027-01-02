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
$script:IslShotMode = $false          # 前台是截图工具（快速收起，不显示「游戏」标签）
$script:IslMediaCol = [System.Drawing.Color]::Empty   # 呼吸点颜色（媒体封面主色，缓动过渡）
$script:IslDevSig = ''
$script:IslNotifySig = ''
$script:IslLastThemeCheck = [DateTime]::MinValue
$script:IslLastDpiCheck = [DateTime]::MinValue
$script:IslLastUlwErrAt = [DateTime]::MinValue
$script:IslPassiveCovered = $false    # 被其他窗口压住且处于「Alt 单击才使用」的半透明被动状态
$script:IslAltActive = $false         # 已按住 Alt 单击激活，鼠标离开前保持可用

# ---------- layout constants (logical px) ----------
$script:IslWCompact = 306.0
$script:IslWMedia = 330.0
$script:IslWMini = 120.0              # 小灵动岛：不显示时间/系统状态，仅一枚小胶囊
$script:IslHMini = 32.0
$script:IslWFocus = 200.0
$script:IslWToast = 400.0
$script:IslWPanel = 600.0
$script:IslHPanelBase = 356.0
$script:IslHPanelMedia = 356.0
$script:IslAiPlaceholder = '在此输入你的问题或需求'
$script:IslWAi = 480.0
$script:IslHAi = 402.0
# 固定窗口尺寸（所有状态的最大值；动画只重绘 + 逐像素透明（UpdateLayeredWindow），不 resize 窗口、不改 Region）
$script:IslWinWMax = 640.0   # toast 最宽 640
$script:IslWinHMax = 402.0   # AI 面板最高 402
$script:IslLastGeoKey = ''
# 当前可见形状矩形（像素坐标，Apply-WdIslandGeometry 更新，合成帧时用来把形状外清零为全透明）
$script:IslMaskX = 0
$script:IslMaskY = 0
$script:IslMaskW = 0
$script:IslMaskH = 0
$script:IslMaskR = 0
$script:IslBuf = $null
$script:IslBufW = 0
$script:IslBufH = 0
$script:IslBufG = $null
$script:IslLastSig = ''
$script:IslFrames = 0                  # 已提交给 DWM 的帧数（诊断/自测用）
$script:IslAiHost = $null             # AI 输入框独立宿主窗（分层窗口里子控件不显示，输入框单独开窗跟随）

# ---------- 模式开关 ----------
function Test-WdIslandMiniMode {
    # 小灵动岛模式（设置 → 外观与行为 → 灵动岛模式 = 小灵动岛）
    try {
        if ($script:WdCfg -and $script:WdCfg.island -and $script:WdCfg.island.ContainsKey('mode')) { return ([string]$script:WdCfg.island.mode -eq 'mini') }
    } catch { }
    return $false
}

function Test-WdIslandAltCover {
    # 被遮挡时：保持半透明，按住 Alt 单击灵动岛才恢复使用（否则不响应点击）
    try {
        if ($script:WdCfg -and $script:WdCfg.island -and $script:WdCfg.island.ContainsKey('altClickWhenCovered')) { return [bool]$script:WdCfg.island.altClickWhenCovered }
    } catch { }
    return $false
}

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
    # 窗口固定为最大态尺寸（AI 面板），动画只重绘内容（形状由色键透明决定），不再 resize —— 根治动画闪烁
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
    # 当前可见形状（像素坐标）：绘制时用色键把形状外像素涂成透明色，替代逐帧 SetWindowRgn
    $script:IslMaskX = $script:IslOffX
    $script:IslMaskY = $script:IslOffY
    $script:IslMaskW = $g.W
    $script:IslMaskH = $g.H
    $script:IslMaskR = $rad
    # 几何 + 圆角 + 偏移都没变就不动窗口（避免无谓重绘）
    $key = ('{0}|{1}|{2}|{3}|{4}|{5}|{6}' -f $w.X, $w.Y, $g.W, $g.H, $rad, $script:IslOffX, $script:IslOffY)
    if ($key -eq $script:IslLastGeoKey) {
        Update-WdIslandChildren
        return
    }
    $script:IslLastGeoKey = $key
    try {
        # 窗口矩形固定为最大态（640×402+缩放），只有位置/尺寸真的变了才动窗口（切顶部/底部、游戏模式吸顶）
        $cur = $f.Bounds
        if ($cur.X -ne $w.X -or $cur.Y -ne $w.Y -or $cur.Width -ne $w.W -or $cur.Height -ne $w.H) {
            $f.SetBounds($w.X, $w.Y, $w.W, $w.H)
        }
        Update-WdIslandChildren
    } catch { }
}

function Update-WdIslandChildren {
    $f = $script:IslForm
    if (-not $f -or $f.IsDisposed) { return }
    $hf = $script:IslAiHost
    $tb = $script:IslAiBox
    if (-not $tb -or -not $hf) { return }
    if ($script:IslState -eq 'ai' -or $script:IslState -eq 'panel') {
        $s = $script:WdScale
        $W = $script:IslCur.W
        $H = $script:IslCur.H
        # 与自绘输入槽对齐：AI 态槽 (22, H-98, W-124, 42)；面板态底部 AI 搜索槽 (20, H-56, W-108, 42)
        $wellY = if ($script:IslState -eq 'ai') { $H - 98.0 } else { $H - 56.0 }
        if ($script:IslState -eq 'ai') { $lx = 34.0; $lw = $W - 148.0 }
        else { $lx = 52.0; $lw = $W - 174.0 }
        $ly = $wellY + 6.0; $lh = 30.0
        if ($lw -lt 40.0) { $lw = 40.0 }
        $px = $f.Left + [int]$script:IslOffX + [int][Math]::Round($lx * $s)
        $py = $f.Top + [int]$script:IslOffY + [int][Math]::Round($ly * $s)
        $pw = [int][Math]::Round($lw * $s)
        $ph = [int][Math]::Max(16, [Math]::Round($lh * $s))
        try {
            if (-not $hf.Visible) {
                $hf.SetBounds($px, $py, $pw, $ph)
                $hf.Show()
            } elseif ($hf.Left -ne $px -or $hf.Top -ne $py -or $hf.Width -ne $pw -or $hf.Height -ne $ph) {
                $hf.SetBounds($px, $py, $pw, $ph)
            }
        } catch { }
    } else {
        if ($hf.Visible) { try { $hf.Hide() } catch { } }
    }
}

function Update-WdIslandFrame {
    # 合成一帧（预乘 ARGB 离屏位图）并用 UpdateLayeredWindow 整帧原子提交给 DWM。
    # 不走 WM_PAINT / 擦背景 / 色键扫描 / SetWindowRgn，动画每一帧都是完整画面一次性替换 → 不闪。
    $f = $script:IslForm
    if (-not $f -or $f.IsDisposed) { return }
    if (-not (Initialize-WdNative)) { return }
    if (-not ('WdNative' -as [type])) { return }
    $h = $f.Handle
    if ($h -eq [IntPtr]::Zero) { return }
    $cw = $f.ClientSize.Width
    $ch = $f.ClientSize.Height
    if ($cw -le 0 -or $ch -le 0) { return }
    if (-not $script:IslBuf -or $script:IslBufW -ne $cw -or $script:IslBufH -ne $ch -or -not $script:IslBufG) {
        if ($script:IslBufG) { try { $script:IslBufG.Dispose() } catch { } }
        if ($script:IslBuf) { try { $script:IslBuf.Dispose() } catch { } }
        $script:IslBuf = New-Object System.Drawing.Bitmap($cw, $ch, [System.Drawing.Imaging.PixelFormat]::Format32bppPArgb)
        $script:IslBufG = [System.Drawing.Graphics]::FromImage($script:IslBuf)
        $script:IslBufW = $cw
        $script:IslBufH = $ch
    }
    $g = $script:IslBufG
    try {
        $g.ResetClip()
        $g.ResetTransform()
        $g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceOver
        $g.Clear([System.Drawing.Color]::FromArgb(0, 0, 0, 0))
        $g.ScaleTransform([single]$script:WdScale, [single]$script:WdScale)
        # 视觉块在固定窗口内的偏移（动画不 resize 窗口，只平移内容）
        $g.TranslateTransform([single]($script:IslOffX / $script:WdScale), [single]($script:IslOffY / $script:WdScale))
        try { Draw-WdIsland $g ([single]$script:IslCur.W) ([single]$script:IslCur.H) } catch { Write-WdLog ("draw: " + $_.Exception.Message) }
        # 形状之外清零为全透明（圆角/胶囊外的溢出像素一律不可见）
        $g.ResetTransform()
        # 形状外清零：裁剪区域与透明画笔按几何复用，动画帧不再反复创建 GraphicsPath/Region/Brush
        $maskKey = ('{0:0.##}|{1:0.##}|{2:0.##}|{3:0.##}|{4:0.##}|{5}|{6}' -f $script:IslMaskX, $script:IslMaskY, $script:IslMaskW, $script:IslMaskH, $script:IslMaskR, $cw, $ch)
        if ($script:IslClipKey -ne $maskKey) {
            if ($script:IslClipRegion) { try { $script:IslClipRegion.Dispose() } catch { } }
            $mp = New-WdRoundRectPath ([single]$script:IslMaskX) ([single]$script:IslMaskY) ([single]$script:IslMaskW) ([single]$script:IslMaskH) ([single]$script:IslMaskR)
            $mr = New-Object System.Drawing.Region($mp)
            $mr.Complement((New-Object System.Drawing.Rectangle(0, 0, $cw, $ch)))
            $mp.Dispose()
            $script:IslClipRegion = $mr
            $script:IslClipKey = $maskKey
        }
        if (-not $script:IslClearBrush) {
            $script:IslClearBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(0, 0, 0, 0))
        }
        try {
            $g.SetClip($script:IslClipRegion, [System.Drawing.Drawing2D.CombineMode]::Replace)
            $g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
            $g.FillRectangle($script:IslClearBrush, 0, 0, $cw, $ch)
        } finally {
            $g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceOver
            $g.ResetClip()
        }
        $alpha = [int]$script:IslDimTarget
        if ($alpha -lt 0) { $alpha = 0 }
        if ($alpha -gt 255) { $alpha = 255 }
        # 不能用 Graphics.GetHdc 提交：GDI+ 的临时 DC 会丢掉 alpha，整帧被判成全透明（窗口就「消失」了）。
        # 改为把位图原始预乘字节 memcpy 进自有 32bpp DIBSection，再用它的内存 DC 调 UpdateLayeredWindow。
        try {
            $g.Flush()
            $rect = New-Object System.Drawing.Rectangle(0, 0, $cw, $ch)
            $bd = $script:IslBuf.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppPArgb)
            try {
                if ([WdNative]::EnsureDib($cw, $ch)) {
                    $bytes = $bd.Stride * $ch
                    [WdNative]::CopyToDib($bd.Scan0, $bytes)
                    if ($bd.Stride -ne ($cw * 4)) {
                        Write-WdLog ("ulw: unexpected stride $($bd.Stride) for width $cw")
                    }
                    $ok = [WdNative]::PushLayeredDib($h, $f.Left, $f.Top, $cw, $ch, [byte]$alpha)
                    if ($ok) { $script:IslFrames++ }
                    else {
                        # 失败日志防刷屏：动画 33ms 一帧，失败时每秒最多记一条
                        $nowErr = [DateTime]::Now
                        if (($nowErr - $script:IslLastUlwErrAt).TotalMilliseconds -ge 1000) {
                            $script:IslLastUlwErrAt = $nowErr
                            Write-WdLog ("ulw push failed: err=" + [System.Runtime.InteropServices.Marshal]::GetLastWin32Error())
                        }
                    }
                }
            } finally { $script:IslBuf.UnlockBits($bd) }
        } catch { Write-WdLog ("ulw: " + $_.Exception.Message) }
        $script:IslLayered = ($alpha -lt 255)
    } catch { Write-WdLog ("frame: " + $_.Exception.Message) }
}

function Get-WdIdleState {
    if ($script:WdFocus.Active) { return 'focus' }
    return 'compact'
}

function Get-WdFadeAlpha {
    $a = 150
    try { $a = [int]$script:WdCfg.island.fadeAlpha } catch { }
    if ($a -lt 60) { $a = 60 }
    if ($a -gt 245) { $a = 245 }
    return $a
}

# 收起态设备状态图标条：麦克风 / 摄像头 / 录屏 / 上传 / 多屏 / 音频波形
function Get-WdDevIconList {
    $list = New-Object System.Collections.ArrayList
    try {
        if ($script:WdDevStat.Mic) { [void]$list.Add(@{ Glyph = 'mic';     Color = '#F59E0B' }) }   # 橙
        if ($script:WdDevStat.Cam) { [void]$list.Add(@{ Glyph = 'camera';  Color = '#22C55E' }) }   # 绿
        if ($script:WdDevStat.Rec) { [void]$list.Add(@{ Glyph = 'record';  Color = '#EF4444' }) }   # 红
        if ($script:IslSnap -and [double]$script:IslSnap.NetUp -ge 102400) { [void]$list.Add(@{ Glyph = 'send'; Color = '#38BDF8' }) }   # 上传 >100 KB/s 蓝
        try { if ([System.Windows.Forms.Screen]::AllScreens.Count -gt 1) { [void]$list.Add(@{ Glyph = 'monitor'; Color = '#EAB308' }) } } catch { }   # 黄
        if ($script:WdMedia -and [bool]$script:WdMedia.Playing) { [void]$list.Add(@{ Glyph = 'wave'; Color = '#818CF8' }) }   # 紫
    } catch { }
    return ,$list
}

function Get-WdCompactExtraWidth {
    $x = 0
    try { if ([bool]$script:WdCfg.island.showSeconds) { $x += 36 } } catch { }
    $x += 17 * (Get-WdDevIconList).Count
    $x += 26   # 常驻消息铃铛（2027.0101.1330 起始终显示，不再按未读数条件加宽）
    return $x
}

function Get-WdIslandVisualRect {
    # 当前真正可见（胶囊/面板）的屏幕矩形：窗口固定为最大态，不能用整窗 Bounds 判断鼠标是否还在岛上
    $f = $script:IslForm
    if (-not $f -or $f.IsDisposed) { return [System.Drawing.Rectangle]::Empty }
    return (New-Object System.Drawing.Rectangle(
        ($f.Left + [int]$script:IslOffX), ($f.Top + [int]$script:IslOffY),
        [int][Math]::Round($script:IslCur.W * $script:WdScale),
        [int][Math]::Round($script:IslCur.H * $script:WdScale)))
}

function Update-WdIslandTarget {
    $st = $script:IslState
    switch ($st) {
        'compact' {
            # 小灵动岛：不显示时间/系统状态/设备图标；空闲时只是一枚小胶囊，正在播放媒体时才展开成音乐胶囊
            if (Test-WdIslandMiniMode) {
                if (Test-WdMediaActive) { $script:IslTarget = @{ W = $script:IslWMedia; H = 44.0 } }
                else { $script:IslTarget = @{ W = $script:IslWMini; H = $script:IslHMini } }
                break
            }
            if ($script:IslGameMode) { $script:IslTarget = @{ W = 136.0; H = 26.0 }; break }
            $extra = 0
            try { $extra = Get-WdCompactExtraWidth } catch { }
            if (Test-WdMediaActive) { $script:IslTarget = @{ W = ($script:IslWMedia + $extra); H = 44.0 } }
            else { $script:IslTarget = @{ W = ($script:IslWCompact + $extra); H = 44.0 } }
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
    # 非收起态（面板 / AI / toast 等）不参与「遮挡半透明」：立刻恢复不透明并清掉被动状态
    if ($State -ne 'compact' -and $State -ne 'focus') {
        $script:IslPassiveCovered = $false
        $script:IslAltActive = $false
        if ($script:IslDimTarget -ne 255 -or $script:IslDimDirty) {
            $script:IslDimTarget = 255
            $script:IslDimDirty = $false
        }
    }
    Update-WdIslandChildren
    if ($script:IslTimer) { try { $script:IslTimer.Interval = 33 } catch { } }
    Update-WdIslandFrame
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
    if (-not $script:IslShotMode) { Draw-WdText $G '游戏' $f2 $b2 ($W - 44) 0 34 $H 'Far' 'Center' }
    $b2.Dispose(); $f2.Dispose()
}

function Draw-WdIslandMiniPill {
    # 小灵动岛空闲态：只有居中的呼吸点（不显示时间、系统状态、设备图标）
    param($G, [single]$W, [single]$H)
    $th = $script:WdTheme
    $dotCol = $th.Accent
    if ($script:IslMediaCol -and $script:IslMediaCol -ne [System.Drawing.Color]::Empty) { $dotCol = $script:IslMediaCol }
    $ring = 13.0
    $hb = New-Object System.Drawing.SolidBrush($th.AccentDim)
    $G.FillEllipse($hb, [single](($W - $ring) / 2.0), [single](($H - $ring) / 2.0), [single]$ring, [single]$ring); $hb.Dispose()
    $dw = 6.0
    $db = New-Object System.Drawing.SolidBrush($dotCol)
    $G.FillEllipse($db, [single](($W - $dw) / 2.0), [single](($H - $dw) / 2.0), [single]$dw, [single]$dw); $db.Dispose()
    # 有未读消息：右上角小红点
    $unread = 0
    try { $unread = Get-WdNotifyUnread } catch { }
    if ($unread -gt 0) {
        $rd = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(239, 68, 68))
        $G.FillEllipse($rd, [single]($W - 15.0), [single]5.0, [single]7.0, [single]7.0); $rd.Dispose()
    }
}

function Draw-WdIslandCompact {
    param($G, [single]$W, [single]$H)
    # 绘制分支顺序必须与 Update-WdIslandTarget 的尺寸逻辑一致，否则会出现
    # 「目标 136x26 游戏胶囊却画成 330 宽媒体胶囊」的错位裁剪（游戏 + 媒体同时激活时）。
    if (Test-WdIslandMiniMode) {
        if (Test-WdMediaActive) { Draw-WdIslandMediaCompact $G $W $H; return }
        Draw-WdIslandMiniPill $G $W $H; return
    }
    if ($script:IslGameMode) { Draw-WdIslandGamePill $G $W $H; return }
    if (Test-WdMediaActive) { Draw-WdIslandMediaCompact $G $W $H; return }
    $th = $script:WdTheme
    # 呼吸点：媒体播放时取封面主色（IslMediaCol 已在 tick 里缓动），否则用主题强调色
    $dotCol = $th.Accent
    if ($script:IslMediaCol -and $script:IslMediaCol -ne [System.Drawing.Color]::Empty) { $dotCol = $script:IslMediaCol }
    $hb = New-Object System.Drawing.SolidBrush($th.AccentDim)
    $G.FillEllipse($hb, 13, ($H / 2.0 - 9), 18, 18); $hb.Dispose()
    $db = New-Object System.Drawing.SolidBrush($dotCol)
    $G.FillEllipse($db, 18, ($H / 2.0 - 4), 8, 8); $db.Dispose()

    # 时间（可选显示到秒）
    $showSec = $false
    try { $showSec = [bool]$script:WdCfg.island.showSeconds } catch { }
    $tw = if ($showSec) { 104.0 } else { 70.0 }
    $ft = New-WdFont 15.5 'Bold'
    $bt = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G $script:IslTime $ft $bt 36 0 $tw $H 'Near' 'Center'
    $bt.Dispose(); $ft.Dispose()

    # 设备状态图标条：时间与电脑状态之间
    $ix = 36 + $tw + 6
    foreach ($ic in (Get-WdDevIconList)) {
        $gname = [string]$ic.Glyph
        if ($gname -eq 'record') {
            # 录制：红圈 + 红点
            $p1 = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(235, 239, 68, 68), 2)
            $G.DrawEllipse($p1, $ix, ($H / 2.0 - 7), 14, 14); $p1.Dispose()
            $f1 = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(239, 68, 68))
            $G.FillEllipse($f1, ($ix + 4.5), ($H / 2.0 - 2.5), 5, 5); $f1.Dispose()
        } elseif ($gname -eq 'wave') {
            # 音频波形：5 根柱子高度随时间跳动
            $base = $H / 2.0
            $tms = [DateTime]::Now.TimeOfDay.TotalMilliseconds / 130.0
            for ($bi = 0; $bi -lt 5; $bi++) {
                $hh = 5.0 + 9.0 * [Math]::Abs([Math]::Sin($tms + $bi * 1.1))
                $bb = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(129, 129, 240))
                $G.FillRectangle($bb, ($ix + $bi * 3.2), ($base - $hh / 2.0), 2.0, $hh)
                $bb.Dispose()
            }
        } else {
            $fi = New-WdIconFont 10.5
            try { $col = [System.Drawing.ColorTranslator]::FromHtml([string]$ic.Color) } catch { $col = $th.Sub }
            $bc = New-Object System.Drawing.SolidBrush($col)
            Draw-WdText $G (Get-WdGlyph $gname) $fi $bc $ix 0 17 $H 'Center' 'Center'
            $bc.Dispose(); $fi.Dispose()
        }
        $ix += 17
    }

    # 右侧：电脑状态 + 常驻消息铃铛（2027.0101.1330：铃铛永远显示在最右边，
    # 无未读=暗色，有未读=亮色 + 数字角标；点击进消息面板）
    $unread = 0
    try { $unread = Get-WdNotifyUnread } catch { }
    $bellW = 26.0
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
    Draw-WdText $G $st $fs $bs ($ix + 2) 0 ($W - $ix - 12 - $bellW) $H 'Far' 'Center'
    $bs.Dispose(); $fs.Dispose()

    $bx = $W - 36.0
    $fi = New-WdIconFont 11
    $bellCol = if ($unread -gt 0) { $th.Text } else { $th.Sub }
    if ($script:IslHover -eq 'notify_bell') { $bellCol = $th.Text }
    $bc = New-Object System.Drawing.SolidBrush($bellCol)
    Draw-WdText $G (Get-WdGlyph 'bell') $fi $bc $bx 0 26 $H 'Center' 'Center'
    $bc.Dispose(); $fi.Dispose()
    if ($unread -gt 0) {
        $bd = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(239, 68, 68))
        $G.FillEllipse($bd, ($bx + 15), 7, 9, 9); $bd.Dispose()
        $fn = New-WdFont 8 'Bold'
        $bn = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
        $nTxt = [string]$unread
        if ($unread -gt 9) { $nTxt = '9+' }
        Draw-WdText $G $nTxt $fn $bn ($bx + 13) 5 13 12 'Center' 'Center'
        $bn.Dispose(); $fn.Dispose()
    }
    $script:IslButtons += @{ Id = 'notify_bell'; X = ($W - 38); Y = 0; W = 30; H = 44 }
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

# 面板消息源：本机推送 + Windows 通知中心快照（按 标题|正文 去重，最新在前）
function Get-WdPanelMessages {
    $list = New-Object System.Collections.ArrayList
    $seen = New-Object 'System.Collections.Generic.HashSet[string]'
    try {
        foreach ($it in (Get-WdNotifyItems)) {
            $k = ([string]$it.Title + '|' + [string]$it.Text)
            if ($seen.Add($k)) { [void]$list.Add($it) }
        }
    } catch { }
    try {
        foreach ($it in (Get-WdCenterItems)) {
            $k = ([string]$it.App + '|' + [string]$it.Text)
            if ($seen.Add($k)) {
                [void]$list.Add(@{ Title = [string]$it.App; Text = [string]$it.Text; Source = '通知中心'; Time = $it.Time; Read = $false })
            }
        }
    } catch { }
    return ,@($list)
}

function Copy-WdPanelMessage {
    param([int]$Index)
    $items = Get-WdPanelMessages
    if ($Index -lt 0 -or $Index -ge $items.Count) { return $false }
    try {
        $it = $items[$Index]
        $txt = [string]$it.Text
        if (-not $txt) { $txt = [string]$it.Title }
        [System.Windows.Forms.Clipboard]::SetText($txt)
        Show-WdToast '已复制消息内容' 1600
        return $true
    } catch { return $false }
}

function Draw-WdIslandPanel {
    # 布局（2027.0101.1400 用户图示）：上方时钟/系统状态+快捷按钮；
    # 中部左侧播放器、右侧消息（Windows 通知中心全量）；正下方 AI 搜索框。
    param($G, [single]$W, [single]$H)
    $th = $script:WdTheme
    $snap = $script:IslSnap
    $hasMedia = Test-WdMediaActive

    # 顶部强调线
    $gp = New-WdRoundRectPath (($W - 72.0) / 2.0) 0 72.0 3.0 1.5
    $gb = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(200, $th.Accent.R, $th.Accent.G, $th.Accent.B))
    $G.FillPath($gb, $gp); $gb.Dispose(); $gp.Dispose()

    # 左上：时钟 + 日期 + 已运行（时钟区 200px，开秒显示不截断）
    $fd = New-WdFont 30 'Bold'
    $bt = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G $script:IslTime $fd $bt 20 10 200 38 'Near' 'Center'
    $bt.Dispose(); $fd.Dispose()
    $fsub = New-WdFont 11.5
    $bs = New-Object System.Drawing.SolidBrush($th.Sub)
    if ($snap) {
        $dateLine = [string]$snap.DateText
        if ([int]$snap.BatteryPct -ge 0) {
            if ($snap.BatteryCharging) { $dateLine += (' · 充电 ' + $snap.BatteryPct + '%') }
            else { $dateLine += (' · 电池 ' + $snap.BatteryPct + '%') }
        }
        Draw-WdText $G $dateLine $fsub $bs 22 46 196 18 'Near' 'Center'
        Draw-WdText $G ('已运行 ' + $snap.UptimeText) $fsub $bs 22 64 196 16 'Near' 'Center'
    }
    $bs.Dispose(); $fsub.Dispose()

    # 右上：三列紧凑系统状态 + 网速
    if ($snap) {
        $rows = @(
            @{ Label = 'CPU';  Pct = [int]$snap.CpuPct;  A = $th.Accent;  B = $th.Accent2 },
            @{ Label = '内存'; Pct = [int]$snap.MemPct;  A = $th.Accent2; B = $th.Accent },
            @{ Label = '磁盘'; Pct = [int]$snap.DiskPct; A = $th.Good;    B = $th.Accent }
        )
        $colW = ($W - 232.0 - 20.0 - 20.0) / 3.0
        $fl = New-WdFont 10.5
        $fv = New-WdFont 10.5 'Bold'
        for ($i = 0; $i -lt $rows.Count; $i++) {
            $r = $rows[$i]
            $cx = 232.0 + $i * ($colW + 10.0)
            $lb = New-Object System.Drawing.SolidBrush($th.Sub)
            Draw-WdText $G $r.Label $fl $lb $cx 12 44 18 'Near' 'Center'
            $lb.Dispose()
            $vb = New-Object System.Drawing.SolidBrush($th.Text)
            Draw-WdText $G ([string]$r.Pct + '%') $fv $vb ($cx + 44) 12 ($colW - 44) 18 'Far' 'Center'
            $vb.Dispose()
            Draw-WdGradBar $G $cx 34 $colW 7.0 ([int]$r.Pct) $r.A $r.B
        }
        $lb = New-Object System.Drawing.SolidBrush($th.Sub)
        Draw-WdText $G '网速' $fl $lb 232 50 36 18 'Near' 'Center'
        $lb.Dispose()
        $nv = New-Object System.Drawing.SolidBrush($th.Accent)
        Draw-WdText $G (Format-WdNetLine $snap) $fl $nv 272 50 ($W - 292) 18 'Far' 'Center'
        $nv.Dispose()
        $fl.Dispose(); $fv.Dispose()
    }

    # 快捷按钮行（全部 2 字；AI 已改为正下方搜索框，不再占按钮位）
    $focusLabel = if ($script:WdFocus.Active) { '结束' } else { '专注' }
    $labels = @(
        @('opt', '优化'), @('focus', $focusLabel), @('notify', '消息'),
        @('otp', '验证'), @('settings', '设置'), @('update', '更新')
    )
    $n = $labels.Count
    $gap = 6.0; $x0 = 20.0
    $bw = ($W - 40.0 - $gap * ($n - 1)) / $n
    for ($i = 0; $i -lt $n; $i++) {
        $bx = $x0 + $i * ($bw + $gap)
        $id = [string]$labels[$i][0]
        Draw-WdPillButton $G $bx 78 $bw 30 ([string]$labels[$i][1]) $id ($script:IslHover -eq $id)
    }

    # 中部左右两栏：左播放器，右消息
    $bodyY = 116.0
    $bodyH = 172.0
    $gap2 = 12.0
    $colW = [Math]::Max(80.0, ($W - 40.0 - $gap2) / 2.0)
    $leftX = 20.0
    $rightX = $leftX + $colW + $gap2
    Draw-WdCard $G $leftX $bodyY $colW $bodyH 14.0 $th.Card $th.Border 120
    Draw-WdCard $G $rightX $bodyY $colW $bodyH 14.0 $th.Card $th.Border 120

    # --- 左：播放器（封面 + 曲名/歌手 + 进度 + 播放控制）---
    $artX = $leftX + 12.0; $artY = $bodyY + 12.0; $artS = 88.0
    $artPath = New-WdRoundRectPath $artX $artY $artS $artS 10.0
    $artCol = $th.Card
    try {
        if ($hasMedia -and -not [string]::IsNullOrEmpty([string]$script:WdMedia.DominantColor)) {
            $artCol = [System.Drawing.ColorTranslator]::FromHtml([string]$script:WdMedia.DominantColor)
        }
    } catch { $artCol = $th.AccentDim }
    $ab = New-Object System.Drawing.SolidBrush($artCol)
    $G.FillPath($ab, $artPath); $ab.Dispose()
    $ap = New-Object System.Drawing.Pen($th.Border, 1)
    $G.DrawPath($ap, $artPath); $ap.Dispose(); $artPath.Dispose()
    $fi = New-WdIconFont 30
    $bc = New-Object System.Drawing.SolidBrush($(if ($hasMedia) { $th.Text } else { $th.Sub }))
    Draw-WdText $G (Get-WdGlyph 'music') $fi $bc $artX $artY $artS $artS 'Center' 'Center'
    $bc.Dispose(); $fi.Dispose()

    $tx = $artX + $artS + 12.0
    $tw = [Math]::Max(20.0, $leftX + $colW - $tx - 12.0)
    $ft = New-WdFont 12.5 'Bold'
    $bt2 = New-Object System.Drawing.SolidBrush($th.Text)
    $mTitle = if ($hasMedia) { (Get-WdMediaLabel) } else { '暂无播放' }
    if ($mTitle.Length -gt 22) { $mTitle = $mTitle.Substring(0, 22) + '…' }
    Draw-WdText $G $mTitle $ft $bt2 $tx ($artY + 4) $tw 24 'Near' 'Center'
    $bt2.Dispose(); $ft.Dispose()
    $fs = New-WdFont 10
    $bs2 = New-Object System.Drawing.SolidBrush($th.Sub)
    $mSub = if ($hasMedia) { ([string]$script:WdMedia.App) } else { '播放音乐 / 视频后同步显示' }
    Draw-WdText $G $mSub $fs $bs2 $tx ($artY + 30) $tw 18 'Near' 'Center'
    $bs2.Dispose(); $fs.Dispose()
    Draw-WdGradBar $G $tx ($artY + 62) $tw 6.0 $(if ($hasMedia -and $script:WdMedia.Playing) { 45 } else { 0 }) $th.Accent $th.Accent2

    $ctrlY = $bodyY + $bodyH - 46.0
    $ctrlW = 34.0; $ctrlGap = 16.0
    $ctrlTot = $ctrlW * 3 + $ctrlGap * 2
    $ctrlX = $leftX + ($colW - $ctrlTot) / 2.0
    $glyph = if ($hasMedia -and $script:WdMedia.Playing) { Get-WdGlyph 'pause' } else { Get-WdGlyph 'play' }
    $ctrlDim = -not $hasMedia
    if (-not $ctrlDim) {
        Draw-WdIconButton $G $ctrlX $ctrlY $ctrlW 32 (Get-WdGlyph 'prev') 'media_prev' ($script:IslHover -eq 'media_prev')
    }
    Draw-WdIconButton $G ($ctrlX + $ctrlW + $ctrlGap) $ctrlY $ctrlW 32 $glyph 'media_toggle' ($script:IslHover -eq 'media_toggle')
    if (-not $ctrlDim) {
        Draw-WdIconButton $G ($ctrlX + ($ctrlW + $ctrlGap) * 2) $ctrlY $ctrlW 32 (Get-WdGlyph 'next') 'media_next' ($script:IslHover -eq 'media_next')
    }

    # --- 右：消息（Windows 通知中心 + 本机推送）---
    $msgs = Get-WdPanelMessages
    $cnt = $msgs.Count
    $fhd = New-WdFont 12 'Bold'
    $bhd = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G '消息' $fhd $bhd ($rightX + 12) ($bodyY + 8) 80 22 'Near' 'Center'
    $bhd.Dispose(); $fhd.Dispose()
    $fct = New-WdFont 10
    $bct = New-Object System.Drawing.SolidBrush($th.Sub)
    Draw-WdText $G ('共 ' + $cnt + ' 条') $fct $bct ($rightX + 56) ($bodyY + 8) ($colW - 118) 22 'Far' 'Center'
    $bct.Dispose(); $fct.Dispose()
    if ($cnt -gt 0) {
        Draw-WdPillButton $G ($rightX + $colW - 54) ($bodyY + 6) 44 24 '全部' 'msg_more' ($script:IslHover -eq 'msg_more')
    }

    $ry = $bodyY + 36.0
    if ($cnt -eq 0) {
        $fh = New-WdFont 10.5
        $bh = New-Object System.Drawing.SolidBrush($th.Sub)
        Draw-WdText $G '通知中心新通知会实时同步到这里' $fh $bh ($rightX + 12) ($ry + 8) ($colW - 24) 20 'Near' 'Center'
        Draw-WdText $G '也支持本机 HTTP 推送' $fh $bh ($rightX + 12) ($ry + 36) ($colW - 24) 20 'Near' 'Center'
        Draw-WdText $G '/?title=标题&text=内容' $fh $bh ($rightX + 12) ($ry + 62) ($colW - 24) 20 'Near' 'Center'
        $bh.Dispose(); $fh.Dispose()
    } else {
        $rowH = 42.0; $rowGap = 5.0
        $shown = [Math]::Min($cnt, 3)
        for ($i = 0; $i -lt $shown; $i++) {
            $it = $msgs[$i]
            $y0 = $ry + $i * ($rowH + $rowGap)
            $id = 'msg_row:' + $i
            $hov = ($script:IslHover -eq $id)
            Draw-WdCard $G ($rightX + 10) $y0 ($colW - 20) $rowH 10.0 $th.Card $th.Border $(if ($hov) { 200 } else { 90 })
            $rd = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(239, 68, 68))
            $G.FillEllipse($rd, ($rightX + 18), ($y0 + 8), 7, 7); $rd.Dispose()
            $fl = New-WdFont 10 'Bold'
            $bl = New-Object System.Drawing.SolidBrush($th.Text)
            $tShow = [string]$it.Title
            if ($tShow.Length -gt 14) { $tShow = $tShow.Substring(0, 14) + '…' }
            Draw-WdText $G $tShow $fl $bl ($rightX + 30) ($y0 + 2) ($colW - 92) 18 'Near' 'Center'
            $bl.Dispose(); $fl.Dispose()
            $fm = New-WdFont 9
            $bm = New-Object System.Drawing.SolidBrush($th.Sub)
            try { $ts = ([DateTime]$it.Time).ToString('HH:mm') } catch { $ts = '' }
            Draw-WdText $G $ts $fm $bm ($rightX + $colW - 62) ($y0 + 2) 44 18 'Far' 'Center'
            $msgTxt = [string]$it.Text
            if (-not $msgTxt) { $msgTxt = [string]$it.Title }
            $msgTxt = $msgTxt -replace '\s+', ' '
            if ($msgTxt.Length -gt 34) { $msgTxt = $msgTxt.Substring(0, 34) + '…' }
            Draw-WdText $G $msgTxt $fm $bm ($rightX + 30) ($y0 + 20) ($colW - 52) 18 'Near' 'Center'
            $bm.Dispose(); $fm.Dispose()
            $script:IslButtons += @{ Id = $id; X = ($rightX + 10); Y = $y0; W = ($colW - 20); H = $rowH }
        }
    }

    # --- 正下方：AI 搜索框（原生 TextBox 覆盖在输入槽上）---
    $wellY = $H - 56.0
    $wellW = [Math]::Max(40.0, $W - 20.0 - 86.0 - 8.0 - 20.0)
    Draw-WdCard $G 20 $wellY $wellW 42 15.0 $th.Card $th.Border 160
    $aiDot = New-Object System.Drawing.SolidBrush($th.AccentDim)
    $G.FillEllipse($aiDot, 28, ($wellY + 11), 20, 20); $aiDot.Dispose()
    $aiDot2 = New-Object System.Drawing.SolidBrush($th.Accent)
    $G.FillEllipse($aiDot2, 33, ($wellY + 16), 10, 10); $aiDot2.Dispose()
    $sendLabel = if ($script:AiBusy) { '…' } else { '发送' }
    Draw-WdPillButton $G ($W - 86.0) ($wellY + 4) 66 34 $sendLabel 'send' ($script:IslHover -eq 'send') (-not $script:AiBusy)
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
        'notify'  { Draw-WdIslandNotify $G $W $H }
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
    if ((Get-Command Test-WdAiEnabled -ErrorAction SilentlyContinue) -and -not (Test-WdAiEnabled)) {
        Show-WdToast 'AI 助手已禁用：设置 → AI 助手 → 启用' 3200
        return
    }
    Set-WdIslandState 'ai'
    if ($script:IslAiBox) {
        try {
            if ($script:IslAiHost -and -not $script:IslAiHost.IsDisposed) { $script:IslAiHost.Activate() }
            $script:IslAiBox.Focus()
        } catch { }
    }
}

function Show-WdIslandAi {
    if (-not $script:IslForm -or $script:IslForm.IsDisposed) { Start-WdIsland }
    Enter-WdAiMode
}

function Start-WdAiQuestion {
    if (-not $script:IslAiBox) { return }
    $q = ([string]$script:IslAiBox.Text).Trim()
    if (-not $q -or $q -eq $script:IslAiPlaceholder) { return }
    if ((Get-Command Test-WdAiEnabled -ErrorAction SilentlyContinue) -and -not (Test-WdAiEnabled)) { Show-WdToast 'AI 助手已禁用：设置 → AI 助手 → 启用' 3200; return }
    if (-not (Test-WdAiConfigured)) { Show-WdToast 'AI 未配置：托盘 → 设置 → 填 API Key'; return }
    if ($script:AiBusy) { return }
    $fromPanel = ($script:IslState -eq 'panel')
    $script:IslAiBox.Text = ''
    $script:IslAiBox.ForeColor = $script:WdTheme.Text
    [void](Send-WdAiPrompt $q)
    if ($fromPanel) { Set-WdIslandState 'ai' }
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
    if ((Get-Command Test-WdOptimizeEnabled -ErrorAction SilentlyContinue) -and -not (Test-WdOptimizeEnabled)) {
        Show-WdToast '系统优化服务已禁用：设置 → 系统优化 → 启用' 3200
        return
    }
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

function Invoke-WdThemeRefresh {
    # 深浅模式切换后：刷新灵动岛 / 小组件 / AI 底部窗口的背景色与内容
    try {
        if ($script:IslForm -and -not $script:IslForm.IsDisposed) {
            $script:IslForm.BackColor = $script:WdTheme.BgBottom
            if ($script:IslAiBox) {
                $script:IslAiBox.BackColor = $script:WdTheme.Card
                $script:IslAiBox.ForeColor = $(if ([string]$script:IslAiBox.Text -eq $script:IslAiPlaceholder) { $script:WdTheme.Sub } else { $script:WdTheme.Text })
            }
            if ($script:IslAiHost) { try { $script:IslAiHost.BackColor = $script:WdTheme.Card } catch { } }
            Update-WdIslandFrame
        }
    } catch { }
    try {
        if ($script:WdgForm -and -not $script:WdgForm.IsDisposed) {
            $script:WdgForm.BackColor = $script:WdTheme.BgBottom
            $script:WdgForm.Invalidate()
        }
    } catch { }
    try {
        if ($script:DockForm -and -not $script:DockForm.IsDisposed) {
            $script:DockForm.BackColor = $script:WdTheme.BgBottom
            if ($script:DockInput) { $script:DockInput.BackColor = $script:WdTheme.Card; $script:DockInput.ForeColor = $script:WdTheme.Text }
            $script:DockForm.Invalidate()
        }
    } catch { }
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

function Activate-WdIslandFromCover {
    # 被遮挡的半透明被动状态下，按住 Alt 单击：立即恢复不透明并在鼠标离开前保持可用
    $script:IslAltActive = $true
    $script:IslPassiveCovered = $false
    $script:IslDimTarget = 255
    $script:IslDimDirty = $false
    $script:IslLayered = $false
    Update-WdIslandFrame
}

function Invoke-WdIslandClick {
    param([int]$X, [int]$Y)
    $hit = Get-WdHit $X $Y
    $st = $script:IslState
    if ($st -eq 'compact') {
        if ($hit -eq 'media_toggle') { Send-WdMediaCommand 'toggle'; return }
        if ($hit -eq 'notify_bell') { Set-WdIslandState 'notify'; return }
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
    if ($st -eq 'notify') {
        switch ($hit) {
            'back'         { Set-WdIslandState 'panel' }
            'notify_clear' { Clear-WdNotifyItems }
        }
        if ($hit -like 'notify_row:*') {
            $idx = -1
            try { $idx = [int]$hit.Substring(11) } catch { }
            if ($idx -ge 0) { Copy-WdPanelMessage $idx }
        }
        return
    }
    if ($st -eq 'panel') {
        switch ($hit) {
            'send'         { Start-WdAiQuestion }
            'opt'          { Invoke-WdOptimizeAction }
            'focus'        { Toggle-WdFocus }
            'settings'     { Set-WdIslandState (Get-WdIdleState); Start-WdDeferredSettings }
            'update'       { Invoke-WdUpdateAction }
            'otp'          {
                if ([bool]$script:WdCfg.otp.enabled) { Set-WdIslandState 'otp' }
                else { Show-WdToast '验证码助手已禁用：设置 → 验证码 → 启用' 3000 }
            }
            'notify'       { Set-WdIslandState 'notify' }
            'msg_more'     { Set-WdIslandState 'notify' }
            'media_prev'   { Send-WdMediaCommand 'previous' }
            'media_toggle' { Send-WdMediaCommand 'toggle' }
            'media_next'   { Send-WdMediaCommand 'next' }
        }
        if ($hit -like 'msg_row:*') {
            $idx = -1
            try { $idx = [int]$hit.Substring(8) } catch { }
            if ($idx -ge 0) { Copy-WdPanelMessage $idx }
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

function Draw-WdIslandNotify {
    param($G, [single]$W, [single]$H)
    $th = $script:WdTheme

    # 顶部强调线
    $gp = New-WdRoundRectPath (($W - 72.0) / 2.0) 0 72.0 3.0 1.5
    $gb = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(200, $th.Accent.R, $th.Accent.G, $th.Accent.B))
    $G.FillPath($gb, $gp); $gb.Dispose(); $gp.Dispose()

    Draw-WdPillButton $G 14 10 54 28 '返回' 'back' ($script:IslHover -eq 'back')

    $ft = New-WdFont 14 'Bold'
    $bt = New-Object System.Drawing.SolidBrush($th.Text)
    Draw-WdText $G '消息' $ft $bt 78 11 110 26 'Near' 'Center'
    $bt.Dispose(); $ft.Dispose()

    $items = @()
    try { $items = Get-WdPanelMessages } catch { }
    $cnt = $items.Count
    $unread = 0
    try { $unread = Get-WdNotifyUnread } catch { }
    $fs = New-WdFont 10.5
    $ps = New-Object System.Drawing.SolidBrush($th.Sub)
    $status = if ($cnt -gt 0) { ('共 ' + $cnt + ' 条 · 未读 ' + $unread) } else { '暂无消息' }
    Draw-WdText $G $status $fs $ps ($W - 170) 11 156 26 'Far' 'Center'
    $ps.Dispose(); $fs.Dispose()

    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(120, $th.Border.R, $th.Border.G, $th.Border.B), 1)
    $G.DrawLine($pen, 22, 44, $W - 22, 44)
    $pen.Dispose()

    if ($cnt -eq 0) {
        $fh = New-WdFont 11.5
        $bh = New-Object System.Drawing.SolidBrush($th.Sub)
        Draw-WdText $G 'Windows 通知中心的新通知会自动同步；也支持手机 / 程序通过本机 HTTP 接口推送（GET 或 POST）。' $fh $bh 26 62 ($W - 52) 40 'Near' 'Near'
        $port = 27132
        try { $port = [int]$script:WdCfg.notify.port } catch { }
        Draw-WdText $G ('推送示例：http://127.0.0.1:' + $port + '/?title=标题&text=内容  ｜  POST {"title":"xx","text":"yy"}') $fh $bh 26 106 ($W - 52) 22 'Near' 'Near'
        # 监听状态自检：端口被占等原因启动失败时直接告诉用户原因
        try {
            $upTxt = if (Get-WdNotifyHttpUp) { '本机监听：运行中（127.0.0.1:' + $port + '）' }
                     else { '本机监听：未运行' + $(if ([string]$script:NotifyShared.LastErr) { '（' + [string]$script:NotifyShared.LastErr + '）' } else { '' }) }
            $bhs = New-Object System.Drawing.SolidBrush($(if (Get-WdNotifyHttpUp) { $th.Good } else { $th.Danger }))
            Draw-WdText $G $upTxt $fh $bhs 26 130 ($W - 52) 22 'Near' 'Near'
            $bhs.Dispose()
        } catch { }
        $bh.Dispose(); $fh.Dispose()
    } else {
        $y = 52.0
        $rowH = 40.0; $gap = 6.0
        $rows = [Math]::Floor(($H - $y - 44.0) / ($rowH + $gap))
        $shown = [Math]::Min($cnt, [Math]::Max(1, [int]$rows))
        for ($i = 0; $i -lt $shown; $i++) {
            $it = $items[$i]
            $hover = ($script:IslHover -eq ('notify_row:' + $i))
            Draw-WdCard $G 20 $y ($W - 40.0) $rowH 12.0 $th.Card $th.Border $(if ($hover) { 200 } else { 110 })
            # 未读红点
            if (-not [bool]$it.Read) {
                $rd = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(239, 68, 68))
                $G.FillEllipse($rd, 30, ($y + $rowH / 2.0 - 4), 8, 8); $rd.Dispose()
            }
            $fl = New-WdFont 11 'Bold'
            $bl = New-Object System.Drawing.SolidBrush($th.Text)
            $tShow = [string]$it.Title
            if ($tShow.Length -gt 22) { $tShow = $tShow.Substring(0, 22) + '…' }
            Draw-WdText $G $tShow $fl $bl 46 ($y + 3) 250 20 'Near' 'Center'
            $bl.Dispose(); $fl.Dispose()
            $fs2 = New-WdFont 9.5
            $bs2 = New-Object System.Drawing.SolidBrush($th.Sub)
            $meta = [string]$it.Source
            if ($meta) { $meta = $meta + ' · ' }
            $meta += $it.Time.ToString('HH:mm:ss')
            Draw-WdText $G $meta $fs2 $bs2 46 ($y + 21) 160 16 'Near' 'Center'
            Draw-WdText $G '复制' $fs2 $bs2 ($W - 96) $y 76 $rowH 'Far' 'Center'
            $bs2.Dispose(); $fs2.Dispose()
            $script:IslButtons += @{ Id = ('notify_row:' + $i); X = 20; Y = $y; W = ($W - 40.0); H = $rowH }
            $y += $rowH + $gap
        }
        $clearY = $H - 40.0
        Draw-WdPillButton $G 20 $clearY 64 28 '清空' 'notify_clear' ($script:IslHover -eq 'notify_clear')
        $fh2 = New-WdFont 10
        $bh2 = New-Object System.Drawing.SolidBrush($th.Sub)
        Draw-WdText $G ('最新一条：' + [string]$items[0].Title) $fh2 $bh2 96 $clearY ($W - 116) 28 'Near' 'Center'
        $bh2.Dispose(); $fh2.Dispose()
    }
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
    $devSig = ''
    try { $devSig = ('{0}|{1}|{2}|{3}' -f [int]$script:WdDevStat.Mic, [int]$script:WdDevStat.Cam, [int]$script:WdDevStat.Rec, [int]$script:IslSnap.NetUp) } catch { }
    $ntfSig = ''
    try {
        $pm = Get-WdPanelMessages
        $first = ''
        if ($pm.Count -gt 0) { $first = ([string]$pm[0].Title + '|' + [string]$pm[0].Text) }
        $ntfSig = ('{0}|{1}|{2}' -f (Get-WdNotifyUnread), $pm.Count, $first)
    } catch { }
    $colSig = ''
    try { if ($script:IslMediaCol -and $script:IslMediaCol -ne [System.Drawing.Color]::Empty) { $colSig = [string]$script:IslMediaCol.ToArgb() } } catch { }
    $showSec = $false
    try { $showSec = [bool]$script:WdCfg.island.showSeconds } catch { }
    return ('{0}|{1}|{2}|{3}|{4}|{5}|{6}|{7}|{8}|{9}|{10}|{11}|{12}|{13}|{14}|{15}|{16}|{17}|{18}|{19}|{20}' -f $script:IslState, [int]($script:IslCur.W * 4), [int]($script:IslCur.H * 4), $script:IslTime, $script:IslHover, [int]$script:IslCompactAlt, $snapSig, $mediaSig, $foc, $ai, $script:IslToast, [int]$script:IslGameMode, $otpSig, $devSig, $ntfSig, $colSig, [int]$script:IslShotMode, ([int]$showSec -bor ([int]$script:WdThemeIsLight -shl 1)), [int](Test-WdIslandMiniMode), [int]$script:IslAltActive, [int]$script:IslDimTarget)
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
            $script:IslShotMode = $false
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
        # 截图工具的全屏遮罩（Win+Shift+S 等）不算游戏：快速收起让开屏幕，但不显示「游戏」标签
        $shot = $false
        if ($fs) {
            try {
                if ((Initialize-WdNative) -and ('WdNative' -as [type])) {
                    $pn = [WdNative]::GetForegroundProcessName()
                    if ($pn -match '^(screenclipe|snippingtool|snipaste|sharex|greenshot|lightshot|lightscreen|gyazo|gyazowin|picpick|hprsnap|fscapture|flameshot|ksnip|snagit)$') { $shot = $true }
                }
            } catch { }
        }
        if ($fs -eq $script:IslGameMode -and $shot -eq $script:IslShotMode) { return $false }
        $script:IslGameMode = $fs
        $script:IslShotMode = $shot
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

        $refMs = 900
        try { if ([bool]$script:WdCfg.island.showSeconds) { $refMs = 500 } } catch { }
        if (($now - $script:IslLastRefresh).TotalMilliseconds -ge $refMs) {
            $script:IslLastRefresh = $now
            try {
                if ([bool]$script:WdCfg.island.showSeconds) { $script:IslTime = $now.ToString('HH:mm:ss') }
                else { $script:IslTime = $now.ToString('HH:mm') }
            } catch { $script:IslTime = $now.ToString('HH:mm') }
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

        # 消息通知：接收任何来源推送；收起态未读数变化 → 铃铛与宽度重排
        if (Update-WdNotify) {
            $redraw = $true
            if (-not $script:IslGameMode -and [bool]$script:WdCfg.notify.showToast -and $script:IslState -notin @('panel', 'ai', 'otp', 'notify')) {
                $nItems = @()
                try { $nItems = Get-WdNotifyItems } catch { }
                if ($nItems.Count -gt 0) { Show-WdToast ('新消息：' + [string]$nItems[0].Title) 3200 }
            }
            if ($script:IslState -eq 'compact') {
                $oldTN = $script:IslTarget
                Update-WdIslandTarget
                if ($script:IslTarget.W -ne $oldTN.W -or $script:IslTarget.H -ne $oldTN.H) {
                    if ($script:IslTimer) { try { $script:IslTimer.Interval = 33 } catch { } }
                }
            }
        }

        # 设备状态（麦克风 / 摄像头 / 录屏 / 上传 / 多屏）变化 → 图标条与宽度
        $devSig2 = ''
        try { $devSig2 = ('{0}|{1}|{2}|{3}' -f [int]$script:WdDevStat.Mic, [int]$script:WdDevStat.Cam, [int]$script:WdDevStat.Rec, [int]$script:IslSnap.NetUp) } catch { }
        if ($devSig2 -ne $script:IslDevSig) {
            $script:IslDevSig = $devSig2
            $redraw = $true
            if ($script:IslState -eq 'compact') {
                $oldTD = $script:IslTarget
                Update-WdIslandTarget
                if ($script:IslTarget.W -ne $oldTD.W -or $script:IslTarget.H -ne $oldTD.H) {
                    if ($script:IslTimer) { try { $script:IslTimer.Interval = 33 } catch { } }
                }
            }
        }

        # 呼吸点颜色：媒体播放时缓动到封面主色，停止后缓动回主题色
        $colTgt = $script:WdTheme.Accent
        try {
            if ($script:WdMedia -and [bool]$script:WdMedia.Playing -and [string]$script:WdMedia.DominantColor) {
                $colTgt = [System.Drawing.ColorTranslator]::FromHtml([string]$script:WdMedia.DominantColor)
            }
        } catch { $colTgt = $script:WdTheme.Accent }
        $curCol = $script:IslMediaCol
        if ($curCol -eq [System.Drawing.Color]::Empty) { $curCol = $script:WdTheme.Accent }
        if ($colTgt.ToArgb() -ne $curCol.ToArgb()) {
            $nr = [int][Math]::Round($curCol.R + ($colTgt.R - $curCol.R) * 0.22)
            $ng = [int][Math]::Round($curCol.G + ($colTgt.G - $curCol.G) * 0.22)
            $nb = [int][Math]::Round($curCol.B + ($colTgt.B - $curCol.B) * 0.22)
            if ([Math]::Abs($colTgt.R - $nr) -le 2 -and [Math]::Abs($colTgt.G - $ng) -le 2 -and [Math]::Abs($colTgt.B - $nb) -le 2) { $nr = $colTgt.R; $ng = $colTgt.G; $nb = $colTgt.B }
            $script:IslMediaCol = [System.Drawing.Color]::FromArgb(255, $nr, $ng, $nb)
            $redraw = $true
        }

        # DPI / 显示器变化跟随：系统缩放或屏幕切换后 WdScale 需要重算，否则内容错位、窗口越界
        if (($now - $script:IslLastDpiCheck).TotalSeconds -ge 5) {
            $script:IslLastDpiCheck = $now
            try {
                $gg2 = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
                $ns = [Math]::Max(1.0, [Math]::Round($gg2.DpiX / 96.0, 2))
                $gg2.Dispose()
                if ($ns -ne $script:WdScale) {
                    $script:WdScale = $ns
                    $script:IslLastGeoKey = ''
                    $script:IslLastSig = ''
                    $script:IslBufW = 0      # 强制下一帧重建缓冲
                    try { [WdNative]::DestroyDib() } catch { }
                    if ($script:IslAiBox) { try { $script:IslAiBox.Font = New-WdUiFont 11.5 } catch { } }
                    Apply-WdIslandGeometry
                    Update-WdIslandFrame
                    Write-WdLog ('dpi/scale changed -> ' + $ns)
                }
            } catch { }
        }

        # 深浅模式自动切换：appearance.mode = auto 时每 30 秒检查一次时段
        $appMode = 'dark'
        try { $appMode = [string]$script:WdCfg.appearance.mode } catch { }
        if ($appMode -eq 'auto' -and (($now - $script:IslLastThemeCheck).TotalSeconds -ge 30)) {
            $script:IslLastThemeCheck = $now
            if (Update-WdThemeMode) { Invoke-WdThemeRefresh; $redraw = $true }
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
            $typing = ($script:IslAiBox -and $script:IslAiBox.Focused) -or
                      ($script:IslAiBox -and -not [string]::IsNullOrEmpty([string]$script:IslAiBox.Text) -and ([string]$script:IslAiBox.Text -ne $script:IslAiPlaceholder))
            if ((Get-WdIslandVisualRect).Contains($mp) -or $typing -or $script:AiBusy) { $script:IslOutSince = $null }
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
            if (-not (Get-WdIslandVisualRect).Contains($mp) -and -not $typing -and -not $script:AiBusy) {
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

        # 智能半透明：收起态胶囊被其他程序窗口压住时自动变半透明
        # 未勾选 Alt 模式：鼠标移上来立刻恢复不透明并可正常点击；
        # 勾选 Alt 模式（altClickWhenCovered）：被压住时始终半透明、不响应悬停/点击，只有按住 Alt 单击才激活为可用
        $altCover = Test-WdIslandAltCover
        if ([bool]$script:WdCfg.island.smartFade -and ($script:IslState -eq 'compact' -or $script:IslState -eq 'focus')) {
            if (($now - $script:IslLastCoverCheck).TotalMilliseconds -ge 320) {
                $script:IslLastCoverCheck = $now
                $tgt = 255
                $covered = $false
                $cursorIn = $false
                try {
                    # 窗口固定为最大尺寸，遮挡判定必须用当前视觉矩形（真正可见的部分）
                    $vr = New-Object System.Drawing.Rectangle(
                        ($f.Left + [int]$script:IslOffX), ($f.Top + [int]$script:IslOffY),
                        [int][Math]::Round($script:IslCur.W * $script:WdScale),
                        [int][Math]::Round($script:IslCur.H * $script:WdScale))
                    $cursorIn = $vr.Contains([System.Windows.Forms.Cursor]::Position)
                    if ($altCover) {
                        # Alt 模式：遮挡判定与鼠标位置无关；Alt 单击激活后（鼠标在胶囊上）保持不透明
                        $b = $vr
                        $covered = [WdNative]::IsCoveredByOtherApp($b.Left, $b.Top, $b.Right, $b.Bottom, [uint32]$PID, $f.Handle)
                        if ($covered) {
                            if ($script:IslAltActive -and $cursorIn) {
                                $tgt = 255
                            } else {
                                if (-not $cursorIn) { $script:IslAltActive = $false }
                                $tgt = Get-WdFadeAlpha
                            }
                        } else {
                            $script:IslAltActive = $false
                        }
                    } elseif (-not $cursorIn) {
                        $b = $vr
                        $covered = [WdNative]::IsCoveredByOtherApp($b.Left, $b.Top, $b.Right, $b.Bottom, [uint32]$PID, $f.Handle)
                        if ($covered) { $tgt = Get-WdFadeAlpha }
                    }
                } catch { }
                $script:IslPassiveCovered = [bool]($altCover -and $covered -and ($tgt -lt 255) -and -not ($script:IslAltActive -and $cursorIn))
                if ($tgt -ne $script:IslDimTarget) { $script:IslDimTarget = $tgt; $script:IslDimDirty = $true }
            }
        } else {
            $script:IslPassiveCovered = $false
            $script:IslAltActive = $false
            if ($script:IslDimTarget -ne 255) {
                $script:IslDimTarget = 255
                $script:IslDimDirty = $true
            }
        }
        if ($script:IslDimDirty) {
            $script:IslDimDirty = $false
            $script:IslLayered = ([int]$script:IslDimTarget -lt 255)
            $redraw = $true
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
        if ([bool]$script:WdCfg.optimize.autoMemory -and (Test-WdOptimizeEnabled) -and ($now - $script:IslLastAutoMemCheck).TotalSeconds -ge 5) {
            $script:IslLastAutoMemCheck = $now
            if (Test-WdAutoMemDue $script:IslSnap) { Invoke-WdAutoMem }
        }

        # 尺寸动画（缓动收敛快：约 7 帧到位；游戏 / 截图收起用更快的速率）
        $c = $script:IslCur; $t = $script:IslTarget
        $animating = $false
        if ([Math]::Abs($t.W - $c.W) -gt 0.4 -or [Math]::Abs($t.H - $c.H) -gt 0.4) {
            $animating = $true
            $fac = 0.48
            if ($script:IslGameMode -or $script:IslShotMode) { $fac = 0.74 }
            $c.W += ($t.W - $c.W) * $fac
            $c.H += ($t.H - $c.H) * $fac
            if ([Math]::Abs($t.W - $c.W) -lt 0.8) { $c.W = $t.W }
            if ([Math]::Abs($t.H - $c.H) -lt 0.8) { $c.H = $t.H }
            Apply-WdIslandGeometry
            $redraw = $true
        }

        # 自适应计时器：动画 33ms（游戏/截图 12ms）；展开态 100ms；收起态 500ms（降 CPU / 省电）
        $want = 500
        if ($animating) {
            $want = 33
            if ($script:IslGameMode -or $script:IslShotMode) { $want = 12 }
        }
        elseif ($script:IslState -eq 'panel' -or $script:IslState -eq 'ai' -or $script:IslState -eq 'toast') { $want = 100 }
        if ($script:IslTimer -and $script:IslTimer.Interval -ne $want) {
            try { $script:IslTimer.Interval = $want } catch { }
        }

        # 只有画面内容确实变化（或动画进行中）才提交新帧（空转不重画，降低 CPU）
        if (($animating -or $redraw) -and -not $script:IslHiddenFs) {
            $sig = Get-WdIslandVisualSig
            if ($animating -or $sig -ne $script:IslLastSig) {
                $script:IslLastSig = $sig
                Update-WdIslandFrame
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

    # AI 输入框放独立宿主窗口：逐像素透明分层窗口（UpdateLayeredWindow）不显示子控件，
    # 宿主窗口只在 AI 状态跟随输入槽定位显示，其余时间隐藏。
    $hf = New-Object System.Windows.Forms.Form
    $hf.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
    $hf.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
    $hf.ShowInTaskbar = $false
    $hf.TopMost = $true
    $hf.Text = 'Windynamic Input'
    $hf.BackColor = $th.Card
    $hf.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None
    $hf.MinimizeBox = $false
    $hf.MaximizeBox = $false
    $hf.Visible = $false

    $tb = New-Object System.Windows.Forms.TextBox
    $tb.BorderStyle = [System.Windows.Forms.BorderStyle]::None
    $tb.BackColor = $th.Card
    $tb.ForeColor = $th.Text
    $tb.Font = New-WdUiFont 11.5
    $tb.MaxLength = 2000
    $tb.AutoSize = $false
    $tb.Dock = [System.Windows.Forms.DockStyle]::Fill
    $tb.Text = $script:IslAiPlaceholder
    $tb.ForeColor = $th.Sub
    $tb.Add_GotFocus({
        try {
            if ($script:IslAiBox -and $script:IslAiBox.Text -eq $script:IslAiPlaceholder) {
                $script:IslAiBox.Text = ''
                $script:IslAiBox.ForeColor = $script:WdTheme.Text
            }
        } catch { }
    })
    $tb.Add_LostFocus({
        try {
            if ($script:IslAiBox -and [string]::IsNullOrWhiteSpace([string]$script:IslAiBox.Text)) {
                $script:IslAiBox.Text = $script:IslAiPlaceholder
                $script:IslAiBox.ForeColor = $script:WdTheme.Sub
            }
        } catch { }
    })
    $tb.Add_KeyDown({
        param($s, $e)
        if ($e.KeyCode -eq [System.Windows.Forms.Keys]::Enter) {
            $e.SuppressKeyPress = $true
            try { Start-WdAiQuestion } catch { }
        }
    })
    $hf.Controls.Add($tb)
    $script:IslAiHost = $hf
    $script:IslAiBox = $tb

    $f.Add_MouseMove({
        param($s, $e)
        try {
            # 被遮挡的被动半透明态：不响应悬停（不恢复不透明、不高亮按钮）
            if ($script:IslPassiveCovered) {
                if ($script:IslHover -ne '') { $script:IslHover = ''; Update-WdIslandFrame }
                return
            }
            $hit = Get-WdHit ($e.X - [int]$script:IslOffX) ($e.Y - [int]$script:IslOffY)
            if ($hit -ne $script:IslHover) { $script:IslHover = $hit; Update-WdIslandFrame }
            # 鼠标移到半透明的胶囊上：立刻恢复不透明（勾选 Alt 模式时不自动恢复，必须 Alt 单击）
            if (-not (Test-WdIslandAltCover)) {
                if ($script:IslLayered -and $script:IslDimTarget -lt 255) {
                    $script:IslDimTarget = 255
                    $script:IslDimDirty = $false
                    $script:IslLayered = $false
                    Update-WdIslandFrame
                }
            }
        } catch { }
    })
    $f.Add_MouseClick({
        param($s, $e)
        try {
            if ($e.Button -ne [System.Windows.Forms.MouseButtons]::Left) { return }
            # Alt 模式：被遮挡的半透明状态下，未按 Alt 的点击一律忽略；按住 Alt 单击 → 激活为可用
            if ($script:IslPassiveCovered -and (Test-WdIslandAltCover)) {
                $altDown = $false
                try {
                    if ((Initialize-WdNative) -and ('WdNative' -as [type])) { $altDown = ((([int][WdNative]::GetAsyncKeyState(0x12)) -band 0x8000) -ne 0) }
                } catch { }
                if (-not $altDown) { $altDown = (([System.Windows.Forms.Control]::ModifierKeys -band [System.Windows.Forms.Keys]::Alt) -ne 0) }
                if (-not $altDown) { return }
                Activate-WdIslandFromCover
            }
            Invoke-WdIslandClick ($e.X - [int]$script:IslOffX) ($e.Y - [int]$script:IslOffY)
        } catch { Write-WdLog ("click: " + $_.Exception.Message) }
    })

    $script:IslForm = $f
    $initW = 306.0; $initH = 44.0
    if (Test-WdIslandMiniMode) { $initW = $script:IslWMini; $initH = $script:IslHMini }
    $script:IslCur = @{ W = $initW; H = $initH }
    $script:IslTarget = @{ W = $initW; H = $initH }
    $script:IslState = 'compact'
    $script:IslPassiveCovered = $false
    $script:IslAltActive = $false
    $script:IslHiddenFs = $false
    $script:IslGameMode = $false
    $script:IslShotMode = $false
    $script:IslMediaCol = [System.Drawing.Color]::Empty
    $script:IslDevSig = ''
    $script:IslNotifySig = ''
    $script:IslLastThemeCheck = [DateTime]::MinValue
    $script:IslLastDpiCheck = [DateTime]::MinValue
    $script:IslLastUlwErrAt = [DateTime]::MinValue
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
    $script:IslFrames = 0
    Apply-WdIslandGeometry

    # 逐像素透明分层窗口：Show 之前设好 WS_EX_LAYERED（0x80000）| WS_EX_TOOLWINDOW（0x80），
    # 之后每一帧由 Update-WdIslandFrame 用 UpdateLayeredWindow 整帧原子提交（不走 WM_PAINT / 擦背景 / 色键 / Region）
    try {
        if ((Initialize-WdNative) -and ('WdNative' -as [type])) {
            $hh = $f.Handle
            $ex = [WdNative]::GetWindowLong($hh, -20)
            $newEx = $ex -bor 0x80 -bor 0x80000
            if ($newEx -ne $ex) { [void][WdNative]::SetWindowLong($hh, -20, $newEx) }
        }
    } catch { Write-WdLog ("island layered: " + $_.Exception.Message) }

    # 先提交首帧再显示：窗口一出现就是完整画面，不会闪出空白/黑底
    Update-WdIslandFrame
    $f.Show()
    try { $hf.Owner = $f } catch { }
    Set-WdFormCueBanner $tb '问我任何事…  Enter 发送'
    Update-WdIslandFrame

    if (-not $script:IslTimer) {
        $script:IslTimer = New-Object System.Windows.Forms.Timer
        $script:IslTimer.Interval = 500
        $script:IslTimer.Add_Tick({ Update-WdIsland })
    }
    $script:IslTimer.Start()
}

function Stop-WdIsland {
    Stop-WdGlow -Immediate $true
    try { if ($script:IslTimer) { $script:IslTimer.Stop(); $script:IslTimer.Dispose() } } catch { }
    $script:IslTimer = $null
    try { if ($script:IslAiHost -and -not $script:IslAiHost.IsDisposed) { $script:IslAiHost.Close(); $script:IslAiHost.Dispose() } } catch { }
    $script:IslAiHost = $null
    $script:IslAiBox = $null
    try { if ($script:IslForm -and -not $script:IslForm.IsDisposed) { $script:IslForm.Close(); $script:IslForm.Dispose() } } catch { }
    try { if ($script:IslSettingsTimer) { $script:IslSettingsTimer.Stop(); $script:IslSettingsTimer.Dispose() } } catch { }
    $script:IslSettingsTimer = $null
    $script:IslForm = $null
    $script:IslHiddenFs = $false
    $script:IslGameMode = $false
    $script:IslShotMode = $false
    $script:IslMediaCol = [System.Drawing.Color]::Empty
    $script:IslDimTarget = 255
    $script:IslLayered = $false
    $script:IslDimDirty = $false
    $script:IslPassiveCovered = $false
    $script:IslAltActive = $false
    $script:IslLastGeoKey = ''
    $script:IslLastSig = ''
    $script:IslLastClipCheck = $null
    $script:IslFrames = 0
    $script:IslToast = ''
    $script:IslToastUntil = [DateTime]::MinValue
    $script:IslToastW = 400.0
    $script:IslHover = ''
    $script:IslOutSince = $null
    $script:IslCompactAlt = $false
    $script:IslState = 'compact'
    $script:IslCur = @{ W = 306.0; H = 44.0 }
    $script:IslTarget = @{ W = 306.0; H = 44.0 }
    $script:IslLastMediaSig = ''
    $script:IslLastRefresh = [DateTime]::MinValue
    $script:IslLastUlwErrAt = [DateTime]::MinValue
    $script:IslLastFsCheck = [DateTime]::MinValue
    $script:IslLastCoverCheck = [DateTime]::MinValue
    $script:IslLastTopCheck = [DateTime]::MinValue
    try { if ($script:IslBufG) { $script:IslBufG.Dispose() } } catch { }
    try { if ($script:IslBuf) { $script:IslBuf.Dispose() } } catch { }
    $script:IslBufG = $null; $script:IslBuf = $null; $script:IslBufW = 0; $script:IslBufH = 0
    try { if ($script:IslClipRegion) { $script:IslClipRegion.Dispose() } } catch { }
    try { if ($script:IslClearBrush) { $script:IslClearBrush.Dispose() } } catch { }
    $script:IslClipRegion = $null; $script:IslClipKey = ''; $script:IslClearBrush = $null
    try { if ((Initialize-WdNative) -and ('WdNative' -as [type])) { [WdNative]::DestroyDib() } } catch { }
}

function Show-WdIslandPanel {
    if (-not $script:IslForm -or $script:IslForm.IsDisposed) { Start-WdIsland }
    if ($script:IslHiddenFs) { $script:IslHiddenFs = $false; try { $script:IslForm.Show() } catch { } }
    Set-WdIslandState 'panel'
}
