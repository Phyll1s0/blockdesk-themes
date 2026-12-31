import AppKit

/// Both native buttons and drawing use the same nine-column geometry. On
/// ultrawide monitors, cap the spread so the detail inspector stays in reach.
struct WorldStorage {
    static let columns=9, rows=4, pageSize=columns*rows
    let grid,detail,tabs,search:NSRect
    init(_ area:NSRect){
        let width=min(area.width,1510),left=area.midX-width*0.46,right=area.midX+width*0.476
        let detailWidth=width*0.25
        grid = .init(x:left,y:147,width:right-detailWidth-50-left,height:514)
        detail = .init(x:right-detailWidth,y:grid.minY,width:detailWidth,height:grid.height)
        tabs = .init(x:detail.minX-12,y:83,width:detail.width+12,height:52)
        search = .init(x:grid.maxX-263,y:84,width:263,height:38)
    }
    func tile(_ i:Int,_ spacing:CGFloat)->NSRect {
        let gap=max(9,min(16,spacing))
        let w=(grid.width-gap*CGFloat(Self.columns-1))/CGFloat(Self.columns)
        let h=(grid.height-3*gap)/4
        return .init(x:grid.minX+CGFloat(i%Self.columns)*(w+gap),y:grid.minY+CGFloat(i/Self.columns)*(h+gap),width:w,height:h)
    }
    func quick(_ i:Int)->NSRect{
        let pitch=(detail.width-24)/8
        return .init(x:detail.minX+13+CGFloat(i)*pitch,y:513,width:pitch-2,height:51)
    }
}

extension WorldCanvas {
    var showsStorage:Bool {surface == .inventory && storage}
    var store:WorldStorage { WorldStorage(visibleBoard) }
    func storageControls(_ set:(WorldHit,NSRect,String)->Void){
        let board=store,box=board.detail,x=board.grid.minX,y=box.minY
        let right=box.maxX
        set(.scene,.init(x:x-8,y:15,width:64,height:41),"回到场景  Esc")
        set(.previousWorld,.init(x:x+67,y:17,width:36,height:36),"上一个主题")
        set(.themes,.init(x:x+106,y:15,width:215,height:41),"切换主题，当前是"+theme.name)
        set(.nextWorld,.init(x:x+324,y:17,width:36,height:36),"下一个主题")
        if theme.recipe?.layout != nil{set(.layout,.init(x:x+378,y:15,width:112,height:41),"专属布局")}
        set(.scope,.init(x:right-177,y:15,width:121,height:41),"查看主题联动范围")
        set(.close,.init(x:right-41,y:15,width:41,height:41),"回到桌面  ⌘W")
        for (i,p) in ([nil]+theme.phases as [WorldPhase?]).enumerated(){
            set(.phase(p),.init(x:right-411+CGFloat(i)*43,y:16,width:38,height:38),p?.title ?? "自动换景")
        }
        let pitch=(board.tabs.width-16)/CGFloat(WorldGroup.allCases.count)
        for (i,g) in WorldGroup.allCases.enumerated(){
            set(.group(g),.init(x:board.tabs.minX+9+CGFloat(i)*pitch,y:board.tabs.minY,width:pitch-2,height:52),g.rawValue)
        }
        if !inventory.query.isEmpty{set(.clear,.init(x:board.search.maxX-34,y:board.search.minY+4,width:29,height:29),"清除搜索")}
        for (i,a) in inventory.visible.enumerated(){
            set(.app(i),board.tile(i,iconSpacing),"打开"+a.title+"，右键切换常用")
        }
        let center=board.grid.midX+30
        if inventory.page>0 {set(.previousPage,.init(x:center-99,y:691,width:43,height:43),"上一页")}
        if inventory.page+1<inventory.pages {set(.nextPage,.init(x:center+56,y:691,width:43,height:43),"下一页")}
        if let app=inventory.selected{
            set(.star,.init(x:box.minX+17,y:y+437,width:54,height:53),inventory.slot(of:app.id) == nil ? "加入常用":"移出常用")
            set(.launch,.init(x:box.minX+81,y:y+437,width:box.width-98,height:53),app.isRunning ? "切换到"+app.title:"打开"+app.title)
        }
        for i in 0..<WorldInventory.slots{
            let name=inventory.app(at:i).map{"打开"+$0.title+"  ⌘\(i+1) · 右键移出"} ?? "为第 \(i+1) 格选择应用"
            set(.quick(i),board.quick(i),name)
        }
        let action=NSRect(x:right-164,y:690,width:164,height:45)
        if canApply && !applied && theme.file != nil && theme.supported {set(.apply,action,switchTitle)}
        else if canUndo{set(.undo,action,"撤销刚才的切换")}
        else if canReview && packageAvailable{set(.review,action,"选择主题组件")}
    }
}

extension WorldPaint {
    func storageTone(_ app:LakeApp,slot:Int?)->NSColor{
        if slot != nil{return lakeColor(0xFFB025)}
        if app.isRunning{return pilot}
        switch WorldGroup.category(app){
        case .chat:return lakeColor(0x62ECAA)
        case .create:return lakeColor(0xD15EFF)
        default:return lakeColor(0x459BFF)
        }
    }

    private func storageCard(_ view:WorldCanvas,_ i:Int,_ cell:NSRect){
        let inv=view.inventory
        let side=min(cell.width,cell.height-22)
        let face=NSRect(x:cell.midX-side/2,y:cell.midY-side/2-10,width:side,height:side)
        guard inv.visible.indices.contains(i) else {
            box(face,carbon.withAlphaComponent(0.7),lakeColor(0x303033),width:2,round:10)
            let inset=face.insetBy(dx:15,dy:15)
            line(inset.minX,inset.minY,inset.maxX,inset.maxY,rubber,4)
            line(inset.minX,inset.maxY,inset.maxX,inset.minY,rubber,4)
            return
        }
        let app=inv.visible[i],slot=inv.slot(of:app.id),selected=app.id==inv.selectedID
        let band=storageTone(app,slot:slot)
        if selected{box(face.insetBy(dx:-2,dy:-2),carbon,marker,width:4,round:12)}
        box(face,carbon,lakeColor(selected ? 0x161616:0x48484B),width:2.4,round:10)
        NSGraphicsContext.saveGraphicsState()
        path(face.insetBy(dx:1,dy:1),9).addClip()
        wash(face,color:band,from:.init(x:0,y:face.midY-12),to:.init(x:0,y:face.maxY),alpha:[0,0.07,0.36],stops:[0,0.64,1])
        band.setFill()
        NSRect(x:face.minX,y:face.maxY-9,width:face.width,height:10).fill()
        NSGraphicsContext.restoreGraphicsState()
        let d=side*0.82
        item(app,in:.init(x:face.midX-d/2,y:face.midY-d/2-3,width:d,height:d),view:view)
        let foot=NSRect(x:cell.minX,y:face.maxY+4,width:cell.width,height:19)
        box(foot,.black,round:10)
        label(app.title,foot.insetBy(dx:4,dy:0),12.5,selected ? marker:chalk,.heavy)
        if let slot{
            disk(face.minX+8,face.minY+9,11,rubber,carbon,2)
            stencil("\(slot+1)",.init(x:face.minX-1,y:face.minY,width:18,height:18),13,chalk)
        }
        if app.isRunning{disk(face.maxX-7,face.minY+7,6,pilot,carbon,2)}
    }

    private func storageInfo(_ view:WorldCanvas){
        let r=view.store.detail,inv=view.inventory
        box(r,.black,lakeColor(0x3B3B3E),width:2.4,round:16)
        stencil("DETAIL",.init(x:r.minX+17,y:r.minY+3,width:112,height:26),13,dust,.left)
        let hero=NSRect(x:r.minX+2,y:r.minY+30,width:r.width-4,height:137)
        rubber.setFill();hero.fill()
        if let app=inv.selected{
            let slot=inv.slot(of:app.id)
            let tint=storageTone(app,slot:slot)
            let right=hero.maxX-109
            slash(.init(x:right-19,y:hero.minY,width:112,height:hero.height),tint.withAlphaComponent(0.13),tilt:36)
            item(app,in:.init(x:right,y:hero.minY+12,width:102,height:102),view:view)
            let text=NSRect(x:r.minX+15,y:hero.minY+8,width:hero.width-126,height:43)
            label(app.title,text,21,chalk,.heavy,.left)
            let tag=NSRect(x:text.minX,y:hero.minY+54,width:78,height:23)
            box(tag,tint,round:12)
            label(WorldGroup.category(app).rawValue+"应用",tag,12,carbon,.heavy)
            disk(text.minX+6,hero.maxY-27,5,app.isRunning ? pilot:dust,carbon,1)
            label(app.isRunning ? "运行中":"未打开",text.offsetBy(dx:17,dy:80),15,chalk,.heavy,.left)
            let info=[
                ("快捷轮盘",slot.map{"第 \($0+1) 格"} ?? "未加入"),
                ("常用栏",slot.map{$0<4 ? (inv.showsSideRail ? "场景与应用内":"仅在场景"):"未加入"} ?? "未加入"),
                ("Dock",app.pinned ? "已固定":app.isRunning ? "运行时显示":"未固定")]
            for (i,pair) in info.enumerated(){
                let row=NSRect(x:r.minX+15,y:r.minY+195+CGFloat(i)*40,width:r.width-30,height:31)
                box(row,lakeColor(0x19191B),round:16)
                let inside=row.insetBy(dx:13,dy:0)
                label(pair.0,inside,13.5,dust,.bold,.left)
                label(pair.1,inside,14.5,i==0 && slot != nil ? tint:chalk,.heavy,.right)
            }
            let starred=slot != nil
            stationButton(view,.star,starred ? "star.fill":"star",highlight:marker)
            stationButton(view,.launch,"arrow.up.right",app.isRunning ? "切换到应用":"打开应用")
        }else{
            symbol("magnifyingglass",hero,42,dust,.bold)
            label(inv.query.isEmpty ? "该分类暂无应用":"没找到这个应用",.init(x:r.minX,y:357,width:r.width,height:39),18,chalk,.heavy)
        }
        let title=NSRect(x:r.minX+19,y:475,width:r.width-38,height:31)
        label("快捷轮盘",title,14,chalk,.heavy,.left)
        stencil("\(inv.favoritesIDs.count) / 8",title,16,marker,.right)
        for i in 0..<8{
            let hit=WorldHit.quick(i),tile=view.position(hit)
            let hot=view.highlighted==hit
            box(tile,hot ? marker:rubber,round:7)
            let art=NSRect(x:tile.midX-17,y:tile.minY+1,width:34,height:34)
            if let app=inv.app(at:i){item(app,in:art,view:view)}
            else{symbol("plus",art,14,hot ? carbon:dust,.bold)}
            stencil("\(i+1)",.init(x:tile.minX,y:tile.maxY-16,width:tile.width,height:14),11,hot ? carbon:dust)
        }
    }
}

extension WorldPaint {
    func drawStorage(_ view:WorldCanvas){
        let area=view.paintBoard,inv=view.inventory,board=view.store
        let overlay=theme.recipe?.image("launcher","overlay",phase)
        carbon.setFill();area.fill()
        image(overlay ?? theme.picture(phase),area,overlay == nil ? 0.15:0.29,cover:true)
        let stage=NSRect(x:area.minX,y:69,width:area.width,height:612)
        carbon.withAlphaComponent(0.78).setFill();stage.fill()
        let title=NSRect(x:area.minX,y:69,width:area.width,height:52)
        NSColor.black.withAlphaComponent(0.8).setFill();title.fill()
        line(area.minX,69,area.maxX,69,rubber,2)
        stationReturn(view,.scene)
        let key=view.position(.themes)
        box(key.insetBy(dx:-38,dy:0),carbon,lakeColor(0x393B3C),width:2,round:20)
        label(theme.name,key,14,view.highlighted == .themes ? marker:chalk,.heavy)
        for (target,name) in [(WorldHit.previousWorld,"chevron.left"),(.nextWorld,"chevron.right")]{
            symbol(name,view.position(target),12,view.highlighted==target ? marker:chalk,.heavy)
        }
        stationButton(view,.layout,"rectangle.grid.2x2","专属布局")
        stationTimes(view)
        stationButton(view,.scope,"square.3.layers.3d","联动范围")
        stationButton(view,.close,"xmark",highlight:exitInk)
        let count=inv.matches.count
        let filter=inv.query.isEmpty ? (inv.group == .all ? "应用仓库":inv.group.rawValue):"搜索结果"
        let x=board.grid.minX
        label(filter,.init(x:x,y:73,width:106,height:45),20,chalk,.heavy,.left)
        stencil("[ \(count) / \(inv.apps.count) ]",.init(x:x+109,y:73,width:148,height:45),18,dust,.left)
        stationSearch(view)
        box(board.tabs.insetBy(dx:0,dy:7),.black,lakeColor(0x434345),width:2.4,round:20)
        for g in WorldGroup.allCases {
            let hit=WorldHit.group(g),tile=view.position(hit)
            let chosen=inv.group==g,hot=view.highlighted==hit
            if hot || chosen{disk(tile.midX,tile.midY,chosen ? 25:21,chosen ? marker:chalk,carbon,1)}
            symbol(g == .live ? "waveform":g.symbol,tile,21,hot || chosen ? carbon:chalk,.bold)
        }
        for i in 0..<WorldStorage.pageSize{storageCard(view,i,board.tile(i,view.iconSpacing))}
        let track=NSRect(x:board.grid.maxX+23,y:board.grid.minY,width:8,height:board.grid.height)
        box(track,.black,lakeColor(0x38383A),round:5)
        let height=(track.height-6)/CGFloat(inv.pages)
        box(.init(x:track.minX+2,y:track.minY+3+height*CGFloat(inv.page),width:4,height:height),dust.withAlphaComponent(0.68),round:2)
        storageInfo(view)
        NSColor.black.withAlphaComponent(0.74).setFill()
        NSRect(x:area.minX,y:681,width:area.width,height:65).fill()
        box(.init(x:x,y:691,width:332,height:43),rubber,round:22)
        symbol("line.3.horizontal.decrease",.init(x:x+4,y:694,width:37,height:36),16,dust,.heavy)
        for order in WorldOrder.allCases{
            let hit=WorldHit.order(order),pill=view.position(hit)
            let selected=order==inv.order
            if selected{box(pill,marker,round:18)}
            label(order.label,pill,13.5,selected ? carbon:view.highlighted==hit ? marker:chalk,.heavy)
        }
        stationButton(view,.previousPage,"chevron.left")
        stationButton(view,.nextPage,"chevron.right")
        stencil("\(inv.page+1) / \(inv.pages)",.init(x:board.grid.midX-15,y:691,width:90,height:43),17,chalk)
        stationButton(view,.review,"slider.horizontal.3","选择组件")
        stationButton(view,.apply,"checkmark.circle",view.switchTitle)
        stationButton(view,.undo,"arrow.uturn.backward","撤销切换")
        let hint=inv.selected.flatMap{inv.slot(of:$0.id)} != nil ? "空格 移出常用":inv.favoritesIDs.count==8 ? "轮盘已满，右键移出":"空格 加入常用"
        let text=inv.selected == nil ? "Esc 返回":"↑ ↓ ← →  选择       "+hint+"       ↵  打开"
        label(text,.init(x:board.detail.maxX-600,y:750,width:600,height:43),14,chalk,.bold,.right)
    }
}
