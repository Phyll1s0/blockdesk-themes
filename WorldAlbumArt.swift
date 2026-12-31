import AppKit

extension WorldPaint {
    private var albumSlate:NSColor {
        lakeColor(0x273044).blended(withFraction:0.30,of:menuInk) ?? menuInk
    }
    private func itemHue(_ app:LakeApp)->NSColor{
        let hue:NSColor
        switch WorldGroup.category(app) {
        case .chat:hue=lakeColor(0x348F85)
        case .create:hue=lakeColor(0x7662A4)
        default:hue=lakeColor(0x3C77A4)
        }
        let favorite=app.pinned ? menuGold:hue
        return favorite.blended(withFraction:app.pinned ? 0.35:0.18,of:app.pinned ? lakeColor(0xAC5F2D):menuBlue) ?? hue
    }
    private func fieldColor(_ hue:NSColor,in r:NSRect,highlighted:Bool) {
        let bg=hue.blended(withFraction:0.62,of:albumSlate) ?? hue
        let end=hue.blended(withFraction:highlighted ? 0.22:0.09,of:menuPaper) ?? hue
        NSGradient(starting:bg,ending:end)?.draw(in:r,angle:68)
    }
    private func albumTile(_ view:WorldCanvas,_ app:LakeApp,_ i:Int){
        let r=view.position(.app(i))
        let chosen=view.inventory.selectedID==app.id
        let hot=view.highlighted == .app(i)
        let p=NSBezierPath(roundedRect:r,xRadius:4,yRadius:4)
        let foot=NSRect(x:r.minX,y:r.maxY-22,width:r.width,height:22)
        if chosen{
            let border=NSBezierPath(roundedRect:r.insetBy(dx:-2.2,dy:-2.2),xRadius:6,yRadius:6)
            lakeShadow(8,0,menuPaper.withAlphaComponent(0.7)){lakeStroke(border,ivory,2.3)}
        }
        NSGraphicsContext.saveGraphicsState()
        p.addClip()
        fieldColor(itemHue(app),in:r,highlighted:chosen)
        let shine=NSBezierPath(ovalIn:.init(x:r.midX-62,y:r.minY+30,width:124,height:106))
        lakeStroke(shine,ivory.withAlphaComponent(0.11),1.1)
        (chosen ? menuGold:menuPaper).setFill();foot.fill()
        NSGraphicsContext.restoreGraphicsState()
        lakeStroke(p,chosen ? ivory:menuPaper.withAlphaComponent(0.40),0.65)
        let grow=hot && body.motion != "none" && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let d:CGFloat=grow ? 61:56
        item(app,in:.init(x:r.midX-d/2,y:r.minY+34-d/2,width:d,height:d),view:view)
        if let n=view.inventory.slot(of:app.id){
            disk(r.minX+9,r.minY+10,7.6,menuInk,menuGold,0.9)
            label(String(n+1),.init(x:r.minX+2,y:r.minY+2,width:14,height:16),10,menuPaper,.bold)
        }
        if app.isRunning{disk(r.maxX-8,r.minY+9,3.6,lakeColor(0x8AF6C6),menuInk,1)}
        label(app.title,foot.insetBy(dx:3,dy:0),12.5,albumSlate,.semibold)
    }
    private func albumDetail(_ view:WorldCanvas){
        let plate=NSRect(x:840,y:119,width:376,height:509)
        let ink=albumSlate,hair=ink.withAlphaComponent(0.19)
        lakeShadow(15,-4,skyInk.withAlphaComponent(0.31)){box(plate,menuPaper,menuGold,round:3)}
        guard let app=view.inventory.selected else{
            let empty=view.inventory.query.isEmpty ? "这个分类还没有应用":"找不到匹配的应用"
            symbol("magnifyingglass",.init(x:883,y:281,width:287,height:72),51,menuBlue)
            label(empty,.init(x:858,y:367,width:334,height:41),20,ink,.bold,title:true)
            label(view.inventory.query.isEmpty ? "到「全部」里看看。":"试试中英文名，或按 Esc 清空。",
                  .init(x:858,y:413,width:334,height:25),14,ink)
            return
        }
        let head=NSRect(x:plate.minX,y:plate.minY,width:plate.width,height:205)
        let hue=itemHue(app)
        fieldColor(hue,in:head,highlighted:false)
        let band=NSRect(x:head.minX,y:head.minY+11,width:head.width,height:44)
        (hue.blended(withFraction:0.42,of:ink) ?? hue).setFill();band.fill()
        for d in [CGFloat(-1),1] {jewel(band.midX+d*177,band.midY,3,menuGold)}
        label(app.title,band.insetBy(dx:22,dy:0),22,ivory,.bold,.left,title:true,kern:0.3)
        let category=WorldGroup.category(app)
        let right=NSPoint(x:head.maxX-84,y:head.minY+130)
        for radius in [CGFloat(60),66] {disk(right.x,right.y,radius,.clear,ivory.withAlphaComponent(0.22),1.1)}
        item(app,in:.init(x:right.x-53,y:right.y-53,width:106,height:106),view:view)
        let slot=view.inventory.slot(of:app.id)
        shadow(0.45,blur:3){
            symbol(category.symbol,.init(x:861,y:193,width:20,height:27),14,ivory)
            label(category.rawValue+"应用",.init(x:890,y:192,width:160,height:30),15,ivory,.medium,.left)
            label(app.isRunning ? "运行中":"未打开",.init(x:861,y:232,width:172,height:44),25,ivory,.bold,.left,title:true,kern:1)
            label(slot.map{"快捷键  ⌘\($0+1)"} ?? "尚未加入轮盘",.init(x:862,y:277,width:188,height:31),13.5,ivory,.semibold,.left)
        }
        let records=[
            ("circle.grid.3x3.fill","快捷轮盘",slot.map{"第 \($0+1) 格"} ?? "未加入"),
            ("sidebar.right","右侧常用栏",(slot ?? 9)<4 ? (view.inventory.showsSideRail ? "场景与其他应用":"只在场景中"):"未加入"),
            ("dock.rectangle","Dock",app.pinned ? "已固定":"未固定")
        ]
        for (i,row) in records.enumerated(){
            let y=CGFloat(343+46*i)
            symbol(row.0,.init(x:865,y:y,width:23,height:41),15,menuBlue,.semibold)
            label(row.1,.init(x:901,y:y,width:119,height:41),15,ink,.bold,.left)
            label(row.2,.init(x:1020,y:y,width:170,height:41),14,ink,.medium,.right)
            line(865,y+43,1189,y+43,hair)
        }
        label("前四格显示在场景右侧。轮盘和 Dock 分开保存。",.init(x:866,y:491,width:324,height:39),12.3,ink.withAlphaComponent(0.80),.medium,.left)
        let launch=view.position(.launch),star=view.position(.star)
        box(launch,view.highlighted == .launch ? menuBlue:ink,round:24)
        label(app.isRunning ? "切换到应用":"打开应用",launch,16,ivory,.bold,kern:1)
        symbol("arrow.up.right",.init(x:launch.maxX-47,y:launch.minY,width:31,height:launch.height),15,menuGold,.bold)
        disk(star.midX,star.midY,24,view.highlighted == .star ? menuBlue:ink)
        symbol(slot != nil ? "star.fill":"star",star,19,menuGold,.semibold)
    }
}

extension WorldPaint{
    func drawAlbum(_ view:WorldCanvas){
        let area=view.visibleBoard,inv=view.inventory,ink=albumSlate
        image(theme.picture(phase),view.sceneImageFrame,stretch:true)
        let themeTint=ink.blended(withFraction:0.21,of:menuBlue) ?? ink
        themeTint.withAlphaComponent(phase.dark ? 0.64:0.71).setFill();area.fill()
        wash(area,color:skyInk,from:.init(x:0,y:area.maxY),to:.init(x:0,y:area.maxY-213),
             alpha:[0.94,0.50,0],stops:[0,0.55,1])
        let bar=NSRect(x:area.minX,y:area.minY,width:area.width,height:78-area.minY)
        ink.withAlphaComponent(0.85).setFill();bar.fill()
        line(area.minX,78,area.maxX,78,ivory.withAlphaComponent(0.22))
        if let img=skin.layer("mark") ?? skin.layer("grid"){
            image(img,.init(x:43,y:18,width:45,height:45))
        }else{symbol("books.vertical.fill",.init(x:43,y:18,width:45,height:45),27,menuGold)}
        label("应用图鉴",.init(x:98,y:10,width:132,height:33),20,menuGold,.bold,.left,title:true,kern:1.3)
        label(theme.name,.init(x:98,y:42,width:153,height:23),12.7,ivory,.medium,.left)
        symbol("chevron.down",.init(x:247,y:39,width:22,height:28),10,view.highlighted == .themes ? menuGold:ivory,.bold)
        for g in WorldGroup.allCases{
            let r=view.position(.group(g)),selected=g==inv.group
            let hot=view.highlighted == .group(g)
            let c=selected ? menuGold:hot ? ivory:menuPaper.withAlphaComponent(0.81)
            if selected{disk(r.midX,r.midY-12,17,ivory)}
            symbol(g == .live ? "play.fill":g.symbol,.init(x:r.minX,y:r.minY+2,width:r.width,height:34),
                   selected ? 16:18,selected ? ink:c,.semibold)
            label(g.rawValue,.init(x:r.minX,y:r.maxY-26,width:r.width,height:24),12.5,c,.semibold)
            if selected {line(r.midX-27,76,r.midX+27,76,menuGold,2);jewel(r.midX,76,3.7,menuGold)}
        }
        for phase in [nil]+theme.phases{
            let r=view.position(.phase(phase)),active=phase==view.phaseOverride
            if active{disk(r.midX,r.midY,16,menuGold)}
            symbol(phase?.icon ?? "clock.arrow.circlepath",r,16,active ? ink:view.highlighted == .phase(phase) ? menuGold:menuPaper)
        }
        let scene=view.position(.scene)
        box(scene,view.highlighted == .scene ? menuGold:menuPaper,round:21)
        symbol("safari",.init(x:scene.minX+9,y:scene.minY,width:21,height:scene.height),15,ink)
        label(view.returnToScene ? "回到场景":"进入场景",scene.offsetBy(dx:10,dy:0),14,ink,.semibold)
        let close=view.position(.close)
        disk(close.midX,close.midY,16,view.highlighted == .close ? menuGold:menuPaper)
        symbol("xmark",close,13,ink,.heavy)
        let title=inv.query.isEmpty ? inv.group.rawValue+"应用":"搜索结果"
        label(title+"    \(inv.matches.count)",.init(x:49,y:88,width:239,height:36),15,ivory,.bold,.left)
        let search=WorldAlbum.search
        box(search,skyInk.withAlphaComponent(0.48),ivory.withAlphaComponent(0.41),round:18)
        symbol("magnifyingglass",.init(x:search.minX+9,y:search.minY,width:20,height:search.height),14,ivory)
        if !inv.query.isEmpty{symbol("xmark.circle.fill",view.position(.clear),14,ivory)}
        for (i,app) in inv.visible.enumerated(){albumTile(view,app,i)}
        if inv.visible.isEmpty{
            symbol("shippingbox",.init(x:371,y:287,width:119,height:94),66,menuPaper)
            label("暂无应用",.init(x:174,y:384,width:510,height:39),18,ivory,.semibold)
        }
        albumDetail(view)
        for (hit,sym) in [(WorldHit.previousPage,"chevron.left"),(.nextPage,"chevron.right"),(.previousWorld,"arrow.left"),(.nextWorld,"arrow.right")]{
            let r=view.position(hit)
            if r.isEmpty{continue}
            let hot=view.highlighted==hit
            disk(r.midX,r.midY,16,hot ? menuGold:skyInk.withAlphaComponent(0.46),menuPaper.withAlphaComponent(0.58))
            symbol(sym,r,12,hot ? ink:ivory,.bold)
        }
        label("快捷轮盘   \(inv.favorites.count) / 8",.init(x:50,y:638,width:260,height:32),14,menuGold,.semibold,.left)
        label("\(inv.page+1)   /   \(inv.pages)",.init(x:370,y:635,width:108,height:37),14,ivory,.semibold)
        label("点 ＋ 添加   ·   右键切换常用",.init(x:550,y:638,width:260,height:32),13.5,menuPaper,.medium,.right)
        line(48,676,1226,676,ivory.withAlphaComponent(0.32))
        let rack=NSRect(x:44,y:688,width:614,height:81)
        box(rack,skyInk.withAlphaComponent(0.56),menuGold.withAlphaComponent(0.59),round:7)
        if let pic=skin.layer("dock"){image(pic,rack,0.63,stretch:true)}
        for i in 0..<WorldInventory.slots{
            let r=view.position(.quick(i)),active=view.highlighted == .quick(i)
            if active {box(r,menuGold.withAlphaComponent(0.21),menuGold,round:5)}
            if let a=inv.app(at:i){item(a,in:r.insetBy(dx:6,dy:6),view:view)}
            else{
                box(r.insetBy(dx:4,dy:4),menuPaper.withAlphaComponent(0.04),ivory.withAlphaComponent(0.28),round:6)
                symbol("plus",r,15,ivory)
            }
            disk(r.minX+4,r.maxY-4,8,ink,menuGold,0.7)
            label("\(i+1)",.init(x:r.minX-3,y:r.maxY-12,width:14,height:16),10,ivory,.bold)
        }
        symbol("square.stack.3d.up",.init(x:727,y:706,width:35,height:48),15,menuGold)
        let scope=view.position(.scope)
        let range=view.packageAvailable ? "包内有 \(view.packageComponents.count) 项":"查看切换范围"
        label("主题组件",.init(x:scope.minX+8,y:scope.minY+6,width:151,height:25),16,view.highlighted == .scope ? ivory:menuGold,.bold,.left)
        label(range,.init(x:scope.minX+8,y:scope.minY+31,width:149,height:25),13,ivory,.medium,.left)
        symbol("chevron.right",.init(x:scope.maxX-35,y:scope.minY,width:23,height:scope.height),14,menuGold,.bold)
        let hit:WorldHit=view.position(.apply).isEmpty ? (view.position(.undo).isEmpty ? .review:.undo):.apply
        let button=view.position(hit)
        if !button.isEmpty{
            box(button,view.highlighted==hit ? menuGold:menuPaper,round:22)
            label(hit == .apply ? "仅换桌面":hit == .undo ? "撤销切换":"选择组件…",button,15,ink,.bold)
        }else{label(view.applied ? "当前桌面":"预览中",.init(x:1049,y:706,width:175,height:44),15,menuPaper)}
    }
}
