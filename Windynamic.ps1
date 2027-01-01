#requires -Version 5.1
<#
.SYNOPSIS
    Windynamic - 灵动岛 + 桌面小组件 + 系统优化 + AI 助手 + 自动更新。
.DESCRIPTION
    灵动岛：顶部/底部居中悬浮胶囊。收起态显示时间 + CPU/内存（或网速轮播）；播放媒体时自动变为音乐胶囊；
    点开是面板（时钟、指标、音乐控制、一键优化、专注计时、AI 助手、设置、更新）；游戏/全屏时自动收成顶部小胶囊，
    普通窗口压住它时自动半透明。
    AI：Win+Shift+W 唤起屏幕底部 AI 窗口（类千问），支持多轮对话、本地历史、会话切换、工具调用（鼠标/键盘/打开程序/系统操作）与看屏（视觉模型）。
    桌面小组件：时钟 + CPU/内存/磁盘 + 网速/电池，固定在桌面层，可拖动并记住位置，双击展开面板。
    系统优化：清理临时文件、浏览器缓存、缩略图缓存，释放进程工作集内存；可选智能加速。
    自动更新：GitHub Releases（ARM64 实验版自动选择 arm 包）。
    全局热键：Win+Shift+W AI 底部窗口 / Ctrl+Alt+I 面板 / Ctrl+Alt+Space AI 面板 / Ctrl+Alt+O 优化 / Ctrl+Alt+F 专注。
.NOTES
    启动：wscript.exe Windynamic.vbs  （无窗口）  或  Windynamic.cmd
    自测：powershell -ExecutionPolicy Bypass -File Windynamic.ps1 -SelfTest
#>
param(
    [switch]$SelfTest,
    [switch]$NoWidgets,
    [switch]$NoIsland,
    [switch]$SmokeTest,
    [switch]$AiDock,
    [int]$WaitForPid = 0
)

$ErrorActionPreference = 'Stop'
$script:WdRoot = Split-Path -Parent $PSCommandPath

. (Join-Path $script:WdRoot 'modules\wd-core.ps1')

# ---------- 自动更新重启：等旧实例退出（释放单实例互斥体）后再启动 ----------
if ($WaitForPid -gt 0) {
    try { Wait-Process -Id $WaitForPid -Timeout 25 -ErrorAction SilentlyContinue } catch { }
}

# ---------- 自测模式：不显示任何窗口、不出声，只跑逻辑断言 ----------
if ($SelfTest) {
    try { Add-Type -AssemblyName System.Drawing -ErrorAction SilentlyContinue } catch { }
    try { Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue } catch { }
    . (Join-Path $script:WdRoot 'modules\wd-brand.ps1')
    . (Join-Path $script:WdRoot 'modules\wd-optimize.ps1')
    . (Join-Path $script:WdRoot 'modules\wd-history.ps1')
    . (Join-Path $script:WdRoot 'modules\wd-otp.ps1')
    . (Join-Path $script:WdRoot 'modules\wd-notify.ps1')
    . (Join-Path $script:WdRoot 'modules\wd-devstat.ps1')
    . (Join-Path $script:WdRoot 'modules\wd-ai.ps1')
    . (Join-Path $script:WdRoot 'modules\wd-update.ps1')
    . (Join-Path $script:WdRoot 'modules\wd-media.ps1')
    . (Join-Path $script:WdRoot 'modules\wd-hotkeys.ps1')
    . (Join-Path $script:WdRoot 'modules\wd-island.ps1')
    . (Join-Path $script:WdRoot 'modules\wd-widgets.ps1')
    . (Join-Path $script:WdRoot 'modules\wd-tray.ps1')
    . (Join-Path $script:WdRoot 'tests\selftest.ps1')
    exit $script:SelftestExit
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
try { [System.Windows.Forms.Application]::EnableVisualStyles() } catch { }
try { [System.Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false) } catch { }
[void](Initialize-WdNative)
try { if ('WdNative' -as [type]) { [void][WdNative]::SetProcessDPIAware() } } catch { }

# ---------- 单实例：保证只有一个进程、一个托盘图标 ----------
$script:WdInstanceEvents = @{}
$script:WdMutex = $null
$created = $false
try { $script:WdMutex = New-Object System.Threading.Mutex($true, 'Windynamic_SingleInstance_v2', [ref]$created) } catch { $created = $true }
if (-not $created) {
    # 已有实例在运行：只发命令让它响应，本进程立即退出，绝不创建第二个托盘图标
    $cmd = 'Panel'
    if ($AiDock) { $cmd = 'AiDock' }
    $sent = $false
    foreach ($nm in @($cmd, 'Panel')) {
        try {
            $ev = [System.Threading.EventWaitHandle]::OpenExisting('Windynamic_Cmd_' + $nm)
            [void]$ev.Set(); $ev.Dispose(); $sent = $true; break
        } catch { }
    }
    Write-WdLog ("second instance detected -> signaled '" + $cmd + "' (sent=" + $sent + "), exited without tray icon")
    exit 0
}
foreach ($nm in @('Panel', 'AiDock')) {
    try { $script:WdInstanceEvents[$nm] = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::AutoReset, ('Windynamic_Cmd_' + $nm)) } catch { }
}

# ---------- 加载模块 ----------
. (Join-Path $script:WdRoot 'modules\wd-brand.ps1')
. (Join-Path $script:WdRoot 'modules\wd-glow.ps1')
. (Join-Path $script:WdRoot 'modules\wd-optimize.ps1')
. (Join-Path $script:WdRoot 'modules\wd-history.ps1')
. (Join-Path $script:WdRoot 'modules\wd-otp.ps1')
. (Join-Path $script:WdRoot 'modules\wd-notify.ps1')
. (Join-Path $script:WdRoot 'modules\wd-devstat.ps1')
. (Join-Path $script:WdRoot 'modules\wd-ai.ps1')
. (Join-Path $script:WdRoot 'modules\wd-update.ps1')
. (Join-Path $script:WdRoot 'modules\wd-media.ps1')
. (Join-Path $script:WdRoot 'modules\wd-island.ps1')
. (Join-Path $script:WdRoot 'modules\wd-aidock.ps1')
. (Join-Path $script:WdRoot 'modules\wd-widgets.ps1')
. (Join-Path $script:WdRoot 'modules\wd-tray.ps1')
. (Join-Path $script:WdRoot 'modules\wd-settings.ps1')
. (Join-Path $script:WdRoot 'modules\wd-hotkeys.ps1')

# ---------- DPI 缩放 ----------
try {
    $gg = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
    $script:WdScale = [Math]::Max(1.0, [Math]::Round($gg.DpiX / 96.0, 2))
    $gg.Dispose()
} catch { $script:WdScale = 1.0 }

$script:WdCfg = Get-WdConfig
Update-WdThemeMode
Write-WdLog ("Windynamic " + $script:WdVersion + " starting (arch=" + (Get-WdArch) + ", ps=" + $PSVersionTable.PSVersion.ToString() + $(if (Test-WdArm64) { ', ARM64 EXPERIMENTAL BUILD - NOT TESTED ON REAL HARDWARE' } else { '' }) + ")")

# ---------- 启动 ----------
New-WdTray
if (-not $NoIsland -and $script:WdCfg.island.enabled) { Start-WdIsland }
if (-not $NoWidgets -and $script:WdCfg.widgets.enabled) { Start-WdWidgets }
try { Start-WdMediaWatcher } catch { }
try { if ($script:WdCfg.otp.enabled) { Start-WdOtp } } catch { }
try { if ($script:WdCfg.notify.enabled) { Start-WdNotify } } catch { }
try { Start-WdDevStatWatcher } catch { }
try { Register-WdHotkeys } catch { }
if ($AiDock) { try { Show-WdAiDock 'chat' } catch { } }

# 唤醒事件轮询（第二实例唤起 / AI 后台任务兜底推进）
$script:WdSignalTimer = New-Object System.Windows.Forms.Timer
$script:WdSignalTimer.Interval = 300
$script:WdSignalTimer.Add_Tick({
    try {
        if ($script:WdInstanceEvents['Panel'] -and $script:WdInstanceEvents['Panel'].WaitOne(0)) { Show-WdIslandPanel }
        if ($script:WdInstanceEvents['AiDock'] -and $script:WdInstanceEvents['AiDock'].WaitOne(0)) { Show-WdAiDock 'chat' }
        if ($script:AiBusy -and $script:AiJob) { [void](Update-WdAiWork) }
        # 灵动岛关闭时，全屏 / 游戏避让仍要生效（收小组件与底部 AI 窗口）
        if (-not ($script:IslForm -and -not $script:IslForm.IsDisposed)) {
            if (Get-Command Update-WdFullscreenMode -ErrorAction SilentlyContinue) { [void](Update-WdFullscreenMode) }
        }
    } catch { }
})
$script:WdSignalTimer.Start()

# 启动后静默检查一次更新（不阻塞界面；有更新时用 toast 提示）
if ($script:WdCfg.update.enabled -and $script:WdCfg.update.checkOnStart) {
    $script:WdStartupCheck = New-Object System.Windows.Forms.Timer
    $script:WdStartupCheck.Interval = 6000
    $script:WdStartupCheck.Add_Tick({
        $script:WdStartupCheck.Stop()
        try {
            $job = [powershell]::Create()
            [void]$job.AddScript({
                param($Root)
                try {
                    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
                    $vf = Get-Content -LiteralPath (Join-Path $Root 'version.json') -Raw -Encoding UTF8 | ConvertFrom-Json
                    $h = @{ 'User-Agent' = 'Windynamic-Updater'; 'Accept' = 'application/vnd.github+json' }
                    $rel = Invoke-RestMethod -Uri ('https://api.github.com/repos/' + $vf.repo + '/releases/latest') -Headers $h -TimeoutSec 12
                    $latest = ([string]$rel.tag_name) -replace '^v', ''
                    return @{ latest = $latest; current = [string]$vf.version }
                } catch { return $null }
            }).AddArgument($script:WdRoot)
            $script:WdStartupJob = $job.BeginInvoke()
            $script:WdStartupPs = $job
        } catch { }
    })
    $script:WdStartupCheck.Start()

    $script:WdStartupPoll = New-Object System.Windows.Forms.Timer
    $script:WdStartupPoll.Interval = 1500
    $script:WdStartupPoll.Add_Tick({
        try {
            if ($script:WdStartupJob -and $script:WdStartupJob.IsCompleted) {
                $script:WdStartupPoll.Stop()
                $out = $script:WdStartupPs.EndInvoke($script:WdStartupJob)
                try { $script:WdStartupPs.Dispose() } catch { }
                $script:WdStartupJob = $null
                if ($out -and $out.Count -gt 0 -and $out[0] -is [hashtable]) {
                    $r = $out[0]
                    if ((Compare-WdVersion ([string]$r.latest) ([string]$r.current)) -gt 0) {
                        Show-WdToast ('发现新版本 ' + $r.latest + '，托盘 → 检查更新') 4200
                    }
                }
            }
        } catch { }
    })
    $script:WdStartupPoll.Start()
}

# ---------- 全局异常记录（不弹窗） ----------
try {
    [System.Windows.Forms.Application]::SetUnhandledExceptionMode([System.Windows.Forms.UnhandledExceptionMode]::CatchException)
    [System.Windows.Forms.Application]::add_ThreadException({
        param($s, $e)
        Write-WdLog ("thread exception: " + $e.Exception.ToString())
    })
} catch { }

# ---------- 进程退出统一清理（含托盘图标 / 全局热键 / 底部 AI 窗口） ----------
try {
    [System.Windows.Forms.Application]::add_ApplicationExit({
        try { Remove-WdTray } catch { }
        try { Unregister-WdHotkeys } catch { }
        try { Stop-WdAiDock } catch { }
    })
} catch { }

# ---------- 冒烟测试：自动走一遍状态切换后退出（-SmokeTest） ----------
if ($SmokeTest) {
    $script:WdSmokeTimer = New-Object System.Windows.Forms.Timer
    $script:WdSmokeTimer.Interval = 400
    $script:WdSmokeStep = 0
    $script:WdSmokeTimer.Add_Tick({
        try {
            $script:WdSmokeStep++
            switch ($script:WdSmokeStep) {
                1 { Set-WdIslandState 'panel' }
                2 { Set-WdIslandState 'ai' }
                3 { Set-WdGlowMode 'busy' }
                4 { Show-WdToast '冒烟测试' 5000 }
                5 { Start-WdFocus }
                6 { Stop-WdFocus -Silent $true }
                7 { Set-WdIslandState 'compact' }
                8 { Show-WdAiDock 'chat' }
                9 { Show-WdAiDock 'history' }
                10 { Hide-WdAiDock }
                11 { Set-WdIslandState 'compact' }
                12 { [void](Add-WdOtpItem -Code '482913' -Source '自测'); Set-WdIslandState 'otp' }
                13 { Set-WdIslandState 'compact' }
                14 { [void](Add-WdNotifyItem -Title '冒烟测试' -Text '这是一条自测消息' -Source '自测'); Set-WdIslandState 'notify' }
                15 { Set-WdIslandState 'compact' }
                default {
                    $script:WdSmokeTimer.Stop()
                    Write-WdLog 'smoke ok'
                    Stop-WdApp
                }
            }
        } catch {
            Write-WdLog ("smoke tick: " + $_.Exception.Message)
            Stop-WdApp
        }
    })
    $script:WdSmokeTimer.Start()
}

[System.Windows.Forms.Application]::Run()
