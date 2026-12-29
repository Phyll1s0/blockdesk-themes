import Foundation
import SwiftUI
import AppKit

typealias ViewState<Value>=SwiftUI.State<Value>
let ink=Color.black,accent=Color.green
struct Failure:LocalizedError {
    let message:String
    init(_ reason:String){message=reason}
    var errorDescription:String?{message}
}
func run(_ args:[String])throws->Data{
    precondition(args.first=="create")
    let task=Process()
    task.executableURL=URL(fileURLWithPath:"/usr/bin/python3")
    task.arguments=["-I","-B","pack/pack.py"]+args
    task.standardOutput=FileHandle.nullDevice
    try task.run();task.waitUntilExit()
    precondition(task.terminationStatus==0)
    return Data()
}

@main struct StudioTests {
    // Drive the real canvas callbacks offscreen, with the same view refreshes
    // a SwiftUI edit produces. No mouse events enter the user's session.
    @MainActor static func canvas(_ skin:Skin)throws{
        let art=try DesktopArt(skin:skin,source:"test")
        var original=SceneDesign(skin:skin)
        original.appearance.enabled=false
        original.zones=[SceneZone(.clock,CGRect(x:0.2,y:0.25,width:0.15,height:0.17)),
                        SceneZone(.light,CGRect(x:0.6,y:0.4,width:0.12,height:0.2))]
        var draft=SceneDraft(original),selected=1,feedback:LakeItem?
        let view=SceneCanvasView(frame:CGRect(x:0,y:0,width:536,height:302))
        func draw(_ editing:Bool=true,_ crop:Bool=false){
            view.install(StudioCanvas(art:art,design:draft.value,dark:true,editing:editing,chrome:false,crop:crop,
                selected:selected,select:{selected=$0},begin:{draft.begin()},
                move:{i,z in var next=draft.value;next.zones[i]=z;draft.replace(next)},
                finish:{draft.finish()},preview:{feedback=$0}))
        }
        defer{view.detach()}
        draw()
        let r=view.region(original.zones[0])
        view.beginPointer(at:.init(x:r.midX,y:r.midY))
        precondition(selected==0)
        for i in 1...12{
            view.dragPointer(to:.init(x:r.midX+CGFloat(i),y:r.midY-6))
            draw()
        }
        view.endPointer()
        let moved=view.region(draft.value.zones[0])
        precondition(abs(moved.midX-r.midX-12)<0.0001 && abs(moved.midY-r.midY+6)<0.0001)
        precondition(draft.previous.count==1)
        view.beginPointer(at:.init(x:moved.maxX,y:moved.minY))
        view.dragPointer(to:.init(x:moved.maxX+9,y:moved.minY-4))
        draw();view.endPointer()
        let resized=view.region(draft.value.zones[0])
        precondition(abs(resized.width-r.width-9)<0.0001 && abs(resized.height-r.height-4)<0.0001)
        precondition(draft.previous.count==2)
        let saved=draft.value
        draw(false,true)
        let fitted=view.region(saved.zones[1])
        view.beginPointer(at:.init(x:fitted.midX,y:fitted.midY))
        view.dragPointer(to:.zero);view.endPointer()
        precondition(feedback == .light && saved==draft.value && draft.previous.count==2)
        draft.undo();draft.undo();precondition(draft.value==original)
        draft.redo();draft.redo();precondition(draft.value==saved)
        let copy=try Skin.parse(SceneExport.portable(saved,art:art))
        precondition(SceneDesign(skin:copy)==saved)
        print("PASS · canvas selection, dragging, resize, undo, redo, cropped click test and export")
    }
    static func geometry(_ base:Skin)throws{
        var draft=SceneDesign(skin:base)
        precondition(draft.issue(night:base.nightImage != nil)==nil,"invalid \(base.name): \(draft.conflicts)")
        for z in draft.zones{
            for handle in SceneZone.Handle.allCases{
                for offset in [-1.5,-0.2,0,0.3,1.4]{
                    let altered=z.dragged(handle,by:CGSize(width:offset,height:-offset))
                    precondition(altered.valid,"out of range \(altered)")
                }
            }
        }
        if base.nightImage != nil{
            var noLight=draft
            noLight.zones.removeAll{$0.action == .light}
            precondition(noLight.issue(night:true) != nil)
        }
        var overlap=draft
        overlap.zones.append(draft.zones[0])
        precondition(overlap.conflicts.contains(0) && overlap.issue(night:false) != nil)
        while draft.zones.count<16,let zone=draft.vacant(item:.clock){
            draft.zones.append(zone)
            precondition(zone.valid && draft.conflicts.isEmpty)
        }
        precondition(draft.zones.count==16 && draft.vacant(item:.folder)==nil)
        let view=SceneViewport(image:CGSize(width:1920,height:1080),screen:CGSize(width:1440,height:900),orbit:false)
        precondition(view.plate==CGRect(x:0,y:0,width:1600,height:900))
        precondition(view.visible==CGRect(x:0,y:0,width:0.9,height:1))
        print("PASS · \(base.name) defaults, corners, limits, placement and conflicts")
    }
    static func visibility(){
        typealias K=LockIdentity
        let good=K.Candidate(role:"AXCheckBox",title:"Show user name and photo",enabled:true,value:1)
        let off=K.Candidate(role:"AXSwitch",title:"显示用户名和照片",enabled:true,value:0)
        let wrong=K.Candidate(role:"AXSwitch",title:"Show password hints",enabled:true,value:1)
        let disabled=K.Candidate(role:"AXSwitch",title:good.title,enabled:false,value:1)
        precondition(K.decision(.hide,window:"Lock Screen",sheet:false,items:[good]) == .press)
        precondition(K.decision(.inspect,window:"Lock Screen",sheet:false,items:[good]) == .verified(true))
        precondition(K.decision(.hide,window:"锁屏",sheet:false,items:[off]) == .verified(false))
        precondition(K.decision(.show,window:"锁屏",sheet:false,items:[off]) == .press)
        precondition(K.decision(.hide,window:"Lock Screen",sheet:true,items:[good]) == .stop)
        precondition(K.decision(.hide,window:"Unknown",sheet:false,items:[good]) == .stop)
        for items in [[],[good,good],[disabled],[wrong]]{
            precondition(K.decision(.hide,window:"Lock Screen",sheet:false,items:items) == .stop)
        }
        print("PASS · lock control exact match, unknown page, duplicate, disabled, already off and pending authentication")
    }
    static func reject(_ body:()throws->Void){
        do{try body();preconditionFailure("invalid edit accepted")}catch{}
    }
    // Never change the developer's real login items when running tests.
    static func login()throws{
        typealias L=DesktopLogin
        var state=L.notFound, writes=[Bool]()
        func set(_ enabled:Bool)throws->L{
            try L.update(enabled,status:{state},register:{
                writes.append(true);state = .enabled
            },unregister:{
                writes.append(false);state = .notRegistered
            })
        }
        for target in [false,true,true,false,false,true]{
            let result=try set(target)
            precondition(result.registered==target)
        }
        precondition(writes==[true,false,true])
        state = .requiresApproval
        let pending=try set(true)
        precondition(pending == .requiresApproval && writes.count==3)
        let cancelled=try set(false)
        precondition(cancelled == .notRegistered && writes==[true,false,true,false])
        let denied=L.Problem(message:"denied")
        reject{_=try L.update(true,status:{state},register:{throw denied},unregister:{})}
        reject{_=try L.update(true,status:{state},register:{},unregister:{})}
        reject{_=try L.update(false,status:{.enabled},register:{},unregister:{})}
        // A concurrent change is safe only if the final state was verified.
        let concurrent=try L.update(true,status:{state},register:{
            state = .enabled;throw denied
        },unregister:{})
        precondition(concurrent == .enabled)
        var commands=[[String]]()
        func run(_ args:[String])->Data{
            commands.append(args)
            if args.first=="--login-set"{return Data("enabled\n".utf8)}
            return Data((state.rawValue+"\n").utf8)
        }
        let read=try StudioBridge.login(run:run)
        precondition(read == .enabled && commands==[["--login-state"]])
        commands.removeAll()
        state = .requiresApproval
        let request=try StudioBridge.login(true,run:run)
        precondition(request == .requiresApproval && commands==[["--login-set","on"],["--login-state"]])
        commands.removeAll()
        state = .notRegistered
        let off=try StudioBridge.login(false,run:run)
        precondition(off == .notRegistered && commands==[["--login-set","off"],["--login-state"]])
        reject{_=try StudioBridge.login(true,run:run)}
        reject{_=try StudioBridge.login{_ in Data("unexpected".utf8)}}
        reject{_=try StudioBridge.login(false){_ in throw denied}}
        print("PASS · login switch, idempotence, approval, cancellation, errors and independent readback")
    }
    static func testSuite(_ one:Skin,_ two:Skin,_ folder:URL)throws{
        let suite="studio.test.editor."+UUID().uuidString
        let defaults=UserDefaults(suiteName:suite)!
        defer{UserDefaults.standard.removePersistentDomain(forName:suite);UserDefaults.standard.synchronize()}
        let store=SceneProfiles(defaults:defaults,lock:folder.appendingPathComponent("editor.lock"))
        let old=DesktopMotion.Tuning(look:.auto,style:.bubbles,density:1.35,speed:0.85)
        defaults.set(try JSONEncoder().encode(old),forKey:"DesktopMotionTuning")
        defaults.set(42,forKey:"DockSize")
        defaults.set(true,forKey:"DisableDesktopMotion")
        let untouched=try store.load(two)
        precondition(untouched.design==SceneDesign(skin:two))
        let firstView=try store.load(one,legacy:true)
        try store.migrate(one);try store.migrate(two)
        let initial=try store.load(one)
        precondition(initial.design==firstView.design && initial.design.appearance.tuning==old)
        precondition(!initial.design.appearance.enabled && initial.design.appearance.dockSize==42)
        precondition(defaults.object(forKey:"DesktopMotionTuning")==nil && defaults.object(forKey:"DockSize")==nil)
        let initial2=try store.load(two)
        precondition(initial2==untouched)
        var history=SceneDraft(initial.design)
        history.begin()
        for step in 1...20{
            var n=history.value
            n.appearance.tuning.speed=1+0.03*Double(step)
            history.replace(n)
        }
        history.finish()
        precondition(history.previous.count==1)
        history.undo();precondition(history.value==initial.design)
        history.redo();precondition(history.value.appearance.tuning.speed==1.6)
        var edit=initial.design
        edit.appearance.enabled=true;edit.appearance.dockSize=62;edit.appearance.tuning.look = .night
        edit.colors.accent=0x00D1FF
        edit.tape=true;edit.localLight=true
        edit.zones[0]=edit.zones[0].dragged(.move,by:.init(width:0.005,height:0))
        let updated=try store.update(one,expected:initial){$0=edit}
        precondition(updated.design==edit && updated.revision != initial.revision)
        let committed=try store.update(two,expected:initial2){$0.appearance.tuning.style = .stars}
        let a=try store.load(one),b=try store.load(two)
        precondition(a==updated && b==committed && b.design.appearance.tuning.style == .stars)
        let fresh=SceneProfiles(defaults:UserDefaults(suiteName:suite)!,lock:store.lock)
        let reopened=try fresh.load(one)
        precondition(reopened==updated)
        reject{_ = try store.update(one,expected:initial){$0.appearance.enabled=false}}
        reject{_ = try store.update(two,expected:updated){$0=edit}}
        reject{_ = try store.update(one){$0.appearance.dockSize=777}}
        reject{_ = try store.update(one){$0.colors.signal = -1}}
        reject{_ = try store.update(one){$0.zones.append(edit.zones[0])}}
        reject{_ = try store.update(one){$0.appearance.tuning.speed = .infinity}}
        let again=try store.load(one)
        precondition(again==updated)
        let render=edit.rendering(one)
        precondition(render.source==one.source && render.targets!.first!.area==edit.zones[0].box)
        precondition(render.accent==edit.colors.accent && render.localLight)
        var data=try JSONSerialization.jsonObject(with:one.source) as! [String:Any]
        data["material"]=one.tape ? "alloy":"tape"
        let sameName=try Skin.parse(JSONSerialization.data(withJSONObject:data))
        let distinct=try store.load(sameName)
        precondition(distinct.design==SceneDesign(skin:sameName) && distinct.id != updated.id)
        let art=try DesktopArt(skin:one,source:"test")
        let portable=try SceneExport.portable(edit,art:art)
        let clone=try Skin.parse(portable)
        precondition(SceneDesign(skin:clone)==edit,"\(SceneDesign(skin:clone)) vs \(edit)")
        let file=folder.appendingPathComponent("export.scenepack")
        try SceneExport.create(edit,art:art,url:file)
        reject{try SceneExport.create(untouched.design,art:art,url:file)}
        var bad=try JSONSerialization.jsonObject(with:portable) as! [String:Any]
        var appearance=bad["appearance"] as! [String:Any]
        appearance["localLight"]=false;bad["appearance"]=appearance
        reject{_=try Skin.parse(JSONSerialization.data(withJSONObject:bad))}
        defaults.set(Data("broken".utf8),forKey:SceneProfiles.prefix+updated.id)
        reject{_=try store.update(one){$0=edit}}
        precondition(defaults.data(forKey:SceneProfiles.prefix+updated.id)==Data("broken".utf8))
        print("PASS · migration exactly once, separate themes including same name, restart, coalesced undo, stale edits, bad data and original bytes")
    }
    @MainActor static func main()throws{
        NSApplication.shared.setActivationPolicy(.prohibited)
        let folder=URL(fileURLWithPath:CommandLine.arguments[1])
        let images=try CommandLine.arguments.dropFirst(2).map{try Skin.read(URL(fileURLWithPath:$0))}
        for skin in [Skin.lake,Skin.orbit]+images{try geometry(skin)}
        try canvas(images.last!)
        visibility()
        try login()
        try testGallery()
        try testGate()
        try testSuite(images[0],images[1],folder)
        if images.count>2{
            let home=folder.appendingPathComponent("extra")
            try FileManager.default.createDirectory(at:home,withIntermediateDirectories:false)
            try testSuite(images[2],images[0],home)
        }
    }
}
