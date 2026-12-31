import AppKit
import SwiftUI
import UniformTypeIdentifiers
import Foundation
// The standalone macOS 27 CLT SDK lacks the SwiftUI State macro plugin.
typealias ViewState<Value> = SwiftUI.State<Value>

private let fs=FileManager.default
let accent=Color(red:0.38,green:0.91,blue:0.78)
let ink=Color(red:0.053,green:0.072,blue:0.103)
private let panel=Color(red:0.085,green:0.108,blue:0.14)
private let engine=Bundle.main.resourceURL!.appendingPathComponent("Engine/pack.py")
private let kindNames=["desktop":"桌面","bars":"桌面上沿与 Dock","finder":"访达","terminal":"终端","chrome":"Chrome","lock":"动态锁屏","apps":"应用配色","entry":"解锁动画","items":"文件外观"]
private let symbol=["desktop":"macwindow","bars":"menubar.dock.rectangle","finder":"folder","terminal":"terminal","chrome":"globe","lock":"lock.display","apps":"paintpalette","entry":"door.left.hand.open","items":"doc.on.doc"]
struct Item:Decodable,Identifiable {
    let key,name,status,detail:String
    let image,folder,designFile:String?
    let userSaver,nativeLock,start,needsDesktop,needsLogin,onLogin:Bool?
    let gallery:[String]?
    var phaseIndex:Int?=nil
    let rules:[FileRule]?
    let itemStyle:String?
    let bars:SceneBars?
    let barImages:[String:String]?
    let barSlots:[String]?
    let barTarget,activeDesktop:String?
    let size:Int
    var id:String{key}
    var label:String{
        if key=="chrome" && status=="same" {return folder==nil ? "素材匹配":"已生成"}
        if nativeLock==true && status=="same" {return "已选用"}
        if userSaver==true && status=="same" {return "已安装"}
        return ["ready":"可导入","same":"已就位","blocked":"不可用","manual":"需设置"][status] ?? status
    }
    var pictures:[String]{gallery ?? (image.map{[$0]} ?? [])}
}
struct WorkspacePreset:Decodable {
    let selected,targets:[String]
    let recommended:Bool
    let look,start:String?
    var restoring:[String]?=nil
}
enum ImportScope {case selected,workspace,whole,asPack}
struct Plan:Decodable{
    var preset:WorkspacePreset?=nil
    var presetIssue:String?=nil
    var worldID:String?=nil
    let name,version,id,digest,author,license:String
    let rows:[Item]
    let format:String?
    let style:AppStyles?
    let roles:[MacWorldRole]?
}
struct Recent:Decodable,Identifiable{let id,name,state:String;let keys:[String];let admin:Bool;let chromeKey,saverKey:String?;let nativeLock:Bool?}
struct ResultInfo:Decodable{
    let message,error,chromeKey,name:String?
    let targets,restoredTargets,cleared:[String]?
    var changed:[String]?=nil
    var googleWarning:String?=nil
    let folders,preserved:[String]?
    let items:[Recent]?
    let admin,complete,chrome:Bool?
    var workspace:Bool?=nil
    var asPack:Bool?=nil
    var worldID:String?=nil
    let checks:[OffStep]?
    let problems:[String]?
    var pending,backups:Int?
    var planned,removed,restored:[String]?
    var aerial,saver:Bool?
    var removalIncludesApp:Bool{(planned ?? []).contains("/Applications/景匣.app")}
    var removedApp:Bool{(removed ?? []).contains("/Applications/景匣.app")}
    func removalReview(themesOnly:Bool)->String{
        if complete != true {return removalIssues}
        var lines=[String]()
        if let count=pending,count>0{lines.append("还原 \(count) 批主题改动。手动改过的内容会保留。")}
        if !themesOnly && removalIncludesApp {
            lines.append("退出桌面，恢复系统 Dock，关闭景匣登录项。")
            let files=Set(planned ?? [])
            let names=[("景匣.app","景匣"),("scenepack","命令行"),("scene-pack","创作 Skill")]
                .filter{pair in files.contains{URL(fileURLWithPath:$0).lastPathComponent==pair.0}}.map{$0.1}
            lines.append("把"+(names+["本机设置"]).joined(separator:"、")+"移到废纸篓。")
        }else if themesOnly{lines.append("保留景匣和工具。")}
        if aerial==true{lines.append("还原景匣接管的系统墙纸和锁屏。")}
        if admin==true{lines.append("更改共享航拍时系统会要求管理员验证。")}
        if chrome==true{lines.append("如果 Chrome 已加载景匣扩展，请在浏览器里移除。")}
        if !(preserved ?? []).isEmpty{lines.append("另有 \(preserved?.count ?? 0) 项会保留。")}
        lines.append("\n保留「我的主题」、原始主题包和录屏。")
        return lines.joined(separator:"\n")
    }
    var removalIssues:String{
        let issues=(problems ?? []).prefix(3).map{row -> String in
            let words=row.split(separator:" ",maxSplits:1)
            return words.count==2 && words[0].first?.isNumber==true ? String(words[1]):row
        }
        if issues.isEmpty{return message ?? error ?? "请检查安装记录。"}
        return issues.joined(separator:"\n")+"\n\n恢复记录还在，可以从这里重试。"
    }
}
struct Failure:LocalizedError{let reason:String;init(_ s:String){reason=s};var errorDescription:String?{reason}}
func run(_ args:[String]) throws -> Data{
    let task=Process(),out=Pipe()
    task.executableURL=URL(fileURLWithPath:"/usr/bin/python3")
    task.arguments=["-I","-B",engine.path]+args
    task.environment=ProcessInfo.processInfo.environment.merging(["SCENEPACK_MANAGER_CONNECT":"1"]){_,flag in flag}
    task.standardOutput=out;task.standardError=FileHandle.nullDevice
    try task.run()
    let raw=out.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    if task.terminationStatus != 0 {
        if let info=try? JSONDecoder().decode(ResultInfo.self,from:raw){
            if let error=info.error {throw Failure(error)}
            if info.complete != nil {return raw}
        }
        throw Failure("请检查 Mac 是否已安装命令行工具和 Python 3.9 或更高版本。")
    }
    return raw
}
private func quoted(_ s:String)->String{"'"+s.replacingOccurrences(of:"'",with:"'\\''")+"'"}
func fresh() throws ->URL{
    let dir=fs.temporaryDirectory.appendingPathComponent("Scene-"+UUID().uuidString,isDirectory:true)
    try fs.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
    return dir
}

@MainActor final class Model:ObservableObject{
    static var defaultTargets:Set<String>{Set(UserDefaults.standard.stringArray(forKey:"SceneAppDefaultsV1") ?? [])}
    static func defaults(_ keys:Set<String>,look:String){
        let prefs=UserDefaults.standard
        if keys.isEmpty{
            prefs.removeObject(forKey:"SceneAppDefaultsV1");prefs.removeObject(forKey:"SceneAppLookV1")
        }else{
            prefs.set(keys.sorted(),forKey:"SceneAppDefaultsV1");prefs.set(look,forKey:"SceneAppLookV1")
        }
    }
    var worldWindow:WorldWindow?
    @Published var plan:Plan?
    @Published var active="desktop"
    @Published var frame=0
    @Published var selected=Set<String>(){
        didSet{
            if !selected.contains("desktop") || (mode == .workspace && !selected.isSubset(of:Self.linkable)){
                mode = .selected
            }
        }
    }
    @Published var busy=""
    @Published var note=""
    @Published var error=""
    @Published var history:[Recent]=[]
    @Published var themes:[ThemeCard]=[]
    @Published var mode:ImportScope = .selected
    @Published var choices:PackChoices?
    static let linkable:Set<String>=["desktop","bars","finder","terminal","apps"]
    var replace:Bool{
        get { mode == .whole }
        set { mode = newValue ? .whole:.selected }
    }
    var linking:Bool {mode == .workspace && selected.contains("desktop") && selected.isSubset(of:Self.linkable)}
    func selectMode(_ next:ImportScope){
        if next == .workspace {
            guard let preset=plan?.preset else{note=plan?.presetIssue ?? "请先核对本机配色。";return}
            let choices=Set(preset.targets)
            let desired=Set(preset.selected)
            guard desired.contains("desktop"),desired.isSubset(of:Self.linkable),
                  desired.contains("apps") == !choices.isEmpty,
                  desired.isSubset(of:availableComponents(for:choices)) else{
                note="部分组件不可用。请检查后再联动，当前选择已保留。";return
            }
            appChoices=choices
            if !choices.isEmpty {appLook=preset.look ?? "dark"}
            selected=desired
        }
        mode=next
    }
    @Published var skipped=0
    @Published var report:ResultInfo?
    @Published var stylePage:StylePage?
    @Published var barEditor=false
    @Published var links=false
    @Published var fileArtEditor=false
    @Published var filesEditor=false
    @Published var fileScope:FileReview?
    @Published var appChoices=Set<String>()
    @Published var appLook="dark"
    @Published var exported:URL?
    @Published var lastChrome:ChromeExport?
    private var draft:URL?
    func discardDraft(){if let draft{try? fs.removeItem(at:draft);self.draft=nil}}
    func resetNote(){report=nil;note="";exported=nil}
    func showStyles(_ page:StylePage = .apps){
        guard available,plan?.style != nil else{return}
        stylePage=page
    }
    func acceptDraft(_ copy:URL,_ preview:Plan,_ thumbs:URL,component:String){
        clearCache();discardDraft()
        current=copy;draft=copy.deletingLastPathComponent();plan=preview;cache=thumbs
        frame=0
        if ready.contains(component){selected.insert(component)}
        selected.formIntersection(ready)
        active=preview.rows.first(where:{$0.key==component})?.key ?? preview.rows.first?.key ?? ""
        replace=false
        note=component=="items" ? "规则已更新。要改本机文件，请先选择文件夹并核对明细。":"新图案只在预览中。点「应用所选」或「只收藏」保存副本。"
        if !preview.rows.contains(where:{$0.key==component}){note="已从预览副本中移除这项，原包和本机设置保留。"}
    }
    func acceptColors(_ choice:Set<String>,look:String,copy:URL?,preview:Plan?,thumbs:URL?){
        if let copy,let preview,let thumbs{
            clearCache();discardDraft()
            current=copy;draft=copy.deletingLastPathComponent()
            plan=preview;cache=thumbs
            note="新配色在预览中，应用或收藏后保留。"
        }
        appChoices=choice;appLook=look
        if choice.isEmpty {selected.remove("apps")} else{selected.insert("apps")}
        if plan?.rows.contains(where:{$0.key=="apps"})==true {active="apps";frame=0}
        selected.formIntersection(ready)
    }
    var appNames:[String]{plan?.style?.targets.filter{appChoices.contains($0.key)}.map{$0.name} ?? []}
    @Published var revision=0
    private var refreshID=0
    @Published var editor:DesktopArt?
    private var artworkRequest:DesktopArt?
    func editArtwork(_ art:DesktopArt){
        artworkRequest=art;editor=nil
    }
    func continueArtwork(){
        guard let art=artworkRequest else{return}
        artworkRequest=nil
        if plan != nil,current != nil{barEditor=true;return}
        // From the home page start with the *current* artwork, including edits
        // from other packs. Do not substitute an old copy with a similar name.
        busy="正在准备这套桌面的图案"
        Task{
            defer{busy=""}
            do{
                let output=try await Task.detached{
                    try DraftPack.create{out in
                        let revision=try StudioBridge.read(art)
                        try SceneExport.create(revision.design,art:art,url:out)
                    }
                }.value
                selected=[];appChoices=[]
                acceptDraft(output.0,output.1,output.2,component:"bars")
                note="只编辑当前桌面的上下栏，无需重新安装桌面。"
                barEditor=true
            }catch{self.error=error.localizedDescription}
        }
    }
    @Published var assistant:ChromeExport?
    @Published var media:PreviewMovie?
    func editPreview(_ path:String) {
        guard let cache,busy.isEmpty,editor==nil,assistant==nil,
              path==cache.appendingPathComponent("verified.blockskin").path else{return}
        busy="正在打开编辑器"
        Task{
            defer{busy=""}
            let artwork=selected.contains("bars") ? plan?.rows.first{$0.key=="bars"}:nil
            do{editor=try await Task.detached{
                let art=try DesktopArt(file:URL(fileURLWithPath:path))
                return try art.previewing(artwork?.bars,images:artwork?.barImages ?? [:])
            }.value}
            catch{self.error=error.localizedDescription}
        }
    }
    var chrome:ChromeExport? {
        if let plan {
            guard let folder=plan.rows.first(where:{$0.key=="chrome"})?.folder else{return nil}
            return ChromeExport(id:URL(fileURLWithPath:folder).lastPathComponent,name:plan.name)
        }
        if let lastChrome{return lastChrome}
        guard let recent=history.first(where:{$0.chromeKey != nil}),let key=recent.chromeKey else{return nil}
        return ChromeExport(id:key,name:recent.name)
    }
    var current:URL?
    var cache:URL?
    var item:Item?{plan?.rows.first{$0.id==active}}
    var total:Int{plan?.style?.bytes ?? plan?.rows.reduce(0){$0+$1.size} ?? 0}
    private func availableComponents(for targets:Set<String>)->Set<String>{
        Set(plan?.rows.filter{(["ready","same"].contains($0.status) || ($0.key=="items" && $0.status=="manual" && fileScope != nil)) && ($0.key != "apps" || !targets.isEmpty)}.map{$0.key} ?? [])
    }
    var ready:Set<String>{availableComponents(for:appChoices)}
    var stored:ThemeCard?{themes.first{$0.id==plan?.digest}}
    func choose(_ key:String,_ on:Bool){
        if on{selected.insert(key)}
        else{
            selected.remove(key)
            if key=="desktop"{selected.remove("bars");replace=false}
        }
    }
    var replacing:Bool{replace && selected.contains("desktop")}
    private var matchesPreset:Bool{
        guard linking,let preset=plan?.preset else{return false}
        return selected==Set(preset.selected) && appChoices==Set(preset.targets)
    }
    var followsManaged:Bool{
        guard matchesPreset,let preset=plan?.preset,preset.restoring?.isEmpty==true else{return false}
        return appChoices.isEmpty || appLook==(preset.look ?? "dark")
    }
    var missing:String{
        let labels=["finder":"访达","terminal":"终端","lock":"锁屏","apps":"应用配色","entry":"解锁动画"]
        if matchesPreset,let actual=plan?.preset?.restoring{return actual.compactMap{labels[$0]}.joined(separator:"、")}
        let candidates=linking ? ["finder","terminal","apps"]:["finder","terminal","apps","lock","entry"]
        return candidates.filter{!selected.contains($0)}.compactMap{labels[$0]}.joined(separator:"、")
    }
    var linkSummary:String{
        if !missing.isEmpty{return "会收起旧主题的"+missing+"效果。"}
        let names=["desktop":"桌面","bars":"上下栏","finder":"访达","terminal":"终端","apps":"应用配色"]
        let list=plan?.rows.compactMap{selected.contains($0.key) ? names[$0.key]:nil} ?? []
        return "联动"+list.joined(separator:"、")+"。"
    }
    var available:Bool{
        busy.isEmpty && assistant==nil && editor==nil && !barEditor && !fileArtEditor && !filesEditor && !links && stylePage==nil && NSApp.mainWindow?.attachedSheet==nil
    }
    func open(_ item:ThemeCard){
        guard let file=item.source else{error="找不到对应的主题副本。";return}
        load(file,card:item)
    }
    func activate(_ card:ThemeCard){
        guard available else{return}
        if !card.canActivate {open(card);return}
        execute(["switch",card.id,"--revision",String(card.updated)],admin:false)
    }
    func saveOnly(){
        guard available,let p=plan,let file=current else{return}
        execute(["library","add",file.path,"--expect",p.digest],admin:false)
    }
    func forget(_ card:ThemeCard){
        guard available else{return}
        let alert=NSAlert()
        alert.messageText="从主题库移除「"+card.name+"」？"
        alert.informativeText="只有主题库里的副本会移到废纸篓。保留原文件、编辑记录和正在使用的效果。"
        alert.addButton(withTitle:"取消")
        alert.addButton(withTitle:"移除副本").hasDestructiveAction=true
        if alert.runModal() == .alertSecondButtonReturn {
            execute(["library","remove",card.id,"--yes"],admin:false)
        }
    }
    func off(workspace:Bool=false){
        guard available else{return}
        execute(workspace ? ["off","--workspace"]:["off"],admin:false)
    }
    func home(){
        guard busy.isEmpty,assistant==nil,editor==nil,NSApp.mainWindow?.attachedSheet==nil else{return}
        clearCache();discardDraft();current=nil;plan=nil;selected=[];resetNote()
    }
    func sample(_ initial:String?=nil){
        guard let pack=Bundle.main.url(forResource:"Tidal-Radio",withExtension:"scenepack") else{
            error="内置主题缺失，请检查安装。";return
        }
        load(pack,initial:initial,showStyle:initial=="apps")
    }
    func uninstall(themesOnly:Bool=false){
        guard available,worldWindow?.writing != true else{return}
        let flags=themesOnly ? ["--themes-only"]:[]
        busy="正在核对安装记录"
        Task{
            do{
                let report=try await Task.detached{
                    try JSONDecoder().decode(ResultInfo.self,from:run(["uninstall","--dry-run"]+flags))
                }.value
                busy=""
                let alert=NSAlert()
                alert.alertStyle = .warning
                alert.messageText=themesOnly ? "还原并清理导入记录？":"卸载景匣，保留主题包？"
                alert.informativeText=report.removalReview(themesOnly:themesOnly)
                if !themesOnly && report.complete==true && !report.removalIncludesApp{
                    alert.messageText="未找到已登记的景匣安装"
                    alert.informativeText="请从安装到「应用程序」的景匣卸载。没有改动你的文件。"
                    alert.addButton(withTitle:"好")
                    alert.runModal()
                    return
                }
                guard report.complete==true else{
                    alert.messageText="有项目需要先处理"
                    alert.addButton(withTitle:"好")
                    alert.runModal()
                    return
                }
                alert.addButton(withTitle:"取消")
                let yes=alert.addButton(withTitle:themesOnly ? "还原主题":"卸载景匣")
                yes.hasDestructiveAction=true
                if alert.runModal() == .alertSecondButtonReturn {
                    execute(["uninstall","--yes"]+flags,admin:report.admin == true)
                }
            }catch{busy="";self.error=error.localizedDescription}
        }
    }
    func choose(){
        guard busy.isEmpty,assistant==nil,editor==nil,NSApp.mainWindow?.attachedSheet==nil else{return}
        let pane=NSOpenPanel()
        pane.title="选择景匣主题包"
        pane.allowedContentTypes=[UTType(filenameExtension:"scenepack") ?? .data]
        pane.canChooseDirectories=false;pane.allowsMultipleSelection=true
        if pane.runModal() == .OK{receive(pane.urls)}
    }
    func receive(_ urls:[URL]){
        guard available,!urls.isEmpty else{return}
        if urls.count==1{load(urls[0]);return}
        guard urls.allSatisfy({$0.isFileURL && $0.pathExtension.lowercased()=="scenepack"}) else{
            error="请选择本机的 .scenepack 文件。";return
        }
        guard confirm("把 \(urls.count) 个主题加入主题库？","逐个检查并保存副本。不会切换主题或修改系统设置。","检查并收藏") else{return}
        busy="正在检查主题";resetNote()
        Task{
            var good=0,issues=[String]()
            for (index,url) in urls.enumerated(){
                busy="正在收藏  \(index+1) / \(urls.count)"
                do{
                    _=try await Task.detached{try run(["library","add",url.path])}.value
                    good+=1
                }catch{issues.append(url.lastPathComponent+" · "+error.localizedDescription)}
            }
            if good>0{clearCache();discardDraft();current=nil;plan=nil;selected=[]}
            note="已核对并收藏 \(good) 个主题。未更改系统设置。"
            if !issues.isEmpty{error=note+"\n有 \(issues.count) 个文件未导入。\n"+issues.prefix(5).joined(separator:"\n")}
            busy="";refresh()
        }
    }
    func load(_ u:URL,keep:Bool=false,initial:String?=nil,card:ThemeCard?=nil,showStyle:Bool=false){
        guard busy.isEmpty,assistant==nil,editor==nil,NSApp.mainWindow?.attachedSheet==nil else{return}
        guard u.pathExtension.lowercased()=="scenepack",u.isFileURL else{error="请选择本地 .scenepack 文件。";return}
        busy="正在核对素材和本机状态";error=""
        if !keep {resetNote()}
        Task{
            do{
                let tmp=try fresh()
                let p=try await Task.detached{
                    do{return try JSONDecoder().decode(Plan.self,from:run(["plan",u.path,"--thumbs",tmp.path]+LockGallery.flags))}
                    catch {try? fs.removeItem(at:tmp);throw error}
                }.value
                if let card,p.digest != card.key{
                    try? fs.removeItem(at:tmp)
                    throw Failure("主题库里的副本已改变，未应用。请重新打开原主题。")
                }
                let keepSelection=keep && plan?.digest==p.digest
                if current != u {discardDraft()}
                clearCache();cache=tmp;current=u;plan=p
                if !keepSelection{
                    let last=card ?? stored
                    let saved = last?.selected.isEmpty == false
                    mode = .selected;choices=nil
                    let offerPack = !saved && initial==nil && !showStyle && p.worldID != nil && p.presetIssue==nil && p.permits(["desktop"]) && p.rows.contains{$0.key=="desktop" && ["ready","same"].contains($0.status)}
                    let proposed=offerPack ? PackChoices.availableTargets(p,defaults:.standard,preferred:Self.defaultTargets):Self.defaultTargets
                    let targets=p.rows.contains(where:{$0.key=="apps"}) ? (saved ? Set(last?.targets ?? []):proposed):[]
                    appChoices=targets.intersection(p.style?.targets.filter{$0.installed}.map{$0.key} ?? [])
                    let look=saved ? last?.look:UserDefaults.standard.string(forKey:"SceneAppLookV1")
                    appLook=look ?? (NSApp.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .aqua ? "light":"dark")
                }
                if !keep || item == nil {active=initial ?? p.rows.first?.id ?? "desktop"}
                if item==nil{active=p.rows.first?.id ?? "desktop"}
                frame=item?.phaseIndex ?? 0
                if keepSelection{selected.formIntersection(ready)}
                else if let initial{selected=ready.intersection([initial]);replace=false}
                else if showStyle{selected=ready.intersection(["apps"]);replace=false}
                else if let last=card ?? stored,!last.selected.isEmpty{
                    selected=ready.intersection(last.selected)
                    if last.selected.contains("desktop") && !selected.contains("desktop"){selected.remove("bars")}
                    replace=last.replace && selected.count==last.selected.count
                    if last.workspace==true && selected.count==last.selected.count && appChoices==Set(last.targets) {
                        mode = .workspace
                    }
                    if last.native != LockGallery.supported && selected.contains("lock"){
                        selected.remove("lock");replace=false
                    }
                    if last.asPack==true && selected.count==last.selected.count {choosePack(p,remembered:last)}
                    if selected.count != last.selected.count {note="有组件暂时不可用，已只勾选可用项。"}
                }else{
                    selected=ready.subtracting(["lock","chrome","entry","items"])
                    if p.rows.contains(where:{$0.key=="desktop"}) && !selected.contains("desktop"){selected.remove("bars")}
                    replace=false
                    if p.presetIssue==nil && mayChoosePack {choosePack(p)}
                    else if p.preset?.recommended==true {selectMode(.workspace)}
                    if let detail=p.presetIssue{note="无法核对已接入的配色。"+detail}
                }
                if showStyle{stylePage = .apps}
            }catch{self.error=error.localizedDescription}
            busy="";refresh()
        }
    }
    func clearCache(){fileScope=nil;selected.remove("items");if let u=cache{try? fs.removeItem(at:u);cache=nil}}
    func refresh(){
        refreshID+=1
        let request=refreshID
        Task{
            do{
                let data=try await Task.detached{
                    let recent=try JSONDecoder().decode(ResultInfo.self,from:run(["history"])).items ?? []
                    let shelf=try JSONDecoder().decode(ThemeShelf.self,from:run(["library","list"]))
                    return (recent,shelf)
                }.value
                guard request==refreshID else{return}
                history=data.0;themes=data.1.themes;skipped=data.1.skipped
            }
            catch{if request==refreshID{self.error=error.localizedDescription}}
        }
    }
    func confirm(_ title:String,_ info:String,_ button:String)->Bool{
        let box=NSAlert();box.messageText=title;box.informativeText=info
        box.addButton(withTitle:button);box.addButton(withTitle:"取消")
        return box.runModal() == .alertFirstButtonReturn
    }
    var accessNote:String{
        guard let plan,!selected.isEmpty else{return "预览和收藏无需管理员密码。"}
        if linking{
            let count=selected.contains("apps") ? appChoices.count:0
            return count>0 ? "联动 \(count) 项配色 · 不改锁屏、登录和个人视频":"不改锁屏、登录和个人视频"
        }
        let entry=plan.rows.first{$0.key=="entry" && selected.contains($0.key)}
        var details=[String]()
        if selected.contains("bars") && !selected.contains("desktop"){details.append("更新当前桌面的上下栏")}
        if selected.contains("items"),let fileScope{details.append("访达 · "+String(fileScope.count)+" 项")}
        if selected.contains("apps") && appChoices.contains("codex"){details.append("Codex 需允许控制")}
        if selected.contains("chrome") || (selected.contains("apps") && appChoices.contains("google")){
            details.append("Chrome 内确认")
        }
        if entry?.needsDesktop==true && !selected.contains("desktop"){details.append("需启动桌面")}
        if entry?.needsLogin==true{details.append("登录自启动未开")}
        let admin=plan.rows.contains{$0.key=="lock" && selected.contains("lock") && $0.status=="ready" && $0.nativeLock != true && $0.userSaver != true}
        return ([admin ? "需管理员验证":"无需管理员密码"]+details).joined(separator:" · ")
    }
    func apply(){
        guard let p=plan,let file=current,!selected.isEmpty,selected.isSubset(of:ready) else{return}
        guard p.permits(selected) else{error="有必需的外观或布局未满足。请查看兼容情况。";return}
        let keys=p.rows.filter{selected.contains($0.key)}.map{$0.key}
        let native=keys.contains("lock") && p.rows.contains{$0.key=="lock" && $0.nativeLock == true}
        let elevated = !native && p.rows.contains{$0.key=="lock" && keys.contains("lock") && $0.status=="ready" && $0.userSaver != true}
        var text=accessNote+"\n\n本次启用"+p.rows.filter{keys.contains($0.key)}.map{$0.name}.joined(separator:"、")+"。"
        if linking {
            text+="\n\n保留锁屏、屏保、登录项、个人视频和文件图标。"
            if !missing.isEmpty{text+="会收起旧主题的"+missing+"效果。"}
        }
        else if replacing && !missing.isEmpty{text+="\n\n同时停用旧主题的"+missing+"效果，保留文件。"}
        else if !replacing{text+="\n\n没选的项目保持原样。"}
        if keys.contains("bars") && !keys.contains("desktop"){
            text+="\n\n图案会保存到当前景匣桌面。如果桌面已停止，下次启动时可见。"
        }
        if stored==nil {text+="主题库会在本机保存副本（"+weight(total)+"）。"}
        if keys.contains("desktop") && p.rows.contains(where:{$0.key=="desktop" && $0.start==true}){
            text+="\n\n将启动景匣桌面，运行时默认隐藏系统 Dock。可在景匣首页停止并恢复。"
        }
        if elevated{text+="\n\n会备份并替换共享航拍「红杉国家公园日出」，影响本机使用它的账户。请只在系统终端的 Password 提示处授权。"}
        if native{text+="\n\n将为当前账户设置动态系统墙纸，锁屏时播放。保留独立屏保、空闲计时和密码设置。可以撤销。"}
        else if keys.contains("lock") && !elevated && p.rows.contains(where:{$0.key=="lock" && $0.status=="ready"}){text+="\n\n只为当前账户安装屏保，保留现有选择。可在系统设置中切换。"}
        if keys.contains("items"){
            guard let scope=fileScope else{error="请先核对要更改的文件。";return}
            text+="\n\n"+scope.summary+"。只修改「"+scope.name+"」这一层。以后从主题库切换时不会自动重做文件。"
        }
        if keys.contains("entry"){
            text+="\n\n启用主题解锁片段，在验证后播放。随景匣桌面运行，不会开启系统登录项。"
        }
        if keys.contains("apps"){
            let names=appNames.joined(separator:"、")
            text+="\n\n应用配色 · "+names+"。只操作上述目标。"
            if appChoices.contains("focus") {text+="窗口描边随景匣桌面运行。"}
            if appChoices.contains(where:{["vscode","codium","cursor","antigravity","windsurf"].contains($0)}){text+="将向默认用户的 settings.json 添加配色，保留已有颜色。"}
            if replacing || linking {text+="会收起其他应用的景匣配色。"}
        }
        if keys.contains("chrome"){text+="\n\n将生成 Chrome 文件。导入后可用安装助手逐项加载。"}
        // A preview can be committed in one click when all managed effects
        // follow and there are no new app targets or removals to confirm.
        let sameScope=followsManaged
        if mode == .asPack {
            guard asPack,choices?.world==p.worldID,!elevated,
                  PackChoices.canApply(p,keys:selected,ready:ready,targets:appChoices) else{
                error="选择已变化，请重新预览后启用。";return
            }
        }
        guard asPack || sameScope || confirm("应用「"+p.name+"」？",text,"应用") else{return}
        var args=["apply",file.path,"--expect",p.digest,"--remember"]
        if asPack{args.append("--as-pack")}
        if native{args.append("--native-lock")}
        if keys.contains("bars"),let layer=p.rows.first(where:{$0.key=="bars"}){
            guard let target=keys.contains("desktop") ? layer.barTarget:layer.activeDesktop else{
                error="没有可核对的目标桌面，请重新打开主题。";return
            }
            args+=["--bar-target",target]
        }
        if keys.contains("items"),let scope=fileScope{args+=scope.flags}
        if replacing{args.append("--replace")}
        if linking{args.append("--workspace")}
        if sameScope{args.append("--follow-managed")}
        if keys.contains("apps"){args+=["--look",appLook,"--targets"]+appChoices.sorted()}
        execute(args+["--only"]+keys,admin:elevated,options:asPack ? choices:nil)
    }
    func undo(){
        guard let latest=history.first else{return}
        let admin=latest.admin
        var text=latest.keys.compactMap{$0=="lock" && !admin ? (latest.nativeLock==true ? "锁屏动画":"动态屏保"):kindNames[$0]}.joined(separator:"、")
        if admin{text+="\n恢复共享航拍时可能需要在系统终端授权。"}
        if latest.keys.contains("chrome"){text+="\n如果已加载 Chrome 组件，请先在浏览器移除。撤销会收回本地目录。"}
        guard confirm("撤销最近一次「"+latest.name+"」导入？",text,"撤销") else{return}
        execute(["undo",latest.id],admin:admin)
    }
    func execute(_ args:[String],admin:Bool,options:PackChoices?=nil){
        guard busy.isEmpty else{return}
        let removing=args.first=="uninstall"
        let stopping=args.first=="off"
        let pausing=stopping && args.contains("--workspace")
        let applying=args.first=="switch" || args.first=="apply"
        let shelving=args.first=="library"
        busy=admin ? "请在终端完成系统授权":(stopping ? (pausing ? "正在暂停外观":"正在恢复 Mac 原貌"):(removing ? "正在恢复导入前的状态":(shelving ? "正在更新主题库":"正在应用并核对")))
        resetNote()
        Task{
            do{
                if removing && CodexAppearance.hasBackup{
                    do{_=try await CodexAppearance.sync(nil)}
                    catch{links=true;throw Failure("为保留恢复资料，已暂停清理。"+error.localizedDescription)}
                }
                var raw:Data
                if admin{
                    let tmp=try fresh()
                    let response=tmp.appendingPathComponent("result.json")
                    let script=tmp.appendingPathComponent("景匣 · 锁屏授权.command")
                    let fields=["/usr/bin/python3","-I","-B",engine.path,"--result",response.path]+args
                    let content="#!/bin/bash\nexec "+fields.map(quoted).joined(separator:" ")+"\n"
                    try Data(content.utf8).write(to:script,options:.withoutOverwriting)
                    try fs.setAttributes([.posixPermissions:0o700],ofItemAtPath:script.path)
                    let cfg=NSWorkspace.OpenConfiguration()
                    _ = try await NSWorkspace.shared.open([script],withApplicationAt:URL(fileURLWithPath:"/System/Applications/Utilities/Terminal.app"),configuration:cfg)
                    for _ in 0..<720{
                        if fs.fileExists(atPath:response.path){break}
                        try await Task.sleep(nanoseconds:500_000_000)
                    }
                    guard fs.fileExists(atPath:response.path) else{throw Failure("暂未收到终端结果。请检查终端和导入记录，再决定是否重试。")}
                    raw=try Data(contentsOf:response)
                    try? fs.removeItem(at:tmp)
                }else{raw=try await Task.detached{try run(args)}.value}
                let status=try JSONDecoder().decode(ResultInfo.self,from:raw)
                if let e=status.error{throw Failure(e)}
                note=status.message ?? "已完成"
                if let options{
                    for warning in await finishPack(options,status){note+=" "+warning}
                }
                let confirmed=status.asPack==true && status.complete==true && status.worldID==options?.world ? options:nil
                let connectionProblem=await connect(status,action:args.first ?? "",applying:applying,stopping:stopping,options:confirmed)
                if let connectionProblem{note+=" "+connectionProblem}
                if let id=status.chromeKey,let name=status.name {lastChrome=ChromeExport(id:id,name:name)}
                if removing || args.first=="undo"{lastChrome=nil}
                if let targets=status.targets,targets.contains("common") || targets.contains("obsidian"){
                    exported=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Blockdesk Workshop/AppColors")
                }
                if removing {
                    busy=""
                    let done=NSAlert()
                    let whole = !args.contains("--themes-only")
                    let quit=status.complete==true && whole && status.removedApp
                    if quit && (status.preserved ?? []).isEmpty{
                        busy="景匣已移到废纸篓，主题包已保留"
                        try? await Task.sleep(nanoseconds:1_650_000_000)
                        busy="";NSApp.terminate(nil);return
                    }
                    let pending=status.complete != true || (whole && !quit)
                    done.messageText=pending ? "还有项目未还原":(quit ? "已卸载景匣，保留了以下项目":"已还原主题")
                    done.informativeText=pending ? status.removalIssues:
                        (quit ? (status.preserved ?? []).prefix(5).joined(separator:"\n"):note)
                    done.addButton(withTitle:quit ? "退出":"好")
                    if pending && status.admin != true{done.addButton(withTitle:"重试未完成的项目")}
                    if done.runModal() == .alertSecondButtonReturn{
                        execute(args,admin:admin);return
                    }
                    if quit{NSApp.terminate(nil);return}
                    refresh();return
                }
                if stopping || applying || shelving {
                    clearCache();discardDraft();current=nil;plan=nil;selected=[]
                    if stopping{
                        report=status
                        note=status.complete==true ? (pausing ? "已暂停外观，保留锁屏和登录设置。":"已恢复 Mac 原貌，主题和编辑都保留。"):"有设置需要检查，详情中可查看原因。"
                        if let connectionProblem{note="部分应用需要检查。"+connectionProblem;report=nil}
                        if status.chrome==true {note+=" Chrome 请单独确认。"}
                    }else if status.complete==false{
                        self.error=note
                    }
                    busy="";revision+=1;refresh();return
                }
                busy="";refresh()
                if let u=current{load(u,keep:true)}
            }catch{busy="";self.error=error.localizedDescription;revision+=1;refresh()}
        }
    }
}
func weight(_ bytes:Int)->String{ByteCountFormatter.string(fromByteCount:Int64(bytes),countStyle:.file)}
struct Preview:View{
    @ObservedObject var m:Model
    let plan:Plan
    var body:some View{
        VStack(alignment:.leading,spacing:17){
            HStack{Button{m.home()}label:{Label("返回首页",systemImage:"chevron.left").font(.system(size:14,weight:.semibold)).foregroundStyle(accent)}.buttonStyle(.plain)
                Spacer()
                Button{m.showStyles(.share)}label:{Label("另存主题",systemImage:"square.and.arrow.up")}.buttonStyle(.plain).foregroundStyle(accent)
                Menu{
                    Button("上下栏图案…"){m.barEditor=true}
                    Button("文件图标与标签…"){m.fileArtEditor=true}
                    Button(plan.rows.contains(where:{$0.key=="apps"}) ? "应用配色…":"添加应用配色…"){m.showStyles()}
                }label:{Label("调整主题",systemImage:"slider.horizontal.3")}
                .menuStyle(.borderlessButton).fixedSize()
                Text("v"+plan.version).font(.system(size:10,weight:.medium,design:.monospaced)).tracking(1).foregroundStyle(.secondary)}
            Spacer(minLength:4)
            VStack(alignment:.leading,spacing:6){
                Text(plan.name).font(.system(size:31,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.5)
                Text(([String(plan.rows.count)+" 个组件",weight(m.total)]+(plan.author.isEmpty ? []:[plan.author])+(plan.license=="local-only" ? ["仅供自用"]:[])).joined(separator:"   ·   ")).foregroundStyle(.secondary).lineLimit(1)
            }
            if let row=m.item{
                ZStack{
                    Color.black.opacity(0.45)
                    let index=(row.key=="finder" && row.pictures.count==1) ? 0:m.frame
                    let phased=row.phaseIndex != nil && row.pictures.indices.contains(index)
                    if let rules=row.rules{
                        FileSamples(rules:rules)
                    }else if row.key=="desktop",m.selected.contains("bars"),
                             let art=plan.rows.first(where:{$0.key=="bars"}),let options=art.bars{
                        BarSample(options:options,source:row.designFile,images:art.barImages ?? [:],night:phased ? index>=2:index==1,imagePath:phased ? row.pictures[index]:nil)
                    }else if let bars=row.bars{
                        BarSample(options:bars,source:plan.rows.first{$0.key=="desktop"}?.designFile,images:row.barImages ?? [:],night:m.frame==1)
                    }else if row.key=="apps",let style=plan.style{
                        PaletteCanvas(colors:style.colors,look:m.appLook,role:"general",name:plan.name,border:m.appChoices.contains("focus"))
                    }else if row.pictures.indices.contains(index),let im=NSImage(contentsOfFile:row.pictures[index]){
                        if row.key=="finder"{
                            FinderPreview(image:im,night:m.frame==1).id(m.frame)
                        }else{
                            Image(nsImage:im).resizable().aspectRatio(contentMode:.fit)
                        }
                    }else{Image(systemName:symbol[row.key] ?? "photo").font(.largeTitle).foregroundStyle(.secondary)}
                }.aspectRatio(16/9,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:15)).overlay(RoundedRectangle(cornerRadius:15).stroke(.white.opacity(0.1)))
                HStack{
                    Text(row.name).font(.system(size:16,weight:.semibold))
                    if row.key=="bars" && (row.barSlots?.contains(where:{$0.hasSuffix("-dark")})==true ||
                         (plan.rows.first{$0.key=="desktop"}?.pictures.count ?? 0)>1) ||
                         row.key=="desktop" && row.pictures.count<2 && m.selected.contains("bars") &&
                         plan.rows.first(where:{$0.key=="bars"})?.barSlots?.contains(where:{$0.hasSuffix("-dark")})==true{
                        ForEach(0...1,id:\.self){n in
                            Button(n==0 ? "白天":"夜晚"){m.frame=n}.buttonStyle(.borderless).foregroundStyle(m.frame==n ? accent:.secondary)
                        }
                    }
                    if row.pictures.count>1 || row.key=="finder" && !row.pictures.isEmpty{
                        ForEach(0..<(row.key=="finder" ? 2:row.pictures.count),id:\.self){n in
                            Button{m.frame=n}label:{
                                Text(row.key=="finder" ? (n==0 ? "浅色":"深色") : row.key=="desktop" ? (row.pictures.count==4 ? WorldPhase.allCases[n].title:(n==0 ? "白天":"夜晚")) : "\(n+1)")
                                    .font(.caption.bold()).frame(width:row.key=="chrome" ? 22:44,height:22)
                                    .background(m.frame==n ? accent.opacity(0.25):.white.opacity(0.08),in:Capsule())
                            }.buttonStyle(.plain)
                        }
                    }
                    Spacer();Text(weight(row.size)).foregroundStyle(.secondary).monospacedDigit()
                }
                Text(row.detail).font(.system(size:13)).lineSpacing(3).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true).frame(minHeight:55,alignment:.topLeading)
                if ["lock","entry"].contains(row.key),let file=m.current,row.image != nil{
                    Button{m.media=PreviewMovie(file,row.key,plan.digest)}label:{Label("播放这段视频",systemImage:"play.circle")}.buttonStyle(.link)
                }
                if row.key=="apps"{
                    HStack{
                        Button{m.showStyles()}label:{Label("配色与应用…",systemImage:"paintpalette.fill")}.buttonStyle(.link)
                        Text(m.appNames.joined(separator:"、")).lineLimit(1).foregroundStyle(.secondary)
                    }
                }
                if row.key=="items",row.status != "blocked"{
                    HStack{
                        Button{m.filesEditor=true}label:{Label(m.fileScope==nil ? "选文件夹，预览改动…":"重新核对文件…",systemImage:"folder.badge.gearshape")}.buttonStyle(.link)
                        Button{m.fileArtEditor=true}label:{Label("编辑图标与标签",systemImage:"pencil")}.buttonStyle(.link)
                        if let scope=m.fileScope{Text(scope.summary).foregroundStyle(accent).lineLimit(1)}
                    }
                }
                if row.key=="bars"{
                    Button{m.barEditor=true}label:{Label("调整上下栏图案",systemImage:"photo.on.rectangle.angled")}.buttonStyle(.link)
                }
                if let design=row.designFile, row.key=="desktop"{
                    HStack(spacing:13){
                        Button{m.showWorld(file:m.current,expected:plan.digest)}label:{Label("进入应用图鉴",systemImage:"square.grid.2x2.fill")}.buttonStyle(.link)
                        Button{m.editPreview(design)}label:{Label("编辑桌面",systemImage:"slider.horizontal.3")}.buttonStyle(.link)
                        if let roles=plan.roles{WorldSupport(roles:roles)}
                    }
                }
                if row.userSaver==true && row.folder != nil{
                    Button("打开墙纸设置，选择屏保"){
                        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.Wallpaper-Settings.extension")!)
                    }.buttonStyle(.link)
                }
            }
            Spacer(minLength:0)
        }.padding(.horizontal,26).padding(.top,42).padding(.bottom,16).frame(width:516).background(LinearGradient(colors:[Color(red:0.09,green:0.16,blue:0.19),ink],startPoint:.topLeading,endPoint:.bottomTrailing))
    }
}
struct Content:View{
    @ObservedObject var m:Model
    @ViewState private var over=false
    private var rowHeight:CGFloat{
        let n=m.plan?.rows.count ?? 0
        return n>=9 ? 29:(n>=8 ? 33:(n==7 ? 37:(n==6 ? 42:47)))
    }
    private func packFootnote(_ plan:Plan)->String{
        if let lock=plan.rows.first(where:{$0.key=="lock"}),!m.selected.contains("lock"){
            return lock.nativeLock==true ? "未更换锁屏，可在「自己选组件」中查看。":"锁屏需单独设置，请在「自己选组件」中查看。"
        }
        if plan.rows.contains(where:{$0.key=="items" || $0.key=="chrome"}){
            return "文件图标和独立 Chrome 组件请在「自己选组件」里设置。"
        }
        return "自动收藏这套主题，以后在首页点「切换」即可。"
    }
    private func choice(_ row:Item)->some View{
        let flag=m.ready.contains(row.key)
        return HStack(spacing:12){
            Button{m.active=row.key;m.frame=row.phaseIndex ?? 0;if row.key=="apps" && row.status != "blocked"{m.showStyles()}}label:{
                HStack(spacing:12){
                    Image(systemName:symbol[row.key] ?? "photo").font(.system(size:17)).foregroundStyle(m.active==row.key ? accent:.secondary).frame(width:24)
                    Text(row.name).font(.system(size:14,weight:.medium))
                    Spacer()
                    Text(row.key=="items" && row.status=="manual" ? (m.fileScope.map{String($0.count)+" 项"} ?? "选文件夹…") : row.key=="apps" && row.status != "blocked" ? (m.appChoices.isEmpty ? "选应用…":"已选 "+String(m.appChoices.count)+" 项"):row.label).font(.system(size:12)).foregroundStyle(row.status=="same" ? accent:.white.opacity(0.55))
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if row.key=="items" && row.status=="manual" && m.fileScope==nil{
                Button{m.active="items";m.filesEditor=true}label:{Image(systemName:"chevron.right").frame(width:16)}.buttonStyle(.plain).accessibilityLabel("选择并核对文件夹")
            }else if row.key=="apps" && m.appChoices.isEmpty && row.status != "blocked"{
                Button{m.showStyles()}label:{Image(systemName:"chevron.right").frame(width:16)}.buttonStyle(.plain).accessibilityLabel("选择应用")
            }else if flag{
                Toggle("",isOn:Binding(get:{m.selected.contains(row.key)},set:{on in
                    m.choose(row.key,on)
                    m.active=row.key;m.frame=row.phaseIndex ?? 0
                })).labelsHidden().toggleStyle(.checkbox).accessibilityLabel("导入"+row.name)
            }else{Image(systemName:row.status=="same" ? "checkmark.circle.fill":"info.circle").foregroundStyle(row.status=="same" ? accent:.secondary).frame(width:16)}
        }.padding(.horizontal,13).frame(height:rowHeight).background(RoundedRectangle(cornerRadius:10).fill(m.active==row.key ? accent.opacity(0.11):.white.opacity(0.035)))
        .overlay(RoundedRectangle(cornerRadius:10).stroke(m.active==row.key ? accent.opacity(0.35):.clear))
        .help(row.detail)
    }
    var body:some View{
        ZStack{
            panel
            if let plan=m.plan{
                HStack(spacing:0){
                    Preview(m:m,plan:plan)
                    VStack(alignment:.leading,spacing:9){
                        if m.asPack,let options=Binding($m.choices){
                            HStack{
                                Text("随包启用").font(.title2.bold())
                                Spacer()
                                Button("自己选组件"){m.mode = .selected}.buttonStyle(.plain).foregroundStyle(accent)
                            }.padding(.bottom,4)
                            ScrollView{PackPreview(m:m,plan:plan,options:options).frame(maxWidth:.infinity,alignment:.leading)}
                            VStack(alignment:.leading,spacing:4){
                                Text("只改上面列出的项目，缺少的影片保留原样。").foregroundStyle(accent)
                                Text(!m.note.isEmpty ? m.note:packFootnote(plan)).foregroundStyle(.secondary)
                            }.font(.system(size:12)).fixedSize(horizontal:false,vertical:true)
                        }else{
                        HStack{
                            Text("选择组件").font(.title2.bold())
                            Spacer()
                            if m.mayChoosePack {
                                Button("随包启用"){m.choosePack(plan)}
                                Divider().frame(height:13)
                            }
                            Button(m.selected==m.ready ? "清空":"全选可用"){m.selected=m.selected==m.ready ? []:m.ready}
                                .disabled(m.ready.isEmpty)
                            Divider().frame(height:13)
                            Button("换个包…"){m.choose()}
                        }.buttonStyle(.plain).foregroundStyle(accent).padding(.bottom,7)
                        if plan.rows.count>6 {
                            ScrollView{VStack(spacing:plan.rows.count>8 ? 4:6){ForEach(plan.rows){r in choice(r)}}.padding(.trailing,5)}
                        }else{ForEach(plan.rows){r in choice(r)}}
                        if m.selected.contains("desktop"){
                            Picker("应用方式",selection:Binding(get:{m.mode},set:{m.selectMode($0)})){
                                Text("只改所选").tag(ImportScope.selected)
                                if plan.preset != nil{Text("联动换装").tag(ImportScope.workspace)}
                                Text("含系统还原").tag(ImportScope.whole)
                            }.labelsHidden().pickerStyle(.segmented).padding(.top,5)
                        }
                        VStack(alignment:.leading,spacing:5){
                            Text(m.accessNote).foregroundStyle(accent).help(m.accessNote)
                            Text(m.linking ? m.linkSummary:m.replacing ? (m.missing.isEmpty ? "切换到新主题，保留旧主题的文件和编辑。":"会收起旧主题的"+m.missing+"效果。"):"没选的项目保持原样。")
                            if !m.note.isEmpty {
                                Text(m.note).foregroundStyle(.orange)
                            }else if m.selected.contains("lock") && LockGallery.supported{
                                Text("将同时更换这台 Mac 的系统墙纸。")
                            }else if m.selected.contains("chrome"){
                                Text("Chrome 只导出文件，需在浏览器启用。")
                            }else if m.stored==nil{
                                Text("应用时自动收藏。也可以先存到本机，稍后再用。")
                            }else{
                                Text("应用后会记住选择，下次可在首页直接启用。")
                            }
                        }.font(.system(size:12)).foregroundStyle(.secondary).lineLimit(2)
                            .fixedSize(horizontal:false,vertical:true).padding(.top,4)
                        Spacer(minLength:4)
                        }
                        Divider().padding(.bottom,4)
                        HStack(spacing:13){
                            Button{if let f=m.current{m.load(f,keep:true,card:m.stored)}}label:{Image(systemName:"arrow.clockwise").font(.system(size:14))}.buttonStyle(.plain).help("重新检查")
                            if m.stored==nil {
                                Button{m.saveOnly()}label:{Label("只收藏",systemImage:"bookmark")}.buttonStyle(.plain).help("存一份本地副本，不改动你的 Mac")
                            }else if let chrome=m.chrome {
                                Button("安装到 Chrome"){m.assistant=chrome}.buttonStyle(.plain).foregroundStyle(accent)
                            }else{
                                Label("已收藏",systemImage:"bookmark.fill").foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button{m.apply()}label:{
                                Text(m.selected.isEmpty ? "请选择组件":m.asPack ? "一键启用":m.linking ? "联动换装  ·  \(m.selected.count)":"应用所选  ·  \(m.selected.count)").font(.system(size:14,weight:.semibold)).frame(minWidth:133,minHeight:38)
                                .foregroundStyle(m.selected.isEmpty ? Color.secondary:ink).background(m.selected.isEmpty ? .white.opacity(0.07):accent,in:RoundedRectangle(cornerRadius:11))
                            }.buttonStyle(.plain).disabled(m.selected.isEmpty || !plan.permits(m.selected))
                        }
                    }.padding(.horizontal,26).padding(.top,43).padding(.bottom,24).frame(width:404)
                }
            }else{
                Landing(m:m)
            }

            if over{RoundedRectangle(cornerRadius:18).strokeBorder(accent,lineWidth:3).padding(8).allowsHitTesting(false)}
            if !m.busy.isEmpty{
                Color.black.opacity(0.55).contentShape(Rectangle()).onTapGesture{}
                HStack(spacing:14){ProgressView().controlSize(.small);Text(m.busy)}.padding(26).background(.ultraThickMaterial,in:RoundedRectangle(cornerRadius:18))
            }
        }.frame(width:920,height:600).environment(\.colorScheme,.dark).tint(accent)
        .sheet(item:$m.stylePage){page in
            if let plan=m.plan,let style=plan.style,let url=m.current{AppStudio(m:m,style:style,plan:plan,file:url,page:page)}
        }
        .sheet(isPresented:$m.links){AppLinks()}
        .sheet(isPresented:$m.fileArtEditor){
            if let plan=m.plan,let url=m.current{FileArtEditor(m:m,plan:plan,file:url)}
        }
        .sheet(isPresented:$m.filesEditor){
            if let plan=m.plan,let url=m.current,let rules=plan.rows.first(where:{$0.key=="items"})?.rules{
                FileScopeEditor(m:m,file:url,digest:plan.digest,rules:rules)
            }
        }
        .sheet(isPresented:$m.barEditor){
            if let plan=m.plan,let url=m.current{BarEditor(m:m,plan:plan,file:url)}
        }
        .sheet(item:$m.editor,onDismiss:{m.continueArtwork()}){art in DesktopInspector(art:art,editArtwork:{m.editArtwork(art)})}
        .sheet(item:$m.media){PackMoviePlayer(movie:$0)}
        .sheet(item:$m.assistant){ChromeAssistant(theme:$0)}
        .onDrop(of:[UTType.fileURL],isTargeted:$over){ providers in
            guard !providers.isEmpty,m.available else{return false}
            Task{@MainActor in
                var urls=[URL]()
                for provider in providers{
                    let url:URL?=await withCheckedContinuation{done in
                        _=provider.loadObject(ofClass:NSURL.self){obj,_ in done.resume(returning:obj as? URL)}
                    }
                    guard let url else{m.error="没能读取全部文件，请从访达重新选择。";return}
                    urls.append(url)
                }
                m.receive(urls)
            }
            return true
        }.alert("景匣",isPresented:Binding(get:{!m.error.isEmpty},set:{if !$0{m.error=""}})){Button("好"){m.error=""}} message:{Text(m.error)}
    }
}
@MainActor final class AppDelegate:NSObject,NSApplicationDelegate,NSWindowDelegate{
    let m=Model()
    var window:NSWindow!
    func applicationDidFinishLaunching(_ n:Notification){
        let main=NSMenu();let appMenu=NSMenu();let entry=NSMenuItem();entry.submenu=appMenu;main.addItem(entry)
        appMenu.addItem(withTitle:"打开主题包…",action:#selector(openFile),keyEquivalent:"o").target=self
        appMenu.addItem(withTitle:"应用图鉴",action:#selector(openWorld),keyEquivalent:"i").target=self
        appMenu.addItem(withTitle:"预览星港总站",action:#selector(openStation),keyEquivalent:"").target=self
        appMenu.addItem(withTitle:"预览潮汐电台",action:#selector(openSample),keyEquivalent:"").target=self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle:"恢复 Mac 原貌",action:#selector(deactivate),keyEquivalent:"").target=self
        appMenu.addItem(withTitle:"清理主题导入记录…",action:#selector(resetThemes),keyEquivalent:"").target=self
        appMenu.addItem(withTitle:"卸载景匣…",action:#selector(removeApp),keyEquivalent:"").target=self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle:"退出景匣",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        NSApp.mainMenu=main
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:920,height:600),styleMask:[.titled,.closable,.miniaturizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title="景匣";window.titleVisibility = .hidden;window.titlebarAppearsTransparent=true;window.isMovableByWindowBackground=true
        window.appearance=NSAppearance(named:.darkAqua);window.isReleasedWhenClosed=false;window.delegate=self
        let host=NSHostingView(rootView:Content(m:m))
        host.safeAreaRegions=[]
        host.sizingOptions=[]
        window.contentView=host
        window.setContentSize(NSSize(width:920,height:600))
        window.center();window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
        m.refresh()
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(showInventoryRequest(_:)),name:WorldWindow.request,object:nil)
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(showRemovalReview(_:)),name:WorldWindow.removalReview,object:nil)
        if CommandLine.arguments.dropFirst().elementsEqual(["--review-removal"]){
            DispatchQueue.main.async{self.reviewRemoval()}
        }else if CommandLine.arguments.contains("--worlds"){
            DispatchQueue.main.async{self.openWorld()}
        }
    }
    @objc private func showInventoryRequest(_ note:Notification){
        DispatchQueue.main.async{ [weak self] in
            guard let self, GateSession.current == .desktop,self.m.busy.isEmpty else{return}
            self.openWorld()
        }
    }
    @objc private func showRemovalReview(_ note:Notification){
        guard let id=note.object as? String,let pid=pid_t(id),pid>0 else{return}
        DispatchQueue.main.async{ [weak self] in
            let helper=Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/SceneDesktop.app").standardizedFileURL
            guard let app=NSRunningApplication(processIdentifier:pid),!app.isTerminated,
                  app.bundleIdentifier=="studio.blockdesk.workshop",app.bundleURL?.standardizedFileURL==helper else{return}
            self?.reviewRemoval()
        }
    }
    private func reviewRemoval(){
        guard GateSession.current == .desktop else{return}
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        guard m.available,m.worldWindow?.writing != true else{NSSound.beep();return}
        m.uninstall()
    }
    @objc func openWorld(){m.showWorld(file:m.plan?.rows.contains(where:{$0.key=="desktop"})==true ? m.current:nil,expected:m.plan?.digest)}
    @objc func openStation(){
        guard let pack=Bundle.main.url(forResource:"Starport",withExtension:"scenepack",subdirectory:"Worlds") else{
            m.error="内置主题缺失，请检查安装。";return
        }
        m.load(pack)
    }
    @objc func openSample(){m.sample()}
    @objc func deactivate(){m.off()}
    @objc func resetThemes(){m.uninstall(themesOnly:true)}
    @objc func removeApp(){m.uninstall()}
    @objc func openFile(){m.choose()}
    func application(_ application:NSApplication,open urls:[URL]){m.receive(urls);window?.makeKeyAndOrderFront(nil)}
    func windowShouldClose(_ sender:NSWindow)->Bool{
        if !m.busy.isEmpty || m.worldWindow?.writing==true { NSSound.beep();return false }
        return true
    }
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        m.worldWindow?.writing != true && m.busy.isEmpty && m.editor==nil && !m.links && !m.barEditor && !m.fileArtEditor && !m.filesEditor && m.stylePage==nil ? .terminateNow:.terminateCancel
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
    func applicationWillTerminate(_ n:Notification){m.clearCache();m.discardDraft()}
}
MainActor.assumeIsolated {
let app=NSApplication.shared
if CommandLine.arguments.count==3,CommandLine.arguments[1]=="--sync-codex"{
    app.setActivationPolicy(.prohibited)
    Task { @MainActor in
        let reply=await LocalConnection.afterCommit(CommandLine.arguments[2])
        if let data=try? JSONSerialization.data(withJSONObject:reply){FileHandle.standardOutput.write(data)}
        exit(0)
    }
    app.run()
    exit(1)
}
let delegate=AppDelegate()
app.setActivationPolicy(.regular)
app.delegate=delegate
app.run()
}
