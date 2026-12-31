using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Drawing;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Win32;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using Map=System.Collections.Generic.Dictionary<string,object>;
using UiTimer=System.Windows.Forms.Timer;

[assembly:System.Reflection.AssemblyTitle("景匣 · ScenePack")]
[assembly:System.Reflection.AssemblyProduct("ScenePack for Windows")]
[assembly:System.Reflection.AssemblyVersion("1.0.0.0")]
[assembly:System.Reflection.AssemblyFileVersion("1.0.0.0")]
[assembly:System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.8")]

namespace ScenePack {
static class Program {
    [STAThread]
    static int Main(string[] args){
        AppContext.SetSwitch("Switch.System.IO.UseLegacyPathHandling",false);
        AppContext.SetSwitch("Switch.System.IO.BlockLongPaths",false);
        Application.EnableVisualStyles();Application.SetCompatibleTextRenderingDefault(false);
#if VERIFY
        if(args.Length>=2&&args[0]=="--verify"){
            Files.TestOutput=Path.GetFullPath(args[1]);
            Directory.CreateDirectory(Files.TestOutput);
            Files.Data=Path.Combine(Files.TestOutput,"profile");
        }
#endif
        Directory.CreateDirectory(Files.Data);
        Application.ThreadException+=(sender,e)=>Files.Log(e.Exception.ToString());
        bool first;
        using(var guard=new Mutex(true,@"Local\ScenePack."+Files.Key(Files.Data),out first)){
            try{
                if(first&&args.Contains("--quit"))return 0;
                if(!first){
                    string queue=Files.PathIn("Requests");Directory.CreateDirectory(queue);
                    var input=Requests(args);
                    Files.Write(Path.Combine(queue,Guid.NewGuid().ToString("N")+".json"),Files.Json().Serialize(input));
                    return 0;
                }
                using(var main=new Host(args))Application.Run(main);
                return Environment.ExitCode;
            }catch(Exception ex){
                Files.Log(ex.ToString());
                if(!Files.Testing)MessageBox.Show(ex.Message,"景匣启动失败",MessageBoxButtons.OK,MessageBoxIcon.Error);
                return 1;
            }finally{if(first)guard.ReleaseMutex();}
        }
    }
    public static string[] Requests(string[] args){
        var values=args.Where(ValidInput).Select(Path.GetFullPath).ToList();
        int k=Array.IndexOf(args,"--theme");
        if(k>=0&&k+1<args.Length&&System.Text.RegularExpressions.Regex.IsMatch(args[k+1],"^[a-f0-9]{64}$"))
            values.Add("theme="+args[k+1]);
        foreach(var page in new[]{"apps","library","settings","files","studio","inventory","restore","undo","motion","links","quit"})
            if(args.Contains("--"+page))values.Add("page="+(page=="inventory"?"apps":page));
        return values.ToArray();
    }
    public static bool ValidInput(string s){
        return !String.IsNullOrEmpty(s)&&(s.EndsWith(".scenepack",StringComparison.OrdinalIgnoreCase)||
            s.EndsWith(".blockskin",StringComparison.OrdinalIgnoreCase))&&File.Exists(s);
    }
}
internal sealed partial class Host:Form {
    readonly WebView2 web=new WebView2();
    readonly Catalog apps=new Catalog();
    readonly SemaphoreSlim engine=new SemaphoreSlim(1,1);
    readonly UiTimer tick=new UiTimer{Interval=700};
    readonly string[] args;
    readonly Icon logo;
    readonly Cabinet files=new Cabinet();
    NotifyIcon tray;
    FloatingDock dock;
    FocusOutline outline;
    bool highlight;
    Color edgeColor=Color.Turquoise;
    string shortcut="";
    bool live,closing,backgroundMode,stayTray,fullscreen,returnOnClose;
    bool locked,openingDialog;
    int interval,activeDisplay;
    Rectangle normal;
    string requested;
    IntPtr track=IntPtr.Zero;
    DateTime launchedAt;
    bool flipped;
    string prefFile=Files.PathIn("settings.json");
    string[] lastPins=new string[0];
    bool displayRail,displayEdge;
    int idleMinutes;
    bool idleShown;
    public Host(string[] input){
        args=input;
        Text="景匣 · ScenePack";BackColor=Color.FromArgb(9,25,38);
        logo=new Icon(Files.Rel("ScenePack.ico"),64,64);Icon=logo;
        FormBorderStyle=FormBorderStyle.None;StartPosition=FormStartPosition.Manual;
        MinimumSize=new Size(760,520);
        var areas=Screen.AllScreens;
        activeDisplay=Array.IndexOf(areas,Screen.PrimaryScreen);
        try{
            var m=Files.Read(prefFile);
            int n;
            if(Int32.TryParse(m.Get("display"),out n)&&n>=0&&n<areas.Length)activeDisplay=n;
        }catch(Exception e){Files.Log(e.Message);}
        if(activeDisplay<0)activeDisplay=0;
        var work=areas[activeDisplay].WorkingArea;
        normal=Windowed(work);
        Bounds=Files.Testing?new Rectangle(0,0,1440,900):work;
        if(Files.Testing){ShowInTaskbar=false;Opacity=0;}
        web.DefaultBackgroundColor=BackColor;web.Dock=DockStyle.Fill;
        web.AllowExternalDrop=true;Controls.Add(web);
        if(!Files.Testing){
            var menu=new ContextMenuStrip();
            menu.Items.Add("回到景匣",null,delegate{Reveal("scene");});
            menu.Items.Add("应用图鉴",null,delegate{Reveal("apps");});
            menu.Items.Add("主题库",null,delegate{Reveal("library");});
            menu.Items.Add("文件柜",null,delegate{Reveal("files");});
            menu.Items.Add("设置与恢复",null,delegate{Reveal("settings");});
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("暂时隐藏",null,delegate{Hide();});
            menu.Items.Add("退出景匣",null,delegate{Quit();});
            tray=new NotifyIcon{Icon=logo,Text="景匣 · ScenePack",ContextMenuStrip=menu,Visible=true};
            tray.MouseClick+=(o,e)=>{if(e.Button==MouseButtons.Left)Reveal("scene");};
            SystemEvents.SessionSwitch+=Session;
            SystemEvents.DisplaySettingsChanged+=DisplayChanged;
            SystemEvents.PowerModeChanged+=PowerChanged;
            dock=new FloatingDock(apps,LaunchFromDock,()=>Reveal("scene"));
            outline=new FocusOutline();
        }
        tick.Tick+=OnTick;
        Shown+=LoadWeb;
        Activated+=(s,e)=>{if(dock!=null)dock.Hide();};
        Deactivate+=(s,e)=>{
            if(backgroundMode&&Visible&&!openingDialog&&WindowState!=FormWindowState.Minimized&& !closing)
                Win.Bottom(Handle);
        };
        Resize+=(s,e)=>{if(live&&!closing)Emit("window",WindowInfo());};
        VisibleChanged+=(s,e)=>{if(live&&!closing)Emit("window",WindowInfo());};
    }
    static Rectangle Centered(Rectangle space,int w,int h){
        w=Math.Max(760,w);h=Math.Max(520,h);
        return new Rectangle(space.Left+(space.Width-w)/2,space.Top+(space.Height-h)/2,w,h);
    }
    protected override bool ShowWithoutActivation {get{return Files.Testing||(args!=null&&args.Contains("--tray")&&!live);}}
    Rectangle Windowed(Rectangle work){
        float scale;
        using(var gr=Graphics.FromHwnd(IntPtr.Zero))scale=gr.DpiX/96f;
        if(!Files.Testing)MinimumSize=new Size(Math.Min(work.Width,(int)(735*scale)),Math.Min(work.Height,(int)(485*scale)));
        return Centered(work,Math.Min((int)(work.Width*.86),(int)(1300*scale)),Math.Min((int)(work.Height*.86),(int)(820*scale)));
    }
    internal Screen Current {
        get {return Screen.AllScreens[Math.Max(0,Math.Min(activeDisplay,Screen.AllScreens.Length-1))];}
    }
    object WindowInfo(){
        return new {maximized=Bounds==Current.WorkingArea||fullscreen,full=fullscreen,
            display=activeDisplay,displays=Screen.AllScreens.Select((x,i)=>new {id=i,w=x.Bounds.Width,h=x.Bounds.Height,main=x.Primary}).ToArray(),
            minimized=WindowState==FormWindowState.Minimized||!Visible,hotkey=shortcut,wallpaper=Wall.Active,startup=File.Exists(Files.Startup)};
    }
    async void LoadWeb(object sender,EventArgs e){
        try{
            if(!Files.Testing&&args.Contains("--tray"))Hide();
            Directory.CreateDirectory(Files.Media);
            var env=await CoreWebView2Environment.CreateAsync(null,Files.PathIn("WebView"),new CoreWebView2EnvironmentOptions());
            await web.EnsureCoreWebView2Async(env);
            var core=web.CoreWebView2;
            core.Settings.AreDefaultContextMenusEnabled=false;
            core.Settings.IsStatusBarEnabled=false;
            core.Settings.IsZoomControlEnabled=false;
            core.Settings.IsPinchZoomEnabled=false;
            core.Settings.IsSwipeNavigationEnabled=false;
            core.Settings.IsNonClientRegionSupportEnabled=true;
            core.Settings.AreBrowserAcceleratorKeysEnabled=false;
            core.Settings.AreDevToolsEnabled=false;
            core.Settings.AreHostObjectsAllowed=false;
            core.Settings.IsGeneralAutofillEnabled=false;
            core.Settings.IsPasswordAutosaveEnabled=false;
            core.SetVirtualHostNameToFolderMapping("scene.local",Files.Rel("ui"),CoreWebView2HostResourceAccessKind.Deny);
            core.SetVirtualHostNameToFolderMapping("media.scene.local",Files.Media,CoreWebView2HostResourceAccessKind.Allow);
            core.NewWindowRequested+=(o,v)=>v.Handled=true;
            core.PermissionRequested+=(o,v)=>v.State=CoreWebView2PermissionState.Deny;
            core.DownloadStarting+=(o,v)=>v.Cancel=true;
            core.NavigationStarting+=(o,v)=>{if(v.Uri!="https://scene.local/index.html")v.Cancel=true;};
            core.WebMessageReceived+=Receive;
            core.ProcessFailed+=(o,v)=>{Files.Log("WebView2 "+v.ProcessFailedKind);if(v.ProcessFailedKind==CoreWebView2ProcessFailedKind.RenderProcessExited)web.Reload();};
            core.NavigationCompleted+=async (o,v)=>{
                if(!v.IsSuccess){Files.Log("Navigation "+v.WebErrorStatus);return;}
                if(Files.Testing)await Verify();
            };
            core.Navigate("https://scene.local/index.html");
            tick.Start();
        }catch(Exception ex){
            Files.Log(ex.ToString());Environment.ExitCode=3;
            if(!Files.Testing)MessageBox.Show("请确认已安装 Microsoft Edge WebView2 运行时。\n"+ex.Message,"景匣",MessageBoxButtons.OK,MessageBoxIcon.Error);
            Quit();
        }
    }
    void Emit(string topic,object data){
        if(!closing&&web.CoreWebView2!=null)web.CoreWebView2.PostWebMessageAsJson(Files.Json().Serialize(new {topic=topic,value=data}));
    }
    async Task<object> Engine(Map m){
        await engine.WaitAsync();
        try{return await Task.Run(()=>Files.Bridge(m));}
        finally{engine.Release();}
    }
    async void Receive(object sender,CoreWebView2WebMessageReceivedEventArgs e){
        if(closing||e.Source!="https://scene.local/index.html")return;
        int id=0;
        try{
            var m=Files.Json().Deserialize<Map>(e.WebMessageAsJson);
            id=Convert.ToInt32(m["id"]);
            object value;
            if(m.Get("op")=="dropped"){
                var f=e.AdditionalObjects.OfType<CoreWebView2File>().FirstOrDefault();
                value=f!=null&&Program.ValidInput(f.Path)?await Import(f.Path):null;
            }else value=await Dispatch(m);
            if(!closing)web.CoreWebView2.PostWebMessageAsJson(Files.Json().Serialize(new {id=id,ok=true,value=value}));
        }catch(Exception ex){
            if(Files.Testing)Files.Log(ex.ToString());
            if(!closing&&web.CoreWebView2!=null)web.CoreWebView2.PostWebMessageAsJson(Files.Json().Serialize(new {id=id,ok=false,error=ex.Message}));
        }
    }
    async Task<object> Import(string path){
        return await Engine(new Map{{"op","import"},{"file",path}});
    }
    async void Deliver(string[] names){
        if(names.Length==0)Reveal("scene");
        foreach(var name in names.Where(n=>n.StartsWith("page="))){
            if(name=="page=quit")Emit("requestQuit",true);
            else Reveal(name.Substring(5));
        }
        foreach(var name in names.Where(n=>n.StartsWith("theme="))){Reveal("scene");Emit("theme",name.Substring(6));}
        foreach(var path in names.Where(Program.ValidInput)){
            try{
                var t=await Import(path);Reveal("library");Emit("imported",t);
            }catch(Exception ex){Reveal("library");Emit("notice",ex.Message);}
        }
    }
    void Hotkey(bool on){
        if(Files.Testing)return;
        if(!on){Win.UnregisterHotKey(Handle,432);shortcut="";return;}
        if(shortcut.Length!=0)return;
        foreach(Keys key in new[]{Keys.A,Keys.S,Keys.J}){
            if(Win.RegisterHotKey(Handle,432,0x4000|3,(uint)key)){
                shortcut="Ctrl + Alt + "+key;break;
            }
        }
    }
    protected override void WndProc(ref Message m){
        if(m.Msg==0x312&&m.WParam.ToInt32()==432){Reveal("scene");return;}
        if(m.Msg==0x84&&web!=null&&!fullscreen&&Bounds!=Current.WorkingArea){
            var p=PointToClient(Cursor.Position);
            int x=p.X<7?-1:p.X>=Width-7?1:0,y=p.Y<7?-1:p.Y>=Height-7?1:0;
            if(x!=0||y!=0){m.Result=(IntPtr)(y<0?13+x:y>0?16+x:x<0?10:11);return;}
        }
        base.WndProc(ref m);
    }
    void DisplayChanged(object s,EventArgs e){
        if(IsDisposed||closing)return;
        BeginInvoke((Action)delegate{
            activeDisplay=Math.Min(activeDisplay,Screen.AllScreens.Length-1);
            if(!Files.Testing)Bounds=fullscreen?Current.Bounds:Current.WorkingArea;
            Emit("window",WindowInfo());
        });
    }
    void PowerChanged(object s,PowerModeChangedEventArgs e){
        if(IsDisposed||closing||!IsHandleCreated)return;
        BeginInvoke((Action)delegate{
            if(live)Emit("battery",SystemInformation.PowerStatus.PowerLineStatus==PowerLineStatus.Offline);
        });
    }
    void Session(object s,SessionSwitchEventArgs e){
        if(IsDisposed||closing)return;
        BeginInvoke((Action)delegate{
            if(e.Reason==SessionSwitchReason.SessionLock){locked=true;Emit("locked",true);if(dock!=null)dock.Conceal();}
            if(e.Reason==SessionSwitchReason.SessionUnlock){locked=false;Emit("locked",false);Emit("unlock",true);}
            if(outline!=null)outline.EnableOutline(Handle,highlight&&!locked,edgeColor);
        });
    }
    void Reveal(string page){
        if(closing)return;
        requested=null;track=IntPtr.Zero;
        if(!Visible)Show();
        if(WindowState==FormWindowState.Minimized)WindowState=FormWindowState.Normal;
        Activate();Win.Bring(Handle);web.Focus();
        if(!String.IsNullOrWhiteSpace(page))Emit("page",page);
        Emit("window",WindowInfo());
    }
    void ToggleMax(){
        if(fullscreen){fullscreen=false;Bounds=Current.WorkingArea;}
        else if(Bounds==Current.WorkingArea)Bounds=normal;
        else{normal=Bounds;activeDisplay=Array.IndexOf(Screen.AllScreens,Screen.FromControl(this));if(activeDisplay<0)activeDisplay=0;Bounds=Current.WorkingArea;}
        Emit("window",WindowInfo());
    }
    void ToggleFull(){
        fullscreen=!fullscreen;Bounds=fullscreen?Current.Bounds:Current.WorkingArea;
        Emit("window",WindowInfo());
    }
    void LaunchFromDock(string id){
        try{Launch(id,false);}catch(Exception ex){if(tray!=null)tray.ShowBalloonTip(1600,"景匣",ex.Message,ToolTipIcon.Info);}
    }
    void Launch(string id,bool fresh){
        if(Files.Testing)return;
        track=apps.Launch(id,fresh);
        launchedAt=DateTime.UtcNow;
        requested=returnOnClose?id:null;
        flipped=track!=IntPtr.Zero;
        if(backgroundMode)Win.Bottom(Handle);
        else WindowState=FormWindowState.Minimized;
    }
    void Track(){
        if(requested==null||openingDialog||locked)return;
        var span=(DateTime.UtcNow-launchedAt).TotalSeconds;
        IntPtr foreground=Win.GetForegroundWindow();
        var entry=apps.Get(requested);
        if(entry==null||(!flipped&&span>9)){requested=null;return;}
        if(!flipped){
            if(foreground!=Handle&&entry.Matches(foreground)){
                track=foreground;flipped=true;
            }
            return;
        }
        if(span<1)return;
        bool gone=!Win.IsWindow(track)||Win.IsIconic(track)||!Win.IsWindowVisible(track);
        if(foreground!=track&&foreground!=Handle&&entry.Matches(foreground)){
            track=foreground;return;
        }
        if(gone){Reveal("scene");return;}
        // Switching to another open application cancels the automatic return.
        if(foreground!=track&&foreground!=Handle&&foreground!=IntPtr.Zero&&!Win.IsShellWindow(foreground))requested=null;
    }
    bool scanning;
    async Task<object> Scan(){
        if(scanning)return apps.Views();
        scanning=true;
        try{
            var rows=await Win.STA(()=>apps.Scan());
            return rows;
        }finally{scanning=false;}
    }
    void OnTick(object sender,EventArgs e){
        if(closing||!live||Files.Testing)return;
        interval++;
        if(!openingDialog){
            string dir=Files.PathIn("Requests");
            if(Directory.Exists(dir))foreach(string path in Directory.GetFiles(dir,"*.json").Take(3)){
                try{string[] names=Files.Json().Deserialize<string[]>(File.ReadAllText(path,Files.Utf8));File.Delete(path);Deliver(names);}
                catch(Exception ex){Files.Log(ex.Message);}
            }
        }
        if(locked)return;
        Track();
        if(interval%5==1&&!scanning)Emit("running",apps.Running().Keys.ToArray());
        if(dock!=null&&!openingDialog)dock.RefreshDock(displayRail,displayEdge,ActiveForm==this,Current,lastPins);
        if(ActiveForm==this&&idleMinutes>0&&!openingDialog){
            bool expired=Win.Idle()>idleMinutes*60000U;
            if(expired&&!idleShown)Emit("idle",true);
            idleShown=expired;
        }
    }
    void Quit(){
        if(closing)return;
        closing=true;Close();
    }
    protected override void OnFormClosing(FormClosingEventArgs e){
        if(!closing&&e.CloseReason==CloseReason.UserClosing&&stayTray&&!Files.Testing){
            e.Cancel=true;Hide();return;
        }
        closing=true;tick.Stop();
        Files.CleanInputs();
        if(!Files.Testing){SystemEvents.SessionSwitch-=Session;SystemEvents.DisplaySettingsChanged-=DisplayChanged;SystemEvents.PowerModeChanged-=PowerChanged;Hotkey(false);}
        if(tray!=null){tray.Visible=false;tray.Dispose();}
        if(!Files.Testing){try{File.Delete(Files.PathIn("runtime.json"));}catch(Exception ex){Files.Log(ex.Message);}}
        if(dock!=null)dock.Dispose();
        if(outline!=null)outline.Dispose();
        base.OnFormClosing(e);
    }
    protected override void Dispose(bool disposing){
        if(disposing){tick.Dispose();logo.Dispose();}
        base.Dispose(disposing);
    }
}
}
