// Windows desktop integration. No shell replacement or code supplied by a theme.
using System;
using System.Text;
using System.Diagnostics;
using System.Linq;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Windows.Forms;
using System.Web.Script.Serialization;
using Map = System.Collections.Generic.Dictionary<string,object>;

namespace ScenePack {
internal static class Files {
    public static readonly string App=AppDomain.CurrentDomain.BaseDirectory;
    public static string Data=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"ScenePack");
    public static string TestOutput=null;
    public static bool Testing { get {return TestOutput!=null;} }
    public static string Media { get {return Path.Combine(Data,"Media");} }
    public static readonly UTF8Encoding Utf8=new UTF8Encoding(false);
    public static string Rel(params string[] parts){return Path.Combine(App,Path.Combine(parts));}
    public static string PathIn(params string[] parts){return Path.Combine(Data,Path.Combine(parts));}
    public static JavaScriptSerializer Json(){return new JavaScriptSerializer{MaxJsonLength=16*1024*1024,RecursionLimit=100};}
    public static string Get(this Map m,string key,string fallback=""){
        object val;
        return m.TryGetValue(key,out val)&&val!=null?Convert.ToString(val):fallback;
    }
    public static bool Flag(this Map m,string key){return m.Get(key)=="True";}
    public static string Key(string input){
        using(var sha=SHA256.Create())return BitConverter.ToString(sha.ComputeHash(Utf8.GetBytes(input))).Replace("-","").Substring(0,24).ToLowerInvariant();
    }
    public static void Write(string file,string data){
        Directory.CreateDirectory(Path.GetDirectoryName(file));
        string tmp=file+"."+Guid.NewGuid().ToString("N")+".tmp";
        File.WriteAllText(tmp,data,Utf8);
        if(File.Exists(file))File.Replace(tmp,file,null);else File.Move(tmp,file);
    }
    public static Map Read(string path){
        return File.Exists(path)?Json().Deserialize<Map>(File.ReadAllText(path,Utf8)):new Map();
    }
    public static void Log(string s){
        try{
            string f=PathIn("ScenePack.log");
            if(File.Exists(f)&&new FileInfo(f).Length>1024*1024)File.WriteAllText(f,"",Utf8);
            File.AppendAllText(f,DateTime.Now.ToString("s")+" "+s+Environment.NewLine,Utf8);
        }catch{}
    }
    public static void Link(string target,string dest,string args,string description,string icon=null){
        Directory.CreateDirectory(Path.GetDirectoryName(dest));
        dynamic ws=Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
        dynamic sc=ws.CreateShortcut(dest);
        try{
            sc.TargetPath=target;
            sc.Arguments=args;
            sc.WorkingDirectory=Path.GetDirectoryName(target);
            sc.IconLocation=(icon??target)+",0";sc.Description=description;
            sc.Save();
        }finally{Marshal.FinalReleaseComObject(sc);Marshal.FinalReleaseComObject(ws);}
    }
    public static string Startup {get{return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Startup),"ScenePack Desktop.lnk");}}
    public static void StartupSet(bool on){
        if(Testing)throw new Exception("测试环境不会更改登录项。");
        if(File.Exists(Startup)){
            dynamic ws=Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
            dynamic sc=ws.CreateShortcut(Startup);
            try{
                if(!String.Equals(sc.TargetPath,Application.ExecutablePath,StringComparison.OrdinalIgnoreCase))
                    throw new Exception("启动目录中已有同名快捷方式，已保留。");
            }finally{Marshal.FinalReleaseComObject(sc);Marshal.FinalReleaseComObject(ws);}
            if(!on)File.Delete(Startup);
        }else if(on)Link(Application.ExecutablePath,Startup,"--login","景匣 · 登录后启动");
    }
    public static object Bridge(Map msg){
        var si=new ProcessStartInfo(Rel("runtime","python.exe"),"-I -B -X utf8 service.py");
        si.WorkingDirectory=App;si.CreateNoWindow=true;si.UseShellExecute=false;
        si.RedirectStandardInput=true;si.RedirectStandardOutput=true;si.RedirectStandardError=true;
        si.StandardOutputEncoding=Utf8;si.StandardErrorEncoding=Utf8;
        si.EnvironmentVariables["SCENEPACK_DATA"]=Data;
        if(Testing){
            si.EnvironmentVariables["APPDATA"]=PathIn("mock","roaming");
            si.EnvironmentVariables["LOCALAPPDATA"]=PathIn("mock","local");
        }
        using(var proc=Process.Start(si)){
            var output=proc.StandardOutput.ReadToEndAsync();
            var err=proc.StandardError.ReadToEndAsync();
            byte[] data=Utf8.GetBytes(Json().Serialize(msg));
            proc.StandardInput.BaseStream.Write(data,0,data.Length);
            proc.StandardInput.BaseStream.Flush();proc.StandardInput.Close();
            if(!proc.WaitForExit(120000)){proc.Kill();throw new Exception("操作超时，原主题已保留。");}
            if(proc.ExitCode!=0||String.IsNullOrWhiteSpace(output.Result)){
                Log(err.Result);throw new Exception("未能启动主题引擎。请检查完整的安装目录。");
            }
            var answer=Json().Deserialize<Map>(output.Result);
            if(!answer.Flag("ok"))throw new Exception(answer.Get("error"));
            return answer["value"];
        }
    }
    public static string Asset(Map m,string role){
        var obj=(Map)Bridge(new Map{{"op","asset"},{"role",role},{"key",m.Get("key")},{"phase",m.Get("phase")}});
        string path=obj.Get("path");
        if(!File.Exists(path))throw new Exception("未找到预览素材。");
        return path;
    }
    public static void Open(string file){
        if(Testing)throw new Exception("测试不会打开个人文件。");
        Process.Start(new ProcessStartInfo(file){UseShellExecute=true});
    }
    // Only remove copies this instance created. Never delete a selected original
    // or sweep old files in shared directories.
    static readonly HashSet<string> inputs=new HashSet<string>();
    public static void CleanInputs(string id=null){
        lock(inputs){
            foreach(string token in inputs.ToArray()){
                if(id!=null&&token!=id)continue;
                try{File.Delete(PathIn("Media","inputs",token));inputs.Remove(token);}
                catch(Exception e){Log(e.Message);}
            }
        }
    }
    public static object ImportImage(string path,bool video){
        string suffix=Path.GetExtension(path).ToLowerInvariant();
        string id=Guid.NewGuid().ToString("N")+(video?suffix:".png");
        string dst=PathIn("Media","inputs",id);
        Directory.CreateDirectory(Path.GetDirectoryName(dst));
        lock(inputs)inputs.Add(id);
        try{return ImportCopy(path,video,suffix,id,dst);}
        catch{CleanInputs(id);throw;}
    }
    static object ImportCopy(string path,bool video,string suffix,string id,string dst){
        string accent="#268873";int w=0,h=0;
        if(video){
            if((suffix!=".mp4"&&suffix!=".mov")||new FileInfo(path).Length>768L*1024*1024)throw new Exception("请选择不超过 768 MiB 的 MP4 或 MOV。");
            File.Copy(path,dst);
        }else{
            if(new FileInfo(path).Length>80L*1024*1024)throw new Exception("图片过大，请使用 80 MiB 以内的图片。");
            using(var img=Image.FromFile(path)){
                if((long)img.Width*img.Height>64000000)throw new Exception("原图过大，请先缩小到 6400 万像素以内。");
                if(img.PropertyIdList.Contains(0x112)){
                    int o=img.GetPropertyItem(0x112).Value[0];if(o==6)img.RotateFlip(RotateFlipType.Rotate90FlipNone);
                    if(o==8)img.RotateFlip(RotateFlipType.Rotate270FlipNone);
                    if(o==3)img.RotateFlip(RotateFlipType.Rotate180FlipNone);
                }
                double scale=Math.Min(1.0,Math.Min(3840.0/img.Width,2160.0/img.Height));
                w=Math.Max(1,(int)Math.Round(img.Width*scale));h=Math.Max(1,(int)Math.Round(img.Height*scale));
                using(var bmp=new Bitmap(w,h,PixelFormat.Format32bppArgb)){
                    using(var gr=Graphics.FromImage(bmp)){
                        gr.InterpolationMode=InterpolationMode.HighQualityBicubic;gr.DrawImage(img,0,0,w,h);
                    }
                    double best=-1;
                    for(int i=1;i<24;i++)for(int j=1;j<16;j++){
                        Color c=bmp.GetPixel(w*i/24,h*j/16);
                        double score=c.GetSaturation()-Math.Abs(c.GetBrightness()-.48)*1.7;
                        if(c.A>200&&score>best){best=score;accent=String.Format("#{0:X2}{1:X2}{2:X2}",c.R,c.G,c.B);}
                    }
                    bmp.Save(dst,ImageFormat.Png);
                }
            }
        }
        return new {token=id,name=Path.GetFileName(path),src="https://media.scene.local/inputs/"+id,width=w,height=h,accent=accent};
    }
}

[StructLayout(LayoutKind.Sequential)]
internal struct Rect { public int left,top,right,bottom; }
[ComImport,Guid("B92B56A9-8B55-4E14-9A89-0199BBB6F93B"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IDesktopWallpaper {
    void SetWallpaper([MarshalAs(UnmanagedType.LPWStr)]string id,[MarshalAs(UnmanagedType.LPWStr)]string path);
    [return:MarshalAs(UnmanagedType.LPWStr)]string GetWallpaper([MarshalAs(UnmanagedType.LPWStr)]string id);
    [return:MarshalAs(UnmanagedType.LPWStr)]string GetMonitorDevicePathAt(uint i);
    uint GetMonitorDevicePathCount();
    Rect GetMonitorRECT([MarshalAs(UnmanagedType.LPWStr)]string id);
    void SetBackgroundColor(uint c);
    uint GetBackgroundColor();
    void SetPosition(int p);
    int GetPosition();
    void SetSlideshow(IntPtr array);
    IntPtr GetSlideshow();
    void SetSlideshowOptions(int opt,uint ticks);
    void GetSlideshowOptions(out int opt,out uint ticks);
    void AdvanceSlideshow([MarshalAs(UnmanagedType.LPWStr)]string id,int dir);
    int GetStatus();
}

internal static class Wall {
#if VERIFY
    internal static object ReadStatus(){
        IDesktopWallpaper w=(IDesktopWallpaper)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("C2CF3110-460E-4FC1-B9D0-8A1C0C9CC4BD")));
        try{
            uint count=w.GetMonitorDevicePathCount();
            var result=new List<object>();
            for(uint i=0;i<count;i++){
                string id=w.GetMonitorDevicePathAt(i);
                Rect r=w.GetMonitorRECT(id);
                result.Add(new {width=r.right-r.left,height=r.bottom-r.top,hasPicture=!String.IsNullOrEmpty(w.GetWallpaper(id))});
            }
            return new {count=count,status=w.GetStatus(),screens=result};
        }finally{Marshal.FinalReleaseComObject(w);}
    }
#endif
    static string Receipt {get{return Files.PathIn("wallpaper.json");}}
    internal static bool Active {get{return File.Exists(Receipt);}}
    internal static void Set(Rectangle screen,string newImage){
        if(Files.Testing)throw new Exception("测试模式保留桌面壁纸。");
        if(newImage==null&&!Active)return;
        IDesktopWallpaper w=(IDesktopWallpaper)Activator.CreateInstance(Type.GetTypeFromCLSID(
            new Guid("C2CF3110-460E-4FC1-B9D0-8A1C0C9CC4BD")));
        try{
            // DSS_ENABLED is normally set even for a static picture. Only the
            // SLIDESHOW and DISABLED_BY_REMOTE_SESSION bits preclude a change.
            if((w.GetStatus()&6)!=0)throw new Exception("系统正在使用幻灯片或远程会话，已保留。请先在本机 Windows 中改用图片背景。");
            string id=null;
            for(uint i=0;i<w.GetMonitorDevicePathCount();i++){
                string k=w.GetMonitorDevicePathAt(i);
                Rect r=w.GetMonitorRECT(k);
                if(screen.Left==r.left&&screen.Top==r.top){id=k;break;}
            }
            var receipts=Files.Read(Receipt);
            if(newImage!=null&&id==null)throw new Exception("没有找到此显示器，请重新选择。");
            if(newImage!=null){
                string before=w.GetWallpaper(id);
                if(receipts.ContainsKey(id)){
                    Map row=(Map)receipts[id];
                    if(!String.Equals(before,row.Get("after"),StringComparison.OrdinalIgnoreCase))
                        throw new Exception("壁纸已被其他程序更改，已保留当前图片。请先在设置中解除壁纸关联。");
                    before=row.Get("before");
                }
                if(String.IsNullOrEmpty(before)||!File.Exists(before))throw new Exception("无法记录现有背景，未更换壁纸。请先在 Windows 中选择一张本地图片。");
                var dir=Files.PathIn("Wallpaper");
                Directory.CreateDirectory(dir);
                var after=Path.Combine(dir,Files.Key(newImage)+".png");
                if(!File.Exists(after))File.Copy(newImage,after);
                var previous=w.GetWallpaper(id);
                w.SetWallpaper(id,after);
                try{
                    receipts[id]=new Map{{"before",before},{"after",after}};
                    Files.Write(Receipt,Files.Json().Serialize(receipts));
                }catch{w.SetWallpaper(id,previous);throw;}
            }else{
                var conflict=false;
                foreach(string k in receipts.Keys.ToArray()){
                    var row=(Map)receipts[k];
                    if(!String.Equals(w.GetWallpaper(k),row.Get("after"),StringComparison.OrdinalIgnoreCase)){
                        conflict=true;receipts.Remove(k);continue;
                    }
                    if(!File.Exists(row.Get("before"))){conflict=true;continue;}
                    w.SetWallpaper(k,row.Get("before"));receipts.Remove(k);
                }
                if(receipts.Count==0)File.Delete(Receipt);else Files.Write(Receipt,Files.Json().Serialize(receipts));
                if(conflict)throw new Exception("部分原图不存在或壁纸已在系统中更换。已保留这些显示器的当前背景。");
            }
        }finally{Marshal.FinalReleaseComObject(w);}
    }
}
}
