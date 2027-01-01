using System;
using System.Collections.Generic;
using System.Linq;
using System.Drawing;
using System.Diagnostics;
using System.IO;
using System.Threading.Tasks;
using System.Windows.Forms;
using Map=System.Collections.Generic.Dictionary<string,object>;

namespace ScenePack {
internal sealed partial class Host {
    T Dialog<T>(Func<T> f){
        openingDialog=true;
        try{return f();}
        finally{openingDialog=false;if(!closing)web.Focus();}
    }
    bool Confirm(string title,string message){
        if(Files.Testing)return false;
        return Dialog(()=>MessageBox.Show(this,message,title,MessageBoxButtons.OKCancel,
            MessageBoxIcon.Information,MessageBoxDefaultButton.Button2)==DialogResult.OK);
    }
    string Pick(string title,string filter){
        if(Files.Testing)return null;
        return Dialog<string>(delegate{
            using(var d=new OpenFileDialog{Title=title,Filter=filter,CheckFileExists=true,Multiselect=false,RestoreDirectory=true}){
                return d.ShowDialog(this)==DialogResult.OK?d.FileName:null;
            }
        });
    }
    string SaveAs(string title,string name,string filter){
        if(Files.Testing)return null;
        return Dialog<string>(delegate{
            string file=String.Concat(name.Select(c=>Path.GetInvalidFileNameChars().Contains(c)?'_':c));
            using(var d=new SaveFileDialog{Title=title,FileName=file,Filter=filter,AddExtension=true,RestoreDirectory=true,OverwritePrompt=false}){
                while(d.ShowDialog(this)==DialogResult.OK){
                    if(!File.Exists(d.FileName))return d.FileName;
                    MessageBox.Show(this,"已有同名文件。请使用新名字，原件会保留。","景匣");
                }
                return null;
            }
        });
    }
    string PickFolder(string label){
        if(Files.Testing)return null;
        return Dialog<string>(delegate{
            using(var d=new FolderBrowserDialog{Description=label,ShowNewFolderButton=true}){
                return d.ShowDialog(this)==DialogResult.OK?d.SelectedPath:null;
            }
        });
    }
    Map Runtime(Map m){
        backgroundMode=m.Flag("background");
        returnOnClose=m.Flag("returnOnClose");
        displayRail=m.Flag("rail");displayEdge=m.Flag("edge");stayTray=m.Flag("stayTray");
        highlight=m.Flag("outline");
        if(System.Text.RegularExpressions.Regex.IsMatch(m.Get("accent"),"^#[0-9a-fA-F]{6}$"))
            edgeColor=ColorTranslator.FromHtml(m.Get("accent"));
        if(outline!=null)outline.EnableOutline(Handle,highlight&&!locked&&!desktopHidden,edgeColor);
        int n;
        idleMinutes=Int32.TryParse(m.Get("idle"),out n)&&n>=1&&n<=180?n:0;
        lastPins=m.ContainsKey("pins")?((System.Collections.IEnumerable)m["pins"]).Cast<object>().Take(8).Select(k=>k==null?"":k.ToString()).ToArray():new string[0];
        Hotkey(m.Flag("hotkey"));
        DesktopKeys(m.Flag("hotkey")&&m.Flag("interactiveDesktop")&&m.Flag("extraKeys")&&!m.Flag("paused"));
        status=new Map{{"running",true},{"pid",Process.GetCurrentProcess().Id},{"theme",m.Get("theme")},{"phase",m.Get("phase")},
            {"loaded",apps.Views().Length},{"hotkey",shortcut},{"rail",displayRail},{"edge",displayEdge},{"paused",m.Flag("paused")},{"version","1.1.0"}};
        UpdateDesktop(m);
        WriteStatus();
        return new Map{{"hotkey",shortcut},{"wallpaper",Wall.Active},{"startup",File.Exists(Files.Startup)},
            {"desktopVisible",DesktopVisible},{"desktopHidden",desktopHidden},{"desktopFailed",desktopFailed},{"conflicts",keyConflicts.ToArray()}};
    }
    async Task<object> Dispatch(Map m){
        string op=m.Get("op"),id=m.Get("item");
        switch(op){
#if VERIFY
            case "qaSurface":return await VerifySurface(m);
#endif
            case "hello":{
                Map prefs;
                try{prefs=Files.Read(prefFile);}catch{
                    if(File.Exists(prefFile))File.Copy(prefFile,prefFile+".previous",true);
                    prefs=new Map();
                }
                var report=new {version="1.1.0",prefs=prefs,native=WindowInfo(),
                    mode=DesktopIntent,quietStartup=quietStartup,
                    testing=Files.Testing,login=args.Contains("--login"),battery=SystemInformation.PowerStatus.PowerLineStatus==PowerLineStatus.Offline};
                return report;
            }
            case "ready":{
                live=true;
                if(!Files.Testing){
                    var names=Program.Requests(args).Where(n=>n!="page=desktop"&&n!="page=window"&&n!="page=native").ToArray();
                    if(names.Length>0)Deliver(names);
                }
                return true;
            }
            case "load":case "codes":case "palette":case "integrations":case "edit":case "remove":
                return await Engine(m);
            case "prefs":{
                var value=(Map)m["data"];
                var saved=Files.Json().Serialize(value);
                if(saved.Length>1500000)throw new Exception("偏好设置超出大小限制。");
                Files.Write(prefFile,saved);return true;
            }
            case "runtime":return Runtime(m);
            case "scan":{
                string path=Files.PathIn("manual.json");
                if(File.Exists(path)){
                    var values=Files.Read(path);
                    foreach(object v in values.Values)try{apps.AddManual(v.ToString());}catch{}
                }
                return await Scan();
            }
            case "running":return apps.Running().Keys.ToArray();
            case "taskbar":return await Win.STA(()=>apps.TaskbarApps());
            case "resize":{
                int side=Convert.ToInt32(m["side"]);
                if(!Files.Testing&&!fullscreen&&Bounds!=Current.WorkingArea&&side>=10&&side<=17){
                    Win.ReleaseCapture();Win.SendMessage(Handle,0xA1,(IntPtr)side,IntPtr.Zero);
                }
                return WindowInfo();
            }
            case "launch":Launch(id,m.Flag("fresh"),m.Flag("surface"));return true;
            case "stop":{
                var app=apps.Get(id);
                if(app!=null&&Confirm("关闭应用窗口","向「"+app.name+"」发送正常关闭请求？未保存的内容由应用提示处理。"))apps.RequestClose(id);
                return true;
            }
            case "addApp":{
                string p=Pick("添加本机应用","程序和快捷方式|*.exe;*.lnk");
                if(p==null)return null;
                var entry=apps.AddManual(p);
                string path=Files.PathIn("manual.json");
                var data=Files.Read(path);data[entry.id]=p;
                Files.Write(path,Files.Json().Serialize(data));
                return entry.Info();
            }
            case "show":Reveal(m.Get("page"));return WindowInfo();
            case "minimize":WindowState=FormWindowState.Minimized;return true;
            case "resumeDesktop":ResumeDesktop(m.Flag("park"));return WindowInfo();
            case "park":{
                bool keys=m.Flag("keys")&&Win.GetForegroundWindow()==Handle;
                Park();
                if(keys&&DesktopVisible)surface.FocusScene();
                return WindowInfo();
            }
            case "original":DesktopCommand("native");return WindowInfo();
            case "surfaceNotice":if(surface!=null)surface.Post("notice",m.Get("message"));return true;
            case "quietDesktop":if(DesktopVisible)surface.Post("quietDesktop",true);return true;
            case "surfaceRunning":if(surface!=null)surface.Post("running",m["items"]);return true;
            case "expand":ToggleMax();return WindowInfo();
            case "fullscreen":ToggleFull();return WindowInfo();
            case "hide":if(!Files.Testing)Hide();return true;
            case "close":BeginInvoke((Action)delegate{Close();});return true;
            case "quit":BeginInvoke((Action)Quit);return true;
            case "monitor":{
                int n=Convert.ToInt32(m["n"]);
                if(n>=0&&n<Screen.AllScreens.Length){
                    activeDisplay=n;var area=Current.WorkingArea;
                    normal=Windowed(area);
                    Bounds=fullscreen?Current.Bounds:area;
                    ArrangeDesktop(true);
                }
                return WindowInfo();
            }
            case "pickTheme":{
                string path=Pick("打开本地主题包","景匣主题|*.scenepack;*.blockskin");
                return path==null?null:await Import(path);
            }
            case "folderMake":{
                var dir=PickFolder("选择素材文件夹。可放入 day.png、night.png、zones.json、palette.json、bar-*.png 及其他主题组件。");
                if(dir==null)return null;
                m["folder"]=dir;return await Engine(m);
            }
            case "discardInputs":Files.CleanInputs(m.Get("token",null));return true;
            case "pickInput":{
                bool video=m.Flag("video");
#if VERIFY
                if(Files.Testing&&!video)return Files.ImportImage(Files.Rel("ui","orbit.png"),false);
#endif
                string path=video?Pick("选择无声视频","视频|*.mp4;*.mov"):Pick("选择图片","图片|*.png;*.jpg;*.jpeg;*.bmp");
                return path==null?null:await Task.Run(()=>Files.ImportImage(path,video));
            }
            case "export":{
                string path=SaveAs("导出已验证的副本",m.Get("name")+".scenepack","景匣主题包|*.scenepack");
                if(path==null)return null;
                m["dest"]=path;return await Engine(m);
            }
            case "saveImage":{
                string path=SaveAs("另存本地图片",m.Get("name")+".png","PNG 图片|*.png");
                if(path==null)return null;
                var f=await Task.Run(()=>Files.Asset(m,m.Get("role","desktop")));
                if(Path.GetExtension(f).ToLowerInvariant()!=".png")throw new Exception("请选择一张图片。");
                File.Copy(f,path);return path;
            }
            case "themeFiles":
            case "chrome":{
                var dest=PickFolder(op=="chrome"?"选择导出位置。将生成独立的 Chrome 主题子目录。":"选择导出位置。将生成独立的配色文件夹。");
                if(dest==null)return null;
                m["dest"]=dest;object result=await Engine(m);
                Files.Open(((Map)result).Get("path"));return result;
            }
            case "link":{
                var dest=SaveAs("保存主题入口",m.Get("name")+".lnk","Windows 快捷方式|*.lnk");
                if(dest==null)return null;
                string key=m.Get("key");
                if(!System.Text.RegularExpressions.Regex.IsMatch(key,"^[a-f0-9]{64}$"))throw new Exception("主题编号无效。");
                Files.Link(Application.ExecutablePath,dest,"--theme "+key,"用景匣打开主题");return true;
            }
            case "copy":{
                if(!Files.Testing&&m.Get("value").Length>0)Clipboard.SetText(m.Get("value"));
                return true;
            }
            case "wall":{
                if(!Confirm("设置 Windows 壁纸","把当前场景图片设为所选显示器的静态壁纸？景匣会记录原图，在设置中可以恢复。"))return null;
                string path=await Task.Run(()=>Files.Asset(m,"desktop"));
                Wall.Set(Current.Bounds,path);return WindowInfo();
            }
            case "undoWall":Wall.Set(Current.Bounds,null);return WindowInfo();
            case "startup":{
                if(!m.Flag("enabled")||Confirm("登录启动","在当前账户的启动目录中添加景匣快捷方式？可随时关闭。"))Files.StartupSet(m.Flag("enabled"));
                return WindowInfo();
            }
            case "integrate":{
                if(!Confirm("接入应用配色","将当前配色添加到 "+m.Get("label")+" 的个人设置？\n\n已有颜色优先，原配置会保存在本机。应用如已打开，可能需要重新加载。"))return null;
                return await Engine(m);
            }
            case "restore":case "restoreAll":case "follow":case "suspend":case "resume":return await Engine(m);
            case "browserPrepare":{
                if(!Confirm("准备本地扩展","在景匣本地目录中生成 Google 搜索配色"+(m.Flag("newtab")?"和新标签页":"")+"扩展？\n景匣可更新其颜色和图片。请自行在 Chrome 或 Edge 加载此扩展。"))return null;
                var info=await Engine(m);
                Files.Open(Files.PathIn("Google"));return info;
            }
            case "browserDisable":return await Engine(m);
            case "cabinet":{
                string target=m.Get("place");
                if(target=="choose"){
                    string dir=PickFolder("选择文件柜要展示的目录");
                    if(dir==null)return null;
                    files.SetRoot(dir);
                    target="current";
                }
                return await Task.Run(()=>files.List(target,id));
            }
            case "fileLinks":{
                var selected=((System.Collections.IEnumerable)m["rows"]).Cast<Map>().ToArray();
                if(selected.Length==0||selected.Length>100)throw new Exception("请选择 1 到 100 个项目。");
                var folder=Files.Testing?Files.PathIn("links"):PickFolder("选择输出位置。将在新文件夹中创建带主题图标的快捷方式，保留原文件。");
                if(folder==null)return null;
                if(!Files.Testing&&!Confirm("创建主题快捷方式","为选中的 "+selected.Length+" 项创建单独的快捷方式和图标文件？\n\n"+folder+"\n\n原文件保持不变。快捷方式包含本机目标位置，请仅供本机使用。"))return null;
                var theme=(Map)await Engine(new Map{{"op","linkArt"},{"key",m.Get("key")}});
                var result=await Win.STA(()=>files.ExportLinks(selected,theme,folder));
                if(!Files.Testing)Files.Open(result);
                return selected.Length;
            }
            case "openFile":files.Open(id);return true;
            case "folder":files.ShowFolder();return true;
            case "special":{
                if(Files.Testing)return false;
                string value;
                switch(m.Get("name")){
                    case "lock":value="ms-settings:lockscreen";break;
                    case "wall":value="ms-settings:personalization-background";break;
                    case "clock":value="ms-clock:";break;
                    case "mail":value="mailto:";break;
                    case "camera":value="microsoft.windows.camera:";break;
                    case "gallery":value="https://phyll1s0.github.io/scene-pack-themes/";break;
                    case "data":value=Files.Data;break;
                    case "install":value=Files.App;break;
                    case "browser":value=Files.PathIn("Google");break;
                    case "backups":value=Files.PathIn("Connections");Directory.CreateDirectory(value);break;
                    case "themes":value=Files.PathIn("Themes");Directory.CreateDirectory(value);break;
                    case "removed":value=Files.PathIn("Removed");Directory.CreateDirectory(value);break;
                    case "desktop":value=Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);break;
                    default:throw new Exception("入口无效。");
                }
                Files.Open(value);return true;
            }
            case "log":Files.Log("UI "+m.Get("message"));return true;
            default:throw new Exception("未识别的操作。");
        }
    }
}

internal sealed partial class Cabinet {
    string root="",dir="";
    readonly Dictionary<string,string> entries=new Dictionary<string,string>();
    readonly object gate=new object();
    internal void SetRoot(string path){
        lock(gate){
            root=Path.GetFullPath(path);
            if(!Directory.Exists(root))throw new Exception("目录不存在。");
            dir=root;
        }
    }
    string Resolve(string key){
        string path;if(!entries.TryGetValue(key,out path))throw new Exception("内容已更新，请刷新后重试。");
        return path;
    }
    internal object List(string place,string id){
        lock(gate){
            if(Files.Testing){
                SetRoot(Files.PathIn("sample"));
            }else switch(place){
                case "desktop":SetRoot(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory));break;
                case "documents":SetRoot(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments));break;
                case "downloads":SetRoot(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),"Downloads"));break;
                case "pictures":SetRoot(Environment.GetFolderPath(Environment.SpecialFolder.MyPictures));break;
                case "music":SetRoot(Environment.GetFolderPath(Environment.SpecialFolder.MyMusic));break;
                case "up":if(dir!=root)dir=Path.GetDirectoryName(dir);break;
                case "child":{
                    var child=Resolve(id);if(Directory.Exists(child))dir=child;break;
                }
                default:if(String.IsNullOrEmpty(dir))SetRoot(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory));break;
            }
            var entriesNew=new Dictionary<string,string>();
            var list=new List<object>();bool extra=false;
            foreach(var f in new DirectoryInfo(dir).EnumerateFileSystemInfos().Where(v=>(v.Attributes&(FileAttributes.Hidden|FileAttributes.System))==0)
                     .Take(1001).OrderByDescending(v=>v is DirectoryInfo).ThenBy(v=>v.Name,StringComparer.CurrentCultureIgnoreCase)){
                if(list.Count>=1000){extra=true;break;}
                string key=Files.Key(f.FullName);entriesNew[key]=f.FullName;
                bool folder=f is DirectoryInfo;
                list.Add(new {id=key,name=f.Name,folder=folder,canLink=Linkable(f.FullName),ext=folder?"folder":f.Extension.TrimStart('.').ToLowerInvariant(),
                    size=folder?0:((FileInfo)f).Length,date=f.LastWriteTime.ToString("yyyy-MM-dd HH:mm")});
            }
            entries.Clear();foreach(var p in entriesNew)entries[p.Key]=p.Value;
            return new {dir=dir,root=root,canUp=dir!=root,items=list,more=extra};
        }
    }
    internal void Open(string id){
        lock(gate){
            string p=Resolve(id);
            if(!File.Exists(p))throw new Exception("文件已移动。");
            if(new[]{".exe",".lnk",".bat",".cmd",".com",".dll",".js",".msi",".scr",".url",".ps1",".vbs",".hta",".reg",".pif",".wsf"}.Contains(Path.GetExtension(p).ToLowerInvariant()))
                throw new Exception("请在文件资源管理器中确认并打开此类文件。");
            Files.Open(p);
        }
    }
    internal void ShowFolder(){lock(gate){if(Directory.Exists(dir))Files.Open(dir);}}
}
}
