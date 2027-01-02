#requires -Version 5.1
# Windynamic AI assistant (dot-sourced): OpenAI-compatible chat, multi-turn, tools/agent loop, vision, async via runspace.

# ---------- conversation state (shared by island AI panel + bottom AI dock) ----------
$script:AiQuestion = ''
$script:AiAnswer = ''
$script:AiBusy = $false
$script:AiJob = $null
$script:AiHistory = New-Object System.Collections.ArrayList
$script:AiRound = 0
$script:AiFlash = @{ Text = ''; Until = [DateTime]::MinValue }
$script:AiActivity = ''
$script:AiToolRound = 0
$script:AiTurnHistoryStart = 0
$script:AiVisionRetried = $false
$script:AiPendingImage = ''

function Test-WdAiEnabled {
    # AI 助手服务总开关（设置 → AI 助手 → 第一个勾选项），缺省视为启用
    try {
        if ($script:WdCfg -and $script:WdCfg.ai -and $script:WdCfg.ai.ContainsKey('enabled')) { return [bool]$script:WdCfg.ai.enabled }
    } catch { }
    return $true
}

function Test-WdAiConfigured {
    if (-not $script:WdCfg) { return $false }
    $ai = $script:WdCfg.ai
    if (-not $ai) { return $false }
    return (([string]$ai.baseUrl).Trim() -ne '' -and ([string]$ai.apiKey).Trim() -ne '' -and ([string]$ai.model).Trim() -ne '')
}

function Test-WdAiAgentEnabled {
    try {
        if ($script:WdCfg -and $script:WdCfg.ai -and $script:WdCfg.ai.ContainsKey('agent')) { return [bool]$script:WdCfg.ai.agent }
    } catch { }
    return $true
}

function Test-WdAiVisionEnabled {
    try {
        if ($script:WdCfg -and $script:WdCfg.ai -and $script:WdCfg.ai.ContainsKey('vision')) { return [bool]$script:WdCfg.ai.vision }
    } catch { }
    return $false
}

# ---------- tool specs (OpenAI function calling) ----------
function Get-WdAiToolSpec {
    param([string]$Name)
    switch ($Name) {
        'open_app' {
            return @{ type = 'function'; function = @{
                name = 'open_app'
                description = '打开 Windows 上的程序、系统设置页或常用应用。支持：记事本 notepad、计算器 calc、画图 mspaint、资源管理器 explorer、cmd、powershell、终端 wt、任务管理器 taskmgr、设置 ms-settings:、控制面板 control、Edge、Chrome、VS Code、微信、QQ、截图工具，或任意 .exe 路径。'
                parameters = @{ type = 'object'; properties = @{ name = @{ type = 'string'; description = '程序名（如 记事本 / notepad / ms-settings: / 微信）或完整 exe 路径' } }; required = @('name') }
            } }
        }
        'open_url' {
            return @{ type = 'function'; function = @{
                name = 'open_url'
                description = '用默认浏览器打开一个 http/https 网址。'
                parameters = @{ type = 'object'; properties = @{ url = @{ type = 'string'; description = '完整网址，必须以 http:// 或 https:// 开头' } }; required = @('url') }
            } }
        }
        'mouse_move' {
            return @{ type = 'function'; function = @{
                name = 'mouse_move'
                description = '把鼠标指针移动到屏幕上的指定物理像素坐标（主屏左上角为 0,0）。'
                parameters = @{ type = 'object'; properties = @{ x = @{ type = 'integer'; description = '横坐标（物理像素）' }; y = @{ type = 'integer'; description = '纵坐标（物理像素）' } }; required = @('x', 'y') }
            } }
        }
        'mouse_click' {
            return @{ type = 'function'; function = @{
                name = 'mouse_click'
                description = '点击鼠标（左键或右键，可双击）。可选先移动到 (x, y) 再点击。'
                parameters = @{ type = 'object'; properties = @{
                    x = @{ type = 'integer'; description = '可选，点击前移动到的横坐标（物理像素）' }
                    y = @{ type = 'integer'; description = '可选，点击前移动到的纵坐标（物理像素）' }
                    button = @{ type = 'string'; enum = @('left', 'right'); description = '左键 left（默认）或右键 right' }
                    double = @{ type = 'boolean'; description = '是否双击，默认 false' }
                } }
            } }
        }
        'mouse_drag' {
            return @{ type = 'function'; function = @{
                name = 'mouse_drag'
                description = '按住鼠标左键从 (x1, y1) 拖动到 (x2, y2)（物理像素）。'
                parameters = @{ type = 'object'; properties = @{
                    x1 = @{ type = 'integer'; description = '起点横坐标' }; y1 = @{ type = 'integer'; description = '起点纵坐标' }
                    x2 = @{ type = 'integer'; description = '终点横坐标' }; y2 = @{ type = 'integer'; description = '终点纵坐标' }
                }; required = @('x1', 'y1', 'x2', 'y2') }
            } }
        }
        'type_text' {
            return @{ type = 'function'; function = @{
                name = 'type_text'
                description = '向当前获得焦点的窗口输入一段文本（通过剪贴板粘贴，支持中文）。'
                parameters = @{ type = 'object'; properties = @{ text = @{ type = 'string'; description = '要输入的文本' } }; required = @('text') }
            } }
        }
        'press_keys' {
            return @{ type = 'function'; function = @{
                name = 'press_keys'
                description = '按下一组按键或组合键。例如 enter、esc、tab、ctrl+c、ctrl+v、alt+tab、win+r、win+d、alt+f4、f5、volumeup、volumedown、volumemute、playpause。'
                parameters = @{ type = 'object'; properties = @{ keys = @{ type = 'string'; description = '按键组合，用 + 连接，如 ctrl+shift+esc' } }; required = @('keys') }
            } }
        }
        'scroll' {
            return @{ type = 'function'; function = @{
                name = 'scroll'
                description = '滚动鼠标滚轮。direction 为 up 或 down，amount 为滚动格数（1-20，默认 3）。'
                parameters = @{ type = 'object'; properties = @{
                    direction = @{ type = 'string'; enum = @('up', 'down'); description = '向上或向下' }
                    amount = @{ type = 'integer'; description = '格数，1-20，默认 3' }
                }; required = @('direction') }
            } }
        }
        'get_system_status' {
            return @{ type = 'function'; function = @{
                name = 'get_system_status'
                description = '读取这台电脑当前的 CPU、内存、C 盘、实时网速、电池、开机时长和时间。'
                parameters = @{ type = 'object'; properties = @{} }
            } }
        }
        'windynamic_action' {
            return @{ type = 'function'; function = @{
                name = 'windynamic_action'
                description = '执行 Windynamic 内置操作：optimize（一键清理优化）、focus_start（开始专注计时）、focus_stop（结束专注）、panel（打开灵动岛面板）、ai_dock（打开底部 AI 窗口）、widgets_toggle（显示/隐藏桌面小组件）。'
                parameters = @{ type = 'object'; properties = @{ action = @{ type = 'string'; enum = @('optimize', 'focus_start', 'focus_stop', 'panel', 'ai_dock', 'widgets_toggle'); description = '要执行的操作' } }; required = @('action') }
            } }
        }
        'see_screen' {
            return @{ type = 'function'; function = @{
                name = 'see_screen'
                description = '截取当前主屏幕并把画面发给你观察（用于查看屏幕内容、确认操作结果）。需要当前模型支持图片输入。'
                parameters = @{ type = 'object'; properties = @{} }
            } }
        }
    }
    return $null
}

function Get-WdAiTools {
    if (-not (Test-WdAiAgentEnabled)) { return @() }
    $names = @('open_app', 'open_url', 'mouse_move', 'mouse_click', 'mouse_drag', 'type_text', 'press_keys', 'scroll', 'get_system_status', 'windynamic_action')
    if (Test-WdAiVisionEnabled) { $names += 'see_screen' }
    $list = @()
    foreach ($n in $names) {
        $sp = Get-WdAiToolSpec $n
        if ($sp) { $list += $sp }
    }
    return $list
}

function Get-WdAiToolLabel {
    param([string]$Name, $Arguments)
    $a = $Arguments
    if ($a -isnot [System.Collections.IDictionary]) { $a = @{} }
    switch ($Name) {
        'open_app'    { return ('打开 ' + [string]$a['name']) }
        'open_url'    { return ('打开网址 ' + [string]$a['url']) }
        'mouse_move'  { return ('移动鼠标到 ({0}, {1})' -f $a['x'], $a['y']) }
        'mouse_click' { $btn = $(if ([string]$a['button'] -eq 'right') { '右键' } else { '左键' }); $dbl = $(if ($a['double']) { '双击' } else { '点击' }); return ($dbl + $btn) }
        'mouse_drag'  { return '拖动鼠标' }
        'type_text'   { return '输入文字' }
        'press_keys'  { return ('按键 ' + [string]$a['keys']) }
        'scroll'      { return ('滚动页面（' + [string]$a['direction'] + '）') }
        'get_system_status' { return '读取系统状态' }
        'windynamic_action' { return ('内置操作 ' + [string]$a['action']) }
        'see_screen'  { return '截取屏幕' }
    }
    return $Name
}

# ---------- system prompt ----------
function Get-WdAiSystemPrompt {
    $base = ''
    try { $base = [string]$script:WdCfg.ai.systemPrompt } catch { }
    if (-not (Test-WdAiAgentEnabled)) { return $base }
    $lines = @()
    $lines += ''
    $lines += '【桌面操作能力】'
    $lines += '你可以调用工具直接操作这台 Windows 电脑：移动/点击/拖动鼠标、滚动滚轮、输入文字、按快捷键、打开程序或网址、读取系统状态、执行 Windynamic 内置操作。'
    try {
        $now = Get-Date
        $lines += ('当前时间：' + $now.ToString('yyyy-MM-dd HH:mm') + ' 周' + ('日一二三四五六'[[int]$now.DayOfWeek]))
    } catch { }
    try {
        if ('System.Windows.Forms.Screen' -as [type]) {
            $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
            $lines += ('主屏幕分辨率：{0}×{1} 物理像素，鼠标坐标原点在左上角。' -f $b.Width, $b.Height)
        }
    } catch { }
    try {
        $s = Get-WdSystemSnapshot
        if ($s) {
            $lines += ('当前状态：CPU {0}% · 内存 {1}% · C盘已用 {2}% · 已运行 {3}。' -f $s.CpuPct, $s.MemPct, $s.DiskPct, $s.UptimeText)
        }
    } catch { }
    $lines += '工具使用规则：'
    $lines += '1. 纯知识问答、写作、解释类问题直接回答，不需要调用工具；只有用户要求操作电脑或需要实时状态/屏幕信息时才调用工具。'
    $lines += '2. 每次只做必要且少量的动作；操作后根据结果决定下一步，最后用中文简述你做了什么、结果如何。'
    $lines += '3. 危险或不可逆操作（删除/覆盖文件、关机、格式化、支付、发送消息、修改系统设置、结束进程）必须先取得用户明确同意，不能擅自执行。'
    $lines += '4. 工具执行失败时如实说明原因，不要假装成功；坐标不确定时先截图或询问用户。'
    if (Test-WdAiVisionEnabled) {
        $lines += '5. 你可以调用 see_screen 截取主屏幕来观察画面；需要确认当前屏幕内容或核对操作结果时使用。截图只在下一轮请求中出现一次。'
    }
    return ($base + "`n" + ($lines -join "`n"))
}

# ---------- request (worker runspace: network only) ----------
function Start-WdAiChat {
    param([string]$Prompt, $Messages = $null, [switch]$WithTools)
    $ai = $script:WdCfg.ai
    if ([string]$ai.baseUrl -notmatch '^https?://') {
        throw 'API 地址必须以 http:// 或 https:// 开头，请到 设置 → AI 助手 检查'
    }
    if ($Messages) {
        $list = @($Messages)
    } else {
        $list = @(@{ role = 'system'; content = [string]$ai.systemPrompt }, @{ role = 'user'; content = $Prompt })
    }
    $msgJson = ConvertTo-Json -InputObject $list -Depth 20 -Compress
    $toolsJson = ''
    if ($WithTools) {
        $tools = @(Get-WdAiTools)
        if ($tools.Count -gt 0) { $toolsJson = ConvertTo-Json -InputObject $tools -Depth 12 -Compress }
    }
    $ps = [powershell]::Create()
    [void]$ps.AddScript({
        param($BaseUrl, $ApiKey, $Model, $MessagesJson, $ToolsJson)
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $payload = '{"model":' + (ConvertTo-Json $Model -Compress) + ',"temperature":0.5,"messages":' + $MessagesJson
            if ($ToolsJson) { $payload += ',"tools":' + $ToolsJson + ',"tool_choice":"auto"' }
            $payload += '}'
            $bytes = [Text.Encoding]::UTF8.GetBytes($payload)
            $resp = Invoke-RestMethod -Uri ($BaseUrl.TrimEnd('/') + '/chat/completions') -Method Post `
                -Headers @{ Authorization = ('Bearer ' + $ApiKey) } `
                -ContentType 'application/json; charset=utf-8' -Body $bytes -TimeoutSec 120
            $text = ''
            $calls = @()
            if ($resp -and $resp.choices -and $resp.choices.Count -gt 0) {
                $msg = $resp.choices[0].message
                if ($msg) {
                    if ($msg.content -is [string]) { $text = [string]$msg.content }
                    elseif ($msg.content) {
                        $parts = @()
                        foreach ($p in @($msg.content)) {
                            if ($p -is [string]) { $parts += $p }
                            elseif ($p -and $p.text) { $parts += [string]$p.text }
                        }
                        $text = ($parts -join '')
                    }
                    if ($msg.tool_calls) {
                        foreach ($tc in @($msg.tool_calls)) {
                            if (-not $tc) { continue }
                            $fn = $tc.function
                            $calls += @{ id = [string]$tc.id; name = [string]$fn.name; arguments = [string]$fn.arguments }
                        }
                    }
                }
            }
            if (-not $text -and @($calls).Count -eq 0) { $text = '(模型没有返回内容)' }
            return @{ ok = $true; text = $text; toolCalls = $calls }
        } catch {
            $detail = ''
            try { if ($_.ErrorDetails -and $_.ErrorDetails.Message) { $detail = [string]$_.ErrorDetails.Message } } catch { }
            $rawMsg = [string]$_.Exception.Message
            $status = 0
            try { if ($_.Exception.Response -and $_.Exception.Response.StatusCode) { $status = [int]$_.Exception.Response.StatusCode } } catch { }
            $hint = ''
            if ($status -eq 401 -or $rawMsg -match '\b401\b|Unauthorized|invalid_api_key|Incorrect API key') { $hint = 'API Key 无效或未填写，请到 设置 → AI 助手 检查' }
            elseif ($status -eq 402 -or $rawMsg -match '\b402\b|Insufficient|余额不足') { $hint = '账号额度不足，请到服务商控制台充值' }
            elseif ($status -eq 403 -or $rawMsg -match '\b403\b|Forbidden') { $hint = '没有访问权限：检查 API Key 权限或该模型是否已开通' }
            elseif ($status -eq 404 -or $rawMsg -match '\b404\b|Not Found') { $hint = '接口地址或模型名不存在：检查 Base URL（通常以 /v1 结尾）和模型名' }
            elseif ($status -eq 429 -or $rawMsg -match '\b429\b|rate limit|Too Many') { $hint = '请求过于频繁或额度用尽，请稍后再试' }
            elseif ($status -ge 500 -or $rawMsg -match '\b50[0234]\b|Service Unavailable|Bad Gateway') { $hint = '服务商暂时不可用，请稍后重试' }
            elseif ($rawMsg -match 'timed out|超时|Timeout|任务已取消|operation was canceled') { $hint = '请求超时或已取消：检查网络，或换用响应更快的模型' }
            elseif ($rawMsg -match 'resolve|Unable to connect|无法连接|远程名称|No such host') { $hint = '网络连接失败：检查 Base URL、代理设置或网络' }
            if ($detail.Length -gt 400) { $detail = $detail.Substring(0, 400) + '…' }
            $msg = '请求失败：' + $(if ($hint) { $hint + '（' + $rawMsg + '）' } else { $rawMsg })
            if ($detail) { $msg += ' ｜ ' + $detail }
            return @{ ok = $false; text = $msg; toolCalls = @() }
        }
    }).AddArgument([string]$ai.baseUrl).AddArgument([string]$ai.apiKey).AddArgument([string]$ai.model).AddArgument($msgJson).AddArgument($toolsJson)
    $handle = $ps.BeginInvoke()
    return @{ ps = $ps; handle = $handle }
}

function Test-WdAiJob {
    param($Job)
    return ($null -ne $Job -and $null -ne $Job.handle -and $Job.handle.IsCompleted)
}

function Complete-WdAiJob {
    param($Job)
    $result = @{ ok = $false; text = 'AI 返回空结果'; toolCalls = @() }
    try {
        $out = $Job.ps.EndInvoke($Job.handle)
        if ($out -and $out.Count -gt 0 -and $out[0] -is [hashtable]) { $result = $out[0] }
    } catch {
        $result = @{ ok = $false; text = ('出错：' + $_.Exception.Message); toolCalls = @() }
    } finally {
        try { $Job.ps.Dispose() } catch { }
    }
    return $result
}

function Get-WdAiHistoryHasImage {
    for ($i = $script:AiHistory.Count - 1; $i -ge 0 -and $i -ge ($script:AiHistory.Count - 4); $i--) {
        $m = $script:AiHistory[$i]
        if ([string]$m.role -eq 'user' -and ($m.content -isnot [string])) { return $true }
        if ([string]$m.role -eq 'assistant' -and [string]$m.content -ne '') { break }
    }
    return $false
}

function Remove-WdAiLastImageMessage {
    for ($i = $script:AiHistory.Count - 1; $i -ge 0; $i--) {
        $m = $script:AiHistory[$i]
        if ([string]$m.role -eq 'user' -and ($m.content -isnot [string])) { $script:AiHistory.RemoveAt($i); return $true }
        if ([string]$m.role -eq 'user' -and ($m.content -is [string])) { break }
    }
    return $false
}

function Get-WdAiRequestMessages {
    $hist = @($script:AiHistory)
    $max = 6
    try { $max = [Math]::Max(1, [int]$script:WdCfg.ai.maxTurns) } catch { }
    $userIdx = @()
    for ($i = 0; $i -lt $hist.Count; $i++) {
        if ([string]$hist[$i].role -eq 'user' -and ($hist[$i].content -is [string])) { $userIdx += $i }
    }
    $start = 0
    if ($userIdx.Count -gt $max) { $start = $userIdx[$userIdx.Count - $max] }
    $slice = @()
    if ($hist.Count -gt $start) { $slice = @($hist[$start..($hist.Count - 1)]) }
    return @(@{ role = 'system'; content = (Get-WdAiSystemPrompt) }) + $slice
}

function Start-WdAiNextRequest {
    $msgs = Get-WdAiRequestMessages
    $script:AiJob = Start-WdAiChat '' $msgs -WithTools:(Test-WdAiAgentEnabled)
}

function Invalidate-WdAiViews {
    try { if ($script:IslForm -and -not $script:IslForm.IsDisposed -and $script:IslState -eq 'ai') { if (Get-Command Update-WdIslandFrame -ErrorAction SilentlyContinue) { Update-WdIslandFrame } } } catch { }
    try { if ($script:DockForm -and -not $script:DockForm.IsDisposed -and $script:DockForm.Visible) { $script:DockForm.Invalidate() } } catch { }
}

function Update-WdAiGlowMode {
    if (-not (Test-WdAiEnabled)) { Set-WdGlowMode 'off'; return }
    $dockOn = ($null -ne $script:DockForm -and -not $script:DockForm.IsDisposed -and $script:DockForm.Visible)
    $islOn = ($script:IslState -eq 'ai' -and $script:IslForm -and -not $script:IslForm.IsDisposed)
    if ($dockOn -or $islOn) {
        if ($script:AiBusy) { Set-WdGlowMode 'busy' } else { Set-WdGlowMode 'idle' }
    } else {
        Set-WdGlowMode 'off'
    }
}

function Set-WdAiInputsEnabled {
    param([bool]$Enabled)
    try { if ($script:IslAiBox -and -not $script:IslAiBox.IsDisposed) { $script:IslAiBox.Enabled = $Enabled } } catch { }
    try { if ($script:DockInput -and -not $script:DockInput.IsDisposed) { $script:DockInput.Enabled = $Enabled } } catch { }
}

function Get-WdAiStatusText {
    if ($script:AiFlash.Text -ne '' -and (Get-Date) -lt $script:AiFlash.Until) { return [string]$script:AiFlash.Text }
    if ($script:AiBusy) {
        if ($script:AiActivity) { return [string]$script:AiActivity }
        return '思考中…'
    }
    if ($script:AiRound -gt 0) { return ('第 ' + $script:AiRound + ' 轮 · 就绪') }
    return '就绪'
}

function Get-WdAiTranscript {
    # 供对话窗口显示：只含用户与助手的可见文本
    $list = New-Object System.Collections.ArrayList
    foreach ($m in @($script:AiHistory)) {
        $role = [string]$m.role
        if ($role -eq 'user' -and ($m.content -is [string]) -and [string]$m.content -ne '') { [void]$list.Add(@{ role = 'user'; content = [string]$m.content }) }
        elseif ($role -eq 'assistant' -and ($m.content -is [string]) -and [string]$m.content -ne '') { [void]$list.Add(@{ role = 'assistant'; content = [string]$m.content }) }
    }
    # 失败提示：历史已回滚，但界面仍要把问题与错误原因显示出来
    if (-not $script:AiBusy -and $script:AiAnswer -and $script:AiQuestion) {
        $lastRole = ''
        if ($list.Count -gt 0) { $lastRole = [string]$list[$list.Count - 1].role }
        if ($lastRole -ne 'assistant' -or [string]$list[$list.Count - 1].content -ne [string]$script:AiAnswer) {
            [void]$list.Add(@{ role = 'assistant'; content = [string]$script:AiAnswer })
        }
    }
    return ,$list
}

# ---------- conversation actions ----------
function Reset-WdAiChat {
    if ($script:AiBusy) { return }
    $script:AiHistory.Clear()
    $script:AiRound = 0
    $script:AiQuestion = ''
    $script:AiAnswer = ''
    $script:AiFlash.Text = ''
    $script:AiActivity = ''
    Start-WdAiNewSession
    Invalidate-WdAiViews
}

function Open-WdAiSession {
    param([string]$Id)
    if ($script:AiBusy) { return $false }
    $s = Set-WdAiSessionActive $Id
    if (-not $s) { return $false }
    $script:AiHistory.Clear()
    $script:AiQuestion = ''
    $script:AiAnswer = ''
    $round = 0
    foreach ($m in $s.messages) {
        $role = [string]$m.role
        $content = [string]$m.content
        if ($role -ne 'user' -and $role -ne 'assistant') { continue }
        [void]$script:AiHistory.Add(@{ role = $role; content = $content })
        if ($role -eq 'user') { $script:AiQuestion = $content }
        elseif ($role -eq 'assistant') { $script:AiAnswer = $content; $round++ }
    }
    $script:AiRound = $round
    $script:AiActivity = ''
    $script:AiFlash.Text = ''
    Invalidate-WdAiViews
    return $true
}

function Copy-WdAiAnswer {
    $ans = [string]$script:AiAnswer
    if (-not $ans) { $script:AiFlash.Text = '没有可复制的内容' }
    else {
        try {
            [System.Windows.Forms.Clipboard]::SetText($ans)
            $script:AiFlash.Text = '已复制'
        } catch { $script:AiFlash.Text = '复制失败' }
    }
    $script:AiFlash.Until = (Get-Date).AddMilliseconds(1800)
    Invalidate-WdAiViews
}

function Send-WdAiPrompt {
    param([string]$Text)
    $q = ([string]$Text).Trim()
    if (-not $q) { return $false }
    if (-not (Test-WdAiEnabled)) { Show-WdToast 'AI 助手已禁用：设置 → AI 助手 → 启用'; return $false }
    if (-not (Test-WdAiConfigured)) { Show-WdToast 'AI 未配置：托盘 → 设置 → 填 API Key'; return $false }
    if ($script:AiBusy) {
        $script:AiFlash.Text = 'AI 正在思考，请稍候'
        $script:AiFlash.Until = (Get-Date).AddMilliseconds(1600)
        Invalidate-WdAiViews
        return $false
    }
    $script:AiQuestion = $q
    $script:AiAnswer = ''
    $script:AiFlash.Text = ''
    $script:AiActivity = ''
    $script:AiToolRound = 0
    $script:AiVisionRetried = $false
    $script:AiPendingImage = ''
    $script:AiBusy = $true
    $script:AiTurnHistoryStart = $script:AiHistory.Count
    [void]$script:AiHistory.Add(@{ role = 'user'; content = $q })
    Add-WdAiHistoryMessage 'user' $q
    Set-WdAiInputsEnabled $false
    Update-WdAiGlowMode
    try { Start-WdAiNextRequest } catch { $script:AiBusy = $false; Set-WdAiInputsEnabled $true; $script:AiAnswer = ('启动请求失败：' + $_.Exception.Message) }
    Invalidate-WdAiViews
    return $true
}

# ---------- tool execution ----------
function New-WdAiToolResult {
    param([bool]$Ok, [string]$Text, [string]$Image = '')
    return @{ ok = $Ok; text = $Text; image = $Image }
}

function Resolve-WdAiAppTarget {
    param([string]$Name)
    $n = ([string]$Name).Trim()
    if (-not $n) { return $null }
    $key = $n.ToLowerInvariant()
    $map = @{
        'notepad' = 'notepad.exe'; '记事本' = 'notepad.exe'
        'calc' = 'calc.exe'; 'calculator' = 'calc.exe'; '计算器' = 'calc.exe'
        'mspaint' = 'mspaint.exe'; 'paint' = 'mspaint.exe'; '画图' = 'mspaint.exe'
        'explorer' = 'explorer.exe'; '资源管理器' = 'explorer.exe'; '文件管理器' = 'explorer.exe'; '文件资源管理器' = 'explorer.exe'
        'cmd' = 'cmd.exe'; '命令提示符' = 'cmd.exe'; 'powershell' = 'powershell.exe'
        'wt' = 'wt.exe'; '终端' = 'wt.exe'; 'windows terminal' = 'wt.exe'
        'taskmgr' = 'taskmgr.exe'; '任务管理器' = 'taskmgr.exe'
        'settings' = 'ms-settings:'; '设置' = 'ms-settings:'; '系统设置' = 'ms-settings:'
        'control' = 'control.exe'; '控制面板' = 'control.exe'
        'edge' = 'msedge.exe'; '浏览器' = 'msedge.exe'; 'microsoft edge' = 'msedge.exe'
        'chrome' = 'chrome.exe'; 'google chrome' = 'chrome.exe'
        'code' = 'code.cmd'; 'vscode' = 'code.cmd'; 'vs code' = 'code.cmd'
        'wechat' = 'weixin.exe'; '微信' = 'weixin.exe'
        'qq' = 'QQ.exe'
        'snip' = 'snippingtool.exe'; 'snippingtool' = 'snippingtool.exe'; '截图' = 'snippingtool.exe'; '截图工具' = 'snippingtool.exe'
    }
    if ($map.ContainsKey($key)) { return [string]$map[$key] }
    if ($n -match '^ms-settings:[A-Za-z0-9./?=_&%-]*$') { return $n }
    if ($n -match '^[A-Za-z]:\\' -or $n -match '\\' -or $n -match '^[A-Za-z0-9_.\- ]+\.(exe|cmd|bat|msc)$') { return $n }
    return $null
}

function Get-WdAiKeyVkMap {
    $m = @{
        'enter' = 0x0D; 'return' = 0x0D; 'esc' = 0x1B; 'escape' = 0x1B; 'tab' = 0x09; 'space' = 0x20
        'backspace' = 0x08; 'delete' = 0x2E; 'del' = 0x2E; 'insert' = 0x2D
        'up' = 0x26; 'down' = 0x28; 'left' = 0x25; 'right' = 0x27
        'home' = 0x24; 'end' = 0x23; 'pageup' = 0x21; 'pagedown' = 0x22
        'volumeup' = 0xAF; 'volumedown' = 0xAE; 'volumemute' = 0xAD; 'mute' = 0xAD
        'playpause' = 0xB3; 'nexttrack' = 0xB0; 'prevtrack' = 0xB1
        'f1' = 0x70; 'f2' = 0x71; 'f3' = 0x72; 'f4' = 0x73; 'f5' = 0x74; 'f6' = 0x75
        'f7' = 0x76; 'f8' = 0x77; 'f9' = 0x78; 'f10' = 0x79; 'f11' = 0x7A; 'f12' = 0x7B
    }
    return $m
}

function Test-WdAiKeyBlocked {
    # AI 按键安全护栏：不允许模拟会让用户被锁在系统外的组合键
    param([string[]]$Parts, [int]$Vk)
    $low = @()
    foreach ($p in @($Parts)) { $low += ([string]$p).ToLowerInvariant() }
    $hasWin = ($low -contains 'win' -or $low -contains 'windows')
    if ($hasWin -and ($Vk -eq 0x4C -or $Vk -eq 0x55)) { return $true }
    $hasCtrl = ($low -contains 'ctrl' -or $low -contains 'control')
    if ($hasCtrl -and ($low -contains 'alt') -and $Vk -eq 0x2E) { return $true }
    return $false
}

function Invoke-WdAiTool {
    param([string]$Name, $Arguments)
    $a = @{}
    if ($Arguments -is [System.Collections.IDictionary]) {
        foreach ($k in @($Arguments.Keys)) { $a[[string]$k] = $Arguments[$k] }
    }
    try {
        if (-not (Initialize-WdNative)) { return (New-WdAiToolResult $false '本机原生组件初始化失败，无法执行工具') }
        switch ($Name) {
            'open_app' {
                $raw = [string]$a['name']
                $target = Resolve-WdAiAppTarget $raw
                if (-not $target) { return (New-WdAiToolResult $false ('不认识的程序名「' + $raw + '」。请使用常见名称（记事本/计算器/画图/设置/任务管理器/资源管理器/cmd/Edge/Chrome/微信/QQ/截图工具）或直接给出完整 .exe 路径。')) }
                try {
                    $p = Start-Process -FilePath $target -PassThru -ErrorAction Stop
                    $extra = ''
                    if ($p) { $extra = '（PID ' + $p.Id + '）' }
                    return (New-WdAiToolResult $true ('已打开 ' + $raw + ' → ' + $target + $extra))
                } catch {
                    if ($target -eq 'weixin.exe') {
                        try { $p2 = Start-Process -FilePath 'WeChat.exe' -PassThru -ErrorAction Stop; return (New-WdAiToolResult $true ('已打开 ' + $raw + ' → WeChat.exe')) } catch { }
                    }
                    return (New-WdAiToolResult $false ('打开失败：' + $_.Exception.Message))
                }
            }
            'open_url' {
                $u = ([string]$a['url']).Trim()
                if ($u -notmatch '^https?://[^\s]+$') { return (New-WdAiToolResult $false '网址必须以 http:// 或 https:// 开头') }
                Start-Process -FilePath $u
                return (New-WdAiToolResult $true ('已用默认浏览器打开 ' + $u))
            }
            'mouse_move' {
                $x = [int]$a['x']; $y = [int]$a['y']
                $vr = [System.Windows.Forms.SystemInformation]::VirtualScreen
                if ($x -lt $vr.Left -or $x -ge $vr.Right -or $y -lt $vr.Top -or $y -ge $vr.Bottom) {
                    return (New-WdAiToolResult $false ('坐标 ({0},{1}) 超出屏幕范围：虚拟桌面 {2}..{3} × {4}..{5}' -f $x, $y, $vr.Left, ($vr.Right - 1), $vr.Top, ($vr.Bottom - 1)))
                }
                [void][WdNative]::MoveCursor($x, $y)
                return (New-WdAiToolResult $true ('鼠标已移动到 ({0}, {1})' -f $x, $y))
            }
            'mouse_click' {
                $right = ([string]$a['button'] -eq 'right')
                $dbl = [bool]$a['double']
                $moved = ''
                if ($a.ContainsKey('x') -and $a.ContainsKey('y') -and $null -ne $a['x'] -and $null -ne $a['y']) {
                    $vr = [System.Windows.Forms.SystemInformation]::VirtualScreen
                    $x = [int]$a['x']; $y = [int]$a['y']
                    if ($x -lt $vr.Left -or $x -ge $vr.Right -or $y -lt $vr.Top -or $y -ge $vr.Bottom) { return (New-WdAiToolResult $false '点击坐标超出屏幕范围') }
                    [void][WdNative]::MoveCursor($x, $y)
                    Start-Sleep -Milliseconds 80
                    $moved = (' ({0}, {1})' -f $x, $y)
                }
                [WdNative]::MouseClick($right, $dbl)
                return (New-WdAiToolResult $true ((Get-WdAiToolLabel 'mouse_click' $a) + $moved + ' 已执行'))
            }
            'mouse_drag' {
                $x1 = [int]$a['x1']; $y1 = [int]$a['y1']; $x2 = [int]$a['x2']; $y2 = [int]$a['y2']
                $vr = [System.Windows.Forms.SystemInformation]::VirtualScreen
                if ($x1 -lt $vr.Left -or $x1 -ge $vr.Right -or $y1 -lt $vr.Top -or $y1 -ge $vr.Bottom -or $x2 -lt $vr.Left -or $x2 -ge $vr.Right -or $y2 -lt $vr.Top -or $y2 -ge $vr.Bottom) {
                    return (New-WdAiToolResult $false ('拖动坐标超出屏幕范围：虚拟桌面 {0}..{1} × {2}..{3}' -f $vr.Left, ($vr.Right - 1), $vr.Top, ($vr.Bottom - 1)))
                }
                [void][WdNative]::MoveCursor($x1, $y1)
                Start-Sleep -Milliseconds 80
                [WdNative]::MouseButton($false, $true)
                for ($i = 1; $i -le 16; $i++) {
                    $px = [int]($x1 + ($x2 - $x1) * $i / 16.0)
                    $py = [int]($y1 + ($y2 - $y1) * $i / 16.0)
                    [void][WdNative]::MoveCursor($px, $py)
                    Start-Sleep -Milliseconds 12
                }
                [WdNative]::MouseButton($false, $false)
                return (New-WdAiToolResult $true ('已从 ({0},{1}) 拖动到 ({2},{3})' -f $x1, $y1, $x2, $y2))
            }
            'type_text' {
                $t = [string]$a['text']
                if (-not $t) { return (New-WdAiToolResult $false 'text 不能为空') }
                try {
                    [System.Windows.Forms.Clipboard]::SetText($t)
                } catch { return (New-WdAiToolResult $false ('写入剪贴板失败：' + $_.Exception.Message)) }
                Start-Sleep -Milliseconds 90
                [WdNative]::SendKeyCombo([byte[]]@(0x11), 0x56)
                return (New-WdAiToolResult $true ('已输入 ' + $t.Length + ' 个字符'))
            }
            'press_keys' {
                $spec = ([string]$a['keys']).Trim()
                if (-not $spec) { return (New-WdAiToolResult $false 'keys 不能为空') }
                $vkMap = Get-WdAiKeyVkMap
                $mods = New-Object System.Collections.ArrayList
                $vk = $null
                $parts = @($spec -split '\+' | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ -ne '' })
                foreach ($p in $parts) {
                    switch ($p) {
                        'ctrl' { [void]$mods.Add([byte]0x11) }
                        'control' { [void]$mods.Add([byte]0x11) }
                        'alt' { [void]$mods.Add([byte]0x12) }
                        'shift' { [void]$mods.Add([byte]0x10) }
                        'win' { [void]$mods.Add([byte]0x5B) }
                        'windows' { [void]$mods.Add([byte]0x5B) }
                        default {
                            if ($vkMap.ContainsKey($p)) { $vk = [byte]$vkMap[$p] }
                            elseif ($p.Length -eq 1) {
                                $ch = [char]::ToUpperInvariant($p[0])
                                if (($ch -ge [char]'A' -and $ch -le [char]'Z') -or ($ch -ge [char]'0' -and $ch -le [char]'9')) { $vk = [byte][int]$ch }
                            }
                        }
                    }
                }
                if ($null -eq $vk) { return (New-WdAiToolResult $false ('无法识别的按键组合：' + $spec)) }
                if (Test-WdAiKeyBlocked -Parts $parts -Vk ([int]$vk)) {
                    return (New-WdAiToolResult $false '出于安全考虑，已阻止 Win+L（锁屏）、Win+U（辅助功能）或 Ctrl+Alt+Del 等系统级按键，请让用户手动操作')
                }
                $modArr = [byte[]]@($mods | ForEach-Object { [byte]$_ })
                [WdNative]::SendKeyCombo($modArr, [byte]$vk)
                return (New-WdAiToolResult $true ('已按键 ' + $spec))
            }
            'scroll' {
                $dir = ([string]$a['direction']).ToLowerInvariant()
                if ($dir -ne 'up' -and $dir -ne 'down') { return (New-WdAiToolResult $false 'direction 只能是 up 或 down') }
                $amt = 3
                if ($a.ContainsKey('amount') -and $null -ne $a['amount']) { $amt = [int]$a['amount'] }
                if ($amt -lt 1) { $amt = 1 }
                if ($amt -gt 20) { $amt = 20 }
                if ($a.ContainsKey('x') -and $a.ContainsKey('y')) { [void][WdNative]::MoveCursor([int]$a['x'], [int]$a['y']); Start-Sleep -Milliseconds 60 }
                $delta = 120 * $amt
                if ($dir -eq 'down') { $delta = -$delta }
                [WdNative]::ScrollWheel($delta)
                return (New-WdAiToolResult $true ('已向' + $(if ($dir -eq 'up') { '上' } else { '下' }) + '滚动 ' + $amt + ' 格'))
            }
            'get_system_status' {
                $s = Get-WdSystemSnapshot
                if (-not $s) { return (New-WdAiToolResult $false '读取系统状态失败') }
                $txt = ('CPU {0}% · 内存 {1}%（已用 {2} / {3} MB）· C盘已用 {4}%（剩余 {5} GB / 共 {6} GB）· 网速 {7} · 电池 {8} · 已运行 {9} · 时间 {10} {11}' -f `
                    $s.CpuPct, $s.MemPct, $s.MemUsedMB, $s.MemTotalMB, $s.DiskPct, $s.DiskFreeGB, $s.DiskTotalGB, (Format-WdNetLine $s), `
                    $(if ([int]$s.BatteryPct -ge 0) { ([string]$s.BatteryPct + '%' + $(if ($s.BatteryCharging) { '（充电中）' } else { '' })) } else { '无电池' }), `
                    $s.UptimeText, $s.TimeText, $s.DateText)
                return (New-WdAiToolResult $true $txt)
            }
            'windynamic_action' {
                $act = ([string]$a['action']).ToLowerInvariant()
                switch ($act) {
                    'optimize' {
                        # 与面板/托盘/热键入口一致：服务被禁用时不执行
                        if ((Get-Command Test-WdOptimizeEnabled -ErrorAction SilentlyContinue) -and -not (Test-WdOptimizeEnabled)) {
                            return (New-WdAiToolResult $false '系统优化服务已禁用：设置 → 系统优化 → 启用')
                        }
                        $r = Invoke-WdOptimize
                        $tfiles = [int]$r.TempFiles + [int]$r.BrowserFiles + [int]$r.ThumbFiles
                        $tmb = [double]$r.TempMB + [double]$r.BrowserMB + [double]$r.ThumbMB
                        return (New-WdAiToolResult $true ('一键优化完成：清理 {0} 个文件（{1} MB），释放内存 {2} MB' -f $tfiles, [Math]::Round($tmb, 1), [int]$r.MemMB))
                    }
                    'focus_start' { Start-WdFocus; return (New-WdAiToolResult $true ('已开始专注计时 ' + [int]$script:WdCfg.focus.minutes + ' 分钟')) }
                    'focus_stop'  { Stop-WdFocus -Silent $true; return (New-WdAiToolResult $true '已结束专注计时') }
                    'panel'       { Show-WdIslandPanel; return (New-WdAiToolResult $true '已打开灵动岛面板') }
                    'ai_dock'     { if (Get-Command Show-WdAiDock -ErrorAction SilentlyContinue) { Show-WdAiDock }; return (New-WdAiToolResult $true '已打开底部 AI 窗口') }
                    'widgets_toggle' { $vis = Toggle-WdWidgets; return (New-WdAiToolResult $true $(if ($vis) { '已显示桌面小组件' } else { '已隐藏桌面小组件' })) }
                }
                return (New-WdAiToolResult $false ('不支持的操作：' + $act))
            }
            'see_screen' {
                if (-not (Test-WdAiVisionEnabled)) { return (New-WdAiToolResult $false '视觉功能未启用：请到设置 → AI 助手勾选「允许 AI 看屏幕」') }
                $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
                $bmp = New-Object System.Drawing.Bitmap($b.Width, $b.Height)
                $g = [System.Drawing.Graphics]::FromImage($bmp)
                try {
                    $g.CopyFromScreen($b.X, $b.Y, 0, 0, $b.Size)
                } finally {
                    $g.Dispose()
                }
                $outBmp = $bmp
                $outW = $b.Width; $outH = $b.Height
                $maxW = 1280
                if ($b.Width -gt $maxW) {
                    $nh = [int][Math]::Round($b.Height * $maxW / $b.Width)
                    $small = New-Object System.Drawing.Bitmap($maxW, $nh)
                    $sg = [System.Drawing.Graphics]::FromImage($small)
                    $sg.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                    $sg.DrawImage($bmp, 0, 0, $maxW, $nh)
                    $sg.Dispose()
                    $bmp.Dispose()
                    $outBmp = $small
                    $outW = $maxW; $outH = $nh
                }
                $ms = New-Object System.IO.MemoryStream
                $outBmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Jpeg)
                $bytes = $ms.ToArray()
                $ms.Dispose()
                $outBmp.Dispose()
                $b64 = [Convert]::ToBase64String($bytes)
                return (New-WdAiToolResult $true ('已截取主屏 {0}×{1}，压缩为 {2}×{3} JPEG（{4} KB），画面将在下一轮请求中提供给你。' -f $b.Width, $b.Height, $outW, $outH, [int]($bytes.Length / 1024)) $b64)
            }
            default { return (New-WdAiToolResult $false ('未知工具：' + $Name)) }
        }
    } catch {
        return (New-WdAiToolResult $false ('工具执行出错：' + $_.Exception.Message))
    }
}

function Update-WdAiWork {
    # 由灵动岛 / AI 底部窗口的计时器调用；返回 $true 表示界面需要重绘
    if (-not $script:AiBusy -or -not $script:AiJob) { return $false }
    if (-not (Test-WdAiJob $script:AiJob)) { return $false }
    $r = Complete-WdAiJob $script:AiJob
    $script:AiJob = $null
    $calls = @($r.toolCalls)
    if ($r.ok -and $calls.Count -gt 0) {
        $toolCallsJson = @()
        foreach ($tc in $calls) { $toolCallsJson += @{ id = [string]$tc.id; type = 'function'; function = @{ name = [string]$tc.name; arguments = [string]$tc.arguments } } }
        [void]$script:AiHistory.Add(@{ role = 'assistant'; content = [string]$r.text; tool_calls = $toolCallsJson })
        $script:AiPendingImage = ''
        $maxRounds = 4
        try { $maxRounds = [Math]::Max(1, [int]$script:WdCfg.ai.maxToolRounds) } catch { }
        if ($script:AiToolRound -ge $maxRounds) {
            # 进入本轮前已到上限：不再执行工具，直接收尾（防止模型反复申请工具调用拖住界面）
            $script:AiBusy = $false
            $script:AiActivity = ''
            $final = '已达到单次提问的工具调用上限（' + $maxRounds + ' 轮），先停在这里。可以继续追问。'
            [void]$script:AiHistory.Add(@{ role = 'assistant'; content = $final })
            $script:AiAnswer = $final
            $script:AiRound++
            Add-WdAiHistoryMessage 'assistant' $final
            Set-WdAiInputsEnabled $true
            Update-WdAiGlowMode
            Invalidate-WdAiViews
            return $true
        }
        $script:AiToolRound++
        foreach ($tc in $calls) {
            $tname = [string]$tc.name
            $argText = [string]$tc.arguments
            $targs = @{}
            $badArgs = $false
            if ($argText -and $argText.Trim()) {
                try {
                    $parsed = $argText | ConvertFrom-Json
                    if ($parsed) { foreach ($p in $parsed.PSObject.Properties) { $targs[$p.Name] = $p.Value } }
                } catch { $badArgs = $true }
            }
            $script:AiActivity = ('正在执行：' + (Get-WdAiToolLabel $tname $targs))
            Invalidate-WdAiViews
            if ($badArgs) {
                $tr = New-WdAiToolResult $false ('工具参数不是合法 JSON：' + $argText)
            } else {
                $logArg = ($argText -replace '\s+', ' ')
                if ($logArg.Length -gt 160) { $logArg = $logArg.Substring(0, 160) + '…' }
                Write-WdLog ('ai tool: ' + $tname + ' ' + $logArg)
                $tr = Invoke-WdAiTool $tname $targs
            }
            [void]$script:AiHistory.Add(@{ role = 'tool'; tool_call_id = [string]$tc.id; name = $tname; content = [string]$tr.text })
            if ($tr.image) { $script:AiPendingImage = [string]$tr.image }
        }
        if ($script:AiToolRound -ge $maxRounds) {
            $script:AiBusy = $false
            $script:AiActivity = ''
            $final = '已达到单次提问的工具调用上限（' + $maxRounds + ' 轮），先停在这里。可以继续追问。'
            [void]$script:AiHistory.Add(@{ role = 'assistant'; content = $final })
            $script:AiAnswer = $final
            $script:AiRound++
            Add-WdAiHistoryMessage 'assistant' $final
            Set-WdAiInputsEnabled $true
            Update-WdAiGlowMode
            Invalidate-WdAiViews
            return $true
        }
        if ($script:AiPendingImage) {
            $imgMsg = @{ role = 'user'; content = @(@{ type = 'text'; text = '这是你刚才调用 see_screen 截取的主屏画面（物理像素坐标）：' }, @{ type = 'image_url'; image_url = @{ url = ('data:image/jpeg;base64,' + $script:AiPendingImage) } }) }
            [void]$script:AiHistory.Add($imgMsg)
            $script:AiVisionRetried = $false
        }
        $script:AiActivity = '正在继续思考…'
        try { Start-WdAiNextRequest } catch { $script:AiBusy = $false; $script:AiAnswer = ('启动请求失败：' + $_.Exception.Message); Set-WdAiInputsEnabled $true }
        Invalidate-WdAiViews
        return $true
    }
    $text = [string]$r.text
    if ($r.ok) {
        [void]$script:AiHistory.Add(@{ role = 'assistant'; content = $text })
        $script:AiAnswer = $text
        $script:AiRound++
        $script:AiActivity = ''
        Add-WdAiHistoryMessage 'assistant' $text
    } else {
        if (-not $script:AiVisionRetried -and (Get-WdAiHistoryHasImage)) {
            # 当前模型很可能不支持图片输入：移除截图消息后重试一次
            $script:AiVisionRetried = $true
            [void](Remove-WdAiLastImageMessage)
            [void]$script:AiHistory.Add(@{ role = 'user'; content = '（截图发送失败：当前模型可能不支持图片输入。请不要再看屏幕，改用文字告知用户需要选择支持视觉的模型，例如 gpt-4o-mini / qwen-vl / glm-4v。）' })
            Write-WdLog 'ai vision fallback: retry without image'
            $script:AiActivity = '当前模型不支持图片，重试中…'
            try { Start-WdAiNextRequest } catch { $script:AiBusy = $false; Set-WdAiInputsEnabled $true }
            Invalidate-WdAiViews
            return $true
        }
        $script:AiAnswer = $text
        $script:AiActivity = ''
        # 回滚本轮的 API 上下文与本地历史，界面仍保留问题与错误提示
        try {
            $cnt = $script:AiHistory.Count - $script:AiTurnHistoryStart
            if ($cnt -gt 0 -and $script:AiTurnHistoryStart -ge 0) { $script:AiHistory.RemoveRange($script:AiTurnHistoryStart, $cnt) }
        } catch { }
        Remove-WdAiLastUserMessage
    }
    $script:AiBusy = $false
    Set-WdAiInputsEnabled $true
    Update-WdAiGlowMode
    Invalidate-WdAiViews
    return $true
}
