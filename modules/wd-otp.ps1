# Windynamic 验证码助手（dot-sourced）：剪贴板自动识别 / 短信转发 HTTP 推送 / IMAP 邮箱轮询
# 全局状态：$script:OtpItems（UI 线程，最新在前）/ $script:OtpShared（跨 runspace 共享）

$script:OtpItems = New-Object System.Collections.ArrayList
$script:OtpShared = @{
    Running  = $false
    Pending  = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
    LastErr  = ''
    LastOk   = $null
}
$script:OtpLastClipHash = ''
$script:OtpSeen = @{}          # code -> 到期时间（10 分钟内去重）
$script:OtpHttpPs = $null
$script:OtpImapPs = $null

# ---------- 验证码提取 ----------
function Get-WdOtpExtractCode {
    param([string]$Text)
    if (-not $Text) { return $null }
    $t = [string]$Text
    if ($t.Length -gt 4000) { $t = $t.Substring(0, 4000) }
    $t = $t -replace [char]0x00A0, ' '
    # 必须含关键词（code 用词边界，避免误伤 "barcode" 之类）
    if ($t -notmatch '(验证码|校验码|动态码|动态密码|口令|安全码|确认码|(?i)\botp\b|(?i)one[- ]?time|(?i)verif(?:ication|y)[ _]?code|(?i)\bcode\b)') { return $null }
    # 形式 1：关键词后紧跟的码（验证码：123456 / code is 482921 / OTP 583921）
    $m = [regex]::Match($t, '(?:验证码|校验码|动态码|动态密码|口令|安全码|确认码|(?i)\botp\b|(?i)\bcode\b)[^\dA-Za-z]{0,6}(?i:is[^\dA-Za-z]{0,4})?([0-9]{3}[-\s]?[0-9]{3}|(?<![0-9])[0-9]{4,8}(?![0-9])|(?<![0-9A-Za-z])[A-Z0-9]{5,8}(?![0-9A-Za-z]))')
    if ($m.Success) {
        $c = ($m.Groups[1].Value -replace '[\s\-]', '')
        # 排除被当成验证码的年份（"2026年"）
        if (-not ($c -match '^(19|20)[0-9]{2}$' -and $t -match '(19|20)[0-9]{2}\s*年')) { return $c }
    }
    # 形式 2：码在前、关键词在后（123456 是您的验证码）
    $m2 = [regex]::Match($t, '(?<![0-9])([0-9]{4,8})(?![0-9])[^0-9]{0,6}(?:是你的|为您的|是本次)?(?:验证码|校验码|动态码|口令|code)')
    if ($m2.Success) {
        $c = $m2.Groups[1].Value
        if (-not ($c -match '^(19|20)[0-9]{2}$' -and $t -match '(19|20)[0-9]{2}\s*年')) { return $c }
    }
    return $null
}

function Get-WdOtpTextHash {
    param([string]$Text)
    try {
        $sha = [System.Security.Cryptography.SHA1]::Create()
        $b = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes([string]$Text))
        return ([BitConverter]::ToString($b) -replace '-', '')
    } catch { return [string]$Text.GetHashCode() }
}

# 新增一条（UI 线程调用）：10 分钟内同码去重；返回 $true 表示有新码
function Add-WdOtpItem {
    param([string]$Code, [string]$Source, [string]$Note = '')
    if (-not $Code) { return $false }
    $code = ([string]$Code).ToUpperInvariant()
    $now = Get-Date
    # 去重：同码 10 分钟内忽略
    $expire = $script:OtpSeen[$code]
    if ($expire -and $now -lt [datetime]$expire) { return $false }
    $script:OtpSeen[$code] = $now.AddMinutes(10)
    # 清掉过期去重项
    if ($script:OtpSeen.Count -gt 64) {
        $old = @($script:OtpSeen.Keys | Where-Object { $now -ge [datetime]$script:OtpSeen[$_] })
        foreach ($k in $old) { $script:OtpSeen.Remove($k) }
    }
    # 已在列表中则移到最前并刷新时间
    for ($i = 0; $i -lt $script:OtpItems.Count; $i++) {
        if ([string]$script:OtpItems[$i].Code -eq $code) {
            $old = $script:OtpItems[$i]
            $script:OtpItems.RemoveAt($i)
            $script:OtpItems.Insert(0, @{ Code = $code; Source = $Source; Note = $old.Note; Time = $now })
            return $true
        }
    }
    $script:OtpItems.Insert(0, @{ Code = $code; Source = $Source; Note = [string]$Note; Time = $now })
    $max = [int]$script:WdCfg.otp.maxItems
    if ($max -lt 3) { $max = 3 }
    while ($script:OtpItems.Count -gt $max) { $script:OtpItems.RemoveAt($script:OtpItems.Count - 1) }
    try { Write-WdLog ("otp captured: " + $code + " (" + $Source + ")") } catch { }
    return $true
}

function Add-WdOtpFromText {
    param([string]$Text, [string]$Source, [string]$Note = '', [switch]$AllowBare)
    if (-not $Text) { return $false }
    $t = ([string]$Text).Trim()
    # 推送通道允许裸码（如 /?code=552019）；剪贴板要求带关键词，避免误收普通数字
    if ($AllowBare -and $t.Length -le 16 -and $t -match '^[0-9]{4,8}$') { return (Add-WdOtpItem -Code $t -Source $Source -Note $Note) }
    $code = Get-WdOtpExtractCode $Text
    if (-not $code) { return $false }
    return (Add-WdOtpItem -Code $code -Source $Source -Note $Note)
}

function Get-WdOtpItems { return ,@($script:OtpItems) }
function Get-WdOtpLatest { if ($script:OtpItems.Count -gt 0) { return [string]$script:OtpItems[0].Code } return '' }

function Copy-WdOtpItem {
    param([int]$Index)
    if ($Index -lt 0 -or $Index -ge $script:OtpItems.Count) { return $false }
    try {
        [System.Windows.Forms.Clipboard]::SetText([string]$script:OtpItems[$Index].Code)
        $it = $script:OtpItems[$Index]
        Show-WdToast ('已复制验证码 ' + $it.Code) 1800
        return $true
    } catch { return $false }
}

function Clear-WdOtpItems {
    $script:OtpItems.Clear()
    $script:OtpSeen.Clear()
    $script:OtpLastClipHash = ''
}

# ---------- 剪贴板监听（UI 线程，由灵动岛循环节流调用） ----------
function Test-WdOtpClipboard {
    if (-not [bool]$script:WdCfg.otp.enabled) { return $false }
    if (-not [bool]$script:WdCfg.otp.clipboard) { return $false }
    $txt = ''
    try {
        if ([System.Windows.Forms.Clipboard]::ContainsText()) { $txt = [System.Windows.Forms.Clipboard]::GetText() }
    } catch { return $false }
    if (-not $txt) { return $false }
    if ($txt.Length -gt 4000) { $txt = $txt.Substring(0, 4000) }
    $h = Get-WdOtpTextHash $txt
    if ($h -eq $script:OtpLastClipHash) { return $false }
    $script:OtpLastClipHash = $h
    return (Add-WdOtpFromText $txt '剪贴板')
}

# ---------- 推送 / 轮询结果汇入（UI 线程） ----------
function Update-WdOtp {
    if (-not [bool]$script:WdCfg.otp.enabled) { return $false }
    $changed = $false
    while ($script:OtpShared.Pending.Count -gt 0) {
        $p = $null
        try { $p = $script:OtpShared.Pending[0]; $script:OtpShared.Pending.RemoveAt(0) } catch { break }
        if ($p -and (Add-WdOtpFromText ([string]$p.Text) ([string]$p.Source) ([string]$p.Note) -AllowBare)) { $changed = $true }
    }
    return $changed
}

# ---------- 后台服务 ----------
function Start-WdOtp {
    if ($script:OtpShared.Running) { return }
    $script:OtpShared.Running = $true
    $otp = $script:WdCfg.otp
    # 1) HTTP 推送监听（手机短信转发 App 可 POST/GET 验证码文本）
    if ([bool]$otp.httpEnabled -and [int]$otp.httpPort -gt 0) {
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
                            $raw = New-Object System.IO.MemoryStream
                            $buf = New-Object byte[] 4096
                            $total = 0
                            $bodyLen = -1
                            $headEnd = -1
                            while ($total -lt 65536) {
                                $n = $stream.Read($buf, 0, $buf.Length)
                                if ($n -le 0) { break }
                                $raw.Write($buf, 0, $n)
                                $total += $n
                                if ($headEnd -lt 0) {
                                    $txt = [System.Text.Encoding]::ASCII.GetString($raw.GetBuffer(), 0, $total)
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
                            $reqTxt = [System.Text.Encoding]::UTF8.GetString($raw.GetBuffer(), 0, $total)
                            $raw.Dispose()
                            $reqLine = ''
                            $body = ''
                            $hp = $reqTxt.IndexOf("`r`n`r`n")
                            if ($hp -ge 0) {
                                $reqLine = $reqTxt.Substring(0, $reqTxt.IndexOf("`r`n"))
                                $body = $reqTxt.Substring($hp + 4)
                            } else { $reqLine = $reqTxt }
                            $code = ''
                            $qm = [regex]::Match($reqLine, '\?(.*) HTTP')
                            if ($qm.Success) {
                                foreach ($kv in ($qm.Groups[1].Value -split '&')) {
                                    $p2 = $kv.IndexOf('=')
                                    if ($p2 -le 0) { continue }
                                    $k = $kv.Substring(0, $p2).ToLowerInvariant()
                                    $v = $kv.Substring($p2 + 1)
                                    if ($k -eq 'code' -or $k -eq 'text') { $code = [Uri]::UnescapeDataString($v); break }
                                }
                            }
                            if (-not $code -and $body) {
                                $m2 = [regex]::Match($body, '"code"\s*[:=]\s*"([^"]{3,16})"')
                                if ($m2.Success) { $code = $m2.Groups[1].Value }
                                else {
                                    $m3 = [regex]::Match($body, 'code=([^&\r\n\s]{3,16})')
                                    if ($m3.Success) { $code = [Uri]::UnescapeDataString($m3.Groups[1].Value) }
                                    else { $code = $body }
                                }
                            }
                            if ($code -and $Shared.Pending.Count -lt 100) { $Shared.Pending.Add(@{ Text = $code; Source = '手机'; Note = '' }) | Out-Null }
                            $out = [System.Text.Encoding]::UTF8.GetBytes('{"ok":true}')
                            $hdr = [System.Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nContent-Type: application/json; charset=utf-8`r`nContent-Length: " + $out.Length + "`r`nConnection: close`r`n`r`n")
                            $stream.Write($hdr, 0, $hdr.Length)
                            $stream.Write($out, 0, $out.Length)
                        } catch { }
                        try { $client.Close() } catch { }
                    }
                } catch {
                    try { $Shared.LastErr = '推送监听启动失败：' + $_.Exception.Message } catch { }
                } finally {
                    try { if ($srv) { $srv.Stop() } } catch { }
                    $Shared.HttpUp = $false
                }
            }).AddArgument($script:OtpShared).AddArgument([int]$otp.httpPort)
            $script:OtpHttpPs = $psHttp
            [void]$psHttp.BeginInvoke()
        } catch {
            Write-WdLog ("otp http start failed: " + $_.Exception.Message)
            $script:OtpHttpPs = $null
        }
    }
    # 2) IMAP 邮箱轮询（QQ/163 等需要授权码；在独立 runspace 里跑，不卡界面）
    try {
        $psImap = [powershell]::Create()
        $null = $psImap.AddScript({
            param($Shared, $Cfg)
            function Read-ImapTo {
                param($Reader, [string]$Tag)
                $sb = New-Object System.Text.StringBuilder
                $lines = 0
                while ($lines -lt 2000 -and $sb.Length -lt 4194304) {
                    $line = $Reader.ReadLine()
                    if ($null -eq $line) { break }
                    if ($line.StartsWith($Tag)) { break }
                    [void]$sb.AppendLine($line)
                    $lines++
                }
                return $sb.ToString()
            }
            function ConvertFrom-WdMimeWords {
                param([string]$S)
                if (-not $S) { return '' }
                return [regex]::Replace($S, '=\?([^?]+)\?([bBqQ])\?([^?]*)\?=', {
                    param($mm)
                    try {
                        $cs = [string]$mm.Groups[1].Value
                        $enc = [System.Text.Encoding]::UTF8
                        if ($cs -match 'gb') { $enc = [System.Text.Encoding]::GetEncoding('GB18030') }
                        elseif ($cs -match 'big5') { $enc = [System.Text.Encoding]::GetEncoding('big5') }
                        $data = $null
                        if ($mm.Groups[2].Value -ieq 'b') { $data = [Convert]::FromBase64String($mm.Groups[3].Value) }
                        else {
                            $q = [string]$mm.Groups[3].Value
                            $q = $q -replace '_', ' '
                            $q = [regex]::Replace($q, '=([0-9A-Fa-f]{2})', { param($hx) [char][Convert]::ToInt32($hx.Groups[1].Value, 16) })
                            return $q
                        }
                        return $enc.GetString($data)
                    } catch { return [string]$mm.Value }
                })
            }
            function ConvertFrom-WdBodyB64 {
                param([string]$Raw)
                # 正文里的 base64 块尽量解开，方便提取验证码
                $out = $Raw
                foreach ($m in [regex]::Matches($Raw, '(?<=[\r\n])[A-Za-z0-9+/=\r\n]{120,}')) {
                    $blob = ($m.Value -replace '\s', '')
                    if ($blob.Length -lt 80) { continue }
                    foreach ($enc in @([System.Text.Encoding]::UTF8, [System.Text.Encoding]::GetEncoding('GB18030'))) {
                        try {
                            $txt = $enc.GetString([Convert]::FromBase64String($blob))
                            if ($txt -match '[\u4e00-\u9fff]' -or $txt -match '(?i)code') { $out += "`r`n" + $txt; break }
                        } catch { }
                    }
                }
                return $out
            }
            while ($Shared.Running) {
                try {
                    if (-not [bool]$Cfg.imapEnabled -or -not $Cfg.imapUser -or -not $Cfg.imapPass) { Start-Sleep -Seconds 4; continue }
                    $client = New-Object System.Net.Sockets.TcpClient
                    $iar = $client.BeginConnect([string]$Cfg.imapHost, [int]$Cfg.imapPort, $null, $null)
                    if (-not $iar.AsyncWaitHandle.WaitOne(8000)) { $client.Close(); throw ('连接超时：' + $Cfg.imapHost) }
                    $client.EndConnect($iar)
                    # 校验证书链与主机名，不接受任意自签证书（保护邮箱授权码）
                    $ssl = New-Object System.Net.Security.SslStream($client.GetStream(), $false)
                    $ssl.AuthenticateAsClient([string]$Cfg.imapHost)
                    $reader = New-Object System.IO.StreamReader($ssl, [System.Text.Encoding]::UTF8)
                    $writer = New-Object System.IO.StreamWriter($ssl)
                    $writer.NewLine = "`r`n"; $writer.AutoFlush = $true
                    $usr = ([string]$Cfg.imapUser) -replace '\\', '\\\\' -replace '"', '\\"'
                    $pwd = ([string]$Cfg.imapPass) -replace '\\', '\\\\' -replace '"', '\\"'
                    $n = 100
                    $writer.WriteLine('A' + $n + ' LOGIN "' + $usr + '" "' + $pwd + '"')
                    $resp = Read-ImapTo $reader ('A' + $n)
                    $n++
                    # 响应里 A100 之前还有 * 开头的未打标行，必须用多行模式按行匹配
                    if ($resp -notmatch ('(?im)^\s*A' + ($n - 1) + '\s+OK')) { throw '登录失败：检查邮箱地址与授权码（不是登录密码）' }
                    $writer.WriteLine('A' + $n + ' SELECT INBOX')
                    $selResp = Read-ImapTo $reader ('A' + $n); $n++
                    if ($selResp -notmatch ('(?im)^\s*A' + ($n - 1) + '\s+OK')) { throw '打开收件箱失败（SELECT INBOX 未确认）' }
                    $writer.WriteLine('A' + $n + ' SEARCH UNSEEN SINCE ' + (Get-Date).AddDays(-2).ToString('dd-MMM-yyyy', [System.Globalization.CultureInfo]::InvariantCulture))
                    $search = Read-ImapTo $reader ('A' + $n)
                    if ($search -notmatch ('(?im)^\s*A' + $n + '\s+OK')) { throw '搜索邮件失败（SEARCH 未确认）' }
                    $n++
                    $ids = @()
                    $sm = [regex]::Match($search, '(?i)^\s*SEARCH\s+([\d\s]+)')
                    if ($sm.Success) { $ids = @($sm.Groups[1].Value.Trim() -split '\s+' | Where-Object { $_ }) }
                    $take = 5
                    if ($ids.Count -gt $take) { $ids = @($ids | Select-Object -Last $take) }
                    foreach ($id in $ids) {
                        $writer.WriteLine('A' + $n + ' FETCH ' + $id + ' (BODY.PEEK[HEADER.FIELDS (SUBJECT FROM DATE)] BODY.PEEK[TEXT]<0.16384>)')
                        $mail = Read-ImapTo $reader ('A' + $n)
                        if ($mail -match ('(?im)^\s*A' + $n + '\s+(BAD|NO)')) { $n++; continue }   # 单封失败跳过，不影响其他
                        $n++
                        $mail = ConvertFrom-WdMimeWords $mail
                        $mail = ConvertFrom-WdBodyB64 $mail
                        if ($mail -and $Shared.Pending.Count -lt 100) { $Shared.Pending.Add(@{ Text = $mail; Source = '邮箱'; Note = '' }) | Out-Null }
                        $writer.WriteLine('A' + $n + ' STORE ' + $id + ' +FLAGS (\Seen)'); $null = Read-ImapTo $reader ('A' + $n); $n++
                    }
                    try { $writer.WriteLine('A' + $n + ' LOGOUT') } catch { }
                    try { $ssl.Dispose(); $client.Close() } catch { }
                    $Shared.LastOk = Get-Date
                    $Shared.LastErr = ''
                } catch {
                    try { $Shared.LastErr = [string]$_.Exception.Message } catch { }
                    try { if ($writer) { $writer.Dispose() } } catch { }
                    try { if ($reader) { $reader.Dispose() } } catch { }
                    try { if ($ssl) { $ssl.Dispose() } } catch { }
                    try { if ($client) { $client.Close() } } catch { }
                }
                Start-Sleep -Seconds ([Math]::Max(20, [int]$Cfg.imapIntervalSec))
            }
        }).AddArgument($script:OtpShared).AddArgument($otp)
        $script:OtpImapPs = $psImap
        [void]$psImap.BeginInvoke()
    } catch {
        Write-WdLog ("otp imap start failed: " + $_.Exception.Message)
        $script:OtpImapPs = $null
    }
    Write-WdLog 'otp watchers started'
}

function Stop-WdOtp {
    try { $script:OtpShared.Running = $false } catch { }
    try { if ($script:OtpHttpPs) { $script:OtpHttpPs.Dispose() } } catch { }
    try { if ($script:OtpImapPs) { $script:OtpImapPs.Dispose() } } catch { }
    $script:OtpHttpPs = $null
    $script:OtpImapPs = $null
}

function Restart-WdOtpWatchers {
    Stop-WdOtp
    Start-Sleep -Milliseconds 200
    Start-WdOtp
}
