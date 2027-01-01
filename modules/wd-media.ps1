#requires -Version 5.1
# Windynamic media module (dot-sourced): 读取/控制 Windows 正在播放的媒体（SMTC）。
# 采用后台 runspace 轮询，不阻塞界面线程；控件只做播放/暂停/上一首/下一首，不改系统设置。

$script:WdMedia = [hashtable]::Synchronized(@{
    Available = $false      # 环境是否支持 SMTC（Win10 1809+）
    Active = $false         # 是否有媒体会话
    Playing = $false        # 是否正在播放
    Title = ''
    Artist = ''
    App = ''
    DominantColor = ''      # 封面主色 #RRGGBB（呼吸点颜色来源，空表示无）
    ColorAt = [DateTime]::MinValue
    LastThumbKey = ''
    CheckedAt = [DateTime]::MinValue
})
$script:WdMediaRun = [hashtable]::Synchronized(@{ Running = $false; Command = ''; PollMs = 2000 })
$script:WdMediaPs = $null
$script:WdMediaHandle = $null

function Start-WdMediaWatcher {
    if ($script:WdMediaPs) { return }
    try {
        $script:WdMediaRun.Running = $true
        $script:WdMediaRun.Command = ''
        $ps = [powershell]::Create()
        [void]$ps.AddScript({
            param($State, $Run)
            Add-Type -AssemblyName System.Runtime.WindowsRuntime -ErrorAction SilentlyContinue
            Add-Type -AssemblyName System.Drawing -ErrorAction SilentlyContinue
            $asTaskGeneric = $null
            $mgr = $null
            try {
                $asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
                    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
                })[0]
                $null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
                $null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties, Windows.Media.Control, ContentType = WindowsRuntime]
                $State.Available = $true
            } catch {
                $State.Available = $false
                $Run.Running = $false
                return
            }
            function Await-Op($op, $type) {
                try {
                    $t = $asTaskGeneric.MakeGenericMethod($type).Invoke($null, @($op))
                    if ($t.Wait(2500)) { return $t.Result }
                } catch { }
                return $null
            }
            # 取媒体封面（SMTC 缩略图）主色：统计出现最多的颜色（轻微偏向饱和色），
            # 亮度压到 90-210 之间保证深浅背景下呼吸点都可见。
            function Get-WdThumbDominantColor {
                param($Mp)
                try {
                    $ref = $Mp.GetThumbnail()
                    if (-not $ref) { return '' }
                    $streamType = [Windows.Storage.Streams.IRandomAccessStreamWithContentType, Windows.Storage.Streams, ContentType = WindowsRuntime]
                    $s2 = Await-Op ($ref.OpenReadAsync()) $streamType
                    if (-not $s2) { return '' }
                    $size = [int]$s2.Size
                    if ($size -le 0 -or $size -gt 8388608) { return '' }
                    $dr = New-Object Windows.Storage.Streams.DataReader($s2)
                    $loadType = [uint32]
                    $n = Await-Op ($dr.LoadAsync([uint32]$size)) $loadType
                    if (-not $n -or $n -lt $size) { try { $dr.Close() } catch { }; return '' }
                    $bytes = New-Object byte[] $n
                    $dr.ReadBytes($bytes)
                    try { $dr.Close() } catch { }
                    $ms = New-Object System.IO.MemoryStream(, $bytes)
                    $bmp = New-Object System.Drawing.Bitmap($ms)
                    $small = New-Object System.Drawing.Bitmap($bmp, 24, 24)
                    $bmp.Dispose()
                    $scores = @{}
                    for ($y = 0; $y -lt 24; $y++) {
                        for ($x = 0; $x -lt 24; $x++) {
                            $c = $small.GetPixel($x, $y)
                            $r5 = ($c.R -shr 4) -band 15; $g5 = ($c.G -shr 4) -band 15; $b5 = ($c.B -shr 4) -band 15
                            $key = ($r5 -shl 8) -bor ($g5 -shl 4) -bor $b5
                            $sat = [Math]::Max($r5, [Math]::Max($g5, $b5)) - [Math]::Min($r5, [Math]::Min($g5, $b5))
                            if ($scores.ContainsKey($key)) { $scores[$key] += (1.0 + $sat * 0.35) }
                            else { $scores[$key] = (1.0 + $sat * 0.35) }
                        }
                    }
                    $small.Dispose()
                    $best = 0; $bestScore = -1.0
                    foreach ($k in $scores.Keys) { if ($scores[$k] -gt $bestScore) { $bestScore = $scores[$k]; $best = $k } }
                    if ($bestScore -le 0) { return '' }
                    $r = (($best -shr 8) -band 15) * 17
                    $g = (($best -shr 4) -band 15) * 17
                    $b = ($best -band 15) * 17
                    $lum = 0.2126 * $r + 0.7152 * $g + 0.0722 * $b
                    if ($lum -lt 90) {
                        $f = [Math]::Min(3.0, 90.0 / [Math]::Max(1.0, $lum))
                        $r = [Math]::Min(255, [int]($r * $f)); $g = [Math]::Min(255, [int]($g * $f)); $b = [Math]::Min(255, [int]($b * $f))
                    } elseif ($lum -gt 210) {
                        $f = 210.0 / [Math]::Max(1.0, $lum)
                        $r = [int]($r * $f); $g = [int]($g * $f); $b = [int]($b * $f)
                    }
                    return ('#{0:X2}{1:X2}{2:X2}' -f $r, $g, $b)
                } catch { return '' }
            }
            $lastPoll = [DateTime]::MinValue
            try {
                $lastPoll = [DateTime]::MinValue
                while ($Run.Running) {
                    # 处理控制命令（播放/暂停/切歌）
                    $cmd = [string]$Run.Command
                    if ($cmd) {
                        $Run.Command = ''
                        try {
                            if ($null -eq $mgr) { $mgr = Await-Op ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]) }
                            $cs = $null
                            if ($mgr) { $cs = $mgr.GetCurrentSession() }
                            if ($cs) {
                                switch ($cmd) {
                                    'toggle'   { [void](Await-Op ($cs.TryTogglePlayPauseAsync()) ([bool])) }
                                    'next'     { [void](Await-Op ($cs.TrySkipNextAsync()) ([bool])) }
                                    'previous' { [void](Await-Op ($cs.TrySkipPreviousAsync()) ([bool])) }
                                }
                            }
                        } catch { }
                        $lastPoll = [DateTime]::MinValue
                    }
                    # 轮询媒体状态
                    if (((Get-Date) - $lastPoll).TotalMilliseconds -ge [int]$Run.PollMs) {
                        $lastPoll = Get-Date
                        try {
                            if ($null -eq $mgr) { $mgr = Await-Op ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]) }
                            $sess = $null
                            if ($mgr) { $sess = $mgr.GetCurrentSession() }
                            if ($sess) {
                                $title = ''; $artist = ''; $playing = $false
                                try {
                                    $info = $sess.GetPlaybackInfo()
                                    if ($info) { $playing = ($info.PlaybackStatus.ToString() -eq 'Playing') }
                                } catch { }
                                try {
                                    $mp = Await-Op ($sess.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
                                    if ($mp) {
                                        $title = [string]$mp.Title
                                        $artist = [string]$mp.Artist
                                    }
                                } catch { }
                                # 封面主色：正在播放且曲目变化（或超过 40 秒未刷新）时取一次缩略图
                                if ($playing -and $mp) {
                                    $key = $title + '|' + $artist
                                    $stale = ((Get-Date) - $State.ColorAt).TotalSeconds -gt 40
                                    if (($key -ne [string]$State.LastThumbKey) -or $stale) {
                                        $State.LastThumbKey = $key
                                        $col = Get-WdThumbDominantColor $mp
                                        try {
                                            $State.DominantColor = [string]$col
                                            $State.ColorAt = Get-Date
                                        } catch { }
                                    }
                                }
                                $State.Active = $true
                                $State.Playing = $playing
                                $State.Title = $title
                                $State.Artist = $artist
                                try { $State.App = [string]$sess.SourceAppUserModelId } catch { }
                                $State.CheckedAt = Get-Date
                            } else {
                                $State.Active = $false
                                $State.Playing = $false
                                $State.Title = ''
                                $State.Artist = ''
                                $State.App = ''
                                $State.DominantColor = ''
                                $State.CheckedAt = Get-Date
                            }
                        } catch { }
                    }
                    Start-Sleep -Milliseconds 250
                }
            } catch { }
        }).AddArgument($script:WdMedia).AddArgument($script:WdMediaRun)
        $script:WdMediaHandle = $ps.BeginInvoke()
        $script:WdMediaPs = $ps
    } catch {
        Write-WdLog ("media watcher start failed: " + $_.Exception.Message)
        $script:WdMediaPs = $null
    }
}

function Stop-WdMediaWatcher {
    try { $script:WdMediaRun.Running = $false } catch { }
    try {
        if ($script:WdMediaPs) { $script:WdMediaPs.Dispose() }
    } catch { }
    $script:WdMediaPs = $null
    $script:WdMediaHandle = $null
    try { $script:WdMedia.Active = $false } catch { }
}

function Send-WdMediaCommand {
    param([string]$Name)
    if ($Name -notin @('toggle', 'next', 'previous')) { return }
    try { $script:WdMediaRun.Command = $Name } catch { }
}

function Test-WdMediaActive {
    if (-not $script:WdMedia) { return $false }
    return ([bool]$script:WdMedia.Active -and ([string]$script:WdMedia.Title -ne ''))
}

function Get-WdMediaLabel {
    # 紧凑态/面板里显示的曲目文案
    $m = $script:WdMedia
    if (-not $m -or -not $m.Active) { return '' }
    $title = [string]$m.Title
    $artist = [string]$m.Artist
    if (-not $title) { $title = '未知曲目' }
    if ($artist) { return ($title + ' - ' + $artist) }
    return $title
}

function Reset-WdMediaState {
    # 测试用：重置为无媒体状态
    try {
        $script:WdMedia.Available = $false
        $script:WdMedia.Active = $false
        $script:WdMedia.Playing = $false
        $script:WdMedia.Title = ''
        $script:WdMedia.Artist = ''
        $script:WdMedia.App = ''
        $script:WdMedia.DominantColor = ''
        $script:WdMedia.LastThumbKey = ''
    } catch { }
}
