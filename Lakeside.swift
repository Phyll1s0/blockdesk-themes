import AppKit
import QuartzCore

// The coordinates belong to this specific scene plate, in top-left image points.
struct LakePoint {
    var item: LakeItem
    var area: NSRect
    var title: String
    init(_ key:LakeItem, _ name:String, _ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat){
        item=key;title=name;area=NSRect(x:x,y:y,width:w,height:h)
    }
}
private let woodTargets:[LakePoint]=[
    LakePoint(.folder,"访达",130,163,150,123),
    LakePoint(.chest,"打开木箱",114,306,165,98),
    LakePoint(.mail,"邮件",122,430,156,76),
    LakePoint(.terminal,"终端",15,495,191,139),
    LakePoint(.book,"备忘录",208,574,191,56),
    LakePoint(.light,"系统外观",308,459,84,115),
    LakePoint(.desktop,"桌面",54,666,161,73),
    LakePoint(.downloads,"下载",54,744,158,74)
]

private let spaceTargets=[LakePoint(.compass,"浏览器",48,86,225,180),
    LakePoint(.chest,"访达",60,293,184,78),
    LakePoint(.terminal,"终端",48,393,263,130),
    LakePoint(.book,"备忘录",199,532,199,45),
    LakePoint(.light,"系统外观",355,395,116,133),
    LakePoint(.desktop,"桌面",42,611,289,78),
    LakePoint(.downloads,"下载",42,698,289,91),
    LakePoint(.mail,"邮件",1340,122,195,83)]

final class LakeWorld:NSView{
    let skin=Skin.current
    let sourceSize:NSSize
    let lakeTargets:[LakePoint]
    var hasNightLight:Bool { lakeTargets.contains { $0.item == .light } }
    let picture:NSImage
    let tab=ThemeTab(frame:.zero)
    var tabLit=false{didSet{if tabLit != oldValue{setNeedsDisplay(tab.frame.insetBy(dx:-5,dy:-3))}}}
    var menuHeight:CGFloat=25{didSet{
        tab.frame=MenuTrim.rect(bounds,menuHeight)
        needsDisplay=true
    }}
    var headerHeight:CGFloat=0{didSet{
        if oldValue != headerHeight{
            tab.isHidden=headerHeight>0;tabLit=false;needsDisplay=true
        }
    }}
    var backgroundOnly=false
    func desktopBacking()throws ->Data{
        backgroundOnly=true
        defer{backgroundOnly=false}
        return try artData(size:bounds.size){self.draw(self.bounds)}
    }
    var hit:((LakeItem)->Void)?
    var context:((NSEvent,NSView,LakeItem?)->Void)?
    var clickSky:(()->Void)?
    var reduce=false
    var motionState:DesktopMotion = .covered {
        didSet { if motionState != oldValue { ambient() } }
    }
    private(set) var tuning = DesktopMotion.Tuning()
    func tune(_ value: DesktopMotion.Tuning, systemDark: Bool) {
        guard value.valid else{return}
        let old = tuning
        tuning = value
        let dark = value.night(systemDark:systemDark)
        if night != dark {
            night = dark
        } else if old != value {
            if old.look != value.look { refreshLightLabel() }
            if old.style != value.style || old.speed != value.speed || old.glow != value.glow ||
               old.density != value.density || old.ripple != value.ripple { ambient() }
        }
    }
    var motionReport:DesktopMotion.Report {
        let nodes=effects.sublayers ?? []
        let value=nodes.first?.presentation().map{String(format:"%.2f,%.2f,%.2f",$0.position.x,$0.position.y,$0.opacity)} ?? "none"
        return .init(enabled:DesktopMotion.enabled,running:true,state:motionState.rawValue,layers:nodes.count,sample:value,tuning:tuning)
    }
    var previewOnly=false
    var lightActionTitle:String{
        if previewOnly && skin.nightImage == nil{return "系统外观（预览中停用）"}
        if !previewOnly && tuning.look != .auto {
            if skin.nightImage == nil {return night ? "切换为日间浮光":"切换为夜间浮光"}
            return night ? "只将桌面切到白天":"只将桌面切到夜晚"
        }
        return SystemAppearance.title(dark:night,preview:previewOnly)
    }
    var night=false{didSet{
        guard night != oldValue else{return}
        refreshLightLabel()
        ambient()
    }}
    private func refreshLightLabel(){
        needsDisplay=true
        for (i,t) in lakeTargets.enumerated() where t.item == .light && targets.indices.contains(i){
            targets[i].setAccessibilityLabel(lightActionTitle)
        }
    }
    var showHints=false{didSet{needsDisplay=true}}
    var scale:CGFloat {
        let cover=max(bounds.width/sourceSize.width,bounds.height/sourceSize.height)
        // Preserve the spacecraft hotspot on 16:10 displays.
        return skin.scene=="orbit" ? min(cover,bounds.width/1552):cover
    }
    var plate:NSRect {
        // Keep the left-hand console on screen when adapting the panorama.
        .init(x:0,y:(bounds.height-sourceSize.height*scale)/2,width:sourceSize.width*scale,height:sourceSize.height*scale)
    }
    private var hovered = -1
    private var pressed = -1
    private var track:NSTrackingArea?
    private var effects=CALayer()
    private var targets=[LakePointButton]()
    private var focus=CAShapeLayer()
    init(size:NSSize, picture:NSImage) {
        self.picture=picture
        let src=skin.modern ? (skin.scene=="embedded" ? picture.size:NSSize(width:1672,height:941)):NSSize(width:1585,height:992)
        sourceSize=src
        if let zones=skin.targets{
            lakeTargets=zones.map{t in
                let r=t.area
                return LakePoint(t.item,t.title,r.minX*src.width,r.minY*src.height,r.width*src.width,r.height*src.height)
            }
        }else{lakeTargets=skin.modern ? spaceTargets:woodTargets}
        super.init(frame:.init(origin:.zero,size:size))
        tab.frame=MenuTrim.rect(bounds,menuHeight)
        addSubview(tab)
        effects.name="desktop.atmosphere"
        wantsLayer=true;layer?.masksToBounds=true;layer?.addSublayer(effects)
        layer?.addSublayer(focus)
        focus.isHidden=true
        setAccessibilityElement(true);setAccessibilityRole(.group);setAccessibilityLabel(skin.name)
        targets=lakeTargets.map { p in
            let element=LakePointButton()
            element.setAccessibilityParent(self)
            element.setAccessibilityLabel(p.item == .light ? lightActionTitle:p.title)
            element.setAccessibilityEnabled(true)
            element.setAccessibilityRole(.button)
            element.run={ [weak self] in self?.hit?(p.item) }
            element.region={ [weak self] in
                guard let s=self,let w=s.window else{return .zero}
                return w.convertToScreen(s.convert(s.map(p.area),to:nil))
            }
            return element
        }
    }
    override func accessibilityChildren()->[Any]?{
        let active = subviews.filter{!$0.isHidden && $0.isAccessibilityElement()}
        return (targets as [Any])+(active as [Any])
    }
    required init?(coder:NSCoder){fatalError()}
    override var isOpaque:Bool{true}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        if let a=track{removeTrackingArea(a)}
        let a=NSTrackingArea(rect:.zero,options:[.activeAlways,.mouseEnteredAndExited,.mouseMoved,.inVisibleRect],owner:self,userInfo:nil)
        addTrackingArea(a);track=a
    }
    override func resetCursorRects(){for t in lakeTargets{addCursorRect(map(t.area),cursor:.pointingHand)}}
    private func map(_ box:NSRect)->NSRect{
        let p=plate,k=scale
        return NSRect(x:p.minX+box.minX*k,y:p.maxY-box.maxY*k,width:box.width*k,height:box.height*k)
    }
    func index(_ point:NSPoint)->Int {
        lakeTargets.firstIndex(where:{map($0.area).contains(point)}) ?? -1
    }
    func target(at point:NSPoint)->LakeItem?{
        let i=index(point);return i<0 ? nil:lakeTargets[i].item
    }
    func hover(_ i:Int){
        guard i != hovered else{return}
        if hovered>=0{setNeedsDisplay(map(lakeTargets[hovered].area).insetBy(dx:-70,dy:-80))}
        hovered=i
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer{CATransaction.commit()}
        guard i>=0 else{focus.isHidden=true;return}
        let r=map(lakeTargets[i].area).insetBy(dx:-2,dy:-2)
        setNeedsDisplay(r.insetBy(dx:-70,dy:-80))
        focus.isHidden=false
        focus.frame=r
        focus.sublayers=nil
        if !skin.modern && !reduce && lakeTargets[i].item == .chest {
            let size=r.size
            let ember=CAGradientLayer();ember.type = .radial
            ember.startPoint=CGPoint(x:0.5,y:0.5);ember.endPoint=CGPoint(x:1,y:1)
            ember.colors=[lakeColor(0xffdea3,0.48).cgColor,lakeColor(0xffae2c,0.15).cgColor,lakeColor(0xffcd5f,0).cgColor]
            ember.frame=NSRect(x:0,y:size.height*0.14,width:size.width,height:size.height*0.71)
            focus.addSublayer(ember)
            for k in 0..<10{
                let mote=CAShapeLayer()
                let d=CGFloat(3+k%3)
                let start=CGPoint(x:size.width*(0.12+0.084*CGFloat(k)),y:size.height*(0.45+0.04*CGFloat(k%3)))
                mote.position=start
                mote.path=CGPath(rect:CGRect(x:-d/2,y:-d/2,width:d,height:d),transform:nil)
                mote.fillColor=lakeColor(0xffefa2).cgColor
                mote.shadowColor=lakeColor(0xffab26).cgColor;mote.shadowOpacity=1;mote.shadowRadius=3
                mote.shadowOffset = .zero;mote.opacity=0
                let flicker=CAKeyframeAnimation(keyPath:"opacity")
                flicker.values=[0.0,0.98,0.67,0.0]
                let float=CABasicAnimation(keyPath:"position")
                float.fromValue=start
                float.toValue=CGPoint(x:start.x+CGFloat(k%3-1)*8,y:start.y+CGFloat(45+k*4))
                let pair=CAAnimationGroup()
                pair.duration=1.3+0.09*Double(k%4);flicker.duration=pair.duration;float.duration=pair.duration
                pair.animations=[flicker,float];pair.repeatCount = .infinity
                pair.beginTime=CACurrentMediaTime()-Double(k)*0.38
                mote.add(pair,forKey:"treasure");focus.addSublayer(mote)
            }
        }
        // Gold corner glints leave the original silhouettes unobscured.
        let path=CGMutablePath()
        for (x,y,sx,sy) in [(0.0,0.0,1.0,1.0),(r.width,0.0,-1.0,1.0),(r.width,r.height,-1.0,-1.0),(0.0,r.height,1.0,-1.0)] {
            path.move(to:.init(x:x+sx*12,y:y));path.addLine(to:.init(x:x+sx*4,y:y))
            path.addLine(to:.init(x:x,y:y+sy*4));path.addLine(to:.init(x:x,y:y+sy*12))
        }
        focus.path=path;focus.lineWidth=2.3;focus.strokeColor=lakeColor(skin.modern ? skin.accent:0xffedab).cgColor;focus.fillColor=nil
        focus.lineCap = .round;focus.shadowColor=lakeColor(skin.modern ? skin.signal:0xe37505).cgColor;focus.shadowOpacity=1;focus.shadowRadius=4;focus.shadowOffset = .zero
        if !reduce{
            let enter=CABasicAnimation(keyPath:"transform.scale")
            enter.fromValue=1.12;enter.toValue=1;enter.duration=0.19
            enter.timingFunction=CAMediaTimingFunction(name:.easeOut)
            focus.add(enter,forKey:"near")
        }
    }
    private func location(_ e:NSEvent)->Int {index(convert(e.locationInWindow,from:nil))}
    override func mouseMoved(with e:NSEvent){hover(location(e))}
    override func mouseEntered(with e:NSEvent){hover(location(e))}
    override func mouseExited(with e:NSEvent){hover(-1)}
    override func mouseDown(with e:NSEvent){
        if e.modifierFlags.contains(.control){rightMouseDown(with:e);return}
        pressed=location(e);hover(pressed)
        if pressed>=0 && !reduce{
            let pulse=CAKeyframeAnimation(keyPath:"transform.scale")
            pulse.values=[1.0,0.94,1.0];pulse.duration=0.18;focus.add(pulse,forKey:"press")
        }
    }
    override func mouseUp(with e:NSEvent){
        let i=location(e)
        if i==pressed{
            if i>=0{hit?(lakeTargets[i].item)}else{
                if motionState == .playing && !reduce {
                    SceneAtmosphere.ripple(at:convert(e.locationInWindow,from:nil),on:effects,color:skin.accent,tuning:tuning)
                }
                clickSky?()
            }
        }
        pressed = -1
    }
    override func rightMouseDown(with e:NSEvent){
        let i=location(e);context?(e,self,i<0 ? nil:lakeTargets[i].item);hover(-1)
    }
    func ambient(){
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer{CATransaction.commit()}
        effects.frame=bounds;effects.sublayers=nil
        guard !reduce && motionState == .playing else{return}
        let light=lakeTargets.first(where:{$0.item == .light}).map{map($0.area)}
        if skin.scene=="embedded" || tuning.style != .mixed {
            SceneAtmosphere.install(on:effects,skin:skin,night:night,light:light,tuning:tuning)
            return
        }
        // Small independent layers only. The 4K background stays cached.
        func pulse(_ node:CALayer,_ t:Double,_ offset:Double,_ max:CGFloat){
            let a=CAKeyframeAnimation(keyPath:"opacity")
            a.values=[0.0,0.0,max*0.28,max,0.0,0.0];a.keyTimes=[0,0.35,0.5,0.58,0.69,1]
            a.duration=t/tuning.speed;a.repeatCount=Float.infinity;a.beginTime=CACurrentMediaTime()-offset/tuning.speed
            node.opacity=0;node.add(a,forKey:"spark")
        }
        if skin.modern{
            if skin.scene=="orbit"{
                let sky=[(846,159),(686,120),(1050,65),(1264,182),(1508,104),(1274,120),(734,257),(1108,185),(589,196),(991,121)]
                for i in 0..<tuning.count(sky.count) {
                    let xy=sky[i%sky.count],extra=i >= sky.count
                    let star=CALayer()
                    let p=map(NSRect(x:CGFloat(xy.0)+(extra ? 24:0),y:CGFloat(xy.1)+(extra ? 15:0),width:0,height:0)).origin
                    let d=CGFloat(1+i%2)*scale
                    star.frame=NSRect(x:p.x,y:p.y,width:d,height:d);star.cornerRadius=d/2
                    star.backgroundColor=lakeColor(skin.ink).cgColor
                    star.shadowColor=lakeColor(skin.accent).cgColor;star.shadowOpacity=1;star.shadowRadius=3;star.shadowOffset = .zero
                    effects.addSublayer(star);pulse(star,4+0.36*Double(i),Double(i)*1.3,0.9)
                }
                SceneAtmosphere.illuminate(on:effects,skin:skin,night:night,light:light,tuning:tuning)
            }
            return
        }
        let lake:[(CGFloat,CGFloat)] = [(582,556),(652,661),(735,629),(807,552),(903,685),(792,587),(991,630),(1066,562),(1158,651),(1276,590),(1346,539),(1207,512),(525,520),(1541,553),(1367,648)]
        for i in 0..<tuning.count(lake.count) {
            let xy=lake[i%lake.count],extra=i >= lake.count
            let v=CAShapeLayer()
            let d=CGFloat(3+i%4)*scale
            let pos=map(.init(x:xy.0+(extra ? 17:0),y:xy.1+(extra ? 8:0),width:0,height:0)).origin
            v.frame=NSRect(x:pos.x-d,y:pos.y-d,width:d*2,height:d*2)
            let p=CGMutablePath()
            p.move(to:.init(x:0,y:d))
            for (x,y) in [(0.87,1.10),(1.0,1.74),(1.13,1.10),(2.35,1.0),(1.13,0.90),(1.0,0.26),(0.87,0.90)] {p.addLine(to:.init(x:x*d,y:y*d))}
            p.closeSubpath()
            v.path=p;v.fillColor=lakeColor(0xfffcd1).cgColor
            v.shadowOpacity=0.83;v.shadowOffset = .zero;v.shadowColor=lakeColor(0xfafedb).cgColor;v.shadowRadius=2
            effects.addSublayer(v);pulse(v,4.8+Double(i%4)*0.53,Double(i)*1.61,0.88)
        }
        guard tuning.glow else{return}
        let center=map(.init(x:346,y:539,width:0,height:0)).origin
        let lamp=CAGradientLayer();lamp.type = .radial
        lamp.startPoint=CGPoint(x:0.5,y:0.5);lamp.endPoint=CGPoint(x:1,y:1)
        lamp.colors=[lakeColor(0xffc547,0.47).cgColor,lakeColor(0xff9220,0.14).cgColor,lakeColor(0xff9425,0).cgColor]
        let radius=72*scale
        lamp.frame=NSRect(x:center.x-radius,y:center.y-radius,width:2*radius,height:2*radius)
        let glow=CAKeyframeAnimation(keyPath:"opacity")
        glow.values=night ? [0.52,0.97,0.75,1,0.52] : [0.44,0.86,0.67,0.93,0.44]
        glow.duration=4.2/tuning.speed;glow.repeatCount=Float.infinity
        lamp.add(glow,forKey:"glow");effects.addSublayer(lamp)
    }
    override func draw(_ dirtyRect:NSRect){
        NSGraphicsContext.current?.imageInterpolation = .high
        let picture = night ? (skin.nightImage ?? self.picture) : self.picture
        let r=plate
        if r.minY>0,let ctx=NSGraphicsContext.current?.cgContext{
            lakeColor(skin.base).setFill();bounds.fill()
            // Extend the glass and floor into narrow top and bottom margins.
            for line in [r.minY,r.maxY]{
                ctx.saveGState()
                ctx.translateBy(x:0,y:line*2);ctx.scaleBy(x:1,y:-1)
                picture.draw(in:r,from:.zero,operation:.copy,fraction:1)
                ctx.restoreGState()
            }
        }
        picture.draw(in:r,from:.zero,operation:.copy,fraction:1)
        if r.minY>0{
            let shade=NSGradient(colors:[lakeColor(skin.base,0.86),lakeColor(skin.base,0)])!
            for (y,end) in [(CGFloat(0),r.minY+22),(bounds.maxY,r.maxY-22)] {
                shade.draw(from:.init(x:0,y:y),to:.init(x:0,y:end),options:[])
            }
        }
        if skin.scene=="orbit" && skin.surface != Skin.orbit.surface,let ctx=NSGraphicsContext.current?.cgContext {
            ctx.saveGState()
            ctx.setBlendMode(.color)
            NSGradient(colors:[lakeColor(skin.surface,0.62),lakeColor(skin.signal,0.28)])?.draw(in:bounds,angle:90)
            ctx.restoreGState()
        }
        let foregroundBar=headerHeight>0 && !backgroundOnly
        MenuTrim.draw(bounds,top:foregroundBar ? headerHeight:menuHeight,skin:skin,
                      backing:backgroundOnly || foregroundBar,highlight:tabLit)
        if backgroundOnly{return}
        for (idx,t) in lakeTargets.enumerated() where idx==hovered || showHints {
            let r=map(t.area)
            let label=t.item == .light ? lightActionTitle:t.title
            if !bounds.intersects(r){continue}
            let cy:CGFloat
            if skin.tape{
                cy = r.midY
            }else{
                cy = t.item == .book ? r.midY-35 : r.maxY+25
            }
            lakeHint(label,center:.init(x:min(bounds.maxX-86,max(86,r.midX)),y:max(78,min(cy,bounds.maxY-60))),size:14)
        }
    }
}
private final class LakePointButton:NSAccessibilityElement{
    var run:(()->Void)?
    var region:(()->NSRect)?
    override func accessibilityPerformPress()->Bool{run?();return true}
    override func accessibilityFrame()->NSRect{region?() ?? .zero}
}
