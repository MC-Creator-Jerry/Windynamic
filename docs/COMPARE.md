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
