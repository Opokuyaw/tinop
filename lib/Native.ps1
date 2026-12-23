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
