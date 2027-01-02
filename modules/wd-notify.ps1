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
    ImUp    = $false
    Center  = @()                # Windows 通知中心当前快照（应用/正文/时间），供灵动岛右侧消息区直接展示
    CenterErr = ''
    CenterUp = $false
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
                        $raw = New-Object System.IO.MemoryStream
                        $buf = New-Object byte[] 4096
                        $total = 0
                        $bodyLen = -1
                        $headEnd = -1
                        while ($total -lt 65536) {
                            $n2 = $stream.Read($buf, 0, $buf.Length)
                            if ($n2 -le 0) { break }
                            $raw.Write($buf, 0, $n2)
                            $total += $n2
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
    Start-WdImWatch
}

function Stop-WdNotify {
    try { $script:NotifyShared.Running = $false } catch { }
    try { if ($script:NotifyHttpPs) { $script:NotifyHttpPs.Dispose() } } catch { }
    $script:NotifyHttpPs = $null
    $script:NotifyShared.HttpUp = $false
    Stop-WdImWatch
}

function Restart-WdNotifyWatchers {
    Stop-WdNotify
    Start-Sleep -Milliseconds 200
    Start-WdNotify
}

# ---------- Windows 通知中心全量同步（含正文） ----------
# PowerShell 5.1 下 WinRT 投影在 COM 封送时不可用（实测六种路径全败），
# 因此这里用原生 COM 接口直接调用 UserNotificationListener（GUID 取自 windows-rs 权威定义）：
# RoGetActivationFactory + IUserNotificationListenerStatics/IListener/IAsyncInfo +
# 直接 vtable 调 GetResults 与 IVectorView<T>（Win11 泛化实例化 IID 会变，按槽位调用最稳）。
# 每 1.5s 拉一次当前通知中心快照：全量写入 Shared.Center 供灵动岛右侧消息区显示；
# 新增 id 推入 Pending → 现有 Update-WdNotify 链路 → 灵动岛 toast + 铃铛反应自动生效。
function Get-WdImAppName {
    param([string]$Key)
    if ($Key -match '(?i)wechat|weixin') { return '微信' }
    if ($Key -match '(?i)\btim\b') { return 'TIM' }
    if ($Key -match '(?i)dingtalk') { return '钉钉' }
    if ($Key -match '(?i)telegram') { return 'Telegram' }
    if ($Key -match '(?i)feishu|lark') { return '飞书' }
    if ($Key -match '(?i)\bqq\b') { return 'QQ' }
    return ''
}

function Start-WdImWatch {
    if ($script:NotifyImPs) { return }
    if (-not [bool]$script:WdCfg.notify.enabled) { return }
    if (-not [bool]$script:WdCfg.notify.imWatch) { return }
    try {
        $psIm = [powershell]::Create()
        $null = $psIm.AddScript({
            param($Shared)
            if (-not ('WdWinRtNotify' -as [type])) {
                Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public static class WdWinRtNotify {
    [DllImport("combase.dll", PreserveSig = true)]
    static extern int RoGetActivationFactory([MarshalAs(UnmanagedType.HString)] string id, ref Guid iid, out IntPtr factory);
    [DllImport("combase.dll")]
    static extern IntPtr WindowsGetStringRawBuffer(IntPtr h, out uint len);
    [DllImport("ole32.dll")]
    static extern void CoInitializeEx(IntPtr pvReserved, uint dwCoInit);
    [DllImport("ole32.dll")]
    static extern void CoUninitialize();

    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int GetResultsFn(IntPtr self, out IntPtr result);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int VecSizeFn(IntPtr self, out uint size);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int VecGetAtFn(IntPtr self, uint index, out IntPtr item);

    static string Hstr(IntPtr h) {
        if (h == IntPtr.Zero) return "";
        uint len; IntPtr raw = WindowsGetStringRawBuffer(h, out len);
        return raw == IntPtr.Zero ? "" : Marshal.PtrToStringUni(raw, (int)len);
    }
    static void Check(int hr, string where) {
        if (hr < 0) throw new COMException(where + " hr=0x" + hr.ToString("X8"), hr);
    }
    static IntPtr VTable(IntPtr obj, int slot) { return Marshal.ReadIntPtr(Marshal.ReadIntPtr(obj), slot * IntPtr.Size); }
    static uint VecSize(IntPtr vec) {
        uint c; var d = (VecSizeFn)Marshal.GetDelegateForFunctionPointer(VTable(vec, 7), typeof(VecSizeFn));
        Check(d(vec, out c), "VecSize"); return c;
    }
    static IntPtr VecAt(IntPtr vec, uint i) {
        IntPtr it; var d = (VecGetAtFn)Marshal.GetDelegateForFunctionPointer(VTable(vec, 6), typeof(VecGetAtFn));
        Check(d(vec, i, out it), "VecAt"); return it;
    }
    static void Rel(IntPtr p) { if (p != IntPtr.Zero) { try { Marshal.Release(p); } catch { } } }
    static void RelObj(object o) { if (o != null) { try { Marshal.FinalReleaseComObject(o); } catch { } } }
    static IntPtr Await(IntPtr op) {
        IAsyncInfo info = (IAsyncInfo)Marshal.GetObjectForIUnknown(op);
        try {
            for (int i = 0; i < 150; i++) {
                int st; info.get_Status(out st);
                if (st != 0) break;
                Thread.Sleep(20);
            }
            int fs; info.get_Status(out fs);
            if (fs != 1) { int ec; info.get_ErrorCode(out ec); throw new COMException("async status=" + fs + " err=0x" + ec.ToString("X8")); }
            var d = (GetResultsFn)Marshal.GetDelegateForFunctionPointer(VTable(op, 8), typeof(GetResultsFn));
            IntPtr r; Check(d(op, out r), "GetResults"); return r;
        } finally {
            try { info.Close(); } catch { }
            RelObj(info);
            Rel(op);
        }
    }
    static string Esc(string s) {
        if (s == null) return "";
        return s.Replace("\r", " ").Replace("\n", " ").Replace("\t", " ");
    }

    [ComImport, Guid("ff6123cf-4386-4aa3-b73d-b804e5b63b23"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IStatics {
        [PreserveSig] int _GetIids(out uint c, out IntPtr a);
        [PreserveSig] int _GetRuntimeClassName(IntPtr a);
        [PreserveSig] int _GetTrustLevel(IntPtr a);
        [PreserveSig] int Current(out IListener listener);
    }
    [ComImport, Guid("62553e41-8a06-4cef-8215-6033a5be4b03"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IListener {
        [PreserveSig] int _GetIids(out uint c, out IntPtr a);
        [PreserveSig] int _GetRuntimeClassName(IntPtr a);
        [PreserveSig] int _GetTrustLevel(IntPtr a);
        [PreserveSig] int RequestAccessAsync(out IntPtr op);
        [PreserveSig] int GetAccessStatus(out int status);
        [PreserveSig] int NotificationChanged(IntPtr handler, out long token);
        [PreserveSig] int RemoveNotificationChanged(long token);
        [PreserveSig] int GetNotificationsAsync(uint kinds, out IntPtr op);
        [PreserveSig] int GetNotification(uint id, out IntPtr un);
        [PreserveSig] int ClearNotifications();
        [PreserveSig] int RemoveNotification(uint id);
    }
    [ComImport, Guid("00000036-0000-0000-c000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAsyncInfo {
        [PreserveSig] int _GetIids(out uint c, out IntPtr a);
        [PreserveSig] int _GetRuntimeClassName(IntPtr a);
        [PreserveSig] int _GetTrustLevel(IntPtr a);
        [PreserveSig] int get_Id(out uint id);
        [PreserveSig] int get_Status(out int status);
        [PreserveSig] int get_ErrorCode(out int code);
        [PreserveSig] int Cancel();
        [PreserveSig] int Close();
    }
    [ComImport, Guid("adf7e52f-4e53-42d5-9c33-eb5ea515b23e"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IUserNotification {
        [PreserveSig] int _GetIids(out uint c, out IntPtr a);
        [PreserveSig] int _GetRuntimeClassName(IntPtr a);
        [PreserveSig] int _GetTrustLevel(IntPtr a);
        [PreserveSig] int get_Notification(out INotification value);
        [PreserveSig] int get_AppInfo(out IAppInfo value);
        [PreserveSig] int get_Id(out uint value);
        [PreserveSig] int get_CreationTime(out long value);
    }
    [ComImport, Guid("cf7f59b3-6a09-4de8-a6c0-5792d56880d1"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAppInfo {
        [PreserveSig] int _GetIids(out uint c, out IntPtr a);
        [PreserveSig] int _GetRuntimeClassName(IntPtr a);
        [PreserveSig] int _GetTrustLevel(IntPtr a);
        [PreserveSig] int get_Id(out IntPtr value);
        [PreserveSig] int get_AppUserModelId(out IntPtr value);
        [PreserveSig] int get_DisplayInfo(out IDisplayInfo value);
        [PreserveSig] int get_PackageFamilyName(out IntPtr value);
    }
    [ComImport, Guid("1aeb1103-e4d4-41aa-a4f6-c4a276e79eac"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDisplayInfo {
        [PreserveSig] int _GetIids(out uint c, out IntPtr a);
        [PreserveSig] int _GetRuntimeClassName(IntPtr a);
        [PreserveSig] int _GetTrustLevel(IntPtr a);
        [PreserveSig] int get_DisplayName(out IntPtr value);
        [PreserveSig] int get_Description(out IntPtr value);
        [PreserveSig] int GetLogo(double w, double h, out IntPtr value);
    }
    [ComImport, Guid("108037fe-eb76-4f82-97bc-da07530a2e20"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface INotification {
        [PreserveSig] int _GetIids(out uint c, out IntPtr a);
        [PreserveSig] int _GetRuntimeClassName(IntPtr a);
        [PreserveSig] int _GetTrustLevel(IntPtr a);
        [PreserveSig] int get_ExpirationTime(out IntPtr value);
        [PreserveSig] int put_ExpirationTime(IntPtr value);
        [PreserveSig] int get_Visual(out IVisual value);
        [PreserveSig] int put_Visual(IntPtr value);
    }
    [ComImport, Guid("68835b8e-aa56-4e11-86d3-5f9a6957bc5b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IVisual {
        [PreserveSig] int _GetIids(out uint c, out IntPtr a);
        [PreserveSig] int _GetRuntimeClassName(IntPtr a);
        [PreserveSig] int _GetTrustLevel(IntPtr a);
        [PreserveSig] int get_Language(out IntPtr value);
        [PreserveSig] int put_Language(IntPtr value);
        [PreserveSig] int get_Bindings(out IntPtr value);
        [PreserveSig] int GetBinding(IntPtr templateName, out IBinding value);
    }
    [ComImport, Guid("f29e4b85-0370-4ad3-b4ea-da9e35e7eabf"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IBinding {
        [PreserveSig] int _GetIids(out uint c, out IntPtr a);
        [PreserveSig] int _GetRuntimeClassName(IntPtr a);
        [PreserveSig] int _GetTrustLevel(IntPtr a);
        [PreserveSig] int get_Template(out IntPtr value);
        [PreserveSig] int put_Template(IntPtr value);
        [PreserveSig] int get_Language(out IntPtr value);
        [PreserveSig] int put_Language(IntPtr value);
        [PreserveSig] int get_Hints(out IntPtr value);
        [PreserveSig] int GetTextElements(out IntPtr value);
    }
    [ComImport, Guid("46d4a3be-609a-4326-a40b-bfde872034a3"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAdaptiveText {
        [PreserveSig] int _GetIids(out uint c, out IntPtr a);
        [PreserveSig] int _GetRuntimeClassName(IntPtr a);
        [PreserveSig] int _GetTrustLevel(IntPtr a);
        [PreserveSig] int get_Text(out IntPtr value);
        [PreserveSig] int put_Text(IntPtr value);
        [PreserveSig] int get_Language(out IntPtr value);
        [PreserveSig] int put_Language(IntPtr value);
    }

    public static string Snapshot(int maxItems) {
        CoInitializeEx(IntPtr.Zero, 0x2);
        try {
            Guid iid = new Guid("ff6123cf-4386-4aa3-b73d-b804e5b63b23");
            IntPtr fac;
            Check(RoGetActivationFactory("Windows.UI.Notifications.Management.UserNotificationListener", ref iid, out fac), "RoGetActivationFactory");
            IStatics st = (IStatics)Marshal.GetObjectForIUnknown(fac);
            Marshal.Release(fac);
            IListener l = null;
            IntPtr listPtr = IntPtr.Zero;
            try {
            Check(st.Current(out l), "Current");
            int acc; Check(l.GetAccessStatus(out acc), "GetAccessStatus");
            if (acc != 1) {
                IntPtr accOp; Check(l.RequestAccessAsync(out accOp), "RequestAccessAsync");
                IntPtr accRes = Await(accOp);
                acc = accRes.ToInt32();
            }
            if (acc != 1) return "ACCESS\t" + acc;
            IntPtr listOp; Check(l.GetNotificationsAsync(1, out listOp), "GetNotificationsAsync");
            listPtr = Await(listOp);
            uint cnt = VecSize(listPtr);
            var sb = new StringBuilder();
            sb.Append("OK\t").Append(cnt).Append('\n');
            uint n = Math.Min(cnt, (uint)maxItems);
            for (uint i = 0; i < n; i++) {
                IntPtr unPtr = VecAt(listPtr, i);
                try {
                    IUserNotification un = (IUserNotification)Marshal.GetObjectForIUnknown(unPtr);
                    uint id; long ft;
                    un.get_Id(out id); un.get_CreationTime(out ft);
                    long unix = (ft - 116444736000000000L) / 10000000L;
                    string app = "", body = "";
                    IAppInfo ai;
                    if (un.get_AppInfo(out ai) >= 0 && ai != null) {
                        IDisplayInfo di;
                        IntPtr dn, aumid;
                        if (ai.get_DisplayInfo(out di) >= 0 && di != null) {
                            if (di.get_DisplayName(out dn) >= 0) app = Hstr(dn);
                        }
                        if (ai.get_AppUserModelId(out aumid) >= 0 && app.Length == 0) app = Hstr(aumid);
                    }
                    INotification notif;
                    if (un.get_Notification(out notif) >= 0 && notif != null) {
                        IVisual vis;
                        if (notif.get_Visual(out vis) >= 0 && vis != null) {
                            IntPtr binds;
                            if (vis.get_Bindings(out binds) >= 0 && binds != IntPtr.Zero && VecSize(binds) > 0) {
                                IntPtr bp = VecAt(binds, 0);
                                try {
                                    IBinding bind = (IBinding)Marshal.GetObjectForIUnknown(bp);
                                    IntPtr te;
                                    if (bind.GetTextElements(out te) >= 0 && te != IntPtr.Zero) {
                                        uint tc = VecSize(te);
                                        for (uint j = 0; j < tc && j < 8; j++) {
                                            IntPtr tp = VecAt(te, j);
                                            try {
                                                IAdaptiveText at = (IAdaptiveText)Marshal.GetObjectForIUnknown(tp);
                                                IntPtr tx; at.get_Text(out tx);
                                                string s = Hstr(tx);
                                                if (s.Length > 0) body += (body.Length > 0 ? " | " : "") + s;
                                            } catch { }
                                            finally { Marshal.Release(tp); }
                                        }
                                    }
                                } catch { }
                                finally { Marshal.Release(bp); }
                            }
                        }
                    }
                    if (body.Length > 180) body = body.Substring(0, 180) + "…";
                    sb.Append(id).Append('\t').Append(Esc(app)).Append('\t').Append(Esc(body)).Append('\t').Append(unix).Append('\n');
                } catch { }
                finally { Marshal.Release(unPtr); }
            }
            return sb.ToString();
            } finally {
                Rel(listPtr);
                RelObj(l);
                RelObj(st);
            }
        } finally { CoUninitialize(); }
    }
}
'@
            }
            $Shared.ImUp = $true
            $prevIds = $null
            while ($Shared.Running) {
                try {
                    $raw = [WdWinRtNotify]::Snapshot(30)
                    if ($raw -match '^ACCESS\t') {
                        $Shared.CenterErr = '通知访问未授权（设置 → 隐私和安全性 → 通知 → 允许桌面应用访问通知）'
                        Start-Sleep -Milliseconds 6000
                        continue
                    }
                    if ($raw -notmatch '^OK\t') {
                        $Shared.CenterErr = '通知中心读取失败：' + ($raw -split "`n")[0]
                        Start-Sleep -Milliseconds 3000
                        continue
                    }
                    $Shared.CenterErr = ''
                    $lines = ($raw -split "`n") | Where-Object { $_ }
                    $items = New-Object System.Collections.ArrayList
                    $ids = New-Object 'System.Collections.Generic.HashSet[long]'
                    for ($i = 1; $i -lt $lines.Count; $i++) {
                        $f = $lines[$i] -split "`t", 4
                        if ($f.Count -lt 4) { continue }
                        $nid = 0L; [void][long]::TryParse($f[0], [ref]$nid)
                        $unix = 0L; [void][long]::TryParse($f[3], [ref]$unix)
                        $app = [string]$f[1]; $txt = [string]$f[2]
                        [void]$ids.Add($nid)
                        [void]$items.Add(@{ Id = $nid; App = $app; Text = $txt; Time = ([DateTimeOffset]::FromUnixTimeSeconds([Math]::Max(0, $unix))).ToLocalTime().DateTime })
                    }
                    $Shared.Center = [System.Collections.ArrayList]::Synchronized($items)
                    if ($null -ne $prevIds) {
                        foreach ($it in $items) {
                            if (-not $prevIds.Contains([long]$it.Id) -and $it.App -notmatch '(?i)windynamic' -and $Shared.Pending.Count -lt 100) {
                                $Shared.Pending.Add(@{ Title = $it.App; Text = $it.Text; Source = '通知中心' }) | Out-Null
                            }
                        }
                    }
                    $prevIds = $ids
                    $Shared.CenterUp = $true
                } catch {
                    try { $Shared.CenterErr = '通知中心异常：' + $_.Exception.Message } catch { }
                }
                Start-Sleep -Milliseconds 1500
            }
        }).AddArgument($script:NotifyShared)
        $script:NotifyImPs = $psIm
        [void]$psIm.BeginInvoke()
    } catch {
        Write-WdLog ("center watch start failed: " + $_.Exception.Message)
        $script:NotifyImPs = $null
    }
    Write-WdLog 'notification center watcher started'
}

function Get-WdCenterItems {
    try { return ,@($script:NotifyShared.Center) } catch { return @() }
}

function Stop-WdImWatch {
    try { if ($script:NotifyImPs) { $script:NotifyImPs.Dispose() } } catch { }
    $script:NotifyImPs = $null
    try { $script:NotifyShared.ImUp = $false; $script:NotifyShared.CenterUp = $false } catch { }
}

function Reset-WdNotifyState {
    # 测试用
    $script:NotifyItems.Clear()
    $script:NotifyUnread = 0
}
