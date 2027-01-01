import AppKit

enum WorldHUDSize:String,CaseIterable {
    case small,compact,original
    var label:String {
        switch self {case .small:return "小";case .compact:return "紧凑";case .original:return "原尺寸"}
    }
    var factor:CGFloat {
        switch self {case .small:return 0.64;case .compact:return 0.76;case .original:return 1}
    }
}

/// Picker state is local to one canvas. Neither file paths nor application
/// lists are ever read from a theme to populate it.
struct WorldPicker {
    static let columns=2,pageSize=10
    static let panel=NSRect(x:343,y:124,width:594,height:552)
    static let search=NSRect(x:368,y:213,width:544,height:38)
    static let ink=lakeColor(0x192E45)
    var slot:Int
    let origin:WorldSurface
    let group:WorldGroup
    let query:String
    let selected:LakeApp?
    static func accepts(_ key:WorldHit)->Bool {
        switch key{
        case .app,.launch,.clear,.previousPage,.nextPage,.clearSlot,.targetSlot,.back,.close:return true
        default:return false
        }
    }
}

struct WorldMenuEntry {
    let hit:WorldHit
    let title:String
    let icon:String
    init(_ hit:WorldHit,_ title:String,_ icon:String){self.hit=hit;self.title=title;self.icon=icon}
}

extension WorldCanvas {
    var menuRect:NSRect{.init(x:paintBoard.minX,y:paintBoard.minY,width:450,height:paintBoard.height)}
    var menuEntries:[WorldMenuEntry] {
        [
            .init(.book,"应用图鉴","books.vertical.fill"),
            .init(.group(.favorite),"常用应用","star.fill"),
            .init(.group(.live),"运行中","play.fill"),
            .init(.wheel,"快捷轮盘","circle.grid.3x3.fill"),
            .init(.group(.create),"创作","paintbrush.pointed.fill"),
            .init(.group(.chat),"交流","bubble.left.and.bubble.right.fill"),
            .init(.group(.tools),"工具","wrench.and.screwdriver.fill"),
            .init(.search,"查找应用","magnifyingglass"),
            .init(.atlas,"场景地图","map.fill"),
            .init(.themes,"切换主题","square.stack.3d.up.fill"),
            .init(.scope,"主题组件","shippingbox.fill"),
            .init(.editWheel,"编辑轮盘","pencil")
        ]+(0..<WorldInventory.slots).map{i in
            .init(.quick(i),inventory.app(at:i)?.title ?? "添加应用","plus")
        }
    }
    var narrowRail:[WorldMenuEntry]{
        [.init(.scene,"收起菜单  Esc","arrow.uturn.backward"),
         .init(.scenery,"隐藏界面  H","eye.slash"),
         .init(.phase(nil),"跟随当前时段","clock.arrow.circlepath"),
         .init(.settings,"场景设置","gearshape.fill"),
         .init(.close,"回到桌面  ⌘W","rectangle.portrait.and.arrow.right")]
    }
    var sceneOptions:[(hit:WorldHit,title:String,icon:String,on:Bool)] {
        [(.desktopHUD,"在桌面上显示场景","display",inventory.showsDesktopHUD),
         (.returnSetting,"关掉最后一个窗口后回来","arrow.uturn.backward",inventory.returnsToScene),
         (.railSetting,"在应用右侧保留常用栏","sidebar.right",inventory.showsSideRail)]
    }
    func menuControls(_ set:(WorldHit,NSRect,String)->Void){
        if hotbar{hotbarMenuControls(set);return}
        if broadcast{broadcastControls(set);return}
        let x=menuRect.minX
        set(.profile,.init(x:x+391,y:27,width:41,height:42),"编辑场景设置")
        let heights:[CGFloat]=[22,397,459,521,733]
        for (i,action) in narrowRail.enumerated(){
            set(action.hit,.init(x:x+3,y:heights[i],width:47,height:48),action.title)
        }
        for (i,item) in menuEntries.enumerated() {
            let y=233+CGFloat(i/4)*86+(i>=12 ? 42:0)
            let r=NSRect(x:x+68+CGFloat(i%4)*93,y:y,width:87,height:79)
            let sub=i>=12 ? "，第 \(i-11) 格":""
            set(item.hit,r,item.title+sub)
        }
    }
    func settingsControls(_ set:(WorldHit,NSRect,String)->Void){
        if broadcast{consoleControls(set);return}
        let x=menuRect.minX+25
        set(.back,.init(x:x+322,y:22,width:49,height:47),"返回主菜单  Esc")
        let times:[WorldPhase?]=[nil]+theme.phases
        for (i,p) in times.enumerated(){
            let d=230/CGFloat(times.count)
            set(.phase(p),.init(x:x+147+CGFloat(i)*d,y:438,width:d-3,height:36),p?.title ?? "跟随当前时段")
        }
        for (i,size) in WorldHUDSize.allCases.enumerated(){
            set(.hud(size),.init(x:x+147+CGFloat(i)*77,y:488,width:73,height:36),"界面大小 · "+size.label)
        }
        for (i,opt) in sceneOptions.enumerated() {
            set(opt.hit,.init(x:x+23,y:544+45*CGFloat(i),width:354,height:44),opt.title+(opt.on ? "，已开启":"，已关闭"))
        }
        set(.close,.init(x:x+23,y:716,width:354,height:46),"回到桌面  ⌘W")
    }
    func handleMenuKey(_ event:NSEvent)->Bool {
        let entries=hotbar ? hotbarMenu.map{WorldMenuEntry($0.key,$0.label,"")}:(broadcast ? stationRow+channels:menuEntries)
        let focus=entries.firstIndex{$0.hit==highlighted}
        let count=entries.count
        let key=event.charactersIgnoringModifiers?.lowercased()
        if let number=key.flatMap(Int.init),(1...WorldInventory.slots).contains(number){
            if !event.isARepeat{choose(.quick(number-1))}
            return true
        }
        if key=="m" {if !event.isARepeat{choose(.atlas)};return true}
        if key=="h" {if !event.isARepeat{choose(.scenery)};return true}
        switch event.keyCode {
        case 48:if !event.isARepeat{choose(.wheel)}
        case 36,76,49:if !event.isARepeat{choose(entries[focus ?? 0].hit)}
        case 123,124,125,126:
            if broadcast {moveBroadcast(event.keyCode);return true}
            let step=hotbar ? 1:4
            let d=event.keyCode==123 ? -1:event.keyCode==124 ? 1:event.keyCode==125 ? step:-step
            highlighted=entries[focus.map{($0+d+count)%count} ?? 0].hit
            needsDisplay=true
        default:return false
        }
        return true
    }

    func beginPicking(_ index:Int) {
        guard picker==nil,(0..<WorldInventory.slots).contains(index),!desktopLayer else{return}
        let direct=(surface == .scene && hotbar) || (surface == .menu && segments) || (surface == .settings && broadcast)
        if surface != .inventory && surface != .wheel && !direct {enter(.wheel)}
        picker=WorldPicker(slot:index,origin:surface,group:inventory.group,query:inventory.query,selected:inventory.selected)
        inventory.choose(.all)
        enter(.picker,search:true)
        selectPickerDefault(index)
        sync()
    }
    func selectPickerDefault(_ index:Int){
        // Return on a fresh picker should not relocate an existing slot.
        if let preferred=inventory.app(at:index) ?? inventory.visible.first(where:{inventory.slot(of:$0.id)==nil}){
            inventory.select(preferred)
        }
    }
    func finishPicking(_ message:String?=nil){
        guard let saved=picker else{return}
        enter(saved.origin)
        restoreQuery(saved.query)
        inventory.choose(saved.group)
        if let app=saved.selected{inventory.select(app)}
        if surface == .wheel {wheelIndex=saved.slot}
        if let message{say(message)}
        sync()
    }
    func acceptApplication(_ app:LakeApp){
        guard surface == .picker else{onOpen?(app);return}
        guard let slot=picker?.slot else{return}
        let old=inventory.slot(of:app.id)
        let swap=inventory.app(at:slot) != nil
        guard inventory.assign(app,to:slot) else{say("这里找不到这个应用了，请重新选择。");return}
        if let old,old != slot,swap {finishPicking("第 \(old+1) 格和第 \(slot+1) 格已互换")}
        else{finishPicking("\(app.title) 已放到第 \(slot+1) 格")}
    }
    func pickerControls(_ set:(WorldHit,NSRect,String)->Void){
        guard let slot=picker?.slot else{return}
        if segments{segmentPickerControls(slot,set);return}
        set(.back,.init(x:873,y:146,width:38,height:38),"取消添加  Esc")
        let search=WorldPicker.search
        if !inventory.query.isEmpty{set(.clear,.init(x:search.maxX-33,y:search.minY+4,width:30,height:30),"清除搜索")}
        for (i,app) in inventory.visible.enumerated(){
            let r=NSRect(x:368+CGFloat(i%2)*277,y:265+CGFloat(i/2)*58,width:267,height:53)
            let other=inventory.slot(of:app.id)
            let swap=other != nil && other != slot && inventory.app(at:slot) != nil
            let action=swap ? "与第 \(other!+1) 格互换":"将"+app.title+"放到第 \(slot+1) 格"
            set(.app(i),r,swap ? app.title+" · "+action:action)
        }
        if inventory.page>0 {set(.previousPage,.init(x:769,y:562,width:35,height:35),"上一页")}
        if inventory.page+1<inventory.pages {set(.nextPage,.init(x:876,y:562,width:35,height:35),"下一页")}
        if inventory.app(at:slot) != nil {set(.clearSlot,.init(x:368,y:609,width:129,height:41),"清空第 \(slot+1) 格")}
        if let chosen=inventory.selected {set(.launch,.init(x:696,y:609,width:216,height:41),"选择"+chosen.title+"  ↩")}
    }
}
