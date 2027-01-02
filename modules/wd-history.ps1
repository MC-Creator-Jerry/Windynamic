#requires -Version 5.1
# Windynamic AI 历史记录（dot-sourced）：会话持久化到 config\ai-history.json
# 结构：{ version, savedAt, sessions: [ { id, title, updated, messages: [ { role, content } ] } ] }
# 只保存用户/助手可见文本（不保存工具调用中间消息与截图），最多保留 historyMax 条会话。

$script:WdHistoryPath = Join-Path $script:WdRoot 'config\ai-history.json'
$script:AiSessions = $null
$script:AiSessionId = ''

function Test-WdAiHistoryEnabled {
    try {
        if ($script:WdCfg -and $script:WdCfg.ai -and $script:WdCfg.ai.ContainsKey('historyEnabled')) { return [bool]$script:WdCfg.ai.historyEnabled }
    } catch { }
    return $true
}

function Get-WdAiHistoryLimit {
    $n = 40
    try { if ($script:WdCfg -and $script:WdCfg.ai -and $script:WdCfg.ai.ContainsKey('historyMax')) { $n = [int]$script:WdCfg.ai.historyMax } } catch { }
    if ($n -lt 1) { $n = 1 }
    if ($n -gt 200) { $n = 200 }
    return $n
}

function Get-WdAiSessions {
    if ($null -ne $script:AiSessions) { return ,$script:AiSessions }
    $list = New-Object System.Collections.ArrayList
    try {
        if (Test-Path -LiteralPath $script:WdHistoryPath) {
            $raw = Get-Content -LiteralPath $script:WdHistoryPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $arr = @()
            if ($raw) { $arr = @($raw.sessions) }
            foreach ($s in $arr) {
                if (-not $s) { continue }
                $msgs = New-Object System.Collections.ArrayList
                foreach ($m in @($s.messages)) {
                    if (-not $m) { continue }
                    $role = [string]$m.role
                    if ($role -ne 'user' -and $role -ne 'assistant') { continue }
                    $c = [string]$m.content
                    if ($c -eq '') { continue }
                    [void]$msgs.Add(@{ role = $role; content = $c })
                }
                if ($msgs.Count -eq 0) { continue }
                [void]$list.Add(@{ id = [string]$s.id; title = [string]$s.title; updated = [string]$s.updated; messages = $msgs })
            }
        }
    } catch {
        Write-WdLog ("history read failed: " + $_.Exception.Message)
        # 文件损坏自愈：把坏文件改名备份后从空列表开始，不阻塞 AI 使用，也不直接删掉用户数据
        try {
            if (Test-Path -LiteralPath $script:WdHistoryPath) {
                $bak = $script:WdHistoryPath + '.broken-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json'
                Move-Item -LiteralPath $script:WdHistoryPath -Destination $bak -Force -ErrorAction Stop
                Write-WdLog ('history corrupted file backed up: ' + $bak)
            }
        } catch { }
    }
    $script:AiSessions = $list
    return ,$list
}

function Save-WdAiSessions {
    if (-not (Test-WdAiHistoryEnabled)) { return }
    try {
        $sessions = Get-WdAiSessions
        $arr = New-Object System.Collections.ArrayList
        foreach ($s in $sessions) {
            $msgs = New-Object System.Collections.ArrayList
            foreach ($m in $s.messages) { [void]$msgs.Add(@{ role = [string]$m.role; content = [string]$m.content }) }
            [void]$arr.Add(@{ id = [string]$s.id; title = [string]$s.title; updated = [string]$s.updated; messages = $msgs.ToArray() })
        }
        $out = @{ version = 1; savedAt = (Get-Date).ToString('o'); sessions = $arr.ToArray() }
        $json = $out | ConvertTo-Json -Depth 8
        $dir = Split-Path -Parent $script:WdHistoryPath
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $tmp = $script:WdHistoryPath + '.tmp'
        $enc = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($tmp, $json, $enc)
        Move-Item -LiteralPath $tmp -Destination $script:WdHistoryPath -Force
    } catch {
        Write-WdLog ("history save failed: " + $_.Exception.Message)
    }
}

function Get-WdAiSessionTitleFromText {
    param([string]$Text)
    $t = ([string]$Text -replace '\s+', ' ').Trim()
    if ($t.Length -gt 24) { $t = $t.Substring(0, 22) + '…' }
    if (-not $t) { $t = '新对话' }
    return $t
}

function Find-WdAiSession {
    param([string]$Id)
    if (-not $Id) { return $null }
    $sessions = Get-WdAiSessions
    foreach ($s in $sessions) {
        if ([string]$s.id -eq $Id) { return $s }
    }
    return $null
}

function Get-WdAiSessionMessageCount {
    param($Session)
    if (-not $Session) { return 0 }
    $n = 0
    foreach ($m in $Session.messages) { if ([string]$m.role -eq 'user') { $n++ } }
    return $n
}

function Start-WdAiNewSession {
    # 新对话从空会话开始；第一条消息写入时才真正创建并落盘
    $script:AiSessionId = ''
}

function Add-WdAiHistoryMessage {
    param([string]$Role, [string]$Content)
    if (-not (Test-WdAiHistoryEnabled)) { return }
    if (-not $Content) { return }
    $sessions = Get-WdAiSessions
    $s = Find-WdAiSession $script:AiSessionId
    if (-not $s) {
        $s = @{
            id = ((Get-Date).ToString('yyyyMMddHHmmssfff') + '-' + ([Guid]::NewGuid().ToString('N').Substring(0, 6)))
            title = ''
            updated = (Get-Date).ToString('o')
            messages = (New-Object System.Collections.ArrayList)
        }
        [void]$sessions.Insert(0, $s)
        $script:AiSessionId = [string]$s.id
    } else {
        $idx = -1
        for ($i = 0; $i -lt $sessions.Count; $i++) { if ([string]$sessions[$i].id -eq [string]$s.id) { $idx = $i; break } }
        if ($idx -gt 0) { $sessions.RemoveAt($idx); [void]$sessions.Insert(0, $s) }
    }
    [void]$s.messages.Add(@{ role = $Role; content = $Content })
    if (-not $s.title -and $Role -eq 'user') { $s.title = Get-WdAiSessionTitleFromText $Content }
    if (-not $s.title) { $s.title = '新对话' }
    $s.updated = (Get-Date).ToString('o')
    while ($s.messages.Count -gt 80) { $s.messages.RemoveAt(0) }
    $limit = Get-WdAiHistoryLimit
    while ($sessions.Count -gt $limit) { $sessions.RemoveAt($sessions.Count - 1) }
    Save-WdAiSessions
}

function Remove-WdAiLastUserMessage {
    # AI 请求失败时回滚本轮刚写入的用户消息，避免历史里留下没有回答的孤立提问
    if (-not (Test-WdAiHistoryEnabled)) { return }
    $s = Find-WdAiSession $script:AiSessionId
    if (-not $s -or $s.messages.Count -eq 0) { return }
    if ([string]$s.messages[$s.messages.Count - 1].role -ne 'user') { return }
    $s.messages.RemoveAt($s.messages.Count - 1)
    if ($s.messages.Count -eq 0) {
        $sessions = Get-WdAiSessions
        for ($i = $sessions.Count - 1; $i -ge 0; $i--) { if ([string]$sessions[$i].id -eq [string]$s.id) { $sessions.RemoveAt($i) } }
        $script:AiSessionId = ''
    } else {
        # 重新计算标题（取第一条用户消息）
        $title = ''
        foreach ($m in $s.messages) { if ([string]$m.role -eq 'user') { $title = Get-WdAiSessionTitleFromText ([string]$m.content); break } }
        if (-not $title) { $title = '新对话' }
        $s.title = $title
    }
    Save-WdAiSessions
}

function Remove-WdAiSession {
    param([string]$Id)
    $sessions = Get-WdAiSessions
    for ($i = $sessions.Count - 1; $i -ge 0; $i--) {
        if ([string]$sessions[$i].id -eq $Id) { $sessions.RemoveAt($i) }
    }
    if ($script:AiSessionId -eq $Id) { $script:AiSessionId = '' }
    Save-WdAiSessions
}

function Clear-WdAiSessions {
    $sessions = Get-WdAiSessions
    $sessions.Clear()
    $script:AiSessionId = ''
    try {
        if (Test-Path -LiteralPath $script:WdHistoryPath) { Remove-Item -LiteralPath $script:WdHistoryPath -Force -ErrorAction SilentlyContinue }
    } catch { }
}

function Set-WdAiSessionActive {
    param([string]$Id)
    $s = Find-WdAiSession $Id
    if (-not $s) { return $null }
    $script:AiSessionId = [string]$s.id
    return $s
}

function Format-WdAiTimeText {
    param([string]$Iso)
    try {
        $t = [DateTime]::Parse($Iso, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind)
        $now = Get-Date
        $diff = $now - $t
        if ($diff.TotalSeconds -lt 0) { return '刚刚' }
        if ($diff.TotalSeconds -lt 60) { return '刚刚' }
        if ($diff.TotalMinutes -lt 60) { return ([string][int]$diff.TotalMinutes + ' 分钟前') }
        if ($t.Date -eq $now.Date) { return ('今天 ' + $t.ToString('HH:mm')) }
        if ($t.Date -eq $now.Date.AddDays(-1)) { return ('昨天 ' + $t.ToString('HH:mm')) }
        return $t.ToString('MM-dd HH:mm')
    } catch {
        return ''
    }
}
