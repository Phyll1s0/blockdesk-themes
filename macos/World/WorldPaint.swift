import AppKit

/// One renderer for the desktop, imported previews and the local application
/// inventory. All dimensions are in the canvas's logical coordinates.
struct WorldPaint {
    let theme:WorldTheme, phase:WorldPhase, skin:Skin
    let body:WorldStyle, items:WorldStyle
    let base,fill,text,accent,gem,edge:NSColor
    let pixel,isLight,ornate:Bool
    let radius:CGFloat
    init(theme:WorldTheme,phase:WorldPhase) {
        self.theme=theme;self.phase=phase
        let s=theme.rendering(phase)
        skin=s
        let style=theme.recipe?.style("launcher",phase) ?? WorldStyle()
        body=style
        items=theme.recipe?.style("app-icons",phase) ?? WorldStyle()
        pixel=style.shape=="pixel"
        ornate=style.font=="serif" || theme.recipe == nil
        radius=min(24,max(0,CGFloat(style.radius ?? 12)))
        let bg=style.tint("background",skin:s,fallback:s.surface)
        let fg=style.tint("foreground",skin:s,fallback:s.ink)
        base=lakeColor(s.base)
        fill=lakeColor(bg)
        let b=WorldContrast.light(bg)
        isLight=b>0.18
        text=lakeColor(WorldContrast.ink([fg],on:bg))
        func readable(_ c:Int)->NSColor {
            let ratio=WorldContrast.ratio(c,bg)
            return ratio>=2.6 ? lakeColor(c):lakeColor(c).blended(withFraction:0.68,of:b>0.18 ? .black:.white) ?? lakeColor(fg)
        }
        accent=readable(style.tint("accent",skin:s,fallback:s.accent))
        gem=readable(style.tint("indicator",skin:s,fallback:s.signal))
        edge=readable(style.tint("border",skin:s,fallback:s.signal))
    }
    var glass:NSColor{fill.blended(withFraction:0.34,of:base) ?? fill}
    var muted:NSColor{text.withAlphaComponent(0.76)}
    var faint:NSColor{text.withAlphaComponent(0.24)}
    func font(_ size:CGFloat,_ weight:NSFont.Weight = .medium, title:Bool=false) -> NSFont{
        if pixel || body.font=="mono" {return .monospacedSystemFont(ofSize:size,weight:weight)}
        if title && ornate {
            return NSFont(name:"Songti SC Bold",size:size) ?? NSFont(name:"Songti SC",size:size) ?? .systemFont(ofSize:size,weight:weight)
        }
        return .systemFont(ofSize:size,weight:weight)
    }
    func label(_ value:String,_ rect:NSRect,_ size:CGFloat,_ color:NSColor,
               _ weight:NSFont.Weight = .medium, _ alignment:NSTextAlignment = .center,
               title:Bool=false,kern:CGFloat=0) {
        let style=NSMutableParagraphStyle()
        style.alignment=alignment;style.lineBreakMode = .byTruncatingTail
        let f=font(size,weight,title:title)
        let attrs:[NSAttributedString.Key:Any]=[.font:f,.foregroundColor:color,.paragraphStyle:style,.kern:kern]
        let h=(value as NSString).size(withAttributes:attrs).height
        (value as NSString).draw(in:.init(x:rect.minX,y:rect.midY-h/2,width:rect.width,height:h+1),withAttributes:attrs)
    }
    func symbol(_ name:String,_ rect:NSRect,_ size:CGFloat,_ color:NSColor,_ weight:NSFont.Weight = .medium) {
        let config=NSImage.SymbolConfiguration(pointSize:size,weight:weight)
            .applying(.init(paletteColors:[color]))
        guard let ico=NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(config) else{return}
        let w=min(rect.width,ico.size.width),h=min(rect.height,ico.size.height)
        image(ico,.init(x:rect.midX-w/2,y:rect.midY-h/2,width:w,height:h))
    }
    func image(_ picture:NSImage,_ rect:NSRect,_ alpha:CGFloat=1,cover:Bool=false,stretch:Bool=false){
        guard picture.size.width>0,picture.size.height>0,rect.width>0,rect.height>0 else{return}
        let x=rect.width/picture.size.width,y=rect.height/picture.size.height
        let fit=cover ? max(x,y):min(x,y)
        let w=picture.size.width*fit,h=picture.size.height*fit
        NSGraphicsContext.saveGraphicsState()
        if cover{rect.clip()}
        NSGraphicsContext.current?.imageInterpolation = pixel ? .none:.high
        picture.draw(in:stretch ? rect:NSRect(x:rect.midX-w/2,y:rect.midY-h/2,width:w,height:h),
                     from:.zero,operation:.sourceOver,fraction:alpha,respectFlipped:true,hints:nil)
        NSGraphicsContext.restoreGraphicsState()
    }
    func path(_ r:NSRect,_ radius:CGFloat)->NSBezierPath{
        if pixel {
            let p=NSBezierPath(), d=min(4,r.height/5)
            let x=r.minX,y=r.minY,x2=r.maxX,y2=r.maxY
            p.move(to:.init(x:x+d,y:y))
            for point in [(x2-d,y),(x2-d,y+d),(x2,y+d),(x2,y2-d),(x2-d,y2-d),(x2-d,y2),
                          (x+d,y2),(x+d,y2-d),(x,y2-d),(x,y+d),(x+d,y+d)]{
                p.line(to:.init(x:point.0,y:point.1))
            }
            p.close();return p
        }
        return NSBezierPath(roundedRect:r,xRadius:radius,yRadius:radius)
    }
    func box(_ r:NSRect,_ color:NSColor,_ stroke:NSColor?=nil,width:CGFloat=1,round:CGFloat?=nil) {
        let p=path(r,round ?? radius)
        color.setFill();p.fill()
        if let stroke{lakeStroke(p,stroke,width)}
    }
    func line(_ x:CGFloat,_ y:CGFloat,_ x2:CGFloat,_ y2:CGFloat,_ color:NSColor,_ width:CGFloat=1) {
        let p=NSBezierPath()
        p.move(to:NSPoint(x:x,y:y));p.line(to:NSPoint(x:x2,y:y2));lakeStroke(p,color,width)
    }
    func jewel(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ color:NSColor) {
        let p=NSBezierPath()
        p.move(to:.init(x:x-r,y:y));p.line(to:.init(x:x,y:y-r))
        p.line(to:.init(x:x+r,y:y));p.line(to:.init(x:x,y:y+r));p.close()
        color.setFill();p.fill()
    }
    func wash(_ rect:NSRect,color:NSColor,from:NSPoint,to:NSPoint,alpha:[CGFloat],stops:[CGFloat]){
        NSGraphicsContext.saveGraphicsState()
        rect.clip()
        if let cg=NSGraphicsContext.current?.cgContext,
           let gradient=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),
                                  colors:alpha.map{color.withAlphaComponent($0).cgColor} as CFArray,locations:stops) {
            cg.drawLinearGradient(gradient,start:from,end:to,options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        }
        NSGraphicsContext.restoreGraphicsState()
    }
    func draw(_ view:WorldCanvas) {
        let rect=view.visibleBoard
        if view.showsHotbarBag {drawHotbarBag(view)}
        else if view.showsStorage {drawStorage(view)}
        else if view.showsAlbum {drawAlbum(view)}
        else if view.surface == .inventory {drawBook(view)}
        else {drawJourney(view)}
        drawNotices(view,rect:rect)
    }
    private func drawBook(_ view:WorldCanvas) {
        let rect=view.paintBoard
        base.setFill();rect.fill()
        let under=glass
        // Keep a central point of interest visible beside the grid in
        // isometric pixel scenes. The fade fully covers the offset edge.
        let shift:CGFloat=pixel && theme.recipe?.image("desktop","background",phase)==nil ? 320:0
        under.setFill();rect.fill()
        image(theme.picture(phase),rect.offsetBy(dx:shift,dy:0),cover:true)
        let backdrop=theme.recipe?.image("launcher","background",phase)
        if let backdrop{image(backdrop,rect,CGFloat(body.opacity ?? 0.84),cover:true)}
        wash(rect,color:under,from:.init(x:0,y:0),to:.init(x:945,y:0),
             alpha:shift>0 ? [1,1,0.95,0.78,0.1,0]:[0.97,0.94,0.82,0.25,0],
             stops:shift>0 ? [0,0.346,0.50,0.67,0.87,1]:[0,0.47,0.68,0.86,1])
        wash(rect,color:under,from:.init(x:0,y:0),to:.init(x:0,y:800),
             alpha:[0.95,0.79,0.08,0.00,0.17,0.94,0.99],stops:[0,0.085,0.19,0.36,0.70,0.89,1])
        drawHeader(view)
        drawInventory(view)
        drawInspected(view)
        drawFooter(view)
    }
    private func drawNotices(_ view:WorldCanvas,rect:NSRect) {
        if !view.notice.isEmpty {
            let wheel=view.surface == .wheel
            let needed=ceil((view.notice as NSString).size(withAttributes:[.font:font(15)]).width)+38
            let width=min(wheel ? 480:668,max(122,needed))
            let notice=NSRect(x:640-width/2,y:wheel ? 33:110,width:width,height:38)
            box(notice,glass,edge.withAlphaComponent(0.64),round:19)
            label(view.notice,notice.insetBy(dx:16,dy:0),15,text)
        }
        if !view.busy.isEmpty {
            base.withAlphaComponent(0.54).setFill();rect.fill()
            let message=NSRect(x:402,y:353,width:476,height:94)
            box(message,glass,edge.withAlphaComponent(0.67))
            label(view.busy,message.insetBy(dx:14,dy:0),19,text,.semibold)
        }
    }
    func drawHeader(_ view:WorldCanvas) {
        if let mark=theme.recipe?.image("launcher","icon",phase) ?? skin.layer("mark") ?? skin.layer("grid"){
            image(mark,.init(x:56,y:29,width:56,height:56))
        }else{symbol("shippingbox.fill",.init(x:56,y:29,width:56,height:56),35,gem)}
        label("应用图鉴",.init(x:125,y:28,width:122,height:56),27,text,.bold,.left,title:true,kern:1.4)
        let r=view.position(.themes)
        box(r,view.highlighted == .themes ? text.withAlphaComponent(0.17):fill.withAlphaComponent(0.52),
            edge.withAlphaComponent(0.42),round:22)
        symbol("square.stack.3d.up",.init(x:r.minX+15,y:r.minY,width:23,height:r.height),17,gem)
        label(theme.name,.init(x:r.minX+46,y:r.minY,width:r.width-82,height:r.height),16,text,.semibold,.left)
        symbol("chevron.down",.init(x:r.maxX-32,y:r.minY,width:22,height:r.height),13,gem,.semibold)
        let layout=theme.recipe?.layout != nil
        let entry=view.position(layout ? .layout:.scene)
        let active=view.highlighted == (layout ? .layout:.scene)
        box(entry,active ? gem:glass.withAlphaComponent(0.69),gem.withAlphaComponent(0.83),round:24)
        symbol("safari",.init(x:entry.minX+11,y:entry.minY,width:29,height:entry.height),18,active ? glass:gem)
        label(layout ? "专属布局":view.returnToScene ? "回到场景":"进入场景",entry.insetBy(dx:13,dy:0).offsetBy(dx:12,dy:0),16,active ? glass:gem,.bold,title:true)
        let phases:[WorldPhase?]=[nil]+theme.phases
        let before=1157-CGFloat(phases.count)*49
        let timing=view.phaseOverride == nil ? (theme.recipe == nil ? "随桌面":"自动")+" · "+phase.title:"时段预览"
        label(timing,.init(x:before-150,y:36,width:133,height:42),14,muted,.medium,.right)
        if let first=phases.first {
            let start=view.position(.phase(first))
            let end=view.position(.phase(phases.last ?? nil))
            box(start.union(end).insetBy(dx:-3,dy:-3),glass.withAlphaComponent(0.86),edge.withAlphaComponent(0.35),round:24)
        }
        for t in phases {
            let cell=view.position(.phase(t)),selected=t==view.phaseOverride
            if selected || view.highlighted == .phase(t) {
                box(cell,selected ? text:text.withAlphaComponent(0.18),round:21)
            }
            symbol(t?.icon ?? "clock.arrow.circlepath",cell,18,selected ? fill:text)
        }
        let close=view.position(.close)
        box(close,view.highlighted == .close ? text:glass.withAlphaComponent(0.78),text.withAlphaComponent(0.45),round:22)
        symbol("xmark",close,17,view.highlighted == .close ? fill:text,.bold)
        line(56,105,1224,105,edge.withAlphaComponent(0.44),pixel ? 2:1)
        jewel(56,105,4,edge);jewel(1224,105,4,edge)
    }
}

extension WorldPaint {
    func originalIcon(_ app:LakeApp,_ icons:NSCache<NSString,NSImage>) -> NSImage {
        if let image=icons.object(forKey:app.id as NSString){return image}
        let icon=NSWorkspace.shared.icon(forFile:app.url.path)
        icon.size=NSSize(width:128,height:128)
        icons.setObject(icon,forKey:app.id as NSString)
        return icon
    }
    func item(_ app:LakeApp,in r:NSRect,view:WorldCanvas) {
        item(app,in:r,icons:view.icons)
    }
    func item(_ app:LakeApp,in r:NSRect,icons:NSCache<NSString,NSImage>) {
        if skin.appearance.bars?.appIcons=="system"{
            image(originalIcon(app,icons),r)
            return
        }
        let slot=app.id=="com.apple.finder" ? "folder":SceneRail.layer(.program(app))
        let unique=skin.layer("app."+app.id.lowercased())
        let icon=unique ?? slot.flatMap{skin.layer($0)}
        if let icon{
            image(icon,r)
            if unique==nil,let slot,["browser","editor","terminal","folder"].contains(slot),r.width>45 {
                let d=r.width*0.39
                image(originalIcon(app,icons),.init(x:r.maxX-d*0.78,y:r.maxY-d*0.8,width:d,height:d))
            }
        }else{
            let plate=skin.layer("plate") ?? (pixel ? skin.layer("slot"):nil)
            if let plate{image(plate,r)}
            let inset=plate==nil ? 0:r.width*0.106
            image(originalIcon(app,icons),r.insetBy(dx:inset,dy:inset))
        }
    }
    func drawInventory(_ view:WorldCanvas) {
        let inventory=view.inventory
        let framed=usesPlates
        for group in WorldGroup.allCases{
            let key=WorldHit.group(group), r=view.position(key)
            let active=group==inventory.group
            if framed {
                let lit=active || view.highlighted==key
                if lit {
                    let c=active ? gem:muted
                    line(r.minX+5,r.maxY-1,r.maxX-5,r.maxY-1,c,1.6)
                    jewel(r.midX,r.maxY-1,4,c)
                }
                label(group.rawValue,r.offsetBy(dx:0,dy:-2),16.5,lit ? gem:text,lit ? .bold:.medium,title:true,kern:0.5)
                continue
            }
            if active || view.highlighted==key{
                box(r,active ? text:text.withAlphaComponent(0.12),round:18)
            }
            label(group.rawValue,r,15.5,active ? glass:text,active ? .bold:.medium)
        }
        let search=view.searchRect
        box(search,base.withAlphaComponent(0.55),text.withAlphaComponent(0.31),round:18)
        symbol("magnifyingglass",.init(x:search.minX+10,y:search.minY,width:19,height:search.height),15,muted)
        if !inventory.query.isEmpty {symbol("xmark.circle.fill",view.position(.clear),15,muted)}
        let frames=theme.recipe?.image("app-icons","frame",phase)
        let border=items.tint("border",skin:skin,fallback:skin.signal)
        let slotColor=lakeColor(items.tint("background",skin:skin,fallback:skin.surface))
        let corner=items.shape=="pixel" ? 0:min(24,max(0,CGFloat(items.radius ?? Int(radius))))
        let w=max(1,min(3,CGFloat(items.border ?? 1)))
        let size=min(74,max(40,CGFloat(items.size ?? body.size ?? 68)))
        for (i,a) in inventory.visible.enumerated(){
            let r=view.slot(i%5,i/5)
            let picked=inventory.selectedID==a.id
            let hot=view.highlighted == .app(i)
            if framed {
                drawPlate(a,in:r,view:view,picked:picked,hot:hot)
                continue
            }
            let color=slotColor.blended(withFraction:picked ? 0.18:0.04,of:text) ?? slotColor
            let rim=picked ? gem:lakeColor(border).withAlphaComponent(pixel ? 0.35:0.24)
            if picked {
                lakeShadow(12,0,gem.withAlphaComponent(0.28)){box(r,slotColor,round:corner)}
            }
            box(r,color.withAlphaComponent(0.93),rim,width:picked ? max(w,2):min(2,w),round:corner)
            if let layers=frames{image(layers,r,0.67,stretch:true)}
            if picked || hot {
                if pixel {
                    line(r.minX+5,r.minY+5,r.maxX-5,r.minY+5,gem,3)
                    line(r.minX+5,r.maxY-5,r.maxX-5,r.maxY-5,gem,3)
                }else{
                    jewel(r.midX,r.minY,5,gem)
                    jewel(r.midX,r.maxY,4,gem)
                }
            }
            let hi=hot && body.motion != "none" && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            let d=size + (hi ? 4:0)
            let pos=NSRect(x:r.midX-d/2,y:r.minY+44-d/2,width:d,height:d)
            item(a,in:pos,view:view)
            if inventory.favoritesIDs.contains(a.id){
                symbol("star.fill",.init(x:r.maxX-21,y:r.minY+4,width:17,height:17),10,gem)
            }
            if a.isRunning {
                let dot=NSRect(x:r.minX+8,y:r.minY+10,width:6,height:6)
                accent.setFill();NSBezierPath(ovalIn:dot).fill()
            }
            label(a.title,NSRect(x:r.minX+5,y:r.maxY-34,width:r.width-10,height:26),14.5,
                  picked ? text:text.withAlphaComponent(0.95),picked ? .semibold:.medium)
        }
        if inventory.visible.isEmpty{
            let empty=inventory.query.isEmpty ? (inventory.group == .favorite ? "还没有常用应用":"这个分类暂时是空的"):"没有搜到应用"
            let action=inventory.query.isEmpty ? "到「全部」里右键点应用，就能放进快捷栏。":"试试应用名称、英文名，或按 Esc 清空。"
            symbol("shippingbox",.init(x:290,y:272,width:150,height:84),58,gem)
            label(empty,.init(x:56,y:368,width:617,height:40),23,text,.bold,title:true)
            label(action,.init(x:56,y:413,width:617,height:30),16,muted)
        }
        label("\(inventory.matches.count) 个应用",.init(x:57,y:589,width:192,height:40),15,muted,.medium,.left)
        if inventory.pages>1 {
            if inventory.page>0 {button(view,.previousPage,"chevron.left")}
            if inventory.page+1<inventory.pages {button(view,.nextPage,"chevron.right")}
            label("\(inventory.page+1)   /   \(inventory.pages)",.init(x:310,y:590,width:109,height:40),16,text,.semibold)
        }
        drawOrder(view)
    }
    func drawOrder(_ view:WorldCanvas){
        let album=view.showsAlbum
        let fg=album ? menuPaper:text
        let bg=album ? menuInk:glass
        let first=view.orderRect(0),last=view.orderRect(WorldOrder.allCases.count-1)
        if !album{box(first.union(last).insetBy(dx:-3,dy:-2),bg.withAlphaComponent(0.58),fg.withAlphaComponent(0.27),round:18)}
        for choice in WorldOrder.allCases{
            let key=WorldHit.order(choice),r=view.position(key)
            let active=view.inventory.order == choice,hot=view.highlighted == key
            if active || hot { box(r,active ? fg:fg.withAlphaComponent(0.16),round:16) }
            label(choice.label,r,album ? 13:12.5,active ? bg:fg,active ? .bold:.medium)
        }
    }
    func button(_ view:WorldCanvas,_ hit:WorldHit,_ icon:String) {
        let r=view.position(hit)
        guard !r.isEmpty else{return}
        let h=view.highlighted==hit
        box(r,h ? text:glass.withAlphaComponent(0.57),faint,round:r.height/2)
        symbol(icon,r,16,h ? glass:text,.bold)
    }
    func drawInspected(_ view:WorldCanvas){
        guard let a=view.inventory.selected else{return}
        if usesPlates {drawInsignia(a,view:view);return}
        let r=NSRect(x:800,y:466,width:420,height:202)
        let borderWidth=max(1,min(4,CGFloat(body.border ?? 1)))
        let alpha=max(0.82,min(1,body.opacity ?? 0.94))
        let frame=theme.recipe?.image("launcher","frame",phase)
        lakeShadow(19,-6,NSColor.black.withAlphaComponent(0.28)) {
            box(r,glass.withAlphaComponent(alpha),edge.withAlphaComponent(0.84),width:borderWidth,round:radius+3)
        }
        if let frame{
            image(frame,r,0.55,stretch:true)
        }else{
            box(r.insetBy(dx:6,dy:6),.clear,edge.withAlphaComponent(0.28),round:radius)
            jewel(r.midX,r.minY,6,edge);jewel(r.midX-15,r.minY,2,edge);jewel(r.midX+15,r.minY,2,edge)
        }
        let itemRect=NSRect(x:832,y:488,width:84,height:84)
        item(a,in:itemRect,view:view)
        let category=WorldGroup.category(a)
        symbol(category.symbol,.init(x:936,y:491,width:17,height:24),12,gem)
        label(category.rawValue,.init(x:961,y:491,width:61,height:24),14,gem,.semibold,.left,kern:1.2)
        if a.isRunning {
            label("运行中",.init(x:1092,y:491,width:87,height:24),14,accent,.medium,.right)
            accent.setFill();NSBezierPath(ovalIn:.init(x:1123,y:500,width:6,height:6)).fill()
        }
        label(a.title,.init(x:936,y:518,width:252,height:48),27,text,.bold,.left,title:true)
        let launch=view.position(.launch),hover=view.highlighted == .launch
        box(launch,hover ? .white.blended(withFraction:0.3,of:gem) ?? gem:gem,round:24)
        label(a.isRunning ? "切换到应用":"打开应用",launch.insetBy(dx:20,dy:0),18,glass,.bold,kern:2.4)
        symbol("arrow.up.right",.init(x:launch.maxX-52,y:launch.minY,width:42,height:launch.height),15,glass,.bold)
        let star=view.position(.star)
        let isStar=view.inventory.favoritesIDs.contains(a.id)
        box(star,view.highlighted == .star ? gem.withAlphaComponent(0.24):fill,gem.withAlphaComponent(0.8),round:25)
        symbol(isStar ? "star.fill":"star",star,21,gem)
    }
    func drawFooter(_ view:WorldCanvas){
        let toolbar=NSRect(x:53,y:683,width:628,height:87)
        box(toolbar,base.withAlphaComponent(0.74),edge.withAlphaComponent(0.55),round:radius+3)
        if let drawing=skin.layer("dock"){
            image(drawing,toolbar,body.shape=="pixel" ? 0.55:0.48,stretch:true)
        }
        for i in 0..<WorldInventory.slots {
            let r=view.quickRect(i)
            let hot=view.highlighted == .quick(i)
            box(r,hot ? gem.withAlphaComponent(0.28):glass.withAlphaComponent(0.80),
                hot ? gem:faint,width:hot ? 2:1,round:min(10,radius))
            if let app=view.inventory.app(at:i) {item(app,in:r.insetBy(dx:6,dy:6),view:view)}
            else{symbol("plus",r,14,muted)}
            let chip=NSRect(x:r.minX-3,y:r.maxY-15,width:20,height:20)
            box(chip,glass,edge.withAlphaComponent(0.71),round:6)
            label(String(i+1),chip,12,text,.semibold)
        }
        label("换主题",.init(x:717,y:702,width:80,height:42),15.5,text,.medium,.right)
        button(view,.previousWorld,"chevron.left")
        button(view,.nextWorld,"chevron.right")
        let apply=view.position(.apply)
        let undo=view.position(.undo)
        if !apply.isEmpty || !undo.isEmpty {
            let change = !apply.isEmpty
            let r=change ? apply:undo
            let hot=view.highlighted == (change ? .apply:.undo)
            box(r,hot ? text:glass.withAlphaComponent(0.85),edge.withAlphaComponent(0.69),round:22)
            let color=hot ? glass:text
            symbol(change ? "display":"arrow.uturn.backward",.init(x:r.minX+14,y:r.minY,width:25,height:r.height),15,color)
            label(change ? view.switchTitle:"撤销切换",.init(x:r.minX+36,y:r.minY,width:r.width-48,height:r.height),16,color,.semibold)
        }else{
            let title=view.applied ? "当前桌面":theme.supported ? "仅在图鉴中":"仅可预览"
            label(title,.init(x:916,y:701,width:177,height:46),16,muted)
        }
        if view.canReview {
            let r=view.position(.scope)
            box(r,view.highlighted == .scope ? text.withAlphaComponent(0.16):.clear,faint,round:22)
            label("主题组件",r,15.5,text)
        }else{
            label("Esc  返回",.init(x:1103,y:701,width:122,height:46),15.5,text)
        }
    }
}
