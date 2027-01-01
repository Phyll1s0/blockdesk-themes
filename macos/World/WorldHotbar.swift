import AppKit

/// Uses portable v4 style values. A client that doesn't understand this
/// combination still has a working desktop and its ordinary app inventory.
extension WorldTheme {
    func hasHotbar(_ phase:WorldPhase)->Bool {
        guard let recipe,recipe.layout==nil,recipe.interface==nil else{return false}
        let launcher=recipe.style("launcher",phase)
        return launcher.shape=="pixel" && launcher.font=="pixel" && launcher.layout=="bottom"
    }
}

enum HotbarGrid {
    static let columns=9, rows=3, capacity=columns*rows
    static let panel=NSRect(x:273,y:53,width:734,height:694)
    static let search=NSRect(x:689,y:92,width:242,height:40)
    static let menu=NSRect(x:398,y:105,width:484,height:580)
    static let paper=lakeColor(0xC9C8C2)
    static let ink=lakeColor(0x282928)
    static func slot(_ i:Int)->NSRect{
        .init(x:298+CGFloat(i%columns)*76,y:263+CGFloat(i/columns)*76,width:76,height:76)
    }
    static func favorite(_ i:Int)->NSRect{slot(i).offsetBy(dx:0,dy:270)}
    static func order(_ i:Int)->NSRect{.init(x:727+CGFloat(i)*64,y:210,width:63,height:34)}
}

extension WorldCanvas {
    var hotbar:Bool{theme.hasHotbar(phase)}
    var showsHotbarBag:Bool{surface == .inventory && hotbar}

    /// The ninth cell is a real button, separate from the eight stored app slots.
    func hotbarControls(_ set:(WorldHit,NSRect,String)->Void){
        let area=visibleBoard
        let k=min(1,max(0.70,hudScale))
        let side=(66*k).rounded()
        let bottom=area.maxY-(desktopLayer ? desktopBottomInset/max(0.01,scale):0)-20*k
        let x=(area.midX-4.5*side).rounded(),y=(bottom-side).rounded()
        for n in 0..<9 {
            let slot=NSRect(x:x+CGFloat(n)*side,y:y,width:side,height:side)
            if n==8{set(.book,slot,"应用背包  E / B / 9")}
            else {
                let name=inventory.app(at:n).map{"打开"+$0.title+"，右键换应用"} ?? "添加应用"
                set(.quick(n),slot,"第 \(n+1) 格 · "+name)
            }
        }
        let dx=area.minX+20,dy=area.minY+20
        set(.menu,.init(x:dx,y:dy,width:44,height:42),"主菜单  Esc")
        set(.atlas,.init(x:dx+49,y:dy,width:44,height:42),"地图  M")
        set(.scenery,.init(x:area.maxX-64,y:dy,width:44,height:42),"隐藏界面  H")
        set(.wheel,.init(x:area.maxX-113,y:dy,width:44,height:42),"快捷轮盘  Tab")
        if canApply && !applied && theme.file != nil && theme.supported {
            set(.apply,.init(x:area.midX-98,y:dy,width:196,height:42),switchTitle)
        }else if canUndo {set(.undo,.init(x:area.midX-98,y:dy,width:196,height:42),"撤销切换")}
    }

    var hotbarMenu:[(key:WorldHit,rect:NSRect,label:String)] {
        let x:CGFloat=418,width:CGFloat=444
        func row(_ i:Int,_ col:Int?=nil)->NSRect{
            let left=x+(col==1 ? 227:0)
            return .init(x:left,y:203+CGFloat(i)*57,width:col == nil ? width:217,height:49)
        }
        return [(.scene,row(0),"回到场景"),(.book,row(1,0),"应用背包"),(.atlas,row(1,1),"场景地图"),
                (.editWheel,row(2,0),"编辑快捷栏"),(.profile,row(2,1),"场景设置"),
                (.themes,row(4,0),"切换主题"),(.scope,row(4,1),"主题组件"),
                (.close,row(5),"回到桌面")]
    }
    func hotbarMenuControls(_ set:(WorldHit,NSRect,String)->Void){
        for entry in hotbarMenu {set(entry.key,entry.rect,entry.label)}
        for (i,p) in ([nil]+theme.phases).enumerated() {
            set(.phase(p),.init(x:418+CGFloat(i)*91,y:378,width:80,height:41),p?.title ?? "按本地时间换景")
        }
    }
    func hotbarBagControls(_ set:(WorldHit,NSRect,String)->Void){
        set(.scene,.init(x:942,y:92,width:40,height:40),"回到场景  Esc")
        for (i,g) in WorldGroup.allCases.enumerated(){
            set(.group(g),.init(x:298+CGFloat(i)*70,y:209,width:68,height:36),g.rawValue)
        }
        if !inventory.query.isEmpty {set(.clear,.init(x:searchRect.maxX-32,y:searchRect.minY+4,width:30,height:31),"清除搜索")}
        for (i,a) in inventory.visible.enumerated(){
            set(.app(i),HotbarGrid.slot(i),"打开"+a.title+"，右键切换快捷栏")
        }
        for i in 0..<WorldInventory.slots {
            let label=inventory.app(at:i).map{"打开"+$0.title+"，右键换应用"} ?? "给第 \(i+1) 格添加应用"
            set(.quick(i),HotbarGrid.favorite(i),label)
        }
        set(.wheel,HotbarGrid.favorite(8),"快捷轮盘  Tab")
        if inventory.page>0 {set(.previousPage,.init(x:181,y:343,width:61,height:68),"上一页")}
        if inventory.page+1<inventory.pages {set(.nextPage,.init(x:1038,y:343,width:61,height:68),"下一页")}
        if let selected=inventory.selected{
            set(.launch,.init(x:688,y:149,width:196,height:38),"打开"+selected.title)
            set(.star,.init(x:895,y:149,width:87,height:38),inventory.slot(of:selected.id)==nil ? "加入快捷栏":"移出快捷栏")
        }
        set(.previousWorld,.init(x:298,y:680,width:42,height:40),"上一个主题")
        set(.themes,.init(x:345,y:680,width:195,height:40),"切换主题，当前是"+theme.name)
        set(.nextWorld,.init(x:545,y:680,width:42,height:40),"下一个主题")
        set(.scope,.init(x:620,y:680,width:164,height:40),"主题组件")
        let action=NSRect(x:791,y:680,width:191,height:40)
        if canApply && !applied && theme.file != nil && theme.supported {set(.apply,action,switchTitle)}
        else if canUndo{set(.undo,action,"撤销切换")}
        else if canReview && packageAvailable{set(.review,action,"选择主题组件")}
        else{set(.menu,action,"主菜单")}
    }
}
