import AppKit

extension WorldPaint {
    // Hand-drawn application ensembles carry a plate and a crest. Take the
    // palette from those packs; leave authored v4 item geometry intact.
    var usesPlates:Bool {
        theme.recipe == nil && !skin.tape && skin.layer("plate") != nil && skin.layer("mark") != nil
    }
    private var paper:NSColor {
        let c=lakeColor(skin.signal)
        return c.blended(withFraction:0.81,of:lakeColor(0xFCFAF3)) ?? .white
    }
    private var pen:NSColor {lakeColor(0x1D2C43)}
    private var foil:NSColor {lakeColor(skin.signal).blended(withFraction:0.34,of:lakeColor(0xFFE5A8)) ?? paper}
    private func inlay(_ r:NSRect,_ app:LakeApp,_ selected:Bool) {
        let hue:NSColor
        switch WorldGroup.category(app) {
        case .create:hue=lakeColor(skin.signal)
        case .chat:hue=lakeColor(skin.accent)
        default:hue=lakeColor(skin.ink)
        }
        let start=pen.blended(withFraction:0.38,of:fill) ?? pen
        let end=start.blended(withFraction:selected ? 0.66:0.36,of:hue) ?? start
        NSGradient(starting:start,ending:end)?.draw(in:r,angle:65)
        // Fine etched rays behind the item, clipped by the card's silhouette.
        let x=r.midX,y=r.minY+r.height*0.39
        for i in 0..<16 {
            let a=CGFloat(i)*(.pi/8),inner:CGFloat=30,d=r.height
            line(x+cos(a)*inner,y+sin(a)*inner,x+cos(a)*d,y+sin(a)*d,
                 paper.withAlphaComponent(selected ? 0.14:0.07),0.77)
        }
        for j in [CGFloat(36),38] {
            let ring=NSBezierPath(ovalIn:.init(x:x-j,y:y-j,width:j*2,height:j*2))
            lakeStroke(ring,paper.withAlphaComponent(selected ? 0.32:0.12),0.8)
        }
    }
    func drawPlate(_ app:LakeApp,in r:NSRect,view:WorldCanvas,picked:Bool,hot:Bool) {
        let s=hot && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? CGFloat(3):0
        let outline=NSBezierPath(roundedRect:r,xRadius:7,yRadius:7)
        let foot=NSRect(x:r.minX,y:r.maxY-29,width:r.width,height:30)
        NSGraphicsContext.saveGraphicsState()
        outline.addClip()
        inlay(r,app,picked)
        (picked ? foil:paper).setFill();foot.fill()
        line(foot.minX,foot.minY,foot.maxX,foot.minY,foil.withAlphaComponent(0.96))
        NSGraphicsContext.restoreGraphicsState()
        lakeStroke(outline,picked ? foil:paper.withAlphaComponent(0.66),1.2)
        if picked{
            let outer=NSBezierPath(roundedRect:r.insetBy(dx:-3,dy:-3),xRadius:10,yRadius:10)
            lakeShadow(8,0,foil.withAlphaComponent(0.69)){lakeStroke(outer,paper,2)}
            jewel(r.midX,r.minY-3,4,foil)
            jewel(r.midX,r.maxY+3,4,foil)
        }
        let size:CGFloat=63+s
        let pos=NSRect(x:r.midX-size/2,y:r.minY+43-size/2,width:size,height:size)
        lakeShadow(6,-2,pen.withAlphaComponent(0.5)){item(app,in:pos,view:view)}
        if view.inventory.favoritesIDs.contains(app.id){
            symbol("star.fill",.init(x:r.maxX-21,y:r.minY+5,width:17,height:17),10.5,foil)
        }
        if app.isRunning {
            let dot=NSRect(x:r.minX+7,y:r.minY+9,width:7,height:7)
            lakeColor(0x93F6DD).setFill();NSBezierPath(ovalIn:dot).fill()
        }
        label(app.title,foot.insetBy(dx:5,dy:0),14.5,pen,picked ? .bold:.semibold)
    }
    func drawInsignia(_ app:LakeApp,view:WorldCanvas) {
        let r=NSRect(x:800,y:458,width:420,height:211)
        let row=NSRect(x:r.minX,y:r.minY,width:r.width,height:115)
        let outline=path(r,9)
        lakeShadow(18,-4,pen.withAlphaComponent(0.65)){paper.setFill();outline.fill()}
        NSGraphicsContext.saveGraphicsState()
        outline.addClip()
        let start=pen.blended(withFraction:0.55,of:glass) ?? glass
        let end=pen.blended(withFraction:0.27,of:lakeColor(skin.accent)) ?? pen
        NSGradient(starting:start,ending:end)?.draw(in:row,angle:10)
        if let crest=skin.layer("mark"){
            row.clip()
            image(crest,.init(x:1040,y:419,width:183,height:183),0.11)
        }
        NSGraphicsContext.restoreGraphicsState()
        lakeStroke(outline,foil,1.5)
        box(r.insetBy(dx:6,dy:6),.clear,foil.withAlphaComponent(0.49),round:6)
        line(row.minX,row.maxY,row.maxX,row.maxY,foil,1.4)
        for i in -1...1{jewel(r.midX+CGFloat(i)*15,r.minY,i==0 ? 6:2.4,foil)}
        let itemRect=NSRect(x:830,y:474,width:83,height:83)
        item(app,in:itemRect,view:view)
        let kind=WorldGroup.category(app)
        symbol(kind.symbol,.init(x:936,y:475,width:18,height:26),13,foil)
        label(kind.rawValue,.init(x:960,y:475,width:80,height:26),14,foil,.bold,.left,kern:1)
        if let i=view.inventory.favoritesIDs.firstIndex(of:app.id){
            label("⌘ \(i+1)",.init(x:1020,y:475,width:77,height:26),14,paper,.medium,.left)
        }
        if app.isRunning {
            let on=lakeColor(0x99F3D9)
            label("运行中",.init(x:1129,y:475,width:60,height:26),14,on,.semibold,.right)
            on.setFill();NSBezierPath(ovalIn:.init(x:1130,y:485,width:6,height:6)).fill()
        }
        label(app.title,.init(x:936,y:506,width:255,height:46),28,paper,.bold,.left,title:true)
        let launch=view.position(.launch)
        let bg=view.highlighted == .launch ? end:pen
        box(launch,bg,foil,round:26)
        box(launch.insetBy(dx:4,dy:4),.clear,foil.withAlphaComponent(0.53),round:22)
        label(app.isRunning ? "切换到应用":"打开应用",launch.insetBy(dx:15,dy:0),18,paper,.bold,kern:2.1)
        symbol("arrow.up.right",.init(x:launch.maxX-51,y:launch.minY,width:37,height:launch.height),14,foil,.bold)
        let star=view.position(.star)
        let marked=view.inventory.favoritesIDs.contains(app.id)
        box(star,view.highlighted == .star ? end:pen,foil,round:26)
        symbol(marked ? "star.fill":"star",star,21,foil)
    }
}
