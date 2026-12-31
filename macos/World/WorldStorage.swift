import AppKit

/// Fixed logical units; the canvas maps these to the current screen and safe area.
enum WorldStorage {
    static let search=NSRect(x:604,y:90,width:273,height:38)
    static let detail=NSRect(x:906,y:150,width:330,height:519)
    static let rail=NSRect(x:35,y:149,width:64,height:521)
    static let grid=NSRect(x:123,y:150,width:754,height:519)
    static func tile(_ i:Int,_ spacing:CGFloat)->NSRect {
        let gap=max(8,min(16,spacing))
        let w=(grid.width-7*gap)/8
        let h=(grid.height-4*gap)/5
        return .init(x:grid.minX+CGFloat(i%8)*(w+gap),y:grid.minY+CGFloat(i/8)*(h+gap),width:w,height:h)
    }
}

extension WorldCanvas {
    var showsStorage:Bool {surface == .inventory && storage}
    func storageControls(_ set:(WorldHit,NSRect,String)->Void){
        set(.scene,.init(x:32,y:17,width:60,height:40),"回到场景")
        set(.previousWorld,.init(x:106,y:19,width:36,height:36),"上一个主题")
        set(.themes,.init(x:144,y:17,width:213,height:40),"切换主题，当前是"+theme.name)
        set(.nextWorld,.init(x:359,y:19,width:36,height:36),"下一个主题")
        if theme.recipe?.layout != nil{set(.layout,.init(x:416,y:17,width:114,height:40),"专属布局")}
        set(.scope,.init(x:1064,y:17,width:126,height:40),"查看主题联动范围")
        set(.close,.init(x:1205,y:17,width:40,height:40),"回到桌面  ⌘W")
        for (i,p) in ([nil]+theme.phases as [WorldPhase?]).enumerated(){
            set(.phase(p),.init(x:838+CGFloat(i)*43,y:18,width:38,height:38),p?.title ?? "自动换景")
        }
        for (i,g) in WorldGroup.allCases.enumerated(){
            set(.group(g),.init(x:39,y:165+CGFloat(i)*84,width:56,height:67),g.rawValue)
        }
        if !inventory.query.isEmpty{set(.clear,.init(x:searchRect.maxX-34,y:searchRect.minY+4,width:29,height:29),"清除搜索")}
        for (i,a) in inventory.visible.enumerated(){
            set(.app(i),WorldStorage.tile(i,iconSpacing),"打开"+a.title+"，右键切换常用")
        }
        if inventory.page>0 {set(.previousPage,.init(x:447,y:718,width:43,height:43),"上一页")}
        if inventory.page+1<inventory.pages {set(.nextPage,.init(x:574,y:718,width:43,height:43),"下一页")}
        if let app=inventory.selected{
            set(.launch,.init(x:1074,y:715,width:162,height:49),app.isRunning ? "切换到"+app.title:"打开"+app.title)
            set(.star,.init(x:906,y:715,width:154,height:49),inventory.slot(of:app.id) == nil ? "加入常用":"移出常用")
        }
        for i in 0..<WorldInventory.slots{
            let name=inventory.app(at:i).map{"打开"+$0.title+"  ⌘\(i+1) · 右键移出"} ?? "为第 \(i+1) 格选择应用"
            set(.quick(i),.init(x:922+CGFloat(i)*37.6,y:600,width:34,height:47),name)
        }
        let action=NSRect(x:715,y:717,width:162,height:45)
        if canApply && !applied && theme.file != nil && theme.supported {set(.apply,action,switchTitle)}
        else if canUndo{set(.undo,action,"撤销刚才的切换")}
        else if canReview && packageAvailable{set(.review,action,"选择主题组件")}
    }
}

extension WorldPaint {
    func storageTone(_ app:LakeApp,slot:Int?)->NSColor{
        if slot != nil{return lakeColor(0xFF9F2D)}
        if app.isRunning{return pilot}
        switch WorldGroup.category(app){
        case .chat:return lakeColor(0x62ECAA)
        case .create:return lakeColor(0xF445EA)
        default:return lakeColor(0x459BFF)
        }
    }

    private func storageCard(_ view:WorldCanvas,_ i:Int,_ cell:NSRect){
        let inv=view.inventory
        guard i<inv.visible.count else{
            box(cell,carbon.withAlphaComponent(0.73),lakeColor(0x323334),width:1.4,round:10)
            let x=cell.midX,y=cell.midY
            for d:CGFloat in [-18,18]{line(x-18,y-d,x+18,y+d,lakeColor(0x343538),4)}
            return
        }
        let app=inv.visible[i],slot=inv.slot(of:app.id)
        let selected=app.id==inv.selectedID
        let band=storageTone(app,slot:slot)
        let r=selected ? cell.insetBy(dx:-1,dy:-1):cell
        box(r,carbon,selected ? marker:lakeColor(0x55575B),width:selected ? 3.5:1.3,round:10)
        NSGraphicsContext.saveGraphicsState()
        path(r.insetBy(dx:1.5,dy:1.5),8).addClip()
        let face=NSRect(x:r.minX,y:r.minY,width:r.width,height:r.height-24)
        rubber.setFill();face.fill()
        wash(face,color:band,from:.init(x:face.minX,y:face.minY),to:.init(x:face.maxX,y:face.maxY),alpha:[0.0,0.21],stops:[0,1])
        hazard(.init(x:face.minX,y:face.minY,width:face.width,height:face.height),ink:carbon.withAlphaComponent(0.18),step:15)
        let slotBand=NSRect(x:face.minX,y:face.maxY-5,width:face.width,height:5)
        band.setFill();slotBand.fill()
        let foot=NSRect(x:r.minX,y:r.maxY-24,width:r.width,height:24)
        (selected ? marker:carbon).setFill();foot.fill()
        NSGraphicsContext.restoreGraphicsState()
        let side=min(face.width-6,face.height-3)
        item(app,in:.init(x:face.midX-side/2,y:face.minY,width:side,height:side),view:view)
        label(app.title,foot.insetBy(dx:4,dy:0),11.7,selected ? carbon:chalk,.bold)
        if let slot{
            let tag=NSRect(x:r.minX-1,y:r.minY-1,width:22,height:18)
            box(tag,marker,carbon,width:1.8,round:5)
            stencil("\(slot+1)",tag,12,carbon)
        }
        if app.isRunning{disk(r.maxX-8,r.minY+8,5,pilot,carbon,1.5)}
    }

    private func storageInfo(_ view:WorldCanvas){
        let r=WorldStorage.detail,inv=view.inventory
        box(r,carbon,lakeColor(0x414246),width:2,round:18)
        if let app=inv.selected{
            let slot=inv.slot(of:app.id)
            let tint=storageTone(app,slot:slot)
            let hero=NSRect(x:r.minX+5,y:r.minY+5,width:r.width-10,height:204)
            NSGraphicsContext.saveGraphicsState()
            path(hero,13).addClip()
            rubber.setFill();hero.fill()
            slash(.init(x:r.midX-35,y:hero.minY,width:240,height:hero.height),tint.withAlphaComponent(0.19),tilt:95)
            screenDots(.init(x:r.midX+60,y:hero.minY,width:127,height:hero.height),spacing:7,color:carbon.withAlphaComponent(0.50))
            stencil(String(format:"%02d",inv.page*WorldAlbum.pageSize+(inv.visible.firstIndex(where:{$0.id==app.id}) ?? 0)+1),
                    .init(x:hero.minX-19,y:hero.minY-7,width:201,height:164),137,chalk.withAlphaComponent(0.052))
            NSGraphicsContext.restoreGraphicsState()
            item(app,in:.init(x:hero.maxX-158,y:hero.minY+4,width:150,height:150),view:view)
            let status=NSRect(x:r.minX+22,y:hero.minY+31,width:85,height:24)
            box(status,tint,round:12)
            label(WorldGroup.category(app).rawValue+"应用",status,12,carbon,.heavy)
            label(app.isRunning ? "运行中":"未打开",.init(x:r.minX+23,y:hero.minY+62,width:128,height:36),22,chalk,.heavy,.left)
            label(app.title,.init(x:r.minX+23,y:hero.maxY-53,width:r.width-46,height:40),23,chalk,.heavy,.left)
            let info=[
                ("快捷轮盘",slot.map{"第 \($0+1) 格"} ?? "未加入"),
                ("常用侧栏",slot.map{$0<4 ? (inv.showsSideRail ? "已加入":"仅在场景"):"未加入"} ?? "未加入"),
                ("Dock",app.pinned ? "已固定":app.isRunning ? "运行时显示":"未固定")]
            for (i,pair) in info.enumerated(){
                let line=NSRect(x:r.minX+17,y:r.minY+225+CGFloat(i)*39,width:r.width-34,height:33)
                box(line,rubber,round:8)
                let inside=line.insetBy(dx:14,dy:0)
                label(pair.0,inside,13,dust,.bold,.left)
                label(pair.1,inside,14,chalk,.heavy,.right)
            }
            let hint=slot != nil ? "右键移出，保留 Dock 中的固定位置。":
                inv.favoritesIDs.count==8 ? "轮盘已满。右键点击下方图标可移出。":"按空格加入轮盘，前四格显示在右侧。"
            label(hint,.init(x:r.minX+22,y:494,width:r.width-44,height:40),12.5,dust,.medium,.left)
        }else{
            symbol("magnifyingglass",.init(x:r.midX-25,y:284,width:50,height:50),43,dust,.bold)
            label(inv.query.isEmpty ? "该分类暂无应用":"没找到这个应用",.init(x:r.minX,y:349,width:r.width,height:35),18,chalk,.heavy)
            label(inv.query.isEmpty ? "在左侧选择全部":"按 Esc 清空搜索",.init(x:r.minX,y:386,width:r.width,height:27),14,dust)
        }
        line(r.minX+17,545,r.maxX-17,545,rubber,2)
        let footer=NSRect(x:r.minX+21,y:554,width:r.width-42,height:37)
        label("快捷轮盘",footer,15,chalk,.heavy,.left)
        stencil("\(inv.favoritesIDs.count) / 8",footer,16,marker,.right)
        for i in 0..<8{
            let hit=WorldHit.quick(i),tile=view.position(hit)
            let hot=view.highlighted==hit
            box(tile,hot ? marker:rubber,round:6)
            let art=NSRect(x:tile.minX+1,y:tile.minY,width:32,height:32)
            if let app=inv.app(at:i){item(app,in:art,view:view)}
            else{symbol("plus",art,14,hot ? carbon:dust,.bold)}
            stencil("\(i+1)",.init(x:tile.minX,y:tile.maxY-16,width:tile.width,height:14),11,hot ? carbon:dust)
        }
    }
}

extension WorldPaint{
    func drawStorage(_ view:WorldCanvas){
        let area=view.paintBoard,inv=view.inventory
        let art=theme.recipe?.image("launcher","overlay",phase) ?? theme.picture(phase)
        carbon.setFill()
        area.fill()
        image(art,area,theme.recipe?.image("launcher","overlay",phase) == nil ? 0.15:0.30,cover:true)
        let stage=NSRect(x:area.minX,y:74,width:area.width,height:620)
        carbon.withAlphaComponent(0.78).setFill();stage.fill()
        let title=NSRect(x:area.minX,y:74,width:area.width,height:66)
        carbon.withAlphaComponent(0.82).setFill();title.fill()
        hazard(.init(x:area.minX,y:71,width:area.width,height:3),ink:chalk.withAlphaComponent(0.14))
        stationButton(view,.scene,"arrow.uturn.backward",highlight:exitInk)
        let themeKey=view.position(.themes)
        box(.init(x:104,y:17,width:294,height:40),carbon,lakeColor(0x393B3C),round:20)
        label(theme.name,themeKey,14,view.highlighted == .themes ? marker:chalk,.heavy)
        for (key,name) in [(WorldHit.previousWorld,"chevron.left"),(.nextWorld,"chevron.right")]{
            symbol(name,view.position(key),12,view.highlighted == key ? marker:chalk,.heavy)
        }
        stationButton(view,.layout,"rectangle.3.group.fill","专属布局")
        stationTimes(view)
        stationButton(view,.scope,"square.3.layers.3d","联动范围")
        stationButton(view,.close,"xmark",highlight:exitInk)
        let count=inv.matches.count
        let filter=inv.query.isEmpty ? (inv.group == .all ? "应用仓库":inv.group.rawValue):"搜索结果"
        label(filter,.init(x:41,y:86,width:122,height:45),23,chalk,.heavy,.left)
        stencil(String(format:"[ %02d / %02d ]",count,inv.apps.count),.init(x:166,y:86,width:122,height:45),16,dust,.left)
        stationSearch(view)
        let number=view.channel
        stencil("STORAGE",.init(x:924,y:85,width:173,height:47),29,chalk.withAlphaComponent(0.9),.left)
        hazard(.init(x:1087,y:103,width:84,height:12),ink:lakeColor(0x68686B),step:10)
        stencil(number,.init(x:1183,y:82,width:49,height:50),24,marker)
        box(WorldStorage.rail,carbon,lakeColor(0x383A3D),width:1.5,round:32)
        for g in WorldGroup.allCases {
            let hit=WorldHit.group(g),tile=view.position(hit)
            let chosen=inv.group==g,hot=view.highlighted==hit
            if hot || chosen{disk(tile.midX,tile.minY+23,chosen ? 26:22,chosen ? marker:chalk)}
            symbol(g.symbol,.init(x:tile.minX,y:tile.minY,width:tile.width,height:46),22,hot || chosen ? carbon:chalk,.bold)
            label(g.rawValue,.init(x:tile.minX,y:tile.minY+50,width:tile.width,height:20),11.5,chosen ? marker:chalk,.bold)
        }
        for i in 0..<WorldAlbum.pageSize{storageCard(view,i,WorldStorage.tile(i,view.iconSpacing))}
        storageInfo(view)
        let bottom=NSRect(x:area.minX,y:694,width:area.width,height:max(0,area.maxY-694))
        carbon.withAlphaComponent(0.57).setFill();bottom.fill()
        let tray=NSRect(x:34,y:717,width:333,height:44)
        box(tray,rubber,round:22)
        symbol("line.3.horizontal.decrease",.init(x:41,y:720,width:35,height:38),16,dust,.heavy)
        for order in WorldOrder.allCases{
            let hit=WorldHit.order(order),pill=view.position(hit)
            let selected=order==inv.order
            if selected{box(pill,marker,round:18)}
            label(order.label,pill,13.5,selected ? carbon:view.highlighted==hit ? marker:chalk,.heavy)
        }
        stationButton(view,.previousPage,"chevron.left")
        stationButton(view,.nextPage,"chevron.right")
        stencil("\(inv.page+1) / \(inv.pages)",.init(x:497,y:718,width:70,height:43),17,chalk)
        stationButton(view,.review,"slider.horizontal.3","选择组件")
        stationButton(view,.apply,"checkmark.circle",view.switchTitle)
        stationButton(view,.undo,"arrow.uturn.backward","撤销切换")
        if let app=inv.selected{
            let starred=inv.slot(of:app.id) != nil
            stationButton(view,.star,starred ? "star.fill":"star",starred ? "移出常用":"加入常用",highlight:marker)
            stationButton(view,.launch,"arrow.up.right",app.isRunning ? "切换到应用":"打开应用",primary:true)
        }
    }
}
