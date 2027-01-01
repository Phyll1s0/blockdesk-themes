using System;
using System.Collections.Generic;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using Map=System.Collections.Generic.Dictionary<string,object>;

namespace ScenePack {
// A separate, unowned surface. Neither the Explorer process nor its windows are
// modified. Only the normal Host may run RPCs, launch apps or write settings.
internal sealed class DesktopLayer:Form {
    const string Url=Host.HomeUrl+"?desktop";
    const int WS_EX_TOOLWINDOW=0x80,WS_EX_NOACTIVATE=0x08000000;
    const int WM_MOUSEACTIVATE=0x21,WM_WINDOWPOSCHANGING=0x46,MA_NOACTIVATE=3;
    const uint SWP_NOZORDER=4;
    [DllImport("user32.dll")]static extern IntPtr GetWindow(IntPtr h,uint command);
    [DllImport("user32.dll")]static extern int GetWindowLong(IntPtr handle,int index);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)]
    static extern IntPtr FindWindowEx(IntPtr parent,IntPtr after,string cls,string title);
    const uint EVENT_SYSTEM_FOREGROUND=3;
    delegate void ForegroundCallback(IntPtr hook,uint kind,IntPtr window,int obj,int child,uint thread,uint time);
    [DllImport("user32.dll")]static extern IntPtr SetWinEventHook(uint first,uint last,IntPtr dll,
        ForegroundCallback callback,uint process,uint thread,uint flags);
    [DllImport("user32.dll")]static extern bool UnhookWinEvent(IntPtr hook);
    static readonly IntPtr BottomWindow=new IntPtr(1);
    readonly WebView2 view=new WebView2();
    readonly Action<Map> input;
    readonly Action painted;
    readonly Action returnToWindows;
    readonly Action<string> fail;
    bool bridgeReady,firstFrame,covered,canShow,broken;
    bool placingAboveIcons;
    IntPtr raisedShell;
    readonly ForegroundCallback change;
    IntPtr subscription;
    bool updating;
    string snapshot;
    public bool Ready { get{return firstFrame&&!broken;} }
    public bool Covered { get{return covered;} }
    public DesktopLayer(Action<Map> input,Action painted,Action<string> fail,Action returnToWindows){
        this.input=input;this.painted=painted;this.fail=fail;
        this.returnToWindows=returnToWindows;change=ForegroundChanged;
        Text="景匣 · 互动桌面";
        ShowInTaskbar=false;FormBorderStyle=FormBorderStyle.None;
        StartPosition=FormStartPosition.Manual;AutoScaleMode=AutoScaleMode.None;
        BackColor=Color.FromArgb(9,25,38);
        if(Files.Testing)Opacity=0;
        view.DefaultBackgroundColor=BackColor;
        view.AllowExternalDrop=false;view.Dock=DockStyle.Fill;
        Controls.Add(view);
        Deactivate+=(s,e)=>Post("blurDesktop",true);
    }
    protected override bool ShowWithoutActivation {get{return true;}}
    protected override void OnFormClosing(FormClosingEventArgs e){
        if(e.CloseReason==CloseReason.UserClosing){
            e.Cancel=true;
            returnToWindows();
        }
        base.OnFormClosing(e);
    }
    // Only listen for the foreground-window change notification. No input
    // monitoring. The existing placement tick remains a fallback if unavailable.
    void Subscribe(bool on){
        if(Files.Testing)return;
        if(on&&subscription==IntPtr.Zero){
            subscription=SetWinEventHook(EVENT_SYSTEM_FOREGROUND,EVENT_SYSTEM_FOREGROUND,
                IntPtr.Zero,change,0,0,0); // out of context, on this UI thread
        }else if(!on&&subscription!=IntPtr.Zero){
            UnhookWinEvent(subscription);subscription=IntPtr.Zero;
        }
    }
    void ForegroundChanged(IntPtr hook,uint kind,IntPtr window,int obj,int child,uint thread,uint time){
        if(!canShow||updating||IsDisposed||Disposing||!IsHandleCreated||hook!=subscription)return;
        updating=true;
        BeginInvoke((Action)delegate{
            updating=false;
            if(canShow&&!IsDisposed&&!Disposing)Arrange(Bounds,true,false);
        });
    }
    protected override void Dispose(bool disposing){
        if(disposing){canShow=false;Subscribe(false);}
        base.Dispose(disposing);
    }
    protected override CreateParams CreateParams {
        get{var cp=base.CreateParams;cp.ExStyle|=WS_EX_TOOLWINDOW|WS_EX_NOACTIVATE;return cp;}
    }
    protected override void WndProc(ref Message m){
        if(m.Msg==WM_MOUSEACTIVATE){
            // Deliver the click, but do not raise the scene over document windows.
            m.Result=(IntPtr)MA_NOACTIVATE;
            return;
        }
        if(m.Msg==WM_WINDOWPOSCHANGING&&m.LParam!=IntPtr.Zero&&!placingAboveIcons){
            // WINDOWPOS = HWND, HWND, four INTs, UINT flags. Only override
            // genuine z-order requests. Preserve size, DPI and visibility flags.
            int flags=Marshal.ReadInt32(m.LParam,2*IntPtr.Size+16);
            if((flags&SWP_NOZORDER)==0)
                Marshal.WriteIntPtr(m.LParam,IntPtr.Size,BottomWindow);
        }
        base.WndProc(ref m);
    }
    public async Task Initialize(CoreWebView2Environment environment){
        // Create the two native handles without displaying an unpainted frame.
        IntPtr handle=Handle,child=view.Handle;
        await view.EnsureCoreWebView2Async(environment);
        if(IsDisposed||Disposing)return;
        var core=view.CoreWebView2;
        Host.ConfigureWeb(core,Url);
        core.WebMessageReceived+=MessageFromScene;
        core.ProcessFailed+=(s,e)=>{
            if(e.ProcessFailedKind==CoreWebView2ProcessFailedKind.RenderProcessExited||
               e.ProcessFailedKind==CoreWebView2ProcessFailedKind.BrowserProcessExited)
                Fault("WebView2 "+e.ProcessFailedKind);
        };
        core.NavigationCompleted+=(s,e)=>{if(!e.IsSuccess)Fault("Navigation "+e.WebErrorStatus);};
        core.Navigate(Url);
    }
    void Fault(string reason){
        if(broken||IsDisposed||Disposing)return;
        broken=true;Subscribe(false);Hide();fail(reason);
    }
    public void UpdateScene(string json){
        if(snapshot==json)return;
        snapshot=json;
        if(bridgeReady&&!broken)view.CoreWebView2.PostWebMessageAsJson(snapshot);
    }
    public void Post(string topic,object value){
        if(!bridgeReady||broken||IsDisposed||Disposing)return;
        view.CoreWebView2.PostWebMessageAsJson(Files.Json().Serialize(new {topic=topic,value=value}));
    }
    void MessageFromScene(object sender,CoreWebView2WebMessageReceivedEventArgs args){
        if(args.Source!=Url||IsDisposed||Disposing||broken)return;
        try{
            string json=args.WebMessageAsJson;
            if(json.Length>4096)return;
            var m=Files.Json().Deserialize<Map>(json);
            switch(m.Get("op")){
                case "surfaceReady":
                    bridgeReady=true;
                    if(snapshot!=null)view.CoreWebView2.PostWebMessageAsJson(snapshot);
                    break;
                case "painted":
                    if(!firstFrame&&bridgeReady&&snapshot!=null){firstFrame=true;painted();}
                    break;
                case "failed":Fault(m.Get("message"));break;
                case "keys":
                    // Only an explicit click on empty sky asks for keyboard focus.
                    // Buttons and the dock do not activate the desktop window.
                    if(!Files.Testing)FocusScene();
                    break;
                case "input":if(Visible&&canShow&&firstFrame)input(m);break;
            }
        }catch(Exception ex){Fault(ex.Message);}
    }
    public bool FocusScene(){
        if(!Visible||!canShow||!Ready)return false;
        if(!Files.Testing)Win.SetForegroundWindow(Handle);
        view.Focus();
        Win.Bottom(Handle);
        bool focused=ContainsFocus&&(Files.Testing||Win.GetForegroundWindow()==Handle);
        Post("keyboard",focused);
        return focused;
    }
    // Show Desktop may place the shell in front of non-minimizable windows.
    // Re-anchor *our* surface immediately above that icon host while it is
    // foreground. Never move the shell, reparent into Explorer, or go topmost.
    internal void FollowShell(IntPtr iconHost){
        if(iconHost==IntPtr.Zero){
            if(raisedShell!=IntPtr.Zero){raisedShell=IntPtr.Zero;Win.Bottom(Handle);}
            return;
        }
        bool behind=false;
        Win.EnumWindows((h,unused)=>{
            if(h==Handle)return false;
            if(h==iconHost){behind=true;return false;}
            return true;
        },IntPtr.Zero);
        if(!behind)return;
        IntPtr prev=GetWindow(iconHost,3); // GW_HWNDPREV
        if(prev==Handle)return;
        // Only the bottom of the topmost group may abut the shell. In this
        // case use HWND_TOP of the ordinary group, never a topmost sibling.
        if(prev!=IntPtr.Zero&&(GetWindowLong(prev,-20)&8)!=0)prev=IntPtr.Zero;
        placingAboveIcons=true;
        try{
            if(Win.SetWindowPos(Handle,prev,0,0,0,0,0x213))raisedShell=iconHost;
        }finally{placingAboveIcons=false;}
    }
    public void Arrange(Rectangle work,bool enabled,bool reanchor){
        if(IsDisposed||Disposing||broken)return;
        canShow=enabled;
        if(!enabled){
            Subscribe(false);
            if(Visible)Hide();
            Cover(true);return;
        }
        if(Bounds!=work){Bounds=work;reanchor=true;}
        if(!Ready)return;
        Subscribe(true);
        if(!Visible){Show();reanchor=true;}
        if(Win.IsIconic(Handle)){Win.ShowWindowAsync(Handle,4);reanchor=true;}
        if(reanchor)Win.Bottom(Handle);
        IntPtr front=Win.GetForegroundWindow();
        string kind=Win.Class(front);
        bool icons=(kind=="Progman"||kind=="WorkerW")&&FindWindowEx(front,IntPtr.Zero,"SHELLDLL_DefView",null)!=IntPtr.Zero;
        if(icons||raisedShell!=IntPtr.Zero)FollowShell(icons?front:IntPtr.Zero);
        Rect r;
        bool obscured=front!=IntPtr.Zero&&front!=Handle&&!Win.IsShellWindow(front)&&
            Win.IsWindowVisible(front)&&!Win.IsIconic(front)&&Win.GetWindowRect(front,out r)&&
            r.left<=work.Left&&r.top<=work.Top&&r.right>=work.Right&&r.bottom>=work.Bottom;
        Cover(!Files.Testing&&obscured);
    }
    void Cover(bool value){
        if(covered==value)return;
        covered=value;
        Post("covered",value);
    }
#if VERIFY
    internal CoreWebView2 Renderer {get{return view.CoreWebView2;}}
    internal double TestZoom {set{view.ZoomFactor=value;}}
#endif
}
}
