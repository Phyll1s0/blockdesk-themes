using System;
using System.Collections.Generic;
using System.Linq;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using Map = System.Collections.Generic.Dictionary<string,object>;

namespace ScenePack {
internal static class Win {
    [DllImport("user32.dll")]internal static extern bool RegisterHotKey(IntPtr wnd,int id,uint mods,uint key);
    [DllImport("user32.dll")]internal static extern bool UnregisterHotKey(IntPtr wnd,int id);
    [DllImport("user32.dll")]internal static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll")]internal static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")]internal static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")]internal static extern bool ShowWindowAsync(IntPtr h,int cmd);
    [DllImport("user32.dll")]internal static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")]internal static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")]internal static extern bool PostMessage(IntPtr h,uint id,IntPtr w,IntPtr l);
    [DllImport("user32.dll")]internal static extern bool SetWindowPos(IntPtr h,IntPtr after,int x,int y,int w,int ht,uint flags);
    [DllImport("user32.dll")]internal static extern uint GetWindowThreadProcessId(IntPtr h,out int pid);
    [DllImport("user32.dll")]internal static extern int GetWindowTextLength(IntPtr h);
    [DllImport("user32.dll")]internal static extern bool GetWindowRect(IntPtr h,out Rect r);
    [DllImport("user32.dll")]internal static extern bool EnumWindows(WindowCallback cb,IntPtr lparam);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)]internal static extern int GetClassName(IntPtr h,System.Text.StringBuilder name,int max);
    [DllImport("user32.dll")]internal static extern bool DestroyIcon(IntPtr handle);
    [DllImport("gdi32.dll")]internal static extern bool DeleteObject(IntPtr handle);
    [DllImport("user32.dll")]internal static extern bool ReleaseCapture();
    [DllImport("user32.dll")]internal static extern IntPtr SendMessage(IntPtr h,int m,IntPtr w,IntPtr l);
    [DllImport("kernel32.dll",SetLastError=true)]internal static extern IntPtr OpenProcess(uint access,bool inherit,int pid);
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode)]internal static extern bool QueryFullProcessImageName(IntPtr h,uint flags,System.Text.StringBuilder name,ref int len);
    [DllImport("kernel32.dll",ExactSpelling=true,CharSet=CharSet.Unicode)]
    static extern int GetApplicationUserModelId(IntPtr process,ref uint size,System.Text.StringBuilder id);
    [DllImport("kernel32.dll")]internal static extern bool CloseHandle(IntPtr h);
    [DllImport("user32.dll")]internal static extern bool GetLastInputInfo(ref LastInputInfo info);
    [StructLayout(LayoutKind.Sequential)]internal struct LastInputInfo{public uint size,tick;}
    internal delegate bool WindowCallback(IntPtr hwnd,IntPtr unused);
    internal static uint Idle(){
        var x=new LastInputInfo{size=8};
        return GetLastInputInfo(ref x)?unchecked((uint)Environment.TickCount-x.tick):0;
    }
    internal static string Class(IntPtr h){
        var x=new System.Text.StringBuilder(250);GetClassName(h,x,x.Capacity);return x.ToString();
    }
    internal static string Exe(IntPtr h,out string identity){
        identity="";
        int pid=0;GetWindowThreadProcessId(h,out pid);
        if(pid==0)return "";
        var proc=OpenProcess(0x1000,false,pid);
        if(proc==IntPtr.Zero)return "";
        try{
            var appId=new System.Text.StringBuilder(256);
            uint size=(uint)appId.Capacity;
            if(GetApplicationUserModelId(proc,ref size,appId)==0)identity=appId.ToString();
            var b=new System.Text.StringBuilder(2000);int len=b.Capacity;
            return QueryFullProcessImageName(proc,0,b,ref len)?b.ToString():"";
        }finally{CloseHandle(proc);}
    }
    internal static bool IsShellWindow(IntPtr h){
        string k=Class(h);return k=="Progman"||k=="WorkerW"||k=="Shell_TrayWnd"||k=="Shell_SecondaryTrayWnd";
    }
    internal static void Bring(IntPtr h){
        if(IsIconic(h))ShowWindowAsync(h,9);
        SetForegroundWindow(h);
    }
    internal static void Bottom(IntPtr h){SetWindowPos(h,new IntPtr(1),0,0,0,0,0x0013);}
    internal static Task<T> STA<T>(Func<T> handler){
        var t=new TaskCompletionSource<T>();
        var thread=new Thread(new ThreadStart(delegate{
            try{t.SetResult(handler());}catch(Exception ex){t.SetException(ex);}
        }));
        thread.SetApartmentState(ApartmentState.STA);thread.IsBackground=true;thread.Start();
        return t.Task;
    }
}

[ComImport,Guid("BCC18B79-BA16-442F-80C4-8A59C30C463B"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IShellItemImageFactory {
    [PreserveSig]int GetImage(Size size,uint flags,out IntPtr bitmap);
}

internal sealed class Catalog {
    [DllImport("shell32.dll",CharSet=CharSet.Unicode,PreserveSig=true)]
    static extern int SHCreateItemFromParsingName([MarshalAs(UnmanagedType.LPWStr)]string path,IntPtr ctx,ref Guid guid,[MarshalAs(UnmanagedType.Interface)]out IShellItemImageFactory factory);
    [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)]
    struct SHFILEINFO {
        public IntPtr icon;public int idx;public uint attr;
        [MarshalAs(UnmanagedType.ByValTStr,SizeConst=260)]public string name;
        [MarshalAs(UnmanagedType.ByValTStr,SizeConst=80)]public string type;
    }
    [DllImport("shell32.dll",CharSet=CharSet.Unicode)]
    static extern IntPtr SHGetFileInfo(string path,uint attr,ref SHFILEINFO info,uint size,uint flags);

    internal sealed class Entry {
        public string id,name,icon,kind,group,launch,exe,tag;
        public object Info(){return new {id=id,name=name,icon=icon,group=group,kind=kind,tag=tag};}
        public bool Matches(string path,string appid){
            if(!String.IsNullOrEmpty(exe)&&String.Equals(path,exe,StringComparison.OrdinalIgnoreCase))return true;
            if(String.IsNullOrEmpty(appid))return false;
            if(kind=="store")return String.Equals(launch,@"shell:AppsFolder\"+appid,StringComparison.OrdinalIgnoreCase);
            if(id!="calculator"&&id!="notepad"&&id!="paint")return false;
            string family=appid.Split('!')[0].ToLowerInvariant();
            switch(id){
                case "calculator":return family=="microsoft.windowscalculator_8wekyb3d8bbwe";
                case "notepad":return family=="microsoft.windowsnotepad_8wekyb3d8bbwe";
                case "paint":return family=="microsoft.paint_8wekyb3d8bbwe";
            }
            return false;
        }
        public bool Matches(IntPtr h){
            if(h==IntPtr.Zero||Win.IsShellWindow(h)||id=="explorer"&&Win.Class(h)!="CabinetWClass")return false;
            string appid;string path=Win.Exe(h,out appid);
            return Matches(path,appid);
        }
    }
    static readonly string win=Environment.GetFolderPath(Environment.SpecialFolder.Windows);
    static readonly string system=Environment.SystemDirectory;
    static readonly string explorer=Path.Combine(win,"explorer.exe");
    readonly object gate=new object();
    Dictionary<string,Entry> table=new Dictionary<string,Entry>();
    string IconFor(string id,string path){
        if(String.IsNullOrEmpty(path)||path.StartsWith(@"\\"))return "";
        string file=Files.PathIn("Media","icons",id+".png");
        string url="https://media.scene.local/icons/"+id+".png";
        if(File.Exists(file))return url;
        try{
            Guid iid=typeof(IShellItemImageFactory).GUID;IShellItemImageFactory factory;
            if(SHCreateItemFromParsingName(path,IntPtr.Zero,ref iid,out factory)==0&&factory!=null){
                IntPtr himg=IntPtr.Zero;
                try{
                    if(factory.GetImage(new Size(64,64),0x4|0x1,out himg)==0&&himg!=IntPtr.Zero){
                        using(Bitmap original=Bitmap.FromHbitmap(himg)){
                            var r=new Rectangle(0,0,original.Width,original.Height);
                            var data=original.LockBits(r,ImageLockMode.ReadOnly,original.PixelFormat);
                            try{
                                if(Image.GetPixelFormatSize(original.PixelFormat)==32){
                                    using(var bitmap=new Bitmap(r.Width,r.Height,data.Stride,PixelFormat.Format32bppPArgb,data.Scan0)){
                                        bitmap.Save(file,ImageFormat.Png);
                                    }
                                }else original.Save(file,ImageFormat.Png);
                            }finally{original.UnlockBits(data);}
                        }
                        return url;
                    }
                }finally{
                    if(himg!=IntPtr.Zero)Win.DeleteObject(himg);
                    Marshal.ReleaseComObject(factory);
                }
            }
            SHFILEINFO info=new SHFILEINFO();
            if(SHGetFileInfo(path,0,ref info,(uint)Marshal.SizeOf(info),0x100)!=IntPtr.Zero&&info.icon!=IntPtr.Zero){
                try{
                    using(var img=Icon.FromHandle(info.icon).ToBitmap())img.Save(file,ImageFormat.Png);
                    return url;
                }finally{Win.DestroyIcon(info.icon);}
            }
        }catch{}
        return "";
    }

    static string Role(string name){
        string n=name.ToLowerInvariant();
        foreach(string pair in new[]{"codex|codex,chatgpt,claude","browser|edge,firefox,chrome,浏览器,brave","terminal|powershell,terminal,终端,命令提示符",
              "editor|visual studio,code,cursor,notepad++,sublime,编辑器,pycharm","mail|邮件,outlook,mail,雷鸟",
              "notes|记事本,notepad,笔记,onenote,notion,obsidian","photos|照片,图片,photo,画图,paint,设计",
              "music|音乐,播放器,music,spotify,player","settings|设置,控制面板,settings",
              "chat|微信,qq,聊天,telegram,slack,discord,teams,飞书,钉钉","folder|资源管理器,explorer,文件夹"}){
            var p=pair.Split('|');if(p[1].Split(',').Any(x=>n.Contains(x)))return p[0];
        }
        return "";
    }
    static string Category(string tag,string group){
        switch(tag){
            case "browser":case "chat":case "mail":return "通讯";
            case "editor":case "terminal":case "codex":return "开发";
            case "music":case "photos":return "影音";
            case "settings":case "folder":return "系统";
            case "notes":return "效率";
        }
        string g=group.ToLowerInvariant();
        if(g.Contains("windows")||g.Contains("系统"))return "系统";
        if(g.Contains("office")||g.Contains("文档"))return "效率";
        if(g.Contains("游戏")||g.Contains("steam"))return "游戏";
        return "其他";
    }
    private Entry Create(string name,string launch,string kind,string target,string id,string tag,string group){
        string code=id??Files.Key(launch.ToUpperInvariant());
        string t=tag??Role(name);
        return new Entry{id=code,name=name,launch=launch,exe=target,tag=t,group=Category(t,group+" "+name),kind=kind,
            icon=IconFor(code,kind=="uri"?target:launch)};
    }
    public object[] Scan(){
        Directory.CreateDirectory(Files.PathIn("Media","icons"));
        var items=new Dictionary<string,Entry>();
        var names=new HashSet<string>(StringComparer.CurrentCultureIgnoreCase);
        var paths=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        Action<Entry> add=(v)=>{
            if(!String.IsNullOrWhiteSpace(v.name)&&names.Add(v.name)){
                items[v.id]=v;
                if(!String.IsNullOrEmpty(v.exe))paths.Add(v.exe);
            }
        };
        add(Create("文件资源管理器",explorer,"exe",explorer,"explorer","folder","系统"));
        foreach(var spec in new[]{"notepad|记事本|notepad.exe|notes","calculator|计算器|calc.exe|","paint|画图|mspaint.exe|photos","powershell|PowerShell|WindowsPowerShell\\v1.0\\powershell.exe|terminal"}){
            var s=spec.Split('|');string target=Path.Combine(system,s[2]);
            if(File.Exists(target))add(Create(s[1],target,"exe",target,s[0],s[3],"系统"));
        }
        string settings=Path.Combine(win,@"ImmersiveControlPanel\SystemSettings.exe");
        add(Create("Windows 设置","ms-settings:","uri",settings,"settings","settings","系统"));
        dynamic ws=null;
        try{
            ws=Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
            var roots=new[]{Environment.GetFolderPath(Environment.SpecialFolder.Programs),Environment.GetFolderPath(Environment.SpecialFolder.CommonPrograms)};
            Queue<string> q=new Queue<string>(roots);
            int count=0;
            while(q.Count>0&&++count<1800){
                string dir=q.Dequeue();
                try{
                    foreach(var sub in Directory.GetDirectories(dir))
                        if((File.GetAttributes(sub)&FileAttributes.ReparsePoint)==0&&
                           !String.Equals(sub,Environment.GetFolderPath(Environment.SpecialFolder.Startup),StringComparison.OrdinalIgnoreCase))q.Enqueue(sub);
                    foreach(string link in Directory.GetFiles(dir,"*.lnk")){
                        string name=Path.GetFileNameWithoutExtension(link);
                        var n=name.ToLowerInvariant();
                        if(n.Contains("uninstall")||n.Contains("卸载")||n.Contains("scenepack")||n.Contains("readme")||
                           n.Contains("帮助")||names.Contains(name)||n.StartsWith("remove "))continue;
                        try{
                            dynamic sc=ws.CreateShortcut(link);
                            string exe="";
                            try{exe=Environment.ExpandEnvironmentVariables(Convert.ToString(sc.TargetPath));}
                            finally{Marshal.ReleaseComObject(sc);}
                            if(!exe.EndsWith(".exe",StringComparison.OrdinalIgnoreCase)||exe.StartsWith(@"\\")||!File.Exists(exe)||
                               String.Equals(exe,Application.ExecutablePath,StringComparison.OrdinalIgnoreCase))continue;
                            if(paths.Contains(exe)&&String.Equals(exe,explorer,StringComparison.OrdinalIgnoreCase))continue;
                            add(Create(name,link,"link",exe,null,null,Path.GetFileName(dir)));
                        }catch{}
                    }
                }catch{}
            }
        }catch(Exception e){Files.Log("开始菜单 · "+e.Message);}
        finally{if(ws!=null)Marshal.ReleaseComObject(ws);}
        try{
            dynamic shell=Activator.CreateInstance(Type.GetTypeFromProgID("Shell.Application"));
            dynamic apps=shell.NameSpace("shell:AppsFolder");
            if(apps!=null){
                foreach(dynamic item in apps.Items()){
                    try{
                        string name=Convert.ToString(item.Name),p=Convert.ToString(item.Path);
                        if(names.Contains(name)||String.IsNullOrEmpty(p)||String.IsNullOrEmpty(name)||
                           name.IndexOf("ScenePack",StringComparison.OrdinalIgnoreCase)>=0||name.Contains("卸载"))continue;
                        if(p.Contains("!")&&p.Length<256&&!p.Contains("\\")&&!p.Contains("\"")){
                            add(Create(name,@"shell:AppsFolder\"+p,"store","",null,null,""));
                        }else if(p.EndsWith(".exe",StringComparison.OrdinalIgnoreCase)&&!p.StartsWith(@"\\")&&!paths.Contains(p)&&File.Exists(p)
                                  &&!String.Equals(p,Application.ExecutablePath,StringComparison.OrdinalIgnoreCase)){
                            add(Create(name,p,"exe",p,null,null,""));
                        }
                    }catch{}finally{Marshal.ReleaseComObject(item);}
                }
                Marshal.ReleaseComObject(apps);
            }
            Marshal.ReleaseComObject(shell);
        }catch(Exception ex){Files.Log("应用目录 · "+ex.Message);}
        lock(gate){
            foreach(var item in table.Values.Where(v=>v.kind=="manual"&&File.Exists(v.launch)))items[item.id]=item;
            table=items;
            return Views();
        }
    }
    public object[] Views(){
        lock(gate)return table.Values.OrderBy(x=>x.name,StringComparer.CurrentCultureIgnoreCase).Select(x=>x.Info()).ToArray();
    }
    public string[] TaskbarApps(){
        string dir=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
            @"Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar");
        if(!Directory.Exists(dir))return new string[0];
        Entry[] current;
        lock(gate)current=table.Values.ToArray();
        var pins=new List<string>();
        dynamic ws=Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
        try{
            foreach(string file in Directory.GetFiles(dir,"*.lnk").OrderBy(s=>Path.GetFileName(s),StringComparer.CurrentCultureIgnoreCase)){
                try{
                    dynamic sc=ws.CreateShortcut(file);
                    string target;
                    try{target=Environment.ExpandEnvironmentVariables(Convert.ToString(sc.TargetPath));}
                    finally{Marshal.ReleaseComObject(sc);}
                    if(String.IsNullOrWhiteSpace(target))continue;
                    var item=current.FirstOrDefault(x=>String.Equals(x.exe,target,StringComparison.OrdinalIgnoreCase));
                    if(item!=null&&!pins.Contains(item.id))pins.Add(item.id);
                }catch{}
            }
        }finally{Marshal.ReleaseComObject(ws);}
        return pins.Take(8).ToArray();
    }
    public Entry Get(string id){
        if(String.IsNullOrWhiteSpace(id))return null;
        Entry entry;lock(gate){table.TryGetValue(id,out entry);}return entry;
    }
    public Entry AddManual(string path){
        if(!File.Exists(path)||!new[]{".lnk",".exe"}.Contains(Path.GetExtension(path).ToLowerInvariant()))throw new Exception("请选择本机应用或快捷方式。");
        var target=path;
        if(path.EndsWith(".lnk",StringComparison.OrdinalIgnoreCase)){
            dynamic ws=Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
            try{
                dynamic sc=ws.CreateShortcut(path);
                try{target=Environment.ExpandEnvironmentVariables(Convert.ToString(sc.TargetPath));}
                finally{Marshal.ReleaseComObject(sc);}
            }finally{Marshal.ReleaseComObject(ws);}
        }
        if(String.IsNullOrEmpty(target)||target.StartsWith(@"\\")||!target.EndsWith(".exe",StringComparison.OrdinalIgnoreCase)||!File.Exists(target))
            throw new Exception("请选择指向本机可用程序的快捷方式。");
        var app=Create(Path.GetFileNameWithoutExtension(path),path,"manual",target,null,null,"");
        lock(gate)table[app.id]=app;return app;
    }
    public Dictionary<string,IntPtr> Running(){
        var rows=new Dictionary<string,IntPtr>();
        Entry[] all;
        lock(gate)all=table.Values.ToArray();
        Win.EnumWindows(delegate(IntPtr h,IntPtr ignore){
            if(!Win.IsWindowVisible(h)||Win.GetWindowTextLength(h)<1)return true;
            string appid;string path=Win.Exe(h,out appid);
            if(String.Equals(path,explorer,StringComparison.OrdinalIgnoreCase)&&Win.Class(h)!="CabinetWClass")return true;
            foreach(var v in all)if(!rows.ContainsKey(v.id)&&v.Matches(path,appid))rows[v.id]=h;
            return true;
        },IntPtr.Zero);
        return rows;
    }
    public IntPtr Launch(string id,bool fresh){
        var app=Get(id);
        if(app==null)throw new Exception("应用不在当前列表中，请刷新应用图鉴。");
        if(Files.Testing)throw new Exception("自检时不启动用户的应用。");
        IntPtr h;
        if(!fresh&&Running().TryGetValue(id,out h)){Win.Bring(h);return h;}
        if(app.kind=="store")Process.Start(new ProcessStartInfo(explorer,"\""+app.launch+"\""){UseShellExecute=true});
        else Files.Open(app.launch);
        return IntPtr.Zero;
    }
    public void RequestClose(string id){
        IntPtr h;
        if(!Files.Testing&&id!="explorer"&&Running().TryGetValue(id,out h))Win.PostMessage(h,0x10,IntPtr.Zero,IntPtr.Zero);
        else throw new Exception("窗口已关闭，或需在应用中退出。");
    }
}
}
