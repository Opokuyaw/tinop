# Tinop - BreakScreen.ps1
# The full-screen break (WPF) with its animations, and the animation loop for the small windows.
# Loaded by Tinop.ps1 (which lists the order); uses everything loaded before it.

# ---------------------------------------------------------------- full-screen break
# The main screen's break is a WPF window, so the moving light, particles, glow and confetti are drawn
# by the graphics card and stay smooth. Every monitor gets one (or, if you choose, the others are just dimmed).
function ConvertTo-Wpf($c, [int]$a = 255) { [System.Windows.Media.Color]::FromArgb([byte]$a, $c.R, $c.G, $c.B) }
function ConvertTo-Hex($c) { '#{0:X2}{1:X2}{2:X2}' -f $c.R, $c.G, $c.B }

$script:WpfCode = @'
using System;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Shapes;

// Builds and drives the animated parts of Tinop's break screen. Doing this in compiled code (instead of
// PowerShell) keeps the screen quick to open; WPF then runs the animations on the graphics card.
public static class BreakFx {
    static readonly Random rnd = new Random();
    // Less motion (Tinop's setting, or Windows' animation effects off): nothing drifts, hops, bursts or bobs.
    public static bool Still;
    static Duration Ms(double ms) { return new Duration(TimeSpan.FromMilliseconds(ms)); }
    public static DoubleAnimation Anim(double from, double to, double ms, int ease) {
        DoubleAnimation a = new DoubleAnimation(from, to, Ms(ms));
        if (ease != 0) { CubicEase e = new CubicEase(); e.EasingMode = ease == 1 ? EasingMode.EaseOut : ease == 2 ? EasingMode.EaseIn : EasingMode.EaseInOut; a.EasingFunction = e; }
        return a;
    }
    static DoubleAnimation Loop(double from, double to, double ms, double startAt) {
        DoubleAnimation a = Anim(from, to, ms, 3);
        a.AutoReverse = true; a.RepeatBehavior = RepeatBehavior.Forever; a.BeginTime = TimeSpan.FromMilliseconds(-startAt);
        return a;
    }

    // Animations that repeat forever keep WPF drawing 60 times a second even after their window has closed,
    // so every one is noted here and StopAll() ends them when the break screen goes away.
    static readonly List<KeyValuePair<IAnimatable, DependencyProperty>> forever = new List<KeyValuePair<IAnimatable, DependencyProperty>>();
    static void Forever(IAnimatable target, DependencyProperty dp, AnimationTimeline a) {
        if (Still) return;
        target.BeginAnimation(dp, a);
        forever.Add(new KeyValuePair<IAnimatable, DependencyProperty>(target, dp));
    }
    public static int Running { get { return forever.Count; } }
    public static int StopAll() {
        int n = forever.Count;
        foreach (KeyValuePair<IAnimatable, DependencyProperty> p in forever) { try { p.Key.BeginAnimation(p.Value, null); } catch { } }
        forever.Clear();
        return n;
    }

    // three huge soft glows drifting slowly across the screen
    public static void Aurora(Canvas c, double W, double H, Color[] cols) {
        double[][] spots = { new double[] { 0.62, 0.30, 0.25 }, new double[] { 0.55, 0.75, 0.65 }, new double[] { 0.70, 0.50, 1.05 } };
        for (int i = 0; i < spots.Length; i++) {
            Color col = cols[i % cols.Length];
            double size = Math.Max(W, H) * spots[i][0];
            Ellipse e = new Ellipse(); e.Width = size; e.Height = size;
            RadialGradientBrush rg = new RadialGradientBrush();
            rg.GradientStops.Add(new GradientStop(Color.FromArgb(110, col.R, col.G, col.B), 0));
            rg.GradientStops.Add(new GradientStop(Color.FromArgb(40, col.R, col.G, col.B), 0.45));
            rg.GradientStops.Add(new GradientStop(Color.FromArgb(0, col.R, col.G, col.B), 1));
            rg.Freeze(); e.Fill = rg;
            e.CacheMode = new BitmapCache(0.25);
            Canvas.SetLeft(e, W * spots[i][1] - size / 2); Canvas.SetTop(e, H * spots[i][2] - size / 2);
            TranslateTransform tt = new TranslateTransform(); e.RenderTransform = tt;
            double sx = W * (0.12 + rnd.NextDouble() * 0.1), sy = H * (0.12 + rnd.NextDouble() * 0.1);
            Forever(tt, TranslateTransform.XProperty, Loop(-sx, sx, 17000 + rnd.Next(9000), rnd.Next(15000)));
            Forever(tt, TranslateTransform.YProperty, Loop(-sy, sy, 19000 + rnd.Next(9000), rnd.Next(15000)));
            c.Children.Add(e);
        }
    }

    // small soft particles drifting upward, twinkling as they go
    public static void Motes(Canvas c, double W, double H, Color tint, int n) {
        if (Still) return;
        SolidColorBrush white = new SolidColorBrush(Colors.White); white.Freeze();
        SolidColorBrush tinted = new SolidColorBrush(tint); tinted.Freeze();
        for (int i = 0; i < n; i++) {
            double d = 2 + rnd.NextDouble() * 4.5;
            Ellipse m = new Ellipse(); m.Width = d; m.Height = d; m.Fill = rnd.NextDouble() < 0.5 ? white : tinted;
            Canvas.SetLeft(m, rnd.NextDouble() * W);
            TranslateTransform tt = new TranslateTransform(); m.RenderTransform = tt;
            double dur = 16000 + rnd.Next(18000);
            DoubleAnimation up = Anim(H + 20, -20, dur, 0);
            up.RepeatBehavior = RepeatBehavior.Forever; up.BeginTime = TimeSpan.FromMilliseconds(-rnd.Next((int)dur));
            Forever(tt, TranslateTransform.YProperty, up);
            Forever(tt, TranslateTransform.XProperty, Loop(-14, 14, 2500 + rnd.Next(3500), rnd.Next(3000)));
            Forever(m, UIElement.OpacityProperty, Loop(0.15, 0.65, 1800 + rnd.Next(2600), rnd.Next(4000)));
            c.Children.Add(m);
        }
    }

    // 60 tick marks around the ring (centre 170,170)
    public static Line[] Ticks(Canvas c) {
        Line[] lines = new Line[60];
        for (int i = 0; i < 60; i++) {
            double ang = (i * 6 - 90) * Math.PI / 180;
            bool major = i % 5 == 0;
            double r1 = 143, r2 = major ? 157 : 151;
            Line ln = new Line();
            ln.X1 = 170 + Math.Cos(ang) * r1; ln.Y1 = 170 + Math.Sin(ang) * r1;
            ln.X2 = 170 + Math.Cos(ang) * r2; ln.Y2 = 170 + Math.Sin(ang) * r2;
            ln.StrokeThickness = major ? 3 : 2;
            ln.StrokeStartLineCap = PenLineCap.Round; ln.StrokeEndLineCap = PenLineCap.Round;
            c.Children.Add(ln); lines[i] = ln;
        }
        return lines;
    }

    // moves the progress arc, its glowing head and the lit ticks to fraction v (0..1); returns lit count
    public static int SetRing(Path arc, Path glow, FrameworkElement head, Line[] ticks, Brush on, Brush offMajor, Brush off, double v, int litBefore) {
        v = Math.Max(0, Math.Min(1, v));
        double ang = 2 * Math.PI * v;
        double x = 170 + 130 * Math.Sin(ang), y = 170 - 130 * Math.Cos(ang);
        Geometry geo = null;
        if (v > 0.0005) {
            if (v >= 0.9995) { x = 169.99; y = 40; }
            PathFigure f = new PathFigure(); f.StartPoint = new Point(170, 40);
            f.Segments.Add(new ArcSegment(new Point(x, y), new Size(130, 130), 0, v > 0.5, SweepDirection.Clockwise, true));
            PathGeometry pg = new PathGeometry(); pg.Figures.Add(f); pg.Freeze(); geo = pg;
        }
        arc.Data = geo; glow.Data = geo;
        Canvas.SetLeft(head, x - head.Width / 2); Canvas.SetTop(head, y - head.Height / 2);
        int lit = (int)Math.Floor(v * 60 + 0.5);
        if (lit != litBefore) for (int i = 0; i < 60; i++) ticks[i].Stroke = i < lit ? on : (i % 5 == 0 ? offMajor : off);
        return lit;
    }

    // grows for 4 s (breathe in), shrinks for 4 s (breathe out)
    public static void Breath(ScaleTransform s) {
        Forever(s, ScaleTransform.ScaleXProperty, Loop(0.78, 1.0, 4000, 0));
        Forever(s, ScaleTransform.ScaleYProperty, Loop(0.78, 1.0, 4000, 0));
    }

    // the logo hops every 4.5 s: head first, then the tail, then the dot
    public static void Hop(TranslateTransform[] parts, double firstDelayMs) {
        for (int k = 0; k < parts.Length; k++) {
            DoubleAnimationUsingKeyFrames ka = new DoubleAnimationUsingKeyFrames();
            ka.Duration = Ms(4500); ka.RepeatBehavior = RepeatBehavior.Forever;
            ka.BeginTime = TimeSpan.FromMilliseconds(firstDelayMs + k * 90);
            ka.KeyFrames.Add(new EasingDoubleKeyFrame(0, KeyTime.FromTimeSpan(TimeSpan.Zero)));
            SineEase up = new SineEase(); up.EasingMode = EasingMode.EaseOut;
            ka.KeyFrames.Add(new EasingDoubleKeyFrame(-6, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(260)), up));
            BounceEase down = new BounceEase(); down.Bounces = 1; down.Bounciness = 4; down.EasingMode = EasingMode.EaseOut;
            ka.KeyFrames.Add(new EasingDoubleKeyFrame(0, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(560)), down));
            Forever(parts[k], TranslateTransform.YProperty, ka);
        }
    }

    // the window fades in, the light glows up, and each line of content rises into place in turn
    public static void Entrance(UIElement root, UIElement aurora, Panel content) {
        root.BeginAnimation(UIElement.OpacityProperty, Anim(0, 1, 450, 1));
        aurora.BeginAnimation(UIElement.OpacityProperty, Anim(0, 1, 1600, 1));
        int i = 0;
        if (Still) return;                                   // (just the fade in)
        foreach (UIElement el in content.Children) {
            TranslateTransform tt = new TranslateTransform(); el.RenderTransform = tt;
            DoubleAnimation a = Anim(26, 0, 700, 1); a.BeginTime = TimeSpan.FromMilliseconds(150 + i * 80);
            DoubleAnimation o = Anim(0, 1, 600, 1); o.BeginTime = TimeSpan.FromMilliseconds(150 + i * 80);
            el.Opacity = 0;
            tt.BeginAnimation(TranslateTransform.YProperty, a);
            el.BeginAnimation(UIElement.OpacityProperty, o);
            i++;
        }
    }

    public static void Pulse(ScaleTransform s) {
        if (Still) return;
        s.BeginAnimation(ScaleTransform.ScaleXProperty, Anim(1.06, 1, 380, 1));
        s.BeginAnimation(ScaleTransform.ScaleYProperty, Anim(1.06, 1, 380, 1));
    }

    public static void Fade(UIElement e, double from, double to, double ms, double delayMs) {
        DoubleAnimation a = Anim(from, to, ms, to > from ? 1 : 2); a.BeginTime = TimeSpan.FromMilliseconds(delayMs);
        e.BeginAnimation(UIElement.OpacityProperty, a);
    }

    public static void DrawCheck(Shape check) {
        check.Opacity = 1;
        DoubleAnimation d = Anim(12, 0, 650, 1); d.BeginTime = TimeSpan.FromMilliseconds(150);
        check.BeginAnimation(Shape.StrokeDashOffsetProperty, d);
    }

    // ---- the figure that shows the move: a stick figure whose joints turn between a few poses.
    // A pose: lean, body up/down, head tilt, then the angles of the left arm (upper, lower), right arm, left leg
    // (upper, lower) and right leg. Degrees; 0 hangs straight down; positive turns clockwise on screen, so the
    // limbs on the left of the screen go outwards with positive angles and those on the right with negative.
    static readonly double[] N = { 0, 0, 0, 20, 0, -20, 0, 9, 0, -9, 0 };
    static double[] P(params double[] v) { return v; }
    static double[] With(double[] b, params double[] pairs) { double[] r = (double[])b.Clone(); for (int i = 0; i + 1 < pairs.Length; i += 2) r[(int)pairs[i]] = pairs[i + 1]; return r; }
    public static string[] Moves = { "reach", "march", "roll", "calf", "squat", "open", "twist", "lunge", "shake", "tilt", "wall", "lean", "balance", "look", "stand" };
    static double[][] MovePoses(string move, out double stepMs) {
        stepMs = 1400;
        switch (move) {
            case "reach":   return new[] { N, P(0, -5, 0, 152, 5, -152, -5, 7, 0, -7, 0) };
            case "march":   stepMs = 450; return new[] { P(0, -2, 0, 40, 60, -20, 0, 32, -60, -9, 0), P(0, -2, 0, 20, 0, -40, -60, 9, 0, -32, 60) };
            case "roll":    stepMs = 700; return new[] { With(N, 3, 22, 4, 12, 5, -22, 6, -12), With(N, 1, -3, 3, 6, 4, -6, 5, -6, 6, 6) };
            case "calf":    stepMs = 900; return new[] { N, With(N, 1, -7) };
            case "squat":   stepMs = 1300; return new[] { N, P(0, 13, 0, 85, 0, -85, 0, 50, -80, -50, 80) };
            case "open":    stepMs = 1600; return new[] { With(N, 3, 25, 4, -30, 5, -25, 6, 30), With(N, 1, -1, 3, 42, 4, -62, 5, -42, 6, 62) };
            case "twist":   stepMs = 1100; return new[] { With(N, 0, 4, 3, 90, 4, 0, 5, -60, 6, -60), With(N, 0, -4, 3, 60, 4, 60, 5, -90, 6, 0) };
            case "lunge":   stepMs = 1400; return new[] { P(0, 3, 0, 20, 0, -20, 0, 25, -20, -25, 20), P(0, 5.5, 0, 24, 0, -24, 0, 35, -45, -35, 45) };
            case "shake":   stepMs = 180; return new[] { With(N, 3, 30, 4, 25, 5, -30, 6, -25), With(N, 3, 26, 4, -20, 5, -26, 6, 20) };
            case "tilt":    stepMs = 1500; return new[] { With(N, 2, -20), With(N, 2, 20) };
            case "lean":    stepMs = 2000; return new[] { With(N, 3, 25, 4, -70, 5, -25, 6, 70), With(N, 1, -1.5, 2, -4, 3, 27, 4, -72, 5, -27, 6, 72) };
            case "balance": stepMs = 1200; return new[] { P(0, 0, 0, 80, 0, -80, 0, 4, 0, -40, 80), P(3, 0, 0, 75, 5, -85, -5, 4, 0, -38, 78) };
            case "look":    stepMs = 1800; return new[] { With(N, 2, -5, 5, -140, 6, -128), With(N, 2, 5, 5, -140, 6, -128) };
            default:        stepMs = 2000; return new[] { N, With(N, 1, -1.5, 3, 16, 5, -16) };   // wall, stand: standing tall, breathing
        }
    }
    static Canvas Limb(Canvas parent, double x, double y, double len, Brush b, double w, out RotateTransform rt) {
        Canvas c = new Canvas(); Canvas.SetLeft(c, x); Canvas.SetTop(c, y);
        rt = new RotateTransform(0); c.RenderTransform = rt;        // turns about the joint (the canvas's corner)
        Line ln = new Line(); ln.X2 = 0; ln.Y2 = len; ln.Stroke = b; ln.StrokeThickness = w;
        ln.StrokeStartLineCap = PenLineCap.Round; ln.StrokeEndLineCap = PenLineCap.Round;
        c.Children.Add(ln); parent.Children.Add(c);
        return c;
    }
    // Draws the figure for a move into a 120 x 160 canvas. still: one clear pose, no movement.
    public static void Figure(Canvas c, string move, Color body, Color head, bool still) {
        c.Children.Clear();
        SolidColorBrush b = new SolidColorBrush(body); b.Freeze();
        SolidColorBrush hb = new SolidColorBrush(head); hb.Freeze();
        const double W = 7;
        Ellipse ground = new Ellipse(); ground.Width = 70; ground.Height = 10; Canvas.SetLeft(ground, 25); Canvas.SetTop(ground, 147);
        RadialGradientBrush gb = new RadialGradientBrush(); gb.GradientStops.Add(new GradientStop(Color.FromArgb(90, head.R, head.G, head.B), 0));
        gb.GradientStops.Add(new GradientStop(Color.FromArgb(0, head.R, head.G, head.B), 1)); gb.Freeze(); ground.Fill = gb;
        c.Children.Add(ground);
        Canvas bodyC = new Canvas(); Canvas.SetLeft(bodyC, 60); Canvas.SetTop(bodyC, 94);
        TranslateTransform bodyT = new TranslateTransform(); bodyC.RenderTransform = bodyT;
        c.Children.Add(bodyC);
        RotateTransform[] r = new RotateTransform[11];
        Canvas legL = Limb(bodyC, -4, 0, 28, b, W, out r[7]); Limb(legL, 0, 28, 28, b, W, out r[8]);
        Canvas legR = Limb(bodyC, 4, 0, 28, b, W, out r[9]);  Limb(legR, 0, 28, 28, b, W, out r[10]);
        Canvas torso = new Canvas(); RotateTransform lean = new RotateTransform(0); torso.RenderTransform = lean; bodyC.Children.Add(torso);
        Line spine = new Line(); spine.Y2 = -36; spine.Stroke = b; spine.StrokeThickness = W; spine.StrokeStartLineCap = PenLineCap.Round; spine.StrokeEndLineCap = PenLineCap.Round;
        torso.Children.Add(spine);
        Canvas headC = new Canvas(); Canvas.SetTop(headC, -38); RotateTransform tilt = new RotateTransform(0); headC.RenderTransform = tilt; torso.Children.Add(headC);
        Ellipse hd = new Ellipse(); hd.Width = 22; hd.Height = 22; hd.Fill = hb; Canvas.SetLeft(hd, -11); Canvas.SetTop(hd, -25); headC.Children.Add(hd);
        Canvas armL = Limb(torso, 0, -34, 24, b, W, out r[3]); Limb(armL, 0, 24, 22, b, W, out r[4]);
        Canvas armR = Limb(torso, 0, -34, 24, b, W, out r[5]); Limb(armR, 0, 24, 22, b, W, out r[6]);
        double step; double[][] poses = MovePoses(move, out step);
        for (int k = 0; k < 11; k++) {
            DependencyProperty dp = k == 1 ? TranslateTransform.YProperty : RotateTransform.AngleProperty;
            Animatable target = k == 0 ? (Animatable)lean : k == 1 ? (Animatable)bodyT : k == 2 ? (Animatable)tilt : (Animatable)r[k];
            double settle = poses[poses.Length > 1 ? 1 : 0][k];
            if (still || poses.Length < 2) { target.SetValue(dp, settle); continue; }
            DoubleAnimationUsingKeyFrames ka = new DoubleAnimationUsingKeyFrames();
            ka.Duration = Ms(step * poses.Length); ka.RepeatBehavior = RepeatBehavior.Forever;
            for (int i = 0; i <= poses.Length; i++) {
                SineEase e = new SineEase(); e.EasingMode = EasingMode.EaseInOut;
                ka.KeyFrames.Add(new EasingDoubleKeyFrame(poses[i % poses.Length][k], KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(step * i)), e));
            }
            Forever((IAnimatable)target, dp, ka);
        }
    }

    // confetti bursting out of a point, arcing up and falling away
    public static void Confetti(Canvas c, Point at, Color[] cols) {
        if (Still) return;
        for (int i = 0; i < 70; i++) {
            Rectangle r = new Rectangle();
            r.Width = 6 + rnd.NextDouble() * 6; r.Height = 4 + rnd.NextDouble() * 8; r.RadiusX = 1.5; r.RadiusY = 1.5;
            r.Fill = new SolidColorBrush(cols[rnd.Next(cols.Length)]);
            Canvas.SetLeft(r, at.X); Canvas.SetTop(r, at.Y);
            RotateTransform rot = new RotateTransform(); TranslateTransform tt = new TranslateTransform();
            TransformGroup tg = new TransformGroup(); tg.Children.Add(rot); tg.Children.Add(tt); r.RenderTransform = tg;
            double ang = rnd.NextDouble() * 2 * Math.PI, dist = 160 + rnd.NextDouble() * 360;
            double dx = Math.Cos(ang) * dist, peak = Math.Sin(ang) * dist * 0.7 - 120 - rnd.NextDouble() * 120;
            double dur = 1300 + rnd.Next(700);
            tt.BeginAnimation(TranslateTransform.XProperty, Anim(0, dx, dur, 1));
            DoubleAnimationUsingKeyFrames ky = new DoubleAnimationUsingKeyFrames(); ky.Duration = Ms(dur);
            QuadraticEase eo = new QuadraticEase(); eo.EasingMode = EasingMode.EaseOut;
            QuadraticEase ei = new QuadraticEase(); ei.EasingMode = EasingMode.EaseIn;
            ky.KeyFrames.Add(new EasingDoubleKeyFrame(peak, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(dur * 0.35)), eo));
            ky.KeyFrames.Add(new EasingDoubleKeyFrame(peak + 380, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(dur)), ei));
            tt.BeginAnimation(TranslateTransform.YProperty, ky);
            rot.BeginAnimation(RotateTransform.AngleProperty, Anim(0, (rnd.Next(2) == 0 ? -1 : 1) * (300 + rnd.Next(500)), dur, 0));
            DoubleAnimation fade = Anim(1, 0, dur * 0.4, 0); fade.BeginTime = TimeSpan.FromMilliseconds(dur * 0.6);
            r.BeginAnimation(UIElement.OpacityProperty, fade);
            c.Children.Add(r);
        }
    }
}

'@

$script:BreakXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        WindowStyle="None" ResizeMode="NoResize" Topmost="True" ShowInTaskbar="False"
        Background="__BG__" Title="Tinop" UseLayoutRounding="True" FontFamily="__FONT__, Segoe UI">
  <Window.Resources>
    <Style x:Key="Btn" TargetType="Button">
      <Setter Property="Foreground" Value="#ECEEF2"/>
      <Setter Property="Background" Value="#2A2E38"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FontSize" Value="15"/>
      <Setter Property="Padding" Value="22,11"/>
      <Setter Property="Margin" Value="6"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="RenderTransformOrigin" Value="0.5,0.5"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="14" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.82"/></Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter Property="RenderTransform"><Setter.Value><ScaleTransform ScaleX="0.95" ScaleY="0.95"/></Setter.Value></Setter>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.35"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Link" TargetType="Button" BasedOn="{StaticResource Btn}">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#969CA8"/>
      <Setter Property="FontWeight" Value="Normal"/>
      <Style.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#ECEEF2"/></Trigger></Style.Triggers>
    </Style>
  </Window.Resources>
  <Grid x:Name="Root" ClipToBounds="True" Opacity="0">
    <Canvas x:Name="Aurora" IsHitTestVisible="False" Opacity="0"/>
    <Canvas x:Name="Motes" IsHitTestVisible="False"/>
    <StackPanel x:Name="Content" VerticalAlignment="Center" HorizontalAlignment="Center">
      <Viewbox Width="64" Height="64" Margin="0,0,0,14">
        <Canvas Width="64" Height="64">
          <Rectangle Width="64" Height="64" RadiusX="16" RadiusY="16">
            <Rectangle.Fill><LinearGradientBrush StartPoint="1,0" EndPoint="0,1"><GradientStop Color="#0B1660" Offset="0"/><GradientStop Color="#120D24" Offset="1"/></LinearGradientBrush></Rectangle.Fill>
          </Rectangle>
          <Ellipse Canvas.Left="10" Canvas.Top="10" Width="44" Height="44">
            <Ellipse.Fill><RadialGradientBrush><GradientStop Color="#2EF09628" Offset="0"/><GradientStop Color="#00F09628" Offset="1"/></RadialGradientBrush></Ellipse.Fill></Ellipse>
          <Ellipse Canvas.Left="16" Canvas.Top="53.5" Width="32" Height="9">
            <Ellipse.Fill><RadialGradientBrush><GradientStop Color="#A0F08C1E" Offset="0"/><GradientStop Color="#00F08C1E" Offset="1"/></RadialGradientBrush></Ellipse.Fill></Ellipse>
          <Canvas><Canvas.RenderTransform><ScaleTransform ScaleX="1.12" ScaleY="1.12" CenterX="32" CenterY="32"/></Canvas.RenderTransform>
            <Canvas><Canvas.RenderTransform><TranslateTransform x:Name="LogoHeadT"/></Canvas.RenderTransform>
              <Polyline Points="13.9,29.9 32,15.1 50.1,29.9" StrokeThickness="10" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round">
                <Polyline.Stroke><LinearGradientBrush MappingMode="Absolute" StartPoint="0,8.6" EndPoint="0,34.9"><GradientStop Color="#F8DC3A" Offset="0"/><GradientStop Color="#E8821E" Offset="1"/></LinearGradientBrush></Polyline.Stroke></Polyline>
              <Path Data="M30.734,22.594 L32,20.36 L33.266,22.594 A2,2 0 0 0 30.734,22.594 Z">
                <Path.Fill><LinearGradientBrush MappingMode="Absolute" StartPoint="0,8.6" EndPoint="0,34.9"><GradientStop Color="#F8DC3A" Offset="0"/><GradientStop Color="#E8821E" Offset="1"/></LinearGradientBrush></Path.Fill></Path>
            </Canvas>
            <Line X1="32" Y1="44.4" X2="32" Y2="48.9" StrokeThickness="13.4" StrokeStartLineCap="Round" StrokeEndLineCap="Round">
              <Line.Stroke><LinearGradientBrush MappingMode="Absolute" StartPoint="0,37.7" EndPoint="0,55.6"><GradientStop Color="#F8DC3A" Offset="0"/><GradientStop Color="#E8821E" Offset="1"/></LinearGradientBrush></Line.Stroke>
              <Line.RenderTransform><TranslateTransform x:Name="LogoTailT"/></Line.RenderTransform></Line>
            <Ellipse Canvas.Left="27.6" Canvas.Top="26.2" Width="8.8" Height="8.8">
              <Ellipse.Fill><LinearGradientBrush StartPoint="0.5,0" EndPoint="0.5,1"><GradientStop Color="#F8DC3A" Offset="0"/><GradientStop Color="#E8821E" Offset="1"/></LinearGradientBrush></Ellipse.Fill>
              <Ellipse.RenderTransform><TranslateTransform x:Name="LogoDotT"/></Ellipse.RenderTransform></Ellipse>
          </Canvas>
        </Canvas>
      </Viewbox>
      <TextBlock x:Name="Kicker" Text="STAND-UP BREAK" Foreground="__ACCENT__" FontWeight="SemiBold" FontSize="14" HorizontalAlignment="Center"/>
      <TextBlock x:Name="Title" Text="Time ketch, Tinop!" Foreground="#ECEEF2" FontWeight="SemiBold" FontSize="46" HorizontalAlignment="Center" Margin="0,6,0,0"/>
      <TextBlock x:Name="Activity" Foreground="#ECEEF2" FontSize="23" TextWrapping="Wrap" TextAlignment="Center" MaxWidth="900" Margin="0,14,0,10" HorizontalAlignment="Center"/>
      <Grid HorizontalAlignment="Center">
      <Grid.ColumnDefinitions><ColumnDefinition Width="190"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="190"/></Grid.ColumnDefinitions>
      <Viewbox x:Name="FigureBox" Grid.Column="0" Width="150" Height="200" VerticalAlignment="Center" HorizontalAlignment="Right" Margin="0,0,10,0">
        <Canvas x:Name="Figure" Width="120" Height="160"/>
      </Viewbox>
      <Grid x:Name="Ring" Grid.Column="1" Width="340" Height="340" Margin="0,6" HorizontalAlignment="Center">
        <Ellipse Width="230" Height="230" RenderTransformOrigin="0.5,0.5">
          <Ellipse.Fill><RadialGradientBrush><GradientStop Color="__ACCENT_A55__" Offset="0"/><GradientStop Color="__ACCENT_A00__" Offset="1"/></RadialGradientBrush></Ellipse.Fill>
          <Ellipse.RenderTransform><ScaleTransform x:Name="GlowS" ScaleX="0.78" ScaleY="0.78"/></Ellipse.RenderTransform>
        </Ellipse>
        <Ellipse Width="230" Height="230" Stroke="__ACCENT__" StrokeThickness="2" Opacity="0.45" RenderTransformOrigin="0.5,0.5">
          <Ellipse.RenderTransform><ScaleTransform x:Name="GlowRingS" ScaleX="0.78" ScaleY="0.78"/></Ellipse.RenderTransform>
        </Ellipse>
        <Canvas x:Name="Ticks" Width="340" Height="340"/>
        <Ellipse Width="260" Height="260" Stroke="#343842" StrokeThickness="10" Opacity="0.8"/>
        <Canvas Width="340" Height="340">
          <Path x:Name="ArcGlow" Stroke="__ACCENT__" StrokeThickness="24" Opacity="0.4" StrokeStartLineCap="Round" StrokeEndLineCap="Round">
            <Path.Effect><BlurEffect Radius="16"/></Path.Effect></Path>
          <Path x:Name="Arc" StrokeThickness="10" StrokeStartLineCap="Round" StrokeEndLineCap="Round">
            <Path.Stroke><LinearGradientBrush MappingMode="Absolute" StartPoint="40,40" EndPoint="300,300"><GradientStop Color="__ACCENT2__" Offset="0"/><GradientStop Color="__ACCENT__" Offset="1"/></LinearGradientBrush></Path.Stroke></Path>
          <Ellipse x:Name="HeadDot" Width="20" Height="20" Fill="__BG__" Stroke="__ACCENT__" StrokeThickness="4" Canvas.Left="160" Canvas.Top="30">
            <Ellipse.Effect><DropShadowEffect Color="__ACCENT__" BlurRadius="16" ShadowDepth="0" Opacity="0.9"/></Ellipse.Effect></Ellipse>
          <Path x:Name="Check" Data="M118,175 L157,214 L227,136" Stroke="__ACCENT__" StrokeThickness="14" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" StrokeDashArray="12 12" StrokeDashOffset="12" Opacity="0"/>
        </Canvas>
        <TextBlock x:Name="Clock" Text="2:00" Foreground="#ECEEF2" FontWeight="SemiBold" FontSize="68" HorizontalAlignment="Center" VerticalAlignment="Center" Margin="0,0,0,10" RenderTransformOrigin="0.5,0.5">
          <TextBlock.RenderTransform><ScaleTransform x:Name="ClockS"/></TextBlock.RenderTransform></TextBlock>
        <TextBlock x:Name="Breath" Text="BREATHE IN" Foreground="#969CA8" FontWeight="SemiBold" FontSize="13" HorizontalAlignment="Center" VerticalAlignment="Center" Margin="0,112,0,0"/>
      </Grid>
      </Grid>
      <TextBlock x:Name="Status" Foreground="#969CA8" FontSize="16" TextWrapping="Wrap" TextAlignment="Center" MaxWidth="760" Margin="0,16,0,12" HorizontalAlignment="Center"/>
      <StackPanel x:Name="Buttons" Orientation="Horizontal" HorizontalAlignment="Center">
        <Button x:Name="WaterBtn" Style="{StaticResource Btn}" Content="+ Glass of water"/>
        <Button x:Name="SnoozeBtn" Style="{StaticResource Btn}" Content="Snooze"/>
        <Button x:Name="SkipBtn" Style="{StaticResource Link}" Content="Skip this break"/>
      </StackPanel>
      <Border x:Name="TipBox" Margin="0,22,0,0" HorizontalAlignment="Center" MaxWidth="720" CornerRadius="16" Padding="20,12" Background="#12FFFFFF" BorderBrush="#1FFFFFFF" BorderThickness="1">
        <StackPanel>
          <TextBlock Text="HEALTH TIP" Foreground="__ACCENT__" FontWeight="SemiBold" FontSize="12" HorizontalAlignment="Center"/>
          <TextBlock x:Name="Tip" Foreground="#C9CDD6" FontSize="16" TextWrapping="Wrap" TextAlignment="Center" Margin="0,5,0,0"/>
        </StackPanel>
      </Border>
      <StackPanel x:Name="Confirm" Orientation="Horizontal" HorizontalAlignment="Center" Visibility="Collapsed">
        <TextBlock Text="Skip it? Your back and legs need these breaks." Foreground="#969CA8" FontSize="15" VerticalAlignment="Center" Margin="0,0,8,0"/>
        <Button x:Name="KeepBtn" Style="{StaticResource Btn}" Content="Keep going" Background="#ECEEF2" Foreground="__BG__"/>
        <Button x:Name="SkipYesBtn" Style="{StaticResource Link}" Content="Skip"/>
      </StackPanel>
    </StackPanel>
    <Canvas x:Name="Burst" IsHitTestVisible="False"/>
  </Grid>
</Window>
'@

function New-BreakWindow($scr, $accent, $accent2, $activity) {
    $L1 = Mix-Color $accent ([System.Drawing.Color]::White) 0.12
    $L2 = Mix-Color $accent ([System.Drawing.Color]::Black) 0.35
    $xaml = $script:BreakXaml.Replace('__BG__', (ConvertTo-Hex $C_Bg)).Replace('__FONT__', $script:FontWpf).
        Replace('__ACCENT_A55__', ('#55' + (ConvertTo-Hex $accent).Substring(1))).Replace('__ACCENT_A00__', ('#00' + (ConvertTo-Hex $accent).Substring(1))).
        Replace('__ACCENT2__', (ConvertTo-Hex $accent2)).Replace('__ACCENT__', (ConvertTo-Hex $accent)).
        Replace('__L1__', (ConvertTo-Hex $L1)).Replace('__L2__', (ConvertTo-Hex $L2))
    $win = [System.Windows.Markup.XamlReader]::Parse($xaml)
    $ui = @{ Win = $win; Accent = $accent; Accent2 = $accent2 }
    [BreakFx]::Still = Test-ReducedMotion
    foreach ($n in 'Root', 'Aurora', 'Motes', 'Burst', 'Content', 'Kicker', 'Title', 'Activity', 'Ring', 'Ticks', 'ArcGlow', 'Arc', 'HeadDot', 'Check',
                   'Clock', 'ClockS', 'Breath', 'GlowS', 'GlowRingS', 'Status', 'Buttons', 'Confirm', 'SnoozeBtn', 'SkipBtn', 'KeepBtn', 'SkipYesBtn', 'WaterBtn',
                   'LogoHeadT', 'LogoTailT', 'LogoDotT', 'Tip', 'TipBox', 'Figure', 'FigureBox') { $ui[$n] = $win.FindName($n) }
    $ui.Activity.Text = $activity.T
    # the figure shows the move (standing still when you've asked for less motion)
    try { [BreakFx]::Figure($ui.Figure, [string]$activity.M, (ConvertTo-Wpf $C_Text), (ConvertTo-Wpf $accent), [BreakFx]::Still) }
    catch { $ui.FigureBox.Visibility = 'Collapsed'; Write-Log "figure: $_" }
    $ui.Tip.Text = Get-NextTip
    $ui.TipAt = Get-Date

    # size the window to the screen (WPF works in 96-dpi units)
    $scrW = $scr.Bounds.Width / $script:K; $scrH = $scr.Bounds.Height / $script:K
    $win.Left = $scr.Bounds.X / $script:K; $win.Top = $scr.Bounds.Y / $script:K; $win.Width = $scrW; $win.Height = $scrH
    # scale the content down a little on small or low screens
    $fit = [Math]::Min(1.0, [Math]::Min($scrW / 1280, $scrH / 860))
    if ($fit -lt 1) { $ui.Content.LayoutTransform = [System.Windows.Media.ScaleTransform]::new($fit, $fit) }

    [BreakFx]::Aurora($ui.Aurora, $scrW, $scrH, [System.Windows.Media.Color[]]@((ConvertTo-Wpf $accent), (ConvertTo-Wpf $accent2), (ConvertTo-Wpf $script:BreakAccentB)))
    [BreakFx]::Motes($ui.Motes, $scrW, $scrH, (ConvertTo-Wpf $accent2), 44)
    $ui.TickLines = [BreakFx]::Ticks($ui.Ticks)
    $ui.TickOn = [System.Windows.Media.SolidColorBrush]::new((ConvertTo-Wpf $accent))
    $ui.TickOffMajor = [System.Windows.Media.SolidColorBrush]::new((ConvertTo-Wpf $C_Track 200))
    $ui.TickOff = [System.Windows.Media.SolidColorBrush]::new((ConvertTo-Wpf $C_Track 130))
    $ui.LitCount = -1
    [BreakFx]::Breath($ui.GlowS); [BreakFx]::Breath($ui.GlowRingS)
    [BreakFx]::Hop([System.Windows.Media.TranslateTransform[]]@($ui.LogoHeadT, $ui.LogoDotT, $ui.LogoTailT), 900)

    # water: count a glass (stands out when the activity is about water)
    if ($script:S.WaterOn) {
        if ($activity.Water) { $ui.WaterBtn.Background = [System.Windows.Media.SolidColorBrush]::new((ConvertTo-Wpf $accent)); $ui.WaterBtn.Foreground = [System.Windows.Media.SolidColorBrush]::new((ConvertTo-Wpf $C_Bg)) }
        $ui.WaterBtn.Add_Click({ try { $n = Add-Water; foreach ($u in Get-BreakUIs) { $u.WaterBtn.Content = 'Water noted - ' + (Format-Glasses $n) + ' today'; $u.WaterBtn.IsEnabled = $false } } catch { Write-Log "water: $_" } })
    } else { $ui.WaterBtn.Visibility = 'Collapsed' }
    foreach ($b in $ui.SnoozeBtn, $ui.SkipBtn, $ui.KeepBtn, $ui.SkipYesBtn, $ui.WaterBtn) { $b.Add_PreviewMouseDown({ try { Play-Pop } catch {} }) }
    $ui.SnoozeBtn.Add_Click({ try { Invoke-Snooze } catch { Write-Log "break-snooze: $_" } })
    $ui.SkipBtn.Add_Click({ foreach ($u in Get-BreakUIs) { $u.Buttons.Visibility = 'Collapsed'; $u.Confirm.Visibility = 'Visible' } })
    $ui.KeepBtn.Add_Click({ foreach ($u in Get-BreakUIs) { $u.Confirm.Visibility = 'Collapsed'; $u.Buttons.Visibility = 'Visible' } })
    $ui.SkipYesBtn.Add_Click({ try { Invoke-Skip } catch { Write-Log "break-skip: $_" } })
    $win.Add_Closing({ param($s, $e) if (-not $script:AllowBreakClose) { $e.Cancel = $true } })
    $ui
}

# Moves the progress arc, its glowing head and the lit tick marks to a fraction 0..1.
function Set-RingProgress([double]$v) {
    foreach ($ui in Get-BreakUIs) {
        $ui.LitCount = [BreakFx]::SetRing($ui.Arc, $ui.ArcGlow, $ui.HeadDot, $ui.TickLines, $ui.TickOn, $ui.TickOffMajor, $ui.TickOff, $v, [int]$ui.LitCount)
    }
}
# The main screen's break window, then the one on each other screen (when every screen gets the full break).
function Get-BreakUIs { @(@($script:BreakUI) + @($script:BreakMirrors) | Where-Object { $_ }) }

function Start-BreakEntrance { foreach ($ui in Get-BreakUIs) { [BreakFx]::Entrance($ui.Root, $ui.Aurora, $ui.Content) } }

function Start-ConfettiBurst($ui) {
    $c = $ui.Ring.TranslatePoint([System.Windows.Point]::new(170, 170), $ui.Root)
    $cols = [System.Windows.Media.Color[]]@((ConvertTo-Wpf $ui.Accent), (ConvertTo-Wpf $ui.Accent2), [System.Windows.Media.Colors]::White, (ConvertTo-Wpf (Rgb 255 214 102)), (ConvertTo-Wpf $script:BreakAccentB))
    [BreakFx]::Confetti($ui.Burst, $c, $cols)
}

# Loads the WPF animation helper: compiled once, then reused from the data folder on later starts.
function Initialize-Wpf {
    $refs = @([System.Windows.Window].Assembly.Location, [System.Windows.Media.Color].Assembly.Location,
              [System.Windows.DependencyObject].Assembly.Location, [System.Xaml.XamlReader].Assembly.Location)
    $hash = [BitConverter]::ToString([Security.Cryptography.SHA1]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($script:WpfCode))).Replace('-', '').Substring(0, 12)
    $dll = Join-Path $DataDir "TinopFx-$hash.dll"
    if (Test-Path $dll) {
        try { Add-Type -Path $dll; return } catch { Write-Log "cached helper failed, rebuilding: $_" }
    }
    Get-ChildItem -Path $DataDir -Filter 'TinopFx-*.dll' -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    try { Add-Type -TypeDefinition $script:WpfCode -ReferencedAssemblies $refs -OutputAssembly $dll; Add-Type -Path $dll }
    catch { Add-Type -TypeDefinition $script:WpfCode -ReferencedAssemblies $refs }
}
# Parses the break screen once in the background, so the first real break opens without a delay.
function Invoke-WarmUp {
    try {
        $x = $script:BreakXaml.Replace('__BG__', '#000000').Replace('__FONT__', $script:FontWpf).Replace('__ACCENT_A55__', '#55FFFFFF').Replace('__ACCENT_A00__', '#00FFFFFF').
            Replace('__ACCENT2__', '#FFFFFF').Replace('__ACCENT__', '#FFFFFF').Replace('__L1__', '#FFFFFF').Replace('__L2__', '#FFFFFF')
        $null = [System.Windows.Markup.XamlReader]::Parse($x)
        $null = [BreakFx]::Anim(0, 1, 1, 1)
        if ($script:MediaReady) { $null = Get-MediaManager }   # connect to the media controls ahead of time
    } catch { Write-Log "warm-up: $_" }
}

function Start-Break {
    if ($script:Phase -eq 'Break') { return }
    if ($script:BreakActive) { Close-BreakForms -NoMusic }   # a previous break still fading out
    Hide-Warning
    Suspend-Media                                   # pause any video or music that's playing
    $script:Phase = 'Break'
    $script:BreakActive = $true
    $script:BreakIsLong = Test-LongBreakDue
    $script:BreakTotal = [double]$(if ($script:BreakIsLong) { $script:S.LongBreakMinutes } else { $script:S.BreakMinutes }) * 60
    $script:BreakLeft = $script:BreakTotal
    $script:BreakDoneAt = $null
    $script:RingShown = 0.0
    $script:RingTarget = 0.0
    $script:RingDrawn = -1.0
    $script:BreakShownAt = [DateTime]::UtcNow
    $script:BreakFadeOutAt = $null
    $script:BreakFadedIn = $false
    $accent = Get-Random -InputObject $script:Accents
    $script:BreakAccentB = Get-Random -InputObject @($script:Accents | Where-Object { $_ -ne $accent })
    $activity = Select-Activity -Long:$script:BreakIsLong   # a different part of the body from last time
    $script:BreakActivity = $activity

    $script:BreakForms = [System.Collections.ArrayList]::new()
    $script:BreakUI = $null
    $script:BreakMirrors = [System.Collections.ArrayList]::new()
    if (-not $script:Headless) {
        foreach ($scr in [System.Windows.Forms.Screen]::AllScreens) {
            # the full break on the main screen, and on the others too unless you've chosen a dimmed screen there
            if ($scr.Primary -or $script:S.BreakAllScreens) {
                try {
                    $u = New-BreakWindow $scr $accent (Mix-Color $accent ([System.Drawing.Color]::White) 0.5) $activity
                    if ($script:BreakIsLong) { $u.Kicker.Text = 'LONGER BREAK  -  {0} MIN' -f $script:S.LongBreakMinutes }
                    if ($scr.Primary) { $script:BreakUI = $u } else { [void]$script:BreakMirrors.Add($u) }
                    continue
                }
                catch { Write-Log ('break window: ' + $_.Exception.Message + ' ' + $_.InvocationInfo.PositionMessage); if ($scr.Primary) { continue } }
            }
            $f = [System.Windows.Forms.Form]::new()
            $f.FormBorderStyle = 'None'; $f.StartPosition = 'Manual'; $f.Bounds = $scr.Bounds
            $f.TopMost = $true; $f.ShowInTaskbar = $false; $f.BackColor = $C_Bg; $f.ForeColor = $C_Text
            $f.Opacity = 0.0; $f.Text = 'Tinop'
            $f.add_FormClosing({
                param($s, $e)
                if (-not $script:AllowBreakClose -and $e.CloseReason -eq [System.Windows.Forms.CloseReason]::UserClosing) { $e.Cancel = $true }
            })
            $l = New-Label 'Stand up! Your break is on the main screen.' (Fnt 22 'Bold') $C_Muted
            $l.Dock = 'Fill'; $l.AutoSize = $false
            $f.Controls.Add($l)
            [void]$script:BreakForms.Add($f)
        }
        foreach ($f in $script:BreakForms) { $f.Show() }
        if (Get-BreakUIs) {
            Update-Break 0
            Set-RingProgress 0
            foreach ($u in @($script:BreakMirrors) + @($script:BreakUI)) {      # the main screen's last, so it has the focus
                if (-not $u) { continue }
                try { [System.Windows.Forms.Integration.ElementHost]::EnableModelessKeyboardInterop($u.Win) } catch {}
                $u.Win.Show()
            }
            if ($script:BreakUI) { $script:BreakUI.Win.Activate() | Out-Null }
            Start-BreakEntrance
        }
        Start-Anim
    }
    Play-Alert
    Update-Break 0
}

function Update-Break([double]$delta) {
    if ($script:BreakDoneAt) {
        if ((Get-Date) -ge $script:BreakDoneAt) {
            Close-BreakForms -Animate
            $script:Phase = 'Sitting'
            Reset-Cycle
        }
        return
    }
    $away = $true
    if ($script:S.AwayOnlyCountdown) { $away = (Get-IdleSeconds) -ge 2 }
    if ($delta -gt 120) { $script:BreakLeft = 0 }            # PC slept during the break
    elseif ($delta -gt 0 -and $away) { $script:BreakLeft -= [Math]::Min($delta, 5) }
    if ($script:BreakLeft -le 0) { Complete-Break; return }

    $script:RingTarget = 1 - ($script:BreakLeft / [Math]::Max(1, $script:BreakTotal))
    $uis = @(Get-BreakUIs)
    if (-not $uis) { return }
    $newText = Format-Clock $script:BreakLeft
    $tick = $away -and $delta -gt 0 -and $newText -ne $uis[0].Clock.Text -and -not $script:BreakFadeOutAt
    if ($tick) { Play-Tick }                         # the clock ticks while it is counting
    foreach ($ui in $uis) {
    if ($tick) { [BreakFx]::Pulse($ui.ClockS) }     # and the digits give a small pulse
    $ui.Clock.Text = $newText
    $dim = $(if ($away) { 1.0 } else { 0.4 })
    $ui.Clock.Opacity = $dim; $ui.Arc.Opacity = $dim; $ui.ArcGlow.Opacity = 0.4 * $dim
    if ($away) { $ui.Status.Text = 'Good. Keep moving until the timer runs out.' }
    else { $ui.Status.Text = 'Timer paused while you use the keyboard or mouse. Step away from the desk to keep it running.' }
    $ui.SnoozeBtn.Content = Get-SnoozeText
    $ui.SnoozeBtn.IsEnabled = $script:SnoozesUsed -lt [int]$script:S.MaxSnoozes
    # a fresh health tip fades in every 14 seconds
    if (((Get-Date) - $ui.TipAt).TotalSeconds -ge 14) {
        $ui.Tip.Text = Get-NextTip; $ui.TipAt = Get-Date
        [BreakFx]::Fade($ui.Tip, 0, 1, 700, 0)
    }
    }
}

function Complete-Break {
    $script:BreakLeft = 0
    Add-Stat 'Done'
    Add-MovedMinutes ($script:BreakTotal / 60)
    if ($script:BreakIsLong) { $script:SessionsSinceLong = 0 } else { $script:SessionsSinceLong++ }
    $today = (Get-TodayStats).Done
    foreach ($ui in Get-BreakUIs) {
        $ui.Title.Text = $(if ($script:BreakIsLong) { 'Well rested!' } else { 'Nice work!' })
        $ui.Activity.Text = 'That is {0} stand-up break{1} today. Next one in {2} min.' -f $today, $(if ($today -eq 1) { '' } else { 's' }), $script:S.IntervalMinutes
        $ui.Status.Text = 'Welcome back.'
        $ui.Buttons.Visibility = 'Collapsed'; $ui.Confirm.Visibility = 'Collapsed'
        $ui.Clock.Opacity = 1; $ui.Arc.Opacity = 1
        $script:RingTarget = 1.0
        [BreakFx]::Fade($ui.Clock, 1, 0, 250, 0); [BreakFx]::Fade($ui.Breath, 1, 0, 250, 0)
        [BreakFx]::DrawCheck($ui.Check)

        try { Start-ConfettiBurst $ui } catch { Write-Log "confetti: $_" }
    }
    Play-Done
    $script:BreakDoneAt = (Get-Date).AddSeconds(3.8)
}

function Invoke-Skip {
    if ($script:Phase -ne 'Break' -or $script:BreakDoneAt) { return }
    Add-Stat 'Skipped'
    $script:SessionsSinceLong++                     # still sat through a session; a skipped longer break stays due
    Close-BreakForms -Animate
    $script:Phase = 'Sitting'
    Reset-Cycle
    Update-Tray
}

function Close-BreakForms([switch]$Animate, [switch]$NoMusic) {
    Stop-Alert
    if ($Animate -and -not $script:Headless -and $script:BreakActive) {
        if (-not $script:BreakFadeOutAt) {
            $script:BreakFadeOutAt = [DateTime]::UtcNow   # the animation loop finishes the close
            foreach ($u in Get-BreakUIs) {
                $u.Buttons.IsEnabled = $false
                [BreakFx]::Fade($u.Root, 1, 0, 320, 0)
            }
        }
        Start-Anim
        return
    }
    $script:AllowBreakClose = $true
    # end the break screen's never-ending animations, or WPF keeps drawing them after the window is gone
    if (-not $script:Headless -and ('BreakFx' -as [type])) { try { [void][BreakFx]::StopAll() } catch { Write-Log "stop animations: $_" } }
    foreach ($f in @($script:BreakForms)) { if ($f) { try { $f.Close(); $f.Dispose() } catch {} } }
    foreach ($u in Get-BreakUIs) { try { $u.Win.Close() } catch {} }
    $script:BreakForms = $null; $script:BreakUI = $null; $script:BreakMirrors = $null
    $script:BreakActive = $false
    $script:BreakFadeOutAt = $null
    $script:AllowBreakClose = $false
    Resume-Media                                    # carry on with whatever was paused for the break
    if (-not $NoMusic) { Request-FocusMusic 'break' }   # and start your focus music if it isn't playing
}

# ---------------------------------------------------------------- animation loop (only runs while something is on screen)
$script:Anim = [System.Windows.Forms.Timer]::new()
$script:Anim.Interval = 15
function Start-Anim { if (-not $script:Headless -and -not $script:Anim.Enabled) { $script:Anim.Start() } }
function Invoke-Anim {
    $now = [DateTime]::UtcNow
    $busy = $false

    if ($script:WarnForm -and $script:WarnForm.Visible) {
        $busy = $true
        if ($script:WarnSlideStart) {
            $k = ($now - $script:WarnSlideStart).TotalMilliseconds / 340
            $script:WarnForm.Top = [int]($script:WarnFinalY + (1 - (Get-EaseOut $k)) * (Get-SlidePx))
            if ($k -ge 1) { $script:WarnSlideStart = $null }
        }
        $target = (Get-Remaining) / [Math]::Max(1.0, [double]$script:S.WarnSeconds)
        $script:WarnBarShown += ($target - $script:WarnBarShown) * 0.12
        $w = [int]($script:WarnBarTrack.Width * [Math]::Max(0, [Math]::Min(1, $script:WarnBarShown)))
        if ($script:WarnBarFill.Width -ne $w) { $script:WarnBarFill.Width = $w }
    }

    if ($script:BreakActive) {
        $busy = $true
        if ($script:BreakFadeOutAt) {
            $k = ($now - $script:BreakFadeOutAt).TotalMilliseconds / 340
            if ($k -ge 1) { Close-BreakForms; return }
            foreach ($f in @($script:BreakForms)) { if ($f) { $f.Opacity = 0.97 * (1 - (Get-EaseOut $k)) } }
        } elseif (-not $script:BreakFadedIn) {
            $k = ($now - $script:BreakShownAt).TotalMilliseconds / 450
            if ($k -ge 1) { $k = 1; $script:BreakFadedIn = $true }
            foreach ($f in @($script:BreakForms)) { if ($f) { $f.Opacity = 0.97 * (Get-EaseOut $k) } }
        }
        if (Get-BreakUIs) {
            # the ring glides smoothly to its new position; the WPF window animates everything else itself
            $script:RingShown += ($script:RingTarget - $script:RingShown) * 0.1
            if ([Math]::Abs($script:RingShown - $script:RingDrawn) -gt 0.0005) { Set-RingProgress $script:RingShown; $script:RingDrawn = $script:RingShown }
            if (-not $script:BreakDoneAt) {
                $ph = ((($now - $script:BreakShownAt).TotalMilliseconds) % 8000) / 8000   # 4 s in, 4 s out
                $label = $(if ($ph -lt 0.5) { 'BREATHE IN' } else { 'BREATHE OUT' })
                foreach ($u in Get-BreakUIs) { if ($u.Breath.Text -ne $label) { $u.Breath.Text = $label } }
            }
        }
    }
    if ($script:ToastForm) {
        $busy = $true
        $f = $script:ToastForm
        if ($now -ge $script:ToastHideAt) {
            $k = ($now - $script:ToastHideAt).TotalMilliseconds / 260
            if ($k -ge 1) { $f.Close(); $f.Dispose(); $script:ToastForm = $null }
            else { $f.Top = [int]($script:ToastFinalY + (Get-EaseOut $k) * (Get-SlidePx)) }
        } else {
            $k = ($now - $script:ToastShownAt).TotalMilliseconds / 340
            if ($k -le 1.05) { $f.Top = [int]($script:ToastFinalY + (1 - (Get-EaseOut $k)) * (Get-SlidePx)) }
            # the toast's logo gives one hop as it arrives
            $x = (($now - $script:ToastShownAt).TotalMilliseconds - 250) / 550
            if ($x -gt -0.2 -and $x -lt 1.4 -and -not (Test-ReducedMotion)) {
                $script:ToastLogo.HeadDy = [single]$(if ($x -gt 0 -and $x -lt 1) { -6 * [Math]::Sin([Math]::PI * $x) } else { 0 })
                $x2 = $x - 0.32; $script:ToastLogo.TailDy = [single]$(if ($x2 -gt 0 -and $x2 -lt 1) { -6 * [Math]::Sin([Math]::PI * $x2) } else { 0 })
                $x3 = $x - 0.16; $script:ToastLogo.DotDy = [single]$(if ($x3 -gt 0 -and $x3 -lt 1) { -6 * [Math]::Sin([Math]::PI * $x3) } else { 0 })
                $script:ToastLogo.Invalidate()
            }
        }
    }
    if (-not $busy) { $script:Anim.Stop(); return }
    # during a break the WPF window animates itself; this loop only glides the ring, so it can run slower
    $want = $(if ($script:BreakActive -and -not $script:ToastForm -and -not ($script:WarnForm -and $script:WarnForm.Visible)) { 33 } else { 15 })
    if ($script:Anim.Interval -ne $want) { $script:Anim.Interval = $want }
}
$script:Anim.add_Tick({ try { Invoke-Anim } catch { $script:Anim.Stop(); Write-Log ('anim: ' + $_.Exception.Message + ' ' + $_.InvocationInfo.PositionMessage) } })
