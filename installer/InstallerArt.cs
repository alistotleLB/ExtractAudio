// Draws the setup program's artwork from the app's own mark and colours (tools\build-installer.ps1
// compiles this together with ExtractAudioDialog.cs, so it reuses Tokens and Mark):
//   icon.ico     the app icon, every size Windows asks for
//   sidebar.bmp  welcome / finish page art (drawn at twice the size; NSIS scales it down)
//   header.bmp   the mark at the right of the other pages' white header
// C# 5 (the compiler that ships with Windows).
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;

namespace ExtractAudio
{
    public static class InstallerArt
    {
        static readonly int[] IconSizes = { 16, 20, 24, 32, 40, 48, 64, 128, 256 };
        // Heights of the faint level bars along the bottom of the sidebar (a sound meter in motion)
        static readonly float[] Meter = { 0.30f, 0.55f, 0.42f, 0.80f, 0.62f, 1f, 0.70f, 0.48f, 0.86f, 0.58f, 0.36f, 0.66f, 0.44f, 0.24f };

        public static void Save(string dir)
        {
            Directory.CreateDirectory(dir);
            SaveIcon(Path.Combine(dir, "icon.ico"));
            SaveSidebar(Path.Combine(dir, "sidebar.bmp"));
            SaveHeader(Path.Combine(dir, "header.bmp"));
        }

        // An .ico with one PNG image per size (Windows Vista and later read these).
        static void SaveIcon(string path)
        {
            Tokens t = new Tokens(1f, false);
            byte[][] images = new byte[IconSizes.Length][];
            for (int i = 0; i < IconSizes.Length; i++)
            {
                using (Bitmap b = Mark.Bitmap(IconSizes[i], t.Accent, t.OnAccent))
                using (MemoryStream ms = new MemoryStream())
                {
                    b.Save(ms, ImageFormat.Png);
                    images[i] = ms.ToArray();
                }
            }
            using (FileStream fs = File.Create(path))
            using (BinaryWriter w = new BinaryWriter(fs))
            {
                w.Write((short)0); w.Write((short)1); w.Write((short)IconSizes.Length);
                int offset = 6 + 16 * IconSizes.Length;
                for (int i = 0; i < IconSizes.Length; i++)
                {
                    int s = IconSizes[i];
                    w.Write((byte)(s >= 256 ? 0 : s)); w.Write((byte)(s >= 256 ? 0 : s));
                    w.Write((byte)0); w.Write((byte)0);
                    w.Write((short)1); w.Write((short)32);
                    w.Write(images[i].Length); w.Write(offset);
                    offset += images[i].Length;
                }
                foreach (byte[] img in images) w.Write(img);
            }
        }

        static void SaveSidebar(string path)
        {
            const int S = 2;   // drawn at twice NSIS's 164 x 314 so it stays sharp on high-DPI screens
            Tokens t = new Tokens(S, false);
            Color teal = t.Accent;
            Color meter = Color.FromArgb(0x16, 0x80, 0x7C);
            Color soft = Color.FromArgb(0xD5, 0xEC, 0xEA);
            using (Bitmap bmp = new Bitmap(164 * S, 314 * S, PixelFormat.Format24bppRgb))
            using (Graphics g = Graphics.FromImage(bmp))
            {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
                g.Clear(teal);

                Mark.Draw(g, new RectangleF(24 * S, 32 * S, 56 * S, 56 * S), Color.White, teal);

                RectangleF text = new RectangleF(24 * S, 104 * S, 124 * S, 120 * S);
                using (SolidBrush white = new SolidBrush(Color.White))
                using (SolidBrush muted = new SolidBrush(soft))
                {
                    SizeF title = g.MeasureString("Extract Audio", t.Title, (int)text.Width);
                    g.DrawString("Extract Audio", t.Title, white, text);
                    text.Y += title.Height + 4 * S;
                    g.DrawString("The sound from any video, as its own file.", t.Body, muted, text);
                }

                float barW = 6 * S, gap = 5 * S, baseY = 314 * S - 28 * S, maxH = 56 * S;
                float x = 24 * S;
                using (SolidBrush b = new SolidBrush(meter))
                {
                    foreach (float level in Meter)
                    {
                        if (x + barW > 164 * S - 12 * S) break;
                        float h = Math.Max(barW, maxH * level);
                        using (GraphicsPath bar = Mark.Rounded(new RectangleF(x, baseY - h, barW, h), barW / 2f))
                            g.FillPath(b, bar);
                        x += barW + gap;
                    }
                }
                bmp.Save(path, ImageFormat.Bmp);
            }
        }

        static void SaveHeader(string path)
        {
            const int S = 2;   // 150 x 57 at twice the size
            Tokens t = new Tokens(S, false);
            using (Bitmap bmp = new Bitmap(150 * S, 57 * S, PixelFormat.Format24bppRgb))
            using (Graphics g = Graphics.FromImage(bmp))
            {
                g.Clear(Color.White);
                float m = 36 * S;
                Mark.Draw(g, new RectangleF(150 * S - m - 12 * S, (57 * S - m) / 2f, m, m), t.Accent, t.OnAccent);
                bmp.Save(path, ImageFormat.Bmp);
            }
        }
    }
}
