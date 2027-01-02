#requires -Version 5.1
# Windynamic AI glow: 屏幕四周流光特效（类似 Apple Intelligence 的氛围光）。
# 实现：全屏、置顶、鼠标穿透的 32bpp 分层窗口（UpdateLayeredWindow），低分辨率渲染柔和光晕后拉伸到全屏。
# 用 AI 时：打开 AI 面板 → 柔和流光（idle）；发送/等待回答 → 提亮加速（busy）；离开 AI 面板 → 淡出。

$script:WdGlowFx = $null
$script:WdGlowTimer = $null
$script:WdGlowSw = $null
$script:WdGlowAlpha = 0.0
$script:WdGlowTarget = 0.0
$script:WdGlowSpeed = 0.035
$script:WdGlowSpeedTarget = 0.035
$script:WdGlowShown = $false
$script:WdGlowMode = 'off'
$script:WdGlowInitTried = $false
$script:WdGlowTick = 0

function Initialize-WdGlow {
    if ($script:WdGlowFx) { return $true }
    if ($script:WdGlowInitTried -and -not $script:WdGlowFx) { return $false }
    $script:WdGlowInitTried = $true
    try {
        if (-not ('WdGlowFx' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public sealed class WdGlowFx : IDisposable
{
    [StructLayout(LayoutKind.Sequential)] private struct POINT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] private struct SIZE { public int CX, CY; }
    [StructLayout(LayoutKind.Sequential, Pack = 1)] private struct BLENDFUNCTION { public byte BlendOp, BlendFlags, SourceConstantAlpha, AlphaFormat; }
    [StructLayout(LayoutKind.Sequential)] private struct BITMAPINFOHEADER {
        public uint biSize; public int biWidth, biHeight; public ushort biPlanes, biBitCount;
        public uint biCompression, biSizeImage; public int biXPelsPerMeter, biYPelsPerMeter;
        public uint biClrUsed, biClrImportant;
    }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] private struct WNDCLASSEX {
        public uint cbSize; public uint style;
        public WndProcDelegate lpfnWndProc;
        public int cbClsExtra, cbWndExtra;
        public IntPtr hInstance, hIcon, hCursor, hbrBackground;
        [MarshalAs(UnmanagedType.LPWStr)] public string lpszMenuName;
        [MarshalAs(UnmanagedType.LPWStr)] public string lpszClassName;
        public IntPtr hIconSm;
    }
    private delegate IntPtr WndProcDelegate(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr CreateWindowEx(int exStyle, string cls, string title, int style, int x, int y, int w, int h, IntPtr parent, IntPtr menu, IntPtr inst, IntPtr param);
    [DllImport("user32.dll")] private static extern bool DestroyWindow(IntPtr h);
    [DllImport("user32.dll")] private static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] private static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] private static extern int GetSystemMetrics(int idx);
    [DllImport("user32.dll")] private static extern IntPtr GetDC(IntPtr h);
    [DllImport("user32.dll")] private static extern int ReleaseDC(IntPtr h, IntPtr dc);
    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UpdateLayeredWindow(IntPtr hwnd, IntPtr hdcDst, ref POINT pptDst, ref SIZE psize, IntPtr hdcSrc, ref POINT pptSrc, int crKey, ref BLENDFUNCTION pblend, int flags);
    [DllImport("gdi32.dll")] private static extern IntPtr CreateCompatibleDC(IntPtr dc);
    [DllImport("gdi32.dll")] private static extern bool DeleteDC(IntPtr dc);
    [DllImport("gdi32.dll", SetLastError = true)]
    private static extern IntPtr CreateDIBSection(IntPtr dc, ref BITMAPINFOHEADER bmi, uint usage, out IntPtr bits, IntPtr sec, uint off);
    [DllImport("gdi32.dll")] private static extern IntPtr SelectObject(IntPtr dc, IntPtr obj);
    [DllImport("gdi32.dll")] private static extern bool DeleteObject(IntPtr obj);
    [DllImport("user32.dll")] private static extern IntPtr DefWindowProc(IntPtr h, uint msg, IntPtr wp, IntPtr lp);
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern ushort RegisterClassEx(ref WNDCLASSEX wc);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] private static extern IntPtr GetModuleHandle(string name);

    private static WndProcDelegate _proc = new WndProcDelegate(GlowWndProc);
    private static bool _classRegistered = false;
    private static string _className = "WdGlowFxWnd";

    private static IntPtr GlowWndProc(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam)
    {
        if (msg == 0x0084) return new IntPtr(-1); // WM_NCHITTEST -> HTTRANSPARENT
        return DefWindowProc(hWnd, msg, wParam, lParam);
    }

    private IntPtr hwnd = IntPtr.Zero;
    private IntPtr memDc = IntPtr.Zero;
    private IntPtr dib = IntPtr.Zero;
    private IntPtr oldBmp = IntPtr.Zero;
    private IntPtr bits = IntPtr.Zero;
    private int[] px;
    private int[] activeIdx;
    private float[] activeT;
    private float[] activePos;
    private int[] basePal;
    private int w, h, scrX, scrY, scrW, scrH, thick;

    public WdGlowFx()
    {
        scrX = GetSystemMetrics(76); scrY = GetSystemMetrics(77);
        scrW = GetSystemMetrics(78); scrH = GetSystemMetrics(79);
        if (scrW <= 0 || scrH <= 0) { scrX = 0; scrY = 0; scrW = GetSystemMetrics(0); scrH = GetSystemMetrics(1); }
        if (scrW <= 0 || scrH <= 0) throw new Exception("no screen metrics");
        w = Math.Max(8, scrW);
        h = Math.Max(8, scrH);
        // 光晕带宽：短边的 10%，限制在 84..210 px
        thick = Math.Max(84, Math.Min(210, (int)(Math.Min(scrW, scrH) * 0.10)));

        if (!_classRegistered) {
            WNDCLASSEX wc = new WNDCLASSEX();
            wc.cbSize = (uint)Marshal.SizeOf(typeof(WNDCLASSEX));
            wc.style = 0;
            wc.lpfnWndProc = _proc;
            wc.cbClsExtra = 0; wc.cbWndExtra = 0;
            wc.hInstance = GetModuleHandle(null);
            wc.hIcon = IntPtr.Zero; wc.hCursor = IntPtr.Zero; wc.hbrBackground = IntPtr.Zero;
            wc.lpszMenuName = null; wc.lpszClassName = _className; wc.hIconSm = IntPtr.Zero;
            ushort atom = RegisterClassEx(ref wc);
            if (atom == 0) throw new Exception("RegisterClassEx failed: " + Marshal.GetLastWin32Error());
            _classRegistered = true;
        }

        int ex = 0x00080000 | 0x00000020 | 0x00000080 | 0x08000000 | 0x00000008; // LAYERED|TRANSPARENT|TOOLWINDOW|NOACTIVATE|TOPMOST
        int style = unchecked((int)0x80000000); // WS_POPUP
        hwnd = CreateWindowEx(ex, _className, "WdGlowFx", style, scrX, scrY, scrW, scrH, IntPtr.Zero, IntPtr.Zero, GetModuleHandle(null), IntPtr.Zero);
        if (hwnd == IntPtr.Zero) throw new Exception("CreateWindowEx failed: " + Marshal.GetLastWin32Error());

        IntPtr screenDc = GetDC(IntPtr.Zero);
        memDc = CreateCompatibleDC(screenDc);
        ReleaseDC(IntPtr.Zero, screenDc);

        BITMAPINFOHEADER bi = new BITMAPINFOHEADER();
        bi.biSize = (uint)Marshal.SizeOf(typeof(BITMAPINFOHEADER));
        bi.biWidth = w; bi.biHeight = -h; bi.biPlanes = 1; bi.biBitCount = 32; bi.biCompression = 0;
        dib = CreateDIBSection(memDc, ref bi, 0, out bits, IntPtr.Zero, 0);
        if (dib == IntPtr.Zero) throw new Exception("CreateDIBSection failed");
        oldBmp = SelectObject(memDc, dib);

        int n = w * h;
        px = new int[n];
        // 只记录边缘光晕像素（中心区域始终透明，不参与每帧计算）
        int cap = w * h / 2 + 16;
        int[] idxBuf = new int[cap];
        float[] tBuf = new float[cap];
        float[] pBuf = new float[cap];
        int m = 0;
        double cx = (w - 1) * 0.5, cy = (h - 1) * 0.5;
        double aspect = (double)w / (double)h;
        for (int y = 0; y < h; y++) {
            int dy = Math.Min(y, h - 1 - y);
            for (int x = 0; x < w; x++) {
                int dx = Math.Min(x, w - 1 - x);
                int d = dx < dy ? dx : dy;
                if (d >= thick) continue;
                if (m >= cap) break;
                float tt = 1f - (float)d / (float)thick;
                idxBuf[m] = y * w + x;
                tBuf[m] = tt * tt * (0.55f + 0.45f * tt);
                double ang = Math.Atan2(y - cy, (x - cx) * aspect);
                pBuf[m] = (float)(ang / (Math.PI * 2.0) + 0.5);
                m++;
            }
        }
        activeIdx = new int[m]; activeT = new float[m]; activePos = new float[m];
        Array.Copy(idxBuf, activeIdx, m); Array.Copy(tBuf, activeT, m); Array.Copy(pBuf, activePos, m);

        // 苹果 AI 风格循环色带：蓝 → 靛 → 紫 → 品红 → 橙 → 青 → 蓝
        int[] stops = { 0x4F7DFF, 0x6366F1, 0x9B5CFF, 0xE05CFF, 0xFF5CA8, 0xFF8A4D, 0x45D6FF, 0x4F7DFF };
        basePal = new int[256];
        for (int i = 0; i < 256; i++) {
            double f = (double)i / 256.0 * (stops.Length - 1);
            int si = (int)f; if (si >= stops.Length - 1) si = stops.Length - 2;
            double fr = f - si;
            int c0 = stops[si], c1 = stops[si + 1];
            int r = (int)(((c0 >> 16) & 255) + ((((c1 >> 16) & 255) - ((c0 >> 16) & 255)) * fr));
            int g = (int)(((c0 >> 8) & 255) + ((((c1 >> 8) & 255) - ((c0 >> 8) & 255)) * fr));
            int b = (int)((c0 & 255) + (((c1 & 255) - (c0 & 255)) * fr));
            if (r < 0) r = 0; if (r > 255) r = 255;
            if (g < 0) g = 0; if (g > 255) g = 255;
            if (b < 0) b = 0; if (b > 255) b = 255;
            basePal[i] = (r << 16) | (g << 8) | b;
        }
    }

    public void Render(double time, double alpha, double speed)
    {
        if (hwnd == IntPtr.Zero) return;
        if (alpha < 0.0) alpha = 0.0; if (alpha > 1.0) alpha = 1.0;
        int palShift = ((int)(time * speed * 256.0)) & 255;
        double breath = 0.80 + 0.20 * Math.Sin(time * 2.1);
        int m = activeIdx.Length;
        for (int k = 0; k < m; k++) {
            float t = activeT[k];
            int pi = ((int)(activePos[k] * 256f) + palShift) & 255;
            int c = basePal[pi];
            int a = (int)(255.0 * alpha * breath * t);
            if (a > 255) a = 255; if (a < 0) a = 0;
            int r = ((c >> 16) & 255) * a / 255;
            int g = ((c >> 8) & 255) * a / 255;
            int b = (c & 255) * a / 255;
            px[activeIdx[k]] = (a << 24) | (r << 16) | (g << 8) | b;
        }
        Marshal.Copy(px, 0, bits, px.Length);
        IntPtr screenDc = GetDC(IntPtr.Zero);
        POINT dst = new POINT(); dst.X = scrX; dst.Y = scrY;
        SIZE size = new SIZE(); size.CX = scrW; size.CY = scrH;
        POINT src = new POINT(); src.X = 0; src.Y = 0;
        BLENDFUNCTION bf = new BLENDFUNCTION(); bf.BlendOp = 0; bf.BlendFlags = 0; bf.SourceConstantAlpha = 255; bf.AlphaFormat = 1;
        UpdateLayeredWindow(hwnd, screenDc, ref dst, ref size, memDc, ref src, 0, ref bf, 2);
        ReleaseDC(IntPtr.Zero, screenDc);
    }

    public void Show()
    {
        if (hwnd == IntPtr.Zero) return;
        ShowWindow(hwnd, 4); // SW_SHOWNOACTIVATE
        SetWindowPos(hwnd, new IntPtr(-1), 0, 0, 0, 0, 0x0001 | 0x0002 | 0x0010 | 0x0040);
    }

    public void Hide()
    {
        if (hwnd != IntPtr.Zero) ShowWindow(hwnd, 0);
    }

    public void Dispose()
    {
        try {
            if (memDc != IntPtr.Zero && oldBmp != IntPtr.Zero) SelectObject(memDc, oldBmp);
            if (dib != IntPtr.Zero) DeleteObject(dib);
            if (memDc != IntPtr.Zero) DeleteDC(memDc);
            if (hwnd != IntPtr.Zero) DestroyWindow(hwnd);
        } catch (Exception) { }
        hwnd = IntPtr.Zero; memDc = IntPtr.Zero; dib = IntPtr.Zero; oldBmp = IntPtr.Zero; bits = IntPtr.Zero;
    }
}
'@ -ErrorAction Stop
        }
        $script:WdGlowFx = New-Object WdGlowFx
        $script:WdGlowSw = [System.Diagnostics.Stopwatch]::StartNew()
        Write-WdLog 'glow initialized'
        return $true
    } catch {
        Write-WdLog ('glow init failed: ' + $_.Exception.Message)
        $script:WdGlowFx = $null
        return $false
    }
}

function Raise-WdIslandOverGlow {
    # 流光层永远垫在灵动岛下面，避免屏幕四周的色光盖住岛内文字
    try {
        if ($script:IslForm -and -not $script:IslForm.IsDisposed -and ('WdNative' -as [type])) {
            [void][WdNative]::BringTopMost($script:IslForm.Handle)
        }
    } catch { }
}

function Update-WdGlow {
    try {
        $go = $script:WdGlowFx
        $tm = $script:WdGlowTimer
        if (-not $go) { if ($tm) { $tm.Stop() }; return }
        $a = [double]$script:WdGlowAlpha
        $t = [double]$script:WdGlowTarget
        $a += ($t - $a) * 0.16
        if ([Math]::Abs($t - $a) -lt 0.008) { $a = $t }
        $script:WdGlowAlpha = $a
        $sp = [double]$script:WdGlowSpeed
        $sp += ([double]$script:WdGlowSpeedTarget - $sp) * 0.10
        $script:WdGlowSpeed = $sp

        if ($a -le 0.006 -and $t -le 0.0) {
            if ($script:WdGlowShown) { try { $go.Hide() } catch { }; $script:WdGlowShown = $false }
            $script:WdGlowAlpha = 0.0
            if ($tm) { $tm.Stop() }
            return
        }
        $go.Render([double]$script:WdGlowSw.Elapsed.TotalSeconds, $a, $sp)
        if (-not $script:WdGlowShown) {
            $go.Show()
            $script:WdGlowShown = $true
            $script:WdGlowTick = 0
            Raise-WdIslandOverGlow
        } else {
            $script:WdGlowTick = [int]$script:WdGlowTick + 1
            if (($script:WdGlowTick % 18) -eq 0) { $go.Show(); Raise-WdIslandOverGlow }   # 约 1 秒重申一次置顶，防被其它置顶窗压住
        }
    } catch {
        Write-WdLog ('glow tick: ' + $_.Exception.Message)
        try { if ($script:WdGlowTimer) { $script:WdGlowTimer.Stop() } } catch { }
        $script:WdGlowShown = $false
    }
}

function Set-WdGlowMode {
    param([ValidateSet('off', 'idle', 'busy')][string]$Mode)
    if (-not $script:WdCfg -or -not $script:WdCfg.ai -or -not [bool]$script:WdCfg.ai.glow) { $Mode = 'off' }
    $script:WdGlowMode = $Mode
    if ($Mode -eq 'off') {
        $script:WdGlowTarget = 0.0
        $script:WdGlowSpeedTarget = 0.030
        # 交给自己缓动淡出；若 timer 在跑会自然收尾
        if ($script:WdGlowTimer -and $script:WdGlowTimer.Enabled) { return }
        if ($script:WdGlowShown -and $script:WdGlowFx) { try { $script:WdGlowFx.Hide() } catch { }; $script:WdGlowShown = $false }
        return
    }
    if (-not (Initialize-WdGlow)) { return }
    if ($Mode -eq 'busy') { $script:WdGlowTarget = 1.0; $script:WdGlowSpeedTarget = 0.160 }
    else { $script:WdGlowTarget = 0.46; $script:WdGlowSpeedTarget = 0.035 }
    if (-not $script:WdGlowTimer) {
        $script:WdGlowTimer = New-Object System.Windows.Forms.Timer
        $script:WdGlowTimer.Interval = 50
        $script:WdGlowTimer.Add_Tick({ Update-WdGlow })
    }
    # 思考中 20fps，平时 12fps（省 CPU，光晕变化慢看不出差别）
    $script:WdGlowTimer.Interval = $(if ($Mode -eq 'busy') { 50 } else { 80 })
    if (-not $script:WdGlowTimer.Enabled) { $script:WdGlowTimer.Start() }
    Update-WdGlow
}

function Stop-WdGlow {
    param([bool]$Immediate = $false)
    $script:WdGlowTarget = 0.0
    $script:WdGlowMode = 'off'
    if ($Immediate) {
        try { if ($script:WdGlowTimer) { $script:WdGlowTimer.Stop(); $script:WdGlowTimer.Dispose() } } catch { }
        $script:WdGlowTimer = $null
        try { if ($script:WdGlowFx -and $script:WdGlowShown) { $script:WdGlowFx.Hide() } } catch { }
        $script:WdGlowShown = $false
        $script:WdGlowAlpha = 0.0
    }
}
