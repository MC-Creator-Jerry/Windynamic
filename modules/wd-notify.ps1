#requires -Version 5.1
# Windynamic 消息通知（dot-sourced）：本机 HTTP 接收任何来源的消息推送，
# 灵动岛收起态显示任务栏样式的消息铃铛（带未读数），点开看消息列表。
# 全局状态：$script:NotifyItems（UI 线程，最新在前）/ $script:NotifyShared（跨 runspace 共享）

$script:NotifyItems = New-Object System.Collections.ArrayList
$script:NotifyUnread = 0
$script:NotifyShared = @{
    Running = $false
    Pending = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
    HttpUp  = $false
    LastErr = ''
    ImUp    = $false
}
$script:NotifyHttpPs = $null

# 新增一条（UI 线程调用）；返回 $true 表示有新消息
function Add-WdNotifyItem {
    param([string]$Title, [string]$Text, [string]$Source = '')
    if (-not $Title -and -not $Text) { return $false }
    $now = Get-Date
    # 与最新一条完全相同则只刷新时间（防连点重复）
    if ($script:NotifyItems.Count -gt 0) {
        $top = $script:NotifyItems[0]
        if ([string]$top.Title -eq [string]$Title -and [string]$top.Text -eq [string]$Text -and (($now - $top.Time).TotalSeconds -lt 3)) {
            $top.Time = $now
            return $false
        }
    }
    $script:NotifyItems.Insert(0, @{ Title = [string]$Title; Text = [string]$Text; Source = [string]$Source; Time = $now; Read = $false })
    $script:NotifyUnread++
    $max = 20
    try { $max = [Math]::Max(3, [int]$script:WdCfg.notify.maxItems) } catch { }
    while ($script:NotifyItems.Count -gt $max) { $script:NotifyItems.RemoveAt($script:NotifyItems.Count - 1) }
    try { Write-WdLog ("notify: " + $Title + " (" + $Source + ")") } catch { }
    return $true
}

# 推送结果汇入（UI 线程，由灵动岛循环调用）；返回 $true 表示有新消息
function Update-WdNotify {
    if (-not [bool]$script:WdCfg.notify.enabled) { return $false }
    $changed = $false
    while ($script:NotifyShared.Pending.Count -gt 0) {
        $p = $null
        try { $p = $script:NotifyShared.Pending[0]; $script:NotifyShared.Pending.RemoveAt(0) } catch { break }
        if ($p) {
            $title = [string]$p.Title
            $text = [string]$p.Text
            if (-not $title -and $text) {
                $title = ([string]($text -split "`r?`n")[0])
                if ($title.Length -gt 26) { $title = $title.Substring(0, 26) }
            }
            if (Add-WdNotifyItem -Title $title -Text $text -Source ([string]$p.Source)) { $changed = $true }
        }
    }
    return $changed
}

function Get-WdNotifyItems { return ,@($script:NotifyItems) }
function Get-WdNotifyUnread { return $script:NotifyUnread }
function Get-WdNotifyHttpUp { return [bool]$script:NotifyShared.HttpUp }

function Mark-WdNotifyRead {
    param([int]$Index)
    if ($Index -lt 0 -or $Index -ge $script:NotifyItems.Count) { return }
    $it = $script:NotifyItems[$Index]
    if (-not [bool]$it.Read) {
        $it.Read = $true
        if ($script:NotifyUnread -gt 0) { $script:NotifyUnread-- }
    }
}

function Copy-WdNotifyItem {
    param([int]$Index)
    if ($Index -lt 0 -or $Index -ge $script:NotifyItems.Count) { return $false }
    try {
        $it = $script:NotifyItems[$Index]
        [System.Windows.Forms.Clipboard]::SetText([string]$it.Text)
        Mark-WdNotifyRead $Index
        Show-WdToast '已复制消息内容' 1600
        return $true
    } catch { return $false }
}

function Clear-WdNotifyItems {
    $script:NotifyItems.Clear()
    $script:NotifyUnread = 0
}

# ---------- 本机 HTTP 推送监听（仅 127.0.0.1） ----------
# GET  http://127.0.0.1:27132/?title=xx&text=yy
# POST 同端口 {"title":"xx","text":"yy"} 或纯文本 body
function Start-WdNotify {
    if ($script:NotifyShared.Running) { return }
    if (-not [bool]$script:WdCfg.notify.enabled) { return }
    $script:NotifyShared.Running = $true
    $n = $script:WdCfg.notify
    if (-not [bool]$n.httpEnabled -or [int]$n.port -le 0) { return }
    try {
        $psHttp = [powershell]::Create()
        $null = $psHttp.AddScript({
            param($Shared, [int]$Port)
            $srv = $null
            try {
                $srv = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $Port)
                $srv.Start()
                $Shared.HttpUp = $true
                while ($Shared.Running) {
                    $client = $null
                    try { if ($srv.Pending()) { $client = $srv.AcceptTcpClient() } else { Start-Sleep -Milliseconds 150; continue } } catch { break }
                    try {
                        $stream = $client.GetStream()
                        $stream.ReadTimeout = 3000
                        $raw = New-Object System.Collections.ArrayList
                        $buf = New-Object byte[] 4096
                        $total = 0
                        $bodyLen = -1
                        $headEnd = -1
                        while ($total -lt 65536) {
                            $n2 = $stream.Read($buf, 0, $buf.Length)
                            if ($n2 -le 0) { break }
                            for ($i = 0; $i -lt $n2; $i++) { [void]$raw.Add($buf[$i]) }
                            $total += $n2
                            if ($headEnd -lt 0) {
                                $txt = [System.Text.Encoding]::ASCII.GetString([byte[]]($raw.ToArray()))
                                $idx = $txt.IndexOf("`r`n`r`n")
                                if ($idx -ge 0) {
                                    $headEnd = $idx
                                    $m = [regex]::Match($txt, 'Content-Length:\s*(\d+)', 'IgnoreCase')
                                    if ($m.Success) { $bodyLen = [int]$m.Groups[1].Value }
                                }
                            }
                            if ($headEnd -ge 0) {
                                if ($bodyLen -le 0) { break }
                                if (($total - $headEnd - 4) -ge $bodyLen) { break }
                            }
                        }
                        $reqTxt = [System.Text.Encoding]::UTF8.GetString([byte[]]($raw.ToArray()))
                        $reqLine = ''
                        $body = ''
                        $hp = $reqTxt.IndexOf("`r`n`r`n")
                        if ($hp -ge 0) {
                            $reqLine = $reqTxt.Substring(0, $reqTxt.IndexOf("`r`n"))
                            $body = $reqTxt.Substring($hp + 4)
                        } else { $reqLine = $reqTxt }
                        $title = ''; $text = ''; $src = ''
                        $qm = [regex]::Match($reqLine, '\?(.*) HTTP')
                        if ($qm.Success) {
                            foreach ($kv in ($qm.Groups[1].Value -split '&')) {
                                $p2 = $kv.IndexOf('=')
                                if ($p2 -le 0) { continue }
                                $k = $kv.Substring(0, $p2).ToLowerInvariant()
                                $v = [Uri]::UnescapeDataString($kv.Substring($p2 + 1))
                                if ($k -eq 'title') { $title = $v }
                                elseif ($k -eq 'text' -or $k -eq 'msg' -or $k -eq 'message') { $text = $v }
                                elseif ($k -eq 'source' -or $k -eq 'from') { $src = $v }
                            }
                        }
                        if (-not $text -and $body) {
                            $mt = [regex]::Match($body, '"(?:text|msg|message|content)"\s*:\s*"([^"]{1,400})"')
                            $mh = [regex]::Match($body, '"(?:title|subject|name)"\s*:\s*"([^"]{1,120})"')
                            $ms = [regex]::Match($body, '"(?:source|from|app)"\s*:\s*"([^"]{1,60})"')
                            if ($mt.Success) { $text = $mt.Groups[1].Value }
                            if ($mh.Success) { $title = $mh.Groups[1].Value }
                            if ($ms.Success) { $src = $ms.Groups[1].Value }
                            if (-not $text -and -not $title) { $text = $body }
                        }
                        if (($title -or $text) -and $Shared.Pending.Count -lt 100) { $Shared.Pending.Add(@{ Title = $title; Text = $text; Source = $src }) | Out-Null }
                        $out = [System.Text.Encoding]::UTF8.GetBytes('{"ok":true}')
                        $hdr = [System.Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nContent-Type: application/json; charset=utf-8`r`nContent-Length: " + $out.Length + "`r`nConnection: close`r`n`r`n")
                        $stream.Write($hdr, 0, $hdr.Length)
                        $stream.Write($out, 0, $out.Length)
                    } catch { }
                    try { $client.Close() } catch { }
                }
            } catch {
                try { $Shared.LastErr = '消息监听启动失败：' + $_.Exception.Message } catch { }
            } finally {
                try { if ($srv) { $srv.Stop() } } catch { }
                $Shared.HttpUp = $false
            }
        }).AddArgument($script:NotifyShared).AddArgument([int]$n.port)
        $script:NotifyHttpPs = $psHttp
        [void]$psHttp.BeginInvoke()
    } catch {
        Write-WdLog ("notify http start failed: " + $_.Exception.Message)
        $script:NotifyHttpPs = $null
    }
    Write-WdLog 'notify watcher started'
    Start-WdImWatch
}

function Stop-WdNotify {
    try { $script:NotifyShared.Running = $false } catch { }
    try { if ($script:NotifyHttpPs) { $script:NotifyHttpPs.Dispose() } } catch { }
    $script:NotifyHttpPs = $null
    $script:NotifyShared.HttpUp = $false
    Stop-WdImWatch
}

function Restart-WdNotifyWatchers {
    Stop-WdNotify
    Start-Sleep -Milliseconds 200
    Start-WdNotify
}

# ---------- 本地 IM 消息检测（微信 / QQ / TIM 等） ----------
# 两个信号源（机制均已实测可用）：
#  A. Windows 系统通知事件日志（PushNotification-Platform/Operational，事件 3052/3153/2418/2416
#     的属性里带 AppUserModelId）——QQ NT、开启「系统通知」的微信等所有走系统通知的 IM。
#     注意：事件里没有消息正文，只有「哪个 App 来了通知」。
#  B. IM 主进程新建的可见顶层弹窗（排除主窗口与已知辅助窗口）——托盘隐藏时的自绘弹窗。
# 命中即推入 Pending → Update-WdNotify 现有链路 → 灵动岛 toast + 铃铛反应自动生效。
function Get-WdImAppName {
    param([string]$Key)
    if ($Key -match '(?i)wechat|weixin') { return '微信' }
    if ($Key -match '(?i)\btim\b') { return 'TIM' }
    if ($Key -match '(?i)dingtalk') { return '钉钉' }
    if ($Key -match '(?i)telegram') { return 'Telegram' }
    if ($Key -match '(?i)feishu|lark') { return '飞书' }
    if ($Key -match '(?i)\bqq\b') { return 'QQ' }
    return ''
}

function Start-WdImWatch {
    if ($script:NotifyImPs) { return }
    if (-not [bool]$script:WdCfg.notify.enabled) { return }
    if (-not [bool]$script:WdCfg.notify.imWatch) { return }
    try {
        $psIm = [powershell]::Create()
        $null = $psIm.AddScript({
            param($Shared)
            if (-not ('WdImWin32' -as [type])) {
                Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class WdImWin32 {
    public delegate bool EnumCb(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumCb cb, IntPtr l);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] public static extern int GetWindowText(IntPtr h, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern int GetClassName(IntPtr h, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    // 返回 "hwnd" -> "pid|class|title|w|h"（仅可见顶层窗口）
    public static Dictionary<string, string> VisibleWindows(HashSet<int> pids) {
        var list = new Dictionary<string, string>();
        EnumCb cb = delegate(IntPtr h, IntPtr l) {
            uint pid; GetWindowThreadProcessId(h, out pid);
            int p = (int)pid;
            if (!pids.Contains(p)) return true;
            if (!IsWindowVisible(h)) return true;
            var c = new StringBuilder(256); GetClassName(h, c, 256);
            var t = new StringBuilder(256); GetWindowText(h, t, 256);
            RECT r; GetWindowRect(h, out r);
            list[h.ToString()] = p + "|" + c + "|" + t + "|" + (r.R - r.L) + "|" + (r.B - r.T);
            return true;
        };
        EnumWindows(cb, IntPtr.Zero);
        return list;
    }
}
'@
            }
            function Map-ImName {
                param([string]$Key)
                if ($Key -match '(?i)wechat|weixin') { return '微信' }
                if ($Key -match '(?i)\btim\b') { return 'TIM' }
                if ($Key -match '(?i)dingtalk') { return '钉钉' }
                if ($Key -match '(?i)telegram') { return 'Telegram' }
                if ($Key -match '(?i)feishu|lark') { return '飞书' }
                if ($Key -match '(?i)\bqq\b') { return 'QQ' }
                return ''
            }
            $Shared.ImUp = $true
            $lastRec = -1          # 首轮读到的最大记录号，之后只取更大的（不回放历史通知）
            $prevWins = $null      # 首轮窗口基线（启动前已存在的窗口不触发）
            while ($Shared.Running) {
                Start-Sleep -Milliseconds 1600
                # --- 源 A：系统通知事件（AppUserModelId 属性）---
                try {
                    $xpath = "*[System[(EventID=3052 or EventID=3153 or EventID=2418 or EventID=2416) and TimeCreated[timediff(@SystemTime) <= 8000]]]"
                    $q = New-Object System.Diagnostics.Eventing.Reader.EventLogQuery('Microsoft-Windows-PushNotification-Platform/Operational', [System.Diagnostics.Eventing.Reader.PathType]::LogName, $xpath)
                    $reader = New-Object System.Diagnostics.Eventing.Reader.EventLogReader($q)
                    while ($true) {
                        $e = $reader.ReadEvent()
                        if ($null -eq $e) { break }
                        $rid = [long]$e.RecordId
                        if ($lastRec -ge 0 -and $rid -le $lastRec) { continue }
                        if ($rid -gt $lastRec) { $lastRec = $rid }
                        $props = $e.Properties
                        $aumid = ''
                        if ($e.Id -in 3052, 3153) { if ($props.Count -ge 2) { $aumid = [string]$props[1].Value } }
                        else { if ($props.Count -ge 1) { $aumid = [string]$props[0].Value } }
                        if (-not $aumid -or $aumid -match '(?i)windynamic') { continue }
                        $nm = Map-ImName $aumid
                        if ($nm -and $Shared.Pending.Count -lt 100) { $Shared.Pending.Add(@{ Title = $nm; Text = '收到新消息'; Source = 'im-toast' }) | Out-Null }
                    }
                    $reader.Dispose()
                } catch { }
                # --- 源 B：IM 主进程新建的可见弹窗 ---
                try {
                    $pids = New-Object 'System.Collections.Generic.HashSet[int]'
                    Get-Process -Name 'Weixin', 'QQ', 'TIM' -ErrorAction SilentlyContinue | ForEach-Object { [void]$pids.Add([int]$_.Id) }
                    $cur = [WdImWin32]::VisibleWindows($pids)
                    if ($null -ne $prevWins) {
                        foreach ($k in $cur.Keys) {
                            if (-not $prevWins.ContainsKey($k)) {
                                $info = ([string]$cur[$k]) -split '\|'
                                $pidI = $info[0]; $cls = $info[1]; $title = $info[2]; $w = 0; $h = 0
                                try { $w = [int]$info[3]; $h = [int]$info[4] } catch { }
                                $proc = ''
                                try { $proc = (Get-Process -Id $pidI -ErrorAction Stop).ProcessName } catch { }
                                if ($proc -eq 'WeChatAppEx') { continue }   # 小程序 / 内置浏览器窗口，不算消息
                                if ($title -match '^(微信|Weixin|QQ|TIM)$') { continue }   # 主窗口
                                if ($cls -match 'IME|WorkerW|SystemMessageWindow|PowerMessageWindow|TrayIcon|libusb|MSCTF') { continue }   # 系统辅助窗口
                                if ($cls -eq 'Qt51514QWindowIcon' -and ($w -gt 850 -or $h -gt 640)) { continue }   # Qt 主窗口尺寸
                                $nm = Map-ImName $proc
                                if ($nm -and $Shared.Pending.Count -lt 100) { $Shared.Pending.Add(@{ Title = $nm; Text = '收到新消息'; Source = 'im-popup' }) | Out-Null }
                            }
                        }
                    }
                    $prevWins = $cur
                } catch { }
            }
        }).AddArgument($script:NotifyShared)
        $script:NotifyImPs = $psIm
        [void]$psIm.BeginInvoke()
    } catch {
        Write-WdLog ("im watch start failed: " + $_.Exception.Message)
        $script:NotifyImPs = $null
    }
    Write-WdLog 'im watcher started'
}

function Stop-WdImWatch {
    try { if ($script:NotifyImPs) { $script:NotifyImPs.Dispose() } } catch { }
    $script:NotifyImPs = $null
    try { $script:NotifyShared.ImUp = $false } catch { }
}

function Reset-WdNotifyState {
    # 测试用
    $script:NotifyItems.Clear()
    $script:NotifyUnread = 0
}
