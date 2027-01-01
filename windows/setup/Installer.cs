using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly:AssemblyTitle("景匣 ScenePack 安装与维护")]
[assembly:AssemblyProduct("ScenePack for Windows")]
[assembly:AssemblyVersion("1.1.0.0")]
[assembly:AssemblyFileVersion("1.1.0.0")]
[assembly:System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.8")]

internal static class Installer {
    const string Label="景匣 ScenePack",Kind="ScenePack.Desktop.Theme",Brand="ScenePack for Windows";
    const string RegistryPath=@"Software\Microsoft\Windows\CurrentVersion\Uninstall\ScenePack.Windows";
    const string Classes=@"Software\Classes\";
    const string OriginalCli="F9D7E3B50EBB303E75A0BA95E878D0D35C28E5F44CB14B7A2B47F3E0713D9BE1";
    static readonly Encoding Utf8=new UTF8Encoding(false);
    static string User(Environment.SpecialFolder folder){return Environment.GetFolderPath(folder);}
    static string root=Path.Combine(User(Environment.SpecialFolder.LocalApplicationData),"Programs","ScenePack");
    static string profile=Path.Combine(User(Environment.SpecialFolder.LocalApplicationData),"ScenePack");
    static string menu=Path.Combine(User(Environment.SpecialFolder.Programs),Label);
    static string desktop=User(Environment.SpecialFolder.DesktopDirectory);
    static string bin=Path.Combine(User(Environment.SpecialFolder.UserProfile),".local","bin");
    static string startup=User(Environment.SpecialFolder.Startup);
    static string Dest {get{return Path.Combine(root,"Desktop");}}
    static string Program {get{return Path.Combine(Dest,"ScenePack.exe");}}
    static string Tool {get{return Path.Combine(root,"ScenePack.Remove.exe");}}
    static string ToolHash {get{return Path.Combine(root,"Maintenance.sha256");}}
    static string Receipt {get{return Path.Combine(root,"Desktop.sha256");}}
    static string Cli {get{return Path.Combine(bin,"scenepack.ps1");}}
    static bool quiet,testing;
    static string testLog;
    [DllImport("shell32.dll")]static extern void SHChangeNotify(int eventId,uint flags,IntPtr one,IntPtr two);
    static void Notice(string message){
        if(testing&&testLog!=null)File.AppendAllText(testLog,message+"\n",Utf8);
        if(!quiet)MessageBox.Show(message,Label,MessageBoxButtons.OK,MessageBoxIcon.Information);
    }
    static bool Yes(string question){
        return quiet||MessageBox.Show(question,Label,MessageBoxButtons.OKCancel,MessageBoxIcon.Information)==DialogResult.OK;
    }
    static void Need(bool ok,string msg){if(!ok)throw new IOException(msg);}
    static void LocalDirectory(string path){
        if(Directory.Exists(path))Need((File.GetAttributes(path)&FileAttributes.ReparsePoint)==0,"请先核对目录链接："+path);
        Directory.CreateDirectory(path);
    }
    // Shell extensions and scanners can briefly hold the application directory
    // after the last process exits. Never close the holder or replace a target.
    static void MoveDirectory(string source,string target){
        for(int attempt=0;;attempt++){
            Need((File.GetAttributes(source)&FileAttributes.ReparsePoint)==0,"请先核对目录链接："+source);
            try{Directory.Move(source,target);return;}
            catch(Exception ex){
                // .NET Framework can wrap ERROR_ACCESS_DENIED as a plain IOException.
                if(!(ex is IOException||ex is UnauthorizedAccessException)||attempt>=8||
                   !Directory.Exists(source)||Directory.Exists(target)||File.Exists(target))throw;
                if(testing&&attempt==0)Notice("retry "+Path.GetFileName(target));
            }
            System.Threading.Thread.Sleep(Math.Min(600,60<<attempt));
        }
    }
    static string Hash(string path){
        using(var f=File.OpenRead(path))using(var sha=SHA256.Create())
            return BitConverter.ToString(sha.ComputeHash(f)).Replace("-","");
    }
    static string SafeFile(string folder,string rel){
        string basePath=Path.GetFullPath(folder).TrimEnd('\\')+"\\";
        string result=Path.GetFullPath(Path.Combine(basePath,rel.Replace('/','\\')));
        Need(!Path.IsPathRooted(rel)&&!rel.Contains(":")&&result.StartsWith(basePath,StringComparison.OrdinalIgnoreCase),"程序包中的路径不正确。");
        return result;
    }
    static IEnumerable<string> Inventory(string folder){
        foreach(string item in Directory.EnumerateFileSystemEntries(folder)){
            var attributes=File.GetAttributes(item);
            Need((attributes&FileAttributes.ReparsePoint)==0,"安装目录含有链接。请核对 "+item);
            if((attributes&FileAttributes.Directory)==0)yield return item;
            else foreach(string child in Inventory(item))yield return child;
        }
    }
    static string Manifest(string folder){
        string start=Path.GetFullPath(folder).TrimEnd('\\')+"\\";
        return String.Join("\n",Inventory(folder).OrderBy(p=>p,StringComparer.OrdinalIgnoreCase)
            .Select(file=>Hash(file)+"  "+file.Substring(start.Length).Replace('\\','/')))+"\n";
    }
    static string ReservedFolder(string prefix){
        string dir=Path.Combine(profile,"Removed",prefix+"-"+DateTime.Now.ToString("yyyyMMdd-HHmmss")+"-"+Guid.NewGuid().ToString("N").Substring(0,6));
        LocalDirectory(profile);LocalDirectory(Path.GetDirectoryName(dir));
        Need(!Directory.Exists(dir),"保留目录已存在。");return dir;
    }
    static bool Same(string a,string b){return String.Equals(a,b,StringComparison.OrdinalIgnoreCase);}
    static void Link(string folder,string name,string args,bool remove){
        string path=Path.Combine(folder,name+".lnk");
        bool exists=File.Exists(path);
        if(remove&&!exists)return;
        if(!remove)Directory.CreateDirectory(folder);
        dynamic ws=Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
        dynamic lnk=ws.CreateShortcut(path);
        bool owned=false;
        try{
            owned=!exists||Same(Convert.ToString(lnk.TargetPath),Program);
            if(owned&&!remove){
                lnk.TargetPath=Program;lnk.Arguments=args;lnk.WorkingDirectory=Dest;
                lnk.IconLocation=Program+",0";lnk.Description="打开互动场景、应用图鉴和主题创作台";lnk.Save();
            }
        }finally{Marshal.FinalReleaseComObject(lnk);Marshal.FinalReleaseComObject(ws);}
        if(remove&&exists&&owned)File.Delete(path);
    }
    static void Register(bool remove){
        if(testing)return;
        var user=Registry.CurrentUser;
        string open="\""+Program+"\" \"%1\"";
        string icon="\""+Program+"\",0";
        string reg=Classes+Kind;
        using(var key=user.OpenSubKey(reg+@"\shell\open\command")){
            if(key!=null&&!Same(key.GetValue("") as string,open))return;
        }
        if(!remove){
            using(var k=user.CreateSubKey(reg))k.SetValue("","景匣主题包");
            using(var k=user.CreateSubKey(reg+@"\DefaultIcon"))k.SetValue("",icon);
            using(var k=user.CreateSubKey(reg+@"\shell\open\command"))k.SetValue("",open);
        }
        foreach(var ext in new[]{".scenepack",".blockskin"}){
            if(!remove){
                using(var global=Registry.ClassesRoot.OpenSubKey(ext)){
                    if(global==null||String.IsNullOrEmpty(global.GetValue("") as string))
                        using(var local=user.CreateSubKey(Classes+ext))local.SetValue("",Kind);
                }
                using(var choices=user.CreateSubKey(Classes+ext+@"\OpenWithProgids"))
                    choices.SetValue(Kind,new byte[0],RegistryValueKind.None);
            }else{
                using(var local=user.OpenSubKey(Classes+ext,true)){
                    if(local!=null&&Same(local.GetValue("") as string,Kind))local.DeleteValue("",false);
                }
                using(var choices=user.OpenSubKey(Classes+ext+@"\OpenWithProgids",true))if(choices!=null)choices.DeleteValue(Kind,false);
            }
        }
        if(!remove){
            using(var un=user.CreateSubKey(RegistryPath)){
                un.SetValue("DisplayName",Label+" (Windows)");
                un.SetValue("DisplayVersion","1.1.0");un.SetValue("InstallLocation",Dest);
                un.SetValue("DisplayIcon",Program);un.SetValue("UninstallString","\""+Tool+"\"");
                un.SetValue("NoModify",1);un.SetValue("NoRepair",1);
                un.SetValue("EstimatedSize",(int)(Inventory(Dest).Sum(x=>new FileInfo(x).Length)/1024L));
            }
        }else{
            foreach(var path in new[]{reg+@"\shell\open\command",reg+@"\shell\open",reg+@"\shell",reg+@"\DefaultIcon",reg}){
                using(var k=user.OpenSubKey(path,true)){
                    if(k==null||k.SubKeyCount!=0)continue;
                    k.DeleteValue("",false);
                    if(k.ValueCount!=0)continue;
                }
                user.DeleteSubKey(path,false);
            }
            using(var k=user.OpenSubKey(RegistryPath)){
                if(k!=null&&Same(k.GetValue("InstallLocation") as string,Dest)&&k.SubKeyCount==0)user.DeleteSubKey(RegistryPath,false);
            }
        }
        SHChangeNotify(0x8000000,0,IntPtr.Zero,IntPtr.Zero);
    }
    static void Shortcuts(bool remove){
        Link(menu,Label,"",remove);
        Link(menu,"景匣 · 主题创作台","--studio",remove);
        Link(menu,"景匣 · 应用图鉴","--apps",remove);
        Link(menu,"景匣 · 互动桌面","--desktop",remove);
        Link(menu,"景匣 · 显示原桌面","--native",remove);
        if(!String.IsNullOrEmpty(desktop))Link(desktop,Label,"",remove);
        if(remove)Link(startup,"ScenePack Desktop","--login",true);
    }
    static void Command(bool remove,string programFolder){
        var src=Path.Combine(programFolder,"scenepack.ps1");
        var backup=Path.Combine(root,"Previous-launcher.ps1");
        if(remove){
            if(File.Exists(Cli)&&File.Exists(src)&&Hash(Cli)==Hash(src)){
                if(File.Exists(backup)&&Hash(backup)==OriginalCli)File.Copy(backup,Cli,true);
                else File.Delete(Cli);
            }
        }else{
            Directory.CreateDirectory(bin);
            if(File.Exists(Cli)){
                var current=Hash(Cli);
                if(current==OriginalCli&&!File.Exists(backup))File.Copy(Cli,backup);
                if(current!=OriginalCli&&current!=Hash(src)&&(!File.Exists(Path.Combine(root,"CLI.sha256"))||
                    current!=File.ReadAllText(Path.Combine(root,"CLI.sha256"),Utf8)))return;
            }
            File.Copy(src,Cli,true);
            File.WriteAllText(Path.Combine(root,"CLI.sha256"),Hash(src),Utf8);
        }
    }
    static void CheckStopped(){
        foreach(var p in Process.GetProcessesByName("ScenePack")){
            using(p){
                string name=null;
                try{name=p.MainModule.FileName;}catch{}
                Need(!Same(name,Program),"请先右击托盘里的景匣，选择「退出景匣」，然后重试。");
            }
        }
    }
#if !REMOVE
    static void Install(){
        if(!Yes("安装景匣 Windows 桌面版到当前账户？\n\n"+Dest+"\n\n将添加桌面和开始菜单快捷方式，可双击主题包。不会启用登录启动或修改壁纸。"))return;
        Need(Environment.Is64BitOperatingSystem,"需要 Windows x64。");
        LocalDirectory(root);
        string old=null;
        if(Directory.Exists(Dest)){
            LocalDirectory(Dest);
            Need(File.Exists(Receipt)&&File.Exists(Program),"已有同名目录，未覆盖。请核对 "+Dest);
        }
        if(File.Exists(Tool))Need(File.Exists(ToolHash)?Hash(Tool)==File.ReadAllText(ToolHash,Utf8):File.Exists(Receipt),
                                  "安装目录已有同名维护程序，已保留。");
        CheckStopped();
        string stage=Path.Combine(root,"stage-"+Guid.NewGuid().ToString("N"));
        LocalDirectory(stage);
        try{
            var asm=Assembly.GetExecutingAssembly();
            using(var raw=asm.GetManifestResourceStream("app.zip"))
            using(var zip=new ZipArchive(raw,ZipArchiveMode.Read)){
                foreach(var e in zip.Entries){
                    if(String.IsNullOrEmpty(e.Name))continue;
                    var file=SafeFile(stage,e.FullName);Directory.CreateDirectory(Path.GetDirectoryName(file));
                    using(var src=e.Open())using(var dst=new FileStream(file,FileMode.CreateNew,FileAccess.Write))src.CopyTo(dst);
                }
            }
            string manifest=Manifest(stage);
            using(var r=new StreamReader(asm.GetManifestResourceStream("app.sha256"),Utf8)){
                Need(manifest.Trim()==r.ReadToEnd().Trim(),"安装文件校验失败。请重新获取完整安装包。");
            }
            if(Directory.Exists(Dest)){
                old=ReservedFolder("Previous");
                MoveDirectory(Dest,old);
            }
            bool moved=false;
            try{
                MoveDirectory(stage,Dest);
                moved=true;
                using(var raw=asm.GetManifestResourceStream("remove.exe"))
                using(var output=File.Create(Tool))raw.CopyTo(output);
                File.WriteAllText(ToolHash,Hash(Tool),Utf8);
                File.WriteAllText(Receipt,manifest,Utf8);
                Command(false,Dest);Shortcuts(false);Register(false);
            }catch{
                if(moved&&Directory.Exists(Dest))MoveDirectory(Dest,ReservedFolder("Incomplete"));
                if(old!=null&&!Directory.Exists(Dest))MoveDirectory(old,Dest);
                throw;
            }
            if(!quiet&&Yes("已安装景匣。现在打开桌面？"))Process.Start(new ProcessStartInfo(Program){WorkingDirectory=Dest});
            if(testing)Notice("installed");
        }finally{
            if(Directory.Exists(stage)&&Path.GetFullPath(stage).StartsWith(Path.GetFullPath(root)+"\\stage-",StringComparison.OrdinalIgnoreCase))
                Directory.Delete(stage,true);
        }
    }
#endif
    static void Remove(){
        Need(File.Exists(Receipt)&&File.Exists(Program),"未找到这套景匣的安装记录。");
        CheckStopped();
        LocalDirectory(root);LocalDirectory(Dest);
        var connections=Path.Combine(profile,"Connections");
        bool active=File.Exists(Path.Combine(profile,"wallpaper.json"))||
            (Directory.Exists(connections)&&Directory.EnumerateFiles(connections,"*.json").Any(x=>Path.GetFileName(x)!="google-extension.json"));
        if(active){
            if(!quiet&&Yes("检测到景匣管理的系统外观。请先在「设置与恢复」里恢复原貌，以免留下指向本程序的配置。\n\n现在打开恢复页？"))
                Process.Start(new ProcessStartInfo(Program,"--restore"){WorkingDirectory=Dest});
            return;
        }
        bool modified=Manifest(Dest)!=File.ReadAllText(Receipt,Utf8);
        if(File.Exists(Tool))Need(File.Exists(ToolHash)&&Hash(Tool)==File.ReadAllText(ToolHash,Utf8),"维护程序已更改。请先核对安装目录。");
        if(!Yes("移除景匣桌面版及其快捷方式？\n\n"+(modified?"检测到程序目录有改动，会保留整个目录。\n":"")+
            "本机主题、备份、创作工具和离线演示会保留。手动加载的浏览器扩展请在浏览器内停用。"))return;
        var dest=ReservedFolder("Windows");
        MoveDirectory(Dest,dest);
        try{
            Command(true,dest);Shortcuts(true);Register(true);
            File.Move(Receipt,dest+".sha256");
        }catch{
            MoveDirectory(dest,Dest);
            throw;
        }
        Notice("已移除桌面版。为便于还原，原目录保留在\n"+dest);
    }
    [STAThread]
    static int Main(string[] args){
        AppContext.SetSwitch("Switch.System.IO.UseLegacyPathHandling",false);
        AppContext.SetSwitch("Switch.System.IO.BlockLongPaths",false);
        Application.EnableVisualStyles();
        quiet=args.Contains("--quiet");
#if VERIFY_SETUP
        if(args.Length!=2)return 2;
        testing=true;quiet=true;
        string basePath=Path.GetFullPath(args[1]);
        root=Path.Combine(basePath,"Programs","ScenePack");profile=Path.Combine(basePath,"Data");
        menu=Path.Combine(basePath,"Menu");desktop=Path.Combine(basePath,"Desktop");
        bin=Path.Combine(basePath,"bin");startup=Path.Combine(basePath,"Startup");
        Directory.CreateDirectory(basePath);testLog=Path.Combine(basePath,"setup.log");
#else
        testing=false;testLog=null;
#endif
        try{
#if REMOVE
            Remove();
#else
            if(testing&&args[0]=="remove")Remove();else Install();
#endif
            return 0;
        }catch(Exception ex){
            if(testing)Notice(ex.ToString());
            if(!quiet)MessageBox.Show(ex.Message,Label,MessageBoxButtons.OK,MessageBoxIcon.Error);
            else if(!testing){try{Directory.CreateDirectory(profile);File.WriteAllText(Path.Combine(profile,"Setup.log"),ex.ToString(),Utf8);}catch{}}
            return 1;
        }
    }
}
