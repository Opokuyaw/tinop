# Tinop - Native.ps1
# Compiled helpers (C#): idle time, calls and full-screen checks, rounded windows, the logo, sound synthesis.
# Loaded by Tinop.ps1 (which lists the order); uses everything loaded before it.

$nativeCode = @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;
public static class SubNative {
    [StructLayout(LayoutKind.Sequential)]
    private struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
    [DllImport("user32.dll")] private static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    // The window you're working in, to notice a switch to another app (a natural moment for a break).
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    // Windows' Settings > Accessibility > Visual effects > Animation effects (SPI_GETCLIENTAREAANIMATION).
    [DllImport("user32.dll")] private static extern bool SystemParametersInfo(uint action, uint param, ref bool value, uint ini);
    public static bool AnimationsOn() { bool v = true; try { if (!SystemParametersInfo(0x1042, 0, ref v, 0)) return true; } catch { return true; } return v; }
    // Makes a font file usable by Tinop's own text drawing, for this process only (0x10 = FR_PRIVATE): nothing is installed.
    [DllImport("gdi32.dll", CharSet = CharSet.Unicode)] public static extern int AddFontResourceEx(string lpszFilename, uint fl, IntPtr pdv);
    [DllImport("dwmapi.dll")] private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);
    // Windows 11 rounded corners; silently does nothing on Windows 10.
    public static void RoundCorners(IntPtr hwnd) { try { int v = 2; DwmSetWindowAttribute(hwnd, 33, ref v, 4); } catch { } }
    // A dark title bar for a dark window (DWMWA_USE_IMMERSIVE_DARK_MODE; 19 on early Windows 10 builds).
    public static void DarkTitle(IntPtr hwnd) { try { int v = 1; if (DwmSetWindowAttribute(hwnd, 20, ref v, 4) != 0) DwmSetWindowAttribute(hwnd, 19, ref v, 4); } catch { } }
    // Is the window you're using one of Tinop's own (the break screen, say)?
    [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
    public static bool ForegroundIsMine() {
        try { uint pid; GetWindowThreadProcessId(GetForegroundWindow(), out pid); return pid == (uint)System.Diagnostics.Process.GetCurrentProcess().Id; } catch { return false; }
    }
    // Does this key with these modifiers type a character on the current keyboard layout? On many European
    // layouts AltGr is Ctrl+Alt, so Ctrl+Alt+S types a letter (Polish: s with an accent) and mustn't be a shortcut.
    // mods: 1 Alt, 2 Ctrl, 4 Shift, 8 Win. Flag 4: don't disturb the keyboard's dead-key state.
    [DllImport("user32.dll")] private static extern int ToUnicodeEx(uint vk, uint scan, byte[] state, [Out, MarshalAs(UnmanagedType.LPWStr)] System.Text.StringBuilder buf, int size, uint flags, IntPtr hkl);
    [DllImport("user32.dll")] private static extern IntPtr GetKeyboardLayout(uint thread);
    [DllImport("user32.dll")] private static extern uint MapVirtualKeyEx(uint code, uint type, IntPtr hkl);
    public static string ComboTypes(uint mods, uint vk) {
        try {
            if ((mods & 8) != 0) return null;                                      // Windows-key shortcuts never type
            byte[] st = new byte[256];
            if ((mods & 2) != 0) { st[0x11] = 0x80; st[0xA2] = 0x80; }
            if ((mods & 1) != 0) { st[0x12] = 0x80; st[0xA4] = 0x80; }
            if ((mods & 4) != 0) { st[0x10] = 0x80; st[0xA0] = 0x80; }
            IntPtr hkl = GetKeyboardLayout(0);
            System.Text.StringBuilder sb = new System.Text.StringBuilder(8);
            int n = ToUnicodeEx(vk, MapVirtualKeyEx(vk, 0, hkl), st, sb, 8, 4, hkl);
            if (n > 0) { string s = sb.ToString(0, n); if (s.Length > 0 && !char.IsControl(s[0])) return s; }
        } catch { }
        return null;
    }
    // Windows' Settings > Accessibility > Text size, as a factor (1.0 to 2.25).
    public static double TextScale() {
        try {
            using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Accessibility")) {
                if (k != null) { object v = k.GetValue("TextScaleFactor"); if (v is int && (int)v >= 100 && (int)v <= 225) return (int)v / 100.0; }
            }
        } catch { }
        return 1.0;
    }
    public static double IdleSeconds() {
        LASTINPUTINFO l = new LASTINPUTINFO();
        l.cbSize = (uint)Marshal.SizeOf(typeof(LASTINPUTINFO));
        if (!GetLastInputInfo(ref l)) return 0;
        return unchecked((uint)Environment.TickCount - l.dwTime) / 1000.0;
    }

    // Windows' own "is the user busy?" answer: 2 = a full-screen app (or video), 3 = a full-screen game,
    // 4 = presentation mode, 5 = free. 0 if it can't tell.
    [DllImport("shell32.dll")] private static extern int SHQueryUserNotificationState(out int state);
    public static int NotificationState() { try { int s; return SHQueryUserNotificationState(out s) == 0 ? s : 0; } catch { return 0; } }
    // Windows' Do not disturb (Windows 11 notes it by turning notifications off: NOC_GLOBAL_SETTING_TOASTS_ENABLED = 0),
    // or quiet time (6) from the busy check above.
    public static bool DoNotDisturb() {
        try {
            using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Notifications\Settings")) {
                if (k != null) { object v = k.GetValue("NOC_GLOBAL_SETTING_TOASTS_ENABLED"); if (v is int && (int)v == 0) return true; }
            }
        } catch { }
        return NotificationState() == 6;
    }

    // Is there an app that opens links like "spotify:..."? (An app that was removed can leave its link type behind.)
    [DllImport("shlwapi.dll", CharSet = CharSet.Unicode)] private static extern int AssocQueryString(int flags, int what, string assoc, string extra, System.Text.StringBuilder s, ref uint len);
    public static bool LinkApp(string scheme) {
        try { System.Text.StringBuilder s = new System.Text.StringBuilder(512); uint n = 512; return AssocQueryString(0x1000, 4, scheme, null, s, ref n) == 0 && s.Length > 0; } catch { return false; }     // 0x1000: it's a link type, 4: the app's name
    }

    // A time zone name as calendars write it ("Africa/Accra") -> Windows' own name for it, or "" (icu.dll is part of Windows 10 and 11).
    [DllImport("icu.dll", CharSet = CharSet.Unicode)] private static extern int ucal_getWindowsTimeZoneID(string id, int len, System.Text.StringBuilder name, int max, ref int status);
    public static string WindowsZone(string id) {
        try { System.Text.StringBuilder s = new System.Text.StringBuilder(128); int st = 0, n = ucal_getWindowsTimeZoneID(id, id.Length, s, 128, ref st); return n > 0 && st <= 0 ? s.ToString(0, n) : ""; } catch { return ""; }
    }

    // Is something keeping the screen on? A video that's playing does (ES_DISPLAY_REQUIRED). If Windows won't say: true.
    [DllImport("powrprof.dll")] private static extern uint CallNtPowerInformation(int level, IntPtr input, uint inputSize, out uint state, uint stateSize);
    public static bool ScreenKeptOn() { try { uint s; return CallNtPowerInformation(16, IntPtr.Zero, 0, out s, 4) != 0 || (s & 2) != 0; } catch { return true; } }

    // Which app is using the microphone or camera right now, or null. Windows notes when each app starts and
    // stops using them (Settings > Privacy > Microphone shows the same thing). An app that crashed mid-call can
    // leave a "still using it" mark behind, so anything that started more than 8 hours ago is ignored.
    public static string MicOrCamUser() {
        foreach (string dev in new string[] { "microphone", "webcam" }) {
            try {
                using (Microsoft.Win32.RegistryKey root = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(
                    @"Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\" + dev)) {
                    if (root == null) continue;
                    string hit = FindInUse(root);
                    if (hit != null) return hit;
                }
            } catch { }
        }
        return null;
    }
    static string FindInUse(Microsoft.Win32.RegistryKey k) {
        foreach (string name in k.GetSubKeyNames()) {
            using (Microsoft.Win32.RegistryKey sk = k.OpenSubKey(name)) {
                if (sk == null) continue;
                if (name == "NonPackaged") { string h = FindInUse(sk); if (h != null) return h; continue; }
                object start = sk.GetValue("LastUsedTimeStart"), stop = sk.GetValue("LastUsedTimeStop");
                if (!(start is long) || !(stop is long) || (long)start <= 0 || (long)stop != 0) continue;
                if ((DateTime.UtcNow - DateTime.FromFileTimeUtc((long)start)).TotalHours > 8) continue;
                // "C:#Program Files#...#Teams.exe" -> Teams, "MSTeams_8wekyb3d8bbwe" -> MSTeams
                string app = name.Substring(name.LastIndexOf('#') + 1);
                if (app.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) app = app.Substring(0, app.Length - 4);
                int u = app.IndexOf('_'); if (u > 0) app = app.Substring(0, u);
                return app;
            }
        }
        return null;
    }
}
// A window that pops up without stealing keyboard focus (so you can keep typing).
public class QuietForm : Form {
    protected override bool ShowWithoutActivation { get { return true; } }
    protected override CreateParams CreateParams {
        get { CreateParams cp = base.CreateParams; cp.ExStyle |= 0x08000000 | 0x00000008 | 0x00000080; cp.ClassStyle |= 0x00020000; return cp; }
    }
}
// Keyboard shortcuts that work in any app (Ctrl+Alt+B and so on). A hidden window receives Windows'
// "hot key pressed" message; Pressed fires on Tinop's own thread with the shortcut's id in LastId.
public class HotKeys : NativeWindow, IDisposable {
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr hWnd, int id, uint mods, uint vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr hWnd, int id);
    readonly List<int> ids = new List<int>();
    public int LastId;
    public event EventHandler Pressed;
    public HotKeys() { CreateHandle(new CreateParams()); }
    // mods: 1 Alt, 2 Ctrl, 4 Shift, 8 Win (0x4000 = don't repeat while held). False if another app already has it.
    public bool Add(int id, uint mods, Keys key) {
        if (RegisterHotKey(Handle, id, mods | 0x4000, (uint)key)) { ids.Add(id); return true; }
        return false;
    }
    public void Clear() { foreach (int id in ids) UnregisterHotKey(Handle, id); ids.Clear(); }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x0312) { LastId = m.WParam.ToInt32(); EventHandler h = Pressed; if (h != null) h(this, EventArgs.Empty); return; }
        base.WndProc(ref m);
    }
    public void Dispose() { Clear(); DestroyHandle(); }
}
// Hears that Windows is about to shut down or sign you out: Asked ("may I?" - it can still be called off), then Ending.
public class SessionEnd : NativeWindow {
    public event EventHandler Asked, Ending;
    public SessionEnd() { CreateHandle(new CreateParams()); }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x11) { Tell(Asked); m.Result = (IntPtr)1; return; }
        if (m.Msg == 0x16) { if (m.WParam != IntPtr.Zero) Tell(Ending); m.Result = IntPtr.Zero; return; }
        base.WndProc(ref m);
    }
    void Tell(EventHandler h) { try { if (h != null) h(this, EventArgs.Empty); } catch { } }
}
// An error that nothing could catch is closing Tinop: write it down, so Tinop never disappears without a trace.
public static class LastWords {
    static string log;
    public static void Listen(string path) { if (log == null) AppDomain.CurrentDomain.UnhandledException += Write; log = path; }
    static void Write(object sender, UnhandledExceptionEventArgs e) {
        try { File.AppendAllText(log, DateTime.Now.ToString("s") + "  closed by an error: " + e.ExceptionObject + "\r\n"); } catch { }
    }
}
// The tray menu in Tinop's dark colours, used when Windows itself is in dark mode.
public class DarkMenuColors : ProfessionalColorTable {
    static readonly Color Bg = Color.FromArgb(32, 35, 43), Hi = Color.FromArgb(56, 60, 72), Line = Color.FromArgb(64, 68, 80);
    public override Color ToolStripDropDownBackground { get { return Bg; } }
    public override Color ImageMarginGradientBegin { get { return Bg; } }
    public override Color ImageMarginGradientMiddle { get { return Bg; } }
    public override Color ImageMarginGradientEnd { get { return Bg; } }
    public override Color MenuBorder { get { return Line; } }
    public override Color MenuItemBorder { get { return Hi; } }
    public override Color MenuItemSelected { get { return Hi; } }
    public override Color MenuItemSelectedGradientBegin { get { return Hi; } }
    public override Color MenuItemSelectedGradientEnd { get { return Hi; } }
    public override Color MenuItemPressedGradientBegin { get { return Hi; } }
    public override Color MenuItemPressedGradientEnd { get { return Hi; } }
    public override Color SeparatorDark { get { return Line; } }
    public override Color SeparatorLight { get { return Bg; } }
    public override Color CheckBackground { get { return Hi; } }
    public override Color CheckSelectedBackground { get { return Hi; } }
    public override Color CheckPressedBackground { get { return Hi; } }
}
public class DarkMenuRenderer : ToolStripProfessionalRenderer {
    static readonly Color Text = Color.FromArgb(236, 238, 242), Muted = Color.FromArgb(150, 156, 168);   // muted: 6:1 on the menu
    public DarkMenuRenderer() : base(new DarkMenuColors()) { RoundedEdges = false; }
    protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e) { e.TextColor = e.Item.Enabled ? Text : Muted; base.OnRenderItemText(e); }
    protected override void OnRenderArrow(ToolStripArrowRenderEventArgs e) { e.ArrowColor = Text; base.OnRenderArrow(e); }
}
// Is Windows in dark mode (Settings > Personalisation > Colours > "Choose your mode")?
public static class WinTheme {
    public static bool AppsDark() {
        try {
            using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize")) {
                if (k != null) { object v = k.GetValue("SystemUsesLightTheme"); if (v is int) return (int)v == 0; }
            }
        } catch { }
        return false;
    }
}
// The Tinop logo: a T drawn as an arrow - a thick chevron head with the stem following into its notch.
public static class Mark {
    static GraphicsPath RoundRect(float x, float y, float w, float h, float r) {
        GraphicsPath p = new GraphicsPath(); float d = r * 2;
        p.AddArc(x, y, d, d, 180, 90); p.AddArc(x + w - d, y, d, d, 270, 90);
        p.AddArc(x + w - d, y + h - d, d, d, 0, 90); p.AddArc(x, y + h - d, d, d, 90, 90);
        p.CloseFigure(); return p;
    }
    static PointF P(float x, float y, float k) { return new PointF(x * k, y * k); }
    // A polygon with every corner (pointed or notched) softened by a curve of radius r.
    static GraphicsPath Rounded(PointF[] pts, float r) {
        GraphicsPath path = new GraphicsPath();
        int n = pts.Length;
        for (int i = 0; i < n; i++) {
            PointF v = pts[i], p = pts[(i + n - 1) % n], q = pts[(i + 1) % n];
            float lp = (float)Math.Sqrt((p.X - v.X) * (p.X - v.X) + (p.Y - v.Y) * (p.Y - v.Y));
            float lq = (float)Math.Sqrt((q.X - v.X) * (q.X - v.X) + (q.Y - v.Y) * (q.Y - v.Y));
            float rr = Math.Min(r, Math.Min(lp, lq) / 2f);
            PointF a = new PointF(v.X + (p.X - v.X) / lp * rr, v.Y + (p.Y - v.Y) / lp * rr);
            PointF b = new PointF(v.X + (q.X - v.X) / lq * rr, v.Y + (q.Y - v.Y) / lq * rr);
            PointF c1 = new PointF(a.X + (v.X - a.X) * 2f / 3f, a.Y + (v.Y - a.Y) * 2f / 3f);
            PointF c2 = new PointF(b.X + (v.X - b.X) * 2f / 3f, b.Y + (v.Y - b.Y) * 2f / 3f);
            path.AddBezier(a, c1, c2, b);   // consecutive segments join with straight edges
        }
        path.CloseFigure();
        return path;
    }
    static Pen RoundPen(Color c, float w) {
        Pen p = new Pen(c, w); p.StartCap = LineCap.Round; p.EndCap = LineCap.Round; p.LineJoin = LineJoin.Round; return p;
    }
    public static Bitmap Render(int s, Color c1, Color c2) {
        Bitmap bmp = new Bitmap(s, s, System.Drawing.Imaging.PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(bmp)) Draw(g, s, c1, c2, 0, 0, 0);
        return bmp;
    }
    // Draws the logo at size s. headDy/tailDy/dotDy shift each part up or down (in 64ths) for the hop animation.
    public static void Draw(Graphics g, float s, Color c1, Color c2, float headDy, float tailDy, float dotDy) {
        // Shapes shaded from c1 (top of each shape) to c2 (bottom) on a deep navy tile with a soft glow in c2.
        float k = s / 64f;
        g.SmoothingMode = SmoothingMode.AntiAlias; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
        using (GraphicsPath bg = RoundRect(0, 0, s, s, (s <= 32 ? 15 : 16) * k)) {
            using (LinearGradientBrush b = new LinearGradientBrush(new PointF(s, 0), new PointF(0, s), Color.FromArgb(11, 22, 96), Color.FromArgb(18, 13, 36))) g.FillPath(b, bg);
            if (s > 32) {
                Region old = g.Clip; g.SetClip(bg);
                Glow(g, 10 * k, 10 * k, 44 * k, 44 * k, Color.FromArgb(46, c2));
                Glow(g, 16 * k, 53.5f * k, 32 * k, 9 * k, Color.FromArgb(160, c2));
                g.Clip = old;
            }
        }
        // 32 px and smaller (the tray, small icons): the shapes reworked to sit on whole pixels at 16 px, with wider
        // gaps so the dot stays apart from the head (brand\logo\tinop-mark-small.svg)
        if (s <= 32) {
            float hd = headDy, td = tailDy, ddy = dotDy;
            using (Brush fill = Shade(9 + hd, 58 + td, k, c1, c2)) {
                using (Pen pen = RoundPen(Color.White, 10 * k)) {
                    pen.Brush = fill;
                    g.DrawLines(pen, new PointF[] { P(12, 30 + hd, k), P(32, 14 + hd, k), P(52, 30 + hd, k) });
                }
                g.FillEllipse(fill, (32 - 4.5f) * k, (32 + ddy - 4.5f) * k, 9 * k, 9 * k);
                using (Pen pill = RoundPen(Color.White, 12 * k)) {
                    pill.Brush = fill;
                    g.DrawLine(pill, P(32, 47 + td, k), P(32, 52 + td, k));
                }
            }
            return;
        }
        // the shapes fill most of the tile, so draw them scaled up a little around the centre
        System.Drawing.Drawing2D.Matrix saved = g.Transform;
        g.TranslateTransform(32 * k, 32 * k); g.ScaleTransform(1.12f, 1.12f); g.TranslateTransform(-32 * k, -32 * k);
        // head: a wide rounded chevron, with the inside of the bend softened into a small arch
        float h = headDy, t = 10f, th = (float)Math.Atan2(14.8, 18.1), cs = (float)Math.Cos(th), sn = (float)Math.Sin(th);
        using (Brush fill = Shade(8.6f + h, 34.9f + h, k, c1, c2))
        using (Pen pen = RoundPen(Color.White, Math.Max(t * k, 2.2f)))
        using (GraphicsPath notch = new GraphicsPath()) {
            pen.Brush = fill;
            g.DrawLines(pen, new PointF[] { P(13.9f, 29.9f + h, k), P(32, 15.1f + h, k), P(50.1f, 29.9f + h, k) });
            float R = 2f, cy = 15.1f + h + (t / 2f) / cs, d = R * sn / cs, oy = cy + R / cs;
            notch.AddLine(P(32 - d * cs, cy + d * sn, k), P(32, cy - 1.2f, k));   // tip tucked into the stroke, so no seam shows
            notch.AddLine(P(32, cy - 1.2f, k), P(32 + d * cs, cy + d * sn, k));
            float deg = th * 180f / (float)Math.PI;
            notch.AddArc((32 - R) * k, (oy - R) * k, 2 * R * k, 2 * R * k, 270f + deg, -(180f - 2f * deg));
            notch.CloseFigure();
            g.FillPath(fill, notch);
        }
        // a round dot tucked into the chevron
        float dr = Math.Max(4.4f * k, 1.1f), dy = 30.6f + dotDy;
        using (Brush fill = Shade(dy - 4.4f, dy + 4.4f, k, c1, c2)) g.FillEllipse(fill, 32 * k - dr, dy * k - dr, dr * 2, dr * 2);
        // tail: a wide pill below it
        using (Brush fill = Shade(37.7f + tailDy, 55.6f + tailDy, k, c1, c2))
        using (Pen pill = RoundPen(Color.White, Math.Max(13.4f * k, 3f))) {
            pill.Brush = fill;
            g.DrawLine(pill, P(32, 44.4f + tailDy, k), P(32, 48.9f + tailDy, k));
        }
        g.Transform = saved;
    }
    static void Glow(Graphics g, float x, float y, float w, float h, Color c) {
        using (GraphicsPath gp = new GraphicsPath()) {
            gp.AddEllipse(x, y, w, h);
            using (PathGradientBrush pb = new PathGradientBrush(gp)) {
                pb.CenterColor = c; pb.SurroundColors = new Color[] { Color.FromArgb(0, c) };
                g.FillPath(pb, gp);
            }
        }
    }
    static Brush Shade(float y0, float y1, float k, Color c1, Color c2) {
        LinearGradientBrush b = new LinearGradientBrush(new PointF(0, y0 * k - 1), new PointF(0, y1 * k + 1), c1, c2);
        b.WrapMode = WrapMode.TileFlipXY; return b;
    }
    // A Windows .ico file holding PNG images at several sizes.
    public static void SaveIco(string path, Color c1, Color c2) {
        int[] sizes = { 256, 64, 48, 32, 24, 16 };
        byte[][] pngs = new byte[sizes.Length][];
        for (int i = 0; i < sizes.Length; i++) {
            using (Bitmap b = Render(sizes[i], c1, c2))
            using (System.IO.MemoryStream ms = new System.IO.MemoryStream()) {
                if (sizes[i] >= 256) { b.Save(ms, System.Drawing.Imaging.ImageFormat.Png); }
                else {
                    // classic 32-bit DIB: header, bottom-up BGRA pixels, then an all-zero AND mask
                    int s = sizes[i];
                    System.IO.BinaryWriter d = new System.IO.BinaryWriter(ms);
                    d.Write(40); d.Write(s); d.Write(s * 2); d.Write((short)1); d.Write((short)32);
                    d.Write(0); d.Write(0); d.Write(0); d.Write(0); d.Write(0); d.Write(0);
                    for (int y = s - 1; y >= 0; y--)
                        for (int x = 0; x < s; x++) { Color c = b.GetPixel(x, y); d.Write(c.B); d.Write(c.G); d.Write(c.R); d.Write(c.A); }
                    int maskRow = ((s + 31) / 32) * 4;
                    d.Write(new byte[maskRow * s]);
                    d.Flush();
                }
                pngs[i] = ms.ToArray();
            }
        }
        using (System.IO.BinaryWriter w = new System.IO.BinaryWriter(System.IO.File.Create(path))) {
            w.Write((short)0); w.Write((short)1); w.Write((short)sizes.Length);
            int offset = 6 + 16 * sizes.Length;
            for (int i = 0; i < sizes.Length; i++) {
                w.Write((byte)(sizes[i] >= 256 ? 0 : sizes[i])); w.Write((byte)(sizes[i] >= 256 ? 0 : sizes[i]));
                w.Write((byte)0); w.Write((byte)0); w.Write((short)1); w.Write((short)32);
                w.Write(pngs[i].Length); w.Write(offset); offset += pngs[i].Length;
            }
            foreach (byte[] p in pngs) w.Write(p);
        }
    }
}
// ---- the music app's window. YouTube Music (installed from Chrome or Edge) doesn't even make its player while nobody
// can see its page, and a window that opens behind the one you're working in is out of sight: the music never started.
// So Tinop lets a corner of it show, a few pixels at the edge of the screen, until the music plays, and then minimises
// it. That never takes the keyboard, and the window opens again where it was.
public static class MusicWindow {
    const int Corner = 12;
    [StructLayout(LayoutKind.Sequential)] struct Rect { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct Place { public int Size, Flags, Show; public Point Min, Max; public Rect Normal; }
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, System.Text.StringBuilder s, int n);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out Rect r);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Point p);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromPoint(Point p, int none);
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr h, int what);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool GetWindowPlacement(IntPtr h, ref Place p);
    [DllImport("user32.dll")] static extern bool SetWindowPlacement(IntPtr h, ref Place p);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int how);
    [DllImport("user32.dll")] static extern bool ShowWindowAsync(IntPtr h, int how);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int t, uint flags);
    [DllImport("user32.dll")] static extern IntPtr SendMessageTimeout(IntPtr h, uint msg, IntPtr w, IntPtr l, uint flags, uint ms, out IntPtr result);

    static string Title(IntPtr h) { System.Text.StringBuilder s = new System.Text.StringBuilder(512); GetWindowText(h, s, 512); return s.ToString(); }
    public static string[] Titles() {                                                  // of every open window
        List<string> all = new List<string>();
        EnumWindows(delegate(IntPtr h, IntPtr l) { if (IsWindowVisible(h)) { string t = Title(h); if (t != "") all.Add(t); } return true; }, IntPtr.Zero);
        return all.ToArray();
    }
    // The window of an app installed from Chrome or Edge, by its title (0: none). Not a browser window that shows the same site.
    public static long Find(string title) {
        long found = 0;
        EnumWindows(delegate(IntPtr h, IntPtr l) {
            if (!IsWindowVisible(h)) return true;
            System.Text.StringBuilder c = new System.Text.StringBuilder(64); GetClassName(h, c, 64); string t = Title(h);
            if (c.ToString() != "Chrome_WidgetWin_1" || t.IndexOf(title, StringComparison.OrdinalIgnoreCase) < 0) return true;
            foreach (string b in new string[] { "Google Chrome", "Edge", "Brave", "Vivaldi", "Opera", "Chromium" }) if (t.EndsWith(b, StringComparison.OrdinalIgnoreCase)) return true;
            found = h.ToInt64(); return false;
        }, IntPtr.Zero);
        return found;
    }
    public static bool Exists(long h) { return IsWindow(new IntPtr(h)); }
    // Minimised, completely behind other windows, or outside every screen? (Looks at a grid of points: does any of them show this window?)
    public static bool OutOfSight(long window) {
        IntPtr h = new IntPtr(window); Rect r;
        if (IsIconic(h)) return true;
        if (!GetWindowRect(h, out r)) return false;
        for (int i = 1; i < 16; i++) for (int j = 1; j < 16; j++) {
            Point p = new Point(r.L + (r.R - r.L) * i / 16, r.T + (r.B - r.T) * j / 16);
            if (MonitorFromPoint(p, 0) != IntPtr.Zero && GetAncestor(WindowFromPoint(p), 2) == h) return false;
        }
        return true;
    }

    static IntPtr shown; static Place was;                                             // the window whose corner shows now, and its own place
    // False if it can't be done yet (a program that is still starting doesn't answer).
    public static bool ShowCorner(long window) {
        IntPtr h = new IntPtr(window), answer;
        if (shown != IntPtr.Zero || SendMessageTimeout(h, 0, IntPtr.Zero, IntPtr.Zero, 2, 300, out answer) == IntPtr.Zero) return false;
        was = new Place(); was.Size = Marshal.SizeOf(typeof(Place)); if (!GetWindowPlacement(h, ref was)) return false;
        // the bottom right corner of the screen furthest to the right, so nothing of it shows on another screen
        Screen s = Screen.PrimaryScreen; Rectangle a = s.WorkingArea, b = s.Bounds;    // (a window's saved place counts from the main screen's working area)
        foreach (Screen o in Screen.AllScreens) if (o.Bounds.Right > s.Bounds.Right || (o.Bounds.Right == s.Bounds.Right && o.Bounds.Bottom > s.Bounds.Bottom)) s = o;
        Place p = was; p.Flags = 0; p.Show = 7;                                        // 7: minimised, 4: shown - both without taking the keyboard
        p.Normal.L = s.WorkingArea.Right - Corner - (a.X - b.X); p.Normal.R = p.Normal.L + was.Normal.R - was.Normal.L;
        p.Normal.T = s.WorkingArea.Bottom - Corner - (a.Y - b.Y); p.Normal.B = p.Normal.T + was.Normal.B - was.Normal.T;
        shown = h; ShowWindow(h, 7); SetWindowPlacement(h, ref p);
        SetWindowPos(h, new IntPtr(-1), 0, 0, 0, 0, 0x13); ShowWindow(h, 4);           // on top
        return true;
    }
    public static bool YouWentToIt() { return shown != IntPtr.Zero && GetForegroundWindow() == shown; }
    public static void PutBack() {                                                     // (0x4000, Async, 4: without waiting for the app - it may hang)
        IntPtr h = shown; shown = IntPtr.Zero; if (h == IntPtr.Zero || !IsWindow(h)) return;
        bool max = was.Show == 3 || (was.Flags & 2) != 0, yours = GetForegroundWindow() == h; Place p = was;
        SetWindowPos(h, new IntPtr(-2), 0, 0, 0, 0, 0x4013);                           // no longer on top
        if (yours) { p.Show = max ? 3 : 1; p.Flags = 4; } else { ShowWindowAsync(h, 7); p.Show = 7; p.Flags = max ? 6 : 4; }     // (2: maximised again when you open it)
        SetWindowPlacement(h, ref p);
    }
}

// ---- reading a calendar file (.ics, RFC 5545): its events, and the days a repeating one falls on. (Compiled, because
// a calendar can hold years of events and Tinop reads it every 15 minutes.) Calendar.ps1 makes meetings out of them.
public class IcsTime { public string Value = "", Tzid = ""; public bool IsDate; }      // a time as written, its time zone, and whether it's just a day
public class IcsEvent {
    public string Uid, Title, Duration, RRule, Status, Transp;
    public IcsTime Start, End, RecurrenceId;
    public List<IcsTime> ExDates = new List<IcsTime>();
}
public class IcsMeeting { public DateTime Start, End; public string Title, Key; }     // (local times)
public class IcsFile {
    static readonly System.Globalization.CultureInfo Inv = System.Globalization.CultureInfo.InvariantCulture;
    public List<IcsEvent> Events = new List<IcsEvent>();
    public List<string> ZoneNames = new List<string>();                                // every time zone its times mention
    public string Problem;                                                             // an event that couldn't be read
    public Dictionary<string, string> Zones = new Dictionary<string, string>();        // the calendar's own time zones and their standard offset ("+0100")

    // Splits "NAME;PARAM=x;PARAM="y:z"" at a character that isn't inside quotes.
    static List<string> Split(string s, char at) {
        List<string> o = new List<string>(); int from = 0; bool q = false;
        for (int i = 0; i < s.Length; i++) { if (s[i] == '"') q = !q; else if (s[i] == at && !q) { o.Add(s.Substring(from, i - from)); from = i + 1; } }
        o.Add(s.Substring(from)); return o;
    }
    IcsTime Time(List<string> head, string value) {
        IcsTime t = new IcsTime(); t.Value = value.Trim(); t.IsDate = t.Value.Length == 8;
        for (int i = 1; i < head.Count; i++) {
            if (head[i].StartsWith("TZID=", StringComparison.OrdinalIgnoreCase)) t.Tzid = head[i].Substring(5).Trim('"');
            else if (head[i].Equals("VALUE=DATE", StringComparison.OrdinalIgnoreCase)) t.IsDate = true;
        }
        if (t.Tzid != "" && !ZoneNames.Contains(t.Tzid)) ZoneNames.Add(t.Tzid);
        return t;
    }
    static string Plain(string v) { return v.Replace("\\n", " ").Replace("\\N", " ").Replace("\\,", ",").Replace("\\;", ";").Replace("\\\\", "\\").Trim(); }
    public static IcsFile Read(string text) {
        IcsFile f = new IcsFile(); IcsEvent e = null;
        bool zone = false; string zoneId = null, zoneOffset = null, part = "";         // part: inside an event's alarm, or a zone's STANDARD / DAYLIGHT
        text = text.Replace("\r\n", "\n").Replace("\n ", "").Replace("\n\t", "");      // a line starting with a space continues the last
        foreach (string line in text.Split('\n')) {
            int colon = -1; bool q = false;
            for (int i = 0; i < line.Length; i++) { if (line[i] == '"') q = !q; else if (line[i] == ':' && !q) { colon = i; break; } }
            if (colon < 1) continue;
            List<string> head = Split(line.Substring(0, colon), ';'); string name = head[0].ToUpperInvariant(), v = line.Substring(colon + 1).TrimEnd('\r');
            if (name == "BEGIN") {
                if (v == "VEVENT") { e = new IcsEvent(); part = ""; }
                else if (v == "VTIMEZONE") { zone = true; zoneId = zoneOffset = null; part = ""; }
                else if (zone || e != null) part = v;
            } else if (name == "END") {
                if (v == "VEVENT") { if (e != null) f.Events.Add(e); e = null; part = ""; }
                else if (v == "VTIMEZONE") { if (zone && zoneId != null) f.Zones[zoneId] = zoneOffset; zone = false; part = ""; }
                else part = "";
            } else if (zone) {
                if (name == "TZID") zoneId = v; else if (name == "TZOFFSETTO" && part == "STANDARD" && zoneOffset == null) zoneOffset = v;
            } else if (e != null && part == "") {
                switch (name) {
                    case "UID": e.Uid = v; break;
                    case "SUMMARY": e.Title = Plain(v); break;
                    case "DTSTART": e.Start = f.Time(head, v); break;
                    case "DTEND": e.End = f.Time(head, v); break;
                    case "DURATION": e.Duration = v; break;
                    case "RRULE": e.RRule = v; break;
                    case "EXDATE": foreach (string one in v.Split(',')) e.ExDates.Add(f.Time(head, one)); break;
                    case "RECURRENCE-ID": e.RecurrenceId = f.Time(head, v); break;
                    case "TRANSP": e.Transp = v.ToUpperInvariant(); break;
                    case "STATUS": e.Status = v.ToUpperInvariant(); break;
                }
            }
        }
        return f;
    }

    // ---- times: as written in the calendar (UTC, in a time zone, or "floating": as it says, here) -> local time on this PC
    class When { public DateTime Wall; public bool Utc; public TimeZoneInfo Zone; }
    static When At(IcsTime t, Dictionary<string, TimeZoneInfo> zones) {                // null: no time, or a whole day
        When w = new When();
        if (t == null || t.IsDate || t.Value.Length < 15 || !DateTime.TryParseExact(t.Value.Substring(0, 15), "yyyyMMdd'T'HHmmss", Inv, System.Globalization.DateTimeStyles.None, out w.Wall)) return null;
        w.Utc = t.Value.EndsWith("Z"); if (!w.Utc && t.Tzid != "") zones.TryGetValue(t.Tzid, out w.Zone);
        return w;
    }
    static DateTime Local(DateTime wall, When w) {
        if (w.Utc) return DateTime.SpecifyKind(wall, DateTimeKind.Utc).ToLocalTime();
        if (w.Zone == null) return DateTime.SpecifyKind(wall, DateTimeKind.Local);
        wall = DateTime.SpecifyKind(wall, DateTimeKind.Unspecified);
        if (w.Zone.IsInvalidTime(wall)) wall = wall.AddHours(1);                       // the hour that is skipped when summer time begins
        return TimeZoneInfo.ConvertTime(wall, w.Zone, TimeZoneInfo.Local);
    }
    static TimeSpan Length(string v) {                                                 // "PT1H30M", "P1D", "P2W"
        double sec = 0; int n = 0;
        foreach (char c in v) {
            if (char.IsDigit(c)) { n = n * 10 + (c - '0'); continue; }
            sec += n * (c == 'W' ? 604800.0 : c == 'D' ? 86400 : c == 'H' ? 3600 : c == 'M' ? 60 : c == 'S' ? 1 : 0); n = 0;
        }
        return TimeSpan.FromSeconds(v.StartsWith("-") ? -sec : sec);
    }
    // When a series ends (UNTIL), in the time zone of its own times.
    static DateTime Until(string rule, When w) {
        int i = rule.IndexOf("UNTIL=", StringComparison.OrdinalIgnoreCase); DateTime d;
        if (i < 0) return DateTime.MaxValue;
        string u = rule.Substring(i + 6); int semi = u.IndexOf(';'); if (semi >= 0) u = u.Substring(0, semi);
        if (u.Length < 15) return DateTime.TryParseExact(u, "yyyyMMdd", Inv, System.Globalization.DateTimeStyles.None, out d) ? d.AddDays(1).AddSeconds(-1) : DateTime.MaxValue;     // the whole of that day
        if (!DateTime.TryParseExact(u.Substring(0, 15), "yyyyMMdd'T'HHmmss", Inv, System.Globalization.DateTimeStyles.None, out d)) return DateTime.MaxValue;
        if (!u.EndsWith("Z") || w.Utc) return d;
        d = DateTime.SpecifyKind(d, DateTimeKind.Utc);
        return w.Zone != null ? TimeZoneInfo.ConvertTimeFromUtc(d, w.Zone) : d.ToLocalTime();
    }

    // ---- the busy meetings between two moments: repeats, exceptions and time zones worked out
    static string Stamp(DateTime d) { return d.ToString("yyyyMMddHHmm", Inv); }
    static void Add(List<IcsMeeting> o, IcsEvent e, DateTime start, TimeSpan length, DateTime from, DateTime to) {
        if (start + length <= from || start >= to) return;
        IcsMeeting m = new IcsMeeting(); m.Start = start; m.End = start + length; m.Title = string.IsNullOrEmpty(e.Title) ? "Meeting" : e.Title; m.Key = e.Uid + "|" + Stamp(start); o.Add(m);
    }
    public List<IcsMeeting> Meetings(DateTime from, DateTime to, Dictionary<string, TimeZoneInfo> zones) {
        List<IcsMeeting> o = new List<IcsMeeting>(); List<IcsEvent> near = Near(from, to); When w;
        Dictionary<string, bool> moved = new Dictionary<string, bool>();               // single meetings of a series, moved or cancelled: their first time is off
        foreach (IcsEvent e in near) if (e.Uid != null && (w = At(e.RecurrenceId, zones)) != null) moved[e.Uid + "|" + Stamp(Local(w.Wall, w))] = true;
        foreach (IcsEvent e in near) try {
            if (e.Status == "CANCELLED" || e.Transp == "TRANSPARENT") continue;        // cancelled, or marked "free"
            When start = At(e.Start, zones), end = At(e.End, zones); if (start == null) continue;       // (whole days aren't meetings)
            TimeSpan length = end != null ? Local(end.Wall, end) - Local(start.Wall, start) : e.Duration != null ? Length(e.Duration) : TimeSpan.Zero;
            if (length <= TimeSpan.Zero || length.TotalHours >= 8) continue;           // nor are blocks of most of a day (out of office...)
            if (e.RRule == null || e.RecurrenceId != null) { Add(o, e, Local(start.Wall, start), length, from, to); continue; }
            Dictionary<string, bool> gone = new Dictionary<string, bool>();            // days taken out of the series
            foreach (IcsTime x in e.ExDates) if ((w = At(x, zones)) != null) gone[Stamp(Local(w.Wall, w))] = true;
            DateTime last = Until(e.RRule, start); if (last > to.AddDays(2)) last = to.AddDays(2);
            // worked out in the meeting's own time zone, so a 10:00 meeting stays at 10:00 when summer time begins
            foreach (DateTime wall in Repeats(start.Wall, e.RRule, from.AddDays(-2), last)) {
                DateTime at = Local(wall, start); string k = Stamp(at);
                if (!gone.ContainsKey(k) && !(e.Uid != null && moved.ContainsKey(e.Uid + "|" + k))) Add(o, e, at, length, from, to);
            }
        } catch (Exception x) { Problem = x.Message; }                                 // (no title: the log is no place for what your meetings are about)
        o.Sort(delegate(IcsMeeting a, IcsMeeting b) { int c = a.Start.CompareTo(b.Start); return c != 0 ? c : string.CompareOrdinal(a.Title, b.Title); });
        return o;
    }
    // The events that can matter between two moments: most of a calendar is long past. (2 days to spare, for time zones.)
    List<IcsEvent> Near(DateTime from, DateTime to) {
        string a = from.AddDays(-2).ToString("yyyyMMdd", Inv), b = to.AddDays(2).ToString("yyyyMMdd", Inv); List<IcsEvent> o = new List<IcsEvent>();
        foreach (IcsEvent e in Events) {
            if (e.RecurrenceId != null) { if (Within(e.RecurrenceId, a, b) || Within(e.Start, a, b)) o.Add(e); continue; }     // one moved or cancelled meeting of a series
            if (e.RRule == null) { if (Within(e.Start, a, b)) o.Add(e); continue; }
            int u = e.RRule.IndexOf("UNTIL=", StringComparison.OrdinalIgnoreCase);
            if (u >= 0 && string.CompareOrdinal(e.RRule, u + 6, a, 0, 8) < 0) continue;                                       // a series that has ended
            if (Within(e.Start, "00000000", b)) o.Add(e);
        }
        return o;
    }
    static bool Within(IcsTime t, string a, string b) { return t != null && t.Value.Length >= 8 && string.CompareOrdinal(t.Value, 0, a, 0, 8) >= 0 && string.CompareOrdinal(t.Value, 0, b, 0, 8) <= 0; }

    // ---- repeating events: when they start (in their own time zone), from "first" up to "last". COUNT counts from the very start.
    class NthDay { public int N; public DayOfWeek Day; }                               // "2TU": the 2nd Tuesday; N = 0: every Tuesday
    static int[] Numbers(Dictionary<string, string> r, string key) {
        List<int> o = new List<int>(); string v; int n;
        if (r.TryGetValue(key, out v)) foreach (string s in v.Split(',')) if (int.TryParse(s, System.Globalization.NumberStyles.AllowLeadingSign, Inv, out n)) o.Add(n);
        return o.ToArray();
    }
    static bool WeekDay(string s, out DayOfWeek day) { int i = Array.IndexOf(new string[] { "SU", "MO", "TU", "WE", "TH", "FR", "SA" }, s.Trim().ToUpperInvariant()); day = (DayOfWeek)Math.Max(0, i); return i >= 0; }
    static bool Has(int[] a, int n) { return Array.IndexOf(a, n) >= 0; }
    // Is this one of the wanted weekdays? nth / fromEnd: the how-manieth of its kind in the month (or year), counted from the start and from the end.
    static bool Wanted(List<NthDay> days, DateTime d, int nth, int fromEnd) {
        foreach (NthDay w in days) if (w.Day == d.DayOfWeek && (w.N == 0 || w.N == nth || w.N == -fromEnd)) return true;
        return false;
    }
    static void AddMonth(List<DateTime> set, int year, int month, int startDay, List<NthDay> days, int[] monthDays) {
        int len = DateTime.DaysInMonth(year, month);
        for (int d = 1; d <= len; d++) {
            DateTime day = new DateTime(year, month, d);
            bool ok = monthDays.Length > 0 ? Has(monthDays, d) || Has(monthDays, d - len - 1) : days.Count > 0 || d == startDay;
            if (ok && (days.Count == 0 || Wanted(days, day, (d - 1) / 7 + 1, (len - d) / 7 + 1))) set.Add(day);
        }
    }
    public static List<DateTime> Repeats(DateTime start, string rule, DateTime first, DateTime last) {
        Dictionary<string, string> r = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase); List<DateTime> o = new List<DateTime>();
        foreach (string s in rule.Split(';')) { int i = s.IndexOf('='); if (i > 0) r[s.Substring(0, i).Trim()] = s.Substring(i + 1).Trim(); }
        string freq; if (!r.TryGetValue("FREQ", out freq)) freq = "";
        freq = freq.ToUpperInvariant();
        int[] numbers = Numbers(r, "INTERVAL"), months = Numbers(r, "BYMONTH"), monthDays = Numbers(r, "BYMONTHDAY"), pick = Numbers(r, "BYSETPOS");
        int every = numbers.Length > 0 ? Math.Max(1, numbers[0]) : 1; numbers = Numbers(r, "COUNT"); int count = numbers.Length > 0 ? numbers[0] : 0, n = 0;
        List<NthDay> days = new List<NthDay>(); string v; DayOfWeek wd;
        if (r.TryGetValue("BYDAY", out v)) foreach (string s in v.Split(',')) {
            string t = s.Trim(); if (t.Length < 2 || !WeekDay(t.Substring(t.Length - 2), out wd)) continue;
            NthDay w = new NthDay(); w.Day = wd; int.TryParse(t.Substring(0, t.Length - 2), System.Globalization.NumberStyles.AllowLeadingSign, Inv, out w.N); days.Add(w);
        }
        DayOfWeek weekStart = DayOfWeek.Monday; if (r.TryGetValue("WKST", out v) && WeekDay(v, out wd)) weekStart = wd;
        DateTime week = start.Date.AddDays(-(((int)start.DayOfWeek - (int)weekStart + 7) % 7));
        // every few hours, week numbers, day numbers: hardly ever used for meetings, so just the first one
        if (Array.IndexOf(new string[] { "DAILY", "WEEKLY", "MONTHLY", "YEARLY" }, freq) < 0 || r.ContainsKey("BYWEEKNO") || r.ContainsKey("BYYEARDAY")) { o.Add(start); return o; }
        for (long k = 0; k < 60000; k++) {
            List<DateTime> set = new List<DateTime>(); DateTime from;                  // the days in this day, week, month or year
            if (freq == "DAILY") {
                if (k * every > 3000000) break;
                from = start.Date.AddDays(k * every); int len = DateTime.DaysInMonth(from.Year, from.Month);
                if ((months.Length == 0 || Has(months, from.Month)) && (monthDays.Length == 0 || Has(monthDays, from.Day) || Has(monthDays, from.Day - len - 1)) && (days.Count == 0 || Wanted(days, from, 0, 0))) set.Add(from);
            } else if (freq == "WEEKLY") {
                if (k * every > 400000) break;
                from = week.AddDays(7 * k * every);
                for (int i = 0; i < 7; i++) { DateTime d = from.AddDays(i); if ((days.Count == 0 ? d.DayOfWeek == start.DayOfWeek : Wanted(days, d, 0, 0)) && (months.Length == 0 || Has(months, d.Month))) set.Add(d); }
            } else if (freq == "MONTHLY") {
                long m = start.Month - 1 + k * every; if (start.Year + m / 12 > 9000) break;
                from = new DateTime((int)(start.Year + m / 12), (int)(m % 12) + 1, 1);
                if (months.Length == 0 || Has(months, from.Month)) AddMonth(set, from.Year, from.Month, start.Day, days, monthDays);
            } else {
                if (start.Year + k * every > 9000) break;
                from = new DateTime((int)(start.Year + k * every), 1, 1);
                if (months.Length == 0 && days.Count > 0 && monthDays.Length == 0) {   // "the 20th Monday of the year", or every Monday
                    int len = DateTime.IsLeapYear(from.Year) ? 366 : 365;
                    for (int d = 0; d < len; d++) if (Wanted(days, from.AddDays(d), d / 7 + 1, (len - 1 - d) / 7 + 1)) set.Add(from.AddDays(d));
                } else for (int m = 1; m <= 12; m++) if (months.Length > 0 ? Has(months, m) : monthDays.Length > 0 || m == start.Month) AddMonth(set, from.Year, m, start.Day, days, monthDays);
            }
            if (from > last) break;
            for (int i = 0; i < set.Count; i++) {
                if (pick.Length > 0 && !Has(pick, i + 1) && !Has(pick, i - set.Count)) continue;     // "the first of them", "the last of them"
                DateTime at = set[i].Add(start.TimeOfDay);
                if (at < start) continue;
                if (at > last) return o;
                n++; if (at >= first) o.Add(at);
                if (count > 0 && n >= count) return o;
            }
        }
        return o;
    }
}
// The logo as a live control, so its parts can hop (head first, then the tail, then the dot).
public class LogoControl : Control {
    public Color C1 = Color.Orange, C2 = Color.DarkOrange;
    public float HeadDy = 0f, TailDy = 0f, DotDy = 0f;
    public LogoControl() {
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
        BackColor = Color.Transparent;
    }
    protected override void OnPaint(PaintEventArgs e) { Mark.Draw(e.Graphics, Math.Min(Width, Height), C1, C2, HeadDy, TailDy, DotDy); }
}

// Tinop's own sound effects, synthesised so they need no extra files: clock tick/tock, a soft pop for
// buttons, a whoosh, four different chimes (so it never sounds the same), a heads-up ding, a "back on" bell
// and a completion arpeggio.
public static class Sfx {
    const int R = 44100;
    // A copy of one of our 16-bit mono WAV files with its samples scaled by v (0..1), for players without a volume control.
    public static byte[] Scale(byte[] wav, double v) {
        byte[] o = (byte[])wav.Clone();
        for (int i = 44; i + 1 < o.Length; i += 2) {
            int s = (int)Math.Round((short)(o[i] | (o[i + 1] << 8)) * v);
            s = Math.Max(-32767, Math.Min(32767, s));
            o[i] = (byte)(s & 0xFF); o[i + 1] = (byte)((s >> 8) & 0xFF);
        }
        return o;
    }
    static Random rnd = new Random(11);
    static float[] Buf(double sec) { return new float[(int)(sec * R)]; }
    static void Bell(float[] b, double start, double f, double dur, double amp) {
        int s0 = (int)(start * R), n = (int)(dur * R);
        double[] h = { 1.0, 2.0, 2.76, 5.4 }, ha = { 1.0, 0.42, 0.22, 0.07 }, hd = { 1.0, 0.6, 0.4, 0.18 };
        for (int i = 0; i < n && s0 + i < b.Length; i++) {
            double t = (double)i / R, v = 0;
            for (int k = 0; k < h.Length; k++) v += ha[k] * Math.Sin(2 * Math.PI * f * h[k] * t) * Math.Exp(-t / (dur * 0.33 * hd[k]));
            b[s0 + i] += (float)(amp * Math.Min(1.0, t / 0.004) * v);
        }
    }
    static void Click(float[] b, double f, double decay, double amp) {
        int n = Math.Min(b.Length, (int)(decay * 10 * R));
        for (int i = 0; i < n; i++) {
            double t = (double)i / R, env = Math.Exp(-t / decay), nz = rnd.NextDouble() * 2 - 1;
            b[i] += (float)(amp * env * (0.6 * Math.Sin(2 * Math.PI * f * t) + 0.4 * nz * Math.Exp(-t / (decay * 0.35))));
        }
    }
    static float[] Whoosh(double dur) {
        float[] b = Buf(dur); double lp = 0, lp2 = 0;
        for (int i = 0; i < b.Length; i++) {
            double p = (double)i / b.Length, cut = 0.015 + 0.22 * Math.Sin(Math.PI * p), nz = rnd.NextDouble() * 2 - 1;
            lp += cut * (nz - lp); lp2 += cut * (lp - lp2);
            b[i] = (float)(lp2 * Math.Pow(Math.Sin(Math.PI * p), 1.6));
        }
        return b;
    }
    // a hollow wooden knock: two partials that die away fast
    static float[] Wood(double f) {
        float[] b = Buf(0.12);
        for (int i = 0; i < b.Length; i++) {
            double t = (double)i / R;
            b[i] = (float)((Math.Sin(2 * Math.PI * f * t) + 0.45 * Math.Sin(2 * Math.PI * f * 2.52 * t) * Math.Exp(-t / 0.008))
                   * Math.Exp(-t / 0.022) * Math.Min(1, t / 0.0008));
        }
        return b;
    }
    // a calm "lub-dub", one per second
    static float[] Heart() {
        float[] b = Buf(0.6);
        double[] at = { 0.0, 0.26 }, amp = { 1.0, 0.65 };
        for (int k = 0; k < 2; k++) {
            int s0 = (int)(at[k] * R);
            for (int i = 0; i < (int)(0.16 * R) && s0 + i < b.Length; i++) {
                double t = (double)i / R, env = Math.Sin(Math.PI * Math.Min(1, t / 0.16)) * Math.Exp(-t / 0.06);
                b[s0 + i] += (float)(amp[k] * env * (Math.Sin(2 * Math.PI * 58 * t) + 0.5 * Math.Sin(2 * Math.PI * 116 * t)));
            }
        }
        return b;
    }
    // a water drop: a quick upward "bloop"
    static float[] Drip() {
        float[] b = Buf(0.22); double ph = 0;
        for (int i = 0; i < b.Length; i++) {
            double t = (double)i / R, f = Math.Min(1900, 520 * Math.Exp(t / 0.028));
            ph += 2 * Math.PI * f / R;
            b[i] = (float)(Math.Sin(ph) * Math.Exp(-t / 0.045) * Math.Min(1, t / 0.002));
        }
        return b;
    }
    // a soft, round pulse
    static float[] Soft() {
        float[] b = Buf(0.25);
        for (int i = 0; i < b.Length; i++) {
            double t = (double)i / R;
            b[i] = (float)((Math.Sin(2 * Math.PI * 523.3 * t) + 0.25 * Math.Sin(2 * Math.PI * 1046.5 * t)) * Math.Exp(-t / 0.07) * Math.Min(1, t / 0.006));
        }
        return b;
    }
    static float[] Pop() {
        float[] b = Buf(0.09); double ph = 0;
        for (int i = 0; i < b.Length; i++) {
            double t = (double)i / R, f = 880 - 420 * Math.Min(1, t / 0.05);
            ph += 2 * Math.PI * f / R; b[i] = (float)(Math.Sin(ph) * Math.Exp(-t / 0.018) * Math.Min(1, t / 0.002));
        }
        return b;
    }
    static byte[] Wav(float[] b, double peak) {
        double m = 1e-6; foreach (float x in b) m = Math.Max(m, Math.Abs(x));
        double g = peak / m;
        using (MemoryStream ms = new MemoryStream())
        using (BinaryWriter w = new BinaryWriter(ms)) {
            int bytes = b.Length * 2;
            w.Write(new char[] { 'R', 'I', 'F', 'F' }); w.Write(36 + bytes); w.Write(new char[] { 'W', 'A', 'V', 'E' });
            w.Write(new char[] { 'f', 'm', 't', ' ' }); w.Write(16); w.Write((short)1); w.Write((short)1);
            w.Write(R); w.Write(R * 2); w.Write((short)2); w.Write((short)16);
            w.Write(new char[] { 'd', 'a', 't', 'a' }); w.Write(bytes);
            int fade = Math.Min(b.Length / 4, R / 200);
            for (int i = 0; i < b.Length; i++) {
                double v = b[i] * g;
                if (i > b.Length - fade) v *= (double)(b.Length - i) / fade;   // no click at the end
                w.Write((short)Math.Max(-32767, Math.Min(32767, v * 32767)));
            }
            w.Flush(); return ms.ToArray();
        }
    }
    static void Save(string dir, string name, float[] b, double peak) { File.WriteAllBytes(Path.Combine(dir, name + ".wav"), Wav(b, peak)); }
    public static void WriteAll(string dir) {
        Directory.CreateDirectory(dir);
        float[] b;
        b = Buf(0.07); Click(b, 2900, 0.0022, 1); Save(dir, "tick", b, 0.55);
        b = Buf(0.08); Click(b, 1850, 0.003, 1); Save(dir, "tock", b, 0.5);
        // other countdown sounds you can choose in Settings
        Save(dir, "wood1", Wood(880), 0.5); Save(dir, "wood2", Wood(660), 0.5);
        Save(dir, "heart", Heart(), 0.6);
        Save(dir, "drip", Drip(), 0.45);
        b = Buf(0.06); Click(b, 1600, 0.0018, 1); Save(dir, "metro", b, 0.45);
        b = Buf(0.07); Click(b, 2500, 0.0024, 1); Save(dir, "metroA", b, 0.55);
        Save(dir, "soft", Soft(), 0.35);
        Save(dir, "pop", Pop(), 0.4);
        Save(dir, "whoosh", Whoosh(0.75), 0.55);
        double[][] tunes = {
            new double[] { 659.3, 784.0, 1046.5 },
            new double[] { 1046.5, 880.0, 698.5, 1046.5 },
            new double[] { 784.0, 1174.7, 784.0 },
            new double[] { 880.0, 1108.7, 1318.5 } };
        for (int t = 0; t < tunes.Length; t++) {
            b = Buf(2.0);
            for (int i = 0; i < tunes[t].Length; i++) Bell(b, 0.05 + i * 0.17, tunes[t][i], 1.5, 1.0);
            Save(dir, "chime" + (t + 1), b, 0.75);
        }
        b = Buf(1.1); Bell(b, 0.02, 880, 1.0, 1); Save(dir, "ding", b, 0.45);
        b = Buf(1.6); Bell(b, 0.02, 784, 1.3, 1); Bell(b, 0.2, 1046.5, 1.3, 1); Save(dir, "backon", b, 0.6);
        b = Buf(1.8); double[] arp = { 523.3, 659.3, 784.0, 1046.5 };
        for (int i = 0; i < arp.Length; i++) Bell(b, 0.02 + i * 0.09, arp[i], i == 3 ? 1.6 : 0.8, i == 3 ? 1.1 : 0.8);
        Save(dir, "done", b, 0.75);
    }
}
"@
Add-Type -TypeDefinition $nativeCode -ReferencedAssemblies System.Windows.Forms, System.Drawing
