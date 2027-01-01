import AppKit

enum WorldHit:Hashable {
    case themes, previousWorld, nextWorld, close, apply, review, undo, previousPage, nextPage, clear
    case layout, layoutAction(Int), layoutHome
    case scene, book, atlas, wheel, scenery, search, landmark(Int), route(Int)
    case menu, back, settings, profile, scope, recall, editWheel, wheelCenter, targetSlot(Int), clearSlot, hud(WorldHUDSize), desktopHUD, returnSetting, railSetting
    case consoleTab(StationTab)
    case phase(WorldPhase?), order(WorldOrder), group(WorldGroup), app(Int), quick(Int), companion(Int), launch, star
}

private final class WorldButton:NSButton {
    var hit:WorldHit?
    var actionBlock:((WorldHit)->Void)?
    var alternate:((WorldHit)->Void)?
    override func draw(_ dirtyRect:NSRect) {
        if window?.firstResponder === self {
            NSColor.keyboardFocusIndicatorColor.setStroke()
            let outline=NSBezierPath(roundedRect:bounds.insetBy(dx:2,dy:2),xRadius:6,yRadius:6)
            outline.lineWidth=3
            outline.stroke()
        }
    }
    override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
    override func resetCursorRects(){addCursorRect(bounds,cursor:.pointingHand)}
    override func rightMouseDown(with event:NSEvent){if let hit{alternate?(hit)}}
    @objc func pressed(){if let hit{actionBlock?(hit)}}
}

final class WorldCanvas:NSView, NSTextFieldDelegate {
    var theme:WorldTheme
    let inventory:WorldInventory
    var onClose:(()->Void)?
    var onOpen:((LakeApp)->Void)?
    // An offline trial must be independent of the Mac's default browser.
    var exampleBrowserID:String?
    var onChoose:((WorldHit)->Void)?
    var onDesktopHit:((WorldHit)->Void)?
    var onImport:((URL)->Void)?
    var onPhase:((WorldPhase)->Void)?
    var systemDark:Bool
    var phaseOverride:WorldPhase?
    var automatic:WorldPhase
    var phase:WorldPhase {phaseOverride ?? automatic}
    var skin:Skin { theme.rendering(phase) }
    var highlighted:WorldHit?
    var stationFocus:WorldHit?
    var stationTab:StationTab = .scene
    private(set) var broadcastOpacity:CGFloat=1
    private var revealID:UInt=0
    var surface:WorldSurface = .inventory
    var returnToScene=false
    var partyInPanel=false {didSet{if oldValue != partyInPanel{sync()}}}
    var journey=WorldJourney()
    var custom=WorldLayoutPage()
    var usesCollection:Bool {surface == .inventory || surface == .picker || (surface == .layout && custom.collection != nil)}
    // Keyboard navigation, search and paging use the same grid as painting.
    private var collectionGrid:(columns:Int,capacity:Int) {
        if surface == .layout {return (custom.columns,custom.cells.count)}
        if surface == .picker && segments {return (SegmentPicker.columns,SegmentPicker.pageSize)}
        if surface == .picker {return (WorldPicker.columns,WorldPicker.pageSize)}
        if showsHotbarBag {return (HotbarGrid.columns,HotbarGrid.capacity)}
        if showsStorage {return (WorldStorage.columns,WorldStorage.pageSize)}
        if showsAlbum {return (WorldAlbum.columns,WorldAlbum.pageSize)}
        return (WorldInventory.columns,WorldInventory.pageSize)
    }
    var step:Int {collectionGrid.columns}
    var desktopBottomInset:CGFloat=0
    var desktopLayer:Bool{onDesktopHit != nil}
    var menuChild:WorldSurface?
    var scopeOrigin:WorldSurface = .inventory
    var availableComponents:[String]=[]
    var remembered:WorldRecall?
    var switchTitle:String {remembered?.asPack==true ? "随包启用":remembered?.workspace==true ? "联动换装":"仅换桌面"}
    var packageAvailable:Bool{!availableComponents.isEmpty || !theme.components.isEmpty}
    var packageComponents:[String]{availableComponents.isEmpty ? theme.components:availableComponents}
    var editingWheel=false
    var picker:WorldPicker?
    var wheelIndex:Int? {
        didSet {
            guard wheelIndex != oldValue,surface == .wheel,let button=controls[.wheelCenter] else{return}
            button.setAccessibilityLabel(wheelTitle)
            button.toolTip=wheelTitle
        }
    }
    var wheelTitle:String {
        let index=wheelIndex ?? 0
        guard let app=inventory.app(at:index),!editingWheel else{return "编辑第 \(index+1) 格"}
        return (app.isRunning ? "切换到":"打开")+app.title
    }
    var markerIndex:Int?
    var canApply=false, canReview=false, canUndo=false, applied=false
    var busy="" {didSet{if oldValue != busy {sync()}}}
    var notice="" {didSet{needsDisplay=true}}
    var liveControls:[WorldHit:NSRect]=[:]
    private var noticeID=0
    private var tracking:NSTrackingArea?
    private var controls:[WorldHit:WorldButton]=[:]
    private var wheel:CGFloat=0
    private var lastPage=Date.distantPast
    private var field=NSTextField()
    let albumBackground=WorldAlbumBackground()
    private(set) lazy var air=WorldAtmosphere(canvas:self)
    let icons=NSCache<NSString,NSImage>()
    static let artboard=NSSize(width:1280,height:800)
    // The window can extend under the translucent system menu. Keep every
    // control and hit target in the usable portion of the display.
    var menuInset:CGFloat=0
    var usableBounds:NSRect {
        let inset=min(menuInset,max(0,bounds.height-1))
        return NSRect(x:0,y:inset,width:bounds.width,height:bounds.height-inset)
    }
    var scale:CGFloat{min(usableBounds.width/Self.artboard.width,usableBounds.height/Self.artboard.height)}
    var offset:NSPoint{.init(x:(bounds.width-Self.artboard.width*scale)/2,y:usableBounds.midY-Self.artboard.height*scale/2)}
    var visibleBoard:NSRect{.init(x:-offset.x/scale,y:(usableBounds.minY-offset.y)/scale,width:usableBounds.width/scale,height:usableBounds.height/scale)}
    var paintBoard:NSRect{.init(x:-offset.x/scale,y:-offset.y/scale,width:bounds.width/scale,height:bounds.height/scale)}
    override var isFlipped:Bool{true}
    override var acceptsFirstResponder:Bool{true}
    override var isOpaque:Bool{!desktopLayer}
    // Only the desktop controls capture clicks. Water, objects and contextual
    // menus underneath still belong to the existing desktop view.
    override func hitTest(_ point:NSPoint)->NSView?{
        if menuInset>0 && !usableBounds.contains(convert(point,from:superview)){return nil}
        let hit=super.hitTest(point)
        guard desktopLayer else{return hit}
        guard let button=hit as? WorldButton,let key=button.hit else{return nil}
        if case .landmark=key{return nil}
        return button
    }
    var searchRect:NSRect {
        if showsHotbarBag{return HotbarGrid.search}
        if showsStorage{return store.search}
        if showsAlbum{return WorldAlbum.search}
        if surface == .picker{return segments ? SegmentPicker.search:WorldPicker.search}
        if surface == .layout,let search=custom.search{return search}
        return .init(x:481,y:132,width:192,height:39)
    }
    var iconSpacing:CGFloat {
        min(19,max(7,CGFloat(theme.recipe?.style("launcher",phase).spacing ?? 13)))
    }

    init(theme:WorldTheme,inventory:WorldInventory,systemDark:Bool) {
        self.theme=theme;self.inventory=inventory;self.systemDark=systemDark
        self.automatic=theme.automaticPhase(systemDark:systemDark)
        if inventory.opensScene {surface = .scene}
        else if let layout=theme.recipe?.layout {surface = .layout;custom.opened=layout.entry}
        super.init(frame:NSRect(origin:.zero,size:Self.artboard))
        icons.countLimit=140
        field.isBordered=false
        field.isBezeled=false
        field.drawsBackground=false
        field.focusRingType = .none
        field.usesSingleLineMode=true
        field.delegate=self
        field.setAccessibilityLabel("搜索应用")
        addSubview(air)
        addSubview(field)
        registerForDraggedTypes([.fileURL])
        sync()
    }
    required init?(coder:NSCoder){nil}
    func show(_ next:WorldTheme) {
        revealBroadcast(false)
        stationFocus=nil
        stationTab = .scene
        theme=next
        availableComponents=[];remembered=nil
        highlighted=nil
        phaseOverride=nil
        automatic=theme.automaticPhase(systemDark:systemDark)
        inventory.update(inventory.apps,theme:next.id,start:next.recipe?.start)
        if let layout=theme.recipe?.layout,!inventory.opensScene {
            surface = .layout;custom.opened=layout.entry
        }else if surface == .inventory || surface == .layout{
            surface=inventory.opensScene ? .scene:.inventory
        }else{surface = .scene}
        returnToScene=false;markerIndex=nil;wheelIndex=nil;editingWheel=false;picker=nil;menuChild=nil
        field.stringValue=""
        notice=""
        sync()
    }
    func setLight(_ time:WorldPhase?) {
        phaseOverride=time
        updateLight()
        onPhase?(phase)
    }
    func updateLight() {
        automatic=theme.automaticPhase(systemDark:systemDark)
        sync()
    }
    func say(_ message:String) {
        noticeID += 1
        let id=noticeID
        notice=message
        DispatchQueue.main.asyncAfter(deadline:.now()+3.6){[weak self] in
            if self?.noticeID==id { self?.notice="" }
        }
    }
    func rect(_ r:NSRect)->NSRect{
        .init(x:offset.x+scale*r.minX,y:offset.y+scale*r.minY,width:scale*r.width,height:scale*r.height)
    }
    func position(_ key:WorldHit)->NSRect{liveControls[key] ?? .zero}
    func slot(_ col:Int,_ row:Int)->NSRect{
        let w=(617-iconSpacing*4)/5
        return NSRect(x:56+CGFloat(col)*(w+iconSpacing),y:196+CGFloat(row)*130,width:w,height:116)
    }
    func star(_ app:LakeApp) {
        if !inventory.toggle(app){say("快捷栏已满，右键点一个应用就能移出。")}
        else { say(inventory.favoritesIDs.contains(app.id) ? "已放入这套主题的快捷栏":"已从快捷栏移出") }
        sync()
    }
    func enter(_ target:WorldSurface,search:Bool=false) {
        let reveal=target == .menu && surface != .menu && broadcast
        if target == .menu || target == .scene {menuChild=nil;stationFocus=nil}
        else if surface == .menu {menuChild=target}
        if target == .settings && surface != .picker {stationTab = .scene}
        if target != .picker && target != .wheel {editingWheel=false}
        if target != .picker {picker=nil}
        if surface == .scene || (surface.isOverlay && surface != .picker && surface != .scope) {returnToScene = target == .inventory}
        let wasLayout=surface == .layout
        surface=target
        if target == .layout{custom.opened=theme.recipe?.layout?.entry}
        highlighted=nil
        markerIndex=nil
        wheelIndex=nil
        if target == .wheel {wheelIndex=0}
        notice="";wheel=0
        window?.makeFirstResponder(self)
        if target != .inventory || wasLayout || field.isHidden {
            field.stringValue=""
            inventory.find("")
        }
        sync()
        revealBroadcast(reveal)
        if search { window?.makeFirstResponder(field);field.selectText(nil) }
    }
    /// Reveal only the controls. The new menu art is already fully opaque on
    /// the first frame. A superseding page or pack invalidates queued drawing.
    private func revealBroadcast(_ enabled:Bool){
        revealID &+= 1
        broadcastOpacity=1
        guard enabled,!desktopLayer,window?.isVisible==true,
              theme.recipe?.style("launcher",phase).motion != "none",
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              !ProcessInfo.processInfo.isLowPowerModeEnabled,
              ![.serious,.critical].contains(ProcessInfo.processInfo.thermalState) else{return}
        let id=revealID
        broadcastOpacity=0
        for (delay,value) in [(0.04,0.32),(0.075,0.64),(0.11,0.87),(0.15,1.0)] {
            DispatchQueue.main.asyncAfter(deadline:.now()+delay){[weak self] in
                guard let self,self.revealID==id,self.surface == .menu else{return}
                self.broadcastOpacity=value
                self.needsDisplay=true
            }
        }
    }
    func restoreQuery(_ term:String){
        field.stringValue=term
        inventory.find(term)
    }
    func back() {
        if !busy.isEmpty{choose(.close);return}
        if surface == .picker {finishPicking();return}
        if usesCollection && !inventory.query.isEmpty{clearSearch();return}
        if surface == .scene{enter(.menu);return}
        if surface == .scope{enter(scopeOrigin);return}
        if surface == menuChild{enter(.menu);return}
        if surface == .layout{
            if custom.opened != nil{changeLayout(nil)}else{enter(.inventory)}
            return
        }
        if (surface == .inventory && returnToScene) || surface.isOverlay {enter(.scene);return}
        choose(.close)
    }
    func choose(_ key:WorldHit) {
        guard busy.isEmpty || key == .close else{return}
        if let onDesktopHit {onDesktopHit(key);return}
        if surface == .picker, !WorldPicker.accepts(key){return}
        switch key {
        case .menu:enter(surface == .menu ? .scene:.menu)
        case .back:back()
        case .settings,.profile:enter(.settings)
        case .consoleTab(let page):
            guard surface == .settings,broadcast else{return}
            stationTab=page
            highlighted=nil
        case .scope:scopeOrigin=surface;enter(.scope)
        case .editWheel:
            if segments {
                let empty=(0..<WorldInventory.slots).first{inventory.app(at:$0)==nil}
                beginPicking(wheelIndex ?? empty ?? 0)
            }else if surface == .wheel {editingWheel.toggle()}
            else{editingWheel=true;enter(.wheel)}
        case .wheelCenter:guard surface == .wheel else{return};choose(.quick(wheelIndex ?? 0))
        case .targetSlot(let index):
            guard (0..<WorldInventory.slots).contains(index) else{return}
            if surface == .settings && broadcast && stationTab == .wheel{beginPicking(index);return}
            guard surface == .picker,segments else{return}
            picker?.slot=index
            if inventory.query.isEmpty {selectPickerDefault(index)}
        case .clearSlot:
            if let slot=picker?.slot,inventory.remove(at:slot){finishPicking("已清空第 \(slot+1) 格")}
        case .hud(let value):inventory.hudSize=value
        case .desktopHUD:inventory.showsDesktopHUD.toggle()
        case .returnSetting:inventory.returnsToScene.toggle()
        case .railSetting:inventory.showsSideRail.toggle();inventory.foldsSideRail=false
        case .layout:enter(.layout)
        case .layoutAction(let index):useLayoutAction(index)
        case .layoutHome:changeLayout(theme.recipe?.layout?.entry)
        case .scene:enter(.scene)
        case .book:
            inventory.choose(.all)
            enter(.inventory)
        case .search:
            inventory.choose(.all)
            enter(.inventory,search:true)
        case .atlas:enter(.atlas)
        case .wheel:enter(.wheel)
        case .scenery:enter(.scenery)
        case .route(let index),.landmark(let index):activateLandmark(index)
        case .app(let index):
            guard inventory.visible.indices.contains(index) else{return}
            let app=inventory.visible[index]
            inventory.select(app)
            acceptApplication(app)
        case .quick(let i),.companion(let i):
            guard (0..<WorldInventory.slots).contains(i) else{return}
            if let app=inventory.app(at:i),!editingWheel{onOpen?(app)}
            else {beginPicking(i)}
        case .order(let order):
            guard surface == .inventory else{return}
            inventory.arrange(order)
            highlighted=nil
            window?.makeFirstResponder(self)
        case .group(let g):
            if surface == .menu{enter(.inventory)}
            inventory.choose(g);window?.makeFirstResponder(self)
        case .phase(let phase):setLight(phase)
        case .launch:if usesCollection,let app=inventory.selected{acceptApplication(app)}
        case .star:if surface == .inventory,let app=inventory.selected{star(app)}
        case .clear:clearSearch()
        case .previousPage:inventory.go(inventory.page-1)
        case .nextPage:inventory.go(inventory.page+1)
        case .close:onClose?()
        default:onChoose?(key)
        }
        sync()
    }
    func alternate(_ key:WorldHit){
        guard busy.isEmpty,surface != .picker else{return}
        if desktopLayer {
            if case .quick(let i)=key{onDesktopHit?(segments || hotbar ? .targetSlot(i):.editWheel)}
            return
        }
        switch key{
        case .app(let i):if inventory.visible.indices.contains(i){star(inventory.visible[i])}
        case .quick(let i),.companion(let i):
            if surface == .wheel || hotbar {beginPicking(i)}
            else if let app=inventory.app(at:i){star(app)}
        default:break
        }
    }
    func sync(){
        if bounds.width<=0 || bounds.height<=0{return}
        var desired=[WorldHit:(NSRect,String)]()
        func set(_ key:WorldHit,_ rect:NSRect,_ title:String){desired[key]=(rect,title)}
        if surface != .layout{inventory.setCapacity(collectionGrid.capacity)}
        if surface == .inventory{
            for (i,order) in WorldOrder.allCases.enumerated() {
                let selected=order==inventory.order ? "，已选":""
                set(.order(order),orderRect(i),order.help+selected)
            }
        }
        if surface == .layout,let layout=theme.recipe?.layout {
            custom.prepare(layout,view:self)
            layoutControls(set)
        }else if showsHotbarBag{
            hotbarBagControls(set)
        }else if showsStorage{
            storageControls(set)
        }else if showsAlbum{
            albumControls(set)
        }else if surface == .inventory {
            let custom=theme.recipe?.layout != nil
            set(custom ? .layout:.scene,.init(x:582,y:34,width:138,height:46),custom ? "专属布局":returnToScene ? "回到场景":"进入场景")
            inventoryControls(set)
        }else{
            sceneControls(set)
        }
        configure(desired)
    }
    func orderRect(_ i:Int)->NSRect{
        if showsHotbarBag{return HotbarGrid.order(i)}
        if showsStorage{return .init(x:store.grid.minX+42+CGFloat(i)*71,y:695,width:68,height:35)}
        let width:CGFloat=showsAlbum ? 65:48
        return NSRect(x:(showsAlbum ? 157:477)+width*CGFloat(i),y:showsAlbum ? 721:592,width:width-2,height:34)
    }
    private func inventoryControls(_ set:(WorldHit,NSRect,String)->Void) {
        set(.themes,.init(x:247,y:35,width:314,height:47),"切换主题，当前是"+theme.name)
        set(.close,.init(x:1181,y:35,width:44,height:44),"关闭图鉴  Esc")
        let times:[WorldPhase?] = [nil]+theme.phases
        for (i,t) in times.enumerated(){
            let x=1157-CGFloat(times.count-i)*49
            set(.phase(t),.init(x:x,y:36,width:45,height:42),t?.title ?? (theme.recipe == nil ? "跟随桌面":"跟随主题时刻表"))
        }
        for (i,g) in WorldGroup.allCases.enumerated() {
            let edges:[CGFloat]=[56,119,182,267,330,393,456]
            set(.group(g),.init(x:edges[i],y:130,width:edges[i+1]-edges[i]-2,height:42),g.rawValue)
        }
        if !inventory.query.isEmpty {
            set(.clear,.init(x:searchRect.maxX-34,y:searchRect.minY+4,width:31,height:31),"清除搜索")
        }
        for (i,a) in inventory.visible.enumerated(){
            set(.app(i),slot(i%5,i/5),"打开"+a.title+"，右键切换快捷栏")
        }
        if inventory.page>0 { set(.previousPage,.init(x:269,y:590,width:40,height:40),"上一页") }
        if inventory.page+1<inventory.pages { set(.nextPage,.init(x:420,y:590,width:40,height:40),"下一页") }
        for i in 0..<WorldInventory.slots {
            let label=inventory.app(at:i).map{"打开"+$0.title+"  ⌘\(i+1) · 右键移出"} ?? "为第 \(i+1) 格选择应用"
            set(.quick(i),quickRect(i),label)
        }
        if let selected=inventory.selected{
            set(.launch,.init(x:835,y:592,width:283,height:52), "打开"+selected.title)
            let starred=inventory.favoritesIDs.contains(selected.id)
            set(.star,.init(x:1130,y:592,width:54,height:52),starred ? "从快捷栏移出":"加入快捷栏")
        }
        set(.previousWorld,.init(x:808,y:703,width:42,height:42),"上一个主题")
        set(.nextWorld,.init(x:858,y:703,width:42,height:42),"下一个主题")
        if canApply && !applied && theme.file != nil && theme.supported {
            set(.apply,.init(x:916,y:701,width:177,height:46),switchTitle)
        } else if canUndo {
            set(.undo,.init(x:916,y:701,width:177,height:46),"撤销刚才的切换")
        }
        if canReview {
            set(.scope,.init(x:1103,y:701,width:122,height:46),"查看主题包含的组件和切换范围")
        }
    }
    private func configure(_ layout:[WorldHit:(NSRect,String)]){
        var desired=layout
        liveControls=desired.mapValues{$0.0}
        if !busy.isEmpty {desired=desired.filter{$0.key == .close && !busy.contains("应用中")}}
        for (key,button) in controls where desired[key]==nil{
            button.removeFromSuperview()
            controls.removeValue(forKey:key)
        }
        for (key,(r,title)) in desired{
            let button:WorldButton
            if let old=controls[key] {button=old}
            else{
                button=WorldButton(frame:.zero)
                button.isBordered=false
                button.title=""
                button.hit=key
                button.actionBlock={ [weak self] hit in self?.choose(hit) }
                button.alternate={ [weak self] hit in self?.alternate(hit) }
                button.target=button
                button.action = #selector(WorldButton.pressed)
                controls[key]=button
                addSubview(button)
            }
            button.setAccessibilityLabel(title)
            if case .order(let value)=key{button.setAccessibilityValue(value==inventory.order ? 1:0)}
            if case .landmark=key,surface == .scene{button.toolTip=nil;button.isHidden=desktopLayer}
            else if case .app=key,showsAlbum || showsStorage || showsHotbarBag{button.toolTip=nil}
            else if case .quick=key,surface == .wheel{button.toolTip=nil}
            else{button.toolTip=title}
            button.frame=rect(r)
        }
        window?.invalidateCursorRects(for:self)
        air.refresh()
        field.isHidden=surface != .inventory && surface != .picker && !(surface == .layout && custom.search != nil)
        field.isEnabled=busy.isEmpty && !field.isHidden
        field.font = .systemFont(ofSize:max(12,15*scale))
        let style=WorldPaint(theme:theme,phase:phase)
        let layoutSearch=surface == .layout && custom.search != nil
        let lt=WorldPaint.LayoutTint(custom.style,style.skin)
        let color=showsHotbarBag ? HotbarGrid.ink:surface == .picker ? (segments ? style.chalk:WorldPicker.ink):showsStorage ? style.chalk:showsAlbum ? style.ivory:layoutSearch ? lt.foreground:style.text
        let placeholder=surface == .picker ? "搜索本机应用":layoutSearch ? custom.searchTitle:"搜索应用"
        field.textColor=color
        field.setAccessibilityLabel(placeholder)
        let lightField=showsHotbarBag || (surface == .picker ? !segments:(!showsStorage && !showsAlbum && style.isLight))
        field.appearance=NSAppearance(named:lightField ? .aqua:.darkAqua)
        field.placeholderAttributedString=NSAttributedString(string:placeholder,attributes:[.foregroundColor:color.withAlphaComponent(0.70)])
        field.frame=rect(NSRect(x:searchRect.minX+33,y:searchRect.midY-12,width:searchRect.width-65,height:24))
        needsDisplay=true
    }
    func quickRect(_ i:Int)->NSRect{.init(x:68+76*CGFloat(i),y:696,width:62,height:62)}
    override func setFrameSize(_ size:NSSize){
        super.setFrameSize(size)
        if size.width>0 && size.height>0 {sync()}
    }
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        if let tracking {removeTrackingArea(tracking)}
        let area=NSTrackingArea(rect:.zero,options:[.inVisibleRect,.mouseMoved,.mouseEnteredAndExited,desktopLayer ? .activeAlways:.activeInKeyWindow],owner:self,userInfo:nil)
        tracking=area;addTrackingArea(area)
    }
    override func resetCursorRects(){
        guard surface == .scene,busy.isEmpty else{return}
        for (i,point) in journey.landmarks.enumerated() where liveControls[.landmark(i)] != nil {
            let hit=rect(point.target).intersection(usableBounds)
            if !hit.isEmpty {addCursorRect(hit,cursor:.pointingHand)}
        }
    }
    override func mouseMoved(with e:NSEvent){
        let p=convert(e.locationInWindow,from:nil)
        let next=controls.first{!$0.value.isHidden && $0.value.frame.contains(p)}?.key ?? (desktopLayer ? nil:hoveredScene(p))
        if case .quick(let i)=next,surface == .wheel {wheelIndex=i}
        let changedFocus=markerIndex != nil
        if surface != .inventory {markerIndex=nil}
        if highlighted==next && !changedFocus {return}
        highlighted=next
        if case .app(let i)=next,inventory.visible.indices.contains(i){
            let app=inventory.visible[i]
            inventory.select(app)
            let action=(surface == .picker ? "选择":app.isRunning ? "切换到":"打开")+app.title
            controls[.launch]?.setAccessibilityLabel(action)
            controls[.launch]?.toolTip=action
            let title=inventory.favoritesIDs.contains(app.id) ? "从快捷栏移出":"加入快捷栏"
            controls[.star]?.setAccessibilityLabel(title)
            controls[.star]?.toolTip=title
        }
        needsDisplay=true
    }
    override func mouseExited(with event:NSEvent){highlighted=nil;markerIndex=nil;needsDisplay=true}
    private func droppedFile(_ sender:NSDraggingInfo)->URL? {
        guard busy.isEmpty,surface != .picker,onImport != nil,
              let urls=sender.draggingPasteboard.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL],
              urls.count==1,let file=urls.first,file.isFileURL,file.pathExtension.lowercased()=="scenepack" else{return nil}
        return file
    }
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation{
        droppedFile(sender)==nil ? []:.copy
    }
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool{
        guard let file=droppedFile(sender),let onImport else{return false}
        onImport(file)
        return true
    }
    override func mouseDown(with event:NSEvent){
        window?.makeFirstResponder(self)
        if let target=hoveredScene(convert(event.locationInWindow,from:nil)){ choose(target) }
        else if surface.isOverlay{
            let p=convert(event.locationInWindow,from:nil)
            if broadcast && surface == .settings && rect(console.panel).contains(p){return}
            if !broadcast && (surface == .menu || surface == .settings) {
                let panel=hotbar && surface == .menu ? HotbarGrid.menu:menuRect
                if rect(panel).contains(p){return}
            }
            if surface == .scope && rect(WorldScope.panel).contains(p){return}
            if surface == .picker && rect(segments ? SegmentPicker.panel:WorldPicker.panel).contains(p){return}
            back()
        }
    }
    override func rightMouseDown(with event:NSEvent){
        if surface == .wheel && segments,let hit=hoveredScene(convert(event.locationInWindow,from:nil)){alternate(hit);return}
        super.rightMouseDown(with:event)
    }
    override func scrollWheel(with event:NSEvent){
        guard usesCollection,busy.isEmpty,inventory.pages>1,event.momentumPhase.isEmpty else{return}
        let delta=abs(event.scrollingDeltaX)>abs(event.scrollingDeltaY) ? event.scrollingDeltaX:event.scrollingDeltaY
        wheel+=event.hasPreciseScrollingDeltas ? delta:delta*40
        if abs(wheel)>30,Date().timeIntervalSince(lastPage)>0.24{
            choose(wheel>0 ? .previousPage:.nextPage)
            lastPage=Date();wheel=0
        }
    }
    override func keyDown(with event:NSEvent){
        if event.keyCode==53 {if !event.isARepeat{back()};return}
        guard busy.isEmpty else{return}
        if showsHotbarBag,event.keyCode==48,field.currentEditor()==nil,
           event.modifierFlags.intersection([.command,.shift,.control,.option]).isEmpty {
            if !event.isARepeat {choose(.wheel)}
            return
        }
        if showsHotbarBag,event.modifierFlags.intersection([.command,.control,.option]).isEmpty,
           event.charactersIgnoringModifiers?.lowercased()=="e",inventory.query.isEmpty,field.currentEditor()==nil {
            if !event.isARepeat {choose(.scene)}
            return
        }
        if surface == .layout && custom.collection == nil {
            if (event.keyCode==36 || event.keyCode==76) && custom.opened==nil {choose(.layoutHome)}
            else{super.keyDown(with:event)}
            return
        }
        if !usesCollection {
            if handleJourneyKey(event){return}
            if !event.modifierFlags.intersection([.command,.control,.option]).isEmpty {super.keyDown(with:event);return}
            if let input=event.characters,!input.isEmpty,input.unicodeScalars.allSatisfy({$0.value>=32 && $0.value<0xf700}) {
                enter(.inventory,search:true);field.currentEditor()?.keyDown(with:event)
            }else{super.keyDown(with:event)}
            return
        }
        switch event.keyCode{
        case 123:inventory.move(-1)
        case 124:inventory.move(1)
        case 125:inventory.move(step)
        case 126:inventory.move(-step)
        case 116:choose(.previousPage)
        case 121:choose(.nextPage)
        case 36,76:if !event.isARepeat{choose(.launch)}
        case 49:choose(.star)
        default:
            if event.modifierFlags.intersection([.command,.control,.option]).isEmpty,
               let text=event.characters,!text.isEmpty,text.unicodeScalars.allSatisfy({$0.value>=32 && $0.value<0xf700}){
                if field.isHidden{enter(.inventory,search:true)}else{window?.makeFirstResponder(field)}
                field.currentEditor()?.keyDown(with:event)
            }else{super.keyDown(with:event)}
            return
        }
        sync()
    }
    override func performKeyEquivalent(with event:NSEvent)->Bool{
        let char=event.charactersIgnoringModifiers?.lowercased() ?? ""
        if event.modifierFlags.contains(.command){
            if char=="f" && busy.isEmpty {
                if !field.isHidden{window?.makeFirstResponder(field);field.selectText(nil)}
                else{choose(.search)}
                return true
            }
            if char=="w" {choose(.close);return true}
            if let n=Int(char),n>0,n<=WorldInventory.slots {
                if !event.isARepeat{
                    if (surface == .picker && segments) || (surface == .settings && broadcast && stationTab == .wheel){
                        choose(.targetSlot(n-1))
                    }else if surface != .picker{choose(.quick(n-1))}
                }
                return true
            }
            if char=="[" || char=="]" {choose(char=="[" ? .previousWorld:.nextWorld);return true}
            if field.currentEditor() != nil,let selector=["v":"paste:","x":"cut:","c":"copy:","a":"selectAll:"][char]{
                return NSApp.sendAction(NSSelectorFromString(selector),to:field.currentEditor(),from:nil)
            }
        }
        return super.performKeyEquivalent(with:event)
    }
    func changeLayout(_ name:String?) {
        guard surface == .layout else{return}
        custom.opened=name
        highlighted=nil
        clearSearch()
    }
    func clearSearch(){field.stringValue="";inventory.find("");window?.makeFirstResponder(self);sync()}
    func controlTextDidChange(_ obj:Notification){inventory.find(field.stringValue);sync()}
    func control(_ control:NSControl,textView:NSTextView,doCommandBy selector:Selector)->Bool {
        if textView.hasMarkedText(){return false}
        switch selector{
        case #selector(NSResponder.insertNewline(_:)):choose(.launch)
        case #selector(NSResponder.moveDown(_:)):inventory.move(surface == .picker || showsStorage || showsHotbarBag ? step:1);sync()
        case #selector(NSResponder.moveUp(_:)):inventory.move(surface == .picker || showsStorage || showsHotbarBag ? -step:-1);sync()
        case #selector(NSResponder.cancelOperation(_:)):
            if surface == .picker || inventory.query.isEmpty {back()} else{clearSearch()}
        case #selector(NSResponder.insertTab(_:)):
            if surface == .picker {window?.makeFirstResponder(self)}else{return false}
        default:return false
        }
        return true
    }
    override func draw(_ dirtyRect:NSRect){
        guard scale>0 else{return}
        if desktopLayer{NSColor.clear.setFill();dirtyRect.fill(using:.copy)}
        NSGraphicsContext.saveGraphicsState()
        let transform=NSAffineTransform()
        transform.translateX(by:offset.x,yBy:offset.y)
        transform.scale(by:scale)
        transform.concat()
        WorldPaint(theme:theme,phase:phase).draw(self)
        NSGraphicsContext.restoreGraphicsState()
    }
}
