import AppKit

// The four views share one checked local catalog. Hotspots contain only an
// action from the desktop editor, never a command, URL or application path.
enum WorldSurface:String {
    case inventory,scene,atlas,wheel,scenery,layout
    var isOverlay:Bool {self == .wheel || self == .atlas || self == .scenery}
}

struct WorldJourney {
    struct Landmark {
        let item:LakeItem
        let target:NSRect
        let app:LakeApp?
        var label:String {
            switch item {
            case .applications:return "应用图鉴"
            case .desktop:return "回到桌面"
            case .light:return "切换时段"
            case .downloads:return "下载文件夹"
            default:return app?.title ?? item.name
            }
        }
        var icon:String {
            switch item {
            case .applications:return "square.grid.2x2.fill"
            case .desktop:return "display"
            case .downloads:return "arrow.down.circle.fill"
            case .light:return "sun.max.fill"
            case .compass:return "safari"
            case .mail:return "envelope.fill"
            case .folder,.chest:return "folder.fill"
            case .camera:return "camera.fill"
            case .terminal:return "terminal.fill"
            case .clock:return "clock"
            case .book:return "book.closed.fill"
            case .gear:return "gearshape.fill"
            case .radio:return "music.note"
            case .arcade:return "gamecontroller.fill"
            case .phone,.assistant:return "bubble.left.and.bubble.right.fill"
            }
        }
    }
    private(set) var landmarks:[Landmark]=[]
    private(set) var imageFrame:NSRect = .zero
    static let chart=NSRect(x:48,y:139,width:810,height:517)
    static func wheelFrame(_ i:Int)->NSRect{
        let a=CGFloat(i)*(.pi/4)
        return .init(x:640+sin(a)*219-51,y:392-cos(a)*219-51,width:102,height:102)
    }
    static func fit(_ image:NSSize,in rect:NSRect,cover:Bool)->NSRect{
        guard image.width>0,image.height>0 else{return rect}
        let x=rect.width/image.width,y=rect.height/image.height
        let k=cover ? max(x,y):min(x,y)
        return NSRect(x:rect.midX-image.width*k/2,y:rect.midY-image.height*k/2,
                      width:image.width*k,height:image.height*k)
    }
    // The controls fit the usable area. The sky continues behind the
    // native menu bar and any visible Dock, even on an offset display.
    static func desktopViewport(board:NSRect,scale:CGFloat,window:NSRect,screen:NSRect)->NSRect{
        NSRect(x:board.minX+(screen.minX-window.minX)/scale,
               y:board.minY+(window.maxY-screen.maxY)/scale,
               width:screen.width/scale,height:screen.height/scale)
    }
    static func marker(_ preferred:NSRect,inside target:NSRect,avoiding reserved:[NSRect],bounds:NSRect?=nil)->NSRect?{
        func clear(_ box:NSRect)->Bool{!reserved.contains(where:{$0.intersects(box)})}
        if clear(preferred){return preferred}
        var best:NSRect?
        var distance=CGFloat.infinity
        for obstruction in reserved {
            let options=[
                (obstruction.minX-preferred.maxX-4,CGFloat(0)),
                (obstruction.maxX-preferred.minX+4,CGFloat(0)),
                (CGFloat(0),obstruction.minY-preferred.maxY-4),
                (CGFloat(0),obstruction.maxY-preferred.minY+4)
            ]
            for (dx,dy) in options where abs(dx)+abs(dy)<distance{
                let r=preferred.offsetBy(dx:dx,dy:dy)
                if target.contains(NSPoint(x:r.midX,y:r.midY)),bounds?.contains(r) != false,clear(r) {
                    best=r
                    distance=abs(dx)+abs(dy)
                }
            }
        }
        // Tiny overlapping objects remain reachable from the atlas list.
        return best
    }
    mutating func prepare(_ view:WorldCanvas){
        let map=view.surface == .atlas
        imageFrame=map ? Self.fit(view.theme.picture(view.phase).size,in:Self.chart,cover:false):view.sceneImageFrame
        let f=imageFrame
        let apps=view.inventory.apps
        landmarks=SceneZone.defaultZones(view.theme.skin).map { zone in
            let destination:String?
            switch zone.action {
            case .folder,.chest:destination="com.apple.finder"
            case .light,.desktop,.applications,.downloads:destination=nil
            default: destination=zone.action.bundleID?.lowercased()
            }
            let app=destination.flatMap{ key in apps.first{$0.id.lowercased()==key} }
            let r=zone.box
            return Landmark(item:zone.action,target:NSRect(x:f.minX+r.minX*f.width,y:f.minY+r.minY*f.height,
                          width:r.width*f.width,height:r.height*f.height),app:app)
        }
    }
}

extension WorldCanvas {
    var sceneImageFrame:NSRect {
        if scale>0,let window,let screen=window.screen,window.frame==screen.visibleFrame {
            let desktop=WorldJourney.desktopViewport(board:visibleBoard,scale:scale,
                                                     window:window.frame,screen:screen.frame)
            let rect=theme.skin.desktopPlate(theme.skin.desktopSource(theme.scene.size),in:desktop)
            if rect.height+0.01>=desktop.height{return rect}
        }
        return WorldJourney.fit(theme.picture(phase).size,in:visibleBoard,cover:true)
    }
    var pickedSite:Int?{
        switch highlighted {
        case .landmark(let n),.route(let n):return n
        default:return markerIndex
        }
    }
    func sceneControls(_ set:(WorldHit,NSRect,String)->Void) {
        let area=visibleBoard
        let left=area.minX+34,right=area.maxX-34,top=area.minY+26,bottom=area.maxY-31
        switch surface {
        case .scenery:
            set(.scene,NSRect(x:right-60,y:bottom-46,width:60,height:46),"显示界面  H")
        case .wheel:
            set(.scene,NSRect(x:566,y:311,width:148,height:148),"回到场景  Tab")
            for i in 0..<WorldInventory.slots {
                let a=inventory.favorites
                set(.quick(i),WorldJourney.wheelFrame(i),a.indices.contains(i) ? "打开"+a[i].title+"  \(i+1)":"在图鉴中添加应用")
            }
        case .scene,.atlas:
            let atlas=surface == .atlas
            // The pack's coordinates belong to its source image. Recompute
            // aspect-fill clipping after changing phase, display or window.
            journey.prepare(self)
            var reserved=[NSRect]()
            func fixed(_ h:WorldHit,_ r:NSRect,_ t:String){reserved.append(r);set(h,r,t)}
            if atlas {
                fixed(.scene,.init(x:1180,y:39,width:54,height:54),"回到场景  M")
                fixed(.themes,.init(x:200,y:41,width:400,height:48),"切换主题")
                let phases:[WorldPhase?] = [nil]+theme.phases
                for (i,p) in phases.enumerated(){
                    fixed(.phase(p),.init(x:1140-CGFloat(phases.count-i)*58,y:40,width:52,height:48),p?.title ?? "跟随桌面时段")
                }
                fixed(.book,.init(x:898,y:695,width:322,height:52),"应用图鉴  B")
                let h=min(68,481/CGFloat(max(1,journey.landmarks.count)))
                for (i,point) in journey.landmarks.enumerated(){
                    fixed(.route(i),.init(x:901,y:180+CGFloat(i)*h,width:316,height:h-2),point.label)
                }
            }else{
                fixed(.atlas,.init(x:left,y:top,width:150,height:150),"场景地图  M")
                fixed(.themes,.init(x:left+164,y:top+4,width:259,height:57),"切换主题，当前是"+theme.name)
                fixed(.scenery,.init(x:right-260,y:top,width:54,height:54),"隐藏界面  H")
                fixed(.search,.init(x:right-192,y:top,width:54,height:54),"搜索应用  ⌘F")
                fixed(.book,.init(x:right-124,y:top,width:54,height:54),"应用图鉴  B")
                fixed(.close,.init(x:right-54,y:top,width:54,height:54),"回到桌面  Esc")
                for (i,app) in inventory.favorites.prefix(4).enumerated() where !partyInPanel{
                    fixed(.quick(i),.init(x:right-210,y:area.midY-184+CGFloat(i)*78,width:210,height:70),
                          "打开"+app.title+"  \(i+1) · 右键从快捷栏移出")
                }
                fixed(.wheel,.init(x:right-117,y:bottom-117,width:117,height:117),"快捷轮盘  Tab")
                if canApply && !applied && theme.file != nil && theme.supported {
                    fixed(.apply,.init(x:541,y:bottom-53,width:198,height:48),"应用到桌面和 Dock")
                }else if canUndo {
                    fixed(.undo,.init(x:541,y:bottom-53,width:198,height:48),"撤销切换")
                }
                fixed(.previousWorld,.init(x:left,y:bottom-46,width:46,height:46),"上一个主题")
                fixed(.nextWorld,.init(x:left+53,y:bottom-46,width:46,height:46),"下一个主题")
            }
            for (i,point) in journey.landmarks.enumerated(){
                let visible=point.target.intersection(atlas ? WorldJourney.chart:area)
                guard !visible.isEmpty else{continue}
                let d:CGFloat=atlas ? 39:46
                let x=max(area.minX+d/2,min(area.maxX-d/2,visible.midX))
                let y=max(area.minY+d/2,min(area.maxY-d/2,visible.minY+min(visible.height*0.25,26)))
                let preferred=NSRect(x:x-d/2,y:y-d/2,width:d,height:d)
                // A tall lamp or a doorway may partly sit behind the minimap
                // or a favorite on a narrow display. Keep its marker on the
                // pictured object and move it just clear of the obstruction.
                if let slot=WorldJourney.marker(preferred,inside:visible,avoiding:reserved,bounds:area) {
                    fixed(.landmark(i),slot,point.label)
                }
            }
        case .inventory,.layout:break
        }
    }
    func hoveredScene(_ point:NSPoint)->WorldHit?{
        guard surface == .scene || surface == .atlas,scale>0,busy.isEmpty else{return nil}
        let p=NSPoint(x:(point.x-offset.x)/scale,y:(point.y-offset.y)/scale)
        guard let i=journey.landmarks.firstIndex(where:{$0.target.contains(p)}),
              liveControls[.landmark(i)] != nil else{return nil}
        return .landmark(i)
    }
    func activateLandmark(_ index:Int){
        guard (surface == .scene || surface == .atlas),journey.landmarks.indices.contains(index),busy.isEmpty else{return}
        let point=journey.landmarks[index]
        switch point.item {
        case .light:
            let phases=theme.phases
            let next=((phases.firstIndex(of:phase) ?? 0)+1)%phases.count
            setLight(phases[next])
            say("正在预览"+phase.title+"。在地图里点时钟即可跟随桌面时段。")
        case .applications:enter(.inventory)
        case .desktop:choose(.close)
        case .downloads:onChoose?(.landmark(index))
        default:
            if let app=point.app {onOpen?(app)}
            else{say("这台 Mac 没有找到"+point.label+"。")}
        }
    }
    func handleJourneyKey(_ event:NSEvent)->Bool{
        guard event.modifierFlags.intersection([.command,.control,.option]).isEmpty else{return false}
        let key=event.charactersIgnoringModifiers?.lowercased() ?? ""
        if key=="h" { if !event.isARepeat{enter(surface == .scenery ? .scene:.scenery)};return true }
        if surface == .scenery{return true}
        if key=="m" { if !event.isARepeat{enter(surface == .atlas ? .scene:.atlas)};return true }
        if key=="b" {enter(.inventory);return true}
        if event.keyCode==48 {
            if !event.isARepeat {enter(surface == .wheel ? .scene:.wheel)}
            return true
        }
        if let i=Int(key),i>0,i<=WorldInventory.slots {
            if !event.isARepeat,inventory.favorites.indices.contains(i-1) {choose(.quick(i-1))}
            else if !event.isARepeat {say("这个快捷位还没有应用。按 B 打开图鉴。")}
            return true
        }
        if event.keyCode==36 || event.keyCode==76 || key=="f" {
            if event.isARepeat{return true}
            if surface == .wheel {choose(.quick(wheelIndex ?? 0))}
            else if let i=pickedSite {activateLandmark(i)}
            else{enter(.atlas)}
            return true
        }
        guard [123,124,125,126].contains(event.keyCode) else{return false}
        let step=(event.keyCode==123 || event.keyCode==126) ? -1:1
        if surface == .wheel {
            wheelIndex=((wheelIndex ?? 0)+step+WorldInventory.slots)%WorldInventory.slots
        }else{
            let available=journey.landmarks.indices.filter{surface == .atlas || liveControls[.landmark($0)] != nil}
            if let current=pickedSite,let i=available.firstIndex(of:current){
                markerIndex=available[(i+step+available.count)%available.count]
            }else{markerIndex=step == 1 ? available.first:available.last}
        }
        highlighted=nil;needsDisplay=true
        return true
    }
}
