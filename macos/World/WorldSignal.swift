import AppKit

/// Shared drawing vocabulary for the transit boards. The launcher supplies
/// the highlighter, indicator, and edge colors; applications keep their icons.
extension WorldPaint {
    var carbon:NSColor { lakeColor(0x0B0C0D) }
    var rubber:NSColor { lakeColor(0x202124) }
    var chalk:NSColor { lakeColor(0xF5F5F6) }
    var dust:NSColor { lakeColor(0xBCBDC0) }
    func printInk(_ slot:String,_ fallback:Int)->NSColor {
        let chosen=body.tint(slot,skin:skin,fallback:fallback)
        return lakeColor(WorldContrast.ratio(chosen,0x0B0C0D)>=4.5 ? chosen:fallback)
    }
    var marker:NSColor { printInk("accent",0xF4ED17) }
    var pilot:NSColor { printInk("indicator",0x65E7FF) }
    var exitInk:NSColor { printInk("border",0xFF5731) }

    func stencil(_ string:String,_ r:NSRect,_ size:CGFloat,_ color:NSColor,
                 _ align:NSTextAlignment = .center,slant:CGFloat=0.14){
        let font = NSFont.systemFont(ofSize:size,weight:.black)
        let f=NSFontManager.shared.convert(font, toHaveTrait:.condensedFontMask)
        let attrs:[NSAttributedString.Key:Any]=[.font:f,.foregroundColor:color,.kern:-size*0.035]
        let natural=(string as NSString).size(withAttributes:attrs)
        guard natural.width>0,r.width>0,r.height>0 else{return}
        let ratio=min(1,(r.width-size*slant)/natural.width)
        guard ratio>0 else{return}
        let width=natural.width*ratio
        let x=align == .left ? r.minX+size*slant/2:align == .right ? r.maxX-width-size*slant/2:r.midX-width/2
        NSGraphicsContext.saveGraphicsState()
        let t=NSAffineTransform()
        t.transformStruct=NSAffineTransformStruct(m11:ratio,m12:0,m21:-slant,m22:1,tX:x,tY:r.midY)
        t.concat()
        (string as NSString).draw(at:NSPoint(x:0,y:-natural.height/2),withAttributes:attrs)
        NSGraphicsContext.restoreGraphicsState()
    }
    func slash(_ r:NSRect,_ color:NSColor,tilt:CGFloat=6){
        let shape=NSBezierPath()
        shape.move(to:.init(x:r.minX+tilt,y:r.minY))
        shape.line(to:.init(x:r.maxX,y:r.minY))
        shape.line(to:.init(x:r.maxX-tilt,y:r.maxY))
        shape.line(to:.init(x:r.minX,y:r.maxY))
        shape.close()
        color.setFill()
        shape.fill()
    }
    func hazard(_ r:NSRect,ink:NSColor,step:CGFloat=14) {
        NSGraphicsContext.saveGraphicsState()
        r.clip()
        for x in stride(from:r.minX-r.height, to:r.maxX, by:step) {
            slash(.init(x:x,y:r.minY,width:step*0.55+r.height*0.72,height:r.height),ink,tilt:r.height*0.72)
        }
        NSGraphicsContext.restoreGraphicsState()
    }
    func screenDots(_ r:NSRect,spacing:CGFloat=6,color:NSColor) {
        let p=NSBezierPath()
        for y in stride(from:r.minY,through:r.maxY,by:spacing) {
            for x in stride(from:r.minX,through:r.maxX,by:spacing) {
                p.appendOval(in:.init(x:x,y:y,width:spacing*0.39,height:spacing*0.39))
            }
        }
        color.setFill()
        p.fill()
    }
    func stationButton(_ view:WorldCanvas,_ hit:WorldHit,_ icon:String,
                       _ title:String="",primary:Bool=false,highlight:NSColor?=nil) {
        let r=view.position(hit)
        guard r.width>0 else{return}
        let hot=view.highlighted==hit
        let light=hot || primary
        let fg=light ? carbon:highlight ?? chalk
        let bg=hot ? marker:primary ? chalk:carbon
        box(r,bg,hot ? .white:lakeColor(0x47494B),width:hot ? 2:1.5,round:r.height/2)
        if title.isEmpty{symbol(icon,r,17,fg,.bold);return}
        symbol(icon,NSRect(x:r.minX+8,y:r.minY,width:31,height:r.height),16,fg,.bold)
        label(title,NSRect(x:r.minX+36,y:r.minY,width:r.width-46,height:r.height),14,fg,.heavy)
    }
    /// Compact return key, shared by the channel's panels. The sloping edge
    /// leaves room for the first toolbar button without shrinking hit targets.
    func stationReturn(_ view:WorldCanvas,_ hit:WorldHit){
        let r=view.position(hit),hot=view.highlighted==hit
        guard !r.isEmpty else{return}
        let pad=r.insetBy(dx:2.5,dy:2.5)
        let shape=NSBezierPath(roundedRect:pad.insetBy(dx:4,dy:0),xRadius:15,yRadius:15)
        var shear=AffineTransform()
        shear.m21=0.18
        shear.tX = -0.18*pad.midY
        shape.transform(using:shear)
        (hot ? exitInk:carbon).setFill()
        shape.fill()
        lakeStroke(shape,hot ? chalk:exitInk,2.6)
        symbol("arrow.uturn.backward",pad,20,hot ? carbon:exitInk,.black)
    }
    func stationTimes(_ view:WorldCanvas) {
        let phases:[WorldPhase?]=[nil]+view.theme.phases
        let slots=phases.map{view.position(.phase($0))}.filter{!$0.isEmpty}
        guard let first=slots.first,let last=slots.last else{return}
        let row=first.union(last).insetBy(dx:-5,dy:1)
        box(row,carbon,lakeColor(0x454548),width:2,round:row.height/2)
        for time in phases {
            let key=WorldHit.phase(time),r=view.position(key)
            guard !r.isEmpty else{continue}
            let hot=view.highlighted==key || view.phaseOverride==time
            if hot{disk(r.midX,r.midY,r.height/2,view.phaseOverride==time ? marker:chalk,carbon,1)}
            symbol(time?.icon ?? "clock.arrow.circlepath",r,15,hot ? carbon:chalk,.bold)
        }
    }
    func stationSearch(_ view:WorldCanvas) {
        let rect=view.searchRect
        box(rect,carbon,view.inventory.query.isEmpty ? lakeColor(0x4B4B4D):marker,width:1.6,round:rect.height/2)
        symbol("magnifyingglass",.init(x:rect.minX+7,y:rect.minY,width:24,height:rect.height),14,chalk,.bold)
        if !view.inventory.query.isEmpty{symbol("xmark.circle.fill",view.position(.clear),15,dust)}
    }
}
