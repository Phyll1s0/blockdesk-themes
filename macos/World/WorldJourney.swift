import AppKit

// These views share one checked local catalog. Hotspots contain only an
// action from the desktop editor, never a command, URL or application path.
enum WorldSurface:String {
    case inventory,scene,atlas,wheel,scenery,layout,menu,picker,settings,scope
    var isOverlay:Bool {self == .wheel || self == .atlas || self == .scenery || self == .menu || self == .picker || self == .settings || self == .scope}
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
            case .sceneMenu:return "sidebar.left"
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
    static func panelFrame(frame:NSRect,usable:NSRect)->NSRect{
        NSRect(x:usable.minX,y:usable.minY,width:usable.width,height:frame.maxY-usable.minY)
    }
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
        imageFrame=map ? Self.fit(view.theme.picture(view.phase).size,in:view.mapArea,cover:false):view.sceneImageFrame
        let f=imageFrame
        let apps=view.inventory.apps
        landmarks=SceneZone.defaultZones(view.theme.skin).map { zone in
            let destination:String?
            switch zone.action {
            case .folder,.chest:destination="com.apple.finder"
            case .compass:destination=(view.exampleBrowserID ?? zone.action.bundleID)?.lowercased()
            case .light,.desktop,.applications,.downloads,.sceneMenu:destination=nil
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
    var hudScale:CGFloat{
        // Keep text legible in small preview windows and cap expansion on large displays.
        let factor=inventory.hudSize.factor
        let extent=max(scale,0.01)
        // Keep all three sizes distinct even on a wide external display.
        let base=min(1.5,extent)
        let shortfall=max(0,0.83-base)
        return min(1,(factor*base+shortfall*(1-factor)*2)/extent)
    }
    func hudPosition(_ key:WorldHit)->NSRect{
        position(key).applying(.init(scaleX:1/hudScale,y:1/hudScale))
    }
    func hintRect(for index:Int,textWidth:CGFloat)->NSRect{
        let marker=position(.landmark(index)),safe=visibleBoard.insetBy(dx:9,dy:9)
        let w=min(150,max(60,ceil(textWidth)+38))
        let x=max(safe.minX,min(safe.maxX-w,marker.midX-w/2))
        let above=NSRect(x:x,y:marker.minY-24,width:w,height:26)
        let below=NSRect(x:x,y:marker.maxY-2,width:w,height:26)
        let allowed={ (r:NSRect) in safe.contains(r) && !self.liveControls.contains{key,other in
            if case .landmark=key{return false}
            return r.intersects(other)
        }}
        if allowed(above){return above}
        if allowed(below){return below}
        let outer=marker.midX<safe.midX ? marker.minX-w-2:marker.maxX+2
        return NSRect(x:min(max(safe.minX,outer),safe.maxX-w),y:max(safe.minY,min(marker.midY-13,safe.maxY-26)),width:w,height:26)
    }
    var sceneImageFrame:NSRect {
        if desktopLayer,let superview,scale>0 {
            let area=visibleBoard
            let desktop=NSRect(x:area.minX-frame.minX/scale,y:area.minY-(superview.bounds.maxY-frame.maxY)/scale,
                               width:superview.bounds.width/scale,height:superview.bounds.height/scale)
            return theme.skin.desktopPlate(theme.skin.desktopSource(theme.scene.size),in:desktop)
        }
        if scale>0,let window,let screen=window.screen,
           window.frame==screen.visibleFrame || window.frame==WorldJourney.panelFrame(frame:screen.frame,usable:screen.visibleFrame) {
            let desktop=WorldJourney.desktopViewport(board:paintBoard,scale:scale,
                                                     window:window.frame,screen:screen.frame)
            let rect=theme.skin.desktopPlate(theme.skin.desktopSource(theme.scene.size),in:desktop)
            if rect.height+0.01>=desktop.height{return rect}
        }
        return WorldJourney.fit(theme.picture(phase).size,in:paintBoard,cover:true)
    }
    var pickedSite:Int?{
        switch highlighted {
        case .landmark(let n),.route(let n):return n
        default:return markerIndex
        }
    }
    // Tab leaves the compass and companions in place. Their hit targets stay
    // separate from the eight numbered slots around the pointer.
    private func edgeControls(_ fixed:(WorldHit,NSRect,String)->Void){
        let k=hudScale,area=visibleBoard
        let l=area.minX+34*k,r=area.maxX-34*k,t=area.minY+26*k
        fixed(.atlas,.init(x:l,y:t,width:150*k,height:150*k),"场景地图  M")
        fixed(.themes,.init(x:l+164*k,y:t+4*k,width:259*k,height:57*k),"切换主题，当前是"+theme.name)
        let dx:CGFloat=desktopLayer ? 68:0
        fixed(.scenery,.init(x:r-(328-dx)*k,y:t,width:54*k,height:54*k),"隐藏界面  H")
        fixed(.search,.init(x:r-(260-dx)*k,y:t,width:54*k,height:54*k),"搜索应用  ⌘F")
        fixed(.book,.init(x:r-(192-dx)*k,y:t,width:54*k,height:54*k),"应用图鉴  B")
        fixed(.menu,.init(x:r-(124-dx)*k,y:t,width:54*k,height:54*k),surface == .wheel ? "主菜单":"主菜单  Esc")
        if !desktopLayer {
            fixed(surface == .wheel ? .back:.close,.init(x:r-54*k,y:t,width:54*k,height:54*k),
                  surface == .wheel ? "回到场景  Esc":"回到桌面  ⌘W")
        }
        let compactParty=theme.illustrated(at:phase)
        let center=compactParty ? area.minY+area.height*0.382:area.midY
        for i in 0..<4 where !partyInPanel {
            guard let app=inventory.app(at:i) else{continue}
            fixed(surface == .wheel ? .companion(i):.quick(i),.init(x:r-210*k,y:center+(-152+CGFloat(i)*78)*k,width:210*k,height:70*k),
                  (editingWheel ? "替换":"打开")+app.title+"  \(i+1) · 右键"+(desktopLayer || surface == .wheel ? "编辑轮盘":"从快捷栏移出"))
        }
    }
    func sceneControls(_ set:(WorldHit,NSRect,String)->Void) {
        let area=visibleBoard
        let right=area.maxX-34,top=area.minY+26,bottom=area.maxY-31
        switch surface {
        case .scenery:
            set(.scene,NSRect(x:right-60,y:bottom-46,width:60,height:46),"显示界面  H")
        case .settings:settingsControls(set)
        case .scope:scopeControls(set)
        case .menu:menuControls(set)
        case .picker:pickerControls(set)
        case .wheel:
            if segments {
                if transit{journey.prepare(self)}
                ringControls(set)
                set(.back,.init(x:area.minX+34,y:area.minY+30,width:58,height:40),"返回  Esc")
                return
            }
            if theme.illustrated(at:phase) {
                journey.prepare(self)
                edgeControls(set)
                ringControls(set)
                return
            }
            set(.back,NSRect(x:right-46,y:top,width:46,height:46),"返回  Esc")
            set(.wheelCenter,NSRect(x:547,y:299,width:186,height:186),wheelTitle)
            set(.editWheel,.init(x:545,y:693,width:190,height:43),editingWheel ? "完成编辑":"编辑轮盘")
            for i in 0..<WorldInventory.slots {
                let a=inventory.app(at:i)
                let action=a.map{(editingWheel ? "替换":"打开")+$0.title} ?? "添加应用"
                set(.quick(i),WorldJourney.wheelFrame(i),"第 \(i+1) 格 · "+action)
            }
        case .scene,.atlas:
            let atlas=surface == .atlas
            // The pack's coordinates belong to its source image. Recompute
            // aspect-fill clipping after changing phase, display or window.
            journey.prepare(self)
            var reserved=[NSRect]()
            func fixed(_ h:WorldHit,_ r:NSRect,_ t:String){reserved.append(r);set(h,r,t)}
            if atlas && (transit || theme.illustrated(at:phase)){
                chartControls(fixed)
            }else if atlas {
                fixed(.scene,.init(x:1180,y:39,width:54,height:54),"回到场景  M")
                fixed(.themes,.init(x:200,y:41,width:400,height:48),"切换主题")
                let phases:[WorldPhase?] = [nil]+theme.phases
                for (i,p) in phases.enumerated(){
                    fixed(.phase(p),.init(x:1140-CGFloat(phases.count-i)*58,y:40,width:52,height:48),p?.title ?? "跟随桌面时段")
                }
                fixed(.book,.init(x:898,y:695,width:322,height:52),"应用图鉴")
                let h=min(68,481/CGFloat(max(1,journey.landmarks.count)))
                for (i,point) in journey.landmarks.enumerated(){
                    fixed(.route(i),.init(x:901,y:180+CGFloat(i)*h,width:316,height:h-2),point.label)
                }
            }else if hotbar{
                hotbarControls(fixed)
            }else if transit{
                transitControls(fixed)
            }else{
                let k=hudScale
                let reserve=desktopLayer ? desktopBottomInset/max(0.01,scale):0
                let l=area.minX+34*k,r=area.maxX-34*k,b=area.maxY-31*k-reserve
                edgeControls(fixed)
                fixed(.wheel,.init(x:r-117*k,y:b-117*k,width:117*k,height:117*k),"快捷轮盘  Tab")
                if canApply && !applied && theme.file != nil && theme.supported {
                    fixed(.apply,.init(x:541,y:bottom-53,width:198,height:48),switchTitle)
                }else if canUndo {
                    fixed(.undo,.init(x:541,y:bottom-53,width:198,height:48),"撤销切换")
                }
                fixed(.previousWorld,.init(x:l,y:b-46*k,width:46*k,height:46*k),"上一个主题")
                fixed(.nextWorld,.init(x:l+53*k,y:b-46*k,width:46*k,height:46*k),"下一个主题")
            }
            for (i,point) in journey.landmarks.enumerated(){
                let visible=point.target.intersection(atlas ? mapArea:area)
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
        guard scale>0,busy.isEmpty else{return nil}
        let p=NSPoint(x:(point.x-offset.x)/scale,y:(point.y-offset.y)/scale)
        if surface == .picker && segments{return SegmentPicker.sector(p).map{.targetSlot($0)}}
        if surface == .wheel && segments{return Self.sector(p).map{.quick($0)}}
        guard surface == .scene || surface == .atlas else{return nil}
        guard visibleBoard.contains(p),let i=journey.landmarks.firstIndex(where:{$0.target.contains(p)}),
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
        case .applications:choose(.book)
        case .sceneMenu:enter(.menu)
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
        if hotbar && (surface == .scene || surface == .menu) && (key=="e" || key=="9") {
            if !event.isARepeat {choose(.book)}
            return true
        }
        if key=="b" || event.keyCode==11 {if !event.isARepeat{choose(.book)};return true}
        if surface == .menu{return handleMenuKey(event)}
        if surface == .settings && broadcast {
            if event.keyCode==125 || event.keyCode==126 {
                let pages=StationTab.allCases
                let offset=event.keyCode==125 ? 1:pages.count-1
                choose(.consoleTab(pages[(stationTab.rawValue+offset)%pages.count]))
            }
            return true
        }
        if surface == .settings || surface == .scope {return true}
        if key=="h" { if !event.isARepeat{enter(surface == .scenery ? .scene:.scenery)};return true }
        if surface == .scenery{return true}
        if key=="m" { if !event.isARepeat{enter(surface == .atlas ? .scene:.atlas)};return true }
        if event.keyCode==48 {
            if !event.isARepeat {if surface == .wheel{back()}else{enter(.wheel)}}
            return true
        }
        if let i=Int(key),i>0,i<=WorldInventory.slots {
            if !event.isARepeat {choose(.quick(i-1))}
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
