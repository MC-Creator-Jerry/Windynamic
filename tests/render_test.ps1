#requires -Version 5.1
# Off-screen render test: draws the island / widget paint code into PNGs (no window, no sound).
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File tests\render_test.ps1

$script:WdRoot = Split-Path -Parent $PSScriptRoot
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

. (Join-Path $script:WdRoot 'modules\wd-core.ps1')
. (Join-Path $script:WdRoot 'modules\wd-brand.ps1')
. (Join-Path $script:WdRoot 'modules\wd-glow.ps1')
. (Join-Path $script:WdRoot 'modules\wd-optimize.ps1')
. (Join-Path $script:WdRoot 'modules\wd-history.ps1')
. (Join-Path $script:WdRoot 'modules\wd-otp.ps1')
. (Join-Path $script:WdRoot 'modules\wd-notify.ps1')
. (Join-Path $script:WdRoot 'modules\wd-devstat.ps1')
. (Join-Path $script:WdRoot 'modules\wd-ai.ps1')
. (Join-Path $script:WdRoot 'modules\wd-media.ps1')
. (Join-Path $script:WdRoot 'modules\wd-island.ps1')
. (Join-Path $script:WdRoot 'modules\wd-aidock.ps1')
. (Join-Path $script:WdRoot 'modules\wd-widgets.ps1')

$script:WdHistoryPath = Join-Path $env:TEMP ('wd_render_hist_' + [Guid]::NewGuid().ToString('N') + '.json')
$script:AiSessions = $null
$script:WdCfg = Get-WdConfig
$script:WdTheme = Get-WdTheme ([string]$script:WdCfg.theme)
$script:WdScale = 1.0
$outDir = Join-Path $script:WdRoot 'tests\render_out'
if (-not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }

$script:IslSnap = @{
    CpuPct = 18; MemPct = 54; MemUsedMB = 8700; MemTotalMB = 16000
    DiskPct = 72; DiskFreeGB = 88.4; DiskTotalGB = 320
    NetUp = 12544; NetDown = 46694
    BatteryPct = 94; BatteryCharging = $false
    UptimeText = '3 小时 12 分'; TimeText = '14:32'; DateText = '12月31日 周四'
}
$script:IslTime = '14:32'
$script:IslToast = '优化完成：清理缓存/临时文件 186 个（48.2 MB），释放内存 512 MB'
$script:IslToastW = 400
$script:AiQuestion = '帮我写一段元旦祝福文案，简短一点'
$script:AiAnswer = '元旦快乐！新的一年，愿你所行皆坦途，所求皆如愿。把 2026 的遗憾翻篇，2027 继续闪闪发光。'
$script:AiBusy = $false
$script:AiRound = 2
$script:AiFlash = @{ Text = ''; Until = [DateTime]::MinValue }
$script:WdFocus = @{ Active = $true; EndAt = (Get-Date).AddMinutes(24).AddSeconds(59); Text = '专注 24:59' }
$script:WdFocus.Active = $false
$script:WdFocus.Text = '专注 24:59'
Reset-WdMediaState

function Render-State {
    param([string]$State, [single]$W, [single]$H, [string]$File)
    $script:IslState = $State
    $bmp = New-Object System.Drawing.Bitmap([int]$W, [int]$H)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::FromArgb(255, 30, 35, 48))
    Draw-WdIsland $g $W $H
    $g.Dispose()
    $bmp.Save((Join-Path $outDir $File), [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
}

# 收起态：CPU/内存 + 网速轮播
$script:IslCompactAlt = $false
Render-State 'compact' 306 44 'island_compact.png'
$script:IslCompactAlt = $true
Render-State 'compact' 306 44 'island_compact_net.png'
$script:IslCompactAlt = $false

# 主体：面板（左播放器 + 右消息 + 底部 AI 搜索框）
$script:NotifyShared.Center = @(
    @{ Id = 1001; App = 'WorkBuddy'; Text = '任务中断，请重试 | 修windynamic'; Time = (Get-Date).AddMinutes(-2) },
    @{ Id = 1002; App = '微信'; Text = '收到一条新消息'; Time = (Get-Date).AddMinutes(-8) },
    @{ Id = 1003; App = 'Windows 安全中心'; Text = '病毒扫描已完成，未发现威胁'; Time = (Get-Date).AddMinutes(-25) }
)
Render-State 'panel' 600 356 'island_panel.png'
$script:NotifyShared.Center = @()
$script:IslHover = 'opt'
Render-State 'panel' 600 356 'island_panel_hover.png'
$script:IslHover = ''

# 媒体胶囊 + 面板带播放器
$script:WdMedia.Active = $true; $script:WdMedia.Playing = $true
$script:WdMedia.Title = '一路向北'; $script:WdMedia.Artist = '周杰伦'; $script:WdMedia.App = '网易云音乐'
Render-State 'compact' 330 44 'island_media_compact.png'
Render-State 'panel' 600 356 'island_panel_media.png'

# 专注胶囊
Render-State 'focus' 200 44 'island_focus.png'

# toast（按真实 Show-WdToast 的宽度计算）
Reset-WdMediaState
Show-WdToast '优化完成：清理缓存/临时文件 186 个（48.2 MB），释放内存 512 MB' 60000
$toastW = [single]$script:IslToastW
Render-State 'toast' $toastW 44 'island_toast.png'

# AI 对话（含底部品牌标志 幻鹰重构 × 锋刃奇点）
$script:AiHistory = New-Object System.Collections.ArrayList
[void]$script:AiHistory.Add(@{ role = 'user'; content = $script:AiQuestion })
[void]$script:AiHistory.Add(@{ role = 'assistant'; content = $script:AiAnswer })
Render-State 'ai' 480 402 'island_ai.png'
$script:AiBusy = $true
Render-State 'ai' 480 402 'island_ai_busy.png'
$script:AiBusy = $false

# AI 欢迎态（空历史）
$script:AiHistory = New-Object System.Collections.ArrayList
$script:AiQuestion = ''
$script:AiAnswer = ''
$script:AiRound = 0
Render-State 'ai' 480 402 'island_ai_welcome.png'
$script:AiQuestion = '帮我写一段元旦祝福文案，简短一点'
$script:AiAnswer = '元旦快乐！新的一年，愿你所行皆坦途，所求皆如愿。把 2026 的遗憾翻篇，2027 继续闪闪发光。'
$script:AiRound = 2

# 游戏模式小胶囊（含游戏+媒体同时激活：绘制顺序修复后应画游戏胶囊而不是媒体胶囊）
$script:IslGameMode = $true
Reset-WdMediaState
Render-State 'compact' 136 26 'island_game_pill.png'
$script:WdMedia.Active = $true; $script:WdMedia.Playing = $true
$script:WdMedia.Title = '一路向北'; $script:WdMedia.Artist = '周杰伦'
Render-State 'compact' 136 26 'island_game_media.png'
Reset-WdMediaState
$script:IslGameMode = $false

# 底部 AI 窗口（聊天 / 欢迎 / 历史）
$script:AiQuestion = ''
$script:AiAnswer = ''
$script:AiHistory = New-Object System.Collections.ArrayList
[void]$script:AiHistory.Add(@{ role = 'user'; content = '打开记事本，然后输入“元旦快乐”，最后告诉我屏幕现在显示什么' })
[void]$script:AiHistory.Add(@{ role = 'assistant'; content = '已经打开记事本并输入“元旦快乐”。我看了下屏幕，记事本窗口位于屏幕中央，标题栏显示“无标题 - 记事本”，文本区第一行是“元旦快乐”，光标停在文字末尾。还需要我保存这个文件吗？' })
[void]$script:AiHistory.Add(@{ role = 'user'; content = '不用保存，关掉吧' })
[void]$script:AiHistory.Add(@{ role = 'assistant'; content = '好的，已关闭记事本（未保存）。有需要随时叫我。' })
$script:AiRound = 2
$script:DockView = 'chat'
function Render-Dock {
    param([string]$View, [int]$W, [int]$H, [string]$File)
    $script:DockView = $View
    $bmp = New-Object System.Drawing.Bitmap($W, $H)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::FromArgb(255, 30, 35, 48))
    Draw-WdAiDock $g $W $H
    $g.Dispose()
    $bmp.Save((Join-Path $outDir $File), [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
}
Render-Dock 'chat' 720 392 'dock_chat.png'
$script:AiHistory = New-Object System.Collections.ArrayList
$script:AiRound = 0
Render-Dock 'chat' 720 392 'dock_welcome.png'
$fake = New-Object System.Collections.ArrayList
[void]$fake.Add(@{ id = 's1'; title = '帮我写一段元旦祝福文案，简短一点'; updated = (Get-Date).ToString('o'); messages = @(@{ role = 'user'; content = 'a' }, @{ role = 'assistant'; content = 'b' }) })
[void]$fake.Add(@{ id = 's2'; title = '打开记事本并输入文字'; updated = (Get-Date).AddMinutes(-26).ToString('o'); messages = @(@{ role = 'user'; content = 'a' }, @{ role = 'assistant'; content = 'b' }, @{ role = 'user'; content = 'c' }, @{ role = 'assistant'; content = 'd' }) })
[void]$fake.Add(@{ id = 's3'; title = '查看电脑当前状态并清理临时文件'; updated = (Get-Date).AddHours(-3).ToString('o'); messages = @(@{ role = 'user'; content = 'a' }, @{ role = 'assistant'; content = 'b' }) })
$script:AiSessions = $fake
$script:AiSessionId = 's1'
Render-Dock 'history' 720 392 'dock_history.png'
$script:AiSessions = $null
$script:AiSessionId = ''
Remove-Item -LiteralPath $script:WdHistoryPath -Force -ErrorAction SilentlyContinue

# 小组件
$script:WdgSnap = $script:IslSnap
$wb = New-Object System.Drawing.Bitmap(290, 200)
$wg = [System.Drawing.Graphics]::FromImage($wb)
$wg.Clear([System.Drawing.Color]::FromArgb(255, 30, 35, 48))
Draw-WdWidgets $wg 290 200
$wg.Dispose()
$wb.Save((Join-Path $outDir 'widget.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$wb.Dispose()

# 验证码助手面板（空 / 有记录）
Clear-WdOtpItems
Render-State 'otp' 600 356 'island_otp_empty.png'
[void](Add-WdOtpItem -Code '482913' -Source '剪贴板')
[void](Add-WdOtpItem -Code '728461' -Source '手机')
[void](Add-WdOtpItem -Code 'G7K2M9' -Source '邮箱')
Render-State 'otp' 600 356 'island_otp.png'
Clear-WdOtpItems

# 消息面板（空 / 有消息）
Clear-WdNotifyItems
Render-State 'notify' 600 356 'island_notify_empty.png'
[void](Add-WdNotifyItem -Title '服务器告警' -Text 'CPU 超过 90%，请留意' -Source '监控')
[void](Add-WdNotifyItem -Title '手机推送' -Text '外卖已送达小区门口' -Source '手机')
Render-State 'notify' 600 356 'island_notify.png'
Clear-WdNotifyItems

# 小灵动岛（空闲小胶囊 / 播放时音乐胶囊）
$savedIslandMode = [string]$script:WdCfg.island.mode
$script:WdCfg.island.mode = 'mini'
Reset-WdMediaState
$script:IslCompactAlt = $false
Render-State 'compact' 120 32 'island_mini.png'
$script:WdMedia.Active = $true; $script:WdMedia.Playing = $true
$script:WdMedia.Title = '一路向北'; $script:WdMedia.Artist = '周杰伦'
Render-State 'compact' 330 44 'island_mini_media.png'
Reset-WdMediaState
$script:WdCfg.island.mode = $savedIslandMode

# 收起态：设备状态图标条 + 铃铛 + 时间到秒
$script:WdCfg.island.showSeconds = $true
$script:IslTime = '22:31:05'
$script:WdDevStat.Mic = $true
$script:WdDevStat.Rec = $true
if (-not $script:IslSnap) { $script:IslSnap = @{ CpuPct = 17; MemPct = 80; NetUp = 150000.0; NetDown = 30000.0 } }
$script:IslCompactAlt = $false
Render-State 'compact' 500 44 'island_compact_dev.png'
$script:WdDevStat.Mic = $false
$script:WdDevStat.Rec = $false
$script:WdCfg.island.showSeconds = $false
$script:IslTime = '22:31'

Write-Host ("RENDER_OK -> " + $outDir)
