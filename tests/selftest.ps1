#requires -Version 5.1
# Windynamic self-test (no window, no sound, pure logic assertions).

$script:SelftestPass = 0
$script:SelftestFail = 0
function Check {
    param([string]$Name, [bool]$Cond, [string]$Detail = '')
    if ($Cond) { $script:SelftestPass++; Write-Host ("[PASS] " + $Name) }
    else { $script:SelftestFail++; Write-Host ("[FAIL] " + $Name + $(if ($Detail) { ' -- ' + $Detail } else { '' })) }
}

# --- config ---
$cfg = Get-WdConfig
Check 'config has theme' ($null -ne $cfg.theme)
Check 'config nested ai.baseUrl exists' ([string]$cfg.ai.baseUrl -ne '')
Check 'config nested widgets.x exists' ($cfg.widgets.ContainsKey('x'))
Check 'config nested optimize keys' ($cfg.optimize.ContainsKey('clearTemp') -and $cfg.optimize.ContainsKey('releaseMemory'))
Check 'config new optimize keys' ($cfg.optimize.ContainsKey('browserCache') -and $cfg.optimize.ContainsKey('thumbCache') -and $cfg.optimize.ContainsKey('autoMemory'))
Check 'config new island keys' ($cfg.island.ContainsKey('position') -and $cfg.island.ContainsKey('compactCycle') -and $cfg.island.ContainsKey('autoHideFullscreen'))
Check 'config new focus/hotkeys' ($cfg.focus.ContainsKey('minutes') -and $cfg.hotkeys.ContainsKey('enabled'))
Check 'config ai maxTurns' ([int]$cfg.ai.maxTurns -ge 1)
Check 'config ai glow key' ($cfg.ai.ContainsKey('glow'))
Check 'brand assets exist' ((Test-Path -LiteralPath (Join-Path $script:WdRoot 'assets\brand-phantalcon.png')) -and (Test-Path -LiteralPath (Join-Path $script:WdRoot 'assets\brand-blade.png')))
Check 'tray icon exists' (Test-Path -LiteralPath (Join-Path $script:WdRoot 'assets\windynamic-tray.ico'))
$bm = Get-WdBrandLockupMetrics 24
Check 'brand lockup metrics sane' ($bm.W -gt 50 -and $bm.W -lt 140 -and $bm.H -ge 24)
$bmpLock = New-WdBrandLockupBitmap 28 0.9
Check 'brand lockup bitmap draws' ($bmpLock.W -gt 60 -and $bmpLock.H -gt 26)
$bmpLock.Bitmap.Dispose()

$merged = Merge-WdConfig @{ a = @{ b = 1; c = 2 }; d = 3 } @{ a = @{ b = 9 } }
Check 'config merge keeps defaults' ($merged.a.c -eq 2 -and $merged.d -eq 3)
Check 'config merge overrides value' ($merged.a.b -eq 9)

# --- helpers ---
$c = Convert-WdHexColor '#38BDF8'
Check 'hex color parse' ($c.R -eq 0x38 -and $c.G -eq 0xBD -and $c.B -eq 0xF8)
$th = Get-WdTheme 'cyan'
Check 'theme has colors' ($th.ContainsKey('Accent') -and $th.ContainsKey('BgTop'))
$thBad = Get-WdTheme 'not-a-theme'
Check 'unknown theme falls back' ($thBad.Accent.R -eq 0x38)

$p = New-WdRoundRectPath 0 0 200 44 22
$b = $p.GetBounds()
Check 'roundrect bounds' ([Math]::Abs($b.Width - 200) -lt 1 -and [Math]::Abs($b.Height - 44) -lt 1)
$p.Dispose()

Check 'Format-WdMB MB' ((Format-WdMB 512) -eq '512 MB')
Check 'Format-WdMB GB' ((Format-WdMB 2048) -eq '2.0 GB')
Check 'uptime minutes' ((Get-WdUptimeText (New-TimeSpan -Minutes 5)) -eq '5 分钟')
Check 'uptime hours' ((Get-WdUptimeText (New-TimeSpan -Hours 3 -Minutes 12)) -eq '3 小时 12 分')
Check 'uptime days' ((Get-WdUptimeText (New-TimeSpan -Days 2 -Hours 4)) -eq '2 天 4 小时')

# --- network speed formatting ---
Check 'speed B/s' ((Format-WdSpeed 512) -eq '512 B/s')
Check 'speed KB/s <10 keeps 1 decimal' ((Format-WdSpeed 2048) -eq '2.0 KB/s')
Check 'speed KB/s integer' ((Format-WdSpeed 102400) -eq '100 KB/s')
Check 'speed MB/s' ((Format-WdSpeed 2097152) -eq '2.0 MB/s')
Check 'speed negative clamps' ((Format-WdSpeed -5) -eq '0 B/s')
Check 'net line format' ((Format-WdNetLine @{ NetUp = 1024; NetDown = 2048 }) -eq '↑ 1.0 KB/s  ↓ 2.0 KB/s')

# --- glyphs / presets ---
Check 'glyph play' ((Get-WdGlyph 'play').Length -eq 1)
Check 'glyph pause differs' ((Get-WdGlyph 'pause') -ne (Get-WdGlyph 'play'))
Check 'glyph unknown empty' ((Get-WdGlyph 'nope') -eq '')
$presets = Get-WdAiPresets
Check 'ai presets >= 5' (@($presets).Count -ge 5)
Check 'ai preset fields' ([string]$presets[0].BaseUrl -like 'https://*' -and [string]$presets[0].Model -ne '')

# --- version compare ---
Check 'version newer' ((Compare-WdVersion '2026.1231.1300' '2026.1201.1000') -eq 1)
Check 'version older' ((Compare-WdVersion '2026.1201.1000' '2026.1231.1300') -eq -1)
Check 'version equal' ((Compare-WdVersion 'v2026.1231.1300' '2026.1231.1300') -eq 0)

# --- AI config gate ---
$savedCfg = $script:WdCfg
$script:WdCfg = @{ ai = @{ baseUrl = 'https://x/v1'; apiKey = ''; model = 'm' } }
Check 'AI not configured without key' ((Test-WdAiConfigured) -eq $false)
$script:WdCfg = @{ ai = @{ baseUrl = 'https://x/v1'; apiKey = 'sk-test'; model = 'm' } }
Check 'AI configured with key' ((Test-WdAiConfigured) -eq $true)
$script:WdCfg = $savedCfg

# --- media state / labels ---
Reset-WdMediaState
Check 'media inactive by default' ((Test-WdMediaActive) -eq $false)
$script:WdMedia.Title = '晴天'; $script:WdMedia.Artist = '周杰伦'; $script:WdMedia.Active = $true
Check 'media active with title' ((Test-WdMediaActive) -eq $true)
Check 'media label title - artist' ((Get-WdMediaLabel) -eq '晴天 - 周杰伦')
$script:WdMedia.Artist = ''
Check 'media label title only' ((Get-WdMediaLabel) -eq '晴天')
$script:WdMedia.Title = ''
Check 'media label unknown title' ((Get-WdMediaLabel) -eq '未知曲目')
Reset-WdMediaState
Check 'media reset' ((Get-WdMediaLabel) -eq '')

# --- system snapshot ---
$snap = Get-WdSystemSnapshot
Check 'snapshot cpu in range' ($snap.CpuPct -ge 0 -and $snap.CpuPct -le 100)
Check 'snapshot mem in range' ($snap.MemPct -ge 0 -and $snap.MemPct -le 100)
Check 'snapshot total mem > 0' ($snap.MemTotalMB -gt 0)
Check 'snapshot disk total > 0' ($snap.DiskTotalGB -gt 0)
Check 'snapshot time text' ($snap.TimeText -match '^\d{2}:\d{2}$')
Check 'snapshot net fields' ($snap.ContainsKey('NetUp') -and $snap.ContainsKey('NetDown') -and $snap.NetUp -ge 0 -and $snap.NetDown -ge 0)
Check 'snapshot battery field' ($snap.ContainsKey('BatteryPct') -and $snap.BatteryPct -ge -1 -and $snap.BatteryPct -le 100)
$snap2 = Get-WdSystemSnapshot
Check 'snapshot cache shares within 600ms' ([object]::ReferenceEquals($snap, $snap2))

# --- auto memory gate ---
$script:WdCfg = @{ optimize = @{ autoMemory = $false } }
Check 'auto mem disabled -> false' ((Test-WdAutoMemDue @{ MemPct = 99 }) -eq $false)
$script:WdCfg = @{ optimize = @{ autoMemory = $true } }
$script:WdLastAutoMem = [DateTime]::MinValue
Check 'auto mem high -> true' ((Test-WdAutoMemDue @{ MemPct = 95 }) -eq $true)
Check 'auto mem low -> false' ((Test-WdAutoMemDue @{ MemPct = 50 }) -eq $false)
$script:WdLastAutoMem = Get-Date
Check 'auto mem cooldown -> false' ((Test-WdAutoMemDue @{ MemPct = 95 }) -eq $false)
$script:WdCfg = $savedCfg

# --- safe dir cleaner (isolated sandbox dir under TEMP) ---
$sb = Join-Path $env:TEMP ('wd_selftest_' + [Guid]::NewGuid().ToString('N'))
try {
    New-Item -ItemType Directory -Path $sb -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $sb 'a.txt') -Value 'abc' -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $sb 'b.txt') -Value 'def' -Encoding UTF8
    $dr = Clear-WdDirFiles $sb
    $left = @(Get-ChildItem -LiteralPath $sb -File -Recurse -Force -ErrorAction SilentlyContinue).Count
    Check 'dir cleaner removes files' ($dr.Files -eq 2 -and $left -eq 0)
    $dr2 = Clear-WdDirFiles (Join-Path $sb 'no_such_dir')
    Check 'dir cleaner missing dir is noop' ($dr2.Files -eq 0 -and $dr2.MB -eq 0)
} finally {
    Remove-Item -LiteralPath $sb -Recurse -Force -ErrorAction SilentlyContinue
}

$items = Get-WdStartupItems
Check 'startup items is collection' ($null -ne $items)

$info = Get-WdSystemInfo
Check 'system info has OS' ($info.Contains('系统'))
Check 'system info has arch' ($info.Contains('架构') -and [string]$info['架构'] -ne '')

# --- new config defaults (history / agent / vision / smart fade / hotkeys) ---
$dcfg = Get-WdDefaultConfig
Check 'default ai history keys' ($dcfg.ai.ContainsKey('historyEnabled') -and $dcfg.ai.historyEnabled -eq $true -and $dcfg.ai.ContainsKey('historyMax') -and [int]$dcfg.ai.historyMax -ge 10)
Check 'default ai agent keys' ($dcfg.ai.ContainsKey('agent') -and $dcfg.ai.agent -eq $true -and $dcfg.ai.ContainsKey('vision') -and $dcfg.ai.ContainsKey('maxToolRounds') -and [int]$dcfg.ai.maxToolRounds -ge 1)
Check 'default island smartFade keys' ($dcfg.island.ContainsKey('smartFade') -and $dcfg.island.ContainsKey('fadeAlpha') -and [int]$dcfg.island.fadeAlpha -ge 60 -and [int]$dcfg.island.fadeAlpha -le 245)

# --- architecture ---
$arch = Get-WdArch
Check 'arch non-empty' ([string]$arch -ne '' -and $arch -eq ([string]$arch).ToUpper())
Check 'arm64 flag bool' ((Test-WdArm64) -is [bool])
Check 'arm64 flag matches arch' ((Test-WdArm64) -eq ($arch -eq 'ARM64'))

# --- hotkeys (including Win+Shift+W) ---
$hk = @(Get-WdHotkeyMap)
Check 'hotkey count 5' ($hk.Count -eq 5)
$hkDock = $hk | Where-Object { $_.Id -eq 1025 } | Select-Object -First 1
Check 'hotkey 1025 Win+Shift+W' ($null -ne $hkDock -and [int]$hkDock.Vk -eq 0x57 -and [uint32]$hkDock.Mods -eq 0x000C)
Check 'hotkey 1021 panel' (@($hk | Where-Object { $_.Id -eq 1021 -and [int]$_.Vk -eq 0x49 }).Count -eq 1)
Check 'hotkey names mention keys' ([string]$hkDock.Name -like '*Win+Shift+W*')

# --- AI tool specs / agent + vision gates ---
$specApp = Get-WdAiToolSpec 'open_app'
Check 'tool spec open_app' ($null -ne $specApp -and $specApp.function.name -eq 'open_app' -and @($specApp.function.parameters.required) -contains 'name')
Check 'tool spec unknown null' ($null -eq (Get-WdAiToolSpec 'not_a_tool'))
$script:WdCfg = @{ ai = @{ baseUrl = 'https://x/v1'; apiKey = 'sk-test'; model = 'm'; agent = $true; vision = $true } }
$toolsAll = @(Get-WdAiTools)
Check 'tools 11 with vision' ($toolsAll.Count -eq 11 -and @($toolsAll | Where-Object { $_.function.name -eq 'see_screen' }).Count -eq 1)
Check 'tools include mouse/keys/vision' (@($toolsAll | Where-Object { $_.function.name -eq 'mouse_click' }).Count -eq 1 -and @($toolsAll | Where-Object { $_.function.name -eq 'press_keys' }).Count -eq 1 -and @($toolsAll | Where-Object { $_.function.name -eq 'windynamic_action' }).Count -eq 1)
$script:WdCfg.ai.vision = $false
$toolsNoVision = @(Get-WdAiTools)
Check 'tools 10 without vision' ($toolsNoVision.Count -eq 10 -and @($toolsNoVision | Where-Object { $_.function.name -eq 'see_screen' }).Count -eq 0)
$script:WdCfg.ai.agent = $false
Check 'tools empty when agent off' (@(Get-WdAiTools).Count -eq 0)
Check 'agent/vision gates read config' ((Test-WdAiAgentEnabled) -eq $false -and (Test-WdAiVisionEnabled) -eq $false)
$script:WdCfg = $savedCfg
Check 'tool labels' ((Get-WdAiToolLabel 'open_app' @{ name = '记事本' }) -eq '打开 记事本' -and (Get-WdAiToolLabel 'mouse_click' @{ button = 'right'; double = $false }) -eq '点击右键' -and (Get-WdAiToolLabel 'press_keys' @{ keys = 'ctrl+c' }) -eq '按键 ctrl+c' -and (Get-WdAiToolLabel 'see_screen' @{}) -eq '截取屏幕')

# --- AI history (isolated temp path) ---
$tmpHist = Join-Path $env:TEMP ('wd_hist_' + [Guid]::NewGuid().ToString('N') + '.json')
$script:WdHistoryPath = $tmpHist
$script:AiSessions = $null
$script:AiSessionId = ''
$script:WdCfg = @{ ai = @{ historyEnabled = $true; historyMax = 3 } }
Check 'history disabled gate' (& { $script:WdCfg.ai.historyEnabled = $false; $r = -not (Test-WdAiHistoryEnabled); $script:WdCfg.ai.historyEnabled = $true; $r })
Check 'history limit clamp' ((Get-WdAiHistoryLimit) -eq 3)
Check 'history title trim/truncate' ((Get-WdAiSessionTitleFromText '  你好   世界  ') -eq '你好 世界' -and (Get-WdAiSessionTitleFromText ('一' * 40)).Length -eq 23 -and (Get-WdAiSessionTitleFromText '   ') -eq '新对话')
Check 'history time text just now' ((Format-WdAiTimeText (Get-Date).ToString('o')) -eq '刚刚')
Start-WdAiNewSession
Add-WdAiHistoryMessage 'user' '第一个问题'
Add-WdAiHistoryMessage 'assistant' '第一个回答'
$sess = Get-WdAiSessions
Check 'history session created' ($sess.Count -eq 1 -and [string]$sess[0].title -eq '第一个问题' -and $sess[0].messages.Count -eq 2 -and [int](Get-WdAiSessionMessageCount $sess[0]) -eq 1)
Check 'history persisted to disk' (Test-Path -LiteralPath $tmpHist)
$raw = Get-Content -LiteralPath $tmpHist -Raw -Encoding UTF8 | ConvertFrom-Json
Check 'history json shape' (@($raw.sessions).Count -eq 1 -and [string]$raw.sessions[0].messages[1].content -eq '第一个回答')
Add-WdAiHistoryMessage 'user' '第二个问题'
Add-WdAiHistoryMessage 'assistant' '第二个回答'
$sess = Get-WdAiSessions
Check 'history same session appended' ($sess.Count -eq 1 -and $sess[0].messages.Count -eq 4)
Start-WdAiNewSession
Add-WdAiHistoryMessage 'user' '另一个会话'
Add-WdAiHistoryMessage 'assistant' '另一个回答'
$sess = Get-WdAiSessions
Check 'history second session newest first' ($sess.Count -eq 2 -and [string]$sess[0].title -eq '另一个会话')
$firstId = [string]$sess[1].id
$op = Open-WdAiSession $firstId
$tr = @($script:AiHistory)
Check 'history open session restores transcript' ($op -eq $true -and $script:AiSessionId -eq $firstId -and $tr.Count -eq 4 -and [string]$tr[0].content -eq '第一个问题' -and [string]$script:AiQuestion -eq '第二个问题' -and [string]$script:AiAnswer -eq '第二个回答')
Check 'history open missing session noop' ((Open-WdAiSession 'no-such-id') -eq $false -and $script:AiSessionId -eq $firstId)
Add-WdAiHistoryMessage 'user' '失败的问题'
Check 'history rollback before' ((Find-WdAiSession $firstId).messages.Count -eq 5)
Remove-WdAiLastUserMessage
Check 'history rollback restored' ((Find-WdAiSession $firstId).messages.Count -eq 4)
Remove-WdAiSession $firstId
$sess = Get-WdAiSessions
Check 'history delete session' ($sess.Count -eq 1 -and $script:AiSessionId -eq '')
Clear-WdAiSessions
$sess = Get-WdAiSessions
Check 'history clear all' ($sess.Count -eq 0 -and -not (Test-Path -LiteralPath $tmpHist))
# limit enforcement
for ($i = 0; $i -lt 5; $i++) { Start-WdAiNewSession; Add-WdAiHistoryMessage 'user' ('会话' + $i); Add-WdAiHistoryMessage 'assistant' 'ok' }
$sess = Get-WdAiSessions
Check 'history max limit enforced' ($sess.Count -eq 3 -and [string]$sess[0].title -eq '会话4')
Clear-WdAiSessions
Remove-Item -LiteralPath $tmpHist -Force -ErrorAction SilentlyContinue
$script:WdCfg = $savedCfg
$script:WdHistoryPath = Join-Path $script:WdRoot 'config\ai-history.json'

Write-Host ("SELFTEST_RESULT pass={0} fail={1}" -f $script:SelftestPass, $script:SelftestFail)
$script:SelftestExit = $(if ($script:SelftestFail -eq 0) { 0 } else { 1 })
