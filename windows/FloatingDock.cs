using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Collections.Generic;
using System.Windows.Forms;
using System.Linq;
using System.IO;
using System.Runtime.InteropServices;

namespace ScenePack {
// A non-activating rail and an optional auto-hiding dock. Taskbar pins are untouched.
internal sealed class FloatingDock : Form {
    readonly Catalog catalog;
    readonly Action<string> launch;
    readonly Action home;
    readonly Dictionary<string,Bitmap> cache=new Dictionary<string,Bitmap>();
    readonly ToolTip hints=new ToolTip();
    bool horizontal,folded;
    float scale=1;
    internal void Conceal(){Hide();if(bottom!=null)bottom.Hide();}
    internal void Fold(){folded=!folded;Hide();}
    string[] pinned=new string[0];
    int hover=-1;
    readonly FloatingDock bottom;
    DateTime lastOver=DateTime.MinValue;
    internal FloatingDock(Catalog c,Action<string> open,Action back,bool edge=false){
        catalog=c;launch=open;home=back;horizontal=edge;
        if(!edge)bottom=new FloatingDock(c,open,back,true);
        DoubleBuffered=true;FormBorderStyle=FormBorderStyle.None;
        StartPosition=FormStartPosition.Manual;ShowInTaskbar=false;
        BackColor=Color.FromArgb(14,34,50);TopMost=true;Opacity=.96;
        Cursor=Cursors.Hand;
    }
    protected override bool ShowWithoutActivation {get{return true;}}
    protected override CreateParams CreateParams{
        get{var cp=base.CreateParams;cp.ExStyle|=0x08000000|0x80;return cp;}
    }
    internal void RefreshDock(bool rail,bool edge,bool isHome,Screen screen,string[] pins){
        var area=screen.WorkingArea;
        IntPtr h=Win.GetForegroundWindow();
        Rect r;
        bool covering=!Win.IsShellWindow(h)&&Win.GetWindowRect(h,out r)&&r.left<=screen.Bounds.Left&&
            r.top<=screen.Bounds.Top&&r.right>=screen.Bounds.Right&&r.bottom>=screen.Bounds.Bottom;
        bool hide=isHome||covering||!rail;
        if(bottom!=null)bottom.RefreshDock(edge,false,isHome,screen,pins);
        if(horizontal&&!hide){
            var cursor=Cursor.Position;
            if((Visible&&Bounds.Contains(cursor))||
               (cursor.Y>=area.Bottom-10&&cursor.Y<=area.Bottom+1&&Math.Abs(cursor.X-area.Left-area.Width/2)<230))lastOver=DateTime.UtcNow;
            hide=(DateTime.UtcNow-lastOver).TotalSeconds>1.2;
        }
        if(hide){if(Visible)Hide();return;}
        var list=pins.Take(horizontal?8:4).ToArray();
        if(!pinned.SequenceEqual(list)){pinned=list;Invalidate();}
        int n=folded?1:pinned.Length+(horizontal?1:2);
        scale=Math.Max(1f,Math.Min(2.75f,DeviceDpi/96f));
        var size=horizontal?new Size((int)((n*52+12)*scale),(int)(64*scale)):new Size((int)(56*scale),(int)((n*48+10)*scale));
        var rect=horizontal?new Rectangle(area.Left+(area.Width-size.Width)/2,area.Bottom-size.Height-4,size.Width,size.Height):
            new Rectangle(area.Right-size.Width-6,area.Top+(area.Height-size.Height)/2,size.Width,size.Height);
        if(Bounds!=rect){
            Bounds=rect;
            using(var p=new GraphicsPath()){
                int d=26;
                p.AddArc(0,0,d,d,180,90);p.AddArc(Width-d,0,d,d,270,90);
                p.AddArc(Width-d,Height-d,d,d,0,90);p.AddArc(0,Height-d,d,d,90,90);p.CloseFigure();
                var old=Region;Region=new Region(p);if(old!=null)old.Dispose();
            }
        }
        if(!Visible){Show();Invalidate();}
    }
    int Index(Point p){return horizontal?((int)(p.X/scale)-6)/52:((int)(p.Y/scale)-5)/48;}
    protected override void OnMouseMove(MouseEventArgs e){
        int n=Index(e.Location);
        if(hover==n)return;hover=n;
        string name=folded?"展开":n==0?"回到景匣":n>pinned.Length?"收起":(catalog.Get(pinned[n-1])??new Catalog.Entry{name="空位"}).name;
        hints.SetToolTip(this,name);Invalidate();
    }
    protected override void OnMouseLeave(EventArgs e){hover=-1;Invalidate();}
    protected override void OnMouseClick(MouseEventArgs e){
        int n=Index(e.Location);
        if(folded||(!horizontal&&n>pinned.Length)){Fold();}
        else if(n==0||n>pinned.Length||e.Button==MouseButtons.Right||catalog.Get(pinned[n-1])==null)home();
        else launch(pinned[n-1]);
    }
    protected override void OnPaint(PaintEventArgs e){
        var g=e.Graphics;g.ScaleTransform(scale,scale);g.SmoothingMode=SmoothingMode.AntiAlias;g.InterpolationMode=InterpolationMode.HighQualityBicubic;
        int count=folded?1:pinned.Length+(horizontal?1:2);
        for(int n=0;n<count;n++){
            int x=horizontal?32+n*52:28,y=horizontal?32:29+n*48;
            if(n==hover)using(var brush=new SolidBrush(Color.FromArgb(58,154,224,220)))g.FillEllipse(brush,x-21,y-21,42,42);
            if(folded||n>pinned.Length){int a=folded?-1:1;using(var pen=new Pen(Color.LightCyan,2))g.DrawLines(pen,new[]{new Point(x-a*4,y-7),new Point(x+a*4,y),new Point(x-a*4,y+7)});continue;}
            var item=n==0?null:catalog.Get(pinned[n-1]);
            string key=n==0?"mark":item!=null?item.id:"";
            string file=n==0?Files.Rel("ui","mark.png"):Files.PathIn("Media","icons",key+".png");
            if(!cache.ContainsKey(key)&&File.Exists(file)){
                try{using(var img=Image.FromFile(file))cache[key]=new Bitmap(img);}catch{}
            }
            if(cache.ContainsKey(key))g.DrawImage(cache[key],x-16,y-16,32,32);
            else TextRenderer.DrawText(g,item==null?"+":item.name.Substring(0,1),SystemFonts.MessageBoxFont,new Rectangle(x-16,y-16,32,32),Color.White,TextFormatFlags.HorizontalCenter|TextFormatFlags.VerticalCenter);
        }
    }
    protected override void Dispose(bool disposing){
        if(disposing){if(bottom!=null)bottom.Dispose();hints.Dispose();foreach(var img in cache.Values)img.Dispose();cache.Clear();}
        base.Dispose(disposing);
    }
}
}
