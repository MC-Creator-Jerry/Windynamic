#requires -Version 5.1
# Windynamic global hotkeys (dot-sourced):
#   Win+Shift+W 唤起 / 收起 底部 AI 窗口 ｜ Ctrl+Alt+I 面板 ｜ Ctrl+Alt+Space AI 面板 ｜ Ctrl+Alt+O 一键优化 ｜ Ctrl+Alt+F 专注

$script:WdHotkeyWin = $null
$script:WdHotkeyHandler = $null
$script:WdHotkeyIds = @{ Panel = 1021; Ai = 1022; Optimize = 1023; Focus = 1024; AiDock = 1025 }
$script:WdHotkeyDockLabel = 'Win+Shift+W'
$script:WdHotkeyDockFallback = $false

function Get-WdHotkeyDockLabel {
    return [string]$script:WdHotkeyDockLabel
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
    return @(
        @{ Id = 1021; Vk = 0x49; Mods = [uint32]0x0003; Name = '面板 (Ctrl+Alt+I)' },
        @{ Id = 1022; Vk = 0x20; Mods = [uint32]0x0003; Name = 'AI 面板 (Ctrl+Alt+Space)' },
        @{ Id = 1023; Vk = 0x4F; Mods = [uint32]0x0003; Name = '一键优化 (Ctrl+Alt+O)' },
        @{ Id = 1024; Vk = 0x46; Mods = [uint32]0x0003; Name = '专注 (Ctrl+Alt+F)' },
        @{ Id = 1025; Vk = 0x57; Mods = [uint32]0x000C; Name = 'AI 底部窗口 (Win+Shift+W)' }
    )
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

function Register-WdHotkeys {
    Unregister-WdHotkeys
    if (-not $script:WdCfg.hotkeys.enabled) { return }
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
        $script:WdHotkeyDockLabel = 'Win+Shift+W'
        $script:WdHotkeyDockFallback = $false
        foreach ($m in (Get-WdHotkeyMap)) {
            $ok = $false
            $usedLabel = [string]$m.Name
            if ([int]$m.Id -eq 1025) {
                foreach ($cand in (Get-WdAiDockHotkeyCandidates)) {
                    $tryOk = $false
                    # MOD_NOREPEAT (0x4000)：按住不连发，防止反复开关
                    try { $tryOk = [WdNative]::RegisterHotKey($w.Handle, [int]$m.Id, [uint32]($cand.Mods -bor 0x4000), [uint32]$cand.Vk) } catch { }
                    if ($tryOk) {
                        $ok = $true
                        $script:WdHotkeyDockLabel = [string]$cand.Label
                        if ([string]$cand.Label -ne 'Win+Shift+W') { $script:WdHotkeyDockFallback = $true }
                        $usedLabel = 'AI 底部窗口 (' + [string]$cand.Label + ')'
                        break
                    }
                }
            } else {
                try { $ok = [WdNative]::RegisterHotKey($w.Handle, [int]$m.Id, [uint32]($m.Mods -bor 0x4000), [uint32]$m.Vk) } catch { }
                if ($ok) { $usedLabel = [string]$m.Name }
            }
            if ($ok) { Write-WdLog ('hotkey registered: ' + $usedLabel) }
            else { Write-WdLog ('hotkey not registered: ' + [string]$m.Name) }
        }
        if ($script:WdHotkeyDockFallback) {
            Write-WdLog ('Win+Shift+W unavailable -> AI dock hotkey fallback: ' + $script:WdHotkeyDockLabel)
            try { Show-WdToast ('Win+Shift+W 已被其他程序占用，AI 底部窗口改用 ' + $script:WdHotkeyDockLabel) 5200 } catch { }
            try { Update-WdTrayDockLabel } catch { }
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
