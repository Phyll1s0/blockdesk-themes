import AppKit

/// The rail is decorative only. LakeShelf owns hit testing, state and animation.
/// All coordinates are in AppKit points, with the origin at bottom left.
struct OrbitRail {
    private let base = Skin.current.base
    private let surface = Skin.current.surface
    private let accent = Skin.current.accent
    private let signal = Skin.current.signal
    private let ink = Skin.current.ink

    private func path(_ points: [CGFloat], closed: Bool = true) -> NSBezierPath {
        let p = NSBezierPath()
        p.move(to: .init(x: points[0], y: points[1]))
        for i in stride(from: 2, to: points.count, by: 2) {
            p.line(to: .init(x: points[i], y: points[i+1]))
        }
        if closed { p.close() }
        return p
    }

    private func fill(_ p: NSBezierPath, _ c: Int, _ opacity: CGFloat = 1) {
        lakeColor(c,opacity).setFill()
        p.fill()
    }

    private func line(_ points: [CGFloat], _ c: Int, _ width: CGFloat, _ opacity: CGFloat = 1) {
        lakeStroke(path(points, closed:false),lakeColor(c,opacity),width)
    }

    private func gradient(_ p: NSBezierPath, _ colors: [NSColor], angle: CGFloat = -90) {
        NSGradient(colors:colors)?.draw(in:p,angle:angle)
    }

    private func space(_ r: NSRect, unit: CGFloat, _ body: (CGContext) -> Void) {
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        cg.saveGState()
        defer { cg.restoreGState() }
        cg.translateBy(x:r.minX,y:r.minY)
        cg.scaleBy(x:unit,y:unit)
        body(cg)
    }

    func hint(_ label: String, center: NSPoint, size: CGFloat) {
        let text = NSAttributedString(string:label,attributes:[
            .foregroundColor:lakeColor(ink),
            .font:NSFont.systemFont(ofSize:size,weight:.medium), .kern:0.25])
        let m = text.size()
        let r = NSRect(x:center.x-m.width/2-16,y:center.y-m.height/2-7,
                       width:m.width+32,height:m.height+14).integral
        let p = lakePath(r,7)
        lakeShadow(7,-2,lakeColor(base,0.72)) { fill(p,base,0.92) }
        gradient(p,[lakeColor(surface,0.87),lakeColor(base,0.6)])
        lakeStroke(p,lakeColor(accent,0.65),0.85)
        line([r.minX,r.midY-4,r.minX,r.midY+4],accent,2)
        line([r.maxX,r.midY-4,r.maxX,r.midY+4],accent,2)
        text.draw(at:.init(x:(r.midX-m.width/2).rounded(),y:(r.midY-m.height/2).rounded()))
    }

    // A single glass well in a brushed titanium surround. Two machined end
    // caps and a small navigation light give the folded handle the same profile.
    func bezel(_ r: NSRect, cell: CGFloat) {
        let u = cell/100
        space(r,unit:u) { cg in
            let w = r.width/u, h = r.height/u
            let b = NSRect(x:0,y:0,width:w,height:h)
            let rim = lakePath(b,19)
            let glass = lakePath(b.insetBy(dx:6,dy:6),15)

            cg.saveGState()
            rim.addClip()
            glass.append(rim)
            glass.windingRule = .evenOdd
            lakeGradient(glass,[0xc4dbec,0x4e6a81,0x213247,0x0a1220,0x314257,0x667f9a,0x1c293d])
            for y:CGFloat in [1.5,3.5,h-4.6,h-2] {
                line([0,y,w,y],ink,0.8,0.24)
            }
            cg.restoreGState()
            lakeStroke(rim,lakeColor(base),1.8)

            let pane = lakePath(b.insetBy(dx:5,dy:5),16)
            gradient(pane,[lakeColor(surface,0.975),lakeColor(base,0.93),
                           lakeColor(base,0.96),lakeColor(surface,0.98)])
            lakeStroke(pane,lakeColor(base),2)
            lakeStroke(lakePath(b.insetBy(dx:6.4,dy:6.4),14.6),lakeColor(accent,0.28),1)

            if w>300 {
                // The line reflects the two light sources on opposite sides.
                let hairline = NSBezierPath(rect:NSRect(x:38,y:h-3.3,width:w-76,height:2))
                gradient(hairline,[lakeColor(accent),lakeColor(ink,0.05),lakeColor(signal,0.7),
                                   lakeColor(ink,0.08),lakeColor(accent)],angle:0)
                let m = w/2
                let key = path([m-50,h,m-42,h-8,m+42,h-8,m+50,h])
                lakeGradient(key,[0x829db5,0x354d64,base])
                line([m-46,h-1,m-40,h-7,m+40,h-7,m+46,h-1],ink,0.4,0.65)
                for i in -1...1 {
                    let x = m+CGFloat(i)*9
                    line([x-2,h-3.5,x+2,h-3.5],i==0 ? ink:accent,2.3)
                }
            }
            for right in [false,true] {
                cg.saveGState()
                if right { cg.translateBy(x:w,y:0); cg.scaleBy(x:-1,y:1) }
                let cap = path([0,19,19,0,43,0,36,8,26,8,10,24,10,h-24,
                                26,h-8,36,h-8,43,h,19,h,0,h-19])
                lakeGradient(cap,[0xc2e1ed,0x617991,0x142b40,0x436079,0x1b293e],angle:-61)
                lakeStroke(cap,lakeColor(base),1.3)
                line([1,20,20,1,40,1],ink,1,0.56)
                line([1,h-21,21,h-1,40,h-1],ink,1,0.86)
                for y:CGFloat in [0,h] {
                    let t:CGFloat = y==0 ? 1:-1
                    line([5,y+22*t,22,y+5*t,33,y+5*t],base,4.5)
                    line([5,y+22*t,22,y+5*t,33,y+5*t],accent,2.45)
                }
                let port = lakePath(NSRect(x:1.5,y:h/2-17,width:7,height:34),3)
                fill(port,base)
                lakeStroke(port,lakeColor(ink,0.35),0.8)
                lakeShadow(4*u,0,lakeColor(accent)) {
                    line([5,h/2-10,5,h/2+10],accent,2.6)
                }
                cg.restoreGState()
            }
        }
    }

    func bay(_ r: NSRect, phase t: CGFloat, active: Bool, divider: Bool) {
        guard divider || t>0 || active else { return }
        space(r,unit:r.width/100) { _ in
            if divider {
                line([0,16,0,84],base,3)
                line([1,16,1,84],ink,1,0.42)
            }
            let a = max(t,active ? 0.64:0)
            guard a>0 else { return }
            let c = active ? signal:accent
            let b = lakePath(.init(x:2,y:0,width:96,height:100),12)
            gradient(b,[lakeColor(c,0.12*a),lakeColor(c,0.035*a),lakeColor(c,0.36*a)])
            lakeStroke(b,lakeColor(c,0.44*a),1.4)
            for x:CGFloat in [2,98] {
                let d:CGFloat = x<50 ? 1:-1
                for y:CGFloat in [0,100] {
                    let s:CGFloat = y==0 ? 1:-1
                    let length = 18+6*t
                    line([x,y+s*length,x,y+s*12,x+d*12,y,x+d*length,y],c,2.6,a)
                }
            }
        }
    }

    func indicator(_ r: NSRect, active: Bool) {
        let u = r.width/100
        let width:CGFloat = (active ? 38:15)*u
        let h = max(2,4.4*u)
        let lamp = NSBezierPath(roundedRect:.init(x:r.midX-width/2,y:r.minY+5*u-h/2,width:width,height:h),
                                xRadius:h/2,yRadius:h/2)
        lakeShadow(6*u,0,lakeColor(accent)) { fill(lamp,accent) }
        lakeStroke(lamp,lakeColor(ink,0.88),0.9*u)
    }

    func art(_ tool: DockPiece, icon: NSImage?, in r: NSRect, phase t: CGFloat) {
        let u = r.width/100
        space(r,unit:u) { cg in
            switch tool {
            case .program:
                // Retain the application's own silhouette and transparent edges.
                // Let the glass catch light as it lifts from its socket.
                let size:CGFloat = 110
                let box = NSRect(x:50-size/2,y:50-size/2,width:size,height:size)
                lakeShadow(5*u,-2*u,lakeColor(base,0.9)) {
                    icon?.draw(in:box,from:.zero,operation:.sourceOver,fraction:1,
                               respectFlipped:false,hints:[.interpolation:NSImageInterpolation.high.rawValue])
                }
                if t>0 && t<1 {
                    let x = 180*t-66
                    let p = path([x,12,x+16,12,x+58,88,x+42,88])
                    cg.saveGState()
                    NSBezierPath(roundedRect:.init(x:7,y:7,width:86,height:86),xRadius:20,yRadius:20).addClip()
                    fill(p,ink,0.22*sin(.pi*t))
                    cg.restoreGState()
                }
            case .cabinet: folder(t)
            case .home: ship(t,cg)
            case .all: grid(t)
            case .fold, .unfold: collapse(t,fold:tool == .fold)
            }
        }
    }

    private func folder(_ t: CGFloat) {
        let back = path([5,19,5,81,12,88,39,88,49,78,87,78,94,71,94,19])
        lakeGradient(back,[ink,0x7997b5,surface,base],angle:-54)
        lakeStroke(back,lakeColor(base),2)
        line([10,74,10,80,14,84,36,84],ink,2.3)
        let y = 68+12*t
        let card = lakePath(.init(x:13,y:24,width:73,height:y-24),4)
        lakeGradient(card,[ink,accent,surface])
        line([20,y-6,61,y-6],surface,2.3,0.64)
        line([20,y-11,43,y-11],surface,2.3,0.56)
        let h = 64-12*t
        let door = path([4-3*t,h-7,11-3*t,h,47,h,54,h-6,93+3*t,h-6,97+2*t,h-10,91,19,84,12,15,12,9,18])
        lakeGradient(door,[accent,surface,base],angle:-70)
        lakeStroke(door,lakeColor(accent),2.4)
        line([10,h-5,14,h-2,45,h-2],ink,2)
        line([23,18,77,18],accent,1.5,0.66)
        for j in 0...2 {
            let x = CGFloat(j)*8+59
            line([x,24,x+4,31],j==2 ? ink:accent,4)
        }
    }

    private func ship(_ t: CGFloat, _ cg: CGContext) {
        // Mirror the delta wings; the engine plume extends during takeoff.
        let d = 7*t
        let plume = path([39,24+d,50,6-5*t,61,24+d])
        lakeGradient(plume,[ink,accent,signal])
        for right in [false,true] {
            cg.saveGState()
            if right { cg.translateBy(x:100,y:0); cg.scaleBy(x:-1,y:1) }
            cg.translateBy(x:0,y:d)
            let wing = path([8,19,12,38,39,68,47,35,32,23])
            lakeGradient(wing,[ink,0x8bb2d3,0x2e547c,surface],angle:-48)
            lakeStroke(wing,lakeColor(ink),1.4)
            line([12,27,17,39,32,55],accent,3.4)
            let fuselage = path([50,90,38,72,30,31,39,23,50,23])
            lakeGradient(fuselage,right ? [0x8cb6d5,0x23436e]:[ink,0x9ebad1],angle:-45)
            line([50,90,38,72,30,31,39,23],ink,1.8)
            line([40,25,50,25],accent,3)
            cg.restoreGState()
        }
        let cockpit = path([50,72+d,42,54+d,44,40+d,56,40+d,58,54+d])
        lakeGradient(cockpit,[accent,surface,base])
        lakeStroke(cockpit,lakeColor(surface),2)
        line([46,52+d,50,64+d],ink,1.8)
    }

    private func grid(_ t: CGFloat) {
        for i in -1...1 { for j in -1...1 {
            let center = i==0 && j==0
            let x = 50+CGFloat(i)*(29+5*t), y = 50+CGFloat(j)*(29+5*t)
            let p = lakePath(.init(x:x-10,y:y-10,width:20,height:20),4)
            let color = center ? signal:accent
            lakeGradient(p,center ? [ink,signal]:[ink,accent,surface],angle:-60)
            lakeStroke(p,lakeColor(color),1.5)
            line([x-8,y+6,x-6,y+8,x+6,y+8],ink,1.6,0.7)
        }}
    }

    private func collapse(_ t: CGFloat, fold: Bool) {
        let d:CGFloat = fold ? 1:-1
        for i in 0...1 {
            let y = 50+d*(CGFloat(i)*23-11-6*t)
            let tip = path([19,y+6*d,24,y+13*d,50,y-1*d,76,y+13*d,81,y+6*d,50,y-12*d])
            lakeGradient(tip,i==0 ? [ink,accent]:[accent,surface])
            lakeStroke(tip,lakeColor(accent,0.85),1.2)
        }
    }
}
