// Extract Audio's own message window, used instead of the Windows message box (no error sound).
// ExtractAudio.ps1 loads it with Add-Type only when there is something to report.
// tools\test.ps1 draws it into PNG files (RenderToPng) without ever showing a window.
// C# 5 (the compiler that ships with Windows): no $"" strings, no ?. operator.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;
using Microsoft.Win32;

namespace ExtractAudio
{
    // Design tokens: every colour, size and font of this window is defined here, once.
    internal sealed class Tokens
    {
        public readonly bool Dark;
        public readonly float Scale;
        public readonly Color Surface, Footer, Text, Muted, Line, Outline, Accent, AccentHover, AccentPressed, OnAccent, Hover;
        public readonly Font Title, Body, Strong, Caption;

        // Logical (96 dpi) sizes
        public const int Width = 480, Pad = 24, Gap = 16, Mark = 36, RowGap = 14, ListMax = 280;
        public const int FooterH = 72, ButtonH = 36, ButtonMinW = 104, Radius = 4;

        public Tokens(float scale, bool dark)
        {
            Scale = scale;
            Dark = dark;
            if (dark)
            {
                Surface = Rgb(0x20, 0x20, 0x20); Footer = Rgb(0x2B, 0x2B, 0x2B);
                Text = Rgb(0xF3, 0xF3, 0xF3); Muted = Rgb(0xB8, 0xB8, 0xB8);
                Line = Rgb(0x3D, 0x3D, 0x3D); Outline = Rgb(0x8F, 0x8F, 0x8F); Hover = Rgb(0x36, 0x36, 0x36);
                Accent = Rgb(0x4C, 0xC2, 0xB8); AccentHover = Rgb(0x6B, 0xD0, 0xC7); AccentPressed = Rgb(0x3A, 0xA3, 0x9A);
                OnAccent = Rgb(0x0A, 0x1F, 0x1E);
            }
            else
            {
                Surface = Rgb(0xFF, 0xFF, 0xFF); Footer = Rgb(0xF3, 0xF3, 0xF3);
                Text = Rgb(0x1A, 0x1A, 0x1A); Muted = Rgb(0x5A, 0x5A, 0x5A);
                Line = Rgb(0xE3, 0xE3, 0xE3); Outline = Rgb(0x86, 0x86, 0x86); Hover = Rgb(0xEA, 0xEA, 0xEA);
                Accent = Rgb(0x0B, 0x6B, 0x68); AccentHover = Rgb(0x0E, 0x7E, 0x7A); AccentPressed = Rgb(0x08, 0x57, 0x55);
                OnAccent = Rgb(0xFF, 0xFF, 0xFF);
            }
            Title = MakeFont(new[] { "Segoe UI Variable Display Semib", "Segoe UI Semibold" }, 20, FontStyle.Regular);
            Body = MakeFont(new[] { "Segoe UI Variable Text", "Segoe UI" }, 14, FontStyle.Regular);
            Strong = MakeFont(new[] { "Segoe UI Variable Text Semibold", "Segoe UI Semibold" }, 14, FontStyle.Regular);
            Caption = MakeFont(new[] { "Segoe UI Variable Small", "Segoe UI" }, 12, FontStyle.Regular);
        }

        public int Px(float logical) { return (int)Math.Round(logical * Scale); }

        static Color Rgb(int r, int g, int b) { return Color.FromArgb(r, g, b); }

        Font MakeFont(string[] families, float px, FontStyle style)
        {
            foreach (string name in families)
            {
                Font f = new Font(name, px * Scale, style, GraphicsUnit.Pixel);
                if (string.Equals(f.Name, name, StringComparison.OrdinalIgnoreCase)) return f;
                f.Dispose();
            }
            return new Font(FontFamily.GenericSansSerif, px * Scale, style, GraphicsUnit.Pixel);
        }

        public static bool SystemUsesDark()
        {
            try
            {
                object v = Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize",
                    "AppsUseLightTheme", 1);
                return v is int && (int)v == 0;
            }
            catch (Exception) { return false; }
        }
    }

    // The app's mark: a short row of level bars, as on a sound meter. Also the window icon.
    internal static class Mark
    {
        static readonly float[] Levels = { 0.38f, 0.72f, 1f, 0.56f, 0.82f };

        public static void Draw(Graphics g, RectangleF r, Color fill, Color bars)
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            using (GraphicsPath p = Rounded(r, r.Width * 0.22f))
            using (SolidBrush b = new SolidBrush(fill))
                g.FillPath(b, p);
            float barW = r.Width * 0.09f, gap = r.Width * 0.06f;
            float total = Levels.Length * barW + (Levels.Length - 1) * gap;
            float x = r.X + (r.Width - total) / 2f, maxH = r.Height * 0.52f, mid = r.Y + r.Height / 2f;
            using (SolidBrush b = new SolidBrush(bars))
            {
                foreach (float level in Levels)
                {
                    float h = Math.Max(barW, maxH * level);
                    using (GraphicsPath bar = Rounded(new RectangleF(x, mid - h / 2f, barW, h), barW / 2f))
                        g.FillPath(b, bar);
                    x += barW + gap;
                }
            }
        }

        public static Bitmap Bitmap(int size, Color fill, Color bars)
        {
            Bitmap bmp = new Bitmap(size, size, PixelFormat.Format32bppArgb);
            using (Graphics g = Graphics.FromImage(bmp)) Draw(g, new RectangleF(0, 0, size, size), fill, bars);
            return bmp;
        }

        public static GraphicsPath Rounded(RectangleF r, float radius)
        {
            GraphicsPath p = new GraphicsPath();
            float d = Math.Min(radius * 2f, Math.Min(r.Width, r.Height));
            if (d <= 0.5f) { p.AddRectangle(r); return p; }
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }
    }

    // A button drawn in the app's look, with hover, pressed and keyboard-focus states.
    internal sealed class FlatButton : Button
    {
        readonly Tokens t;
        readonly bool primary;
        bool hover, pressed;

        public FlatButton(Tokens tokens, string text, bool isPrimary)
        {
            t = tokens;
            primary = isPrimary;
            Text = text;
            Font = t.Body;
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true);
            int w = TextRenderer.MeasureText(text, t.Body).Width + t.Px(32);
            Size = new Size(Math.Max(t.Px(Tokens.ButtonMinW), w), t.Px(Tokens.ButtonH));
            Cursor = Cursors.Hand;
        }

        protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hover = false; pressed = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e) { pressed = true; Invalidate(); base.OnMouseDown(e); }
        protected override void OnMouseUp(MouseEventArgs e) { pressed = false; Invalidate(); base.OnMouseUp(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.Clear(BackColor);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            float inset = t.Px(3);   // room for the focus ring
            RectangleF r = new RectangleF(inset, inset, Width - 2 * inset - 1, Height - 2 * inset - 1);
            Color fill, text;
            if (primary)
            {
                fill = pressed ? t.AccentPressed : hover ? t.AccentHover : t.Accent;
                text = t.OnAccent;
            }
            else
            {
                fill = pressed ? t.Line : hover ? t.Hover : t.Surface;
                text = t.Text;
            }
            using (GraphicsPath p = Mark.Rounded(r, t.Px(Tokens.Radius)))
            {
                using (SolidBrush b = new SolidBrush(fill)) g.FillPath(b, p);
                if (!primary) using (Pen pen = new Pen(t.Outline, Math.Max(1, t.Px(1)))) g.DrawPath(pen, p);
            }
            if (Focused && ShowFocusCues)
            {
                RectangleF f = new RectangleF(1, 1, Width - 3, Height - 3);
                using (GraphicsPath p = Mark.Rounded(f, t.Px(Tokens.Radius + 2)))
                using (Pen pen = new Pen(t.Text, Math.Max(2, t.Px(2))))
                    g.DrawPath(pen, p);
            }
            TextRenderer.DrawText(g, Text, Font, Rectangle.Round(r), text, fill,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine);
        }
    }

    // The list of videos that went wrong: name, plain reason, then technical detail in small type.
    internal sealed class ProblemList : Panel
    {
        readonly Tokens t;
        readonly string[] names, reasons, details;
        readonly List<int> rowTops = new List<int>();
        int contentH;

        public ProblemList(Tokens tokens, string[] names, string[] reasons, string[] details, int width)
        {
            t = tokens;
            this.names = names; this.reasons = reasons; this.details = details;
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                ControlStyles.ResizeRedraw, true);
            BackColor = t.Surface;
            Width = width;
            Measure(width - SystemInformation.VerticalScrollBarWidth);
            int max = t.Px(Tokens.ListMax);
            if (contentH > max)
            {
                AutoScroll = true;
                AutoScrollMinSize = new Size(0, contentH);
                Height = max;
                TabStop = true;   // so the keyboard can scroll it
            }
            else
            {
                Measure(width);
                Height = contentH;
            }
        }

        public int TextWidth { get; private set; }

        void Measure(int width)
        {
            TextWidth = width;
            rowTops.Clear();
            int y = 0;
            for (int i = 0; i < names.Length; i++)
            {
                if (i > 0) y += t.Px(Tokens.RowGap) * 2 + 1;
                rowTops.Add(y);
                y += RowHeight(i, width);
            }
            contentH = y;
        }

        const TextFormatFlags Wrap = TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix | TextFormatFlags.TextBoxControl;

        int RowHeight(int i, int width)
        {
            int h = t.Strong.Height;
            h += TextRenderer.MeasureText(reasons[i] ?? "", t.Body, new Size(width, int.MaxValue), Wrap).Height;
            if (!string.IsNullOrEmpty(details[i]))
                h += t.Px(4) + TextRenderer.MeasureText(details[i], t.Caption, new Size(width, int.MaxValue), Wrap).Height;
            return h;
        }

        [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)]
        static extern int SetWindowTheme(IntPtr hwnd, string app, string idList);

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            if (t.Dark) { try { SetWindowTheme(Handle, "DarkMode_Explorer", null); } catch (Exception) { } }   // dark scrollbar
        }

        protected override void OnMouseWheel(MouseEventArgs e) { base.OnMouseWheel(e); Invalidate(); }
        protected override void OnScroll(ScrollEventArgs se) { base.OnScroll(se); Invalidate(); }

        protected override bool IsInputKey(Keys k)
        {
            return k == Keys.Up || k == Keys.Down || k == Keys.PageUp || k == Keys.PageDown || base.IsInputKey(k);
        }

        protected override void OnKeyDown(KeyEventArgs e)
        {
            int step = e.KeyCode == Keys.Up || e.KeyCode == Keys.Down ? t.Body.Height * 2 : Height - t.Body.Height;
            int dir = e.KeyCode == Keys.Up || e.KeyCode == Keys.PageUp ? -1 : e.KeyCode == Keys.Down || e.KeyCode == Keys.PageDown ? 1 : 0;
            if (dir != 0 && AutoScroll)
            {
                int y = Math.Max(0, Math.Min(contentH - Height, -AutoScrollPosition.Y + dir * step));
                AutoScrollPosition = new Point(0, y);
                Invalidate();
                e.Handled = true;
            }
            base.OnKeyDown(e);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.Clear(t.Surface);
            int dy = AutoScrollPosition.Y;
            int w = TextWidth;
            for (int i = 0; i < names.Length; i++)
            {
                int y = rowTops[i] + dy;
                if (i > 0)
                    using (Pen pen = new Pen(t.Line)) g.DrawLine(pen, 0, y - t.Px(Tokens.RowGap) - 1, w, y - t.Px(Tokens.RowGap) - 1);
                string name = FitMiddle(names[i] ?? "", t.Strong, w);
                TextRenderer.DrawText(g, name, t.Strong, new Point(0, y), t.Text, TextFormatFlags.NoPrefix);
                y += t.Strong.Height;
                Size rs = TextRenderer.MeasureText(reasons[i] ?? "", t.Body, new Size(w, int.MaxValue), Wrap);
                TextRenderer.DrawText(g, reasons[i] ?? "", t.Body, new Rectangle(0, y, w, rs.Height), t.Text, Wrap);
                y += rs.Height;
                if (!string.IsNullOrEmpty(details[i]))
                {
                    y += t.Px(4);
                    Size ds = TextRenderer.MeasureText(details[i], t.Caption, new Size(w, int.MaxValue), Wrap);
                    TextRenderer.DrawText(g, details[i], t.Caption, new Rectangle(0, y, w, ds.Height), t.Muted, Wrap);
                }
            }
            if (Focused && ShowFocusCues)
                using (Pen pen = new Pen(t.Text, Math.Max(2, t.Px(2)))) g.DrawRectangle(pen, 1, 1, Width - 3 - (AutoScroll ? SystemInformation.VerticalScrollBarWidth : 0), Height - 3);
        }

        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }

        // Long file names keep their start and their extension: "Interview with the …take 3.mp4"
        public static string FitMiddle(string s, Font font, int width)
        {
            if (TextRenderer.MeasureText(s, font, Size.Empty, TextFormatFlags.NoPrefix | TextFormatFlags.NoPadding).Width <= width) return s;
            int keep = s.Length;
            while (keep > 4)
            {
                keep--;
                int head = (keep + 1) / 2, tail = keep - head;
                string trial = s.Substring(0, head).TrimEnd() + "…" + s.Substring(s.Length - tail).TrimStart();
                if (TextRenderer.MeasureText(trial, font, Size.Empty, TextFormatFlags.NoPrefix | TextFormatFlags.NoPadding).Width <= width) return trial;
            }
            return "…";
        }
    }

    public sealed class ReportDialog : Form
    {
        [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);

        readonly Tokens t;
        readonly string title, message;
        readonly string[] names, reasons, details;
        readonly int markX, textX, titleTop, messageTop, footerTop;
        readonly Size titleSize, messageSize;
        public bool ShowFolderChosen { get; private set; }

        // Shows the dialog and waits. Returns true when "Show in folder" was chosen.
        public static bool ShowReport(string title, string message, string[] names, string[] reasons, string[] details, bool canShowFolder)
        {
            try { SetProcessDPIAware(); } catch (Exception) { }
            Application.EnableVisualStyles();
            using (ReportDialog d = new ReportDialog(title, message, names, reasons, details, canShowFolder, ScreenScale(), Tokens.SystemUsesDark()))
            {
                d.TopMost = true;   // appears above the window you are working in, but can be moved away
                d.ShowDialog();
                return d.ShowFolderChosen;
            }
        }

        // Draws the dialog into a PNG without showing a window (for tests and screenshots).
        public static void RenderToPng(string path, string title, string message, string[] names, string[] reasons,
            string[] details, bool canShowFolder, float scale, bool dark)
        {
            using (ReportDialog d = new ReportDialog(title, message, names, reasons, details, canShowFolder, scale, dark))
            {
                d.CreateControl();
                using (Bitmap bmp = new Bitmap(d.ClientSize.Width, d.ClientSize.Height))
                {
                    using (Graphics g = Graphics.FromImage(bmp))
                    {
                        g.Clear(d.BackColor);
                        d.PaintBody(g);
                    }
                    foreach (Control c in d.Controls)
                    {
                        using (Bitmap part = new Bitmap(c.Width, c.Height))
                        {
                            c.DrawToBitmap(part, new Rectangle(0, 0, c.Width, c.Height));
                            using (Graphics g = Graphics.FromImage(bmp)) g.DrawImage(part, c.Left, c.Top);
                        }
                    }
                    bmp.Save(path, ImageFormat.Png);
                }
            }
        }

        // The app icon (the mark in the light theme's colours), for the notification.
        public static void SaveIconPng(string path, int size)
        {
            Tokens light = new Tokens(1f, false);
            using (Bitmap b = Mark.Bitmap(size, light.Accent, light.OnAccent)) b.Save(path, ImageFormat.Png);
        }

        static float ScreenScale()
        {
            using (Graphics g = Graphics.FromHwnd(IntPtr.Zero)) return g.DpiX / 96f;
        }

        ReportDialog(string title, string message, string[] names, string[] reasons, string[] details,
            bool canShowFolder, float scale, bool dark)
        {
            t = new Tokens(scale, dark);
            this.title = title ?? "";
            this.message = message ?? "";
            this.names = names ?? new string[0];
            this.reasons = reasons ?? new string[0];
            this.details = details ?? new string[0];
            int n = this.names.Length;
            if (this.reasons.Length < n) Array.Resize(ref this.reasons, n);
            if (this.details.Length < n) Array.Resize(ref this.details, n);

            Text = "Extract Audio";
            AutoScaleMode = AutoScaleMode.None;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            ShowInTaskbar = true;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = t.Surface;
            KeyPreview = true;
            using (Bitmap b = Mark.Bitmap(64, t.Accent, t.OnAccent)) Icon = Icon.FromHandle(b.GetHicon());
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);

            int width = t.Px(Tokens.Width);
            markX = t.Px(Tokens.Pad);
            textX = markX + t.Px(Tokens.Mark) + t.Px(Tokens.Gap);
            int textW = width - textX - t.Px(Tokens.Pad);
            titleTop = t.Px(Tokens.Pad);

            const TextFormatFlags wrap = TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix | TextFormatFlags.TextBoxControl;
            titleSize = TextRenderer.MeasureText(this.title, t.Title, new Size(textW, int.MaxValue), wrap);
            int y = titleTop + Math.Max(titleSize.Height, t.Px(Tokens.Mark) - t.Px(4));
            messageTop = y + t.Px(6);
            messageSize = this.message.Length > 0
                ? TextRenderer.MeasureText(this.message, t.Body, new Size(textW, int.MaxValue), wrap) : Size.Empty;
            if (messageSize.Height > 0) y = messageTop + messageSize.Height;

            if (n > 0)
            {
                ProblemList list = new ProblemList(t, this.names, this.reasons, this.details, textW);
                list.Location = new Point(textX, y + t.Px(Tokens.Gap + 4));
                Controls.Add(list);
                y = list.Bottom;
            }
            footerTop = y + t.Px(Tokens.Pad);

            FlatButton close = new FlatButton(t, "Close", true);
            close.Click += delegate { Close(); };
            FlatButton folder = null;
            if (canShowFolder)
            {
                folder = new FlatButton(t, "Show in folder", false);
                folder.Click += delegate { ShowFolderChosen = true; Close(); };
            }
            int bTop = footerTop + (t.Px(Tokens.FooterH) - close.Height) / 2;
            int x = width - t.Px(Tokens.Pad) + t.Px(3) - close.Width;   // + inset so the drawn edge lines up
            close.Location = new Point(x, bTop);
            if (folder != null) folder.Location = new Point(x - t.Px(8) - folder.Width + t.Px(6), bTop);
            if (folder != null) Controls.Add(folder);
            Controls.Add(close);
            close.BackColor = t.Footer;
            if (folder != null) folder.BackColor = t.Footer;
            AcceptButton = close;
            CancelButton = close;
            ActiveControl = close;

            ClientSize = new Size(width, footerTop + t.Px(Tokens.FooterH));
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            if (t.Dark)
            {
                int on = 1;
                try { DwmSetWindowAttribute(Handle, 20, ref on, 4); } catch (Exception) { }   // dark title bar
            }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            PaintBody(e.Graphics);
        }

        void PaintBody(Graphics g)
        {
            g.Clear(t.Surface);
            Mark.Draw(g, new RectangleF(markX, titleTop + t.Px(2), t.Px(Tokens.Mark), t.Px(Tokens.Mark)), t.Accent, t.OnAccent);
            const TextFormatFlags wrap = TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix | TextFormatFlags.TextBoxControl;
            TextRenderer.DrawText(g, title, t.Title, new Rectangle(new Point(textX, titleTop), titleSize), t.Text, wrap);
            if (messageSize.Height > 0)
                TextRenderer.DrawText(g, message, t.Body, new Rectangle(new Point(textX, messageTop), messageSize), t.Muted, wrap);
            using (SolidBrush b = new SolidBrush(t.Footer))
                g.FillRectangle(b, 0, footerTop, ClientSize.Width, ClientSize.Height - footerTop);
            using (Pen pen = new Pen(t.Line))
                g.DrawLine(pen, 0, footerTop, ClientSize.Width, footerTop);
        }

        // Ctrl+C copies the whole message, as in a Windows message box
        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.Control && e.KeyCode == Keys.C)
            {
                StringBuilder sb = new StringBuilder(title);
                if (message.Length > 0) sb.AppendLine().Append(message);
                for (int i = 0; i < names.Length; i++)
                {
                    sb.AppendLine().AppendLine().Append(names[i]).AppendLine().Append(reasons[i]);
                    if (!string.IsNullOrEmpty(details[i])) sb.AppendLine().Append(details[i]);
                }
                try { Clipboard.SetText(sb.ToString()); } catch (Exception) { }
                e.Handled = true;
            }
            base.OnKeyDown(e);
        }
    }
}
