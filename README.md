# Windynamic

Windows 桌面小工具（PowerShell + WinForms 单进程，零第三方依赖）：灵动岛 + 桌面小组件 + 系统优化 + AI 助手（可操作电脑 + 看屏）+ 自动更新。

首次发布：2026-12-31 ｜ 版本 `2026.1231.2006` ｜ 产品站：<https://windynamic.pages.dev> ｜ 仓库：<https://github.com/MC-Creator-Jerry/Windynamic>

> ⚠ **ARM64 版本说明**：`Windynamic-arm64.zip` 是面向 Windows on ARM 的实验性构建，**未在真实 ARM64 设备上完成实机测试**，使用后果需自行承担（详见下文「ARM64 版本」）。

## 功能

| 模块 | 说明 |
|---|---|
| 灵动岛 · 收起态 | 屏幕顶部（或底部）居中悬浮胶囊：时间 + CPU/内存，与实时网速每 4 秒轮播；正在播放媒体时自动变成**音乐胶囊**（歌名 - 歌手 + 播放/暂停按钮）。 |
| 灵动岛 · 面板 | 点击展开：大时钟 + 日期（含电池电量）+ 已运行时长；若在播放媒体多一条音乐控制条；CPU / 内存 / 磁盘三条**圆角渐变**进度条 + 实时网速；按钮行：AI 助手 / 一键优化 / 专注 / 设置 / 更新 / 收起。鼠标移开 1.2 秒自动收起。 |
| 灵动岛 · 游戏模式 | 检测到前台全屏应用（游戏 / 全屏视频）时，灵动岛**自动收到屏幕最顶部变成 136×26 小胶囊**（时间 + 游戏标记），小组件与底部 AI 窗口同时隐藏；退出全屏自动恢复原状态。 |
| 灵动岛 · 智能半透明 | 收起态 / 专注胶囊被其他窗口遮挡且鼠标不在上面时，自动变半透明（`island.fadeAlpha`，默认 150/255），鼠标移上去立即恢复不透明；可在设置关闭。 |
| 专注计时 | 番茄钟（默认 25 分钟，可调 1–180）：胶囊倒计时「专注 24:59」，结束 toast 提醒；点胶囊可回面板。 |
| AI 助手 · 灵动岛面板 | OpenAI 兼容 `/chat/completions`，多轮上下文；欢迎态建议胶囊、历史会话入口、新对话、复制回答；输入框带占位提示，Enter 发送。 |
| AI 助手 · 底部大窗口 | `Win+Shift+W` 唤起类千问的**屏幕底部悬浮 AI 窗口**：欢迎页建议胶囊、对话气泡、思考中状态、滚轮滚动、输入框（Enter 发送 / Shift+Enter 换行）、历史 / 新对话 / 复制 / 收起按钮；失焦且无输入时自动收起。 |
| AI 对话历史 | 本地持久化 `config/ai-history.json`（默认最多 40 条会话，单会话 80 条消息，只存用户/助手可见文本，不存截图与工具中间消息）：历史列表可点击载入、单条删除、清空全部；失败请求自动回滚不留下孤立提问。设置里可关闭。 |
| AI 工具调用（Agent） | 模型可通过 OpenAI `tools / tool_calls` 调用 11 个工具并多轮执行（最多 `ai.maxToolRounds` 轮，默认 4）：`open_app` 打开程序/系统设置、`open_url` 打开网址、`mouse_move` / `mouse_click`（左/右键、双击）/ `mouse_drag` / `scroll` 鼠标操作、`type_text` 输入文字（剪贴板粘贴，支持中文）、`press_keys` 组合键（安全护栏：拒绝 Win+L / Win+U 等系统级组合）、`get_system_status` 读系统状态、`windynamic_action` 执行内置操作（优化/专注/面板/底部窗口/小组件开关）、`see_screen` **截屏看屏**（视觉模型，图片以 data URL 发给模型；模型不支持图片时自动回退纯文本重试一次）。设置里可分别关闭 Agent / 视觉。 |
| AI 屏幕流光 | 进入 AI 对话后屏幕四周出现类 Apple Intelligence 彩色氛围流光：待机柔和呼吸，思考中提亮加速；灵动岛 AI 或底部 AI 窗口可见时待机，请求中点亮；全屏逐像素渲染（只算边缘带），鼠标穿透；可关闭。 |
| 桌面小组件 | 290×200 无边框小组件：大时钟、日期、CPU/内存/磁盘**渐变进度条**、底部网速 + 电池徽标卡片；**固定在桌面层**（普通窗口总能盖住它）；可拖动并记住位置；不抢焦点、不占 Alt+Tab；双击展开面板；游戏模式下自动隐藏。 |
| 系统优化 | 一键优化：清理 `%TEMP%` 顶层文件、浏览器缓存（Edge / Chrome / Brave，运行时跳过）、缩略图缓存、可选清空回收站、释放进程工作集内存；智能加速（内存 ≥90% 自动释放，20 分钟冷却）；启动项只读查看。 |
| 自动更新 | 启动后静默检查 GitHub Releases（仓库 `MC-Creator-Jerry/Windynamic`）；ARM64 自动选用 `Windynamic-arm64.zip`；覆盖前备份旧文件，保留 `config/`、`logs/`；重启时等待旧进程退出再启动，避免双实例 / 双托盘图标。 |
| 全局热键 | 默认 `Win+Shift+W` 唤起/收起底部 AI 窗口（被占用时自动依次回退 `Ctrl+Alt+W` → `Win+Shift+K` → `Alt+Shift+W`，toast 提示 + 托盘菜单同步）；`Ctrl+Alt+I` 面板 ｜ `Ctrl+Alt+Space` AI 面板 ｜ `Ctrl+Alt+O` 一键优化 ｜ `Ctrl+Alt+F` 专注。 |
| 快捷键自定义 | 设置 → **快捷键** 页：点击输入框直接录制新组合键（支持 Ctrl / Alt / Shift / Win + 字母 / 数字 / F1–F24 / 空格 / 方向键等），Esc 取消、Backspace / Delete 清除、一键恢复默认；两个动作冲突时自动交换绑定；保存后立即重新注册，注册失败（被系统或其它软件占用）会列出并提示，自定义组合键失效时自动尝试回退默认键。 |
| 验证码助手 | 剪贴板自动识别含「验证码 / 校验码 / code / OTP」的文本并提取 4–8 位验证码（10 分钟内同码去重）；手机装「短信转发」类 App 可把短信推送到本机 `http://127.0.0.1:27131/?code=xxxx`（`POST {"code":"xxxx"}` 或整条短信原文均可，**仅 127.0.0.1 可访问**）；可选 IMAP 邮箱轮询（QQ / 163 / Outlook，填授权码），新邮件里的验证码自动进列表；托盘 → 验证码助手 或 灵动岛面板 → 验证码 打开列表，点卡片即复制。 |
| 单实例 / 单托盘图标 | 命名互斥体 `Windynamic_SingleInstance_v2` 保证只有一个进程；重复启动时第二实例只向主实例发送命令（打开面板 / 底部 AI 窗口）后立刻退出，**不会创建第二个托盘图标**；托盘已存在时复用；退出时统一移除托盘图标、注销热键、停止流光/窗口（含 `ApplicationExit` 兜底）。 |
| 界面 | 全部自绘双缓冲窗口统一视觉：圆角卡片、渐变进度条、胶囊按钮（主/次/悬停/激活态）、顶部强调线、深色标题栏与占位提示；设置窗口 6 个自绘页签（含快捷键录制页、验证码页）；启动项查看器同步换新 UI；小屏 / 高缩放下设置窗口自动限制在屏幕工作区内并可滚动，Ctrl+S 保存。 |
| 品牌标识 | 灵动岛 AI 面板、底部 AI 窗口、设置窗口底部展示「幻鹰重构 × 锋刃奇点」品牌 logo（缺图自动退回文字）。 |
| ARM64 实验构建 | 架构识别（`PROCESSOR_ARCHITECTURE` / `PROCESSOR_ARCHITEW6432`）、ARM64 更新通道、日志与设置「关于」页红色警告。**未实机测试**。 |

## 启动

- 双击 `Windynamic.cmd`，或 `wscript.exe Windynamic.vbs`（无控制台窗口）。
- 只需 Windows 自带的 PowerShell 5.1，无需安装依赖。
- 开机自启：托盘右键「开机自启动」或设置里勾选（写 HKCU Run）。
- 热键：`Win+Shift+W` 底部 AI 窗口（被占用会自动回退并在托盘菜单显示实际组合键）；所有热键都能在 设置 → 快捷键 里自定义。

## 设置（6 个页签）

- **AI 助手**：服务预设 / Base URL / 模型 / API Key / 系统提示词 / 记忆轮数；对话历史、电脑操作（Agent）、视觉看屏开关。
- **外观与行为**：主题色、灵动岛位置（顶部/底部）、专注时长、开机自启、显示灵动岛/小组件、网速轮播、游戏全屏避让、智能半透明、AI 屏幕流光、全局热键总开关。
- **快捷键**：5 个动作逐个录制组合键（点击输入框按下组合键即可），清除 / 恢复默认，占用冲突自动交换，保存后立即生效并提示注册失败的组合键。
- **验证码**：助手总开关、剪贴板识别开关、本机推送监听与端口、IMAP 邮箱轮询（服务器 / 端口 / 账号 / 授权码 / 轮询间隔）；授权码只保存在本机 config\settings.json。
- **系统优化**：各清理项开关、立即优化、查看启动项。
- **关于与更新**：版本、系统信息（含架构）、自动更新开关、检查更新、更新说明；ARM64 下显示红色实验版警告。

## ARM64 版本

- 产物：`Windynamic-arm64.zip`（代码与标准版一致，额外包含 `ARM64-NOTICE.txt`）。
- 机制：启动日志与「关于」页标明 ARM64 实验构建；检查更新时自动选择 `armAsset`（`Windynamic-arm64.zip`）；`version.json` 的 `armAsset` 指向 ARM 包。
- **免责声明：ARM64 版本未在真实 ARM64 设备上完成实机测试，仅为架构适配构建。在 ARM64 设备上使用可能出现兼容性或功能异常，使用本版本需要自行承担后果；遇到问题请回退标准版 `Windynamic.zip` 并反馈。**

## 说明：媒体控制是怎么来的

通过 Windows 系统级媒体会话（SMTC，`Windows.Media.Control`）读取当前播放器和曲目，后台 runspace 每 2 秒轮询一次，不占用界面线程；控制命令通过 `TryTogglePlayPauseAsync` 等系统 API 发送。

## 目录结构

```
windynamic/
  Windynamic.ps1            主入口（单实例 / 托盘 / 灵动岛 / 小组件 / 热键 / 底部 AI 窗口 / 信号轮询）
  Windynamic.cmd / .vbs     启动器
  version.json              当前版本 + 更新源 + ARM 资产名
  config/settings.json      配置（主题、AI、历史、Agent/视觉、智能半透明、热键、优化开关）
  config/ai-history.json    AI 对话历史（运行时生成）
  docs/COMPARE.md           同款软件对比与优化清单
  modules/
    wd-core.ps1             路径 / 配置 / 预设 / 主题 / 绘图与原生辅助（含键鼠模拟 / 全屏检测 / 遮挡检测）
    wd-island.ps1           灵动岛：自绘双缓冲 + 动画 + 状态机（收起/音乐/专注/提示/面板/AI）+ 游戏模式 + 智能半透明
    wd-aidock.ps1           底部 AI 窗口（Win+Shift+W）：聊天 / 欢迎 / 历史三视图
    wd-history.ps1          AI 对话历史持久化与会话管理
    wd-ai.ps1               AI 请求（多轮 + 工具调用循环 + 视觉看屏，runspace 异步）
    wd-glow.ps1             AI 屏幕四周流光特效
    wd-brand.ps1            品牌 logo 绘制
    wd-widgets.ps1          桌面小组件（网速 + 电池，游戏模式隐藏）
    wd-optimize.ps1         系统快照 + 安全清理 + 启动项
    wd-media.ps1            媒体会话轮询与控制（SMTC）
    wd-hotkeys.ps1          全局热键（可自定义绑定、组合键解析/录制支持、Win+Shift+W 自动回退）
    wd-update.ps1           自动更新（检查 / 下载 / 覆盖 / 重启，ARM 通道）
    wd-tray.ps1             托盘菜单 + 开机自启 + 统一退出
    wd-settings.ps1         设置窗口（自绘 5 页签，含快捷键录制）+ 启动项查看 + 小屏适配
  assets/                   logo + 托盘图标 + 品牌图
  tests/
    selftest.ps1            逻辑自测（116 项）
    render_test.ps1         离屏渲染 16 张 PNG（灵动岛各态 / 游戏胶囊 / AI 面板 / 底部窗口三视图 / 小组件）
    lint.ps1                语法检查（全部 .ps1）
  logs/windynamic.log       运行日志
  tools/make_logo.py        logo 生成脚本
  tools/make_brand_assets.py 托盘图标 + 品牌 logo 资源生成脚本
  tools/normalize_ps1.py   统一 .ps1 为 UTF-8 BOM + CRLF
  tools/build_release.py   打包 Windynamic.zip 与 Windynamic-arm64.zip
```

## 自测（不开窗口、不出声）

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\lint.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File Windynamic.ps1 -SelfTest        # 116 项
powershell -NoProfile -ExecutionPolicy Bypass -File tests\render_test.ps1          # 16 张 PNG
powershell -NoProfile -ExecutionPolicy Bypass -File Windynamic.ps1 -SmokeTest      # 约 6 秒自动退出
```

## 安全边界

- 清理只动 `%TEMP%` 顶层文件、浏览器 Cache 目录、`thumbcache_*.db`，占用中的文件自动跳过；不改注册表设置、不删文档。
- 回收站清空默认关闭。
- 内存优化只对进程调用 `EmptyWorkingSet`，不杀进程、不改优先级。启动项仅只读展示。
- AI 工具执行有边界：`open_url` 只允许 http/https；`open_app` 只解析白名单程序名或已存在的 `.exe` 路径；`press_keys` 仅支持白名单按键，并拒绝 Win+L（锁屏）/ Win+U / Ctrl+Alt+Del 等系统级组合；`mouse_drag` / `mouse_click` / `mouse_move` 坐标必须在虚拟桌面范围内；所有工具执行前写入日志，且只有用户明确开启 Agent 时模型才可见工具。
- `see_screen` 仅在视觉开关打开时可用；截图只在内存中发送给用户自己配置的模型服务，不落盘。
- 对话历史只存于本地 `config/ai-history.json`；可在历史视图删除/清空或在设置关闭。
- 更新只覆盖程序文件，绝不覆盖 `config/`、`logs/`；更新前备份旧文件到 `%LOCALAPPDATA%\Windynamic\backup`。

## 已知限制

- 动效为尺寸插值，无毛玻璃 / 真阴影（WinForms 限制）。
- 无多屏支持（固定在主屏）；无 GPU 温度 / 风扇转速；无剪贴板历史、便签、天气。
- 本机实测 `Win+Shift+W` 与 `Ctrl+Alt+F` 被系统/其他程序占用：前者自动回退到 `Win+Shift+K`（托盘菜单会显示实际热键），后者注册失败会提示；在未占用的机器上优先使用默认键，也可在 设置 → 快捷键 里换成没被占用的组合键。
- 无多屏定位 UI（灵动岛固定在主屏，小组件仅做越界拉回）。
- ARM64 版本未实机测试。

## 本次迭代（2026.1231.2006）：设置打开卡顿修复

1. **打开设置不再卡顿**：此前「收起灵动岛」和「构建设置窗口」在同一次点击里执行，设置窗口几十个控件的同步构建堵住 UI 线程，岛屿收起动画冻在半路（截图表现为大尺寸空岛）。现在先播完收起动画（约 230ms），再由 320ms 一次性定时器构建设置窗口；模态期间岛屿计时器照常运行。
2. `Stop-WdIsland` 增加 `$script:IslSettingsTimer` 清理。

验证：lint 通过；`-SelfTest` 134/134；渲染 18 张；`-SmokeTest` exit 0。

## 历史迭代（2026.1231.1957）：交互细节修复

1. **灵动岛打开设置即回原尺寸**：在面板点「设置」后，灵动岛立刻收回到原始大小（不再保持展开面板态），设置窗口独立打开。
2. **设置保存不关窗**：设置窗口点「保存」（或 Ctrl+S）后立即应用全部配置并写盘，按钮短暂显示「已保存」，窗口保持打开，可继续调整、再次保存；只有「取消」/ Esc / 右上角关闭才关窗口。

验证：lint 通过；`-SelfTest` 134/134；渲染 18 张；`-SmokeTest` exit 0。

## 历史迭代（2026.1231.1450）：快捷键设置 + 10 轮自检优化

**新增：快捷键设置** —— 设置窗口新增「快捷键」页签，支持点击录制、冲突自动交换、清除绑定、恢复默认、保存后重新注册与失败提示；配置写入 `hotkeys.bindings`（缺省自动回退默认值），托盘菜单文案随绑定实时更新；热键解析支持字母、数字、F1–F24、空格、方向键、编辑键与 Win 修饰键；新增 9 项自测（共 116 项）。

**10 轮自检 / 对比优化：**

1. **设置 / 启动项窗口小屏适配**：窗口尺寸按屏幕工作区裁剪，超出时自动可滚动 + 可最大化，Ctrl+S 保存，避免小屏或 150%+ 缩放下按钮被挤出屏幕。
2. **日志轮转**：`windynamic.log` 超过 1 MB 自动归档为 `.old`（只保留 1 份），长期挂机不再无限膨胀。
3. **历史文件损坏自愈**：`ai-history.json` 损坏（断电 / 手改坏）时自动改名为 `.broken-时间戳.json` 备份并从空历史开始，不阻塞 AI 使用、不直接删数据。
4. **AI 报错友好化**：401 / 402 / 403 / 404 / 429 / 5xx / 超时 / 网络失败自动翻译成可操作的中文提示（如「API Key 无效」「检查 Base URL 是否以 /v1 结尾」），并保留服务商原始错误摘要。
5. **全屏避让与灵动岛解耦**：即使用户关闭了灵动岛，全屏游戏 / 视频时小组件与底部 AI 窗口仍会自动隐藏并恢复。
6. **灵动岛置顶守护**：每 1.6 秒检查 `WS_EX_TOPMOST`，被全屏程序或资源管理器重启挤下去后自动恢复置顶。
7. **小组件越界拉回**：分辨率 / 任务栏 / 多屏变化或旧坐标落在屏幕外时，每 2 秒校验并拉回可见区域。
8. **AI 工具边界收紧**：`mouse_drag` 增加屏幕范围校验（与移动/点击一致）；`press_keys` 拒绝 Win+L、Win+U、Ctrl+Alt+Del 等会把用户锁在系统外的组合。
9. **托盘菜单完善**：新增「重启 Windynamic」与「产品站 · 版本号」入口，热键回退 / 自定义后菜单快捷键文案同步更新。
10. **版本与文档发布**：版本号升到 `2026.1231.1945`，同步 README / 对比文档 / 产品站 / GitHub Release / 产品清单，重新打包 `Windynamic.zip` 与 `Windynamic-arm64.zip`。
