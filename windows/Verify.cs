using System;
using System.IO;
using System.Threading.Tasks;
using Microsoft.Web.WebView2.Core;
using System.Collections.Generic;
using System.Runtime.InteropServices;
namespace ScenePack {
internal sealed partial class Host {
    // Only compiled in the separate QA build. The release never loads a test script.
#if VERIFY
    [DllImport("user32.dll")]static extern IntPtr GetShellWindow();
    [DllImport("user32.dll")]static extern IntPtr GetWindow(IntPtr handle,uint command);
    [DllImport("user32.dll")]static extern int GetWindowLong(IntPtr handle,int index);
    static bool Behind(IntPtr lower,IntPtr higher){
        if(lower==IntPtr.Zero||higher==IntPtr.Zero)return false;
        var visited=new HashSet<IntPtr>();
        for(IntPtr h=higher;h!=IntPtr.Zero&&visited.Count<5000&&visited.Add(h);h=GetWindow(h,2))
            if(h==lower)return true;
        return false;
    }
    async Task<object> VerifySurface(Dictionary<string,object> m){
        if(!Files.Testing)throw new Exception("Test profile required");
        var d=surface;
        switch(m.Get("task")){
            case "state":return new {visible=DesktopVisible,created=d!=null,host=Visible,locked=locked,failed=desktopFailed};
            case "open":Reveal("");return true;
            case "hotkey":ReturnShortcut();return true;
            case "extraKey":ExtraKey(Convert.ToInt32(m["value"]));return true;
            case "theme":Deliver(Program.Requests(new[]{"--theme",m.Get("value")}));return true;
            case "idle":surface.Post("idle",true);return true;
            case "locked":locked=m.Flag("value");ArrangeDesktop(true);return true;
            case "command":Deliver(Program.Requests(new[]{"--"+m.Get("value")}));return true;
        }
        if(d==null||!d.Ready)throw new Exception("No desktop surface");
        switch(m.Get("task")){
            case "zoom":d.TestZoom=Convert.ToDouble(m["value"]);return true;
            case "probe":{
                IntPtr handle=d.Handle,before=Win.GetForegroundWindow();
                int style=GetWindowLong(handle,-20);
                bool mouse=Win.SendMessage(handle,0x21,handle,(IntPtr)0x02010001)==(IntPtr)3;
                bool moved=Win.SetWindowPos(handle,IntPtr.Zero,0,0,0,0,0x13);
                bool unchanged=Win.GetForegroundWindow()==before;
                bool keys=d.FocusScene();
                IntPtr shell=GetShellWindow();
                d.FollowShell(Handle);
                bool restored=Behind(Handle,handle)&&(GetWindowLong(handle,-20)&8)==0;
                d.FollowShell(IntPtr.Zero);
                return new {mouse=mouse,styles=(style&0x08000080)==0x08000080,moved=moved,keys=keys,reanchored=restored,
                    belowWindow=Behind(handle,Handle),shellPresent=shell!=IntPtr.Zero,aboveShell=Behind(shell,handle),
                    preserved=unchanged,bounds=d.Bounds.ToString()};
            }
            case "js":return await d.Renderer.ExecuteScriptAsync(m.Get("value"));
            case "key":{
                string key=m.Get("value");
                var vk=new Dictionary<string,int>{{"Tab",9},{"Escape",27},{"Enter",13},{"ArrowLeft",37},
                    {"ArrowUp",38},{"ArrowRight",39},{"ArrowDown",40}};
                foreach(var type in new[]{"rawKeyDown","keyUp"}){
                    var evt=new {type=type,key=key,code=key.Length==1?"Key"+key.ToUpperInvariant():key,
                        windowsVirtualKeyCode=vk.ContainsKey(key)?vk[key]:(int)Char.ToUpperInvariant(key[0])};
                    await d.Renderer.CallDevToolsProtocolMethodAsync("Input.dispatchKeyEvent",Files.Json().Serialize(evt));
                }
                return true;
            }
            case "mouse":{
                // A real hit test within this test WebView only, without moving
                // the user's mouse pointer or dispatching OS-wide input.
                var core=d.Renderer;
                string point=await core.ExecuteScriptAsync("(()=>{const r=document.querySelector("+
                    Files.Json().Serialize(m.Get("value"))+").getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2}})()");
                var coords=Files.Json().Deserialize<Dictionary<string,object>>(point);
                foreach(string type in new[]{"mouseMoved","mousePressed","mouseReleased"}){
                    coords["type"]=type;coords["button"]=type=="mouseMoved"?"none":"left";
                    coords["clickCount"]=type=="mouseMoved"?0:1;
                    await core.CallDevToolsProtocolMethodAsync("Input.dispatchMouseEvent",Files.Json().Serialize(coords));
                }
                return true;
            }
        }
        throw new Exception("Unknown surface test");
    }
    object NativeChecks(){
        // Verify foreground matching against our own invisible window. No user
        // applications are started, brought forward or closed in this test.
        string target=System.Windows.Forms.Application.ExecutablePath;
        var probe=new Catalog();
        Directory.CreateDirectory(Files.PathIn("Media","icons"));
        var sample=Files.PathIn("测试 入口.lnk");
        Files.Link(target,sample,"","景匣 QA");
        var app=probe.AddManual(sample);
        var running=probe.Running();
        if(!app.Matches(Handle)||!running.ContainsKey(app.id)||running[app.id]!=Handle)
            throw new Exception("Window and shortcut matching failed");
        var store=new Catalog.Entry{kind="store",launch=@"shell:AppsFolder\Sample_000!App",exe=""};
        if(store.Matches(target,"")||store.Matches("","Other_000!App")||!store.Matches("","Sample_000!App"))
            throw new Exception("Store app matching failed");
        var notepad=new Catalog.Entry{id="notepad",exe="notepad.exe",kind="exe"};
        if(notepad.Matches(target,"")||!notepad.Matches("","Microsoft.WindowsNotepad_8wekyb3d8bbwe!App"))
            throw new Exception("Notepad app matching failed");
        return new {window=true,shortcut=true,store=true,aliases=true};
    }
#endif
    async Task Verify(){
#if VERIFY
        try{
            var testArt=Files.ImportImage(Files.Rel("ui","orbit.png"),false);
            object wall;
            try{wall=Wall.ReadStatus();}catch(Exception e){wall=new {error=e.Message};}
            var script="window.__qaAssets="+Files.Json().Serialize(new {testArt=testArt,wall=wall,native=NativeChecks()})+";\n"+File.ReadAllText(Files.Rel("verify.js"),Files.Utf8);
            await web.CoreWebView2.ExecuteScriptAsync(script);
            var start=DateTime.UtcNow;
            while((DateTime.UtcNow-start).TotalSeconds<125){
                await Task.Delay(120);
                if(closing)return;
                string response=await web.CoreWebView2.ExecuteScriptAsync("window.__qaState||{}");
                var state=Files.Json().Deserialize<Dictionary<string,object>>(response);
                if(state.ContainsKey("shot")){
                    string id=state.Get("shot");
                    if(!System.Text.RegularExpressions.Regex.IsMatch(id,"^[a-z0-9-]{1,50}$"))throw new Exception("Unknown screen");
                    var renderer=state.Flag("surface")?surface.Renderer:web.CoreWebView2;
                    using(var stream=File.Create(Path.Combine(Files.TestOutput,id+".png")))
                        await renderer.CapturePreviewAsync(CoreWebView2CapturePreviewImageFormat.Png,stream);
                    await web.CoreWebView2.ExecuteScriptAsync("window.__qaState={}");
                }else if(state.ContainsKey("size")){
                    var size=state.Get("size").Split('x');
                    if(state.ContainsKey("zoom"))web.ZoomFactor=Convert.ToDouble(state["zoom"]);
                    Bounds=new System.Drawing.Rectangle(0,0,Math.Min(2560,Int32.Parse(size[0])),Math.Min(1600,Int32.Parse(size[1])));
                    await web.CoreWebView2.ExecuteScriptAsync("window.__qaState={}");
                }else if(state.ContainsKey("done")){
                    Files.Write(Path.Combine(Files.TestOutput,"result.json"),response);
                    Environment.ExitCode=state.Flag("ok")?0:4;Quit();return;
                }
            }
            throw new Exception("UI regression timed out");
        }catch(Exception ex){
            Files.Log(ex.ToString());Environment.ExitCode=5;Quit();
        }
#else
        await Task.Yield();
#endif
    }
}
}
