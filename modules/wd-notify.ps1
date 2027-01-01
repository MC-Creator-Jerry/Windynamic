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
}

function Stop-WdNotify {
    try { $script:NotifyShared.Running = $false } catch { }
    try { if ($script:NotifyHttpPs) { $script:NotifyHttpPs.Dispose() } } catch { }
    $script:NotifyHttpPs = $null
    $script:NotifyShared.HttpUp = $false
}

function Restart-WdNotifyWatchers {
    Stop-WdNotify
    Start-Sleep -Milliseconds 200
    Start-WdNotify
}

function Reset-WdNotifyState {
    # 测试用
    $script:NotifyItems.Clear()
    $script:NotifyUnread = 0
}
