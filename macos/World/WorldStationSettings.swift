import AppKit

enum StationTab:Int,CaseIterable {
    case scene,wheel,keys
    var name:String {
        switch self {
        case .scene:return "场景显示"
        case .wheel:return "快捷轮盘"
        case .keys:return "按键说明"
        }
    }
}

struct StationSettings {
    let panel,rail,body:NSRect
    init(_ area:NSRect){
        let w=min(1430,area.width*0.91)
        panel = .init(x:area.midX-w/2,y:88,width:w,height:620)
        rail = .init(x:panel.minX,y:panel.minY,width:w*0.167,height:panel.height)
        body = .init(x:rail.maxX+16,y:rail.minY,width:panel.maxX-rail.maxX-16,height:panel.height)
    }
    func tab(_ page:StationTab)->NSRect {
        .init(x:rail.minX+7,y:rail.minY+35+CGFloat(page.rawValue)*67,width:rail.width-14,height:62)
    }
    func row(_ i:Int)->NSRect {
        .init(x:body.minX+29,y:body.minY+68+CGFloat(i)*65,width:body.width-58,height:54)
    }
    func setting(_ i:Int)->NSRect {
        row(i).offsetBy(dx:0,dy:i<2 ? 0:66)
    }
}

extension WorldCanvas {
    var console:StationSettings{StationSettings(visibleBoard)}
    func consoleControls(_ set:(WorldHit,NSRect,String)->Void) {
        let area=console
        set(.back,.init(x:area.rail.minX,y:20,width:64,height:43),"返回主菜单  Esc")
        set(.close,.init(x:area.panel.maxX-199,y:728,width:199,height:43),"回到桌面  ⌘W")
        for page in StationTab.allCases {
            set(.consoleTab(page),area.tab(page),page.name+(page==stationTab ? "，已选":""))
        }
        switch stationTab {
        case .scene:
            let row=area.setting(0),sizes=area.setting(1)
            let times=[nil]+theme.phases as [WorldPhase?]
            for (i,p) in times.enumerated(){
                let x=row.maxX-14-CGFloat(times.count-i)*49
                set(.phase(p),.init(x:x,y:row.midY-20,width:41,height:40),p?.title ?? "跟随本地时间")
            }
            for (i,size) in WorldHUDSize.allCases.enumerated(){
                set(.hud(size),.init(x:sizes.maxX-285+CGFloat(i)*89,y:sizes.midY-19,width:85,height:38),"界面大小 · "+size.label)
            }
            for (i,opt) in sceneOptions.enumerated(){
                set(opt.hit,area.setting(i+2),opt.title+(opt.on ? "，已开启":"，已关闭"))
            }
        case .wheel:
            for i in 0..<WorldInventory.slots{
                let name=inventory.app(at:i)?.title ?? "空位"
                set(.targetSlot(i),area.row(i),"编辑第 \(i+1) 格 · "+name+"  ⌘\(i+1)")
            }
        case .keys:break
        }
    }
}

extension WorldPaint {
    func drawConsole(_ view:WorldCanvas){
        let area=view.console,rail=area.rail,body=area.body
        let panel=lakeColor(0x09090A,0.97),rim=lakeColor(0x3A3A3E),row=lakeColor(0x2B2B2D)
        carbon.setFill();view.paintBoard.fill()
        let overlay=theme.recipe?.image("launcher","overlay",phase)
        image(overlay ?? theme.picture(phase),view.paintBoard,overlay==nil ? 0.12:0.36,cover:true)
        stationReturn(view,.back)
        let heading=NSRect(x:rail.minX+84,y:21,width:428,height:40)
        box(heading,panel,rim,width:2,round:20)
        symbol("house.fill",.init(x:heading.minX+13,y:heading.minY,width:30,height:40),16,chalk,.bold)
        label(theme.name,.init(x:heading.minX+56,y:heading.minY,width:352,height:40),16,chalk,.heavy,.left)
        for r in [rail,body]{box(r,panel,rim,width:2,round:21)}
        for page in StationTab.allCases{
            let r=area.tab(page),active=page==view.stationTab,hot=view.highlighted == .consoleTab(page)
            box(r,active ? marker:hot ? rim:panel,round:6)
            label(page.name,r,17,active ? carbon:chalk,.heavy)
        }
        let bottom=NSRect(x:rail.minX+7,y:rail.maxY-58,width:rail.width-14,height:44)
        stencil("CH. "+view.channel,bottom,16,dust)
        func section(_ title:String,_ index:Int){
            let ref=area.row(index)
            label(title,.init(x:ref.minX+4,y:ref.minY-48,width:ref.width,height:40),15,dust,.bold,.left)
        }
        func lineItem(_ r:NSRect,_ title:String,hot:Bool=false){
            box(r,row,hot ? marker:nil,width:2,round:r.height/2)
            label(title,r.insetBy(dx:24,dy:0),16,chalk,.heavy,.left)
        }
        func reading(_ title:String,_ r:NSRect,_ active:Bool=false){
            let pill=NSRect(x:r.maxX-196,y:r.minY+5,width:190,height:r.height-10)
            box(pill,.black,rim,round:pill.height/2)
            label(title,pill.insetBy(dx:14,dy:0),15,active ? marker:chalk,.heavy)
        }
        switch view.stationTab {
        case .scene:
            section("画面",0)
            lineItem(area.setting(0),"场景时段")
            lineItem(area.setting(1),"界面大小")
            stationTimes(view)
            for value in WorldHUDSize.allCases{
                let r=view.position(.hud(value)),active=value==view.inventory.hudSize
                box(r,active ? marker:.black,view.highlighted == .hud(value) ? chalk:nil,round:r.height/2)
                label(value.label,r,14,active ? carbon:chalk,.heavy)
            }
            section("切到应用后",3)
            for (i,opt) in view.sceneOptions.enumerated(){
                let r=area.setting(i+2)
                lineItem(r,opt.title,hot:view.highlighted==opt.hit)
                reading(opt.on ? "开启":"关闭",r,opt.on)
            }
        case .wheel:
            section("点一行选择应用，前四格也会出现在场景里",0)
            for i in 0..<WorldInventory.slots{
                let app=view.inventory.app(at:i),r=area.row(i)
                lineItem(r,"第 \(i+1) 格",hot:view.highlighted == .targetSlot(i))
                let icon=NSRect(x:r.minX+141,y:r.midY-21,width:42,height:42)
                if let app{item(app,in:icon,view:view)}else{symbol("plus",icon,17,dust,.heavy)}
                label(app?.title ?? "空位",.init(x:icon.maxX+9,y:r.minY,width:r.width-403,height:r.height),16,chalk,.heavy,.left)
                reading((app==nil ? "添加":"更换")+"    ⌘\(i+1)",r)
            }
        case .keys:
            section("在场景里使用",0)
            let commands=[("主菜单","Esc"),(view.storage ? "应用仓库":"应用图鉴","B"),("快捷轮盘","Tab"),
                          ("场景地图","M"),("查找应用","⌘F"),("隐藏或显示界面","H"),("使用选中的物件","F  /  回车"),("打开快捷应用","1–8")]
            for (i,command) in commands.enumerated(){
                let r=area.row(i)
                lineItem(r,command.0)
                reading(command.1,r)
            }
        }
        stationButton(view,.close,"rectangle.portrait.and.arrow.right","回到桌面  ⌘W")
        label("↑ ↓ 切换分类      Esc 返回",.init(x:rail.minX,y:728,width:460,height:43),14,chalk,.heavy,.left)
    }
}
