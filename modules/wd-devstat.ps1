#requires -Version 5.1
# Windynamic 设备状态检测（dot-sourced）：麦克风 / 摄像头占用、录屏进程、多显示器。
# 后台 runspace 轮询（约 3 秒一轮），结果写入同步哈希表供灵动岛绘制状态图标条。

$script:WdDevStat = [hashtable]::Synchronized(@{
    Mic = $false        # 麦克风使用中
    Cam = $false        # 摄像头使用中
    Rec = $false        # 录屏进行中（识别到常见录屏软件进程）
    CheckedAt = [DateTime]::MinValue
})
$script:WdDevRun = [hashtable]::Synchronized(@{ Running = $false })
$script:WdDevPs = $null

function Start-WdDevStatWatcher {
    if ($script:WdDevPs) { return }
    try {
        $script:WdDevRun.Running = $true
        $ps = [powershell]::Create()
        $null = $ps.AddScript({
            param($State, $Run)
            $recNames = '^(obs|obs64|obs32|bdcam|bandicam|screenpresso|camstudio|captura|vokoscreen|loom|xsplit|gamebarftserver|snagit|fscapture|screenrec)$'
            $bases = @{
                'microphone' = @(
                    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone',
                    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone\NonPackaged'
                )
                'webcam' = @(
                    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\webcam',
                    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\webcam\NonPackaged'
                )
            }
            while ($Run.Running) {
                foreach ($cap in @('microphone', 'webcam')) {
                    $use = $false
                    foreach ($base in $bases[$cap]) {
                        try {
                            if (-not (Test-Path $base)) { continue }
                            foreach ($k in (Get-ChildItem $base -ErrorAction SilentlyContinue)) {
                                $p = Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue
                                $stProp = $p.PSObject.Properties['LastUsedTimeStart']
                                if ($null -eq $stProp) { continue }
                                $spProp = $p.PSObject.Properties['LastUsedTimeStop']
                                $stopVal = 0
                                if ($spProp -and $spProp.Value) { $stopVal = [int64]$spProp.Value }
                                if ($stopVal -eq 0) { $use = $true; break }
                            }
                        } catch { }
                        if ($use) { break }
                    }
                    if ($cap -eq 'microphone') { $State.Mic = $use } else { $State.Cam = $use }
                }
                $rec = $false
                try { $rec = (@(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName.ToLowerInvariant() -match $recNames }).Count -gt 0) } catch { }
                $State.Rec = $rec
                $State.CheckedAt = Get-Date
                $n = 0
                while ($Run.Running -and $n -lt 30) { Start-Sleep -Milliseconds 100; $n++ }
            }
        }).AddArgument($script:WdDevStat).AddArgument($script:WdDevRun)
        $script:WdDevPs = $ps
        [void]$ps.BeginInvoke()
    } catch {
        Write-WdLog ("devstat watcher start failed: " + $_.Exception.Message)
        $script:WdDevPs = $null
    }
}

function Stop-WdDevStatWatcher {
    try { $script:WdDevRun.Running = $false } catch { }
    try { if ($script:WdDevPs) { $script:WdDevPs.Dispose() } } catch { }
    $script:WdDevPs = $null
    $script:WdDevStat.Mic = $false
    $script:WdDevStat.Cam = $false
    $script:WdDevStat.Rec = $false
}

function Reset-WdDevStat {
    # 测试用
    $script:WdDevStat.Mic = $false
    $script:WdDevStat.Cam = $false
    $script:WdDevStat.Rec = $false
}
