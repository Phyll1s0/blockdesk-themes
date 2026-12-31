import AppKit

enum WorldHit:Hashable {
    case themes, previousWorld, nextWorld, close, apply, review, undo, previousPage, nextPage, clear
    case layout, layoutAction(Int), layoutHome
    case scene, book, atlas, wheel, scenery, search, landmark(Int), route(Int)
    case phase(WorldPhase?), group(WorldGroup), app(Int), quick(Int), launch, star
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
    override func resetCursorRects(){addCursorRect(bounds,cursor:.pointingHand)}
    override func rightMouseDown(with event:NSEvent){if let hit{alternate?(hit)}}
    @objc func pressed(){if let hit{actionBlock?(hit)}}
}

final class WorldCanvas:NSView, NSTextFieldDelegate {
    var theme:WorldTheme
    let inventory:WorldInventory
    var onClose:(()->Void)?
    var onOpen:((LakeApp)->Void)?
    var onChoose:((WorldHit)->Void)?
    var onImport:((URL)->Void)?
    var onPhase:((WorldPhase)->Void)?
    var systemDark:Bool
    var phaseOverride:WorldPhase?
    var automatic:WorldPhase
    var phase:WorldPhase {phaseOverride ?? automatic}
    var skin:Skin { theme.rendering(phase) }
    var highlighted:WorldHit?
    var surface:WorldSurface = .inventory
    var returnToScene=false
    var partyInPanel=false {didSet{if oldValue != partyInPanel{sync()}}}
    var journey=WorldJourney()
    var custom=WorldLayoutPage()
    var usesCollection:Bool {surface == .inventory || (surface == .layout && custom.collection != nil)}
    var step:Int{surface == .layout ? custom.columns:WorldInventory.columns}
    var wheelIndex:Int?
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
    private(set) lazy var air=WorldAtmosphere(canvas:self)
    let icons=NSCache<NSString,NSImage>()
    static let artboard=NSSize(width:1280,height:800)
    var scale:CGFloat{min(bounds.width/Self.artboard.width,bounds.height/Self.artboard.height)}
    var offset:NSPoint{.init(x:(bounds.width-Self.artboard.width*scale)/2,y:(bounds.height-Self.artboard.height*scale)/2)}
    var visibleBoard:NSRect{.init(x:-offset.x/scale,y:-offset.y/scale,width:bounds.width/scale,height:bounds.height/scale)}
    override var isFlipped:Bool{true}
    override var acceptsFirstResponder:Bool{true}
    override var isOpaque:Bool{true}
    var searchRect:NSRect{if surface == .layout,let search=custom.search{return search};return .init(x:481,y:132,width:192,height:39)}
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
        theme=next
        highlighted=nil
        phaseOverride=nil
        automatic=theme.automaticPhase(systemDark:systemDark)
        inventory.update(inventory.apps,theme:next.id)
        if let layout=theme.recipe?.layout,!inventory.opensScene {
            surface = .layout;custom.opened=layout.entry
        }else if surface == .inventory || surface == .layout{
            surface=inventory.opensScene ? .scene:.inventory
        }else{surface = .scene}
        returnToScene=false;markerIndex=nil;wheelIndex=nil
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
        if surface == .scene || surface == .wheel || surface == .atlas {returnToScene = target == .inventory}
        let wasLayout=surface == .layout
        surface=target
        if target == .layout{custom.opened=theme.recipe?.layout?.entry}
        highlighted=nil
        markerIndex=nil
        wheelIndex=nil
        if target == .wheel && !inventory.favorites.isEmpty {wheelIndex=0}
        notice="";wheel=0
        window?.makeFirstResponder(self)
        if target != .inventory || wasLayout {
            field.stringValue=""
            inventory.find("")
        }
        sync()
        if search { window?.makeFirstResponder(field);field.selectText(nil) }
    }
    func back() {
        if !busy.isEmpty{choose(.close);return}
        if usesCollection && !inventory.query.isEmpty{clearSearch();return}
        if surface == .layout{
            if custom.opened != nil{changeLayout(nil)}else{enter(.inventory)}
            return
        }
        if (surface == .inventory && returnToScene) || surface.isOverlay {enter(.scene);return}
        choose(.close)
    }
    func choose(_ key:WorldHit) {
        guard busy.isEmpty || key == .close else{return}
        switch key {
        case .layout:enter(.layout)
        case .layoutAction(let index):useLayoutAction(index)
        case .layoutHome:changeLayout(theme.recipe?.layout?.entry)
        case .scene:enter(.scene)
        case .book:enter(.inventory)
        case .search:enter(.inventory,search:true)
        case .atlas:enter(.atlas)
        case .wheel:enter(.wheel)
        case .scenery:enter(.scenery)
        case .route(let index),.landmark(let index):activateLandmark(index)
        case .app(let index):
            guard inventory.visible.indices.contains(index) else{return}
            let app=inventory.visible[index]
            inventory.select(app)
            onOpen?(app)
        case .quick(let i):
            if inventory.favorites.indices.contains(i){onOpen?(inventory.favorites[i])}
            else if surface != .inventory{
                enter(.inventory);say("右键点应用，放进这套主题的快捷栏。")
            }
            else if let app=inventory.selected{
                if inventory.favoritesIDs.contains(app.id){say("已在快捷栏里。选中其他应用后，按空格也能加入。")}
                else{star(app)}
            }
        case .group(let g):
            inventory.choose(g);window?.makeFirstResponder(self)
        case .phase(let phase):setLight(phase)
        case .launch:if usesCollection,let app=inventory.selected{onOpen?(app)}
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
        guard busy.isEmpty else{return}
        switch key{
        case .app(let i):if inventory.visible.indices.contains(i){star(inventory.visible[i])}
        case .quick(let i):if inventory.favorites.indices.contains(i){star(inventory.favorites[i])}
        default:break
        }
    }
    func sync(){
        if bounds.width<=0 || bounds.height<=0{return}
        var desired=[WorldHit:(NSRect,String)]()
        func set(_ key:WorldHit,_ rect:NSRect,_ title:String){desired[key]=(rect,title)}
        if surface != .layout{inventory.setCapacity(WorldInventory.pageSize)}
        if surface == .layout,let layout=theme.recipe?.layout {
            custom.prepare(layout,view:self)
            layoutControls(set)
        }else if surface == .inventory {
            let custom=theme.recipe?.layout != nil
            set(custom ? .layout:.scene,.init(x:582,y:34,width:138,height:46),custom ? "专属布局":returnToScene ? "回到场景":"进入场景")
            inventoryControls(set)
        }else{
            sceneControls(set)
        }
        configure(desired)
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
        for (i,a) in inventory.favorites.enumerated() {
            set(.quick(i),quickRect(i),"打开"+a.title+"  ⌘\(i+1) · 右键移出")
        }
        if let selected=inventory.selected{
            for i in inventory.favorites.count..<WorldInventory.slots {
                set(.quick(i),quickRect(i),"把"+selected.title+"加入快捷栏")
            }
            set(.launch,.init(x:835,y:592,width:283,height:52), "打开"+selected.title)
            let starred=inventory.favoritesIDs.contains(selected.id)
            set(.star,.init(x:1130,y:592,width:54,height:52),starred ? "从快捷栏移出":"加入快捷栏")
        }
        set(.previousWorld,.init(x:808,y:703,width:42,height:42),"上一个主题")
        set(.nextWorld,.init(x:858,y:703,width:42,height:42),"下一个主题")
        if canApply && !applied && theme.file != nil && theme.supported {
            set(.apply,.init(x:916,y:701,width:177,height:46),"应用到桌面和 Dock")
        } else if canUndo {
            set(.undo,.init(x:916,y:701,width:177,height:46),"撤销刚才的切换")
        }
        if canReview {
            set(.review,.init(x:1103,y:701,width:122,height:46),"在景匣中选择更多组件")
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
            if case .landmark=key,surface == .scene{button.toolTip=nil}
            else{button.toolTip=title}
            button.frame=rect(r)
        }
        window?.invalidateCursorRects(for:self)
        air.refresh()
        field.isHidden=surface != .inventory && !(surface == .layout && custom.search != nil)
        field.isEnabled=busy.isEmpty && !field.isHidden
        field.font = .systemFont(ofSize:max(12,15*scale))
        let style=WorldPaint(theme:theme,phase:phase)
        let layoutSearch=surface == .layout && custom.search != nil
        let lt=WorldPaint.LayoutTint(custom.style,style.skin)
        field.textColor=layoutSearch ? lt.foreground:style.text
        field.setAccessibilityLabel(layoutSearch ? custom.searchTitle:"搜索应用")
        field.appearance=NSAppearance(named:style.isLight ? .aqua:.darkAqua)
        field.placeholderAttributedString=NSAttributedString(string:layoutSearch ? custom.searchTitle:"搜索应用",attributes:[.foregroundColor:(layoutSearch ? lt.foreground:style.text).withAlphaComponent(0.74)])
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
        let area=NSTrackingArea(rect:.zero,options:[.inVisibleRect,.mouseMoved,.mouseEnteredAndExited,.activeInKeyWindow],owner:self,userInfo:nil)
        tracking=area;addTrackingArea(area)
    }
    override func resetCursorRects(){
        guard surface == .scene,busy.isEmpty else{return}
        for (i,point) in journey.landmarks.enumerated() where liveControls[.landmark(i)] != nil {
            let hit=rect(point.target).intersection(bounds)
            if !hit.isEmpty {addCursorRect(hit,cursor:.pointingHand)}
        }
    }
    override func mouseMoved(with e:NSEvent){
        let p=convert(e.locationInWindow,from:nil)
        let next=controls.first{$0.value.frame.contains(p)}?.key ?? hoveredScene(p)
        if case .quick(let i)=next,surface == .wheel {wheelIndex=i}
        let changedFocus=markerIndex != nil
        if surface != .inventory {markerIndex=nil}
        if highlighted==next && !changedFocus {return}
        highlighted=next
        if case .app(let i)=next,inventory.visible.indices.contains(i){
            inventory.select(inventory.visible[i])
            controls[.launch]?.setAccessibilityLabel("打开"+inventory.visible[i].title)
            let title=inventory.favoritesIDs.contains(inventory.visible[i].id) ? "从快捷栏移出":"加入快捷栏"
            controls[.star]?.setAccessibilityLabel(title)
            controls[.star]?.toolTip=title
        }
        needsDisplay=true
    }
    override func mouseExited(with event:NSEvent){highlighted=nil;markerIndex=nil;needsDisplay=true}
    private func droppedFile(_ sender:NSDraggingInfo)->URL? {
        guard busy.isEmpty,onImport != nil,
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
        else if surface.isOverlay{back()}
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
        if event.keyCode==53 {back();return}
        guard busy.isEmpty else{return}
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
        case 36,76:choose(.launch)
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
            if let n=Int(char),n>0,n<=inventory.favorites.count {choose(.quick(n-1));return true}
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
        case #selector(NSResponder.moveDown(_:)):inventory.move(1);sync()
        case #selector(NSResponder.moveUp(_:)):inventory.move(-1);sync()
        case #selector(NSResponder.cancelOperation(_:)):clearSearch()
        default:return false
        }
        return true
    }
    override func draw(_ dirtyRect:NSRect){
        guard scale>0 else{return}
        NSGraphicsContext.saveGraphicsState()
        let transform=NSAffineTransform()
        transform.translateX(by:offset.x,yBy:offset.y)
        transform.scale(by:scale)
        transform.concat()
        WorldPaint(theme:theme,phase:phase).draw(self)
        NSGraphicsContext.restoreGraphicsState()
    }
}
