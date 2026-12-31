using System;
using System.IO;
using System.Threading.Tasks;
using Microsoft.Web.WebView2.Core;
using System.Collections.Generic;
namespace ScenePack {
internal sealed partial class Host {
    // Only compiled in the separate QA build. The release never loads a test script.
#if VERIFY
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
                    using(var stream=File.Create(Path.Combine(Files.TestOutput,id+".png")))
                        await web.CoreWebView2.CapturePreviewAsync(CoreWebView2CapturePreviewImageFormat.Png,stream);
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
