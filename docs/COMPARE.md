# Windynamic 同款软件对比（2026-12-31）

调研对象（Windows 端的"灵动岛 / 桌面小组件 / 系统优化 / AI 助手"代表产品）：
岛仔 Daozai、Smart Notch、NotchPixel、Aronea、ClassIsland（灵动岛类）；Rainmeter、TrafficMonitor（桌面小组件/监控类）；Microsoft PC Manager 微软电脑管家（系统优化类）。

## 一、能力对比

| 能力 | 岛仔 | Smart Notch | NotchPixel | Aronea | TrafficMonitor | 微软电脑管家 | **Windynamic 本轮后** |
|---|---|---|---|---|---|---|---|
| 顶部胶囊形态 + 展开面板 | ✓ | ✓ | ✓ | ✓ | – | – | ✓ 收起/面板/音乐/专注/提示/AI 六态 |
| 性能监控 CPU/内存/磁盘 | ✓ | ✓ | ✓ | ✓ | ✓ | – | ✓（收起态 + 面板 + 小组件） |
| 实时网速 | ✓ | ✓ | ✓ | ✓ | ✓ 主打 | – | ✓ 新增：收起态轮播 + 面板 + 小组件 |
| 电池电量 | ✓ | ✓ | ✓ | ✓ | ✓ | – | ✓ 新增：面板日期行 + 小组件 |
| 媒体播放控制（播放/暂停/切歌） | ✓ | ✓ | ✓ | ✓ | – | – | ✓ 新增：音乐胶囊 + 面板音乐条（SMTC） |
| 歌词 / 专辑封面 | ✓ | ✓ | ✓ | Pro | – | – | ✗ 未做 |
| 专注计时（番茄钟） | ✓ | ✓ | ✓ | ✓ | – | – | ✓ 新增：胶囊倒计时 + 完成提醒 |
| 全屏应用自动避让 | ✓ | – | ✓ 游戏栏 | ✓ | – | – | ✓ 新增：全屏时自动隐藏 |
| AI 助手对话 | ✓ 额度面板 | – 代理状态 | ✓ 代理状态 | – | – | – | ✓ 多轮上下文 + 5 家预设 + 全局热键 |
| 剪贴板历史 / 文件置物架 / 便签 | ✓ | Pro | ✓ | Pro | – | – | ✗ 未做 |
| 消息通知（微信/QQ/邮件） | ✓ | ✓ 系统通知 | ✓ | Pro | – | ✓ 弹窗管理 | ✗ 未做 |
| 天气 / 日历 / 待办 | ✓ | – | ✓ | Pro | ✓ 皮肤 | ✓ 工具栏 | ✗ 未做（有日期与运行时长） |
| 浏览器缓存 / 缩略图清理 | – | – | – | – | – | ✓ | ✓ 新增（Edge/Chrome/Brave Cache、thumbcache） |
| 启动项管理 | – | – | – | – | – | ✓ 可禁用 | ✓ 只读查看 + 跳转任务管理器 |
| 内存自动释放（智能加速） | – | – | – | ✓ 一键 | – | ✓ | ✓ 可选：内存≥90% 自动（默认关） |
| 开机自启 / 托盘常驻 | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 全局热键 | 部分 | 部分 | Pro | – | ✓ | – | ✓ 新增：4 组 Ctrl+Alt 热键 |
| 自动更新 | ✓ | 商店 | ✓ | ✓ | ✓ | ✓ | ✓ GitHub Releases（保留 config/logs） |
| 主题 / 位置自定义 | ✓ 5 皮肤 | ✓ 3 形态 | ✓ | ✓ 6 主题 | ✓ 皮肤 | – | 部分：4 主题色 + 顶部/底部 |
| 低占用 | Rust | 原生 | 原生 | 原生 | 极低 | 原生 | ✓ 改进：静默时 500ms 心跳、动画才 33ms、快照共享缓存 |
| 价格 | 开源免费 | 免费+内购 | 买断 | 免费+内购 | 开源免费 | 免费 | 免费，无外部依赖 |

## 二、本轮实际改动（按价值排序）

1. **媒体控制（SMTC）**：新增 `modules/wd-media.ps1`，后台 runspace 轮询 Windows 媒体会话；播放时收起态变音乐胶囊（歌名 - 歌手 + 播放/暂停），面板加音乐条（上一首/播放暂停/下一首），面板高度随媒体状态动画伸缩。这是同类产品最核心的"灵动岛"体验，此前完全缺失。
2. **网速 + 电池**：快照新增 `NetUp/NetDown`（全非回环网卡 IPv4+IPv6 字节差/时间差）与 `BatteryPct/BatteryCharging`；收起态每 4 秒轮播 CPU/内存 ↔ 网速；面板新增网速行、日期行带电池；小组件底部加网速 + 电池；小组件加宽到 290×200。
3. **专注计时**：胶囊倒计时状态 + 结束提醒 + 面板按钮切换 + 托盘/热键入口，设置可调 1–180 分钟。
4. **全屏自动避让**：`IsFullscreenWindow` 检测前台窗口是否覆盖所在显示器，收起/专注态时自动隐藏，退出全屏恢复。
5. **AI 助手升级**：多轮上下文（`ai.maxTurns`，默认 6 轮）；复制回答、新对话清空；5 家服务预设一键填 Base URL/模型；全局热键直达；面板/快捷提示动态宽度不再截断长文本。
6. **系统优化扩展**：浏览器缓存（Edge/Chrome/Brave 的 Cache 目录，运行中自动跳过并如实告知）、缩略图缓存、智能加速（可选）、启动项只读查看器；toast 汇总逐项结果。
7. **全局热键**：`Ctrl+Alt+I/Space/O/F`（面板/AI/优化/专注），占用冲突自动跳过并写日志。
8. **性能与体验**：
   - 灵动岛计时器自适应：动画 33ms、展开态 100ms、收起态 500ms（原固定 40ms 空转）。
   - 系统快照 600ms 共享缓存：灵动岛与小组件不再各采一次。
   - 小组件加 `WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW`（不抢焦点、不进 Alt+Tab），灵动岛加 `WS_EX_TOOLWINDOW`；小组件双击展开面板。
   - 灵动岛圆角 Region 修正（面板不再被半圆裁切），支持顶部/底部停靠。
   - 设置窗口改 4 页签（AI / 外观与行为 / 系统优化 / 关于与更新），新增立即优化、启动项查看、系统信息。

## 三、验证

- 语法检查：全部 14 个 .ps1 无错误。
- 自测：`-SelfTest` 57/57 通过（新增网速格式化、预设、媒体状态标签、快照缓存、智能加速门槛、目录清理等 30 项）。
- 离屏渲染：9 张 PNG 目检通过（收起态 CPU/网速、音乐胶囊、专注胶囊、面板、面板带音乐条、AI、toast、小组件）。
- 冒烟：`-SmokeTest` 真实窗体走完 panel → ai → toast → 专注 → 收起，退出码 0，日志无异常。
- 设置窗口：自动打开 → 点击保存 → 关闭，配置写回正常、无异常日志；启动项查看器正常打开关闭。
- 媒体后台轮询：`Available=True`、`CheckedAt` 按时更新、无媒体会话时状态为空不报错。
- **未实测**：本机无正在播放的媒体会话，播放控制（暂停/切歌/实际显示歌名）需真实播放器验证；热键 `Ctrl+Alt+F` 本机被其它程序占用，注册失败已按设计跳过（其余 3 组成功）。

## 四、2026-12-31 追加（版本 2026.1231.1350）

- **托盘图标**：新增高对比度亮色胶囊图标 `assets/windynamic-tray.ico`（16~256 共 9 档，深浅任务栏都清晰），`Get-WdAppIcon` 依次回退主图标 / 系统默认图标；日志记 `tray icon created`。
- **AI 屏幕流光（类 Apple Intelligence）**：`wd-glow.ps1` 的 `WdGlowFx` 全屏分层弹窗（`WS_POPUP | WS_EX_LAYERED|TRANSPARENT|TOOLWINDOW|NOACTIVATE|TOPMOST`，`WM_NCHITTEST→HTTRANSPARENT` 鼠标穿透），`CreateDIBSection + UpdateLayeredWindow` 每帧只算屏幕边缘带（厚度 `max(84, min(210, 短边*0.10))`），256 色循环调色带 + 呼吸亮度；待机 80ms / 思考中 50ms，进入 AI 淡入、离开淡出；设置里可关（`ai.glow`）。
- **品牌标识**：`wd-brand.ps1`（`Draw-WdBrandLockup` / `New-WdBrandLockupBitmap`）在 AI 面板底部居中、设置窗口左下角绘制「幻鹰重构 × 锋刃奇点」；资源由 `tools/make_brand_assets.py` 从源图生成（237×128 / 149×160）。
- **小组件固定在桌面层**：`PinToBottom`（`SetWindowPos(HWND_BOTTOM)`，每 2 秒重申），普通窗口盖在它上面；拖动改原生 `DragMove`，双击由 `MouseDown` 时间+位移自行判定。
- **消除闪烁**：修复 `DoubleBuffered` 在脚本环境被静默拒绝的问题（反射设置）；灵动岛改「内存位图自绘 + 一次贴屏」；加内容签名脏检查；高 DPI 下字体改像素单位。连续帧截图验证：修复前 2 秒内多次抓到纯背景/半帧，修复后 48 帧连续抓拍 0 闪帧。
- **验证**：语法全过；自测 62/62；离屏渲染 11 张通过；SmokeTest 退出码 0；真实桌面（2560×1440 @150%）自动点开面板 / AI 面板 / 输入回车，截图完整（含底部品牌 logo 与流光）。

## 五、2026-12-31 再迭代（版本 2026.1231.1345）

新增/改动（对应 10 项需求）：

1. **AI 对话历史**：`modules/wd-history.ps1` + `config/ai-history.json`；会话列表（标题 / 时间 / 轮数），点击载入、单条删除、清空全部；请求失败自动回滚本轮，不留孤立提问；最多 `ai.historyMax`（默认 40）条会话、单会话 80 条消息。
2. **单实例 / 单托盘图标**：`Windynamic_SingleInstance_v2` 互斥体；第二实例按 `-AiDock` 向 `Windynamic_Cmd_Panel` / `Windynamic_Cmd_AiDock` 发信号后直接退出（不建托盘图标）；`New-WdTray` 已存在则复用；`Remove-WdTray` + `Stop-WdApp` 统一退出并清理托盘；更新重启改用 `-WaitForPid` 等旧进程退出。
3. **Win+Shift+W 底部 AI 窗口**：`modules/wd-aidock.ps1`，底部居中 720×392 圆角悬浮窗（顶部强调线、状态胶囊、历史/新对话/复制/收起、欢迎建议胶囊、对话气泡与滚动条、输入槽与发送按钮、底部品牌）；Enter 发送 / Shift+Enter 换行 / Esc 收起 / 失焦自动收起；热键 `1025`（Win+Shift+W），被占用时自动回退 `Ctrl+Alt+W → Win+Shift+K → Alt+Shift+W` 并提示。
4. **游戏模式**：`IsFullscreenForeground` 每 500ms 检测前台全屏窗口；进入时灵动岛切到顶部 136×26 小胶囊（时间 + 游戏）、隐藏小组件与底部 AI 窗口，退出恢复；不再像上一版那样完全隐藏灵动岛。
5. **智能半透明**：`IsCoveredByOtherApp` 采样检测收起/专注胶囊是否被其他顶层窗口遮挡，遮挡且鼠标不在上面 → `SetLayeredWindowAttributes` 降到 `island.fadeAlpha`（默认 150），鼠标移上立即恢复 255。
6. **全窗口 UI 重做**：`wd-core` 新增 `Draw-WdCard` / `Draw-WdGradBar` / `Draw-WdPillButton`（主次态）/ `Draw-WdIconButton`（激活态）/ `New-WdUiFont` / `Get-WdTextWidth` / `Get-WdWrappedTextHeight` / `Set-WdFormCueBanner` / `Set-WdDarkTitleBar`；灵动岛面板/AI 面板/收起/专注/提示/游戏胶囊全部重画；底部 AI 窗口、小组件、设置窗口（自绘头部 + 页签 + 按钮）、启动项查看器同步换新。
7. **AI 能力（工具调用 + 视觉）**：`wd-ai.ps1` 重写为共享会话状态；新增 `Get-WdAiToolSpec` / `Get-WdAiTools` / `Invoke-WdAiTool` / `Update-WdAiWork`；工具 11 个：open_app / open_url / mouse_move / mouse_click / mouse_drag / type_text / press_keys / scroll / get_system_status / windynamic_action / see_screen（视觉，截屏缩放 ≤1280 宽 JPEG 以 data URL 注入下一轮，模型拒绝图片时自动纯文本重试一次）；最多 `ai.maxToolRounds` 轮，工具执行有延迟节流（`ai.toolDelayMs`），执行前写日志。
8. **ARM64 构建**：`Get-WdArch` / `Test-WdArm64`；日志、设置关于页红色警告；`version.json` 加 `armAsset`，ARM 设备检查更新自动选 ARM 包；额外产出 `Windynamic-arm64.zip`（含 `ARM64-NOTICE.txt`）；**未在真实 ARM64 设备上实测，使用后果自担**。
9. **配置新增**：`island.smartFade`、`island.fadeAlpha`、`ai.historyEnabled`、`ai.historyMax`、`ai.agent`、`ai.vision`、`ai.maxToolRounds`、`ai.toolDelayMs`。

验证：lint 全部通过；`-SelfTest` 97/97；离屏渲染 16 张（新增 AI 欢迎态、游戏小胶囊、底部窗口 chat/welcome/history）目检通过；`-SmokeTest` 退出码 0（含底部窗口 chat/history 显示与隐藏）；本机 `Win+Shift+W` 被占用，日志显示回退 `Win+Shift+K` 注册成功。

## 六、2026-12-31 第三轮：快捷键设置 + 10 轮自检优化（版本 2026.1231.1450）

新增能力：
- **快捷键自定义**：`wd-hotkeys.ps1` 重写为「绑定表」模型（`hotkeys.bindings`），`Get-WdHotkeyItems` / `ConvertTo-WdHotkeySpec` / `Get-WdHotkeyKeyTable` / `Get-WdHotkeyNameFromKeyCode` / `Format-WdHotkeyLabel` / `Get-WdHotkeyBindings` / `Get-WdHotkeyMap` / `Get-WdHotkeyMenuSuffix` / `Get-WdHotkeySummaryText`；设置窗口新增第 3 个页签「快捷键」（5 行录制框 + 清除 + 恢复默认 + 状态提示），`KeyPreview` + 原生 `GetAsyncKeyState` 识别 Win 修饰键，捕获冲突自动交换绑定，保存后 `Register-WdHotkeys` 立即生效，注册失败弹窗列出并提示；AI 底部窗口被占用仍自动回退候选键，其余动作自定义键失败时回退默认键；托盘菜单文案（面板 / AI 底部窗口 / 一键优化 / 专注）全部随绑定与回退结果同步。
- 自测新增 9 项（热键解析/规范化/拒绝非法、按键名映射、绑定读取与禁用、菜单后缀），合计 **116 项**。

10 轮扫描 / 对比优化（逐条对应代码）：
1. **小屏 / 高缩放对话框适配**（对比 Quicker / uTools 等设置页可缩放）：`Limit-WdDialogToScreen` 按主屏工作区裁剪 640×610 与 700×446 对话框，超出时改 Sizable + MaximizeBox + AutoScroll；设置支持 Ctrl+S 保存。
2. **日志轮转**（对比 TrafficMonitor / Rainmeter 日志策略）：`Write-WdLog` 超 1 MB 归档 `.old`，保留 1 份。
3. **历史损坏自愈**（对比 uTools 等本地数据容错）：`Get-WdAiSessions` 解析失败自动备份为 `.broken-时间戳.json` 并空历史继续；自测覆盖。
4. **AI 错误提示**（对比 通义千问 / Cherry Studio）：HTTP 状态与常见异常翻译为中文操作建议。
5. **全屏避让解耦**：抽出 `Update-WdFullscreenMode`，灵动岛关闭时主循环也调用（`Windynamic.ps1` 300ms 信号定时器），小组件与底部窗口在游戏 / 全屏视频时照样避让。
6. **置顶守护**：`WdNative.IsTopMost` + 每 1.6s 检查，失去置顶自动 `BringTopMost` 并写日志。
7. **小组件位置自适应**：`Update-WdWidgets` 2s 周期校验 `Get-WdWidgetsBounds`，被拖出屏幕或分辨率变化后自动拉回。
8. **AI 工具边界**：`Test-WdAiKeyBlocked` 拦截 Win+L / Win+U / Ctrl+Alt+Del；`mouse_drag` 增加虚拟桌面范围校验；自测覆盖。
9. **托盘菜单完善**：新增「重启 Windynamic」「产品站 · v版本号」；热键文案同步。
10. **发布**：版本 `2026.1231.1450`，README / 产品站 / Release / 产品清单同步，重新打包 x64 与 ARM64 实验包。

验证：lint 通过；`-SelfTest` 116/116；离屏渲染 16 张通过；`-SmokeTest` 退出码 0（设置快捷键录制由探针脚本在真实窗口中验证：录制 Ctrl+Shift+1、冲突交换、Esc 取消、Backspace 清除、无修饰键拒绝、保存写盘后还原配置）。


## 六、2026-12-31 第四轮（版本 2026.1231.1945）：验证码助手

新增「随时收取验证码」能力，三通道捕获、一个列表展示：

1. **剪贴板自动识别**：复制到含「验证码 / 校验码 / 动态码 / 口令 / code / OTP」的文本时自动提取 4–8 位数字码或 5–8 位大写字母数字混合码（1.2s 轮询节流，10 分钟内同码去重，过期项自动清理）；纯数字复制不误报。
2. **手机短信推送**：本机 TcpListener 监听 `127.0.0.1:27131`（端口可配，仅本机可访问，无需管理员权限）。手机装「短信转发」类 App（如 SmsForwarder）配置 webhook：`GET http://127.0.0.1:27131/?code=123456`、`POST {"code":"123456"}` 或直接 POST 整条短信原文都能收；响应 `{"ok":true}`。
3. **邮箱 IMAP 轮询**：设置 → 验证码 填 IMAP 服务器 / 账号 / 授权码（QQ `imap.qq.com:993`、163 `imap.163.com:993`、Outlook `outlook.office365.com:993`），独立 runspace 轮询（默认 60s）搜索近两天未读邮件，MIME encoded-word 与 base64 正文尽力解码后提取验证码，读完自动标已读；连接 / 登录失败不阻塞，错误记入日志。

界面：灵动岛面板新增「验证码」胶囊按钮（面板 7 个按钮），独立「验证码助手」面板显示列表（来源 / 时间 / 验证码 / 点击复制 / 清空 / 最新码与去重提示）+ 空态使用指引；新验证码 toast 提醒（游戏模式下不打扰）；托盘新增「验证码助手」入口；设置新增「验证码」页签（总开关 / 剪贴板 / 推送端口 / IMAP 四项配置），保存后自动重启监听。

实现要点与坑：

- `modules/wd-otp.ps1`：UI 线程持有 `$OtpItems`（上限 8 条）与 10 分钟去重表；推送与 IMAP 在独立 runspace 里跑，经 `Synchronized ArrayList` 汇入 UI 线程提取，不卡界面。
- **PowerShell 管道拆包坑（本轮最大坑）**：`return @($list)` 在列表只有 1 个元素时会被管道拆包成元素本身，导致 `Get-WdOtpItems` 返回哈希表、`.Count` 变成键数 4、`$items[0]` 为 null → 绘制报「不能对 Null 值表达式调用方法」；修复：`return ,@($list)` 逗号保数组。
- **HttpListener 坑**：非管理员绑定任意端口需要 URLACL，会 Access Denied；改用 `TcpListener` 手写最小 HTTP 解析（请求头 + Content-Length + URL/JSON/form 编码提取 code，响应 200 JSON）。
- **ArrayList.ToArray() 坑**：默认返回 `object[]`，传给 `GetString(byte[])` 抛异常 → 需 `[byte[]]` 转换；GET 无 body 时读循环要按「头已到、无 Content-Length 即 break」处理。
- 修 wd-island 主循环插入块多余右括号导致的语法错误；if/else 跨行嵌套链改成显式缩进结构。

验证：lint 通过；`-SelfTest` **134/134**（新增 18 项：otp 配置默认、7 种提取样例、3 种拒绝样例、去重 / 上限 / 清空）；渲染 18 张（新增验证码面板空态 / 有记录）；`-SmokeTest` exit 0（含验证码面板状态）；实测 `GET /?code=552019`、`POST {"code":"884320"}`、剪贴板关键词文本三条路径全部捕获成功。


## 七、2026-12-31 第五轮（版本 2026.1231.1957）：设置交互修复

对比同类工具（PowerToys Settings 等均为「保存后窗口保留、显式关闭才退出」的标准交互）修两点：

1. **灵动岛 → 设置**：面板点「设置」后 `Set-WdIslandState (Get-WdIdleState)` 立刻收回原始大小，不再停留在展开面板态挡住设置窗口。
2. **保存不关窗**：应用配置逻辑从「ShowDialog 返回后按 saved 标志执行」重构为窗口内 `$applyAll` / `$doSave` 脚本块，保存（按钮或 Ctrl+S）立即执行并保留窗口；「取消」/ Esc 依旧直接关闭不保存。按钮用 1.6s 定时器反馈「已保存」，FormClosed 时清理定时器；`$script:WdSettingsSaved` 标志彻底移除。

验证：lint 通过；`-SelfTest` 134/134；渲染 18 张；`-SmokeTest` exit 0。


## 八、2026-12-31 第六轮（版本 2026.1231.2006）：设置打开卡顿修复

用户实测反馈：点灵动岛「设置」后岛屿卡在中间尺寸一下（截图为大尺寸空岛，只画着收起态内容）。根因是第五轮把「收起灵动岛」与 `Open-WdSettings` 放进同一次点击：设置窗口 6 页签几十个控件的同步构建堵住 UI 线程，33ms 步进的尺寸插值动画（0.48 缓动，约 7 帧 ≈ 230ms）被冻在半路。

修复：新增 `Start-WdDeferredSettings`——先 `Set-WdIslandState (Get-WdIdleState)` 播完收起动画，再用 320ms 一次性 `System.Windows.Forms.Timer`（`$script:IslSettingsTimer`，Tick 内自停自清理）触发 `Open-WdSettings`；ShowDialog 模态期间岛屿计时器照常派发，动画不再被堵。`Stop-WdIsland` 同步清理该定时器。托盘 → 设置 路径无岛屿动画，保持直开。

验证：lint 通过；`-SelfTest` 134/134；渲染 18 张；`-SmokeTest` exit 0。


## 九、2026-12-31 第七轮（版本 2026.1231.2148）：动画闪烁根治

用户反馈：灵动岛每次放大缩小还是会闪。根因有两个，都出在「每帧 resize 窗口」：

1. `SetBounds` 改窗口尺寸后，DWM 在「尺寸已变、内容未重绘完」的间隙会呈现未完成的中间帧（WM_SETREDRAW + RedrawWindow 同步重绘也压不住 vsync 边界）。
2. 缓冲位图随 ClientSize 每帧重建（30fps 下每帧 new Bitmap + Dispose），偶发错过 vsync 就闪一帧背景色。

方案（同类的成熟做法）：**窗口固定为最大态尺寸（640×402 逻辑 px，覆盖最宽 toast 640 与最高 AI 面板 402），动画期间只改两样东西**——圆角 Region（新增 `WdNative.SetRoundRegionAt(x,y,w,h,rad)` 带偏移）与重绘内容（Paint 按 `IslOffX/IslOffY` 平移，视觉块在窗口内水平居中、顶/底锚定）。窗口不再 resize，位图只建一次，DWM 每帧一次完整合成。

配套修正（窗口变大后必须按视觉块算，不能按窗口矩形算）：
- 智能半透明遮挡判定与光标检测改用视觉矩形（`f.Left+IslOffX, f.Top+IslOffY, IslCur.W*s, IslCur.H*s`），否则收起态下后台窗口碰到窗口的不可见部分就会误触发半透明。
- AI 输入框子控件坐标加偏移（AI 态视觉块在 640 宽窗口内水平居中，偏移 80 逻辑 px）。
- `Get-WdHit` / 鼠标点击坐标减去偏移换算回视觉块局部坐标。
- Region 外的窗口区域不参与命中测试，鼠标点击自动穿透到下层窗口，交互行为不变。

验证：lint 通过；`-SelfTest` 134/134；渲染 18 张；`-SmokeTest` exit 0。

---

## 九、2026-12-31 第八轮（版本 2026.1231.2327）：设备状态图标条 + 消息通知 + 浅色模式

对比同类（macOS 灵动岛的设备指示、Windows 11 任务栏通知铃铛、PowerToys 的主题跟随）补齐七项：

1. **设备状态图标条**（对齐 macOS 灵动岛顶部图标行）：麦克风 / 摄像头占用用 CapabilityAccessManager 注册表（LastUsedTimeStop 为 0 即使用中），录屏用常见录屏软件进程名单，上传 >100 KB/s / 多显示器 / 音频波形分别来自网速采样、Screen.AllScreens、SMTC 播放态；后台 runspace 3 秒轮询不卡 UI；图标条出现时胶囊宽度平滑加宽（+17/个）。
2. **消息通知**（对齐任务栏 ActionCenter 铃铛）：新模块 wd-notify.ps1，TcpListener 27132 仅本机，GET / POST JSON / 纯文本均可推送；收起态右侧 E7E7 铃铛 + 未读红点数；notify 面板列表 / 复制 / 清空；面板第 8 按钮「消息」与托盘入口。
3. **封面主色呼吸点**：SMTC TryGetMediaPropertiesAsync → GetThumbnail → OpenReadAsync → DataReader 读字节 → 24×24 直方图取众数色（饱和度加权、亮度钳 90–210），呼吸点 0.22 缓动；无封面回退主题色。
4. **截图误判修复**：IsFullscreenForeground 命中后查前台进程名（GetForegroundProcessName 新增），命中 screenclipe / snippingtool / snipaste / sharex 等名单 → IslShotMode：快速收起（0.74 / 12ms）但不显示「游戏」标签。
5. **时间到秒**：island.showSeconds，刷新间隔 900ms→500ms，胶囊加宽 36。
6. **浅色模式**：Get-WdTheme -Light 全套配色；appearance.mode dark/light/auto（auto = 8:00–19:00 浅色）；Update-WdThemeMode + Invoke-WdThemeRefresh；设置窗口调色板与 DWM 标题栏（SetDarkTitleBarEx 带参数）跟随；主循环 30 秒检查自动切换。
7. **小组件右键菜单 + 设置页签**：ContextMenuStrip 六项内容开关（即时生效写盘 + 重设 Region），高度按可见行自适应；设置 7 页签（86px 页签宽）。

验证：lint 通过；SelfTest 162/162；渲染 22 张；SmokeTest exit 0。

---

## 十、2027-01-01 第九轮（版本 2027.0101.1053）：动画闪烁根治（色键分层窗口）

用户升级到 2327 后反馈“每次动画（放大缩小）还是会闪”。排查结论：固定窗口尺寸只解决了 resize 的中间帧，但每帧仍在 `SetWindowRgn` 改圆角 Region —— 可见窗口改 Region 会触发 DWM 重新合成，新露出区域在重绘前先呈现旧帧/背景，即闪烁来源。

解法（与 Rainmeter 等悬浮组件同类做法）：改成**分层色键窗口**。
1. 启动时（Show 之前）设 `WS_EX_LAYERED | WS_EX_TOOLWINDOW`，`SetLayeredWindowAttributes(hwnd, #FF00FF, alpha, LWA_COLORKEY|LWA_ALPHA)`（新增 `WdNative.SetKeyedAlpha`；智能半透明的 alpha 变更也走它，保持色键）。
2. Paint：完整绘制一帧后，用 `Graphics.SetClip(圆角路径补集)` + `CompositingMode.SourceCopy` + `FillRectangle` 把形状外像素整块涂成纯品红；`DrawImageUnscaled` 一次性贴到窗口。
3. 动画全程窗口位置/尺寸/Region 都不变，只重绘 → DWM 每帧一次原子合成，无闪。
4. 踩坑：色键不能用 254 这类值（`Format32bppPArgb` 量化后 254→255 导致色键失效），必须用 0/255 极值纯品红；缓冲改 `Format32bppArgb`；形状内不得出现纯品红（已逐像素扫描确认）。

验证：像素级验证（形状外四角=255,0,255；形状内 0 个杂散色键色）；离屏实窗测试（IExtendedStyle 含 0x80000/0x80，panel→ai→compact 动画全程无 paint 报错、缓冲 960×603）；lint 通过；SelfTest 162/162；渲染 22 张。

---

## 十一、2027-01-01 第十轮（版本 2027.0101.1115）：小灵动岛模式 + Alt 遮挡单击 + 设置页签首项为启用服务

用户要求：① 加「小灵动岛」模式（不显示时间 / 系统状态，只在播放媒体、来消息时显示）；② 被窗口遮挡时按住 Alt 单击灵动岛才恢复使用，否则保持半透明；③ 设置每个页签的第一个选项就是启用该服务（默认打开）。

实现：
1. **小灵动岛**：`island.mode = normal | mini`；`Update-WdIslandTarget` 在 mini 空闲时给 120×32（媒体激活时 330×44），`Draw-WdIslandMiniPill` 只画居中呼吸点（媒体主色缓动 / 主题色）+ 未读小红点；`Draw-WdIslandCompact` 优先判断 mini，游戏模式在 mini 下也走迷你胶囊，不显示时间。
2. **Alt 遮挡模式**：`island.altClickWhenCovered`（默认 true）。tick 里遮挡判定在 Alt 模式下与鼠标位置解耦：被压住 → 目标 alpha = fadeAlpha 并置 `IslPassiveCovered`；MouseMove 在被动态直接返回（不恢复、不高亮）；MouseClick 在被动态检查 `GetAsyncKeyState(VK_MENU)` / `Control.ModifierKeys`，没按 Alt 直接忽略，按住 Alt → `Activate-WdIslandFromCover`（alpha 255、`IslAltActive`）再执行正常点击；鼠标离开后 `IslAltActive` 复位回到半透明。`Set-WdIslandState` 进入非收起态时立即清除被动状态并恢复不透明（避免面板先半透明闪现）。窗口仍用色键分层（不改 Region / 不加 WS_EX_TRANSPARENT，点击由自身消费而不是穿透到下层窗口）。
3. **服务总开关**：默认配置新增 `ai.enabled`、`optimize.enabled`、`island.mode`、`island.altClickWhenCovered`；`Test-WdAiEnabled` / `Test-WdOptimizeEnabled` 门控 AI 面板、AI 底部窗口、AI 热键、流光、优化按钮、优化热键、智能加速与 `Invoke-WdOptimize`（禁用时返回说明不执行清理）。设置各页签重排：首个控件统一为「启用…」复选框，外观页的「显示小组件 / 启用全局热键」移回各自页签。
4. **设置布局校验**：临时离屏脚本用 0 透明度打开设置窗口，逐页签 `DrawToBitmap` 截图并自动比对控件矩形：7 页签均 600×420、无 OUT-OF-PAGE、无 OVERLAP；顺手修正验证码页底部说明与 AI 页底部说明被裁切的问题。

验证：lint 通过；SelfTest 176/176；渲染 24 张；设置 7 页签离屏布局检查通过。

---

## 十二、2027-01-01 第十二轮（版本 2027.0101.1124）：动画闪烁彻底根治（UpdateLayeredWindow 逐像素透明整帧提交）

用户反馈放大/缩小动画仍在闪。上一版色键分层窗口依旧依赖 WM_PAINT 整窗重绘 + LWA_COLORKEY，且每帧 WM_SETREDRAW + RedrawWindow(RDW_ERASE) + 色键扫描，帧间会出现透明/半成品中间态。

本版改为标准动画透明窗口架构：
1. 离屏 `Format32bppPArgb`（预乘 ARGB）位图 → 每帧合成（透明底 + 圆角胶囊 + 内容 + 圆角外清零）→ `UpdateLayeredWindow`（`PushLayeredFrame`，ULW_ALPHA + SourceConstantAlpha）整帧原子提交给 DWM；不起 WM_PAINT、不擦背景、不色键、不动 Region、不改窗口尺寸。
2. 智能半透明 / Alt 激活恢复直接用 `IslDimTarget` 作为整帧 alpha。
3. AI 输入框移到独立宿主小窗 `IslAiHost`（ULW 窗口不显示子控件），随输入槽定位、离开 AI 状态隐藏。
4. `Get-WdIslandVisualRect`：面板 / AI 自动收起判断鼠标是否在岛上改用真实可见矩形，修复固定窗口后误用整窗 Bounds 的问题。

验证：lint OK；SelfTest 180/180；渲染 24 张；离屏实窗验证 UpdateLayeredWindow 提交成功、形状外 alpha=0 / 形状内 alpha=255。

---

## 十三、2027-01-01 第十三轮（版本 2027.0101.1134）：灵动岛不显示修复（ULW 不能喂 GDI+ GetHdc 的 DC）

症状：上一版 UpdateLayeredWindow 返回 True、帧在提交，但灵动岛完全不可见。
根因：`Graphics.GetHdc()` 的临时 DC 不保留 per-pixel alpha（alpha 全 0），ULW 把整窗判成全透明。
修复：`WdNative` 自带 32bpp 预乘 DIBSection（EnsureDib / CopyToDib / PushLayeredDib / DestroyDib），每帧 LockBits 原始字节 memcpy 进 DIB 再 ULW；不再调用 GetHdc。
验证：lint OK；SelfTest 181/181；同屏截图证明新通道真实可见。

---

## 十八、2027-01-01（版本 2027.0101.1400 · 测试版）：Windows 通知中心全量同步 + 面板三区重构

1. 通知中心全量同步：原生 COM 直连 `UserNotificationListener`（RoGetActivationFactory + IUserNotificationListenerStatics/IListener/IAsyncInfo + vtable 调 GetResults / IVectorView<T>），绕开 PS 5.1 WinRT 投影封送失败；每 1.5s 拉完整快照（应用名 + 正文 + 时间），Shared.Center 供面板右侧展示，新 id 推 Pending → 岛 toast + 铃铛。
2. 面板布局 600×356：上方时钟/状态/6 个 2 字按钮；中部左播放器（封面+曲名/歌手+进度+播放控制）、右消息（通知中心+本机推送，点击复制，点「全部」进完整列表）；正下方 AI 搜索框（原生 TextBox 占位提示，回车/发送进 AI 态）。
3. 验证：自测 201 项（+5）、渲染 25 张。

---

## 十七、2027-01-01（版本 2027.0101.1330 · 测试版）：消息铃铛 + 微信/QQ 检测

1. 收起态最右常驻铃铛（无未读暗色 / 有未读亮色+角标），点击进消息面板；宽度基线恒 +26。
2. 本地 IM 检测（notify.imWatch 默认开）：A=Windows 通知平台事件日志（3052/3153/2418/2416 属性带 AppUserModelId，白名单微信/QQ/TIM/钉钉/Telegram/飞书）；B=微信/QQ/TIM 主进程新建可见弹窗（排除主窗口/IME/辅助窗口/WeChatAppEx）。喂进现有 Pending 管道 → 岛自动 toast + 铃铛。
3. 实测放弃：WinRT UserNotificationListener（正文可取，但 PS 5.1 投影/COM 封送六种路径全败）；微信隐藏主窗口 UIA 树为空（Qt 未暴露）。
4. 回归：自测 199 项（+3）、渲染 25 张。

---

## 十六、2027-01-01（版本 2027.0101.1312 · 测试版）：交互两连改

1. 版本分线：稳定版（正式 Release + 自动更新）／测试版（pre-release Beta，不推送）；发布脚本 `WD_PRERELEASE=1`，version.json 加 channel 字段。
2. 去掉「收起」按钮：鼠标离开展开区域 200ms 自动缩回（autoCollapseMs 默认 1200 → 200）。
3. 面板按钮 2 字化：AI / 优化 / 专注(结束) / 消息 / 验证 / 设置 / 更新，8 → 7 个。
4. 回归：自测 196 项（+3）、渲染 25 张。

---

## 十五、2027-01-01（版本 2027.0101.1218）：用户反馈三连修

1. 面板时间截断修复：时钟区域 168px → 260px，开秒显示不再被截成「12:14...」。
2. 面板头部 CPU/内存指标卡移除（与下方进度条重复），右上角只留「已运行」。
3. 半透明岛吞点击根因修复：IsCoveredByOtherApp 不看 z-order，岛置顶压在浏览器上反被误判「被遮挡」→ 半透明 + 吞点击。改为 EnumWindows 枚举到自身窗口即停，自身以下不算遮挡；半透明态只出现在真被压住时，点击自然落到上层窗口。
4. 回归：自测 194 项（+4）、渲染 25 张。

---

## 十四、2027-01-01 第十四轮（版本 2027.0101.1202）：自优化十轮

1. 渲染：游戏+媒体绘制分支错位裁剪修复；DPI/换屏运行时跟随；ULW 失败日志防刷屏；Stop-WdIsland 状态复位补全。
2. 网络：IMAP 登录/SELECT/SEARCH 响应多行匹配修复（此前任何能登录的邮箱都会报「登录失败」）；Pending 队列 100 条上限；消息面板显示监听状态与失败原因。
3. AI：optimize 工具补 optimize.enabled 门控；工具调用上限判断前移。
4. 托盘/小组件：Stop-WdApp 停全部定时器 + 释放互斥体/唤醒事件；Stop-WdWidgets 状态复位。
5. 性能：Get-WdTextWidth 常驻测量位图。
6. 配置：Save-WdConfig 原子写 + .bak 滚动备份；Get-WdConfig 损坏自愈。
7. 回归：自测 190 项、渲染 25 张。

---

## 十九、2027-01-02（版本 2027.0102.1437 · 测试版）：全代码优化

1. 渲染性能：StringFormat 池、Get-WdTextWidth 字体池 + 512 项缓存、灵动岛裁剪 Region/透明画笔复用、DoubleBuffered 反射属性缓存。
2. 本机 HTTP 监听：消息与验证码监听改用 MemoryStream 块写入，消除逐字节 ArrayList 追加。
3. 资源生命周期：IslTimer/WdgTimer/DockTimer/WdGlowTimer 停止时 Dispose 并清空；退出时停止并释放 AI / 更新检查后台实例；IslClipRegion/IslClearBrush 释放。
4. 安全：IMAP TLS 证书链与主机名校验、LOGIN 用户名转义、Read-ImapTo 行数/大小上限、异常释放连接；AI Base URL 必须为 http(s)；build_release.py 禁止打包真实 settings.json。
5. COM / 持久化：通知中心 COM 快照释放 IAsyncInfo / RCW / 异步指针；日志/配置/历史无 BOM UTF-8 直写；历史保存改 ArrayList；提取 Get-WdFadeAlpha。
6. 门禁与回归：lint.ps1 增加 UTF-8 BOM + CRLF 校验；自测 201/201、离屏渲染 24 张视觉与优化前一致。
