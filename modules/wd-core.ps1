#requires -Version 5.1
# Windynamic core module (dot-sourced): paths, config, theme, drawing helpers, native helpers.

if (-not $script:WdRoot) { $script:WdRoot = Split-Path -Parent $PSScriptRoot }

$script:WdVersion = '2027.0102.1437'   # 版本号 = 构建时间（年.月日.时分），用于更新比对
$script:WdLogFile = Join-Path $script:WdRoot 'logs\windynamic.log'

# ---------- logging ----------
$script:WdUtf8NoBom = New-Object System.Text.UTF8Encoding($false)
function Write-WdLog {
    param([string]$Message)
    try {
        $dir = Split-Path -Parent $script:WdLogFile
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        # 日志轮转：超过 1 MB 归档为 .old（只保留 1 份），长期运行不会无限膨胀
        try {
            $fi = Get-Item -LiteralPath $script:WdLogFile -ErrorAction Stop
            if ($fi.Length -gt 1048576) {
                $old = $script:WdLogFile + '.old'
                if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue }
                Move-Item -LiteralPath $script:WdLogFile -Destination $old -Force -ErrorAction SilentlyContinue
            }
        } catch { }
        # 直接写文件，避免 Add-Content 的管道与 BOM 开销
        $line = ("{0} {1}`r`n" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message)
        [System.IO.File]::AppendAllText($script:WdLogFile, $line, $script:WdUtf8NoBom)
    } catch { }
}

# ---------- config ----------
function ConvertTo-WdHashtable {
    param($InputObject)
    if ($null -eq $InputObject) { return $null }
    if ($InputObject -is [System.Management.Automation.PSCustomObject]) {
        $h = @{}
        foreach ($p in $InputObject.PSObject.Properties) { $h[$p.Name] = ConvertTo-WdHashtable $p.Value }
        return $h
    }
    if ($InputObject -is [System.Collections.IDictionary]) {
        $h = @{}
        foreach ($k in @($InputObject.Keys)) { $h[$k] = ConvertTo-WdHashtable $InputObject[$k] }
        return $h
    }
    if (($InputObject -is [System.Collections.IList]) -and ($InputObject -isnot [string])) {
        $list = New-Object System.Collections.ArrayList
        foreach ($i in $InputObject) { [void]$list.Add((ConvertTo-WdHashtable $i)) }
        return ,$list.ToArray()
    }
    return $InputObject
}

function Merge-WdConfig {
    param([hashtable]$Default, $Override)
    $out = @{}
    foreach ($k in @($Default.Keys)) { $out[$k] = $Default[$k] }
    if ($Override -is [hashtable]) {
        foreach ($k in @($Override.Keys)) {
            if ($out.ContainsKey($k) -and ($out[$k] -is [hashtable]) -and ($Override[$k] -is [hashtable])) {
                $out[$k] = Merge-WdConfig $out[$k] $Override[$k]
            } else {
                $out[$k] = $Override[$k]
            }
        }
    }
    return $out
}

function Get-WdArch {
    # 进程实际架构：ARM64 机器上 x64 模拟进程返回 AMD64，原生 ARM64 进程返回 ARM64
    $arch = [string]$env:PROCESSOR_ARCHITECTURE
    if ([string]$env:PROCESSOR_ARCHITEW6432) { $arch = [string]$env:PROCESSOR_ARCHITEW6432 }
    if (-not $arch) { $arch = 'AMD64' }
    return $arch.ToUpperInvariant()
}

function Test-WdArm64 {
    return ((Get-WdArch) -eq 'ARM64')
}

function Get-WdDefaultConfig {
    return @{
        theme = 'cyan'
        island = @{
            enabled = $true
            topMargin = 10
            position = 'top'              # top | bottom
            mode = 'normal'               # normal 标准 | mini 小灵动岛（不显示时间/系统状态，仅播放媒体与来消息时展开）
            autoCollapseMs = 200          # 鼠标离开展开区域 200ms 自动缩回（用户口径：离开即缩回，不再设收起按钮）
            compactCycle = $true          # 收起态在 CPU/内存 与 网速 之间轮播
            autoHideFullscreen = $true    # 全屏应用（游戏/视频）时自动收起为顶部小胶囊，并隐藏小组件
            smartFade = $true             # 收起态胶囊被其他窗口遮挡时自动变半透明
            fadeAlpha = 150               # 被遮挡时的透明度（0-255）
            altClickWhenCovered = $true   # 被遮挡时保持半透明；按住 Alt 单击灵动岛才恢复使用（否则不响应）
            showSeconds = $false          # 灵动岛时间显示到秒（HH:mm:ss）
        }
        widgets = @{
            enabled = $true
            x = -1
            y = -1
            showClock = $true             # 时钟与日期
            showCpu = $true               # CPU 占用条
            showMem = $true               # 内存占用条
            showDisk = $true              # 磁盘占用条
            showNet = $true               # 实时网速
            showBattery = $true           # 电池徽标
        }
        appearance = @{
            mode = 'dark'                 # 深色 dark / 浅色 light / 自动 auto（按时间切换）
        }
        notify = @{
            enabled = $true               # 消息通知总开关
            httpEnabled = $true           # 本机 HTTP 推送监听
            imWatch = $true               # Windows 通知中心全量同步（含应用名与正文，覆盖微信/QQ/钉钉等所有系统通知）
            port = 27132                  # 监听端口（仅 127.0.0.1）
            showToast = $true             # 收到消息时灵动岛弹提示
            maxItems = 20                 # 列表最多保留条数
        }
        ai = @{
            enabled = $true               # AI 助手服务总开关
            baseUrl = 'https://api.openai.com/v1'
            apiKey = ''
            model = 'gpt-4o-mini'
            systemPrompt = '你是 Windynamic 桌面助手，回答简洁、直接、可执行，全部用中文。'
            maxTurns = 6
            glow = $true                  # AI 对话时屏幕四周流光特效
            historyEnabled = $true        # 本地保存 AI 对话历史到 config\ai-history.json
            historyMax = 40               # 历史会话最多保留条数（超出丢弃最旧）
            agent = $true                 # 允许 AI 调用工具：鼠标/键盘/打开程序/打开网址/系统操作
            vision = $true                # 允许 AI 看屏幕（需要模型支持图片输入，如 gpt-4o-mini / qwen-vl / glm-4v）
            maxToolRounds = 4             # 单次提问最多连续执行工具的轮数
            toolDelayMs = 220             # 连续键鼠动作之间的间隔毫秒
        }
        focus = @{
            minutes = 25
        }
        hotkeys = @{
            enabled = $true
            bindings = @{
                Panel = 'Ctrl+Alt+I'
                Ai = 'Ctrl+Alt+Space'
                AiDock = 'Win+Shift+W'
                Optimize = 'Ctrl+Alt+O'
                Focus = 'Ctrl+Alt+F'
            }
        }
        update = @{
            enabled = $true
            repo = 'MC-Creator-Jerry/Windynamic'
            checkOnStart = $true
        }
        otp = @{
            enabled = $true              # 验证码助手总开关
            clipboard = $true            # 剪贴板自动识别验证码
            httpEnabled = $true          # 本机 HTTP 推送监听（手机短信转发 App 可推送）
            httpPort = 27131             # 监听端口（仅 127.0.0.1）
            imapEnabled = $false         # 邮箱验证码轮询（IMAP）
            imapHost = 'imap.qq.com'     # IMAP 服务器（QQ邮箱 imap.qq.com / 163 imap.163.com）
            imapPort = 993
            imapUser = ''                # 邮箱地址
            imapPass = ''                # IMAP 授权码（不是登录密码）
            imapIntervalSec = 60         # 轮询间隔秒
            maxItems = 8                 # 列表最多保留条数
        }
        optimize = @{
            enabled = $true               # 系统优化服务总开关
            clearTemp = $true
            browserCache = $true
            thumbCache = $true
            emptyRecycleBin = $false
            releaseMemory = $true
            autoMemory = $false
        }
    }
}

function Get-WdConfig {
    $cfg = Get-WdDefaultConfig
    $path = Join-Path $script:WdRoot 'config\settings.json'
    $bak = $path + '.bak'
    if (Test-Path -LiteralPath $path) {
        try {
            $raw = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            $cfg = Merge-WdConfig $cfg (ConvertTo-WdHashtable $raw)
        } catch {
            # 主配置损坏：尝试从 .bak 恢复（上一次成功保存的副本），并把损坏文件改名留证
            Write-WdLog ("config read failed: " + $_.Exception.Message)
            if (Test-Path -LiteralPath $bak) {
                try {
                    $raw2 = Get-Content -LiteralPath $bak -Raw -Encoding UTF8 | ConvertFrom-Json
                    $cfg = Merge-WdConfig $cfg (ConvertTo-WdHashtable $raw2)
                    try {
                        $bad = $path + '.bad'
                        if (Test-Path -LiteralPath $bad) { Remove-Item -LiteralPath $bad -Force -ErrorAction SilentlyContinue }
                        Move-Item -LiteralPath $path -Destination $bad -Force
                        Copy-Item -LiteralPath $bak -Destination $path -Force
                        Write-WdLog 'config restored from settings.json.bak'
                    } catch { }
                } catch {
                    Write-WdLog ("config bak restore failed: " + $_.Exception.Message)
                }
            }
        }
    }
    return $cfg
}

function Save-WdConfig {
    # 原子写：先写临时文件再替换，进程被杀/断电不会留下半截 JSON；
    # 保存成功前把旧文件复制为 .bak，供读取失败时自愈。
    param([hashtable]$Config)
    $path = Join-Path $script:WdRoot 'config\settings.json'
    $dir = Split-Path -Parent $path
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $json = $Config | ConvertTo-Json -Depth 8
    $tmp = $path + '.tmp'
    [System.IO.File]::WriteAllText($tmp, $json, $script:WdUtf8NoBom)
    try {
        if (Test-Path -LiteralPath $path) { Copy-Item -LiteralPath $path -Destination ($path + '.bak') -Force }
        Move-Item -LiteralPath $tmp -Destination $path -Force
    } catch {
        try { if (Test-Path -LiteralPath $tmp) { Move-Item -LiteralPath $tmp -Destination $path -Force } } catch { }
        throw
    }
}

# ---------- AI presets ----------
function Get-WdAiPresets {
    return @(
        @{ Name = 'DeepSeek（深度求索）'; BaseUrl = 'https://api.deepseek.com/v1';       Model = 'deepseek-chat' }
        @{ Name = '通义千问（DashScope）'; BaseUrl = 'https://dashscope.aliyuncs.com/compatible-mode/v1'; Model = 'qwen-plus' }
        @{ Name = 'Kimi（月之暗面）';     BaseUrl = 'https://api.moonshot.cn/v1';        Model = 'moonshot-v1-8k' }
        @{ Name = '智谱 GLM';             BaseUrl = 'https://open.bigmodel.cn/api/paas/v4'; Model = 'glm-4-flash' }
        @{ Name = 'OpenAI';               BaseUrl = 'https://api.openai.com/v1';        Model = 'gpt-4o-mini' }
    )
}

# ---------- theme ----------
function Convert-WdHexColor {
    param([string]$Hex, [int]$Alpha = 255)
    try {
        $c = [System.Drawing.ColorTranslator]::FromHtml($Hex)
        return [System.Drawing.Color]::FromArgb($Alpha, $c.R, $c.G, $c.B)
    } catch {
        return [System.Drawing.Color]::FromArgb($Alpha, 56, 189, 248)
    }
}

function Get-WdTheme {
    param([string]$Name = 'cyan', [switch]$Light)
    $palettes = @{
        cyan    = @{ Accent = '#38BDF8'; Accent2 = '#6366F1' }
        violet  = @{ Accent = '#A78BFA'; Accent2 = '#6366F1' }
        amber   = @{ Accent = '#FBBF24'; Accent2 = '#F97316' }
        emerald = @{ Accent = '#34D399'; Accent2 = '#0EA5E9' }
    }
    $p = $palettes[$Name]
    if (-not $p) { $p = $palettes['cyan'] }
    if ($Light) {
        # 浅色模式：浅底深字，强调色不变；Good/Warn/Danger 加深以保证浅底可读
        return @{
            Accent    = (Convert-WdHexColor $p.Accent)
            Accent2   = (Convert-WdHexColor $p.Accent2)
            AccentDim = (Convert-WdHexColor $p.Accent 110)
            BgTop     = [System.Drawing.Color]::FromArgb(255, 245, 248, 253)
            BgBottom  = [System.Drawing.Color]::FromArgb(255, 224, 231, 243)
            Card      = [System.Drawing.Color]::FromArgb(255, 255, 255, 255)
            Text      = [System.Drawing.Color]::FromArgb(255, 22, 32, 51)
            Sub       = [System.Drawing.Color]::FromArgb(255, 96, 112, 140)
            Track     = [System.Drawing.Color]::FromArgb(255, 213, 221, 236)
            Border    = [System.Drawing.Color]::FromArgb(255, 184, 196, 218)
            Btn       = [System.Drawing.Color]::FromArgb(255, 240, 244, 252)
            BtnHover  = [System.Drawing.Color]::FromArgb(255, 221, 230, 246)
            Good      = (Convert-WdHexColor '#0E9F6E')
            Warn      = (Convert-WdHexColor '#B45309')
            Danger    = (Convert-WdHexColor '#DC2626')
        }
    }
    return @{
        Accent    = (Convert-WdHexColor $p.Accent)
        Accent2   = (Convert-WdHexColor $p.Accent2)
        AccentDim = (Convert-WdHexColor $p.Accent 110)
        BgTop     = [System.Drawing.Color]::FromArgb(255, 17, 23, 38)
        BgBottom  = [System.Drawing.Color]::FromArgb(255, 8, 11, 20)
        Card      = [System.Drawing.Color]::FromArgb(255, 26, 33, 52)
        Text      = [System.Drawing.Color]::FromArgb(255, 248, 250, 252)
        Sub       = [System.Drawing.Color]::FromArgb(255, 148, 163, 184)
        Track     = [System.Drawing.Color]::FromArgb(255, 36, 46, 70)
        Border    = [System.Drawing.Color]::FromArgb(255, 46, 58, 88)
        Btn       = [System.Drawing.Color]::FromArgb(255, 27, 36, 56)
        BtnHover  = [System.Drawing.Color]::FromArgb(255, 40, 54, 86)
        Good      = [System.Drawing.Color]::FromArgb(255, 52, 211, 153)
        Warn      = [System.Drawing.Color]::FromArgb(255, 251, 191, 36)
        Danger    = [System.Drawing.Color]::FromArgb(255, 248, 113, 113)
    }
}

# 深浅模式解析：dark/light 固定；auto 按时间段（8:00-19:00 浅色，其余深色）。
# 返回 $true 表示浅色状态发生了切换（调用方应刷新各窗口颜色）。
function Update-WdThemeMode {
    $mode = 'dark'
    try { $mode = [string]$script:WdCfg.appearance.mode } catch { }
    if ($mode -notin @('dark', 'light', 'auto')) { $mode = 'dark' }
    $light = $false
    if ($mode -eq 'light') { $light = $true }
    elseif ($mode -eq 'auto') {
        $h = [int](Get-Date).Hour
        $light = ($h -ge 8 -and $h -lt 19)
    }
    $prev = $script:WdThemeIsLight
    $script:WdThemeIsLight = $light
    $script:WdTheme = Get-WdTheme ([string]$script:WdCfg.theme) -Light:$light
    return ($light -ne $prev)
}
$script:WdThemeIsLight = $false

# ---------- drawing helpers ----------
function New-WdRoundRectPath {
    param([single]$X, [single]$Y, [single]$W, [single]$H, [single]$R)
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    if ($W -lt 1) { $W = 1 }
    if ($H -lt 1) { $H = 1 }
    if ($R -le 0.01) {
        $p.AddRectangle((New-Object System.Drawing.RectangleF($X, $Y, $W, $H)))
        return $p
    }
    $d = $R * 2
    if ($d -gt $W) { $d = $W }
    if ($d -gt $H) { $d = $H }
    $p.AddArc($X, $Y, $d, $d, 180, 90)
    $p.AddArc($X + $W - $d, $Y, $d, $d, 270, 90)
    $p.AddArc($X + $W - $d, $Y + $H - $d, $d, $d, 0, 90)
    $p.AddArc($X, $Y + $H - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}

# StringFormat 按 (对齐/换行) 复用，避免动画帧里反复创建 GDI 对象；进程生命周期内常驻
$script:WdStringFormats = @{}
function Get-WdStringFormat {
    param([string]$HAlign = 'Near', [string]$VAlign = 'Center', [bool]$Wrap = $false, [bool]$NoTrim = $false)
    $key = $HAlign + '|' + $VAlign + '|' + $(if ($Wrap) { '1' } else { '0' }) + '|' + $(if ($NoTrim) { '1' } else { '0' })
    $cached = $script:WdStringFormats[$key]
    if ($cached) { return $cached }
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::$HAlign
    $sf.LineAlignment = [System.Drawing.StringAlignment]::$VAlign
    $sf.Trimming = $(if ($NoTrim) { [System.Drawing.StringTrimming]::None } else { [System.Drawing.StringTrimming]::EllipsisCharacter })
    $sf.FormatFlags = $(if ($Wrap) { [System.Drawing.StringFormatFlags]::LineLimit } else { [System.Drawing.StringFormatFlags]::NoWrap })
    $script:WdStringFormats[$key] = $sf
    return $sf
}

function Draw-WdText {
    param(
        $Graphics, [string]$Text, $Font, $Brush,
        [single]$X, [single]$Y, [single]$W, [single]$H,
        [string]$HAlign = 'Near', [string]$VAlign = 'Center', [bool]$Wrap = $false
    )
    $sf = Get-WdStringFormat $HAlign $VAlign $Wrap
    $rf = New-Object System.Drawing.RectangleF($X, $Y, $W, $H)
    $Graphics.DrawString($Text, $Font, $Brush, $rf, $sf)
}

function New-WdUiFont {
    # 给原生控件（TextBox 等）用：字号按当前 DPI 缩放，和自绘层视觉一致
    param([single]$Size, [string]$Style = 'Regular')
    $sc = 1.0
    if ($script:WdScale) { $sc = [double]$script:WdScale }
    try {
        return (New-Object System.Drawing.Font('Microsoft YaHei UI', [single]($Size * 1.3333333 * $sc), [System.Drawing.FontStyle]::$Style, [System.Drawing.GraphicsUnit]::Pixel))
    } catch {
        return (New-WdFont $Size $Style)
    }
}

$script:WdMeasureG = $null
$script:WdMeasureBmp = $null
$script:WdMeasureFonts = @{}
$script:WdMeasureCache = @{}
function Get-WdMeasureFont {
    param([single]$Size, [string]$Style = 'Regular')
    $key = ('{0:0.##}|{1}' -f $Size, $Style)
    $f = $script:WdMeasureFonts[$key]
    if (-not $f) {
        $f = New-WdFont $Size $Style
        $script:WdMeasureFonts[$key] = $f
    }
    return $f
}
function Get-WdTextWidth {
    # 复用常驻测量位图 + 字体池 + 有界文本宽度缓存，动画帧里不再新建/销毁 GDI 对象
    param([string]$Text, [single]$Size = 12, [string]$Style = 'Regular')
    try {
        $s = [string]$Text
        if (-not $script:WdMeasureG) {
            $script:WdMeasureBmp = New-Object System.Drawing.Bitmap(8, 8)
            $script:WdMeasureG = [System.Drawing.Graphics]::FromImage($script:WdMeasureBmp)
        }
        $key = ('{0:0.##}|{1}|{2}' -f $Size, $Style, $s)
        $hit = $script:WdMeasureCache[$key]
        if ($null -ne $hit) { return [double]$hit }
        $w = [double]$script:WdMeasureG.MeasureString($s, (Get-WdMeasureFont $Size $Style)).Width
        if ($script:WdMeasureCache.Count -ge 512) { $script:WdMeasureCache.Clear() }
        $script:WdMeasureCache[$key] = $w
        return $w
    } catch { return 0.0 }
}

function Draw-WdGradBar {
    # 圆角渐变进度条（灵动岛 / 小组件共用）
    param($G, [single]$X, [single]$Y, [single]$W, [single]$H, [int]$Pct, $ColorA, $ColorB)
    if ($W -lt 2) { return }
    $th = $script:WdTheme
    $tp = New-WdRoundRectPath $X $Y $W $H ($H / 2.0)
    $tb = New-Object System.Drawing.SolidBrush($th.Track)
    $G.FillPath($tb, $tp); $tb.Dispose(); $tp.Dispose()
    if ($Pct -lt 1) { $Pct = 1 }
    if ($Pct -gt 100) { $Pct = 100 }
    $fw = $W * $Pct / 100.0
    if ($fw -lt $H) { $fw = $H }
    $fp = New-WdRoundRectPath $X $Y $fw $H ($H / 2.0)
    $r = New-Object System.Drawing.RectangleF($X, $Y, $fw, $H)
    $lg = New-Object System.Drawing.Drawing2D.LinearGradientBrush($r, $ColorA, $ColorB, [System.Drawing.Drawing2D.LinearGradientMode]::Horizontal)
    $G.FillPath($lg, $fp); $lg.Dispose(); $fp.Dispose()
}

function Draw-WdCard {
    # 圆角卡片底：填充 + 细描边
    param($G, [single]$X, [single]$Y, [single]$W, [single]$H, [single]$R, $Fill, $Border, [int]$BorderAlpha = 255)
    $p = New-WdRoundRectPath $X $Y $W $H $R
    $b = New-Object System.Drawing.SolidBrush($Fill)
    $G.FillPath($b, $p); $b.Dispose()
    if ($Border) {
        $bc = [System.Drawing.Color]::FromArgb($BorderAlpha, $Border.R, $Border.G, $Border.B)
        $pen = New-Object System.Drawing.Pen($bc, 1)
        $G.DrawPath($pen, $p); $pen.Dispose()
    }
    $p.Dispose()
}

function Get-WdWrappedTextHeight {
    param($Graphics, [string]$Text, $Font, [single]$Width)
    if ([string]::IsNullOrEmpty($Text)) { return 0.0 }
    if ($Width -lt 8) { $Width = 8 }
    try {
        $sf = Get-WdStringFormat 'Near' 'Near' $true $true
        $sz = $Graphics.MeasureString($Text, $Font, (New-Object System.Drawing.SizeF($Width, 20000.0)), $sf)
        return [double]$sz.Height
    } catch {
        return 0.0
    }
}

function Set-WdFormCueBanner {
    # 给 TextBox 加占位提示文字（EM_SETCUEBANNER，需窗口句柄已创建）
    param($TextBox, [string]$Text)
    try {
        if ($TextBox -and $TextBox.IsHandleCreated -and ('WdNative' -as [type])) {
            [void][WdNative]::SetCueBanner($TextBox.Handle, $Text)
        }
    } catch { }
}

function Set-WdDarkTitleBar {
    param($Form)
    try {
        if ($Form -and $Form.IsHandleCreated -and ('WdNative' -as [type])) {
            # 浅色模式用浅色标题栏（DWMWA_USE_IMMERSIVE_DARK_MODE = 20，0 表示浅色）
            $dark = 1
            try { if ($script:WdThemeIsLight) { $dark = 0 } } catch { }
            [void][WdNative]::SetDarkTitleBar($Form.Handle, $dark)
        }
    } catch { }
}

$script:WdDoubleBufferedProp = $null
function Enable-WdDoubleBuffered {
    # DoubleBuffered 是 Control 的 protected 属性，脚本里 $f.DoubleBuffered = $true 会被静默拒绝；
    # 必须通过反射设置，否则窗口每次失效都会先擦成纯背景色再重绘，出现闪白/闪黑帧。
    param($Form)
    try {
        if (-not $script:WdDoubleBufferedProp) {
            $flags = [System.Reflection.BindingFlags]'Instance,NonPublic'
            $script:WdDoubleBufferedProp = [System.Windows.Forms.Control].GetProperty('DoubleBuffered', $flags)
        }
        $script:WdDoubleBufferedProp.SetValue($Form, $true, $null)
        return [bool]$script:WdDoubleBufferedProp.GetValue($Form, $null)
    } catch {
        Write-WdLog ("double buffer failed: " + $_.Exception.Message)
        return $false
    }
}

function New-WdFont {
    param([single]$Size, [string]$Style = 'Regular')
    $fs = [System.Drawing.FontStyle]::$Style
    # 统一用像素单位（1pt = 96/72 px）：自绘层已用 ScaleTransform 按 DPI 缩放，
    # 若用 Point 单位，系统在高 DPI 下会再放大一次，导致面板/小组件文字溢出。
    return (New-Object System.Drawing.Font('Microsoft YaHei UI', [single]($Size * 1.3333333), $fs, [System.Drawing.GraphicsUnit]::Pixel))
}

function New-WdIconFont {
    # Segoe MDL2 Assets：Windows 10/11 自带图标字体（播放/暂停/歌名/复制等）
    param([single]$Size = 10)
    try {
        return (New-Object System.Drawing.Font('Segoe MDL2 Assets', [single]($Size * 1.3333333), [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel))
    } catch {
        return (New-WdFont $Size)
    }
}

function Get-WdGlyph {
    param([string]$Name)
    switch ($Name) {
        'play'     { return [string][char]0xE768 }
        'pause'    { return [string][char]0xE769 }
        'prev'     { return [string][char]0xE892 }
        'next'     { return [string][char]0xE893 }
        'copy'     { return [string][char]0xE8C8 }
        'music'    { return [string][char]0xE8D6 }
        'battery'  { return [string][char]0xE83F }
        'timer'    { return [string][char]0xE823 }
        'new'      { return [string][char]0xE710 }
        'history'  { return [string][char]0xE81C }
        'mic'      { return [string][char]0xE720 }   # 麦克风
        'camera'   { return [string][char]0xE722 }   # 摄像头
        'send'     { return [string][char]0xE724 }   # 发送（纸飞机）
        'monitor'  { return [string][char]0xE7F4 }   # 显示器
        'bell'     { return [string][char]0xE7E7 }   # 通知中心（消息铃铛）
    }
    return ''
}

function Get-WdUptimeText {
    param([TimeSpan]$Span)
    if ($Span.TotalMinutes -lt 1) { return '不到 1 分钟' }
    if ($Span.TotalHours -lt 1) { return ('{0} 分钟' -f [int]$Span.TotalMinutes) }
    if ($Span.TotalDays -lt 1) { return ('{0} 小时 {1} 分' -f [int]$Span.TotalHours, $Span.Minutes) }
    return ('{0} 天 {1} 小时' -f [int]$Span.TotalDays, $Span.Hours)
}

function Format-WdSpeed {
    # 输入 Bytes/s，输出紧凑网速文本
    param([double]$BytesPerSec)
    if ($BytesPerSec -lt 0) { $BytesPerSec = 0 }
    if ($BytesPerSec -lt 1024) { return ('{0} B/s' -f [int]$BytesPerSec) }
    $kb = $BytesPerSec / 1024.0
    if ($kb -lt 10) { return ('{0:N1} KB/s' -f $kb) }
    if ($kb -lt 1000) { return ('{0} KB/s' -f [int][Math]::Round($kb)) }
    return ('{0:N1} MB/s' -f ($kb / 1024.0))
}

function Format-WdNetLine {
    param($Snap)
    if (-not $Snap) { return '' }
    return ('↑ {0}  ↓ {1}' -f (Format-WdSpeed ([double]$Snap.NetUp)), (Format-WdSpeed ([double]$Snap.NetDown)))
}

# ---------- native helpers ----------
$script:WdNativeReady = $false
function Initialize-WdNative {
    if ($script:WdNativeReady) { return $true }
    if ('WdNative' -as [type]) { $script:WdNativeReady = $true; return $true }
    try {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class WdNative {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct MONITORINFO { public int cbSize; public RECT rcMonitor; public RECT rcWork; public uint dwFlags; }
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("psapi.dll")] public static extern bool EmptyWorkingSet(IntPtr hProcess);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);
    [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);
    [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr hWnd, int id);
    [DllImport("user32.dll")] public static extern IntPtr MonitorFromWindow(IntPtr hwnd, uint flags);
    [DllImport("user32.dll")] public static extern bool GetMonitorInfo(IntPtr hMonitor, ref MONITORINFO lpmi);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);
    [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr hWnd, uint msg, IntPtr wParam, string lParam);
    [DllImport("user32.dll")] public static extern bool ReleaseCapture();
    [DllImport("user32.dll")] public static extern bool RedrawWindow(IntPtr hWnd, IntPtr lprcUpdate, IntPtr hrgnUpdate, uint flags);
    [DllImport("gdi32.dll")] public static extern IntPtr CreateRoundRectRgn(int x1, int y1, int x2, int y2, int w, int h);
    [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr hWnd, IntPtr hRgn, bool bRedraw);
    [DllImport("user32.dll")] public static extern bool SetLayeredWindowAttributes(IntPtr hwnd, uint crKey, byte bAlpha, uint dwFlags);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc cb, IntPtr lParam);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr hWnd, int attr, out int val, int size);
    [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hWnd, int attr, ref int val, int size);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
    [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
    [DllImport("user32.dll")] public static extern void mouse_event(uint flags, uint dx, uint dy, uint data, UIntPtr extra);
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint code, uint mapType);
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vKey);

    // 前台进程名（小写）：用于区分截图工具的全屏遮罩与真正的游戏全屏
    public static string GetForegroundProcessName() {
        try {
            IntPtr h = GetForegroundWindow();
            if (h == IntPtr.Zero) return "";
            uint pid;
            GetWindowThreadProcessId(h, out pid);
            if (pid == 0) return "";
            using (var p = System.Diagnostics.Process.GetProcessById((int)pid)) {
                return (p.ProcessName ?? "").ToLowerInvariant();
            }
        } catch { return ""; }
    }

    public static bool IsFullscreenWindow(IntPtr hWnd, IntPtr exclude) {
        if (hWnd == IntPtr.Zero || hWnd == exclude) return false;
        RECT r;
        if (!GetWindowRect(hWnd, out r)) return false;
        IntPtr mon = MonitorFromWindow(hWnd, 2);
        if (mon == IntPtr.Zero) return false;
        MONITORINFO mi = new MONITORINFO();
        mi.cbSize = Marshal.SizeOf(typeof(MONITORINFO));
        if (!GetMonitorInfo(mon, ref mi)) return false;
        RECT m = mi.rcMonitor;
        return (r.Left <= m.Left && r.Top <= m.Top && r.Right >= m.Right && r.Bottom >= m.Bottom);
    }
    static string ClassOf(IntPtr h) {
        StringBuilder sb = new StringBuilder(128);
        try { GetClassName(h, sb, sb.Capacity); } catch { }
        return sb.ToString();
    }
    static bool IsShellClass(string cls) {
        if (string.IsNullOrEmpty(cls)) return true;
        switch (cls) {
            case "Progman": case "WorkerW": case "Shell_TrayWnd": case "Shell_SecondaryTrayWnd":
            case "Windows.UI.Core.CoreWindow": case "ApplicationManager_ImmersiveShellWindow":
            case "MultitaskingViewFrame": case "ForegroundStaging": case "TaskListThumbnailWnd":
            case "Windows.Internal.Shell.TabProxyWindow": case "DV2ControlHost": case "Shell_InputSwitchTopLevelWindow":
                return true;
        }
        return false;
    }
    static bool IsCloaked(IntPtr h) {
        try {
            int v = 0;
            if (DwmGetWindowAttribute(h, 14, out v, 4) == 0 && v != 0) return true;
        } catch { }
        return false;
    }
    // 前台窗口是否为全屏应用（游戏 / 全屏视频），排除桌面/任务栏/本程序自己的窗口
    public static bool IsFullscreenForeground(IntPtr exclude, uint ownPid) {
        IntPtr h = GetForegroundWindow();
        if (h == IntPtr.Zero || h == exclude) return false;
        uint pid;
        GetWindowThreadProcessId(h, out pid);
        if (pid == ownPid) return false;
        if (!IsWindowVisible(h) || IsIconic(h)) return false;
        if (IsCloaked(h)) return false;
        if (IsShellClass(ClassOf(h))) return false;
        return IsFullscreenWindow(h, exclude);
    }
    // 灵动岛收起态采样点上是否压着其他程序的可见窗口（用于自动半透明）
    // ownHwnd：灵动岛自身窗口句柄。EnumWindows 按 z 序自顶向下枚举，遇到自身即停 ——
    // 自身以下的窗口（如被岛压住的浏览器）不算遮挡。修复：此前不看 z 序，
    // 岛明明置顶压在浏览器上面，却因浏览器矩形盖住采样点被误判「被遮挡」→ 岛变半透明
    // 还吞掉点击，下面的窗口不按 Alt 点不到。
    public static bool IsCoveredByOtherApp(int x1, int y1, int x2, int y2, uint ownPid, IntPtr ownHwnd) {
        int w = x2 - x1, h = y2 - y1;
        if (w <= 0 || h <= 0) return false;
        int cx = x1 + w / 2;
        int lx = x1 + w / 5;
        int rx = x1 + (w * 4) / 5;
        int ty = y1 + h / 4;
        int cy = y1 + h / 2;
        int by = y1 + (h * 3) / 4;
        int[] pts = new int[] { cx, cy, lx, cy, rx, cy, cx, ty, cx, by };
        bool covered = false;
        EnumWindows(delegate(IntPtr hw, IntPtr lp) {
            if (ownHwnd != IntPtr.Zero && hw == ownHwnd) return false; // 枚举到自身即停：之下的窗口都压不住自己
            uint pid;
            GetWindowThreadProcessId(hw, out pid);
            if (pid == ownPid) return true;
            if (!IsWindowVisible(hw) || IsIconic(hw)) return true;
            int ex = GetWindowLong(hw, -20);
            if ((ex & 0x00000080) != 0) return true; // 跳过工具窗口 / 浮层
            if (IsCloaked(hw)) return true;
            if (IsShellClass(ClassOf(hw))) return true;
            RECT r;
            if (!GetWindowRect(hw, out r)) return true;
            if (r.Right - r.Left < 8 || r.Bottom - r.Top < 8) return true;
            for (int i = 0; i + 1 < pts.Length; i += 2) {
                if (pts[i] >= r.Left && pts[i] <= r.Right && pts[i + 1] >= r.Top && pts[i + 1] <= r.Bottom) {
                    covered = true;
                    return false;
                }
            }
            return true;
        }, IntPtr.Zero);
        return covered;
    }
    // 窗口固定到桌面层（z-order 最底，普通窗口都在它上面）
    public static bool PinToBottom(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero) return false;
        return SetWindowPos(hWnd, new IntPtr(1), 0, 0, 0, 0, 0x0001 | 0x0002 | 0x0010);
    }
    // 是否处于置顶状态（WS_EX_TOPMOST）
    public static bool IsTopMost(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero) return false;
        return ((GetWindowLong(hWnd, -20) & 0x0008) != 0);
    }
    // 把窗口提到最顶层（不移位置/大小、不抢焦点）
    public static bool BringTopMost(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero) return false;
        return SetWindowPos(hWnd, new IntPtr(-1), 0, 0, 0, 0, 0x0001 | 0x0002 | 0x0010);
    }
    // 原生拖动（无闪烁，拖动时鼠标移出窗口也不丢）
    public static void DragMove(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero) return;
        ReleaseCapture();
        SendMessage(hWnd, 0x00A1, new IntPtr(2), IntPtr.Zero);
    }
    // 批量改组窗口几何时关闭重绘，避免动画期间闪烁
    public static void BeginUpdate(IntPtr hWnd) {
        if (hWnd != IntPtr.Zero) SendMessage(hWnd, 0x000B, IntPtr.Zero, IntPtr.Zero);
    }
    public static void EndUpdate(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero) return;
        SendMessage(hWnd, 0x000B, new IntPtr(1), IntPtr.Zero);
        RedrawWindow(hWnd, IntPtr.Zero, IntPtr.Zero, 0x0001 | 0x0080 | 0x0100 | 0x0020);
    }
    // 原生圆角裁剪（圆角与胶囊形都适用，Windows 接管 HRGN，无托管 Region 泄漏）
    public static void SetRoundRegion(IntPtr hWnd, int w, int h, int radius) {
        SetRoundRegionAt(hWnd, 0, 0, w, h, radius);
    }
    // 带偏移的圆角裁剪：窗口固定为最大尺寸、动画只变 Region 时的关键能力
    public static void SetRoundRegionAt(IntPtr hWnd, int x, int y, int w, int h, int radius) {
        if (hWnd == IntPtr.Zero || w <= 0 || h <= 0) return;
        if (radius < 0) radius = 0;
        int d = radius * 2;
        if (d > w) d = w;
        if (d > h) d = h;
        IntPtr r = CreateRoundRectRgn(x, y, x + w + 1, y + h + 1, d, d);
        if (r != IntPtr.Zero) SetWindowRgn(hWnd, r, false);
    }
    // 整窗透明度（分层窗口）：被遮挡时半透明，不影响鼠标交互
    public static void SetLayeredAlpha(IntPtr hWnd, byte alpha) {
        if (hWnd == IntPtr.Zero) return;
        int ex = GetWindowLong(hWnd, -20);
        if ((ex & 0x80000) == 0) {
            SetWindowLong(hWnd, -20, ex | 0x80000);
        }
        SetLayeredWindowAttributes(hWnd, 0, alpha, 0x02);
    }
    // 灵动岛色键透明：纯品红 RGB(255,0,255)（COLORREF 0x00FF00FF）
    // 必须用 0/255 极值：预乘/量化转换不会改变它们（254 这类值会被 GDI+ 舍入成 255 导致色键失灵）。
    public const uint IslandKeyColor = 0x00FF00FF;
    public static void SetKeyedAlpha(IntPtr hWnd, byte alpha) {
        if (hWnd == IntPtr.Zero) return;
        int ex = GetWindowLong(hWnd, -20);
        if ((ex & 0x80000) == 0) {
            SetWindowLong(hWnd, -20, ex | 0x80000);
        }
        SetLayeredWindowAttributes(hWnd, IslandKeyColor, alpha, 0x03); // LWA_COLORKEY | LWA_ALPHA
    }
    // ---- 逐像素透明分层窗口（UpdateLayeredWindow）----
    // 每一帧把一张预乘 ARGB 位图整帧原子提交给 DWM：不经过 WM_PAINT / 擦背景 / 色键扫描，
    // 形状动画（缩放、圆角、半透明）不会出现中间帧闪烁。
    [StructLayout(LayoutKind.Sequential)] public struct SIZE { public int cx; public int cy; }
    [StructLayout(LayoutKind.Sequential, Pack = 1)] public struct BLENDFUNCTION { public byte BlendOp; public byte BlendFlags; public byte SourceConstantAlpha; public byte AlphaFormat; }
    [DllImport("user32.dll", SetLastError = true)] public static extern bool UpdateLayeredWindow(IntPtr hwnd, IntPtr hdcDst, ref POINT pptDst, ref SIZE psize, IntPtr hdcSrc, ref POINT pptSrc, uint crKey, ref BLENDFUNCTION pblend, uint dwFlags);
    public static bool PushLayeredFrame(IntPtr hWnd, IntPtr hdcSrc, int x, int y, int w, int h, byte alpha) {
        if (hWnd == IntPtr.Zero || hdcSrc == IntPtr.Zero || w <= 0 || h <= 0) return false;
        POINT dst = new POINT(); dst.X = x; dst.Y = y;
        SIZE size = new SIZE(); size.cx = w; size.cy = h;
        POINT src = new POINT(); src.X = 0; src.Y = 0;
        BLENDFUNCTION bf = new BLENDFUNCTION();
        bf.BlendOp = 0;            // AC_SRC_OVER
        bf.BlendFlags = 0;
        bf.SourceConstantAlpha = alpha;
        bf.AlphaFormat = 1;        // AC_SRC_ALPHA（位图已是预乘 alpha）
        return UpdateLayeredWindow(hWnd, IntPtr.Zero, ref dst, ref size, hdcSrc, ref src, 0, ref bf, 2); // ULW_ALPHA
    }
    // ---- 自有 32bpp 预乘 DIBSection 提交通道 ----
    // Graphics.GetHdc 拿到的 GDI+ 临时 DC 不保留 alpha（整帧会被判定成全透明），
    // 所以自己维护一个 32bpp top-down DIBSection + 内存 DC，每帧把位图原始字节 memcpy 进去再 ULW。
    [StructLayout(LayoutKind.Sequential)] public struct BITMAPINFOHEADER {
        public uint biSize; public int biWidth; public int biHeight; public ushort biPlanes; public ushort biBitCount;
        public uint biCompression; public uint biSizeImage; public int biXPelsPerMeter; public int biYPelsPerMeter; public uint biClrUsed; public uint biClrImportant;
    }
    [StructLayout(LayoutKind.Sequential)] public struct BITMAPINFO { public BITMAPINFOHEADER bmiHeader; public uint bmiColors; }
    [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr hdc);
    [DllImport("gdi32.dll")] static extern IntPtr CreateDIBSection(IntPtr hdc, ref BITMAPINFO pbmi, uint usage, out IntPtr bits, IntPtr hSection, uint offset);
    [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr hdc, IntPtr h);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr h);
    [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr hdc);
    [DllImport("kernel32.dll")] static extern void RtlMoveMemory(IntPtr dst, IntPtr src, UIntPtr len);
    static IntPtr _dibDc = IntPtr.Zero, _dibBmp = IntPtr.Zero, _dibOld = IntPtr.Zero, _dibBits = IntPtr.Zero;
    static int _dibW = 0, _dibH = 0;
    public static void DestroyDib() {
        if (_dibDc != IntPtr.Zero) {
            if (_dibOld != IntPtr.Zero) SelectObject(_dibDc, _dibOld);
            if (_dibBmp != IntPtr.Zero) DeleteObject(_dibBmp);
            DeleteDC(_dibDc);
        }
        _dibDc = IntPtr.Zero; _dibBmp = IntPtr.Zero; _dibOld = IntPtr.Zero; _dibBits = IntPtr.Zero; _dibW = 0; _dibH = 0;
    }
    public static bool EnsureDib(int w, int h) {
        if (w <= 0 || h <= 0) return false;
        if (_dibDc != IntPtr.Zero && _dibW == w && _dibH == h) return true;
        DestroyDib();
        IntPtr dc = CreateCompatibleDC(IntPtr.Zero);
        if (dc == IntPtr.Zero) return false;
        BITMAPINFO bi = new BITMAPINFO();
        bi.bmiHeader.biSize = (uint)Marshal.SizeOf(typeof(BITMAPINFOHEADER));
        bi.bmiHeader.biWidth = w;
        bi.bmiHeader.biHeight = -h;   // top-down
        bi.bmiHeader.biPlanes = 1;
        bi.bmiHeader.biBitCount = 32;
        bi.bmiHeader.biCompression = 0;
        IntPtr bits;
        IntPtr hb = CreateDIBSection(dc, ref bi, 0, out bits, IntPtr.Zero, 0);
        if (hb == IntPtr.Zero) { DeleteDC(dc); return false; }
        IntPtr old = SelectObject(dc, hb);
        _dibDc = dc; _dibBmp = hb; _dibOld = old; _dibBits = bits; _dibW = w; _dibH = h;
        return true;
    }
    public static void CopyToDib(IntPtr srcBits, int bytes) {
        if (_dibBits == IntPtr.Zero || srcBits == IntPtr.Zero || bytes <= 0) return;
        long cap = (long)_dibW * (long)_dibH * 4L;
        if ((long)bytes > cap) bytes = (int)cap;
        RtlMoveMemory(_dibBits, srcBits, (UIntPtr)(uint)bytes);
    }
    public static bool PushLayeredDib(IntPtr hWnd, int x, int y, int w, int h, byte alpha) {
        if (hWnd == IntPtr.Zero || _dibDc == IntPtr.Zero || _dibW != w || _dibH != h) return false;
        POINT dst = new POINT(); dst.X = x; dst.Y = y;
        SIZE size = new SIZE(); size.cx = w; size.cy = h;
        POINT src = new POINT(); src.X = 0; src.Y = 0;
        BLENDFUNCTION bf = new BLENDFUNCTION();
        bf.BlendOp = 0; bf.BlendFlags = 0; bf.SourceConstantAlpha = alpha; bf.AlphaFormat = 1;
        return UpdateLayeredWindow(hWnd, IntPtr.Zero, ref dst, ref size, _dibDc, ref src, 0, ref bf, 2);
    }
    // TextBox 占位提示
    public static void SetCueBanner(IntPtr hWnd, string text) {
        if (hWnd == IntPtr.Zero) return;
        SendMessage(hWnd, 0x1501, new IntPtr(1), text == null ? "" : text);
    }
    // 深色标题栏 + Win11 圆角（设置窗口等系统边框窗口）
    public static void SetDarkTitleBar(IntPtr hWnd) { SetDarkTitleBarEx(hWnd, 1); }
    public static void SetDarkTitleBar(IntPtr hWnd, int dark) { SetDarkTitleBarEx(hWnd, dark); }
    public static void SetDarkTitleBarEx(IntPtr hWnd, int dark) {
        if (hWnd == IntPtr.Zero) return;
        try {
            int v = dark == 0 ? 0 : 1;
            DwmSetWindowAttribute(hWnd, 20, ref v, 4);
            DwmSetWindowAttribute(hWnd, 19, ref v, 4);
            int corner = 2;
            DwmSetWindowAttribute(hWnd, 33, ref corner, 4);
        } catch { }
    }
    // ---- 键鼠模拟（AI 工具调用）----
    public static bool MoveCursor(int x, int y) { return SetCursorPos(x, y); }
    public static void MouseButton(bool right, bool down) {
        uint flag = right ? (down ? 0x0008u : 0x0010u) : (down ? 0x0002u : 0x0004u);
        mouse_event(flag, 0, 0, 0, UIntPtr.Zero);
    }
    public static void MouseClick(bool right, bool dbl) {
        MouseButton(right, true); MouseButton(right, false);
        if (dbl) { System.Threading.Thread.Sleep(70); MouseButton(right, true); MouseButton(right, false); }
    }
    public static void ScrollWheel(int delta) {
        mouse_event(0x0800, 0, 0, unchecked((uint)delta), UIntPtr.Zero);
    }
    static bool IsExtendedKey(byte vk) {
        if (vk >= 0x21 && vk <= 0x28) return true;
        if (vk == 0x2D || vk == 0x2E || vk == 0x2C || vk == 0x90) return true;
        if (vk >= 0xAD && vk <= 0xB3) return true;
        return false;
    }
    public static void KeyEvent(byte vk, bool up) {
        byte scan = (byte)MapVirtualKey((uint)vk, 0);
        uint flags = up ? 0x0002u : 0u;
        if (IsExtendedKey(vk)) flags |= 0x0001u;
        keybd_event(vk, scan, flags, UIntPtr.Zero);
    }
    public static void SendKeyCombo(byte[] mods, byte vk) {
        if (mods != null) { for (int i = 0; i < mods.Length; i++) KeyEvent(mods[i], false); }
        KeyEvent(vk, false);
        KeyEvent(vk, true);
        if (mods != null) { for (int i = mods.Length - 1; i >= 0; i--) KeyEvent(mods[i], true); }
    }
}
'@ -ErrorAction Stop
        $script:WdNativeReady = $true
    } catch {
        Write-WdLog ("native init failed: " + $_.Exception.Message)
        $script:WdNativeReady = $false
    }
    return $script:WdNativeReady
}

# ---------- misc ----------
function Format-WdMB {
    param([double]$MB)
    if ($MB -ge 1024) { return ('{0:N1} GB' -f ($MB / 1024)) }
    return ('{0:N0} MB' -f $MB)
}

function Invoke-WdSafe {
    param([scriptblock]$Script)
    try { & $Script } catch { Write-WdLog ("safe invoke: " + $_.Exception.Message) }
}
