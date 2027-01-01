#requires -Version 5.1
# Windynamic settings dialog (dot-sourced): 6 个页签（AI 助手 / 外观与行为 / 快捷键 / 验证码 / 系统优化 / 关于与更新）。

$script:WdSettingsOpen = $false
$script:WdHotkeyCaptureKey = ''

function Get-WdSettingsPalette {
    $th = $script:WdTheme
    if ($script:WdThemeIsLight) {
        # 浅色模式：设置窗口跟随浅色配色
        return @{
            Fg    = [System.Drawing.Color]::FromArgb(255, 22, 32, 51)
            Sub   = [System.Drawing.Color]::FromArgb(255, 96, 112, 140)
            Accent = $th.Accent
            Accent2 = $th.Accent2
            BoxBg = [System.Drawing.Color]::FromArgb(255, 255, 255, 255)
            PageBg = [System.Drawing.Color]::FromArgb(255, 243, 246, 252)
            BtnBg = [System.Drawing.Color]::FromArgb(255, 240, 244, 252)
            BtnHover = [System.Drawing.Color]::FromArgb(255, 221, 230, 246)
            Track = [System.Drawing.Color]::FromArgb(255, 213, 221, 236)
            Danger = $th.Danger
        }
    }
    return @{
        Fg    = [System.Drawing.Color]::FromArgb(255, 232, 238, 248)
        Sub   = [System.Drawing.Color]::FromArgb(255, 148, 163, 184)
        Accent = $th.Accent
        Accent2 = $th.Accent2
        BoxBg = [System.Drawing.Color]::FromArgb(255, 22, 30, 48)
        PageBg = [System.Drawing.Color]::FromArgb(255, 13, 18, 31)
        BtnBg = [System.Drawing.Color]::FromArgb(255, 30, 41, 66)
        BtnHover = [System.Drawing.Color]::FromArgb(255, 44, 60, 96)
        Track = [System.Drawing.Color]::FromArgb(255, 36, 46, 70)
        Danger = $th.Danger
    }
}

function Limit-WdDialogToScreen {
    # 小屏 / 高缩放适配：把对话框限制在屏幕工作区内，超出部分可滚动，避免底部按钮跑到屏幕外
    param($Form, [int]$WantW, [int]$WantH)
    try {
        $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $pad = [int](16 * $script:WdScale)
        $cw = [Math]::Min($WantW, [Math]::Max([int](420 * $script:WdScale), $wa.Width - $pad))
        $ch = [Math]::Min($WantH, [Math]::Max([int](300 * $script:WdScale), $wa.Height - $pad))
        $clamped = ($cw -lt $WantW -or $ch -lt $WantH)
        if ($clamped) {
            try { $Form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::Sizable } catch { }
            try { $Form.MaximizeBox = $true } catch { }
        }
        $Form.ClientSize = New-Object System.Drawing.Size($cw, $ch)
        if ($clamped) {
            $Form.AutoScroll = $true
            $Form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
        }
    } catch { }
}

function Show-WdStartupViewer {
    try {
        $k = $script:WdScale
        $pal = Get-WdSettingsPalette
        $fg = $pal.Fg; $sub = $pal.Sub
        $form = New-Object System.Windows.Forms.Form
        $form.Text = 'Windynamic · 启动项（只读）'
        $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
        $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
        $form.MaximizeBox = $false
        $form.MinimizeBox = $false
        $form.ShowInTaskbar = $false
        $form.BackColor = $pal.PageBg
        $form.ForeColor = $fg
        Limit-WdDialogToScreen $form ([int](700 * $k)) ([int](446 * $k))
        $form.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Point)
        [void](Enable-WdDoubleBuffered $form)
        $form.Add_HandleCreated({ try { Set-WdDarkTitleBar $form } catch { } })

        $lblTitle = New-Object System.Windows.Forms.Label
        $lblTitle.Text = '启动项（只读）'
        $lblTitle.SetBounds([int](18 * $k), [int](10 * $k), [int](320 * $k), [int](28 * $k))
        $lblTitle.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 13, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Point)
        $lblTitle.ForeColor = $fg
        $form.Controls.Add($lblTitle)

        $lv = New-Object System.Windows.Forms.ListView
        $lv.SetBounds([int](16 * $k), [int](52 * $k), [int](668 * $k), [int](316 * $k))
        $lv.View = [System.Windows.Forms.View]::Details
        $lv.FullRowSelect = $true
        $lv.GridLines = $false
        $lv.BackColor = $pal.BoxBg
        $lv.ForeColor = $fg
        $lv.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
        [void]$lv.Columns.Add('名称', [int](190 * $k))
        [void]$lv.Columns.Add('范围', [int](58 * $k))
        [void]$lv.Columns.Add('命令', [int](400 * $k))
        $items = Get-WdStartupItems
        foreach ($it in $items) {
            $li = New-Object System.Windows.Forms.ListViewItem([string]$it.Name)
            [void]$li.SubItems.Add([string]$it.Scope)
            [void]$li.SubItems.Add([string]$it.Command)
            [void]$lv.Items.Add($li)
        }
        $form.Controls.Add($lv)

        $lbl = New-Object System.Windows.Forms.Label
        $lbl.Text = ('共 {0} 项 · 只读列表；禁用请到 任务管理器 → 启动应用' -f @($items).Count)
        $lbl.SetBounds([int](16 * $k), [int](378 * $k), [int](420 * $k), [int](24 * $k))
        $lbl.ForeColor = $sub
        $form.Controls.Add($lbl)

        $mkFlat = {
            param([string]$Text, [single]$X, [single]$Y, [single]$W, [single]$H, [bool]$Primary)
            $b = New-Object System.Windows.Forms.Button
            $b.Text = $Text
            $b.SetBounds([int]($X * $k), [int]($Y * $k), [int]($W * $k), [int]($H * $k))
            $b.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
            $b.FlatAppearance.BorderSize = 0
            $b.BackColor = $(if ($Primary) { $pal.Accent } else { $pal.BtnBg })
            $b.ForeColor = $(if ($Primary) { $pal.PageBg } else { $fg })
            $b.FlatAppearance.MouseOverBackColor = $(if ($Primary) { $pal.Accent2 } else { $pal.BtnHover })
            $b.Cursor = [System.Windows.Forms.Cursors]::Hand
            $form.Controls.Add($b)
            return $b
        }
        $b1 = & $mkFlat '打开任务管理器' 446 372 130 32 $false
        $b1.Add_Click({ try { Start-Process 'taskmgr.exe' } catch { } })
        $b2 = & $mkFlat '关闭' 586 372 98 32 $true
        $b2.Add_Click({ $form.Close() })

        [void]$form.ShowDialog()
    } catch { Write-WdLog ("startup viewer: " + $_.Exception.Message) }
}

function Open-WdSettings {
    if ($script:WdSettingsOpen) { return }
    $script:WdSettingsOpen = $true
    try {
        $k = $script:WdScale
        $th = $script:WdTheme
        $cfg = $script:WdCfg
        $pal = Get-WdSettingsPalette
        $fg = $pal.Fg; $sub = $pal.Sub; $accent = $pal.Accent
        $boxBg = $pal.BoxBg; $pageBg = $pal.PageBg; $btnBg = $pal.BtnBg

        $form = New-Object System.Windows.Forms.Form
        $form.Text = 'Windynamic 设置'
        $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
        $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
        $form.MaximizeBox = $false
        $form.MinimizeBox = $false
        $form.ShowInTaskbar = $false
        $form.BackColor = $pageBg
        $form.ForeColor = $fg
        Limit-WdDialogToScreen $form ([int](640 * $k)) ([int](610 * $k))
        $form.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Point)
        $form.KeyPreview = $true
        [void](Enable-WdDoubleBuffered $form)
        $form.Add_HandleCreated({ try { Set-WdDarkTitleBar $form } catch { } })

        $fTitle = New-Object System.Drawing.Font('Microsoft YaHei UI', 15, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Point)
        $fSmall = New-Object System.Drawing.Font('Microsoft YaHei UI', 8.5, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Point)
        $fTab = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.5, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Point)
        $fTabSel = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.5, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Point)

        # ===== 头部 =====
        $lblTitle = New-Object System.Windows.Forms.Label
        $lblTitle.Text = 'Windynamic 设置'
        $lblTitle.SetBounds([int](20 * $k), [int](10 * $k), [int](320 * $k), [int](34 * $k))
        $lblTitle.Font = $fTitle
        $lblTitle.ForeColor = $fg
        $lblTitle.BackColor = [System.Drawing.Color]::Transparent
        $form.Controls.Add($lblTitle)

        $lblVer = New-Object System.Windows.Forms.Label
        $lblVer.Text = ('v' + $script:WdVersion)
        $lblVer.SetBounds([int](486 * $k), [int](18 * $k), [int](134 * $k), [int](22 * $k))
        $lblVer.Font = $fSmall
        $lblVer.ForeColor = $sub
        $lblVer.TextAlign = [System.Drawing.ContentAlignment]::MiddleRight
        $lblVer.BackColor = [System.Drawing.Color]::Transparent
        $form.Controls.Add($lblVer)

        $lblSub = New-Object System.Windows.Forms.Label
        $lblSub.Text = '灵动岛 · 桌面小组件 · AI 助手 · 系统优化 · 自动更新'
        $lblSub.SetBounds([int](22 * $k), [int](42 * $k), [int](480 * $k), [int](20 * $k))
        $lblSub.Font = $fSmall
        $lblSub.ForeColor = $sub
        $lblSub.BackColor = [System.Drawing.Color]::Transparent
        $form.Controls.Add($lblSub)

        $form.Add_Paint({
            param($s, $e)
            try {
                $g = $e.Graphics
                $w = $s.ClientSize.Width
                $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(90, $pal.BtnBg.R, $pal.BtnBg.G, $pal.BtnBg.B), 1)
                $g.DrawLine($pen, [int](16 * $k), [int](68 * $k), ($w - [int](16 * $k)), [int](68 * $k))
                $pen.Dispose()
                $glow = New-Object System.Drawing.Drawing2D.LinearGradientBrush((New-Object System.Drawing.Rectangle([int](20 * $k), [int](66 * $k), [int](120 * $k), [int](3 * $k))), $pal.Accent, $pal.Accent2, [System.Drawing.Drawing2D.LinearGradientMode]::Horizontal)
                $g.FillRectangle($glow, [int](20 * $k), [int](66 * $k), [int](120 * $k), [int](3 * $k))
                $glow.Dispose()
            } catch { }
        })

        # ===== 页签 =====
        $tabs = New-Object System.Windows.Forms.TabControl
        $tabs.SetBounds([int](16 * $k), [int](78 * $k), [int](608 * $k), [int](462 * $k))
        $tabs.DrawMode = [System.Windows.Forms.TabDrawMode]::OwnerDrawFixed
        $tabs.SizeMode = [System.Windows.Forms.TabSizeMode]::Fixed
        $tabs.ItemSize = New-Object System.Drawing.Size([int](86 * $k), [int](34 * $k))
        $tabs.Padding = New-Object System.Drawing.Point([int](14 * $k), [int](5 * $k))
        $tabs.BackColor = $pageBg
        $form.Controls.Add($tabs)
        $tabs.Add_DrawItem({
            param($s, $e)
            try {
                $g = $e.Graphics
                $rect = $e.Bounds
                $sel = ([int]$e.Index -eq [int]$tabs.SelectedIndex)
                $bgB = New-Object System.Drawing.SolidBrush($pageBg)
                $g.FillRectangle($bgB, $rect); $bgB.Dispose()
                $txt = [string]$tabs.TabPages[[int]$e.Index].Text
                $f = $(if ($sel) { $fTabSel } else { $fTab })
                $tc = $(if ($sel) { $accent } else { $sub })
                $tb = New-Object System.Drawing.SolidBrush($tc)
                $sf = New-Object System.Drawing.StringFormat
                $sf.Alignment = [System.Drawing.StringAlignment]::Center
                $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
                $g.DrawString($txt, $f, $tb, (New-Object System.Drawing.RectangleF($rect.X, $rect.Y, $rect.Width, $rect.Height)), $sf)
                $tb.Dispose(); $sf.Dispose()
                if ($sel) {
                    $ab = New-Object System.Drawing.SolidBrush($accent)
                    $g.FillRectangle($ab, ($rect.X + [int](18 * $k)), ($rect.Bottom - [int](3 * $k)), ($rect.Width - [int](36 * $k)), [int](2.5 * $k))
                    $ab.Dispose()
                }
            } catch { }
        })

        $mkPage = {
            param([string]$Title)
            $p = New-Object System.Windows.Forms.TabPage
            $p.Text = $Title
            $p.BackColor = $pageBg
            $p.ForeColor = $fg
            $tabs.Controls.Add($p)
            return $p
        }
        $mkLabel = {
            param($Parent, [string]$Text, [single]$X, [single]$Y, [single]$W, [single]$H, $Color, $Font, [string]$Align = 'MiddleLeft')
            $l = New-Object System.Windows.Forms.Label
            $l.Text = $Text
            $l.SetBounds([int]($X * $k), [int]($Y * $k), [int]($W * $k), [int]($H * $k))
            $l.ForeColor = $Color
            if ($Font) { $l.Font = $Font }
            $l.BackColor = [System.Drawing.Color]::Transparent
            $l.TextAlign = [System.Drawing.ContentAlignment]::$Align
            $Parent.Controls.Add($l)
            return $l
        }
        $mkBox = {
            param($Parent, [string]$Text, [single]$X, [single]$Y, [single]$W, [single]$H, [bool]$Multi = $false, [bool]$Pwd = $false)
            $t = New-Object System.Windows.Forms.TextBox
            $t.Text = $Text
            $t.SetBounds([int]($X * $k), [int]($Y * $k), [int]($W * $k), [int]($H * $k))
            $t.BackColor = $boxBg
            $t.ForeColor = $fg
            $t.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
            if ($Multi) { $t.Multiline = $true; $t.ScrollBars = 'Vertical'; $t.AcceptsReturn = $true; $t.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.5, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Point) }
            if ($Pwd) { $t.PasswordChar = '●' }
            $Parent.Controls.Add($t)
            return $t
        }
        $mkCheck = {
            param($Parent, [string]$Text, [single]$X, [single]$Y, [bool]$Checked)
            $c = New-Object System.Windows.Forms.CheckBox
            $c.Text = $Text
            $c.Checked = $Checked
            $c.AutoSize = $true
            $c.Location = New-Object System.Drawing.Point([int]($X * $k), [int]($Y * $k))
            $c.ForeColor = $fg
            $c.BackColor = [System.Drawing.Color]::Transparent
            $Parent.Controls.Add($c)
            return $c
        }
        $mkBtn = {
            param($Parent, [string]$Text, [single]$X, [single]$Y, [single]$W, [single]$H, [bool]$Primary = $false)
            $b = New-Object System.Windows.Forms.Button
            $b.Text = $Text
            $b.SetBounds([int]($X * $k), [int]($Y * $k), [int]($W * $k), [int]($H * $k))
            $b.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
            $b.FlatAppearance.BorderSize = 0
            $b.BackColor = $(if ($Primary) { $accent } else { $btnBg })
            $b.ForeColor = $(if ($Primary) { $pageBg } else { $fg })
            $b.FlatAppearance.MouseOverBackColor = $(if ($Primary) { $pal.Accent2 } else { $pal.BtnHover })
            $b.Cursor = [System.Windows.Forms.Cursors]::Hand
            $Parent.Controls.Add($b)
            return $b
        }
        $mkCombo = {
            param($Parent, [single]$X, [single]$Y, [single]$W, [string[]]$Items, [int]$Selected)
            $cb = New-Object System.Windows.Forms.ComboBox
            $cb.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
            $cb.SetBounds([int]($X * $k), [int]($Y * $k), [int]($W * $k), [int](28 * $k))
            $cb.BackColor = $boxBg
            $cb.ForeColor = $fg
            $cb.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
            foreach ($it in $Items) { [void]$cb.Items.Add($it) }
            if ($Selected -ge 0 -and $Selected -lt $Items.Count) { $cb.SelectedIndex = $Selected } else { $cb.SelectedIndex = 0 }
            $Parent.Controls.Add($cb)
            return $cb
        }
        $mkNum = {
            param($Parent, [single]$X, [single]$Y, [single]$W, [int]$Min, [int]$Max, [int]$Val)
            $n = New-Object System.Windows.Forms.NumericUpDown
            $n.SetBounds([int]($X * $k), [int]($Y * $k), [int]($W * $k), [int](26 * $k))
            $n.Minimum = $Min; $n.Maximum = $Max; $n.Value = $Val
            $n.BackColor = $boxBg; $n.ForeColor = $fg; $n.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
            $Parent.Controls.Add($n)
            return $n
        }

        # ===== 页签 1：AI 助手 =====
        $pAi = & $mkPage 'AI 助手'
        $chkAiEnabled = & $mkCheck $pAi '启用 AI 助手（灵动岛 AI、底部大窗口、AI 热键与屏幕流光特效）' 18 12 ([bool]$cfg.ai.enabled)
        $presets = Get-WdAiPresets
        $presetNames = @('自定义') + @($presets | ForEach-Object { $_.Name })
        $curPreset = 0
        for ($i = 0; $i -lt $presets.Count; $i++) {
            if ([string]$presets[$i].BaseUrl -eq [string]$cfg.ai.baseUrl) { $curPreset = $i + 1; break }
        }
        $null = & $mkLabel $pAi '服务预设' 18 48 108 26 $sub $null
        $cbPreset = & $mkCombo $pAi 130 46 424 $presetNames $curPreset
        $null = & $mkLabel $pAi 'API Base URL' 18 82 108 26 $sub $null
        $tbUrl = & $mkBox $pAi ([string]$cfg.ai.baseUrl) 130 80 424 28
        $null = & $mkLabel $pAi '模型' 18 116 108 26 $sub $null
        $tbModel = & $mkBox $pAi ([string]$cfg.ai.model) 130 114 424 28
        $null = & $mkLabel $pAi 'API Key' 18 150 108 26 $sub $null
        $tbKey = & $mkBox $pAi ([string]$cfg.ai.apiKey) 130 148 424 28 $false $true
        $null = & $mkLabel $pAi '系统提示词' 18 186 108 26 $sub $null
        $tbPrompt = & $mkBox $pAi ([string]$cfg.ai.systemPrompt) 130 180 424 62 $true $false
        $null = & $mkLabel $pAi '记忆轮数' 18 252 108 26 $sub $null
        $numTurns = & $mkNum $pAi 130 250 72 1 20 ([Math]::Max(1, [int]$cfg.ai.maxTurns))
        $null = & $mkLabel $pAi '连续对话最多携带的历史轮数（每轮 = 问 + 答）' 214 252 340 22 $sub $fSmall

        $chkHistory = & $mkCheck $pAi '保存 AI 对话历史（本机 config\ai-history.json，最多保留 40 条，可删除/清空）' 18 286 ([bool]$cfg.ai.historyEnabled)
        $chkAgent = & $mkCheck $pAi '允许 AI 调用工具操作电脑（鼠标 / 键盘 / 打开程序 / 打开网址 / 系统操作）' 18 314 ([bool]$cfg.ai.agent)
        $chkVision = & $mkCheck $pAi '允许 AI 看屏幕（需要模型支持图片输入，如 gpt-4o-mini / qwen-vl / glm-4v）' 18 342 ([bool]$cfg.ai.vision)
        $null = & $mkLabel $pAi "支持 DeepSeek / 通义千问 / Kimi / 智谱 / OpenAI 等 OpenAI 兼容接口。`nKey 与对话历史只保存在本机 config\ 目录，不会上传到除你填写的接口以外的任何地方；AI 的鼠标键盘操作仅在勾选工具权限后生效。" 18 366 566 46 $sub $fSmall

        $cbPreset.Add_SelectedIndexChanged({
            try {
                $idx = $cbPreset.SelectedIndex
                if ($idx -ge 1 -and $idx -le $presets.Count) {
                    $p = $presets[$idx - 1]
                    $tbUrl.Text = [string]$p.BaseUrl
                    $tbModel.Text = [string]$p.Model
                }
            } catch { }
        })

        # ===== 页签 2：外观与行为 =====
        $pUi = & $mkPage '外观与行为'
        $chkIsland = & $mkCheck $pUi '启用灵动岛（屏幕边缘悬浮胶囊；关闭后可用热键或托盘重新打开面板）' 18 12 ([bool]$cfg.island.enabled)
        $null = & $mkLabel $pUi '主题色' 18 48 108 26 $sub $null
        $themeItems = @('cyan', 'violet', 'amber', 'emerald')
        $themeIdx = [Array]::IndexOf($themeItems, [string]$cfg.theme)
        $cbTheme = & $mkCombo $pUi 130 46 160 $themeItems $(if ($themeIdx -lt 0) { 0 } else { $themeIdx })
        $null = & $mkLabel $pUi '显示模式' 320 48 70 26 $sub $null
        $modeItems = @('深色', '浅色', '自动（按时间切换）')
        $modeIdx = 0
        if ([string]$cfg.appearance.mode -eq 'light') { $modeIdx = 1 } elseif ([string]$cfg.appearance.mode -eq 'auto') { $modeIdx = 2 }
        $cbMode = & $mkCombo $pUi 392 46 154 $modeItems $modeIdx
        $null = & $mkLabel $pUi '灵动岛位置' 18 84 108 26 $sub $null
        $posIdx = $(if ([string]$cfg.island.position -eq 'bottom') { 1 } else { 0 })
        $cbPos = & $mkCombo $pUi 130 82 150 @('屏幕顶部', '屏幕底部') $posIdx
        $miniIdx = $(if ([string]$cfg.island.mode -eq 'mini') { 1 } else { 0 })
        $null = & $mkLabel $pUi '灵动岛模式' 310 84 82 26 $sub $null
        $cbIslMode = & $mkCombo $pUi 396 82 150 @('标准', '小灵动岛') $miniIdx
        $null = & $mkLabel $pUi '专注时长' 18 120 108 26 $sub $null
        $numFocus = & $mkNum $pUi 130 118 72 1 180 ([Math]::Max(1, [int]$cfg.focus.minutes))
        $null = & $mkLabel $pUi '分钟' 210 120 60 26 $sub $null

        $chkAuto = & $mkCheck $pUi '开机自启动（用 wscript 无窗口启动）' 18 156 ([bool](Test-WdAutoStart))
        $chkCycle = & $mkCheck $pUi '收起态每 4 秒在「CPU/内存」与「实时网速」之间轮播' 18 184 ([bool]$cfg.island.compactCycle)
        $chkSeconds = & $mkCheck $pUi '灵动岛时间显示到秒（HH:mm:ss）' 18 212 ([bool]$cfg.island.showSeconds)
        $chkFullscreen = & $mkCheck $pUi '游戏 / 全屏视频时自动收起到屏幕顶部小胶囊，并隐藏小组件与 AI 底部窗口' 18 240 ([bool]$cfg.island.autoHideFullscreen)
        $chkFade = & $mkCheck $pUi '灵动岛被其他窗口压住时自动变半透明（最多降到右侧设定的透明度）' 18 268 ([bool]$cfg.island.smartFade)
        $chkAlt = & $mkCheck $pUi '被压住时保持半透明：只有按住 Alt 单击灵动岛才恢复使用（否则不响应悬停和点击）' 18 296 ([bool]$cfg.island.altClickWhenCovered)
        $chkGlow = & $mkCheck $pUi 'AI 对话时屏幕四周显示流光特效（类 Apple Intelligence 氛围光）' 18 324 ([bool]$cfg.ai.glow)
        $null = & $mkLabel $pUi '小灵动岛：不显示时间、系统状态与设备图标，空闲时只保留小胶囊；播放媒体、来消息时自动展开。' 18 350 566 20 $sub $fSmall
        $null = & $mkLabel $pUi '显示模式「自动」= 8:00–19:00 浅色，其余时间深色；切换即刻生效，无需重启。' 18 372 566 20 $sub $fSmall
        $null = & $mkLabel $pUi '音乐播放时收起态自动变成音乐胶囊：点右侧图标切换播放/暂停，点胶囊其他区域展开面板。' 18 394 566 20 $sub $fSmall

        # ===== 页签 3：小组件 =====
        $pWdg = & $mkPage '小组件'
        $chkWidgets = & $mkCheck $pWdg '启用桌面小组件（固定在桌面层，可拖动，双击打开面板，右键调显示内容）' 18 12 ([bool]$cfg.widgets.enabled)
        $null = & $mkLabel $pWdg '桌面小组件显示内容（也可右键小组件快速调整，保存后立即生效）：' 18 44 540 22 $sub $fSmall
        $chkWdgClock = & $mkCheck $pWdg '时钟与日期' 18 74 ([bool]$cfg.widgets.showClock)
        $chkWdgCpu = & $mkCheck $pWdg 'CPU 占用' 18 102 ([bool]$cfg.widgets.showCpu)
        $chkWdgMem = & $mkCheck $pWdg '内存占用' 18 130 ([bool]$cfg.widgets.showMem)
        $chkWdgDisk = & $mkCheck $pWdg '磁盘占用（C 盘）' 18 158 ([bool]$cfg.widgets.showDisk)
        $chkWdgNet = & $mkCheck $pWdg '实时网速（上行 / 下行）' 18 186 ([bool]$cfg.widgets.showNet)
        $chkWdgBattery = & $mkCheck $pWdg '电池 / 充电状态' 18 214 ([bool]$cfg.widgets.showBattery)
        $null = & $mkLabel $pWdg "小组件固定在桌面层，可拖动；双击打开灵动岛面板。`n隐藏全部内容时只保留强调条与状态点；高度随显示内容自动变化。" 18 246 566 40 $sub $fSmall

        # ===== 页签 4：快捷键 =====
        $pKey = & $mkPage '快捷键'
        $chkHotkeys = & $mkCheck $pKey '启用全局热键（在任何程序前台时都响应）' 18 12 ([bool]$cfg.hotkeys.enabled)
        $null = & $mkLabel $pKey '点击下面的输入框，然后直接按下想要的组合键（至少包含 Ctrl / Alt / Shift / Win 之一）' 18 42 566 22 $sub $fSmall
        $null = & $mkLabel $pKey '录制中按 Esc 取消；按 Backspace / Delete 清除绑定；与其它动作冲突时自动交换。保存后立即生效。' 18 62 566 22 $sub $fSmall
        $hkItems = Get-WdHotkeyItems
        $hkValues = Get-WdHotkeyBindings
        $hkBoxes = @{}
        $hkNotes = @{}
        $script:WdHotkeyCaptureKey = ''
        $hkHint = & $mkLabel $pKey '' 140 318 444 22 $accent $fSmall
        $hkRefresh = {
            foreach ($it in $hkItems) {
                $key = [string]$it.Key
                $bx = $hkBoxes[$key]
                if (-not $bx) { continue }
                if ($script:WdHotkeyCaptureKey -eq $key) { continue }
                $v = [string]$hkValues[$key]
                $bx.Text = $(if ($v) { $v } else { '未设置' })
                $bx.ForeColor = $(if ($v) { $accent } else { $sub })
                $nt = $hkNotes[$key]
                if ($nt) {
                    if (-not $v) { $nt.Text = '未绑定'; $nt.ForeColor = $sub }
                    elseif ($v -eq [string]$it.Default) { $nt.Text = '默认'; $nt.ForeColor = $sub }
                    else { $nt.Text = '自定义'; $nt.ForeColor = $accent }
                }
            }
        }
        for ($i = 0; $i -lt $hkItems.Count; $i++) {
            $it = $hkItems[$i]
            $key = [string]$it.Key
            $y = 96 + $i * 44
            $null = & $mkLabel $pKey ([string]$it.Label) 18 $y 148 30 $fg $null
            $bx = New-Object System.Windows.Forms.TextBox
            $bx.SetBounds([int](172 * $k), [int](($y + 1) * $k), [int](250 * $k), [int](30 * $k))
            $bx.ReadOnly = $true
            $bx.TextAlign = [System.Windows.Forms.HorizontalAlignment]::Center
            $bx.BackColor = $boxBg
            $bx.ForeColor = $fg
            $bx.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
            $bx.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.5, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Point)
            $bx.Cursor = [System.Windows.Forms.Cursors]::Hand
            $bx.TabStop = $false
            $bx.Tag = $key
            $pKey.Controls.Add($bx)
            $hkBoxes[$key] = $bx
            $nt = & $mkLabel $pKey '' 430 $y 88 30 $sub $fSmall 'MiddleCenter'
            $hkNotes[$key] = $nt
            $btnClr = & $mkBtn $pKey '清除' 522 $y 54 28 $false
            $btnClr.Tag = $key
            $btnClr.Add_Click({
                param($s, $e)
                try {
                    $key2 = [string]$s.Tag
                    if ($script:WdHotkeyCaptureKey -eq $key2) { $script:WdHotkeyCaptureKey = '' }
                    $hkValues[$key2] = ''
                    $hkHint.Text = '已清除该动作的绑定（保存后生效）'
                    & $hkRefresh
                } catch { }
            })
            $bx.Add_Click({
                param($s, $e)
                try {
                    if ($script:WdHotkeyCaptureKey) { & $hkRefresh }
                    $key2 = [string]$s.Tag
                    $script:WdHotkeyCaptureKey = $key2
                    $s.Text = '请按下组合键…'
                    $s.ForeColor = $accent
                    $hkHint.Text = '正在录制：直接按下组合键（Esc 取消，Backspace / Delete 清除）'
                } catch { }
            })
        }
        $btnHkReset = & $mkBtn $pKey '恢复默认' 18 316 104 32 $false
        $btnHkReset.Add_Click({
            try {
                foreach ($it in $hkItems) { $hkValues[[string]$it.Key] = [string]$it.Default }
                $script:WdHotkeyCaptureKey = ''
                $hkHint.Text = '已恢复为默认快捷键（保存后生效）'
                & $hkRefresh
            } catch { }
        })
        $null = & $mkLabel $pKey "全局热键在任何程序前台时都会响应。`n若组合键已被系统或其它软件占用，保存后会提示注册失败并尽可能回退；AI 底部窗口被占用时会自动改用候选组合键。" 140 344 444 44 $sub $fSmall
        & $hkRefresh

        # ===== 页签 4：验证码 =====
        $pOtp = & $mkPage '验证码'
        $chkOtpEnabled = & $mkCheck $pOtp '启用验证码助手（灵动岛面板出现「验证码」按钮）' 18 16 ([bool]$cfg.otp.enabled)
        $chkOtpClip = & $mkCheck $pOtp '自动识别剪贴板里的验证码（复制含「验证码/code」的文本时捕获，10 分钟内同码去重）' 18 44 ([bool]$cfg.otp.clipboard)
        $chkOtpHttp = & $mkCheck $pOtp '开启本机推送监听（手机装短信转发类 App，把验证码文本推到下面的地址即可捕获）' 18 72 ([bool]$cfg.otp.httpEnabled)
        $null = & $mkLabel $pOtp '推送端口' 18 102 108 26 $sub $null
        $numOtpPort = & $mkNum $pOtp 130 100 90 1024 65535 ([Math]::Max(1024, [int]$cfg.otp.httpPort))
        $null = & $mkLabel $pOtp ('推送示例：http://127.0.0.1:' + $cfg.otp.httpPort + '/?code=123456  或 POST {"code":"123456"}（仅本机可访问）') 228 100 340 26 $sub $fSmall

        $null = & $mkLabel $pOtp '─── 邮箱验证码（IMAP 轮询，可选）───' 18 138 540 24 $accent $fSmall
        $chkOtpImap = & $mkCheck $pOtp '启用邮箱轮询（收件箱新邮件里的验证码会出现在列表里）' 18 162 ([bool]$cfg.otp.imapEnabled)
        $null = & $mkLabel $pOtp '服务器' 18 196 108 26 $sub $null
        $tbOtpHost = & $mkBox $pOtp ([string]$cfg.otp.imapHost) 130 194 200 28
        $null = & $mkLabel $pOtp '端口' 344 196 60 26 $sub $null
        $numOtpImapPort = & $mkNum $pOtp 404 194 90 1 65535 ([Math]::Max(1, [int]$cfg.otp.imapPort))
        $null = & $mkLabel $pOtp '邮箱账号' 18 232 108 26 $sub $null
        $tbOtpUser = & $mkBox $pOtp ([string]$cfg.otp.imapUser) 130 230 200 28
        $null = & $mkLabel $pOtp '授权码' 344 232 60 26 $sub $null
        $tbOtpPass = & $mkBox $pOtp ([string]$cfg.otp.imapPass) 404 230 130 28 $false $true
        $null = & $mkLabel $pOtp '轮询间隔（秒）' 18 268 108 26 $sub $null
        $numOtpInterval = & $mkNum $pOtp 130 266 90 20 3600 ([Math]::Max(20, [int]$cfg.otp.imapIntervalSec))
        $null = & $mkLabel $pOtp "常用：QQ 邮箱 imap.qq.com:993 ｜ 163 邮箱 imap.163.com:993 ｜ Outlook outlook.office365.com:993。`n授权码不是登录密码：QQ/163 在邮箱设置里开启 IMAP 并生成授权码。账号与授权码只保存在本机 config\settings.json。" 18 300 570 56 $sub $fSmall

        # ===== 页签 6：系统优化 =====
        $pOpt = & $mkPage '系统优化'
        $chkOptEnabled = & $mkCheck $pOpt '启用系统优化服务（立即优化、灵动岛「一键优化」按钮、优化热键与智能加速）' 18 12 ([bool]$cfg.optimize.enabled)
        $null = & $mkLabel $pOpt '一键优化包含以下清理项（全部为安全项，不改注册表、不删文档）：' 18 44 540 24 $sub $fSmall
        $chkTemp = & $mkCheck $pOpt '清理临时文件（%TEMP% 顶层文件，占用中的跳过）' 18 74 ([bool]$cfg.optimize.clearTemp)
        $chkBrowser = & $mkCheck $pOpt '清理浏览器缓存（Edge / Chrome / Brave 的 Cache，浏览器运行时跳过）' 18 102 ([bool]$cfg.optimize.browserCache)
        $chkThumb = & $mkCheck $pOpt '清理缩略图缓存（thumbcache_*.db，占用中的跳过）' 18 130 ([bool]$cfg.optimize.thumbCache)
        $chkRecycle = & $mkCheck $pOpt '清空回收站（默认关闭，勾选后一键优化会清空回收站）' 18 158 ([bool]$cfg.optimize.emptyRecycleBin)
        $chkMem = & $mkCheck $pOpt '释放内存（对各进程调用 EmptyWorkingSet，不杀进程）' 18 186 ([bool]$cfg.optimize.releaseMemory)
        $chkAutoMem = & $mkCheck $pOpt '智能加速：内存占用 ≥ 90% 时自动释放（每 20 分钟最多一次）' 18 214 ([bool]$cfg.optimize.autoMemory)

        $btnOptNow = & $mkBtn $pOpt '立即优化' 18 250 112 34 $true
        $btnStartup = & $mkBtn $pOpt '查看启动项…' 142 250 124 34 $false
        $lblOptResult = & $mkLabel $pOpt '' 18 294 530 52 $sub $fSmall
        $null = & $mkLabel $pOpt "内存释放原理：通知系统回收进程工作集（进程继续运行，需要时可重新换入）。首次运行或刚开机时释放量看起来会偏大，属正常现象。" 18 352 540 38 $sub $fSmall

        $btnOptNow.Add_Click({
            try {
                $lblOptResult.Text = '正在优化…'
                $lblOptResult.Refresh()
                $r = Invoke-WdOptimize
                $lines = @()
                $lines += ('临时文件 {0} 个（{1} MB）' -f $r.TempFiles, $r.TempMB)
                $lines += ('浏览器缓存 {0} 个（{1} MB）{2}' -f $r.BrowserFiles, $r.BrowserMB, $(if (@($r.BrowserSkipped).Count -gt 0) { ' · 跳过 ' + (@($r.BrowserSkipped) -join '/') } else { '' }))
                $lines += ('缩略图缓存 {0} 个（{1} MB）' -f $r.ThumbFiles, $r.ThumbMB)
                $lines += ('释放内存 {0} MB' -f [int]$r.MemMB)
                if ($r.Notes) { $lines += (@($r.Notes) -join '；') }
                $lblOptResult.Text = ($lines -join "`n")
            } catch { $lblOptResult.Text = ('优化失败：' + $_.Exception.Message) }
        })
        $btnStartup.Add_Click({ try { Show-WdStartupViewer } catch { } })

        # ===== 页签 7：关于与更新 =====
        $pAbout = & $mkPage '关于与更新'
        $fBig = New-Object System.Drawing.Font('Microsoft YaHei UI', 14, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Point)
        $null = & $mkLabel $pAbout ('Windynamic  ' + $script:WdVersion) 18 10 460 34 $fg $fBig
        $null = & $mkLabel $pAbout '灵动岛 · 桌面小组件 · 系统优化 · AI 助手 · 自动更新（PowerShell + WinForms，无第三方依赖）' 18 44 566 20 $sub $fSmall
        $chkUpdate = & $mkCheck $pAbout '启用自动更新（GitHub Releases；启动后静默检查一次）' 18 72 ([bool]$cfg.update.enabled)
        $btnCheck = & $mkBtn $pAbout '检查更新' 18 104 112 34 $false
        $lblUpd = & $mkLabel $pAbout '' 142 104 430 34 $sub $fSmall
        try {
            $info = Get-WdSystemInfo
            $sysLines = @()
            foreach ($kk in @($info.Keys)) { $sysLines += ([string]$kk + '：' + [string]$info[$kk]) }
            $null = & $mkLabel $pAbout ($sysLines -join "`n") 18 146 566 150 $sub $fSmall
        } catch { }
        $null = & $mkLabel $pAbout ('更新仓库：' + (Get-WdUpdateRepo) + "`n更新只覆盖程序文件，config/（你的设置、API Key 与 AI 历史）和 logs/ 永远保留；更新前自动备份旧文件到 %LOCALAPPDATA%\Windynamic\backup。`nARM64 设备会自动下载 Windynamic-arm64.zip（实验版，未做实机测试，详见产品站说明）。") 18 302 566 62 $sub $fSmall
        if (Test-WdArm64) {
            $null = & $mkLabel $pAbout '⚠ 当前运行的是 ARM64 实验构建：未在真实 ARM 设备上完成测试，使用后果需要自行承担。' 18 370 566 36 $pal.Danger $fSmall
        }

        $btnCheck.Add_Click({
            try {
                $lblUpd.Text = '正在检查更新…'
                $lblUpd.Refresh()
                $r = Invoke-WdCheckUpdate
                $lblUpd.Text = $r.Message
                if ($r.Status -eq 'available' -and $r.AssetUrl) {
                    $ans = [System.Windows.Forms.MessageBox]::Show(
                        ('发现新版本 {0}，现在下载并安装吗？' -f $r.Latest), 'Windynamic 更新',
                        [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question)
                    if ($ans -eq [System.Windows.Forms.DialogResult]::Yes) {
                        $lblUpd.Text = '正在下载更新…'
                        $lblUpd.Refresh()
                        $a = Invoke-WdApplyUpdate $r.AssetUrl
                        if ($a.ok) {
                            $lblUpd.Text = '更新完成，重启后生效'
                            Restart-WdApp
                            Stop-WdApp
                        } else { $lblUpd.Text = $a.message }
                    }
                }
            } catch { $lblUpd.Text = ('检查失败：' + $_.Exception.Message) }
        })

        # ===== 快捷键录制（KeyPreview，整窗生效） =====
        $form.Add_KeyDown({
            param($s, $e)
            try {
                $capKey = [string]$script:WdHotkeyCaptureKey
                if (-not $capKey) { return }
                $e.Handled = $true
                $e.SuppressKeyPress = $true
                $kc = [int]$e.KeyCode
                # 单独按下修饰键：继续等待真正的按键
                if ($kc -eq 16 -or $kc -eq 17 -or $kc -eq 18 -or $kc -eq 91 -or $kc -eq 92 -or ($kc -ge 160 -and $kc -le 165)) { return }
                $mods = [uint32]0
                if ($e.Control) { $mods = $mods -bor 0x0002 }
                if ($e.Alt) { $mods = $mods -bor 0x0001 }
                if ($e.Shift) { $mods = $mods -bor 0x0004 }
                try {
                    if (([int][WdNative]::GetAsyncKeyState(0x5B)) -band 0x8000) { $mods = $mods -bor 0x0008 }
                    if (([int][WdNative]::GetAsyncKeyState(0x5C)) -band 0x8000) { $mods = $mods -bor 0x0008 }
                } catch { }
                $keyName = Get-WdHotkeyNameFromKeyCode $kc
                # 不带修饰键的 Esc：取消录制
                if ($kc -eq 27 -and $mods -eq 0) {
                    $script:WdHotkeyCaptureKey = ''
                    $hkHint.Text = '已取消录制'
                    & $hkRefresh
                    return
                }
                # 不带修饰键的 Backspace / Delete：清除绑定
                if (($kc -eq 8 -or $kc -eq 46) -and $mods -eq 0) {
                    $hkValues[$capKey] = ''
                    $script:WdHotkeyCaptureKey = ''
                    $hkHint.Text = '已清除该动作的绑定（保存后生效）'
                    & $hkRefresh
                    return
                }
                if ($mods -eq 0) { $hkHint.Text = '至少需要一个修饰键：Ctrl / Alt / Shift / Win'; return }
                if (-not $keyName) { $hkHint.Text = '这个按键不支持作为全局热键，请换一个'; return }
                $label = Format-WdHotkeyLabel $mods $keyName
                $prev = [string]$hkValues[$capKey]
                $other = ''
                foreach ($k2 in @($hkValues.Keys)) {
                    if ([string]$k2 -ne $capKey -and [string]$hkValues[$k2] -eq $label) { $other = [string]$k2; break }
                }
                if ($other) {
                    $hkValues[$other] = $prev
                    $otherName = $other
                    foreach ($it in $hkItems) { if ([string]$it.Key -eq $other) { $otherName = [string]$it.Label } }
                    $hkHint.Text = ('“' + $label + '” 已被「' + $otherName + '」占用，已自动交换绑定')
                } else {
                    $hkHint.Text = ('已录制：' + $label + '（保存后生效）')
                }
                $hkValues[$capKey] = $label
                $script:WdHotkeyCaptureKey = ''
                & $hkRefresh
            } catch { }
        })

        # ===== 底部按钮 + 品牌 =====
        $btnSave = & $mkBtn $form '保存' 424 558 100 36 $true
        $btnCancel = & $mkBtn $form '取消' 534 558 88 36 $false
        try {
            $brand = New-WdBrandLockupBitmap ([single](32 * $k)) 0.92
            $pb = New-Object System.Windows.Forms.PictureBox
            $pb.BackColor = [System.Drawing.Color]::Transparent
            $pb.Image = $brand.Bitmap
            $pb.Size = New-Object System.Drawing.Size([int]$brand.W, [int]$brand.H)
            $pb.Location = New-Object System.Drawing.Point([int](20 * $k), [int]([Math]::Round(576 * $k - $brand.H / 2.0)))
            $pb.TabStop = $false
            $form.Controls.Add($pb)
            $pb.BringToFront()
        } catch { Write-WdLog ("brand lockup: " + $_.Exception.Message) }
        $applyAll = {
            $cfg.ai.enabled = [bool]$chkAiEnabled.Checked
            $cfg.ai.baseUrl = ([string]$tbUrl.Text).Trim()
            $cfg.ai.model = ([string]$tbModel.Text).Trim()
            $cfg.ai.apiKey = ([string]$tbKey.Text).Trim()
            $cfg.ai.systemPrompt = [string]$tbPrompt.Text
            $cfg.ai.maxTurns = [int]$numTurns.Value
            $cfg.ai.historyEnabled = [bool]$chkHistory.Checked
            $cfg.ai.agent = [bool]$chkAgent.Checked
            $cfg.ai.vision = [bool]$chkVision.Checked
            $cfg.theme = [string]$cbTheme.SelectedItem
            $cfg.island.position = $(if ($cbPos.SelectedIndex -eq 1) { 'bottom' } else { 'top' })
            $cfg.island.mode = $(if ($cbIslMode.SelectedIndex -eq 1) { 'mini' } else { 'normal' })
            $cfg.focus.minutes = [int]$numFocus.Value
            $cfg.island.enabled = [bool]$chkIsland.Checked
            $cfg.widgets.enabled = [bool]$chkWidgets.Checked
            $cfg.island.compactCycle = [bool]$chkCycle.Checked
            $cfg.island.showSeconds = [bool]$chkSeconds.Checked
            $cfg.island.autoHideFullscreen = [bool]$chkFullscreen.Checked
            $cfg.island.smartFade = [bool]$chkFade.Checked
            $cfg.island.altClickWhenCovered = [bool]$chkAlt.Checked
            $cfg.appearance.mode = @('dark', 'light', 'auto')[$cbMode.SelectedIndex]
            $cfg.widgets.showClock = [bool]$chkWdgClock.Checked
            $cfg.widgets.showCpu = [bool]$chkWdgCpu.Checked
            $cfg.widgets.showMem = [bool]$chkWdgMem.Checked
            $cfg.widgets.showDisk = [bool]$chkWdgDisk.Checked
            $cfg.widgets.showNet = [bool]$chkWdgNet.Checked
            $cfg.widgets.showBattery = [bool]$chkWdgBattery.Checked
            $cfg.hotkeys.enabled = [bool]$chkHotkeys.Checked
            $hkSave = @{}
            foreach ($it in $hkItems) {
                $v = ([string]$hkValues[[string]$it.Key]).Trim()
                if ($v) {
                    $sp = ConvertTo-WdHotkeySpec $v
                    if ($sp.Ok) { $v = [string]$sp.Label } else { $v = [string]$it.Default }
                }
                $hkSave[[string]$it.Key] = $v
            }
            $cfg.hotkeys.bindings = $hkSave
            $cfg.ai.glow = [bool]$chkGlow.Checked
            $cfg.update.enabled = [bool]$chkUpdate.Checked
            $cfg.optimize.enabled = [bool]$chkOptEnabled.Checked
            $cfg.optimize.clearTemp = [bool]$chkTemp.Checked
            $cfg.optimize.browserCache = [bool]$chkBrowser.Checked
            $cfg.optimize.thumbCache = [bool]$chkThumb.Checked
            $cfg.optimize.emptyRecycleBin = [bool]$chkRecycle.Checked
            $cfg.optimize.releaseMemory = [bool]$chkMem.Checked
            $cfg.optimize.autoMemory = [bool]$chkAutoMem.Checked
            $cfg.otp.enabled = [bool]$chkOtpEnabled.Checked
            $cfg.otp.clipboard = [bool]$chkOtpClip.Checked
            $cfg.otp.httpEnabled = [bool]$chkOtpHttp.Checked
            $cfg.otp.httpPort = [int]$numOtpPort.Value
            $cfg.otp.imapEnabled = [bool]$chkOtpImap.Checked
            $cfg.otp.imapHost = ([string]$tbOtpHost.Text).Trim()
            $cfg.otp.imapPort = [int]$numOtpImapPort.Value
            $cfg.otp.imapUser = ([string]$tbOtpUser.Text).Trim()
            $cfg.otp.imapPass = [string]$tbOtpPass.Text
            $cfg.otp.imapIntervalSec = [int]$numOtpInterval.Value
            try { Save-WdConfig $cfg } catch { Write-WdLog ("config save: " + $_.Exception.Message) }
            try {
                if ([bool]$cfg.otp.enabled) { Restart-WdOtpWatchers }
                else { Stop-WdOtp }
            } catch { Write-WdLog ("otp restart: " + $_.Exception.Message) }
            try {
                if ([bool]$cfg.notify.enabled) { Restart-WdNotifyWatchers }
                else { Stop-WdNotify }
            } catch { Write-WdLog ("notify restart: " + $_.Exception.Message) }

            Update-WdThemeMode
            [void](Set-WdAutoStart ([bool]$chkAuto.Checked))
            try {
                if (-not [bool]$cfg.ai.enabled -or -not [bool]$cfg.ai.glow) { Stop-WdGlow -Immediate $true }
                else { Update-WdAiGlowMode }
            } catch { }
            try {
                # AI 服务关闭：收起 AI 面板与底部 AI 窗口
                if (-not [bool]$cfg.ai.enabled) {
                    if ($script:IslState -eq 'ai') { Set-WdIslandState (Get-WdIdleState) }
                    if (Get-Command Hide-WdAiDock -ErrorAction SilentlyContinue) { Hide-WdAiDock }
                }
            } catch { }

            if ($cfg.island.enabled) {
                if (-not $script:IslForm -or $script:IslForm.IsDisposed) { Start-WdIsland }
                else {
                    $script:IslForm.BackColor = $script:WdTheme.BgBottom
                    $script:IslDimDirty = $false
                    $script:IslLastGeoKey = ''
                    Update-WdIslandTarget
                    Apply-WdIslandGeometry
                    Update-WdIslandFrame
                }
                if ($script:IslAiBox) { $script:IslAiBox.BackColor = $script:WdTheme.Card; $script:IslAiBox.ForeColor = $script:WdTheme.Text }
                if ($script:IslAiHost -and -not $script:IslAiHost.IsDisposed) { $script:IslAiHost.BackColor = $script:WdTheme.Card }
            } else { Stop-WdIsland }

            if ($cfg.widgets.enabled) {
                if (-not (Test-WdWidgetsVisible)) { Start-WdWidgets }
                else {
                    $wb = Get-WdWidgetsBounds
                    $script:WdgForm.SetBounds($wb.X, $wb.Y, $wb.W, $wb.H)
                    try { [WdNative]::SetRoundRegion($script:WdgForm.Handle, $wb.W, $wb.H, [int][Math]::Round(24 * $script:WdScale)) } catch { }
                    $script:WdgForm.BackColor = $script:WdTheme.BgBottom
                    $script:WdgForm.Invalidate()
                }
            } else { Stop-WdWidgets }

            if ($script:DockForm -and -not $script:DockForm.IsDisposed) {
                $script:DockForm.BackColor = $script:WdTheme.BgBottom
                if ($script:DockInput) { $script:DockInput.BackColor = $script:WdTheme.Card; $script:DockInput.ForeColor = $script:WdTheme.Text }
                $script:DockForm.Invalidate()
            }
            try {
                Register-WdHotkeys
                if ([bool]$cfg.hotkeys.enabled) {
                    $bad = @()
                    foreach ($it in $hkItems) {
                        $v = [string]$hkSave[[string]$it.Key]
                        if (-not $v) { continue }
                        $st = $script:WdHotkeyStatus[[string]$it.Key]
                        if ($st -and -not [bool]$st.Ok) { $bad += ([string]$it.Label + ' (' + $v + ')') }
                    }
                    if (@($bad).Count -gt 0) {
                        [void][System.Windows.Forms.MessageBox]::Show(
                            ("以下快捷键注册失败（可能被系统或其他程序占用），请重新录制：`n" + (@($bad) -join "`n")), 'Windynamic 快捷键',
                            [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning)
                    } elseif ($script:WdHotkeyDockFallback) {
                        [void][System.Windows.Forms.MessageBox]::Show(
                            ('AI 底部窗口的组合键被占用，已自动回退为 ' + [string]$script:WdHotkeyDockLabel + '。'), 'Windynamic 快捷键',
                            [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information)
                    }
                }
            } catch { }
            Update-WdTrayMenu
        }

        # 保存：立即应用配置，窗口保持打开，直到用户手动关闭
        $doSave = {
            & $applyAll
            try {
                $btnSave.Text = '已保存'
                if ($script:WdSettingsSaveTimer) { try { $script:WdSettingsSaveTimer.Stop(); $script:WdSettingsSaveTimer.Dispose() } catch { } }
                $script:WdSettingsSaveTimer = New-Object System.Windows.Forms.Timer
                $script:WdSettingsSaveTimer.Interval = 1600
                $script:WdSettingsSaveTimer.Add_Tick({
                    try { $btnSave.Text = '保存' } catch { }
                    try { $script:WdSettingsSaveTimer.Stop(); $script:WdSettingsSaveTimer.Dispose() } catch { }
                    $script:WdSettingsSaveTimer = $null
                })
                $script:WdSettingsSaveTimer.Start()
            } catch { }
        }
        $btnSave.Add_Click({ & $doSave })
        $btnCancel.Add_Click({ $form.Close() })

        $form.Add_KeyDown({
            param($s, $e)
            if ($e.Handled -or $script:WdHotkeyCaptureKey) { return }
            if ($e.KeyCode -eq [System.Windows.Forms.Keys]::Escape) { $s.Close(); return }
            if ($e.Control -and $e.KeyCode -eq [System.Windows.Forms.Keys]::S) { & $doSave }
        })
        $form.Add_FormClosed({
            try { if ($script:WdSettingsSaveTimer) { $script:WdSettingsSaveTimer.Stop(); $script:WdSettingsSaveTimer.Dispose() } } catch { }
            $script:WdSettingsSaveTimer = $null
        })

        [void]$form.ShowDialog()
    } catch {
        Write-WdLog ("settings: " + $_.Exception.Message)
    } finally {
        $script:WdHotkeyCaptureKey = ''
        $script:WdSettingsOpen = $false
    }
}
