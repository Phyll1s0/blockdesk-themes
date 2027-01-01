using System;
using System.Diagnostics;
using System.Drawing;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Forms;
using Map=System.Collections.Generic.Dictionary<string,object>;

namespace ScenePack {
internal sealed partial class Host {
    DesktopLayer surface;
    ToolStripMenuItem desktopChoice;
    bool desktopMode,desktopPaused,desktopHidden,desktopFailed,parkWhenReady,quietStartup;
    DateTime surfaceStarted;
    Map status;
    bool DesktopWanted {get{return desktopMode&&!desktopPaused&&!desktopHidden&&!desktopFailed;}}
    bool DesktopVisible {get{return surface!=null&&surface.Ready&&surface.Visible;}}
    string DesktopIntent {
        get{
            if(args.Contains("--window"))return "window";
            if(args.Contains("--native"))return "native";
            if(args.Contains("--desktop"))return "desktop";
            return "";
        }
    }
    void StartupMode(Map p){
        var mode=DesktopIntent;
        desktopMode=mode=="desktop"||(mode!="window"&&p.Flag("interactiveDesktop"));
        desktopPaused=p.Flag("paused");
        desktopHidden=mode=="native"||args.Contains("--tray");
        bool hasPanel=Program.Requests(args).Any(n=>n!="page=desktop"&&n!="page=native"&&!n.StartsWith("theme="));
        quietStartup=!Files.Testing&&!hasPanel&&(desktopHidden||DesktopWanted);
    }
    void AddDesktopMenu(ContextMenuStrip menu){
        desktopChoice=new ToolStripMenuItem("开启互动桌面");
        desktopChoice.Click+=(s,e)=>DesktopCommand(DesktopVisible?"native":"desktop");
        menu.Items.Add(desktopChoice);
        menu.Items.Add("窗口模式",null,delegate{DesktopCommand("window");});
    }
    void RefreshDesktopMenu(){
        if(desktopChoice!=null)desktopChoice.Text=DesktopVisible?"显示原桌面":desktopMode&&!desktopFailed?"恢复互动桌面":"开启互动桌面";
    }
    void DesktopCommand(string mode){
        if(mode=="native"){
            // Temporary reveal. The saved display preference and the real
            // Windows wallpaper, files and Explorer icon state stay intact.
            parkWhenReady=false;desktopHidden=true;requested=null;ArrangeDesktop(true);
            if(dock!=null)dock.Conceal();
            if(outline!=null)outline.EnableOutline(Handle,false,edgeColor);
            if(Visible)Hide();
            RefreshDesktopMenu();WriteStatus();
            Emit("window",WindowInfo());
            return;
        }
        if(mode=="desktop"||mode=="window")Emit("desktopCommand",mode);
    }
    void WriteStatus(){
        if(status==null||closing||Files.Testing)return;
        status["interactiveDesktop"]=desktopMode;
        status["desktopVisible"]=DesktopVisible;
        status["extraKeys"]=extraKeys;
        status["keyConflicts"]=keyConflicts.ToArray();
        status["desktopStatus"]=desktopFailed?"error":!desktopMode?"window":desktopPaused?"paused":
            desktopHidden?"hidden":locked?"locked":DesktopVisible?"active":"loading";
        Files.Write(Files.PathIn("runtime.json"),Files.Json().Serialize(status));
    }
    void UpdateDesktop(Map m){
        desktopMode=m.Flag("interactiveDesktop");desktopPaused=m.Flag("paused");
        if(!desktopMode||desktopPaused){
            parkWhenReady=false;
            if(!desktopMode){desktopHidden=false;desktopFailed=false;}
            StopDesktop();return;
        }
        if(!m.ContainsKey("surface")||m["surface"]==null||desktopFailed)return;
        string json=Files.Json().Serialize(new {topic="surface",value=m["surface"]});
        if(surface==null){
            DesktopLayer layer=null;
            layer=new DesktopLayer(
                input=>{if(layer==surface&&!locked&&!closing&&!openingDialog)Emit("desktopInput",input);},
                ()=>{if(layer==surface&&!closing)SurfaceReady();},
                reason=>{if(!closing&&IsHandleCreated)BeginInvoke((Action)(()=>SurfaceFailure(layer,reason)));},
                ()=>{if(layer==surface&&!closing)DesktopCommand("native");});
            surface=layer;
            surfaceStarted=DateTime.UtcNow;
            layer.UpdateScene(json);
            ArrangeDesktop(true);
            StartSurface(layer);
        }else{
            surface.UpdateScene(json);
            ArrangeDesktop(false);
        }
    }
    async void StartSurface(DesktopLayer layer){
        try{await layer.Initialize(web.CoreWebView2.Environment);}
        catch(Exception e){SurfaceFailure(layer,e.Message);}
    }
    void SurfaceReady(){
        ArrangeDesktop(true);
        if(parkWhenReady&&DesktopVisible){parkWhenReady=false;Park();}
        RefreshDesktopMenu();WriteStatus();Emit("window",WindowInfo());
    }
    void SurfaceFailure(DesktopLayer layer,string reason){
        if(closing||layer!=surface)return;
        Files.Log("Desktop surface: "+reason);
        desktopFailed=true;parkWhenReady=false;
        StopDesktop();WriteStatus();Emit("window",WindowInfo());
        if(!locked&&!desktopHidden&&!Files.Testing&&!Visible)Reveal("");
        Emit("notice","互动桌面未能启动，已保留窗口模式。可从托盘重新开启。");
    }
    void StopDesktop(){
        var layer=surface;
        surface=null;
        if(layer!=null){layer.Hide();layer.Dispose();}
        RefreshDesktopMenu();
    }
    void ArrangeDesktop(bool force){
        if(surface==null||closing)return;
        var working=Files.Testing?new Rectangle(0,0,1440,900):Current.WorkingArea;
        if(!surface.Ready&&(DateTime.UtcNow-surfaceStarted).TotalSeconds>22&&!locked){
            SurfaceFailure(surface,"The first frame timed out");return;
        }
        surface.Arrange(working,DesktopWanted&&!locked,force);
    }
    void Park(){
        if(!DesktopWanted||locked||closing)return;
        if(!DesktopVisible){parkWhenReady=true;return;}
        parkWhenReady=false;
        if(Visible)Hide();
        ArrangeDesktop(true);
        Emit("window",WindowInfo());
    }
    void ResumeDesktop(bool park){
        desktopHidden=false;desktopFailed=false;
        requested=null;
        parkWhenReady=park;
        if(surface!=null&&surface.Ready)SurfaceReady();
        else RefreshDesktopMenu();
    }
    void ReturnShortcut(){
        if(DesktopVisible)Reveal("apps");
        else if(desktopMode&&!desktopPaused&&!desktopFailed)DesktopCommand("desktop");
        else Reveal("scene");
    }
}
}
