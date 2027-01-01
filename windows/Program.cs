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
[assembly:System.Reflection.AssemblyVersion("1.1.0.0")]
[assembly:System.Reflection.AssemblyFileVersion("1.1.0.0")]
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
                if(first&&(args.Contains("--quit")||args.Contains("--native")))return 0;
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
        foreach(var page in new[]{"apps","library","settings","files","studio","inventory","restore","undo","motion","links","desktop","native","window","quit"})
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
    bool flipped,trackDesktop;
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
            StartupMode(m);
            int n;
            if(Int32.TryParse(m.Get("display"),out n)&&n>=0&&n<areas.Length)activeDisplay=n;
        }catch(Exception e){Files.Log(e.Message);StartupMode(new Map());}
        if(activeDisplay<0)activeDisplay=0;
        var work=areas[activeDisplay].WorkingArea;
        normal=Windowed(work);
        Bounds=Files.Testing?new Rectangle(0,0,1440,900):work;
        if(quietStartup)Opacity=0;
        if(Files.Testing){ShowInTaskbar=false;Opacity=0;}
        web.DefaultBackgroundColor=BackColor;web.Dock=DockStyle.Fill;
        web.AllowExternalDrop=true;Controls.Add(web);
        if(!Files.Testing){
            var menu=new ContextMenuStrip();
            AddDesktopMenu(menu);
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("回到景匣",null,delegate{if(DesktopVisible)Park();else Reveal("scene");});
            menu.Items.Add("应用图鉴",null,delegate{Reveal("apps");});
            menu.Items.Add("主题库",null,delegate{Reveal("library");});
            menu.Items.Add("文件柜",null,delegate{Reveal("files");});
            menu.Items.Add("设置与恢复",null,delegate{Reveal("settings");});
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("隐藏操作窗口",null,delegate{Hide();});
            menu.Items.Add("退出景匣",null,delegate{Emit("requestQuit",true);});
            tray=new NotifyIcon{Icon=logo,Text="景匣 · ScenePack",ContextMenuStrip=menu,Visible=true};
            tray.MouseClick+=(o,e)=>{if(e.Button==MouseButtons.Left)ReturnShortcut();};
            SystemEvents.SessionSwitch+=Session;
            SystemEvents.DisplaySettingsChanged+=DisplayChanged;
            SystemEvents.PowerModeChanged+=PowerChanged;
            dock=new FloatingDock(apps,LaunchFromDock,ReturnShortcut);
            outline=new FocusOutline();
        }
        tick.Tick+=OnTick;
        Shown+=LoadWeb;
        Activated+=(s,e)=>{if(dock!=null)dock.Hide();};
        Deactivate+=(s,e)=>{
            if(DesktopVisible&&Visible&&!openingDialog&&!closing)Emit("panelBlur",true);
            if(backgroundMode&&!DesktopVisible&&Visible&&!openingDialog&&WindowState!=FormWindowState.Minimized&& !closing)
                Win.Bottom(Handle);
        };
        Resize+=(s,e)=>{if(live&&!closing)Emit("window",WindowInfo());};
        VisibleChanged+=(s,e)=>{if(live&&!closing)Emit("window",WindowInfo());};
    }
    static Rectangle Centered(Rectangle space,int w,int h){
        w=Math.Max(760,w);h=Math.Max(520,h);
        return new Rectangle(space.Left+(space.Width-w)/2,space.Top+(space.Height-h)/2,w,h);
    }
    protected override bool ShowWithoutActivation {get{return Files.Testing||(quietStartup&&!live);}}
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
            desktopVisible=DesktopVisible,desktopHidden=desktopHidden,desktopFailed=desktopFailed,
            conflicts=keyConflicts.ToArray(),
            display=activeDisplay,displays=Screen.AllScreens.Select((x,i)=>new {id=i,w=x.Bounds.Width,h=x.Bounds.Height,main=x.Primary}).ToArray(),
            minimized=WindowState==FormWindowState.Minimized||!Visible,hotkey=shortcut,wallpaper=Wall.Active,startup=File.Exists(Files.Startup)};
    }
    internal const string HomeUrl="https://scene.local/index.html";
    internal static void ConfigureWeb(CoreWebView2 core,string location){
            core.Settings.AreDefaultContextMenusEnabled=false;
            core.Settings.IsStatusBarEnabled=false;
            core.Settings.IsZoomControlEnabled=false;
            core.Settings.IsPinchZoomEnabled=false;
            core.Settings.IsSwipeNavigationEnabled=false;
            core.Settings.IsNonClientRegionSupportEnabled=location==HomeUrl;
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
            core.NavigationStarting+=(o,v)=>{if(v.Uri!=location)v.Cancel=true;};
    }
    async void LoadWeb(object sender,EventArgs e){
        try{
            if(quietStartup){Hide();Opacity=1;}
            Directory.CreateDirectory(Files.Media);
            var env=await CoreWebView2Environment.CreateAsync(null,Files.PathIn("WebView"),new CoreWebView2EnvironmentOptions());
            await web.EnsureCoreWebView2Async(env);
            var core=web.CoreWebView2;
            ConfigureWeb(core,HomeUrl);
            core.WebMessageReceived+=Receive;
            core.ProcessFailed+=(o,v)=>{Files.Log("WebView2 "+v.ProcessFailedKind);if(v.ProcessFailedKind==CoreWebView2ProcessFailedKind.RenderProcessExited)web.Reload();};
            core.NavigationCompleted+=async (o,v)=>{
                if(!v.IsSuccess){Files.Log("Navigation "+v.WebErrorStatus);return;}
                if(Files.Testing)await Verify();
            };
            core.Navigate(HomeUrl);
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
        if(closing||e.Source!=HomeUrl)return;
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
        if(names.Length==0)ReturnShortcut();
        foreach(var name in names.Where(n=>n.StartsWith("page="))){
            if(name=="page=quit")Emit("requestQuit",true);
            else if(name=="page=desktop"||name=="page=native"||name=="page=window")DesktopCommand(name.Substring(5));
            else Reveal(name.Substring(5));
        }
        foreach(var name in names.Where(n=>n.StartsWith("theme="))){
            if(DesktopWanted)Emit("desktopTheme",name.Substring(6));
            else{Reveal("scene");Emit("theme",name.Substring(6));}
        }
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
    readonly Keys[] extraBindings={Keys.L,Keys.D1,Keys.D2,Keys.D3,Keys.D4,Keys.D};
    readonly List<string> keyConflicts=new List<string>();
    bool extraKeys;
    void DesktopKeys(bool on){
        if(extraKeys==on)return;
        extraKeys=on;keyConflicts.Clear();
        if(Files.Testing)return;
        for(int i=0;i<extraBindings.Length;i++){
            if(!on){Win.UnregisterHotKey(Handle,440+i);continue;}
            if(!Win.RegisterHotKey(Handle,440+i,0x4000|3,(uint)extraBindings[i]))
                keyConflicts.Add("Ctrl + Alt + "+(i>=1&&i<=4?i.ToString():extraBindings[i].ToString()));
        }
    }
    void ExtraKey(int index){
        if(!extraKeys||locked||closing||openingDialog)return;
        if(index==0)DesktopCommand(DesktopVisible?"native":"desktop");
        else if(index==5){if(displayRail&&dock!=null)dock.Fold();}
        else if(index>=1&&index<=4)Emit("quickSlot",index-1);
    }
    protected override void WndProc(ref Message m){
        if(m.Msg==0x312&&m.WParam.ToInt32()==432){ReturnShortcut();return;}
        if(m.Msg==0x312&&m.WParam.ToInt32()>=440&&m.WParam.ToInt32()<=445){ExtraKey(m.WParam.ToInt32()-440);return;}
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
            ArrangeDesktop(true);
            Emit("window",WindowInfo());
        });
    }
    void PowerChanged(object s,PowerModeChangedEventArgs e){
        if(IsDisposed||closing||!IsHandleCreated)return;
        BeginInvoke((Action)delegate{
            if(live)Emit("battery",SystemInformation.PowerStatus.PowerLineStatus==PowerLineStatus.Offline);
            if(e.Mode==PowerModes.Resume)ArrangeDesktop(true);
        });
    }
    void Session(object s,SessionSwitchEventArgs e){
        if(IsDisposed||closing)return;
        BeginInvoke((Action)delegate{
            if(e.Reason==SessionSwitchReason.SessionLock){locked=true;Emit("locked",true);if(dock!=null)dock.Conceal();}
            if(e.Reason==SessionSwitchReason.SessionUnlock){locked=false;Emit("locked",false);Emit("unlock",true);}
            ArrangeDesktop(true);WriteStatus();
            if(outline!=null)outline.EnableOutline(Handle,highlight&&!locked&&!desktopHidden,edgeColor);
        });
    }
    void Reveal(string page){
        if(closing)return;
        parkWhenReady=false;
        requested=null;track=IntPtr.Zero;
        if(!Visible)Show();
        if(WindowState==FormWindowState.Minimized)WindowState=FormWindowState.Normal;
        if(!Files.Testing){Activate();Win.Bring(Handle);web.Focus();}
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
    void Launch(string id,bool fresh,bool fromSurface=false){
        if(Files.Testing)return;
        track=apps.Launch(id,fresh);
        trackDesktop=DesktopVisible;
        launchedAt=DateTime.UtcNow;
        requested=returnOnClose?id:null;
        flipped=track!=IntPtr.Zero;
        if(trackDesktop){
            if(!fromSurface&&Visible)Park();
            return;
        }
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
        if(gone){
            requested=null;
            if(trackDesktop){
                if(DesktopVisible&&Win.IsShellWindow(foreground))surface.FocusScene();
            }else if(!DesktopVisible)Reveal("scene");
            return;
        }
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
        if(surface!=null)ArrangeDesktop(false);
        Track();
        if(interval%5==1&&!scanning)Emit("running",apps.Running().Keys.ToArray());
        bool onDesktop=DesktopVisible&&Win.GetForegroundWindow()==surface.Handle;
        if(dock!=null&&!openingDialog)dock.RefreshDock(displayRail,displayEdge,ActiveForm==this||onDesktop||desktopHidden,Current,lastPins);
        if((ActiveForm==this||onDesktop)&&idleMinutes>0&&!openingDialog){
            bool expired=Win.Idle()>idleMinutes*60000U;
            if(expired&&!idleShown){
                if(onDesktop)surface.Post("idle",true);else Emit("idle",true);
            }
            idleShown=expired;
        }else idleShown=false;
    }
    void Quit(){
        if(closing)return;
        closing=true;Close();
    }
    protected override void OnFormClosing(FormClosingEventArgs e){
        if(!closing&&e.CloseReason==CloseReason.UserClosing&&!Files.Testing){
            if(stayTray){e.Cancel=true;Hide();return;}
            if(live){e.Cancel=true;Emit("requestQuit",true);return;}
        }
        closing=true;tick.Stop();
        StopDesktop();
        Files.CleanInputs();
        if(!Files.Testing){SystemEvents.SessionSwitch-=Session;SystemEvents.DisplaySettingsChanged-=DisplayChanged;SystemEvents.PowerModeChanged-=PowerChanged;Hotkey(false);DesktopKeys(false);}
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
