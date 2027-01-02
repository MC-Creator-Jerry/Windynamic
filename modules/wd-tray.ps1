#requires -Version 5.1
# Windynamic tray icon + context menu + autostart helpers (dot-sourced).

$script:WdTray = $null
$script:WdTrayMenu = $null
$script:WdTrayItems = @{}

function Test-WdAutoStart {
    try {
        $p = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue
        return ($null -ne $p -and $null -ne $p.Windynamic)
    } catch { return $false }
}

function Set-WdAutoStart {
    param([bool]$Enable)
    $run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    $vbs = Join-Path $script:WdRoot 'Windynamic.vbs'
    try {
        if ($Enable) {
            if (-not (Test-Path -LiteralPath $run)) { New-Item -Path $run -Force | Out-Null }
            Set-ItemProperty -Path $run -Name 'Windynamic' -Value ('wscript.exe "' + $vbs + '"') -Type String
        } else {
            Remove-ItemProperty -Path $run -Name 'Windynamic' -ErrorAction SilentlyContinue
        }
        return $true
    } catch {
        Write-WdLog ("autostart: " + $_.Exception.Message)
        return $false
    }
}

function Get-WdAppIcon {
    # 托盘专用高对比度图标（亮色胶囊，深/浅色任务栏都清晰可见）；缺失时退回主图标
    foreach ($name in @('windynamic-tray.ico', 'windynamic.ico')) {
        $ico = Join-Path $script:WdRoot ('assets\' + $name)
        try {
            if (Test-Path -LiteralPath $ico) {
                $icon = New-Object System.Drawing.Icon($ico)
                if ($icon -and $icon.Width -ge 16) { return $icon }
            }
        } catch {
            Write-WdLog ('tray icon load failed (' + $name + '): ' + $_.Exception.Message)
        }
    }
    try { return [System.Drawing.SystemIcons]::Application } catch { return $null }
}

function Update-WdTrayMenu {
    $items = $script:WdTrayItems
    if (-not $items -or $items.Count -eq 0) { return }
    try {
        if ($items.ContainsKey('widgets')) {
            $items['widgets'].Text = $(if (Test-WdWidgetsVisible) { '隐藏桌面小组件' } else { '显示桌面小组件' })
        }
        if ($items.ContainsKey('autostart')) {
            $items['autostart'].Checked = (Test-WdAutoStart)
        }
        if ($items.ContainsKey('island')) {
            $items['island'].Text = $(if ($script:IslForm -and -not $script:IslForm.IsDisposed) { '关闭灵动岛' } else { '显示灵动岛' })
        }
        if ($items.ContainsKey('focus')) {
            $baseTxt = $(if ($script:WdFocus -and $script:WdFocus.Active) { '结束专注' } else { '开始专注' })
            $items['focus'].Text = ($baseTxt + (Get-WdTrayHotkeySuffix 'Focus'))
        }
        if ($script:WdTray) {
            $tip = 'Windynamic'
            if ($script:IslSnap) { $tip = ('Windynamic  CPU {0}%  内存 {1}%' -f $script:IslSnap.CpuPct, $script:IslSnap.MemPct) }
            if ($tip.Length -gt 63) { $tip = $tip.Substring(0, 63) }
            $script:WdTray.Text = $tip
        }
    } catch { }
}

function Remove-WdTray {
    # 干净移除托盘图标：保证退出 / 重启后任务栏不残留幽灵图标，也不会出现两个同类图标
    try {
        $ni = $script:WdTray
        if ($ni) {
            try { $ni.Visible = $false } catch { }
            try { $ni.ContextMenuStrip = $null } catch { }
            try { $ni.Dispose() } catch { }
            Write-WdLog 'tray icon removed'
        }
    } catch { }
    $script:WdTray = $null
    $script:WdTrayMenu = $null
    $script:WdTrayItems = @{}
}

function New-WdTray {
    # 托盘图标永远只有一个：已存在则复用，不重复创建
    if ($script:WdTray) {
        Write-WdLog 'tray icon already exists, reused'
        return
    }
    $ni = New-Object System.Windows.Forms.NotifyIcon
    $icon = Get-WdAppIcon
    if ($icon) { $ni.Icon = $icon } else { Write-WdLog 'tray: no icon available' }
    $ni.Text = 'Windynamic'
    $ni.Visible = $true
    Write-WdLog 'tray icon created'

    $menu = New-Object System.Windows.Forms.ContextMenuStrip

    $miPanel = New-Object System.Windows.Forms.ToolStripMenuItem(('展开灵动岛面板' + (Get-WdTrayHotkeySuffix 'Panel')))
    $miPanel.Add_Click({ try { Show-WdIslandPanel } catch { } })
    [void]$menu.Items.Add($miPanel)

    $miAi = New-Object System.Windows.Forms.ToolStripMenuItem(('AI 底部窗口' + (Get-WdTrayHotkeySuffix 'AiDock')))
    $miAi.Add_Click({ try { Toggle-WdAiDock } catch { } })
    [void]$menu.Items.Add($miAi)

    $miHistory = New-Object System.Windows.Forms.ToolStripMenuItem('AI 对话历史…')
    $miHistory.Add_Click({ try { Show-WdAiDock 'history' } catch { } })
    [void]$menu.Items.Add($miHistory)

    $miOtp = New-Object System.Windows.Forms.ToolStripMenuItem('验证码助手')
    $miOtp.Add_Click({
        try {
            if ($script:IslForm -and -not $script:IslForm.IsDisposed) { Set-WdIslandState 'otp' }
            else { Show-WdToast ('验证码助手在用：最新 ' + $(if (Get-WdOtpLatest) { Get-WdOtpLatest } else { '暂无' })) }
        } catch { }
    })
    [void]$menu.Items.Add($miOtp)

    $miNotify = New-Object System.Windows.Forms.ToolStripMenuItem('消息')
    $miNotify.Add_Click({
        try {
            if ($script:IslForm -and -not $script:IslForm.IsDisposed) { Set-WdIslandState 'notify' }
            else { Show-WdToast ('未读消息 ' + (Get-WdNotifyUnread) + ' 条') }
        } catch { }
    })
    [void]$menu.Items.Add($miNotify)

    $miOpt = New-Object System.Windows.Forms.ToolStripMenuItem(('一键优化' + (Get-WdTrayHotkeySuffix 'Optimize')))
    $miOpt.Add_Click({ try { Invoke-WdOptimizeAction } catch { } })
    [void]$menu.Items.Add($miOpt)

    $miFocus = New-Object System.Windows.Forms.ToolStripMenuItem(('开始专注' + (Get-WdTrayHotkeySuffix 'Focus')))
    $miFocus.Add_Click({ try { Toggle-WdFocus; Update-WdTrayMenu } catch { } })
    [void]$menu.Items.Add($miFocus)

    $miWidgets = New-Object System.Windows.Forms.ToolStripMenuItem('隐藏桌面小组件')
    $miWidgets.Add_Click({ try { [void](Toggle-WdWidgets); Update-WdTrayMenu } catch { } })
    [void]$menu.Items.Add($miWidgets)

    [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))

    $miSettings = New-Object System.Windows.Forms.ToolStripMenuItem('设置…')
    $miSettings.Add_Click({ try { Open-WdSettings } catch { } })
    [void]$menu.Items.Add($miSettings)

    $miUpdate = New-Object System.Windows.Forms.ToolStripMenuItem('检查更新')
    $miUpdate.Add_Click({ try { Invoke-WdUpdateAction } catch { } })
    [void]$menu.Items.Add($miUpdate)

    $miRestart = New-Object System.Windows.Forms.ToolStripMenuItem('重启 Windynamic')
    $miRestart.Add_Click({
        try { Restart-WdApp; Stop-WdApp } catch { }
    })
    [void]$menu.Items.Add($miRestart)

    $miSite = New-Object System.Windows.Forms.ToolStripMenuItem(('产品站 · v' + $script:WdVersion))
    $miSite.Add_Click({ try { Start-Process 'https://windynamic.pages.dev/' } catch { } })
    [void]$menu.Items.Add($miSite)

    $miAuto = New-Object System.Windows.Forms.ToolStripMenuItem('开机自启动')
    $miAuto.Add_Click({ try { $cur = Test-WdAutoStart; [void](Set-WdAutoStart (-not $cur)); Update-WdTrayMenu } catch { } })
    [void]$menu.Items.Add($miAuto)

    [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))

    $miIsland = New-Object System.Windows.Forms.ToolStripMenuItem('关闭灵动岛')
    $miIsland.Add_Click({
        try {
            if ($script:IslForm -and -not $script:IslForm.IsDisposed) { Stop-WdIsland } else { Start-WdIsland }
            Update-WdTrayMenu
        } catch { }
    })
    [void]$menu.Items.Add($miIsland)

    $miExit = New-Object System.Windows.Forms.ToolStripMenuItem('退出 Windynamic')
    $miExit.Add_Click({
        try { Stop-WdApp } catch { }
    })
    [void]$menu.Items.Add($miExit)

    $ni.ContextMenuStrip = $menu
    $ni.Add_DoubleClick({ try { Show-WdIslandPanel } catch { } })
    $ni.Add_MouseClick({
        param($s, $e)
        try { if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Show-WdIslandPanel } } catch { }
    })

    $script:WdTray = $ni
    $script:WdTrayMenu = $menu
    $script:WdTrayItems = @{ widgets = $miWidgets; autostart = $miAuto; island = $miIsland; panel = $miPanel; ai = $miAi; history = $miHistory; opt = $miOpt; focus = $miFocus; settings = $miSettings; update = $miUpdate; restart = $miRestart; site = $miSite }
    Update-WdTrayMenu
}

function Get-WdTrayHotkeySuffix {
    # 托盘菜单里的快捷键后缀，跟随当前绑定 / 回退结果
    param([string]$Key)
    if (Get-Command Get-WdHotkeyMenuSuffix -ErrorAction SilentlyContinue) {
        try { return [string](Get-WdHotkeyMenuSuffix $Key) } catch { }
    }
    return ''
}

function Update-WdTrayHotkeyLabels {
    # 热键注册 / 自定义后同步所有菜单项文案
    $items = $script:WdTrayItems
    if (-not $items -or $items.Count -eq 0) { return }
    try {
        if ($items.ContainsKey('panel')) { $items['panel'].Text = ('展开灵动岛面板' + (Get-WdTrayHotkeySuffix 'Panel')) }
        if ($items.ContainsKey('ai')) { $items['ai'].Text = ('AI 底部窗口' + (Get-WdTrayHotkeySuffix 'AiDock')) }
        if ($items.ContainsKey('opt')) { $items['opt'].Text = ('一键优化' + (Get-WdTrayHotkeySuffix 'Optimize')) }
        if ($items.ContainsKey('focus')) {
            $baseTxt = $(if ($script:WdFocus -and $script:WdFocus.Active) { '结束专注' } else { '开始专注' })
            $items['focus'].Text = ($baseTxt + (Get-WdTrayHotkeySuffix 'Focus'))
        }
    } catch { }
}

function Update-WdTrayDockLabel {
    Update-WdTrayHotkeyLabels
}

function Stop-WdApp {
    # 统一退出：移除托盘图标 -> 停服务 -> 停定时器 -> 释放单实例互斥体 -> 退消息循环
    try { Remove-WdTray } catch { }
    try { Stop-WdMediaWatcher } catch { }
    try { Unregister-WdHotkeys } catch { }
    try { Stop-WdAiDock } catch { }
    try { Stop-WdGlow -Immediate $true } catch { }
    try { Stop-WdIsland } catch { }
    try { Stop-WdWidgets } catch { }
    try { Stop-WdOtp } catch { }
    try { Stop-WdNotify } catch { }
    try { Stop-WdDevStatWatcher } catch { }
    # 停止仍在网络等待中的后台 PowerShell 实例，避免退出后残留子进程
    try { if ($script:AiJob -and $script:AiJob.ps) { $script:AiJob.ps.Stop(); $script:AiJob.ps.Dispose() } } catch { }
    $script:AiJob = $null
    try { if ($script:WdStartupPs) { $script:WdStartupPs.Stop(); $script:WdStartupPs.Dispose() } } catch { }
    $script:WdStartupPs = $null
    $script:WdStartupJob = $null
    # 停掉所有全局定时器：退出后不再空转（信号/更新轮询/冒烟）
    foreach ($t in @($script:WdSignalTimer, $script:WdStartupCheck, $script:WdStartupPoll, $script:WdSmokeTimer)) {
        try { if ($t) { $t.Stop(); $t.Dispose() } } catch { }
    }
    $script:WdSignalTimer = $null
    $script:WdStartupCheck = $null
    $script:WdStartupPoll = $null
    $script:WdSmokeTimer = $null
    # 释放单实例互斥体与唤醒事件：避免句柄泄漏，旧进程退出后新进程能立刻拿到互斥体
    try {
        foreach ($k in @($script:WdInstanceEvents.Keys)) {
            try { $script:WdInstanceEvents[$k].Dispose() } catch { }
        }
        $script:WdInstanceEvents = @{}
    } catch { }
    try { if ($script:WdMutex) { $script:WdMutex.ReleaseMutex() } } catch { }
    try { if ($script:WdMutex) { $script:WdMutex.Dispose() } } catch { }
    $script:WdMutex = $null
    try { [System.Windows.Forms.Application]::Exit() } catch { }
}
