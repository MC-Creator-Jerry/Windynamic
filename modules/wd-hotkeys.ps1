#requires -Version 5.1
# Windynamic global hotkeys (dot-sourced):
#   默认：Win+Shift+W 底部 AI 窗口 ｜ Ctrl+Alt+I 面板 ｜ Ctrl+Alt+Space AI 面板 ｜ Ctrl+Alt+O 一键优化 ｜ Ctrl+Alt+F 专注
#   所有组合键可在 设置 → 快捷键 中录制 / 清除 / 恢复默认（config\settings.json 的 hotkeys.bindings）

$script:WdHotkeyWin = $null
$script:WdHotkeyHandler = $null
$script:WdHotkeyIds = @{ Panel = 1021; Ai = 1022; Optimize = 1023; Focus = 1024; AiDock = 1025 }
$script:WdHotkeyDockLabel = 'Win+Shift+W'
$script:WdHotkeyDockFallback = $false
$script:WdHotkeyStatus = @{}

function Get-WdHotkeyItems {
    # 顺序即设置页显示顺序；Key 与 hotkeys.bindings 的键名、WdHotkeyIds 一致
    return @(
        @{ Key = 'Panel';    Id = 1021; Default = 'Ctrl+Alt+I';     Label = '展开灵动岛面板' }
        @{ Key = 'Ai';       Id = 1022; Default = 'Ctrl+Alt+Space'; Label = 'AI 对话面板' }
        @{ Key = 'AiDock';   Id = 1025; Default = 'Win+Shift+W';    Label = 'AI 底部窗口' }
        @{ Key = 'Optimize'; Id = 1023; Default = 'Ctrl+Alt+O';     Label = '一键优化' }
        @{ Key = 'Focus';    Id = 1024; Default = 'Ctrl+Alt+F';     Label = '开始 / 结束专注' }
    )
}

function Get-WdHotkeyKeyTable {
    # 按键名 → Virtual-Key（名称不区分大小写）
    $t = @{}
    foreach ($c in 65..90) { $t[[string][char]$c] = $c }
    foreach ($c in 48..57) { $t[[string][char]$c] = $c }
    for ($i = 1; $i -le 24; $i++) { $t['F' + $i] = 0x6F + $i }
    $t['Backspace'] = 0x08; $t['Tab'] = 0x09; $t['Enter'] = 0x0D; $t['Esc'] = 0x1B; $t['Space'] = 0x20
    $t['PgUp'] = 0x21; $t['PgDn'] = 0x22; $t['End'] = 0x23; $t['Home'] = 0x24
    $t['Left'] = 0x25; $t['Up'] = 0x26; $t['Right'] = 0x27; $t['Down'] = 0x28
    $t['Insert'] = 0x2D; $t['Delete'] = 0x2E
    return $t
}

function Get-WdHotkeyNameFromKeyCode {
    # WinForms KeyCode → 规范的按键名；不支持的键返回空串
    param([int]$KeyCode)
    if ($KeyCode -ge 0x30 -and $KeyCode -le 0x39) { return [string][char]$KeyCode }
    if ($KeyCode -ge 0x41 -and $KeyCode -le 0x5A) { return [string][char]$KeyCode }
    if ($KeyCode -ge 0x60 -and $KeyCode -le 0x69) { return [string][char]($KeyCode - 0x30) }   # 小键盘数字
    if ($KeyCode -ge 0x70 -and $KeyCode -le 0x87) { return ('F' + ($KeyCode - 0x70 + 1)) }
    switch ($KeyCode) {
        0x08 { return 'Backspace' }
        0x09 { return 'Tab' }
        0x0D { return 'Enter' }
        0x1B { return 'Esc' }
        0x20 { return 'Space' }
        0x21 { return 'PgUp' }
        0x22 { return 'PgDn' }
        0x23 { return 'End' }
        0x24 { return 'Home' }
        0x25 { return 'Left' }
        0x26 { return 'Up' }
        0x27 { return 'Right' }
        0x28 { return 'Down' }
        0x2D { return 'Insert' }
        0x2E { return 'Delete' }
    }
    return ''
}

function Format-WdHotkeyLabel {
    # 规范顺序：Win → Ctrl → Alt → Shift → 键名（与默认值 Win+Shift+W / Ctrl+Alt+I 保持一致）
    param([uint32]$Mods, [string]$Key)
    $parts = @()
    if ($Mods -band 0x0008) { $parts += 'Win' }
    if ($Mods -band 0x0002) { $parts += 'Ctrl' }
    if ($Mods -band 0x0001) { $parts += 'Alt' }
    if ($Mods -band 0x0004) { $parts += 'Shift' }
    $parts += [string]$Key
    return ($parts -join '+')
}

function ConvertTo-WdHotkeySpec {
    # 解析 "Ctrl+Alt+I" / "Win+Shift+W" 这类文本 → @{ Ok; Vk; Mods; Label; Error }
    # 空串返回 Ok=$false 但 Error 为空，调用方按“未绑定”处理
    param([string]$Label)
    $res = @{ Ok = $false; Vk = 0; Mods = [uint32]0; Label = ''; Error = '' }
    $s = ([string]$Label).Trim()
    if (-not $s) { return $res }
    $rawParts = @($s -split '\+')
    $parts = @()
    foreach ($p in $rawParts) {
        $q = $p.Trim()
        if ($q -ne '') { $parts += $q }
    }
    if ($parts.Count -eq 0) { $res.Error = '空快捷键'; return $res }
    if ($parts.Count -gt 5) { $res.Error = '组合键太长'; return $res }
    $mods = [uint32]0
    $keyName = ''
    for ($i = 0; $i -lt $parts.Count; $i++) {
        $p = $parts[$i]
        $low = $p.ToLowerInvariant()
        if ($low -eq 'ctrl' -or $low -eq 'control') { $mods = $mods -bor 0x0002; continue }
        if ($low -eq 'alt') { $mods = $mods -bor 0x0001; continue }
        if ($low -eq 'shift') { $mods = $mods -bor 0x0004; continue }
        if ($low -eq 'win' -or $low -eq 'windows') { $mods = $mods -bor 0x0008; continue }
        if ($i -ne ($parts.Count - 1)) { $res.Error = ('无法识别的修饰键：' + $p); return $res }
        $keyName = $p
    }
    if (-not $keyName) { $res.Error = '缺少主按键'; return $res }
    $kt = Get-WdHotkeyKeyTable
    $vk = -1
    if ($kt.ContainsKey($keyName)) { $vk = [int]$kt[$keyName] }
    if ($vk -lt 0) { $res.Error = ('不支持的按键：' + $keyName); return $res }
    if ($mods -eq 0) { $res.Error = '至少需要一个修饰键（Ctrl / Alt / Shift / Win）'; return $res }
    $canonKey = Get-WdHotkeyNameFromKeyCode $vk
    if (-not $canonKey) { $canonKey = $keyName }
    $res.Ok = $true
    $res.Vk = $vk
    $res.Mods = [uint32]$mods
    $res.Label = Format-WdHotkeyLabel ([uint32]$mods) $canonKey
    return $res
}

function Get-WdHotkeyBindings {
    # 当前生效的绑定表：Key → 规范组合键文本（'' 表示未绑定/停用）
    $out = @{}
    foreach ($it in (Get-WdHotkeyItems)) { $out[[string]$it.Key] = [string]$it.Default }
    try {
        if ($script:WdCfg -and $script:WdCfg.hotkeys -and ($script:WdCfg.hotkeys.bindings -is [hashtable])) {
            $b = $script:WdCfg.hotkeys.bindings
            foreach ($key in @($out.Keys)) {
                if (-not $b.ContainsKey($key)) { continue }
                $v = ([string]$b[$key]).Trim()
                if ($v -eq '') { $out[$key] = ''; continue }
                $sp = ConvertTo-WdHotkeySpec $v
                if ($sp.Ok) { $out[$key] = [string]$sp.Label }
            }
        }
    } catch { }
    return $out
}

function Get-WdHotkeyLabelFor {
    param([string]$Key)
    try {
        $b = Get-WdHotkeyBindings
        if ($b.ContainsKey($Key)) { return [string]$b[$Key] }
    } catch { }
    return ''
}

function Get-WdHotkeyDockLabel {
    if ([string]$script:WdHotkeyDockLabel) { return [string]$script:WdHotkeyDockLabel }
    return (Get-WdHotkeyLabelFor 'AiDock')
}

function Get-WdHotkeyMenuSuffix {
    # 托盘菜单文案后缀，如 '  (Ctrl+Alt+I)'；未绑定时返回空串
    param([string]$Key)
    $label = ''
    if ($Key -eq 'AiDock') { $label = Get-WdHotkeyDockLabel }
    else { $label = Get-WdHotkeyLabelFor $Key }
    if (-not [string]$label) { return '' }
    return ('  (' + [string]$label + ')')
}

function Get-WdHotkeySummaryText {
    $b = Get-WdHotkeyBindings
    $n = 0
    foreach ($key in @($b.Keys)) { if ([string]$b[$key]) { $n++ } }
    if ($n -eq 0) { return '全局热键：当前未绑定任何快捷键，可在「快捷键」页录制' }
    return ('全局热键：已绑定 ' + $n + ' 个动作，可在「快捷键」页录制 / 修改 / 清除')
}

function Get-WdAiDockHotkeyCandidates {
    # 首选 Win+Shift+W；若被系统/其他程序占用，则依次回退到可用的组合键
    return @(
        @{ Vk = 0x57; Mods = [uint32]0x000C; Label = 'Win+Shift+W' },
        @{ Vk = 0x57; Mods = [uint32]0x0003; Label = 'Ctrl+Alt+W' },
        @{ Vk = 0x4B; Mods = [uint32]0x000C; Label = 'Win+Shift+K' },
        @{ Vk = 0x57; Mods = [uint32]0x0005; Label = 'Alt+Shift+W' }
    )
}

function Get-WdHotkeyMap {
    # 注册用映射表（按配置绑定生成；未绑定或非法值不会注册）
    $bindings = Get-WdHotkeyBindings
    $out = @()
    foreach ($it in (Get-WdHotkeyItems)) {
        $label = [string]$bindings[[string]$it.Key]
        $spec = ConvertTo-WdHotkeySpec $label
        $enabled = ($label -ne '' -and $spec.Ok)
        $shown = $(if ($label -ne '') { $label } else { '未设置' })
        $out += @{
            Id = [int]$it.Id
            Key = [string]$it.Key
            Vk = $(if ($enabled) { [int]$spec.Vk } else { 0 })
            Mods = $(if ($enabled) { [uint32]$spec.Mods } else { [uint32]0 })
            Label = $label
            Enabled = $enabled
            Name = ([string]$it.Label + ' (' + $shown + ')')
            Action = [string]$it.Label
        }
    }
    return $out
}

function Initialize-WdHotkeyWindow {
    if ('WdHotkeyWindow' -as [type]) { return $true }
    try {
        Add-Type -TypeDefinition @'
using System;
using System.Windows.Forms;
public class WdHotkeyWindow : NativeWindow {
    public event Action<int> Hotkey;
    public WdHotkeyWindow() {
        CreateParams cp = new CreateParams();
        cp.Caption = "WindynamicHotkeySink";
        CreateHandle(cp);
    }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x0312) {
            try { if (Hotkey != null) Hotkey(m.WParam.ToInt32()); } catch { }
        }
        base.WndProc(ref m);
    }
}
'@ -ReferencedAssemblies 'System.Windows.Forms' -ErrorAction Stop
        return $true
    } catch {
        Write-WdLog ("hotkey window init failed: " + $_.Exception.Message)
        return $false
    }
}

function Invoke-WdRegisterHotkey {
    param($Win, [int]$Id, [uint32]$Mods, [int]$Vk)
    try {
        # MOD_NOREPEAT (0x4000)：按住不连发，防止反复开关
        return [bool][WdNative]::RegisterHotKey($Win.Handle, $Id, [uint32]($Mods -bor 0x4000), [uint32]$Vk)
    } catch { return $false }
}

function Register-WdHotkeys {
    Unregister-WdHotkeys
    $script:WdHotkeyStatus = @{}
    $cfgDock = Get-WdHotkeyLabelFor 'AiDock'
    $script:WdHotkeyDockLabel = $cfgDock
    $script:WdHotkeyDockFallback = $false
    if (-not $script:WdCfg.hotkeys.enabled) {
        Write-WdLog 'hotkeys disabled'
        try { Update-WdTrayHotkeyLabels } catch { }
        return
    }
    if (-not (Initialize-WdNative)) { return }
    if (-not (Initialize-WdHotkeyWindow)) { return }
    try {
        $w = New-Object WdHotkeyWindow
        $script:WdHotkeyWin = $w
        $script:WdHotkeyHandler = {
            param($id)
            try {
                switch ([int]$id) {
                    1021 { Show-WdIslandPanel }
                    1022 { Show-WdIslandAi }
                    1023 { Invoke-WdOptimizeAction }
                    1024 { Toggle-WdFocus }
                    1025 { Toggle-WdAiDock }
                }
            } catch { Write-WdLog ("hotkey action: " + $_.Exception.Message) }
        }
        $w.add_Hotkey($script:WdHotkeyHandler)
        $used = @{}
        $failed = @()
        foreach ($m in (Get-WdHotkeyMap)) {
            $st = @{ Ok = $false; Label = [string]$m.Label; Note = '' }
            if (-not $m.Enabled) {
                $st.Note = '未绑定，已跳过'
                $script:WdHotkeyStatus[[string]$m.Key] = $st
                Write-WdLog ('hotkey skipped (unbound): ' + [string]$m.Action)
                continue
            }
            $combo = ('{0}:{1}' -f [uint32]$m.Mods, [int]$m.Vk)
            $ok = $false
            $finalLabel = [string]$m.Label
            if ($used.ContainsKey($combo)) {
                Write-WdLog ('hotkey duplicate in config, skipped: ' + [string]$m.Name)
            } else {
                $ok = Invoke-WdRegisterHotkey $w ([int]$m.Id) ([uint32]$m.Mods) ([int]$m.Vk)
            }
            if (-not $ok -and [string]$m.Key -eq 'AiDock') {
                # AI 底部窗口被占用：依次回退到候选组合键
                foreach ($cand in (Get-WdAiDockHotkeyCandidates)) {
                    $ck = ('{0}:{1}' -f [uint32]$cand.Mods, [int]$cand.Vk)
                    if ([string]$cand.Label -eq [string]$m.Label -or $used.ContainsKey($ck)) { continue }
                    if (Invoke-WdRegisterHotkey $w ([int]$m.Id) ([uint32]$cand.Mods) ([int]$cand.Vk)) {
                        $ok = $true
                        $finalLabel = [string]$cand.Label
                        $script:WdHotkeyDockFallback = $true
                        $used[$ck] = [string]$m.Key
                        break
                    }
                }
            } elseif (-not $ok) {
                # 自定义组合键失效时尝试回退到该动作的默认组合键
                foreach ($it in (Get-WdHotkeyItems)) {
                    if ([string]$it.Key -ne [string]$m.Key) { continue }
                    if ([string]$it.Default -eq [string]$m.Label) { break }
                    $ds = ConvertTo-WdHotkeySpec ([string]$it.Default)
                    if (-not $ds.Ok -or [string]$ds.Label -eq [string]$m.Label) { break }
                    $dk = ('{0}:{1}' -f [uint32]$ds.Mods, [int]$ds.Vk)
                    if ($used.ContainsKey($dk)) { break }
                    if (Invoke-WdRegisterHotkey $w ([int]$m.Id) ([uint32]$ds.Mods) ([int]$ds.Vk)) {
                        $ok = $true
                        $finalLabel = [string]$ds.Label
                        $used[$dk] = [string]$m.Key
                    }
                    break
                }
            }
            if ($ok) {
                $used[$combo] = [string]$m.Key
                $st.Ok = $true
                $st.Label = $finalLabel
                if ($finalLabel -ne [string]$m.Label) { $st.Note = '原组合键被占用，已回退为 ' + $finalLabel }
                if ([string]$m.Key -eq 'AiDock') { $script:WdHotkeyDockLabel = $finalLabel }
                Write-WdLog ('hotkey registered: ' + [string]$m.Action + ' (' + $finalLabel + ')')
            } else {
                $st.Note = '注册失败，可能被系统或其他程序占用'
                $failed += ([string]$m.Action + ' (' + [string]$m.Label + ')')
                Write-WdLog ('hotkey not registered: ' + [string]$m.Name)
            }
            $script:WdHotkeyStatus[[string]$m.Key] = $st
        }
        try { Update-WdTrayHotkeyLabels } catch { }
        if ($script:WdHotkeyDockFallback) {
            Write-WdLog ('AI dock hotkey unavailable -> fallback: ' + [string]$script:WdHotkeyDockLabel)
            try { Show-WdToast ('原定热键被占用，AI 底部窗口改用 ' + [string]$script:WdHotkeyDockLabel) 5200 } catch { }
        }
        if (@($failed).Count -gt 0) {
            Write-WdLog ('hotkey register failed for: ' + (@($failed) -join '; '))
            try { Show-WdToast ('这些快捷键注册失败（可能被占用）：' + (@($failed) -join '、') + '；可在 设置 → 快捷键 修改') 6000 } catch { }
        }
    } catch {
        Write-WdLog ("hotkey register failed: " + $_.Exception.Message)
    }
}

function Unregister-WdHotkeys {
    $w = $script:WdHotkeyWin
    if ($w -and 'WdNative' -as [type]) {
        foreach ($id in @($script:WdHotkeyIds.Values)) {
            try { [void][WdNative]::UnregisterHotKey($w.Handle, [int]$id) } catch { }
        }
        try { $w.DestroyHandle() } catch { }
    }
    $script:WdHotkeyWin = $null
    $script:WdHotkeyHandler = $null
}
