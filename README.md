# Windynamic

Windows 桌面小工具（PowerShell + WinForms 单进程，零第三方依赖）：灵动岛 + 桌面小组件 + 系统优化 + AI 助手（可操作电脑 + 看屏）+ 自动更新。

首次发布：2026-12-31 ｜ 版本 `2027.0101.1330`（测试版 Beta，稳定版见 Release 列表）｜ 产品站：<https://windynamic.pages.dev> ｜ 仓库：<https://github.com/MC-Creator-Jerry/Windynamic>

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

## 版本线（2027.0101.1312 起）

- **稳定版**：正式 Release（`prerelease=false`），`/releases/latest` 自动更新推送给所有用户。
- **测试版**：`WD_PRERELEASE=1 python tools/github_publish.py` 发布为 pre-release（Beta），自动更新不推送，需手动下载尝鲜；验证无误后合入下一个稳定版。
- `version.json` 的 `channel` 字段标记当前包属于哪条线（`stable` / `beta`）。

## 本次迭代（2027.0101.1330 · 测试版）：消息铃铛 + 微信/QQ 检测

1. **收起态最右边常驻消息铃铛**：不再只在有未读时出现——无未读=暗色铃铛，有未读=亮色 + 数字角标（>9 显示 9+），点击直接进消息面板。
2. **微信 / QQ / TIM 消息检测**（`notify.imWatch`，默认开）：两个信号源喂进现有消息管道，命中后灵动岛自动弹「新消息：微信」提示、铃铛亮起——
   - **系统通知事件**：监听 Windows 通知平台日志（已实测本机事件属性带 AppUserModelId），QQ NT、开启「系统通知」的微信等走系统通知的 IM 都会命中；
   - **弹窗窗口检测**：微信/QQ/TIM 主进程新建可见小弹窗（排除主窗口、IME、系统辅助窗口、小程序宿主进程）。
   - 能力边界（实测结论）：事件与弹窗里**拿不到消息正文**，提示为「微信：收到新消息」；WinRT UserNotificationListener（可拿正文）在 PowerShell 5.1 下六种调用路径全部投影失败，无法使用，故未采用。
3. 验证：lint 通过；`-SelfTest` 200/200（+4：常驻铃铛、IM 信号源、imWatch 默认值、宽度基线 +26）；离屏渲染 25 张。

## 上一轮（2027.0101.1312 · 测试版）：交互两连改

1. **去掉「收起」按钮**：鼠标离开展开区域约 0.2 秒自动缩回原大小（此前延迟 1.2 秒且有收起按钮）；`autoCollapseMs` 默认值 1200 → 200。
2. **按钮全部压成 2 字以内**：AI 助手→**AI**、一键优化→**优化**、验证码→**验证**，专注激活时显示**结束**；面板按钮 8 → 7 个，每个按钮更宽、不再出现「AI...」式截断。

**验证**：lint 通过；`-SelfTest` 196/196（+3：收起按钮移除、2 字按钮文案、自动缩回 200ms）；离屏渲染 25 张。

## 上一轮（2027.0101.1218 · 稳定版）：用户反馈三连修

1. **面板时间截断**：展开面板时钟区域 168px 太窄，开秒显示时「12:14:35」被截成「12:14...」；区域加宽到 260px，不再截断。
2. **CPU/内存重复显示**：面板头部右上角的两张指标卡（CPU / 内存）与下方进度条完全重复，按用户口径整块移除；右上角只保留「已运行」时长。
3. **半透明岛挡住下面窗口的点击（根因修复）**：`IsCoveredByOtherApp` 判定遮挡时不看 z-order——灵动岛置顶压在浏览器上面，浏览器矩形盖住采样点却被误判为「岛被遮挡」→ 岛变半透明、又吞掉所有点击，下面的窗口不按 Alt 根本点不到。修复：`EnumWindows` 按 z 序自顶向下枚举，**遇到灵动岛自身窗口即停**——自身以下的窗口一律不算遮挡。此后岛只在实际被其他窗口压住时才半透明，而那种情况下点击本来就落在更上层的窗口上，岛不再吞点击；半透明状态下不按 Alt 也能直接点到下面的窗口。

**验证**：lint 通过；`-SelfTest` 194/194（+4：遮挡判定 z 序、两处调用传句柄、指标卡移除、时间区加宽）；离屏渲染 25 张。

## 上一轮（2027.0101.1202）：自优化十轮（bug 扫描 + 健壮性 + 性能 + 发布链路加固）

1. **渲染与灵动岛（第 1 轮）**
   - 修复「游戏 + 媒体同时激活」时目标尺寸是 136×26 游戏胶囊、绘制却走了媒体胶囊分支的错位裁剪：绘制分支顺序改为与 `Update-WdIslandTarget` 一致（mini → 媒体/迷你胶囊；标准 → 游戏 → 媒体 → 常规）。
   - DPI / 显示器运行时变化跟随：此前 `$WdScale` 启动时定死，改系统缩放或换屏后内容错位；现在每 5 秒检查一次，变化即重建缓冲/DIB/字体并重定位。
   - ULW 提交失败日志防刷屏（每秒最多一条）；`Stop-WdIsland` 补齐 toast/悬停/轮播/目标尺寸等 14 项残留状态复位。
2. **网络模块（第 2 轮）**
   - 修复 IMAP「登录失败」误判：登录确认行前有 `*` 未打标行，`^\s*A100 OK` 锚定整串开头永远不匹配 → 改多行模式按行匹配。
   - 补 SELECT / SEARCH 未确认抛错、单封 FETCH BAD/NO 跳过；notify/otp 推送 Pending 队列加 100 条上限（服务禁用时不再无限增长）。
   - 消息面板空态显示本机监听运行状态与失败原因（绿色运行中 / 红色未运行+原因）。
3. **AI 模块（第 3 轮）**
   - 修复 AI 工具 `optimize` 绕过 `optimize.enabled` 服务总开关（其他入口都门控，唯独这条路漏了）。
   - 工具调用上限判断前移到本轮执行前（防止模型反复申请工具调用拖住界面），原循环后判断保留为兜底。
4. **小组件 / 托盘（第 4-5 轮）**
   - `Stop-WdWidgets` 补齐快照/拖动/点击等 7 项状态复位。
   - `Stop-WdApp` 退出时停掉全部全局定时器（信号/更新轮询/冒烟）、释放唤醒事件与单实例互斥体（旧进程退出后新进程立刻能拿到互斥体）。
5. **性能（第 6 轮）**：`Get-WdTextWidth` 复用常驻测量位图（此前每帧新建/销毁 GDI 对象）。
6. **配置健壮性（第 7 轮）**：`Save-WdConfig` 原子写（临时文件 + 替换，断电不留半截 JSON）+ 保存前滚动备份 `.bak`；`Get-WdConfig` 读取失败自动从 `.bak` 恢复并把损坏文件改名 `.bad` 留证。
7. **回归防护（第 9 轮）**：新增 10 项自测断言（原子写/自愈、互斥体释放、Pending 上限、IMAP 多行匹配、AI 门控、工具上限前移、小组件复位、游戏+媒体目标尺寸）与 2 张渲染用例（`island_game_media.png` 等）。
8. **验证**：lint 通过；`-SelfTest` 190/190（+9）；离屏渲染 25 张（+1）。发布链路同版核验：GitHub Release 两个 zip 无 `config/settings.json`，产品站与小蓝页版本号同步。

## 历史修复（2027.0101.1134）：灵动岛不显示（GetHdc 丢 alpha → 改自有 DIB 提交）

上一版把渲染换成 `UpdateLayeredWindow` 后，`UpdateLayeredWindow` 返回成功、帧计数也在涨，但灵动岛上屏完全透明（窗口 Visible=True，屏幕上看不到）。

**根因**：`Update-WdIslandFrame` 用 `Graphics.GetHdc()` 拿 GDI+ 的临时 DC 作为 `hdcSrc` 提交。GDI+ 的 `GetHdc` 返回的是内部临时表面，**不保留 per-pixel alpha**（alpha 字节全 0）；`UpdateLayeredWindow` 拿到全 0 alpha 位图就整窗透明，于是窗口「在」但不可见。离屏自检只读托管位图（ReleaseHdc 后 GDI+ 已把 alpha 补回），所以没抓到。

**修复**：
- 原生 `WdNative` 增加自有 32bpp 预乘 DIBSection 通道：`EnsureDib(w,h)`（CreateDIBSection top-down + 内存 DC，尺寸不变时复用）、`CopyToDib(srcBits,bytes)`（RtlMoveMemory 整块 memcpy）、`PushLayeredDib(hwnd,x,y,w,h,alpha)`（用自有内存 DC 调 UpdateLayeredWindow）、`DestroyDib()`（停止时释放）。
- `Update-WdIslandFrame` 改为：`Flush` → `LockBits(Format32bppPArgb)` → 把原始预乘字节 memcpy 进 DIB → `PushLayeredDib` → `UnlockBits`。不用 `GetHdc/ReleaseHdc`。
- 自测断言更新：新增 DIB 原生方法存在；灵动岛源码必须用 `PushLayeredDib` 且不得出现 `GetHdc()`。

**验证**：lint 通过；`-SelfTest` 181/181；离屏实窗验证（三种窗口同屏截图比对）：旧 `GetHdc + PushLayeredFrame` 的 ULW 窗口不可见，新 DIB 通道窗口按预期位置显示纯蓝（bbox 150..509 × 150..284，正好 240×90 × 1.5 DPI）。


1. **根因**：上一版色键分层窗口仍依赖 `WM_PAINT` 重绘整窗 + `LWA_COLORKEY`；动画每帧要经过 `WM_SETREDRAW`、`RedrawWindow(RDW_ERASE)` 与 DWM 色键扫描，帧与帧之间会出现透明/半成品中间态，看起来一直在闪。
2. **新渲染管线** `Update-WdIslandFrame`：
   - 窗口固定 640×402（×DPI），内存中维护一张 `Format32bppPArgb` 预乘 ARGB 离屏位图；
   - 每帧：清成全透明 → 平移/缩放到视觉块 → `Draw-WdIsland` → 圆角遮罩把形状外 `SourceCopy` 清成全透明 → `GetHdc` → `[WdNative]::PushLayeredFrame`（`UpdateLayeredWindow` + `ULW_ALPHA`，`SourceConstantAlpha` = 当前透明度）整帧原子提交给 DWM；
   - 全程不触发 `WM_PAINT`、不擦背景、不用色键、不用 `SetWindowRgn`、不改窗口尺寸/位置、不用 `BeginUpdate/EndUpdate/RedrawWindow`；
   - 动画 33ms/帧（游戏/截图 12ms）每帧提交一帧完整画面，DWM 原子替换 → 不闪；圆角与胶囊边缘是真正的逐像素抗锯齿（没有品红边）。
3. **半透明**：智能半透明与 Alt 激活恢复不透明直接改 `IslDimTarget` 并提交整帧（`SourceConstantAlpha`）。
4. **AI 输入框**：`UpdateLayeredWindow` 窗口不显示子控件，AI 输入框改由独立宿主小窗 `IslAiHost` 承载（AI 状态跟随输入槽定位显示、离开 AI 状态隐藏、归属灵动岛窗口保证层级），Enter 发送 / 焦点 / 禁用逻辑不变。
5. **顺带修复**：`Get-WdIslandVisualRect` —— 面板 / AI 自动收起判断鼠标是否还在岛上改用真实可见矩形（固定窗口后误用整窗 `Bounds`，鼠标在 640×402 空白区也会被当成悬停）。
6. **验证**：lint 通过；`-SelfTest` 180/180（+4：原生 `PushLayeredFrame`/`UpdateLayeredWindow` 存在、`Update-WdIslandFrame` 存在、灵动岛源码不再含色键/Region/`Add_Paint`、AI 输入框独立宿主）；离屏渲染 24 张不变；离屏实窗驱动 `Update-WdIslandFrame`：面板帧 / 胶囊帧提交均成功，形状外 alpha=0、形状内 alpha=255。

## 历史迭代（2027.0101.1115）：小灵动岛模式 + Alt 遮挡单击 + 设置各页签首项为启用服务

1. **小灵动岛模式**：设置 → 外观与行为 → 灵动岛模式选「小灵动岛」（`island.mode = 'mini'`）。空闲时只剩 120×32 的迷你胶囊（居中呼吸点，有未读消息时右上角小红点），**不显示时间、CPU/内存、设备图标与铃铛**；`Test-WdMediaActive` 为真（播放媒体）时自动展开成 330×44 音乐胶囊（歌名 + 播放/暂停），来消息照常弹 toast；点胶囊仍可展开完整面板，面板 / AI / 验证码 / 消息等非收起态尺寸不变。游戏 / 全屏时也保持迷你胶囊，不再显示时间。
2. **被遮挡时按住 Alt 单击才使用**：新增 `island.altClickWhenCovered`（默认开，设置 → 外观与行为有勾选框）。开启后：胶囊被其他窗口压住 → 无论鼠标是否悬停都保持半透明（`fadeAlpha`），MouseMove 不再恢复不透明、也不高亮按钮，未按 Alt 的点击直接忽略；按住 Alt 单击 → `Activate-WdIslandFromCover` 立即恢复不透明并执行正常点击（打开面板 / 切歌等），鼠标离开后恢复半透明被动态。关闭时保持原来的「被压住且鼠标不在上面 → 半透明，鼠标移上去立刻恢复」。非收起态（面板 / AI / toast…）进入时立刻恢复不透明并清掉被动标记。
3. **设置菜单每个页签第一个选项 = 启用该服务（默认打开）**：
   - AI 助手 → 启用 AI 助手（新增 `ai.enabled`）
   - 外观与行为 → 启用灵动岛（`island.enabled`，原「显示灵动岛」上移改名）
   - 小组件 → 启用桌面小组件（`widgets.enabled`，从外观页移入）
   - 快捷键 → 启用全局热键（`hotkeys.enabled`，从外观页移入）
   - 验证码 → 启用验证码助手（原有，默认开）
   - 系统优化 → 启用系统优化服务（新增 `optimize.enabled`）
   - 关于与更新 → 启用自动更新（`update.enabled`，上移到页签顶部）
   关闭 AI / 优化后：灵动岛按钮、热键、托盘入口、AI 底部窗口、流光与智能加速都会提示「已禁用」并停止执行（`Test-WdAiEnabled` / `Test-WdOptimizeEnabled`）。
4. **验证**：lint 通过；`-SelfTest` 176/176（+14：默认服务开关、mini/alt 默认键、小灵动岛目标尺寸 / 媒体展开、AI/优化禁用门、禁用时优化不执行）；渲染 24 张（+2：`island_mini.png`、`island_mini_media.png`）；离屏实窗打开设置窗口逐页签检查：7 个页签 600×420 内无控件越界、无重叠。

## 历史迭代（2027.0101.1053）：动画闪烁根治（色键分层窗口）

1. **根因**：上一轮把窗口改成固定尺寸后，动画每帧仍在调用 `SetWindowRgn` 改圆角 Region。Windows 在可见窗口上改 Region 会触发 DWM 重新合成，新露出的区域在重绘完成前先显示旧帧/背景，肉眼就是“闪”。
2. **方案**：灵动岛改成**分层色键窗口**——启动时设 `WS_EX_LAYERED | WS_EX_TOOLWINDOW`，`SetLayeredWindowAttributes` 用纯品红 `#FF00FF` 色键 + 全局 alpha 组合（`LWA_COLORKEY | LWA_ALPHA`，新增 `WdNative.SetKeyedAlpha`）。每帧绘制完把圆角形状之外的像素用 `CompositingMode.SourceCopy` 整块涂成色键色（`Graphics.SetClip` 取圆角路径补集，不经过 GDI+ 混合），色键像素完全透明且鼠标穿透。
3. **效果**：动画期间窗口尺寸 / 位置 / Region 全程不变，只重绘内容 → DWM 每帧只呈现一次完整合成；智能半透明降 alpha 与色键共存；命中 / 点击穿透与原 Region 行为一致。色键必须用 0/255 极值（254 会被 GDI+ 量化成 255 导致色键失效），缓冲位图改用 `Format32bppArgb`。
4. **验证**：像素级单测（形状外精确 255,0,255、形状内无杂散色键色）+ 离屏实窗测试（扩展样式含 LAYERED/TOOLWINDOW、状态切换无 paint 报错）；lint 通过；`-SelfTest` 162/162；渲染 22 张。

## 历史迭代（2026.1231.2327）：设备状态图标条 + 消息通知 + 浅色模式

1. **设备状态图标条**：收起态在时间与电脑状态之间显示设备指示图标——麦克风使用中（橙 / CapabilityAccessManager 注册表检测）、摄像头使用中（绿 / 同上）、录屏中（红圈 / 录屏软件进程）、上传 >100 KB/s（蓝纸飞机 / 网速采样）、多显示器（黄 / Screen.AllScreens）、正在播放音频（紫色跳动波形 / SMTC）；后台 runspace 3 秒轮询，图标条随状态出现/消失，胶囊宽度平滑自适应。
2. **消息通知**：新模块 `wd-notify.ps1`——本机 HTTP 接口 `http://127.0.0.1:27132/?title=标题&text=内容`（GET / POST JSON / 纯文本 body 均可，仅 127.0.0.1 可访问）接收任何来源的消息；收起态右侧显示任务栏样式的铃铛图标带未读红点数（点击打开消息面板），面板可看列表、点卡片复制内容、清空；托盘「消息」菜单入口；设置默认开启。
3. **封面主色呼吸点**：扩展 `wd-media.ps1` 的 SMTC 轮询，正在播放时取媒体封面缩略图（RandomAccessStream → Bitmap），24×24 量化直方图取出现最多的颜色（轻微偏向饱和色、亮度钳制 90–210 保证深浅底可见），呼吸点颜色以 0.22 步长缓动过渡；停止播放回到主题色。
4. **截图误判修复 + 收起加速**：Win+Shift+S（ScreenClipe）、Snipaste、ShareX 等截图工具的全屏遮罩此前被判成游戏进入游戏模式且带「游戏」标签；现在前台进程名命中截图工具名单时快速收起但不显示「游戏」标签，且游戏/截图收起动画提速（缓动系数 0.48→0.74、计时器 33ms→12ms）。
5. **时间显示到秒**：设置新增「灵动岛时间显示到秒」（HH:mm:ss），刷新间隔自动降到 500ms。
6. **浅色模式**：设置 → 外观与行为新增显示模式（深色 / 浅色 / 自动按时间切换：8:00–19:00 浅色）；`Get-WdTheme -Light` 全套浅色配色，灵动岛 / 小组件 / 设置窗口（含标题栏）/ AI 窗口跟随，主循环每 30 秒检查自动切换。
7. **小组件右键菜单 + 设置页签**：右键小组件直接勾选显示内容（时钟 / CPU / 内存 / 磁盘 / 网速 / 电池），立即生效并写盘；高度随内容自适应；设置新增「小组件」页签（7 个页签）。

验证：lint 通过；`-SelfTest` 162/162（+28：通知增删 / 去重 / 上限 / 已读、设备图标基线、浅色主题、秒宽、截图进程名）；渲染 22 张（+4：消息面板空 / 有记录、收起态图标条）；`-SmokeTest` exit 0（含消息面板步骤）。

## 历史迭代（2026.1231.2148）：动画闪烁根治

**方案：窗口固定尺寸 + Region 动画** —— 灵动岛窗口不再随动画 resize，固定为所有状态的最大尺寸（640×402 逻辑像素，覆盖最宽 toast 与最高 AI 面板）；放大缩小时每帧只做两件事：更新圆角 Region（`SetRoundRegionAt` 带偏移）+ 同步重绘内容。

根因：此前每帧 `SetBounds` 改窗口尺寸，DWM 在「窗口尺寸已变、内容未重绘完」的间隙会呈现未完成的中间帧；且缓冲位图随尺寸每帧重建（30fps 下每帧 new Bitmap）。两者叠加即动画闪烁。

配套改动：智能半透明遮挡判定改用视觉矩形（窗口变大后若仍用窗口矩形会误判遮挡）；AI 输入框坐标加视觉偏移；鼠标命中/点击按偏移换算；缓冲位图固定尺寸只建一次。

验证：lint 通过；`-SelfTest` 134/134；渲染 18 张；`-SmokeTest` exit 0。

## 历史迭代（2026.1231.2006）：设置打开卡顿修复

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
