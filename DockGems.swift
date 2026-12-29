import AppKit

/// Compose a live, local app icon with the workshop's carved metal fittings.
/// The icon belongs to NSWorkspace. Never change the shared image or the app's bundle.
func drawDockGem(id: String, icon: NSImage, in r: NSRect, phase: CGFloat) {
    guard let cg = NSGraphicsContext.current?.cgContext, !r.isEmpty else { return }
    let d = min(r.width, r.height)
    cg.saveGState()
    defer { cg.restoreGState() }
    cg.translateBy(x: r.midX-d/2, y: r.midY-d/2)
    cg.scaleBy(x: d/100, y: d/100)
    cg.clip(to: CGRect(x: 0, y: 0, width: 100, height: 100))
    cg.setLineCap(.round)
    cg.setLineJoin(.round)
    let art = LakeGem(cg:cg, icon:icon, t:max(0,min(1,phase)))
    switch id.lowercased() {
    case "com.openai.codex", "com.openai.chat": art.orbit()
    case "com.google.chrome", "com.google.chrome.beta", "com.google.chrome.canary": art.wheel()
    case "com.todesk.business.client": art.monitor()
    case "com.tencent.weworkmac": art.messenger()
    case "com.microsoft.vscode", "com.microsoft.vscodeinsiders": art.scroll()
    default: art.enamel()
    }
}

private struct LakeGem {
    let cg:CGContext
    let icon:NSImage
    let t:CGFloat
    private let copper = [0xfff8b6,0xdb8a26,0x8a410e,0xfac966,0xad5410,0x692f08]
    private let gold = [0xfff2a0,0xeaa135,0x93511c]
    private let iron = [0xf4f0d9,0xbdb7a2,0x6a625a,0xdfdcd5,0x8e7a64,0x62564c]
    private let dark = 0x361908
    private func color(_ c:Int, _ a:CGFloat=1)->CGColor {
        CGColor(red:CGFloat(c>>16&255)/255,green:CGFloat(c>>8&255)/255,blue:CGFloat(c&255)/255,alpha:a)
    }
    private func scope(_ body:()->Void) {cg.saveGState();body();cg.restoreGState()}
    private func twist(_ degrees:CGFloat,_ body:()->Void) {
        scope {
            cg.translateBy(x:50,y:50)
            cg.rotate(by:degrees * .pi/180)
            cg.translateBy(x:-50,y:-50)
            body()
        }
    }
    private func path(_ p:[CGFloat],_ closed:Bool=true)->CGPath {
        let a=CGMutablePath()
        a.move(to:.init(x:p[0],y:p[1]))
        for i in stride(from:2,to:p.count,by:2){a.addLine(to:CGPoint(x:p[i],y:p[i+1]))}
        if closed{a.closeSubpath()}
        return a
    }
    private func round(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat)->CGPath {
        CGPath(ellipseIn:CGRect(x:x-r,y:y-r,width:r*2,height:r*2),transform:nil)
    }
    private func plate(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ k:CGFloat)->CGPath {
        path([x+k,y,x+w-k,y,x+w,y+k,x+w,y+h-k,x+w-k,y+h,x+k,y+h,x,y+h-k,x,y+k])
    }
    private func fill(_ p:CGPath,_ c:Int,_ a:CGFloat=1) {
        cg.addPath(p);cg.setFillColor(color(c,a));cg.fillPath()
    }
    private func stroke(_ p:CGPath,_ c:Int,_ w:CGFloat,_ a:CGFloat=1) {
        cg.addPath(p);cg.setStrokeColor(color(c,a));cg.setLineWidth(w);cg.strokePath()
    }
    private func line(_ p:[CGFloat],_ c:Int,_ w:CGFloat=1,_ a:CGFloat=1) {stroke(path(p,false),c,w,a)}
    private func shade(_ p:CGPath,_ palette:[Int],_ edge:CGFloat=1.6,_ border:Int=0x361908,_ x:CGFloat=0.74) {
        let b=p.boundingBoxOfPath
        let cols=palette.map{color($0)} as CFArray
        guard let g=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:cols,locations:nil) else{return}
        scope {
            cg.addPath(p);cg.clip()
            cg.drawLinearGradient(g,start:CGPoint(x:b.minX,y:b.maxY),end:CGPoint(x:b.minX+x*b.width,y:b.minY),
                options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        }
        if edge>0 {stroke(p,border,edge)}
    }
    private func stud(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat=2.4) {
        shade(round(x,y,r),gold,0.95)
        fill(round(x-0.5,y+0.6,r*0.4),0xfffbea)
    }
    private func spark(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ a:CGFloat) {
        guard a>0 else{return}
        let e=r*0.17
        fill(path([x-r,y,x-e,y+e,x,y+r,x+e,y+e,x+r,y,x+e,y-e,x,y-r,x-e,y-e]),0xffffe5,a)
    }
    private func logo(_ outline:CGPath, _ width:CGFloat, _ x:CGFloat=50, _ y:CGFloat=50, angle:CGFloat=0) {
        scope {
            cg.addPath(outline);cg.clip()
            fill(outline,0xfffbeb)
            cg.translateBy(x:x,y:y)
            cg.rotate(by:angle * .pi/180)
            let b=NSRect(x:-width/2,y:-width/2,width:width,height:width)
            icon.draw(in:b,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:false,
                      hints:[.interpolation:NSImageInterpolation.high.rawValue])
            cg.rotate(by:-angle * .pi/180)
            cg.translateBy(x:-x,y:-y)
            let sweep=CGFloat(-37)+165*t
            fill(path([sweep-47,0,sweep-34,0,sweep+26,100,sweep+13,100]),0xfffbc5,0.15*sin(.pi*t))
        }
    }

    // An ivory orrery. Six enamel stops track its rotating knot.
    func orbit() {
        shade(round(50,48,46),[0xd1964d,0x65320d],2.2)
        shade(round(50,51,45.6),copper,1.25)
        shade(round(50,51,41.6),[0x268c81,0x07302e,0x08806b],1.3,0x4b320f)
        let face=round(50,51,38.4)
        logo(face,95,50,51,angle:42*t)
        stroke(face,0x572b0b,1.55)
        stroke(round(50,51,39.6),0xffeb94,1.1)
        for i in 0..<6 {
            twist(CGFloat(i)*60-23*t) {
                let gem=path([44,92,50,98,56,92,50,86])
                shade(gem,gold,1.1)
                fill(path([46.4,92,50,95.5,53.6,92,50,88.5]),0x00a88e)
                fill(path([46.4,92,50,95.5,50,92]),0xb6fff3)
            }
        }
        spark(16+21*t,82+10*t,7,0.42+0.53*t)
    }

    // A brass-rimmed navigation wheel with its own moving dial.
    func wheel() {
        shade(round(50,48,45),[0x973809,0x511e05],2)
        shade(round(50,51,44),copper,1.8)
        for i in 0..<12 {
            twist(CGFloat(i)*30-64*t) {
                let isCardinal=i%3==0
                if isCardinal {
                    shade(plate(44,88,12,10,2.8),gold,1.5)
                    stud(50,94,2.15)
                } else {
                    line([50,90,50,94],0xffedb4,1.85)
                }
            }
        }
        let lens=round(50,51,38.7)
        logo(lens,114,50,51,angle:-64*t)
        stroke(lens,0x441f0c,2.3)
        stroke(round(50,51,40.3),0xffd776,1.35)
        let gleam=CGMutablePath()
        gleam.addArc(center:.init(x:50,y:51),radius:36.4,startAngle:1.63,endAngle:2.69,clockwise:false)
        stroke(gleam,0xfffcdb,2.1,0.68)
        spark(20+55*t,83-3*t,7,0.45+0.55*t)
    }

    // A small nickel broadcast monitor. Connection LEDs wake up in sequence.
    func monitor() {
        shade(plate(37,10,26,19,3),iron,1.7)
        shade(plate(20,5,60,10,3),iron,1.6)
        line([24,12,76,12],0xfff4b0,1.5)
        shade(plate(2,20,96,72,7),[0x2e2824,0x7c6042,0x3a2313],1.9)
        shade(plate(2,24,96,70,6),iron,1.4)
        line([4,33,4,87,10,92,86,92],0xfffae4,1.65)
        let inner=plate(8,32,84,57,4)
        shade(inner,[0x746959,0x292323,0xd8c19e],1.2)
        let glass=plate(11,35,78,51,3)
        logo(glass,98,50,51)
        stroke(glass,0x392d26,1.7)
        fill(plate(31,23,38,8,2),0x1e2521)
        for i in 0..<4 {
            let x=CGFloat(36+8*i)
            fill(plate(x,25,5,4,0.5),0x418f87)
            fill(plate(x,25,5,4,0.5),0x7bffd3,min(1,max(0,4*t-CGFloat(i))))
        }
        stud(15,28);stud(85,28)
        spark(15+60*t,87,6,0.25+0.7*t)
    }

    // A blue, brass-clasped dispatch bubble. A second reply lifts behind it.
    func messenger() {
        let lift=11*t
        let rear=path([17,27,17,79+lift,24,86+lift,90,86+lift,97,79+lift,97,34,90,27,84,27,91,12,65,27])
        shade(rear,[0xa3f1ff,0x057bc2,0x073a67],2.2)
        line([21,74+lift,26,83+lift,89,83+lift,94,78+lift],0xc9fcff,2.2)
        scope {
            cg.translateBy(x:0,y:2*t)
            let front=path([3,29,3,79,13,89,79,89,89,79,89,29,81,21,40,21,14,5,18,21,11,21])
            shade(front,copper,2)
            line([6,33,6,78,14,86,77,86],0xfff2be,2.2)
            let face=plate(8,25,76,59,9)
            logo(face,98,46,55)
            stroke(face,0x794016,1.4)
            fill(path([25,27,20,14,41,27]),0xfffbeb)
            stud(82,29,3.6)
            spark(19+57*t,86,6.5,0.36+0.64*t)
        }
    }

    // A small code scroll unwinds between two capped rollers.
    func scroll() {
        let d:CGFloat = 4*t
        twist(2-4*t) {
            let vellum=plate(11,13-d,78,74+2*d,1)
            shade(vellum,[0xffe992,0xbf6a19,0xdbba6d],2)
            let face=plate(14,16-d,72,68+2*d,2)
            logo(face,102,50,50)
            stroke(face,0x8c6328,1.2)
            for y:CGFloat in [8-d,82+d]{
                shade(plate(6,y,88,11,3),[0xce8d35,0xffe49c,0xb4702e,0x693113],1.5,dark,0)
                for x:CGFloat in [4,86]{
                    shade(plate(x,y-2,10,15,3),copper,1)
                    line([x+2,y+2,x+2,y+10],0xffec99,1.4)
                }
            }
        }
        spark(29+44*t,90,6,0.3+0.7*t)
    }

    // The generic fitting preserves each unfamiliar application's own colors.
    func enamel() {
        twist(3.5*sin(.pi*t)) {
            let coat=CGPath(roundedRect:CGRect(x:5,y:3,width:90,height:91),cornerWidth:20,cornerHeight:20,transform:nil)
            shade(coat,copper,1.9)
            let face=CGPath(roundedRect:CGRect(x:8,y:8,width:84,height:84),cornerWidth:17,cornerHeight:17,transform:nil)
            logo(face,104)
            stroke(face,0x724315,1.2)
            for angle:CGFloat in [0,180]{
                twist(angle) {
                    shade(path([68,92,77,96,88,94,96,86,96,76,92,68,88,81,81,88]),gold,1.1)
                    stud(90,90,2.1)
                }
            }
        }
        spark(17+67*t,89,7,0.27+0.69*t)
    }
}
