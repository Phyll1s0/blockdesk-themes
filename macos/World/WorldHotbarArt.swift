import AppKit

extension WorldPaint {
    func slab(_ r:NSRect,_ fill:NSColor,inset:Bool=false,lit:Bool=false,edge:CGFloat=2){
        let dark=NSColor.black.withAlphaComponent(inset ? 0.49:0.37)
        let light=NSColor.white.withAlphaComponent(inset ? 0.56:0.32)
        fill.setFill();r.fill()
        (inset ? dark:light).setFill()
        NSRect(x:r.minX,y:r.minY,width:r.width,height:edge).fill()
        NSRect(x:r.minX,y:r.minY,width:edge,height:r.height).fill()
        (inset ? light:dark).setFill()
        NSRect(x:r.minX+edge,y:r.maxY-edge,width:r.width-edge,height:edge).fill()
        NSRect(x:r.maxX-edge,y:r.minY+edge,width:edge,height:r.height-edge).fill()
        if lit {lakeStroke(NSBezierPath(rect:r.insetBy(dx:1,dy:1)),.white,2)}
    }
    private func blockLabel(_ title:String,_ r:NSRect,_ size:CGFloat=17,lit:Bool=false) {
        label(title,r.offsetBy(dx:1.5,dy:1.5),size,NSColor.black.withAlphaComponent(0.76),.semibold)
        label(title,r,size,lit ? lakeColor(0xFFF6B4):.white,.semibold)
    }
    private func blockKey(_ view:WorldCanvas,_ key:WorldHit,_ title:String,selected:Bool=false,small:Bool=false){
        let r=view.position(key),hot=key==view.highlighted
        guard !r.isEmpty else{return}
        let bg=selected ? lakeColor(0x354535):hot ? lakeColor(0x637961):lakeColor(0x676867)
        lakeColor(0x141615).setFill();r.fill()
        slab(r.insetBy(dx:2,dy:2),bg,inset:selected,lit:hot)
        blockLabel(title,r.insetBy(dx:5,dy:0),small ? 14:18,lit:hot || selected)
    }
    private func blockIcon(_ view:WorldCanvas,_ key:WorldHit,_ symbolName:String){
        let r=view.position(key)
        guard !r.isEmpty else{return}
        let hot=view.highlighted==key
        lakeColor(0x151619,0.84).setFill();r.fill()
        slab(r.insetBy(dx:2,dy:2),lakeColor(0x464747,hot ? 1:0.72),lit:hot)
        symbol(symbolName,r,18,.white,.semibold)
    }
    func drawHotbarMenu(_ view:WorldCanvas){
        lakeColor(0x111521,0.60).setFill();view.paintBoard.fill()
        blockLabel(theme.name,.init(x:369,y:118,width:542,height:49),29)
        for entry in view.hotbarMenu {blockKey(view,entry.key,entry.label)}
        for p in [nil]+theme.phases {
            let key=WorldHit.phase(p)
            blockKey(view,key,p?.title ?? "自动",selected:view.phaseOverride==p,small:true)
        }
        blockLabel("E  背包     M  地图     Tab  轮盘",.init(x:390,y:566,width:500,height:29),14)
    }
    private func blockItem(_ app:LakeApp,_ rect:NSRect,_ view:WorldCanvas){
        // Leave recognizable system application artwork crisp in a pixel frame.
        if skin.appearance.bars?.appIcons=="system" {
            let art=originalIcon(app,view.icons)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.imageInterpolation = .high
            art.draw(in:rect,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
            NSGraphicsContext.restoreGraphicsState()
        }else{item(app,in:rect,view:view)}
    }
    private func hotbarSlots(_ view:WorldCanvas,bag:Bool){
        let last:WorldHit=bag ? .wheel:.book
        let row=view.position(.quick(0)).union(view.position(last))
        guard row.width>0 else{return}
        if !bag{
            lakeColor(0x141515,0.91).setFill();row.insetBy(dx:-3,dy:-3).fill()
        }
        var focus:NSRect?
        var title:String?
        for i in 0...8{
            let key:WorldHit=i==8 ? last:.quick(i)
            let r=view.position(key)
            guard !r.isEmpty else{continue}
            let a=i<8 ? view.inventory.app(at:i):nil
            let hot=view.highlighted==key
            let plate=bag ? lakeColor(0x898986):lakeColor(0x4B4B47,0.8)
            slab(r,hot ? lakeColor(0xABAC9B):plate,inset:true,edge:bag ? 3:2.5)
            let d=r.width*0.79
            if let a {
                blockItem(a,NSRect(x:r.midX-d/2,y:r.midY-d/2,width:d,height:d),view)
            }else if i==8,let art=skin.layer(bag ? "mark":"grid"){
                image(art,r.insetBy(dx:r.width*0.18,dy:r.height*0.18))
            }else{
                symbol(i==8 ? (bag ? "circle.grid.3x3":"square.grid.3x3.fill"):"plus",r,i==8 ? 24:15,.white,.bold)
            }
            if i==8 && bag {
                blockLabel("Tab",.init(x:r.maxX-35,y:r.maxY-21,width:32,height:19),13)
            }else{
                blockLabel(String(i+1),.init(x:r.maxX-19,y:r.maxY-21,width:16,height:19),13)
            }
            if hot{
                focus=r
                title=i==8 ? (bag ? "快捷轮盘":"应用背包"):(a?.title ?? "添加应用")
            }
        }
        if let focus {
            lakeStroke(NSBezierPath(rect:focus.insetBy(dx:1.5,dy:1.5)),.white,3)
            if let title,!bag {
                blockLabel(title,.init(x:row.midX-214,y:row.minY-38,width:428,height:27),17)
            }
        }
    }
    func drawHotbar(_ view:WorldCanvas){
        hotbarSlots(view,bag:false)
        blockIcon(view,.menu,"line.3.horizontal")
        blockIcon(view,.atlas,"map.fill")
        blockIcon(view,.wheel,"circle.grid.3x3.fill")
        blockIcon(view,.scenery,"eye.slash")
        blockKey(view,.apply,view.switchTitle)
        blockKey(view,.undo,"撤销切换")
        if !view.desktopLayer{drawLandmarks(view,atlas:false)}
    }
    func drawHotbarBag(_ view:WorldCanvas){
        let page=HotbarGrid.panel,ink=HotbarGrid.ink
        let inventory=view.inventory
        image(theme.picture(phase),view.sceneImageFrame,stretch:true)
        lakeColor(0x11141D,0.57).setFill();view.paintBoard.fill()
        lakeColor(0x101112).setFill();page.insetBy(dx:-4,dy:-4).fill()
        slab(page,HotbarGrid.paper,edge:5)
        let portrait=NSRect(x:298,y:88,width:104,height:104)
        slab(portrait,lakeColor(0x333434),inset:true,edge:3)
        if let app=inventory.selected{
            blockItem(app,portrait.insetBy(dx:11,dy:11),view)
            label(app.title,.init(x:421,y:98,width:254,height:35),21,ink,.bold,.left)
            let group=WorldGroup.category(app).rawValue
            let state=app.isRunning ? "运行中":"未打开"
            label(group+" · "+state,.init(x:421,y:137,width:254,height:26),15,ink,.regular,.left)
            let starred=inventory.slot(of:app.id) != nil
            blockKey(view,.launch,app.isRunning ? "切换到应用":"打开应用",small:true)
            blockKey(view,.star,starred ? "移出":"常用",selected:starred,small:true)
        }else{
            symbol("magnifyingglass",portrait,29,.white)
            label("没有匹配的应用",.init(x:421,y:98,width:252,height:46),18,ink,.bold,.left)
        }
        let search=view.searchRect
        slab(search,lakeColor(0xEFEFE8),inset:true)
        symbol("magnifyingglass",.init(x:search.minX+4,y:search.minY,width:27,height:search.height),14,ink)
        if !inventory.query.isEmpty{symbol("xmark",view.position(.clear),13,ink,.bold)}
        blockIcon(view,.scene,"xmark")
        for group in WorldGroup.allCases {
            blockKey(view,.group(group),group.rawValue,selected:inventory.group==group,small:true)
        }
        for order in WorldOrder.allCases{
            blockKey(view,.order(order),order.label,selected:inventory.order==order,small:true)
        }
        for i in 0..<HotbarGrid.capacity {
            let cell=HotbarGrid.slot(i)
            let a=inventory.visible.indices.contains(i) ? inventory.visible[i]:nil
            let active=a != nil && a?.id==inventory.selected?.id
            slab(cell,active ? lakeColor(0xADBA9F):lakeColor(0x898986),inset:true,lit:active,edge:3)
            if let a {
                blockItem(a,cell.insetBy(dx:9,dy:9),view)
                if let slot=inventory.slot(of:a.id){
                    blockLabel(String(slot+1),.init(x:cell.maxX-21,y:cell.maxY-22,width:18,height:19),14)
                }
            }
        }
        label("快捷栏",.init(x:298,y:497,width:140,height:28),16,ink,.semibold,.left)
        label("\(inventory.matches.count) 个应用   \(inventory.page+1) / \(inventory.pages)",
              .init(x:720,y:497,width:262,height:28),15,ink,.medium,.right)
        hotbarSlots(view,bag:true)
        label("右键应用加入常用   ·   右键快捷格更换应用",.init(x:298,y:620,width:684,height:32),14,ink,.medium,.left)
        for (key,icon) in [(WorldHit.previousPage,"chevron.left"),(.nextPage,"chevron.right"),
                           (.previousWorld,"chevron.left"),(.nextWorld,"chevron.right")]{
            blockIcon(view,key,icon)
        }
        for (key,title) in [(WorldHit.themes,theme.name),(.scope,"主题组件"),(.apply,view.switchTitle),
                            (.undo,"撤销切换"),(.review,"选择组件"),(.menu,"主菜单")]{
            blockKey(view,key,title,small:true)
        }
    }
}
