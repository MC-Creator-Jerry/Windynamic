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
Check 'config hotkey bindings default' ($cfg.hotkeys.ContainsKey('bindings') -and [string]$cfg.hotkeys.bindings.AiDock -eq 'Win+Shift+W' -and [string]$cfg.hotkeys.bindings.Panel -eq 'Ctrl+Alt+I')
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
Check 'default service switches on' ($dcfg.ai.enabled -eq $true -and $dcfg.optimize.enabled -eq $true -and $dcfg.island.enabled -eq $true -and $dcfg.widgets.enabled -eq $true -and $dcfg.hotkeys.enabled -eq $true -and $dcfg.otp.enabled -eq $true -and $dcfg.update.enabled -eq $true)
Check 'default island mini/alt keys' ($dcfg.island.ContainsKey('mode') -and [string]$dcfg.island.mode -eq 'normal' -and $dcfg.island.ContainsKey('altClickWhenCovered') -and $dcfg.island.altClickWhenCovered -eq $true)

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
$spA = ConvertTo-WdHotkeySpec 'ctrl+shift+1'
Check 'hotkey parse canonical' ($spA.Ok -and [int]$spA.Vk -eq 0x31 -and [uint32]$spA.Mods -eq 0x0006 -and [string]$spA.Label -eq 'Ctrl+Shift+1')
$spB = ConvertTo-WdHotkeySpec 'Win+F12'
Check 'hotkey parse Win+F12' ($spB.Ok -and [int]$spB.Vk -eq 0x7B -and [uint32]$spB.Mods -eq 0x0008 -and [string]$spB.Label -eq 'Win+F12')
$spE = ConvertTo-WdHotkeySpec ''
Check 'hotkey parse empty unbound' ((-not $spE.Ok) -and [string]$spE.Error -eq '')
Check 'hotkey parse rejects' ((-not (ConvertTo-WdHotkeySpec 'W').Ok) -and (-not (ConvertTo-WdHotkeySpec 'Ctrl+Alt+Foo').Ok) -and (-not (ConvertTo-WdHotkeySpec 'Ctrl+Alt').Ok))
Check 'hotkey key names' ((Get-WdHotkeyNameFromKeyCode 0x57) -eq 'W' -and (Get-WdHotkeyNameFromKeyCode 0x7B) -eq 'F12' -and (Get-WdHotkeyNameFromKeyCode 0x20) -eq 'Space' -and (Get-WdHotkeyNameFromKeyCode 0x01) -eq '')
$hkSavedCfg = $script:WdCfg
$script:WdCfg = @{ hotkeys = @{ enabled = $true; bindings = @{ Panel = 'Ctrl+Shift+1'; Ai = ''; AiDock = 'Win+Shift+W'; Optimize = 'Ctrl+Alt+O'; Focus = 'Ctrl+Alt+F' } } }
$hb = Get-WdHotkeyBindings
Check 'hotkey bindings custom/cleared' ([string]$hb['Panel'] -eq 'Ctrl+Shift+1' -and [string]$hb['Ai'] -eq '' -and [string]$hb['AiDock'] -eq 'Win+Shift+W')
$hm2 = @(Get-WdHotkeyMap)
$hmPanel = $hm2 | Where-Object { $_.Key -eq 'Panel' } | Select-Object -First 1
$hmAi = $hm2 | Where-Object { $_.Key -eq 'Ai' } | Select-Object -First 1
Check 'hotkey map follows binding' ([int]$hmPanel.Vk -eq 0x31 -and [uint32]$hmPanel.Mods -eq 0x0006 -and $hmPanel.Enabled -eq $true -and $hmAi.Enabled -eq $false)
Check 'hotkey menu suffix' ((Get-WdHotkeyMenuSuffix 'Panel') -eq '  (Ctrl+Shift+1)' -and (Get-WdHotkeyMenuSuffix 'Ai') -eq '')
$script:WdCfg = $hkSavedCfg
Check 'hotkey bindings restored' ((Get-WdHotkeyBindings)['Ai'] -eq 'Ctrl+Alt+Space')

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
# 损坏 JSON 自愈：备份坏文件并从空列表开始
Set-Content -LiteralPath $tmpHist -Value '{ this is not valid json' -Encoding UTF8
$script:AiSessions = $null
$sess = Get-WdAiSessions
$brokenFiles = @(Get-ChildItem -LiteralPath (Split-Path -Parent $tmpHist) -Filter ((Split-Path -Leaf $tmpHist) + '.broken-*.json') -ErrorAction SilentlyContinue)
Check 'history corrupt self-heal' ($sess.Count -eq 0 -and $brokenFiles.Count -ge 1 -and -not (Test-Path -LiteralPath $tmpHist))
foreach ($bf in $brokenFiles) { Remove-Item -LiteralPath $bf.FullName -Force -ErrorAction SilentlyContinue }
Remove-Item -LiteralPath $tmpHist -Force -ErrorAction SilentlyContinue

# --- AI 按键护栏 / 工具边界 ---
Check 'ai key guard blocks win+l' ((Test-WdAiKeyBlocked -Parts @('win', 'l') -Vk 0x4C) -eq $true)
Check 'ai key guard blocks win+u' ((Test-WdAiKeyBlocked -Parts @('win', 'u') -Vk 0x55) -eq $true)
Check 'ai key guard allows normal keys' ((Test-WdAiKeyBlocked -Parts @('ctrl', 'c') -Vk 0x43) -eq $false -and (Test-WdAiKeyBlocked -Parts @('win', 'e') -Vk 0x45) -eq $false)

# --- 窗口 / 原生 / 几何稳定性 ---
$nativeOk = Initialize-WdNative
Check 'native init for guard tests' ($nativeOk -eq $true)
if ($nativeOk) {
    Check 'native IsTopMost zero handle' ([bool][WdNative]::IsTopMost([IntPtr]::Zero) -eq $false)
}
$oldScale = $script:WdScale
if (-not $script:WdScale) { $script:WdScale = 1.0 }
$script:WdCfg = @{ widgets = @{ x = 99999; y = 99999 } }
$wb = Get-WdWidgetsBounds
$wa0 = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
Check 'widgets bounds clamped on screen' ($wb.W -gt 0 -and $wb.H -gt 0 -and $wb.X -ge $wa0.Left -and $wb.Y -ge $wa0.Top -and ($wb.X + $wb.W) -le $wa0.Right -and ($wb.Y + $wb.H) -le $wa0.Bottom)
$script:WdCfg = $savedCfg
$script:WdScale = $oldScale
Check 'fullscreen check decoupled function exists' ([bool](Get-Command Update-WdFullscreenMode -ErrorAction SilentlyContinue))

# --- 日志轮转 ---
$tmpLog = Join-Path $env:TEMP ('wd_log_' + [Guid]::NewGuid().ToString('N') + '.log')
$oldLogPath = $script:WdLogFile
Set-Content -LiteralPath $tmpLog -Value ('x' * 1100000) -Encoding ASCII
$script:WdLogFile = $tmpLog
Write-WdLog 'rotate-test-entry'
Check 'log rotation archives old file' ((Test-Path -LiteralPath ($tmpLog + '.old')) -and (Test-Path -LiteralPath $tmpLog) -and ((Get-Item -LiteralPath $tmpLog).Length -lt 4096) -and ((Get-Content -LiteralPath $tmpLog -Raw -Encoding UTF8) -match 'rotate-test-entry'))
Remove-Item -LiteralPath $tmpLog -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath ($tmpLog + '.old') -Force -ErrorAction SilentlyContinue
$script:WdLogFile = $oldLogPath
$script:WdCfg = $savedCfg
$script:WdHistoryPath = Join-Path $script:WdRoot 'config\ai-history.json'

# ---------- 验证码助手 ----------
$otpSavedCfg = $script:WdCfg
$script:WdCfg = Get-WdConfig
Check 'otp config defaults' ([int]$script:WdCfg.otp.httpPort -eq 27131 -and [bool]$script:WdCfg.otp.clipboard)
Check 'otp extract keyword after' ([string](Get-WdOtpExtractCode '您的验证码是 482913，10 分钟内有效') -eq '482913')
Check 'otp extract code is' ([string](Get-WdOtpExtractCode '【京东】your code is 583921') -eq '583921')
Check 'otp extract code before keyword' ([string](Get-WdOtpExtractCode '123456 是您的验证码') -eq '123456')
Check 'otp extract dashed code' ([string](Get-WdOtpExtractCode '验证码：482-913') -eq '482913')
Check 'otp extract alnum code' ([string](Get-WdOtpExtractCode 'OTP code: G7K2M9') -eq 'G7K2M9')
Check 'otp extract otp keyword' ([string](Get-WdOtpExtractCode '您的 OTP 728461，请勿泄露') -eq '728461')
Check 'otp extract rejects plain text' ($null -eq (Get-WdOtpExtractCode '今天天气不错，适合散步'))
Check 'otp extract rejects year' ($null -eq (Get-WdOtpExtractCode '2026年 新年活动：无需验证码也能参加') -or [string](Get-WdOtpExtractCode '2026年 新年活动：无需验证码也能参加') -ne '2026')
Check 'otp extract rejects barcode word' ($null -eq (Get-WdOtpExtractCode '请出示 barcode 84291 入场'))
Clear-WdOtpItems
Check 'otp add returns new' ([bool](Add-WdOtpItem -Code '111222' -Source '自测'))
Check 'otp dedupe same code' (-not (Add-WdOtpItem -Code '111222' -Source '自测'))
Check 'otp second code accepted' ([bool](Add-WdOtpItem -Code '333444' -Source '自测'))
Check 'otp latest is newest' ([string](Get-WdOtpLatest) -eq '333444')
Check 'otp items newest first' ((Get-WdOtpItems).Count -eq 2 -and [string](Get-WdOtpItems)[0].Code -eq '333444')
$savedOtpMax = [int]$script:WdCfg.otp.maxItems
$script:WdCfg.otp.maxItems = 3
[void](Add-WdOtpItem -Code '555666' -Source '自测')
[void](Add-WdOtpItem -Code '777888' -Source '自测')
Check 'otp list cap enforced' ((Get-WdOtpItems).Count -eq 3 -and [string](Get-WdOtpItems)[0].Code -eq '777888')
$script:WdCfg.otp.maxItems = $savedOtpMax
Check 'otp add from text' ([bool](Add-WdOtpFromText '验证码 903217，10 分钟内有效' '自测'))
Clear-WdOtpItems
Check 'otp clear empties list' ((Get-WdOtpItems).Count -eq 0 -and [string](Get-WdOtpLatest) -eq '')
$script:WdCfg = $otpSavedCfg

# --- notify（消息通知）---
$script:WdCfg = Get-WdConfig
$notifySavedCfg = $script:WdCfg
Check 'notify config defaults' ([int]$script:WdCfg.notify.port -eq 27132 -and [bool]$script:WdCfg.notify.enabled)
Check 'notify add returns new' ([bool](Add-WdNotifyItem -Title '标题一' -Text '内容一' -Source '自测'))
Check 'notify unread counts' ((Get-WdNotifyUnread) -eq 1)
Check 'notify add second' ([bool](Add-WdNotifyItem -Title '标题二' -Text '内容二'))
Check 'notify newest first' ([string](Get-WdNotifyItems)[0].Title -eq '标题二')
Check 'notify empty rejected' (-not (Add-WdNotifyItem -Title '' -Text ''))
Check 'notify dedupe burst' (-not (Add-WdNotifyItem -Title '标题二' -Text '内容二'))
Mark-WdNotifyRead 0
Check 'notify mark read' ((Get-WdNotifyUnread) -eq 1)
$savedNotifyMax = [int]$script:WdCfg.notify.maxItems
$script:WdCfg.notify.maxItems = 3
[void](Add-WdNotifyItem -Title '三' -Text '3'); [void](Add-WdNotifyItem -Title '四' -Text '4'); [void](Add-WdNotifyItem -Title '五' -Text '5')
Check 'notify list cap enforced' ((Get-WdNotifyItems).Count -eq 3)
$script:WdCfg.notify.maxItems = $savedNotifyMax
Clear-WdNotifyItems
Check 'notify clear empties' ((Get-WdNotifyItems).Count -eq 0 -and (Get-WdNotifyUnread) -eq 0)
# Update-WdNotify 汇入（Pending 队列 → 列表）
$script:NotifyShared.Pending.Add(@{ Title = '推送标题'; Text = '推送内容'; Source = '测试' }) | Out-Null
Check 'notify drain pending' ([bool](Update-WdNotify) -and [string](Get-WdNotifyItems)[0].Title -eq '推送标题' -and (Get-WdNotifyUnread) -eq 1)
Clear-WdNotifyItems
$script:WdCfg = $notifySavedCfg

# --- devstat（设备状态）---
Check 'devstat defaults off' (([bool]$script:WdDevStat.Mic) -eq $false -and ([bool]$script:WdDevStat.Cam) -eq $false -and ([bool]$script:WdDevStat.Rec) -eq $false)
# 多显示器机器上「显示器」图标可能常亮，取基线数比较（返回 ArrayList，用 .Count 取条数）
$devBaseline = (Get-WdDevIconList).Count
Check 'dev icon baseline sane' ($devBaseline -ge 0 -and $devBaseline -le 1)
$script:WdDevStat.Mic = $true
$devList = Get-WdDevIconList
Check 'dev icon mic shows' ($devList.Count -eq ($devBaseline + 1) -and [string]$devList[0].Glyph -eq 'mic')
$script:WdDevStat.Cam = $true; $script:WdDevStat.Rec = $true
Check 'dev icon three shows' ((Get-WdDevIconList).Count -eq ($devBaseline + 3))
Reset-WdDevStat
Check 'dev icon reset' ((Get-WdDevIconList).Count -eq $devBaseline)
Check 'glyph mic nonempty' ((Get-WdGlyph 'mic').Length -eq 1)
Check 'glyph bell nonempty' ((Get-WdGlyph 'bell').Length -eq 1)
Check 'glyph monitor nonempty' ((Get-WdGlyph 'monitor').Length -eq 1)
# 断言不能依赖用户本机配置（settings.json 里可能开了秒显示）：先强制关闭再比较
$secondsSaved = $false
try { $secondsSaved = [bool]$script:WdCfg.island.showSeconds } catch { }
$script:WdCfg.island.showSeconds = $false
Check 'compact extra width idle baseline' ((Get-WdCompactExtraWidth) -eq ((17 * $devBaseline) + 26))   # +26 = 常驻铃铛
$script:WdCfg.island.showSeconds = $true
Check 'compact extra width seconds' ((Get-WdCompactExtraWidth) -ge 36)
$script:WdCfg.island.showSeconds = $secondsSaved

# --- theme（深浅模式）---
$thLight = Get-WdTheme 'cyan' -Light
Check 'light theme is light' ($thLight.Text.R -lt 60 -and $thLight.BgBottom.R -gt 180)
$thDark = Get-WdTheme 'cyan'
Check 'dark theme is dark' ($thDark.Text.R -gt 200 -and $thDark.BgBottom.R -lt 40)
Check 'light accent unchanged' ($thLight.Accent.R -eq $thDark.Accent.R -and $thLight.Accent.G -eq $thDark.Accent.G)
$savedAppMode = 'dark'
try { $savedAppMode = [string]$script:WdCfg.appearance.mode } catch { }
$script:WdCfg.appearance.mode = 'dark'
$null = Update-WdThemeMode
Check 'theme mode dark applies' (-not [bool]$script:WdThemeIsLight)
$script:WdCfg.appearance.mode = 'light'
$themeChanged = Update-WdThemeMode
Check 'theme mode light applies' ([bool]$themeChanged -and [bool]$script:WdThemeIsLight)
$script:WdCfg.appearance.mode = $savedAppMode
[void](Update-WdThemeMode)

# --- 截图工具识别（进程名正则口径与 Update-WdFullscreenMode 一致）---
Check 'screenshot proc name matches' ('screenclipe' -match '^(screenclipe|snippingtool|snipaste|sharex|greenshot|lightshot|lightscreen|gyazo|gyazowin|picpick|hprsnap|fscapture|flameshot|ksnip|snagit)$')
Check 'game proc not screenshot' ('explorer' -notmatch '^(screenclipe|snippingtool|snipaste|sharex|greenshot|lightshot|lightscreen|gyazo|gyazowin|picpick|hprsnap|fscapture|flameshot|ksnip|snagit)$')

# --- 小灵动岛模式 / Alt 遮挡模式 / 服务总开关 ---
$switchSaved = $script:WdCfg
$stateSaved0 = $script:IslState
$gameSaved0 = $script:IslGameMode
Reset-WdMediaState
Check 'ai enabled gate default true' ((Test-WdAiEnabled) -eq $true)
Check 'optimize enabled gate default true' ((Test-WdOptimizeEnabled) -eq $true)
$script:WdCfg = @{ island = @{ mode = 'mini'; altClickWhenCovered = $true; smartFade = $true; fadeAlpha = 150 } }
Check 'mini mode flag reads config' ((Test-WdIslandMiniMode) -eq $true)
Check 'alt cover flag reads config' ((Test-WdIslandAltCover) -eq $true)
$script:IslState = 'compact'; $script:IslGameMode = $false
Update-WdIslandTarget
Check 'mini idle target small' ($script:IslTarget.W -eq $script:IslWMini -and $script:IslTarget.H -eq $script:IslHMini -and $script:IslWMini -lt $script:IslWCompact)
$script:WdMedia.Active = $true; $script:WdMedia.Playing = $true; $script:WdMedia.Title = '晴天'; $script:WdMedia.Artist = '周杰伦'
Update-WdIslandTarget
Check 'mini media target expands' ($script:IslTarget.W -eq $script:IslWMedia -and $script:IslTarget.H -eq 44)
Reset-WdMediaState
$script:WdCfg = @{ island = @{ mode = 'normal'; altClickWhenCovered = $false; smartFade = $true; fadeAlpha = 150 } }
Check 'normal mode flags off' ((Test-WdIslandMiniMode) -eq $false -and (Test-WdIslandAltCover) -eq $false)
Update-WdIslandTarget
Check 'normal idle target unaffected' ($script:IslTarget.W -ge $script:IslWCompact -and $script:IslTarget.H -eq 44)
$script:WdCfg = @{ ai = @{ enabled = $false; baseUrl = 'https://x/v1'; apiKey = 'sk-test'; model = 'm' }; optimize = @{ enabled = $false; autoMemory = $true } }
Check 'ai enabled gate off' ((Test-WdAiEnabled) -eq $false)
Check 'optimize enabled gate off' ((Test-WdOptimizeEnabled) -eq $false)
Check 'auto mem off when optimize disabled' ((Test-WdAutoMemDue @{ MemPct = 99 }) -eq $false)
$rOptOff = Invoke-WdOptimize
Check 'optimize returns disabled note' (@($rOptOff.Notes).Count -ge 1 -and [string]$rOptOff.Notes[0] -like '*禁用*' -and [int]$rOptOff.TempFiles -eq 0 -and [int]$rOptOff.MemMB -eq 0)
$script:IslState = $stateSaved0; $script:IslGameMode = $gameSaved0
$script:WdCfg = $switchSaved
[void](Update-WdIslandTarget)

# --- 灵动岛帧渲染：UpdateLayeredWindow 逐像素透明（不再用色键 / Region / WM_PAINT 闪烁路径）---
[void](Initialize-WdNative)
Check 'native layered frame api present' (('WdNative' -as [type]) -ne $null -and ([WdNative].GetMethod('PushLayeredFrame') -ne $null) -and ([WdNative].GetMethod('UpdateLayeredWindow') -ne $null))
Check 'native dib frame api present' (('WdNative' -as [type]) -ne $null -and ([WdNative].GetMethod('EnsureDib') -ne $null) -and ([WdNative].GetMethod('CopyToDib') -ne $null) -and ([WdNative].GetMethod('PushLayeredDib') -ne $null) -and ([WdNative].GetMethod('DestroyDib') -ne $null))
Check 'island frame renderer defined' ((Get-Command Update-WdIslandFrame -ErrorAction SilentlyContinue) -ne $null)
$islandSrc = [string](Get-Content -Raw -LiteralPath (Join-Path $script:WdRoot 'modules\wd-island.ps1'))
Check 'island uses layered frame not colorkey' ($islandSrc -notmatch 'SetKeyedAlpha' -and $islandSrc -notmatch 'SetRoundRegion' -and $islandSrc -notmatch 'Add_Paint' -and $islandSrc -match 'PushLayeredDib' -and $islandSrc -notmatch 'GetHdc\(\)' -and $islandSrc -match 'Format32bppPArgb')
Check 'island ai input hosted separately' ($islandSrc -match 'IslAiHost' -and $islandSrc -notmatch '\$f\.Controls\.Add\(\$tb\)')

# --- 第十轮优化回归：本批修复的源码级断言 ---
$coreSrc = [string](Get-Content -Raw -LiteralPath (Join-Path $script:WdRoot 'modules\wd-core.ps1'))
$traySrc = [string](Get-Content -Raw -LiteralPath (Join-Path $script:WdRoot 'modules\wd-tray.ps1'))
$notifySrc = [string](Get-Content -Raw -LiteralPath (Join-Path $script:WdRoot 'modules\wd-notify.ps1'))
$otpSrc = [string](Get-Content -Raw -LiteralPath (Join-Path $script:WdRoot 'modules\wd-otp.ps1'))
$aiSrc = [string](Get-Content -Raw -LiteralPath (Join-Path $script:WdRoot 'modules\wd-ai.ps1'))
$widgetsSrc = [string](Get-Content -Raw -LiteralPath (Join-Path $script:WdRoot 'modules\wd-widgets.ps1'))
Check 'config atomic save with bak' ($coreSrc -match 'settings\.json\.bak' -and $coreSrc -match '\.tmp' -and $coreSrc -match 'config restored from')
Check 'measure bitmap cached' ($coreSrc -match 'WdMeasureG' -and $coreSrc -notmatch 'New-Object System\.Drawing\.Bitmap\(8, 8\)\r?\n\s*\$g = ')
Check 'exit disposes mutex and timers' ($traySrc -match 'WdMutex\.Dispose' -and $traySrc -match 'WdSignalTimer = \$null')
Check 'notify pending capped' ($notifySrc -match 'Pending\.Count -lt 100')
Check 'otp pending capped' ($otpSrc -match 'Pending\.Count -lt 100' -and $otpSrc -match '\(\?im\)')
Check 'ai tool optimize gated' ($aiSrc -match 'Test-WdOptimizeEnabled')
Check 'ai tool loop limit pre-checked' ($aiSrc -match '进入本轮前已到上限')
Check 'widgets stop resets state' ($widgetsSrc -match 'WdgSnap = \$null')
# 2027.0101.1218：遮挡判定按 z 序（岛下面的窗口不算遮挡）+ 面板头部去掉重复的 CPU/内存指标卡、时间区加宽
Check 'cover check is z-order aware' ($coreSrc -match 'hw == ownHwnd\) return false')
Check 'cover calls pass own hwnd' (([regex]::Matches($islandSrc, '\[uint32\]\$PID, \$f\.Handle\)')).Count -eq 2)
Check 'panel header drops cpu/mem chips' ($islandSrc -notmatch 'chipW = 104' -and $islandSrc -match '20 10 200 38')
# 2027.0101.1312（测试版）：去掉收起按钮 + 鼠标离开自动缩回 + 按钮 2 字化
Check 'panel drops collapse button' ($islandSrc -notmatch "'collapse', '收起'")
Check 'panel buttons two-char labels' ($islandSrc -match "@\('opt', '优化'\)" -and $islandSrc -match "@\('otp', '验证'\)" -and $islandSrc -match "@\('notify', '消息'\)" -and $islandSrc -notmatch "@\('ai', 'AI'\)")
Check 'auto collapse default 200ms' ($coreSrc -match 'autoCollapseMs = 200' -and $islandSrc -notmatch 'autoCollapseMs\) -gt 1200')
# 2027.0101.1330：常驻铃铛 + 微信/QQ 本地 IM 消息检测
Check 'compact bell always on' ($islandSrc -match '\$x \+= 26   # 常驻消息铃铛' -and $islandSrc -notmatch 'if \(\$unread -gt 0\) \{ \$bellW')
Check 'im watch config default on' ($coreSrc -match 'imWatch = \$true' -and $notifySrc -match 'function Start-WdImWatch')
# 2027.0101.1400（测试版）：Windows 通知中心全量同步（含正文）+ 左播放器/右消息/下方 AI 搜索框
Check 'center watcher reads toast text via com' ($notifySrc -match 'RoGetActivationFactory' -and $notifySrc -match 'IUserNotificationListener' -and $notifySrc -match 'GetTextElements' -and $notifySrc -match 'function Get-WdCenterItems')
Check 'center items merged into panel' ($islandSrc -match 'function Get-WdPanelMessages' -and $islandSrc -match 'msg_row:' -and $islandSrc -match 'Shared\.Center|Get-WdCenterItems')
Check 'panel layout player left messages right ai search bottom' ($islandSrc -match '\$script:IslWPanel = 600\.0' -and $islandSrc -match '\$script:IslHPanelBase = 356\.0' -and $islandSrc -match 'IslAiPlaceholder = ''在此输入你的问题或需求''' -and $islandSrc -match 'Draw-WdPillButton \$G \(\$W - 86\.0\)' -and $islandSrc -match '\$script:IslState -eq ''ai'' -or \$script:IslState -eq ''panel''')

# 游戏模式 + 媒体同时激活：目标尺寸应是游戏胶囊（绘制顺序修复的对应目标断言）
$gmSaved = $script:IslGameMode
$cfgSaved9 = $script:WdCfg
Reset-WdMediaState
$script:WdCfg = @{ island = @{ mode = 'normal'; altClickWhenCovered = $false; smartFade = $true; fadeAlpha = 150; compactCycle = $true; showSeconds = $false } }
$script:IslState = 'compact'; $script:IslGameMode = $true
$script:WdMedia.Active = $true; $script:WdMedia.Playing = $true; $script:WdMedia.Title = '晴天'; $script:WdMedia.Artist = '周杰伦'
Update-WdIslandTarget
Check 'game+media target is game pill' ($script:IslTarget.W -eq 136.0 -and $script:IslTarget.H -eq 26.0)
$script:IslGameMode = $gmSaved
$script:WdCfg = $cfgSaved9
Reset-WdMediaState
[void](Update-WdIslandTarget)

Write-Host ("SELFTEST_RESULT pass={0} fail={1}" -f $script:SelftestPass, $script:SelftestFail)
$script:SelftestExit = $(if ($script:SelftestFail -eq 0) { 0 } else { 1 })
