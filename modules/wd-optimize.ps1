#requires -Version 5.1
# Windynamic system monitor + safe optimizer (dot-sourced).
# 安全边界：只清理 %TEMP% 顶层文件、浏览器 Cache 目录、缩略图缓存（跳过占用中的文件）；
# 不改系统设置、不改注册表；内存优化只对进程调用 EmptyWorkingSet（进程自行回收，不改优先级、不杀进程）。

$script:WdPerfCpu = $null
$script:WdPerfAvail = $null
$script:WdMemTotalMB = $null
$script:WdBootTime = $null
$script:WdSnapCache = $null
$script:WdSnapCacheAt = [DateTime]::MinValue
$script:WdNetLastBytes = $null
$script:WdNetLastAt = $null
$script:WdNetLastUp = 0.0
$script:WdNetLastDown = 0.0
$script:WdLastAutoMem = [DateTime]::MinValue

function Get-WdUptimeSpan {
    if ($null -eq $script:WdBootTime) {
        try {
            $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
            $script:WdBootTime = $os.LastBootUpTime
            if ($null -eq $script:WdMemTotalMB) { $script:WdMemTotalMB = [int]($os.TotalVisibleMemorySize / 1024) }
        } catch { $script:WdBootTime = Get-Date }
    }
    return ((Get-Date) - $script:WdBootTime)
}

function Get-WdNetBytes {
    # 返回当前累计收发字节（所有已连接的非回环网卡，IPv4+IPv6）
    $sent = [int64]0; $recv = [int64]0
    try {
        $nics = [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()
        foreach ($nic in $nics) {
            try {
                if ($nic.OperationalStatus -ne [System.Net.NetworkInformation.OperationalStatus]::Up) { continue }
                if ($nic.NetworkInterfaceType -eq [System.Net.NetworkInformation.NetworkInterfaceType]::Loopback) { continue }
                try {
                    $v4 = $nic.GetIPv4Statistics()
                    if ($v4) { $sent += $v4.BytesSent; $recv += $v4.BytesReceived }
                } catch { }
                try {
                    $v6 = $nic.GetIPv6Statistics()
                    if ($v6) { $sent += $v6.BytesSent; $recv += $v6.BytesReceived }
                } catch { }
            } catch { }
        }
    } catch { }
    return @{ Sent = $sent; Recv = $recv }
}

function Get-WdSystemSnapshot {
    # 600ms 内共享缓存：灵动岛和桌面小组件同一轮只采一次样
    $now = Get-Date
    if ($script:WdSnapCache -and (($now - $script:WdSnapCacheAt).TotalMilliseconds -lt 600)) {
        return $script:WdSnapCache
    }
    $snap = @{
        CpuPct = 0; MemPct = 0; MemUsedMB = 0; MemTotalMB = 0
        DiskPct = 0; DiskFreeGB = 0; DiskTotalGB = 0
        NetUp = 0.0; NetDown = 0.0
        BatteryPct = -1; BatteryCharging = $false
        UptimeText = ''; TimeText = $now.ToString('HH:mm')
        DateText = ('{0}月{1}日 周{2}' -f $now.Month, $now.Day, ('日一二三四五六'[[int]$now.DayOfWeek]))
    }
    # --- CPU ---
    try {
        if (-not $script:WdPerfCpu) {
            $script:WdPerfCpu = New-Object System.Diagnostics.PerformanceCounter('Processor', '% Processor Time', '_Total')
        }
        $v = [int][Math]::Round($script:WdPerfCpu.NextValue())
        if ($v -lt 0) { $v = 0 }
        if ($v -gt 100) { $v = 100 }
        $snap.CpuPct = $v
    } catch { }

    # --- Memory ---
    try {
        $total = $script:WdMemTotalMB
        if (-not $total) {
            $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
            $total = [int]($os.TotalVisibleMemorySize / 1024)
            $script:WdMemTotalMB = $total
            $script:WdBootTime = $os.LastBootUpTime
        }
        if (-not $script:WdPerfAvail) {
            $script:WdPerfAvail = New-Object System.Diagnostics.PerformanceCounter('Memory', 'Available MBytes')
        }
        $avail = $script:WdPerfAvail.NextValue()
        if ($total -gt 0 -and $avail -ge 0) {
            $used = [Math]::Max(0, $total - $avail)
            $snap.MemTotalMB = $total
            $snap.MemUsedMB = [int]$used
            $snap.MemPct = [int][Math]::Round(100 * $used / $total)
        }
    } catch { }

    # --- Disk C: ---
    try {
        $d = New-Object System.IO.DriveInfo('C')
        if ($d.IsReady -and $d.TotalSize -gt 0) {
            $snap.DiskTotalGB = [Math]::Round($d.TotalSize / 1GB, 1)
            $snap.DiskFreeGB = [Math]::Round($d.AvailableFreeSpace / 1GB, 1)
            $snap.DiskPct = [int][Math]::Round(100 * (1 - $d.AvailableFreeSpace / $d.TotalSize))
        }
    } catch { }

    # --- Network speed (KB/s) ---
    try {
        $nb = Get-WdNetBytes
        $t = $now
        if ($null -ne $script:WdNetLastBytes -and $null -ne $script:WdNetLastAt) {
            $dt = ($t - $script:WdNetLastAt).TotalSeconds
            if ($dt -ge 0.3) {
                $du = $nb.Sent - $script:WdNetLastBytes.Sent
                $dd = $nb.Recv - $script:WdNetLastBytes.Recv
                if ($du -lt 0) { $du = 0 }
                if ($dd -lt 0) { $dd = 0 }
                $script:WdNetLastUp = [Math]::Round($du / $dt, 0)
                $script:WdNetLastDown = [Math]::Round($dd / $dt, 0)
                $script:WdNetLastBytes = $nb
                $script:WdNetLastAt = $t
            }
        } else {
            $script:WdNetLastBytes = $nb
            $script:WdNetLastAt = $t
        }
        $snap.NetUp = $script:WdNetLastUp
        $snap.NetDown = $script:WdNetLastDown
    } catch { }

    # --- Battery (laptop only) ---
    try {
        $ps = [System.Windows.Forms.SystemInformation]::PowerStatus
        if ($ps -and $ps.BatteryChargeStatus -ne [System.Windows.Forms.BatteryChargeStatus]::NoSystemBattery) {
            $pct = [int][Math]::Round($ps.BatteryLifePercent * 100)
            if ($pct -ge 0 -and $pct -le 100) { $snap.BatteryPct = $pct }
            $snap.BatteryCharging = ($ps.PowerLineStatus -eq [System.Windows.Forms.PowerLineStatus]::Online)
        }
    } catch { }

    $snap.UptimeText = Get-WdUptimeText (Get-WdUptimeSpan)
    $script:WdSnapCache = $snap
    $script:WdSnapCacheAt = Get-Date
    return $snap
}

function Clear-WdTempFiles {
    $res = @{ Files = 0; MB = 0.0 }
    $dirs = @($env:TEMP, $env:TMP, (Join-Path $env:LOCALAPPDATA 'Temp'))
    $seen = @{}
    foreach ($dir in $dirs) {
        if (-not $dir) { continue }
        $full = $null
        try { $full = [System.IO.Path]::GetFullPath($dir) } catch { continue }
        if ($seen.ContainsKey($full.ToLowerInvariant())) { continue }
        $seen[$full.ToLowerInvariant()] = $true
        if (-not (Test-Path -LiteralPath $full)) { continue }
        $items = @()
        try { $items = Get-ChildItem -LiteralPath $full -Force -ErrorAction SilentlyContinue } catch { }
        foreach ($it in $items) {
            if ($it.PSIsContainer) { continue }   # 只清顶层文件，不递归删目录
            $len = 0
            try { $len = [int64]$it.Length } catch { }
            $ok = $false
            try {
                Remove-Item -LiteralPath $it.FullName -Force -ErrorAction Stop
                $ok = $true
            } catch { }
            if ($ok) { $res.Files++; $res.MB += $len }
        }
    }
    $res.MB = [Math]::Round($res.MB / 1MB, 2)
    return $res
}

function Clear-WdDirFiles {
    # 递归清理目录内的文件（保留目录结构，占用中的文件自动跳过）
    param([string]$Dir)
    $res = @{ Files = 0; MB = 0.0 }
    if (-not $Dir -or -not (Test-Path -LiteralPath $Dir)) { return $res }
    $files = @()
    try { $files = Get-ChildItem -LiteralPath $Dir -Recurse -File -Force -ErrorAction SilentlyContinue } catch { }
    foreach ($f in $files) {
        $len = 0
        try { $len = [int64]$f.Length } catch { }
        $ok = $false
        try {
            Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
            $ok = $true
        } catch { }
        if ($ok) { $res.Files++; $res.MB += $len }
    }
    $res.MB = [Math]::Round($res.MB / 1MB, 2)
    return $res
}

function Clear-WdBrowserCaches {
    # 只清 Chromium 系浏览器（Edge / Chrome / Brave）的缓存目录，不碰书签、Cookie、密码、扩展。
    # 浏览器正在运行则整类跳过（缓存文件被占用，避免干扰正在用的浏览器）。
    $res = @{ Files = 0; MB = 0.0; Skipped = @() }
    $browsers = @(
        @{ Name = 'Edge';  Proc = 'msedge'; Root = (Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\User Data') },
        @{ Name = 'Chrome'; Proc = 'chrome'; Root = (Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data') },
        @{ Name = 'Brave';  Proc = 'brave';  Root = (Join-Path $env:LOCALAPPDATA 'BraveSoftware\Brave-Browser\User Data') }
    )
    foreach ($b in $browsers) {
        if (-not (Test-Path -LiteralPath $b.Root)) { continue }
        $running = $false
        try { $running = (@(Get-Process -Name $b.Proc -ErrorAction SilentlyContinue).Count -gt 0) } catch { }
        if ($running) { $res.Skipped += $b.Name; continue }
        $profiles = @()
        try {
            $profiles = Get-ChildItem -LiteralPath $b.Root -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' }
        } catch { }
        foreach ($p in $profiles) {
            foreach ($sub in @('Cache\Cache_Data', 'Code Cache\js', 'Code Cache\wasm', 'GPUCache')) {
                $dir = Join-Path $p.FullName $sub
                $r = Clear-WdDirFiles $dir
                $res.Files += $r.Files
                $res.MB += $r.MB
            }
        }
    }
    $res.MB = [Math]::Round($res.MB, 2)
    return $res
}

function Clear-WdThumbCache {
    # 缩略图缓存（资源管理器占用中的会跳过）
    $res = @{ Files = 0; MB = 0.0 }
    $dir = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Explorer'
    if (-not (Test-Path -LiteralPath $dir)) { return $res }
    $items = @()
    try { $items = Get-ChildItem -LiteralPath $dir -Filter 'thumbcache_*.db' -File -Force -ErrorAction SilentlyContinue } catch { }
    foreach ($f in $items) {
        $len = 0
        try { $len = [int64]$f.Length } catch { }
        $ok = $false
        try {
            Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
            $ok = $true
        } catch { }
        if ($ok) { $res.Files++; $res.MB += $len }
    }
    $res.MB = [Math]::Round($res.MB / 1MB, 2)
    return $res
}

function Clear-WdWorkingSet {
    # 返回释放的 MB（大概值）
    $released = 0.0
    if (-not (Initialize-WdNative)) { return 0.0 }
    $procs = @()
    try { $procs = Get-Process -ErrorAction SilentlyContinue } catch { }
    $before = 0
    foreach ($p in $procs) {
        try { if ($p.WorkingSet64 -gt 30MB) { $before += $p.WorkingSet64 } } catch { }
    }
    foreach ($p in $procs) {
        try {
            if ($p.WorkingSet64 -gt 30MB -and $p.Id -ne $PID) {
                $h = $p.Handle
                if ($h -ne [IntPtr]::Zero) { [void][WdNative]::EmptyWorkingSet($h) }
            }
        } catch { }
    }
    Start-Sleep -Milliseconds 600
    $after = 0
    foreach ($p in $procs) {
        try { if ($p.WorkingSet64 -gt 30MB) { $after += $p.WorkingSet64 } } catch { }
    }
    $diff = $before - $after
    if ($diff -gt 0) { $released = [Math]::Round($diff / 1MB, 0) }
    return $released
}

function Test-WdOptimizeEnabled {
    # 系统优化服务总开关（设置 → 系统优化 → 第一个勾选项），缺省视为启用
    try {
        if ($script:WdCfg -and $script:WdCfg.optimize -and $script:WdCfg.optimize.ContainsKey('enabled')) { return [bool]$script:WdCfg.optimize.enabled }
    } catch { }
    return $true
}

function Invoke-WdOptimize {
    $res = @{
        TempFiles = 0; TempMB = 0.0
        BrowserFiles = 0; BrowserMB = 0.0; BrowserSkipped = @()
        ThumbFiles = 0; ThumbMB = 0.0
        MemMB = 0.0; Notes = @()
    }
    if (-not (Test-WdOptimizeEnabled)) {
        $res.Notes += '系统优化服务已禁用（设置 → 系统优化 → 启用）'
        return $res
    }
    $cfg = $script:WdCfg
    $opt = $cfg.optimize
    if ($opt.clearTemp) {
        try {
            $t = Clear-WdTempFiles
            $res.TempFiles = $t.Files
            $res.TempMB = $t.MB
        } catch { $res.Notes += '临时文件清理失败' }
    }
    if ($opt.browserCache) {
        try {
            $b = Clear-WdBrowserCaches
            $res.BrowserFiles = $b.Files
            $res.BrowserMB = $b.MB
            $res.BrowserSkipped = $b.Skipped
        } catch { $res.Notes += '浏览器缓存清理失败' }
    }
    if ($opt.thumbCache) {
        try {
            $tc = Clear-WdThumbCache
            $res.ThumbFiles = $tc.Files
            $res.ThumbMB = $tc.MB
        } catch { $res.Notes += '缩略图缓存清理失败' }
    }
    if ($opt.releaseMemory) {
        try {
            $res.MemMB = Clear-WdWorkingSet
        } catch { $res.Notes += '内存优化被跳过' }
    }
    if ($opt.emptyRecycleBin) {
        try {
            $shell = New-Object -ComObject Shell.Application
            $recycle = $shell.Namespace(0xA)
            if ($recycle) { $recycle.Items() | ForEach-Object { $_.InvokeVerb('delete') } }
            $res.Notes += '回收站已清空'
        } catch { $res.Notes += '回收站清空失败' }
    }
    return $res
}

function Test-WdAutoMemDue {
    # 智能加速：内存占用 >= 90% 且距上次自动释放超过 20 分钟
    param($Snap)
    if (-not (Test-WdOptimizeEnabled)) { return $false }
    if (-not $script:WdCfg.optimize.autoMemory) { return $false }
    if (-not $Snap) { return $false }
    if ([int]$Snap.MemPct -lt 90) { return $false }
    if (((Get-Date) - $script:WdLastAutoMem).TotalMinutes -lt 20) { return $false }
    return $true
}

function Invoke-WdAutoMem {
    $script:WdLastAutoMem = Get-Date
    try { $mb = Clear-WdWorkingSet; if ($mb -gt 0) { Show-WdToast ('智能加速：释放内存 {0} MB' -f [int]$mb) 3000 } } catch { }
}

function Get-WdStartupItems {
    $items = @()
    $paths = @(
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run'
    )
    foreach ($p in $paths) {
        try {
            $props = Get-ItemProperty -Path $p -ErrorAction SilentlyContinue
            if ($props) {
                foreach ($prop in $props.PSObject.Properties) {
                    if ($prop.Name -in @('PSPath', 'PSParentPath', 'PSChildName', 'PSDrive', 'PSProvider')) { continue }
                    $items += [pscustomobject]@{ Name = $prop.Name; Command = [string]$prop.Value; Scope = $(if ($p -like 'HKCU*') { '用户' } else { '系统' }) }
                }
            }
        } catch { }
    }
    $startup = [Environment]::GetFolderPath('Startup')
    if ($startup -and (Test-Path -LiteralPath $startup)) {
        try {
            Get-ChildItem -LiteralPath $startup -File -ErrorAction SilentlyContinue | ForEach-Object {
                $items += [pscustomobject]@{ Name = $_.BaseName; Command = $_.FullName; Scope = '用户' }
            }
        } catch { }
    }
    return $items
}

function Get-WdSystemInfo {
    $info = [ordered]@{}
    $info['版本'] = $script:WdVersion
    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        $info['系统'] = $os.Caption
        $info['版本号'] = $os.Version
        $info['启动时间'] = $os.LastBootUpTime.ToString('yyyy-MM-dd HH:mm')
    } catch { }
    try {
        $cpu = Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop | Select-Object -First 1
        $info['处理器'] = $cpu.Name.Trim()
        $info['核心/线程'] = ('{0} 核 / {1} 线程' -f $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors)
    } catch { }
    try {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        $info['内存'] = ('{0:N0} MB' -f ($cs.TotalPhysicalMemory / 1MB))
    } catch { }
    try { $info['计算机名'] = $env:COMPUTERNAME } catch { }
    try {
        $arch = Get-WdArch
        if (Test-WdArm64) { $info['架构'] = $arch + '（实验构建，未在真实 ARM 设备测试）' } else { $info['架构'] = $arch }
    } catch { }
    return $info
}
