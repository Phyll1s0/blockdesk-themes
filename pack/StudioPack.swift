import AppKit
import SwiftUI

// A portable file supplies artwork, never a list of installed apps, startup
// settings, screen overlays or automation consent. These values live here.
struct PackChoices {
    static let allowed:Set<String>=["desktop","bars","finder","terminal","apps","lock","entry"]
    static let preferred="PackAppChoicesV1"
    let world:String
    var scene:Bool
    var rail:Bool
    var autoStart=false
    var codex=false
    var newTab=false
    var setupArrival=false
    static func validID(_ id:String)->Bool {
        id.utf8.count==64 && id.utf8.allSatisfy{(48...57).contains($0) || (97...102).contains($0)}
    }
    static func selection(_ plan:Plan,ready:Set<String>)->Set<String>{
        guard let key=plan.worldID,validID(key),ready.contains("desktop"),plan.permits(["desktop"]) else{return []}
        var keys=ready.intersection(allowed)
        // Never fall back to a shared aerial override or an unselected saver.
        if !plan.rows.contains(where:{$0.key=="lock" && $0.nativeLock==true}){keys.remove("lock")}
        return keys
    }
    static func canApply(_ plan:Plan,keys:Set<String>,ready:Set<String>,targets:Set<String>)->Bool {
        guard keys.contains("desktop"),keys.isSubset(of:selection(plan,ready:ready)) else{return false}
        if !keys.contains("apps"){return true}
        let installed=Set(plan.style?.targets.filter(\.installed).map(\.key) ?? [])
        return !targets.isEmpty && targets.isSubset(of:installed)
    }
    static func availableTargets(_ plan:Plan,defaults:UserDefaults,preferred:Set<String>)->Set<String>{
        let installed=Set(plan.style?.targets.filter(\.installed).map(\.key) ?? [])
        if !preferred.isEmpty{return preferred.intersection(installed)}
        if let last=defaults.stringArray(forKey:Self.preferred){return installed.intersection(last)}
        if let known=plan.preset?.targets,!known.isEmpty{return installed.intersection(known)}
        return installed
    }
    @MainActor static func local(_ id:String,inventory:UserDefaults=WorldInventory.favorites,prefs:UserDefaults = .standard)->Self {
        let scene=inventory.object(forKey:"Inventory.DesktopHUD."+id) as? Bool ??
            inventory.object(forKey:"Inventory.OpenScene."+id) as? Bool ?? true
        let rail=inventory.object(forKey:"Inventory.SideRail."+id) as? Bool ?? scene
        var choice=Self(world:id,scene:scene,rail:rail)
        choice.setupArrival=prefs.object(forKey:InventoryArrival.key)==nil
        choice.codex=CodexAppearance.following
        return choice
    }

    func saveScene(_ inventory:UserDefaults){
        guard Self.validID(world) else{return}
        let hud="Inventory.DesktopHUD."+world
        let landing="Inventory.OpenScene."+world
        if inventory.object(forKey:landing)==nil{inventory.set(scene,forKey:landing)}
        inventory.set(scene,forKey:hud)
        inventory.set(rail,forKey:"Inventory.SideRail."+world)
        _=inventory.synchronize()
    }
}

extension Model {
    var asPack:Bool {mode == .asPack && choices != nil}
    var mayChoosePack:Bool {
        guard let p=plan else{return false}
        return !PackChoices.selection(p,ready:ready).isEmpty
    }
    func choosePack(_ plan:Plan,remembered:ThemeCard?=nil){
        guard let world=plan.worldID,PackChoices.validID(world) else{return}
        let keys=PackChoices.selection(plan,ready:ready)
        guard !keys.isEmpty else{return}
        if let remembered {
            guard keys.isSuperset(of:remembered.selected),appChoices==Set(remembered.targets) else{return}
            selected=Set(remembered.selected)
        }else{
            selected=keys
        }
        choices = .local(world)
        mode = .asPack
        active="desktop";frame=item?.phaseIndex ?? 0
    }

    /// Only called after the engine has committed the reviewed bytes.
    func finishPack(_ choices:PackChoices,_ status:ResultInfo)async->[String]{
        guard status.asPack==true,status.complete==true,status.worldID==choices.world else{
            return ["请检查本次导入记录。未改变本机启动选项。"]
        }
        var problems=[String]()
        let prefs=UserDefaults.standard
        choices.saveScene(WorldInventory.favorites)
        if let apps=status.targets{
            prefs.set(apps,forKey:PackChoices.preferred)
        }else if plan?.rows.contains(where:{$0.key=="apps" && ["same","ready"].contains($0.status)})==true{
            prefs.set([String](),forKey:PackChoices.preferred)
        }
        if choices.autoStart {
            do{
                let result=try await Task.detached{try StudioBridge.login(true)}.value
                if result == .requiresApproval {problems.append("请在系统设置的「登录项」允许景匣启动。")}
                if choices.scene && choices.setupArrival && prefs.object(forKey:InventoryArrival.key)==nil && !InventoryArrival.both.store(){
                    problems.append("请在「自动化与锁屏」中核对进入场景的时机。")
                }
            }catch{problems.append("登录项未启用。"+error.localizedDescription)}
        }
        return problems
    }
}

struct PackPreview:View {
    @ObservedObject var m:Model
    let plan:Plan
    @Binding var options:PackChoices
    @ViewState private var login:DesktopLogin?
    private var hasApps:Bool{m.selected.contains("apps")}
    private var hasGoogle:Bool{hasApps && m.appChoices.contains("google")}
    private var hasCodex:Bool{hasApps && m.appChoices.contains("codex")}
    private var primary:String{
        let titles=["desktop":"桌面","bars":"上下栏","finder":"访达背景","terminal":"终端"]
        return plan.rows.filter{m.selected.contains($0.key)}.compactMap{titles[$0.key]}.joined(separator:"、")
    }
    private func row(_ icon:String,_ title:String,_ note:String,action:@escaping ()->Void)->some View{
        Button(action:action){
            HStack(alignment:.top,spacing:10){
                Image(systemName:icon).frame(width:20,height:18).foregroundStyle(accent)
                VStack(alignment:.leading,spacing:4){
                    Text(title).font(.system(size:14,weight:.semibold))
                    Text(note).font(.system(size:12)).foregroundStyle(.secondary)
                        .fixedSize(horizontal:false,vertical:true).multilineTextAlignment(.leading)
                }
                Spacer(minLength:2)
                Image(systemName:"chevron.right").foregroundStyle(.secondary).font(.caption).padding(.top,3)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    var media:String{
        let keys=m.selected
        var list=[String]()
        if keys.contains("lock"){list.append("更换系统墙纸和锁屏")}
        if keys.contains("entry"){list.append("验证后播放包内视频")}
        return list.isEmpty ? "保留当前系统墙纸和个人视频":list.joined(separator:"，")
    }
    private var applicationInfo:String{
        if !hasApps{return "保留原配色。点这里选择应用"}
        let generated:Set<String>=["iterm","typora","obsidian","common","zed","ghostty"]
        let apps=plan.style?.targets.filter{m.appChoices.contains($0.key)} ?? []
        let direct=apps.filter{!generated.contains($0.key)}.map(\.name)
        let files=apps.filter{generated.contains($0.key)}.map(\.name)
        return [direct.isEmpty ? nil:direct.joined(separator:"、"),
                files.isEmpty ? nil:"仅添加配置或导出文件 · "+files.joined(separator:"、")].compactMap{$0}.joined(separator:"\n")
    }
    var body:some View{
        VStack(alignment:.leading,spacing:11){
            row("macwindow",primary,"运行时按本机设置隐藏系统 Dock，可随时恢复。"){
                m.active="desktop";m.frame=m.item?.phaseIndex ?? 0
            }
            Divider()
            if let clip=plan.rows.first(where:{m.selected.contains($0.key) && ["entry","lock"].contains($0.key)}) {
                row("play.rectangle","锁屏与进入动画",media){m.active=clip.key;m.frame=0}
                Divider()
            }
            if plan.rows.contains(where:{$0.key=="apps" && ["same","ready"].contains($0.status)}){
                row("paintpalette",hasApps ? "应用配色 · \(m.appChoices.count) 项":"选择应用配色",applicationInfo){m.showStyles()}
                Divider()
            }
            Text("在这台 Mac 上").font(.system(size:12,weight:.semibold)).foregroundStyle(.secondary)
            VStack(alignment:.leading,spacing:8){
                HStack(spacing:19){
                    Toggle("桌面显示场景",isOn:$options.scene)
                    Toggle("右侧常用栏",isOn:$options.rail)
                }
                if login == .enabled && !(options.setupArrival && options.scene) {
                    Label("登录时自动启动景匣 · 已开启",systemImage:"checkmark.circle")
                } else if login == .requiresApproval {
                    Label("登录启动待确认，请在系统设置的「登录项」里允许景匣启动",systemImage:"exclamationmark.circle")
                } else {
                    Toggle(options.setupArrival && options.scene ?
                           (login == .enabled ? "登录与解锁后进入场景":"登录时启动，登录与解锁后进入场景"):
                           "登录时自动启动景匣",isOn:$options.autoStart)
                }
                if hasCodex && !CodexAppearance.following {
                    Toggle("连接 Codex，备份并同步深浅配色",isOn:$options.codex)
                        .help("会打开 Codex 外观设置，通过剪贴板核对两套配色，完成后恢复剪贴板。首次可能需要系统授权。")
                }
                if hasGoogle && UserDefaults.standard.string(forKey:GoogleConnection.key)==nil {
                    Toggle("同步 Google 新标签页，首次需在 Chrome 确认",isOn:$options.newTab)
                }
            }.toggleStyle(.checkbox).font(.system(size:13))
        }.padding(14).background(.white.opacity(0.045),in:RoundedRectangle(cornerRadius:13))
        .task(id:options.world){
            login=await Task.detached{try? StudioBridge.login()}.value
        }
    }
}
