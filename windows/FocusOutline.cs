using System;
using System.Drawing;
using System.Windows.Forms;
using System.Runtime.InteropServices;

namespace ScenePack {
// An optional click-through border. It never changes the other window's settings.
internal sealed class FocusOutline:Form {
    [DllImport("dwmapi.dll")]static extern int DwmGetWindowAttribute(IntPtr hwnd,int attr,out Rect rect,int n);
    readonly Timer timer=new Timer{Interval=130};
    IntPtr own;
    internal FocusOutline(){
        ShowInTaskbar=false;StartPosition=FormStartPosition.Manual;TopMost=true;FormBorderStyle=FormBorderStyle.None;
        BackColor=Color.Turquoise;Opacity=.82;
        timer.Tick+=(sender,e)=>UpdateBorder();
    }
    protected override bool ShowWithoutActivation {get{return true;}}
    protected override CreateParams CreateParams {
        get{var cp=base.CreateParams;cp.ExStyle|=0x08000000|0x00080000|0x20|0x80;return cp;}
    }
    protected override void WndProc(ref Message m){
        if(m.Msg==0x84){m.Result=(IntPtr)(-1);return;}
        base.WndProc(ref m);
    }
    public void EnableOutline(IntPtr parent,bool enable,Color color){
        own=parent;BackColor=color;timer.Enabled=enable;
        if(!enable)Hide();
    }
    void UpdateBorder(){
        IntPtr h=Win.GetForegroundWindow();
        if(h==IntPtr.Zero||h==own||!Win.IsWindowVisible(h)||Win.IsShellWindow(h)||Win.IsIconic(h)||Win.GetWindowTextLength(h)==0){Hide();return;}
        Rect r;
        if(DwmGetWindowAttribute(h,9,out r,Marshal.SizeOf(typeof(Rect)))!=0&&!Win.GetWindowRect(h,out r)){Hide();return;}
        var rect=Rectangle.FromLTRB(r.left,r.top,r.right,r.bottom);
        var display=Screen.FromHandle(h);
        if(rect.Width<250||rect.Height<155||rect.Contains(display.Bounds)){Hide();return;}
        rect.Intersect(display.WorkingArea);
        if(rect.Width<250||rect.Height<155){Hide();return;}
        if(Bounds!=rect){
            Bounds=rect;
            var rim=new Region(ClientRectangle);
            var center=ClientRectangle;
            int thickness=Math.Max(2,DeviceDpi/48);
            center.Inflate(-thickness,-thickness);
            rim.Exclude(center);
            var prev=Region;Region=rim;if(prev!=null)prev.Dispose();
        }
        if(!Visible)Show();
    }
    protected override void Dispose(bool disposing){if(disposing)timer.Dispose();base.Dispose(disposing);}
}
}
