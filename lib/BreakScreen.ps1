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
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="RenderTransformOrigin" Value="0.5,0.5"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="14" Padding="{TemplateBinding Padding}" BorderThickness="2" BorderBrush="Transparent">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" RecognizesAccessKey="False"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#F8DC3A"/></Trigger>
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
      <Grid x:Name="Ring" Width="340" Height="340" Margin="0,6" HorizontalAlignment="Center">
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
      <TextBlock x:Name="Status" Foreground="#969CA8" FontSize="16" TextWrapping="Wrap" TextAlignment="Center" MaxWidth="760" Margin="0,16,0,12" HorizontalAlignment="Center"/>
      <StackPanel x:Name="Buttons" Orientation="Horizontal" HorizontalAlignment="Center">
        <Button x:Name="WaterBtn" Style="{StaticResource Btn}" Content="+ Glass of water"/>
        <Button x:Name="SnoozeBtn" Style="{StaticResource Btn}" Content="Snooze"/>
        <Button x:Name="SkipBtn" Style="{StaticResource Link}" Content="Skip this break"/>
      </StackPanel>
      <StackPanel x:Name="Confirm" Orientation="Horizontal" HorizontalAlignment="Center" Visibility="Collapsed">
        <TextBlock Text="Skip it? Your back and legs need these breaks." Foreground="#969CA8" FontSize="15" VerticalAlignment="Center" Margin="0,0,8,0"/>
        <Button x:Name="KeepBtn" Style="{StaticResource Btn}" Content="Keep going" Background="#34C759" Foreground="#12141A"/>
        <Button x:Name="SkipYesBtn" Style="{StaticResource Link}" Content="Yes, skip"/>
      </StackPanel>
      <TextBlock x:Name="KeysHint" Foreground="#969CA8" FontSize="13" HorizontalAlignment="Center" Margin="0,4,0,0"/>
      <Border x:Name="TipBox" Margin="0,22,0,0" HorizontalAlignment="Center" Width="720" CornerRadius="16" Padding="20,12" Background="#12FFFFFF" BorderBrush="#1FFFFFFF" BorderThickness="1">
        <StackPanel>
          <TextBlock Text="HEALTH TIP" Foreground="__ACCENT__" FontWeight="SemiBold" FontSize="12" HorizontalAlignment="Center"/>
          <Grid x:Name="TipRoom" Margin="0,5,0,0">
            <TextBlock x:Name="Tip" Foreground="#C9CDD6" FontSize="16" TextWrapping="Wrap" TextAlignment="Center" VerticalAlignment="Center"/>
          </Grid>
        </StackPanel>
      </Border>
    </StackPanel>
    <Canvas x:Name="Burst" IsHitTestVisible="False"/>
  </Grid>
</Window>
'@

# How tall a line of text set like $like (its font and size) is when wrapped at $width.
function Measure-WrappedText($like, $family, [string]$text, [double]$width) {
    $t = [System.Windows.Controls.TextBlock]::new()
    $t.Text = $text; $t.FontFamily = $family; $t.FontSize = $like.FontSize; $t.FontWeight = $like.FontWeight; $t.TextWrapping = 'Wrap'
    $t.Measure([System.Windows.Size]::new($width, [double]::PositiveInfinity))
    $t.DesiredSize.Height
}
# Everything on the break screen is one centred column, so a line that grows or shrinks (a longer health tip every
# 14 seconds, the status line when you touch the mouse) would shift the whole screen. Each one keeps room for its
# longest text instead.
function Set-SteadyText($ui) {
    $fam = $ui.Win.FontFamily
    $tipW = $ui.TipBox.Width - $ui.TipBox.Padding.Left - $ui.TipBox.Padding.Right - $ui.TipBox.BorderThickness.Left - $ui.TipBox.BorderThickness.Right
    $ui.TipRoom.MinHeight = ($script:Tips | ForEach-Object { Measure-WrappedText $ui.Tip $fam $_ $tipW } | Measure-Object -Maximum).Maximum
    $ui.Status.MinHeight = ($script:BreakStatusLines | ForEach-Object { Measure-WrappedText $ui.Status $fam $_ $ui.Status.MaxWidth } | Measure-Object -Maximum).Maximum
}
$script:BreakStatusLines = @('Good. Keep moving until the timer runs out.', 'Timer paused while you work in another app. Step away from the desk to keep it running.', 'Welcome back.')
# How much to scale the break screen's column: Windows' Text size, held to what fits (it is laid out for 1280 x 860).
function Get-BreakScale([double]$w, [double]$h) { [Math]::Min([Math]::Max(1.0, $script:TextScale), [Math]::Min($w / 1280, $h / 860)) }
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
                   'LogoHeadT', 'LogoTailT', 'LogoDotT', 'Tip', 'TipRoom', 'TipBox', 'KeysHint') { $ui[$n] = $win.FindName($n) }
    $ui.Activity.Text = $activity.T
    # for screen readers: the window says what the break is, and status changes are read out
    try { [System.Windows.Automation.AutomationProperties]::SetName($win, 'Tinop break: ' + $activity.T); [System.Windows.Automation.AutomationProperties]::SetLiveSetting($ui.Status, 'Polite') } catch {}
    $ui.Tip.Text = Get-NextTip
    $ui.TipAt = [DateTime]::UtcNow
    try { Set-SteadyText $ui } catch { Write-Log "break text room: $_" }

    # size the window to the screen (WPF works in 96-dpi units)
    $scrW = $scr.Bounds.Width / $script:K; $scrH = $scr.Bounds.Height / $script:K
    $win.Left = $scr.Bounds.X / $script:K; $win.Top = $scr.Bounds.Y / $script:K; $win.Width = $scrW; $win.Height = $scrH
    # Bigger with Windows' Text size (Settings > Accessibility), and a little smaller on small or low screens:
    # never bigger than the screen can hold.
    $fit = Get-BreakScale $scrW $scrH
    if ($fit -ne 1) { $ui.Content.LayoutTransform = [System.Windows.Media.ScaleTransform]::new($fit, $fit) }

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
        $ui.WaterBtn.Add_Click({ Invoke-BreakWater })
    } else { $ui.WaterBtn.Visibility = 'Collapsed' }
    foreach ($b in $ui.SnoozeBtn, $ui.SkipBtn, $ui.KeepBtn, $ui.SkipYesBtn, $ui.WaterBtn) { $b.Add_PreviewMouseDown({ try { Play-Pop } catch {} }) }
    $ui.SnoozeBtn.Add_Click({ try { Invoke-Snooze } catch { Write-Log "break-snooze: $_" } })
    $ui.SkipBtn.Add_Click({ Show-SkipConfirm })
    $ui.KeepBtn.Add_Click({ Hide-SkipConfirm })
    # the keyboard: Tab between the buttons, or one key each (no button has the focus at first, so a stray Enter does nothing)
    $ui.KeysHint.Text = Get-BreakKeysHint
    $win.Add_KeyDown({ param($s, $e) try { if (Invoke-BreakKey ([string]$e.Key)) { $e.Handled = $true } } catch { Write-Log "break-key: $_" } })
    $ui.SkipYesBtn.Add_Click({ try { Invoke-Skip } catch { Write-Log "break-skip: $_" } })
    $win.Add_Closing({ param($s, $e) if (-not $script:AllowBreakClose) { $e.Cancel = $true } })
    $ui
}

# The keys that work on the break screen, said under the buttons.
function Get-BreakKeysHint([switch]$Confirm) {
    if ($Confirm) { return 'Keyboard: Enter or K to keep going, Y to skip' }
    $k = @('S to snooze', 'K to skip'); if ($script:S.WaterOn) { $k += 'W for water' }
    'Keyboard: ' + ($k -join ', ')
}
function Show-SkipConfirm {
    foreach ($u in Get-BreakUIs) { $u.Buttons.Visibility = 'Collapsed'; $u.Confirm.Visibility = 'Visible'; $u.KeysHint.Text = Get-BreakKeysHint -Confirm }
    if ($script:BreakUI -and -not $script:Headless) { [void]$script:BreakUI.KeepBtn.Focus() }   # Enter keeps going
}
function Hide-SkipConfirm {
    foreach ($u in Get-BreakUIs) { $u.Confirm.Visibility = 'Collapsed'; $u.Buttons.Visibility = 'Visible'; $u.KeysHint.Text = Get-BreakKeysHint }
}
function Invoke-BreakWater {
    try {
        if (-not $script:S.WaterOn -or $script:BreakWaterNoted) { return }
        $script:BreakWaterNoted = $true
        $n = Add-Water
        foreach ($u in Get-BreakUIs) { $u.WaterBtn.Content = 'Water noted - ' + (Format-Glasses $n) + ' today'; $u.WaterBtn.IsEnabled = $false }
    } catch { Write-Log "water: $_" }
}
# One key per button: S snooze, K skip (then Enter or K keeps going, Y skips), W water, Esc backs out. True if used.
function Invoke-BreakKey([string]$key) {
    if ($script:Phase -ne 'Break' -or $script:BreakDoneAt -or $script:BreakFadeOutAt) { return $false }
    $ui = $script:BreakUI
    if ($ui -and $ui.Confirm.Visibility -eq 'Visible') {
        if ($key -in 'K', 'Escape') { Hide-SkipConfirm; return $true }
        if ($key -eq 'Y') { Invoke-Skip; return $true }
        return $false
    }
    if ($key -eq 'S') { if ($script:SnoozesUsed -lt [int]$script:S.MaxSnoozes) { Invoke-Snooze }; return $true }
    if ($key -in 'K', 'Escape') { Show-SkipConfirm; return $true }
    if ($key -eq 'W') { Invoke-BreakWater; return $true }
    $false
}
# Is the window in front one of Tinop's own? Typing or clicking on the break screen itself doesn't pause its timer.
function Test-OwnForeground { if ($script:Headless) { [bool]$script:FakeOwnFg } else { [SubNative]::ForegroundIsMine() } }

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

# A dark window over a whole screen that only Tinop itself can close.
function New-DimScreen($bounds) {
    $f = [System.Windows.Forms.Form]::new()
    $f.FormBorderStyle = 'None'; $f.StartPosition = 'Manual'; $f.Bounds = $bounds
    $f.TopMost = $true; $f.ShowInTaskbar = $false; $f.BackColor = $C_Bg; $f.ForeColor = $C_Text
    $f.Opacity = 0.0; $f.Text = 'Tinop'
    $f.add_FormClosing({
        param($s, $e)
        if (-not $script:AllowBreakClose -and $e.CloseReason -eq [System.Windows.Forms.CloseReason]::UserClosing) { $e.Cancel = $true }
    })
    $f
}
# The break in its plainest form, for when the animated window can't open (a graphics problem, say).
function New-PlainBreak($bounds, $activity) {
    $f = New-DimScreen $bounds
    $w = [Math]::Max(200, [int]($bounds.Width * 0.8))
    $p = @{ Form = $f; Title = New-Label 'Time ketch, Tinop!' (Fnt 34 'Bold') $C_Text $w; Text = New-Label $activity.T (Fnt 16) $C_Muted $w; Clock = New-Label (Format-Clock $script:BreakLeft) (Fnt 60 'Bold') $script:Accents[0]; Status = New-Label $script:BreakStatusLines[0] (Fnt 12) $C_Muted $w
        Buttons = [System.Windows.Forms.FlowLayoutPanel]::new(); Snooze = New-FlatButton (Get-SnoozeText) $C_Panel $C_Text 12; Skip = New-FlatButton 'Skip this break' $C_Panel $C_Text 12 }
    $p.Buttons.AutoSize = $true; $p.Buttons.AutoSizeMode = 'GrowAndShrink'; $p.Buttons.Anchor = 'None'; $p.Buttons.WrapContents = $false
    $p.Buttons.Controls.Add($p.Snooze); $p.Buttons.Controls.Add($p.Skip)
    $p.Snooze.add_Click({ Invoke-Snooze }); $p.Skip.add_Click({ Invoke-Skip })
    $t = [System.Windows.Forms.TableLayoutPanel]::new(); $t.Dock = 'Fill'; $t.ColumnCount = 1; $t.BackColor = $C_Bg
    [void]$t.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('Percent', 100))
    [void]$t.RowStyles.Add([System.Windows.Forms.RowStyle]::new('Percent', 50))                     # (room above and below: the rest sits in the middle)
    $row = 1
    foreach ($c in $p.Title, $p.Text, $p.Clock, $p.Status, $p.Buttons) {
        $c.Margin = [System.Windows.Forms.Padding]::new((Px 10))
        [void]$t.RowStyles.Add([System.Windows.Forms.RowStyle]::new('AutoSize')); $t.Controls.Add($c, 0, $row); $row++
    }
    [void]$t.RowStyles.Add([System.Windows.Forms.RowStyle]::new('Percent', 50)); $t.RowCount = $row + 1
    $f.Controls.Add($t)
    $p
}
# Opens the break on your screens. True if the main one shows it; if its animated window can't open, a plain one does.
function Open-BreakScreens($accent, $activity) {
    if ($script:Headless) { return $true }
    $main = [System.Windows.Forms.Screen]::PrimaryScreen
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
        $f = New-DimScreen $scr.Bounds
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
            try {
                try { [System.Windows.Forms.Integration.ElementHost]::EnableModelessKeyboardInterop($u.Win) } catch {}
                $u.Win.Show()
            } catch {
                Write-Log ('break window, opening: ' + $_.Exception.Message)
                if ($u -eq $script:BreakUI) { $script:BreakUI = $null } else { $script:BreakMirrors.Remove($u) }
            }
        }
    }
    if (-not $script:BreakUI) {
        $script:RestartWanted = -not $script:Restarted                   # Tinop starts afresh after this break: that usually cures it (if it has just done that, it didn't)
        try {
            $script:BreakPlain = New-PlainBreak $main.Bounds $activity
            [void]$script:BreakForms.Add($script:BreakPlain.Form)
            $script:BreakPlain.Form.Show(); $script:BreakPlain.Form.Activate()
        } catch { Write-Log "plain break window: $_"; return $false }
    }
    if ($script:BreakUI) { $script:BreakUI.Win.Activate() | Out-Null }
    if (Get-BreakUIs) { Start-BreakEntrance }
    Start-Anim
    $true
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
    $script:BreakWaterNoted = $false

    $script:BreakForms = [System.Collections.ArrayList]::new()
    $script:BreakUI = $null
    $script:BreakMirrors = [System.Collections.ArrayList]::new()
    $script:BreakPlain = $null
    if (-not (Open-BreakScreens $accent $activity)) {      # nothing could be shown: then it doesn't count as a break either
        Close-BreakForms -NoMusic
        $script:Phase = 'Sitting'
        Reset-Cycle
        Show-Toast 'Time to stand up' "The break screen couldn't open, so this one isn't counted. Stand up for a few minutes anyway." 15
        return
    }
    Play-Alert
    Update-Break 0
}

function Update-Break([double]$delta) {
    if ($script:BreakDoneAt) {
        if ([DateTime]::UtcNow -ge $script:BreakDoneAt) {
            Close-BreakForms -Animate
            $script:Phase = 'Sitting'
            Reset-Cycle
        }
        return
    }
    $away = $true
    if ($script:S.AwayOnlyCountdown) { $away = (Get-IdleSeconds) -ge 2 -or (Test-OwnForeground) }   # paused only while you work in another app
    if ($delta -gt 120) { $script:BreakLeft = 0 }            # PC slept during the break
    elseif ($delta -gt 0 -and $away) { $script:BreakLeft -= [Math]::Min($delta, 5) }
    if ($script:BreakLeft -le 0) { Complete-Break; return }

    $script:RingTarget = 1 - ($script:BreakLeft / [Math]::Max(1, $script:BreakTotal))
    $st = $script:BreakStatusLines[$(if ($away) { 0 } else { 1 })]
    if ($script:BreakPlain) {
        $script:BreakPlain.Clock.Text = Format-Clock $script:BreakLeft
        $script:BreakPlain.Status.Text = $st
        $script:BreakPlain.Snooze.Text = Get-SnoozeText
        $script:BreakPlain.Snooze.Enabled = $script:SnoozesUsed -lt [int]$script:S.MaxSnoozes
    }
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
    if ($ui.Status.Text -ne $st) {
        $ui.Status.Text = $st
        if ($ui -eq $script:BreakUI -and -not $script:Headless) { try { ([System.Windows.Automation.Peers.UIElementAutomationPeer]::CreatePeerForElement($ui.Status)).RaiseAutomationEvent([System.Windows.Automation.Peers.AutomationEvents]::LiveRegionChanged) } catch {} }
    }
    $ui.SnoozeBtn.Content = Get-SnoozeText
    $ui.SnoozeBtn.IsEnabled = $script:SnoozesUsed -lt [int]$script:S.MaxSnoozes
    # a fresh health tip fades in every 14 seconds
    if ([Math]::Abs(([DateTime]::UtcNow - $ui.TipAt).TotalSeconds) -ge 14) {
        $ui.Tip.Text = Get-NextTip; $ui.TipAt = [DateTime]::UtcNow
        [BreakFx]::Fade($ui.Tip, 0, 1, 700, 0)
    }
    }
}

function Complete-Break {
    $script:BreakLeft = 0
    $script:BreakDoneAt = [DateTime]::UtcNow.AddSeconds(3.8)  # (first, so an error further on can't make it count twice)
    Add-MovedMinutes ($script:BreakTotal / 60)
    Add-Stat 'Done'                                  # (this saves both)
    if ($script:BreakIsLong) { $script:SessionsSinceLong = 0 } else { $script:SessionsSinceLong++ }
    $today = (Get-TodayStats).Done
    $praise = $(if ($script:BreakIsLong) { 'Well rested!' } else { 'Nice work!' })
    $count = 'That is {0} stand-up break{1} today. Next one in {2} min.' -f $today, $(if ($today -eq 1) { '' } else { 's' }), $script:S.IntervalMinutes
    if ($script:BreakPlain) { $script:BreakPlain.Title.Text = $praise; $script:BreakPlain.Text.Text = $count; $script:BreakPlain.Clock.Text = ''; $script:BreakPlain.Status.Text = $script:BreakStatusLines[2]; $script:BreakPlain.Buttons.Enabled = $false }
    foreach ($ui in Get-BreakUIs) {
        $ui.Title.Text = $praise
        $ui.Activity.Text = $count
        $ui.Status.Text = $script:BreakStatusLines[2]
        $ui.Buttons.Visibility = 'Collapsed'; $ui.Confirm.Visibility = 'Collapsed'
        $ui.Clock.Opacity = 1; $ui.Arc.Opacity = 1
        $script:RingTarget = 1.0
        [BreakFx]::Fade($ui.Clock, 1, 0, 250, 0); [BreakFx]::Fade($ui.Breath, 1, 0, 250, 0)
        [BreakFx]::DrawCheck($ui.Check)

        try { Start-ConfettiBurst $ui } catch { Write-Log "confetti: $_" }
    }
    Play-Done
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
    $script:BreakForms = $null; $script:BreakUI = $null; $script:BreakMirrors = $null; $script:BreakPlain = $null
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
            if (($script:ToastHideAt - $now).TotalSeconds -lt 2 -and $f.Bounds.Contains([System.Windows.Forms.Cursor]::Position)) { $script:ToastHideAt = $now.AddSeconds(2) }   # still being read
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
