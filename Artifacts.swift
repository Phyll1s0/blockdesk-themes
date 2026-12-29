import AppKit

/// Draw a single object on transparent ground. AppKit coordinates (y up).
/// A value of 1 for phase is the active end of the motion, 0 is the resting pose.
func drawArtifact(_ key: String, in rect: NSRect, phase: CGFloat, time: Date) {
    guard let cg = NSGraphicsContext.current?.cgContext, !rect.isEmpty else { return }
    cg.saveGState()
    defer { cg.restoreGState() }
    let size = min(rect.width, rect.height)
    cg.translateBy(x: rect.midX - size / 2, y: rect.midY + size / 2)
    cg.scaleBy(x: size / 100, y: -size / 100)
    cg.clip(to: CGRect(x:0, y:0, width:100, height:100))
    cg.setLineJoin(.round)
    cg.setLineCap(.round)
    let artist = WorkshopArtifact(cg: cg, u: min(1, max(0, phase)), textured: size >= 44)
    switch key {
    case "compass": artist.watch(nil)
    case "clock": artist.clock(time)
    case "mail": artist.envelope()
    case "book": artist.journal()
    case "camera": artist.camera()
    case "gear": artist.gear()
    case "chest": artist.chest()
    case "terminal": artist.terminal()
    default: artist.folder()
    }
}

// Coordinates are laid out on a 100-unit parchment, top down.
private struct WorkshopArtifact {
    let cg: CGContext
    let u: CGFloat
    let textured: Bool
    private let umber = 0x401d0e
    private let brass = [0xfff9c4, 0xf8bd40, 0xb4580e, 0xffde73, 0xc37016, 0x753208]
    private let nickel = [0xfff6e3, 0xb6ab9a, 0x696057, 0xebe0cb, 0xafa08d, 0x4b4034]
    private let paper = [0xffffec, 0xffebc3, 0xffdb9f]
    private let dark = 0x291913
    private let gold = [0xfff6a2, 0xfac044, 0xc96b08]
    private let pearl = 0xfffbe2

    private enum Axis { case x, y, diagonal, sweep }

    private func color(_ value: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(red: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
                blue: CGFloat(value & 255) / 255, alpha: alpha)
    }
    private func local(_ operation: () -> Void) {
        cg.saveGState()
        operation()
        cg.restoreGState()
    }
    private func pivot(_ x: CGFloat, _ y: CGFloat, _ angle: CGFloat, _ operation: () -> Void) {
        local {
            cg.translateBy(x: x, y: y)
            cg.rotate(by: angle * .pi / 180)
            cg.translateBy(x: -x, y: -y)
            operation()
        }
    }
    private func path(_ xy: [CGFloat], close: Bool = true) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: xy[0], y: xy[1]))
        for i in stride(from: 2, to: xy.count, by: 2) {
            p.addLine(to: CGPoint(x: xy[i], y: xy[i+1]))
        }
        if close { p.closeSubpath() }
        return p
    }
    private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ k: CGFloat = 0) -> CGPath {
        if k == 0 { return CGPath(rect: CGRect(x: x, y: y, width: w, height: h), transform: nil) }
        let t = min(k, w / 2, h / 2)
        return path([x+t,y, x+w-t,y, x+w,y+t, x+w,y+h-t, x+w-t,y+h, x+t,y+h, x,y+h-t, x,y+t])
    }
    private func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x:x-r, y:y-r, width:2*r, height:2*r), transform: nil)
    }
    private func edge(_ p: CGPath, _ hex: Int, _ width: CGFloat, _ alpha: CGFloat = 1) {
        cg.setStrokeColor(color(hex, alpha))
        cg.setLineWidth(width)
        cg.addPath(p)
        cg.strokePath()
    }
    private func line(_ xy: [CGFloat], _ hex:Int, _ width: CGFloat = 1, _ alpha: CGFloat = 1) {
        edge(path(xy, close:false), hex, width, alpha)
    }
    private func ink(_ p: CGPath, _ hex: Int, _ alpha: CGFloat = 1) {
        cg.setFillColor(color(hex, alpha))
        cg.addPath(p)
        cg.fillPath(using:.evenOdd)
    }
    private func paint(_ p: CGPath, _ colors: [Int], _ width: CGFloat = 0, _ stroke: Int = 0x401d0e, _ axis: Axis = .y) {
        let b = p.boundingBoxOfPath
        let a: CGPoint, z: CGPoint
        switch axis {
        case .x: a = CGPoint(x:b.minX,y:b.minY); z = CGPoint(x:b.maxX,y:b.minY)
        case .y: a = CGPoint(x:b.minX,y:b.minY); z = CGPoint(x:b.minX,y:b.maxY)
        case .diagonal: a = CGPoint(x:b.minX,y:b.minY); z = CGPoint(x:b.maxX,y:b.maxY)
        case .sweep: a = CGPoint(x:b.minX,y:b.minY); z = CGPoint(x:b.midX,y:b.maxY)
        }
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: colors.map { color($0) } as CFArray, locations: nil) {
            local {
                cg.addPath(p)
                cg.clip(using:.evenOdd)
                cg.drawLinearGradient(gradient,start:a,end:z,options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
            }
        }
        if width > 0 { edge(p, stroke, width) }
    }
    private func flecks(_ p: CGPath, _ n: Int, _ strength: CGFloat = 0.17) {
        guard textured else { return }
        let b = p.boundingBoxOfPath
        var seed: UInt64 = 91573
        func dice() -> CGFloat {
            seed = seed &* 16807 % 2147483647
            return CGFloat(seed) / 2147483647
        }
        local {
            cg.addPath(p)
            cg.clip(using:.evenOdd)
            for c in [0xffefd3,0x49210c] {
                cg.setFillColor(color(c,strength))
                for _ in 0..<n {
                    let x = b.minX + dice()*b.width, y = b.minY + dice()*b.height
                    cg.addRect(CGRect(x:x, y:y, width:1+dice()*2.7, height:0.65+dice()*0.8))
                }
                cg.fillPath()
            }
        }
    }
    private func rivet(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat = 2.1) {
        paint(disc(x,y,r), gold, 0.85, 0x774421, .diagonal)
        ink(disc(x-r*0.24,y-r*0.32,r*0.40),pearl)
    }
    private func flash(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ alpha: CGFloat) {
        guard alpha > 0 else { return }
        local {
            cg.translateBy(x:x,y:y)
            ink(path([-r,0, -r*0.18,-r*0.16, 0,-r, r*0.18,-r*0.16, r,0, r*0.18,r*0.16, 0,r, -r*0.18,r*0.16]),0xffffec,alpha)
        }
    }
    func clock(_ time: Date) {
        pivot(50, 55, 5 * sin(3 * .pi * u) - 2.5 * u) { watch(time) }
    }
    func watch(_ time: Date?) {
        let clock = time != nil
        let y: CGFloat = 56
        if clock {
            for side in [0, 1] {
                pivot(50,y,side == 0 ? 39 : -39) {
                    paint(box(45,92,10,12,2),brass,1.3,umber,.x)
                }
            }
        }
        // Winding bow, neck and a stepped, bevelled metal casing.
        let ring = CGMutablePath()
        ring.addPath(disc(50,11.5,9.6)); ring.addPath(disc(50,11.5,5.5))
        paint(ring,[0xffefa6,0xffb323,0x995214,0xf5a832],1.3,umber,.diagonal)
        paint(box(44.5,10.8,11,8,1.3),brass,1.1,umber,.x)
        line([46,12,53,12],0xffe78d,1.5)
        paint(disc(49,y+1.7,41.7),[0xf89e23,0xae4b00,0x562407],2,0x2a120a,.sweep)
        paint(disc(50.4,y-0.7,40.7),[0xfffbad,0xffb41c,0x984111,0xf4a426,0x6f2806],1,0x83420e,.diagonal)
        for i in 0..<20 {
            pivot(50,y,CGFloat(i)*18) {
                line([50,16,50,18.4],0xfff1aa,1.1,0.56)
            }
        }
        paint(disc(50.6,y-0.5,37.6),[0xfff7a7,0xe08610,0x95410a,0xffcd4c],1.3,0x873805,.diagonal)
        paint(disc(50.6,y-0.4,34.5),[0x7f4319,0xde8c33,0xf5c662],1.25,umber)
        paint(disc(51,y,32.4),[0xb9916d,0xffdfb1,0xffedca,0xffffed],0,umber,.sweep)
        flecks(disc(51,y,32),20,0.08)
        local {
            cg.translateBy(x:51,y:y)
            let count = clock ? 60 : 32
            for i in 0..<count {
                let major = i % (clock ? 5 : 4) == 0
                let hour = i % (count/4) == 0
                if !textured && !major {continue}
                pivot(0,0,360 * CGFloat(i) / CGFloat(count)) {
                    let length: CGFloat = hour ? (clock ? 6 : 7) : major ? 4.8 : 2.2
                    line([0,-30.4,0,-30.4+length],0x583624,hour ? 2.1 : major ? 1.55 : 0.8,major ? 1:0.6)
                }
            }
            if let t = time {
                let parts = Calendar.current.dateComponents([.hour,.minute,.second], from:t)
                let m = CGFloat(parts.minute ?? 0) + CGFloat(parts.second ?? 0)/60
                let h = CGFloat((parts.hour ?? 0)%12) + m/60
                for (ang,howLong,w) in [(h*30,CGFloat(17),CGFloat(4.9)),(m*6,CGFloat(23),CGFloat(3.6))] {
                    pivot(0,0, ang) {
                        line([1,4,1,-howLong+1],0x865a34,w+1,0.5)
                        line([0,4,0,-howLong],0x261d19,w)
                        line([-0.7,0,-0.7,-howLong],0x766e69,1)
                    }
                }
                if u > 0.01 {
                    pivot(0,0,CGFloat(parts.second ?? 0)*6) {
                        line([0,7,0,-25],0xce3917,1.6,u)
                    }
                }
            } else {
                // A fine compass rose behind a two-piece enamelled needle.
                for i in 0..<8 {
                    pivot(0,0,CGFloat(i)*45) {
                        let l:CGFloat = i%2 == 0 ? 21 : 14
                        ink(path([-3.7,0, 0,-l, 0,0]),0xb18454,0.64)
                        ink(path([3.7,0, 0,-l, 0,0]),0xc29963,0.3)
                    }
                }
                pivot(0,0,42-78*u-17*sin(.pi*u)) {
                    ink(path([2,-29,9,3,1,30,-5,2]),0x6c391d,0.44)
                    for s in 0...1 {
                        pivot(0,0,180*CGFloat(s)) {
                            let n = path([-6.2,0,0,-30,6.2,0])
                            paint(n,s == 0 ? [0xff5c36,0xda030a]:[0x272323,0x6c6158],1.1,s == 0 ? 0x890d0e:0x150f09)
                            ink(path([0,0,0,-29,6,0]),s == 0 ? 0xa7050c : 0x191718)
                            line([-4.6,-3,-0.4,-24],s == 0 ? 0xffb769:0xbaa793,1.25)
                        }
                    }
                }
            }
            ink(disc(0,0,5.8),0x413129)
            rivet(0,0,3.65)
        }
        let glint = CGMutablePath()
        glint.addArc(center:CGPoint(x:50.6,y:y),radius:38.8,startAngle:3.6,endAngle:4.48,clockwise:false)
        edge(glint,0xffffd6,2)
        flash(25+13*u,27-7*u,6,0.45+u*0.4)
    }

    func envelope() {
        let open = min(1,u*1.65)
        let lift = max(0,(u-0.32)/0.68)
        let y:CGFloat = 17+14*open
        let base:CGFloat = 84+5*open
        let crease = y+46-open*72
        let envelope = box(4,y,92,base-y,4)
        paint(envelope,[0xdcb381,0x986239,0xf0bc73],2,dark)
        func flap() {
            let shape=path([5,y+2, 8,y, 92,y, 95,y+2, 52,crease, 48,crease])
            if crease > y+2 {
                ink(path([5,y+3, 95,y+3, 52,crease+4, 48,crease+4]),0x663712,0.5)
                paint(shape,paper,1.15,0x9d572d,.sweep)
                line([6,y+2, 50,crease-3, 94,y+2],0xfffffb,2)
                line([9,y+2.3,91,y+2.3],0xffffff,1.7)
            } else {
                paint(shape,[0xffe3a7,0xd3975b],1.3,0x773e24)
            }
            flecks(shape,18,0.1)
        }
        if crease <= y+2 { flap() }
        if lift > 0 {
            let top = y+33-48*lift
            pivot(50,base,-3*lift) {
                paint(box(15,top,70,min(47,base-top-3),2),[0xffffff,0xfff1c7],1,0xaa7745)
                line([22,top+7,45,top+7],0x347776,2.6)
                for i in 0...2 {
                    let row = top+13+CGFloat(i)*5
                    line([22,row,64+CGFloat(i%2)*10,row],0xa38062,1.7)
                }
            }
        }
        let cross = (base+y)/2+3
        paint(path([4,y+3,49,cross,95,y+3,96,base-4,92,base,8,base,4,base-4]),[0xfff6d0,0xebae64],1.4,0x97511c,.diagonal)
        let pocket = path([5,base-2, 44,cross-6, 56,cross-6, 95,base-2, 92,base, 8,base])
        paint(pocket,paper,1.1,0xb7763f,.diagonal)
        line([8,base-4, 48,cross-3, 52,cross-3,92,base-4],0xfffcdb,1.5)
        line([6,y+5, 6,base-5],0xfffdd6,2.2)
        if crease > y+2 { flap() }
        // The wax stays on the pocket while the letter lifts clear.
        let waxY:CGFloat = 61+8*u
        local {
            cg.translateBy(x:50,y:waxY)
            cg.rotate(by:-0.14)
            ink(disc(1,2,13.8),0x612719,0.58)
            let seal = path([-13,4, -13,-5, -8,-9, -6,-13, 2,-13, 6,-11, 12,-9, 13,-2, 12,5, 7,11, 1,13, -6,12])
            paint(seal,[0xff5235,0xd40806,0x79000a],1.35,0x620c06,.diagonal)
            paint(disc(0,0,9.1),[0x8c0801,0xe2130c],1.3,0x680507)
            edge(disc(0,-0.3,10.2),0xff6442,1.6,0.9)
            ink(path([-5,0,0,-6,5,0,0,5]),0xf1311d)
            ink(path([-5,0,0,-6,0,0]),0xff9e58)
        }
    }

    func folder() {
        paint(path([8,84, 2,25, 5,22, 39,22, 46,29, 90,29, 93,32, 89,85, 86,88, 11,88]),[0xfac05a,0x9e4b10],1.8,umber)
        paint(path([10,84, 8,16, 11,13, 41,13, 48,20, 86,20, 89,22, 87,85]),[0xffd14c,0xe69117,0x773705],1.5,0x88420c,.sweep)
        line([10,19,11,15,40,15,47,22],0xffffaf,2)
        for i in 0...2 {
            let index=CGFloat(i)
            pivot(54,75,(2+index*3)+(index-1)*18*u) {
                let top=9+index*8-2.6*u
                let x: CGFloat = 38-index*8
                let w: CGFloat=45+6*index
                paint(box(x,top,w,59,1),[0xfffefa,0xf3d8b4,0xc79a69],1.1,0x89502a)
                for row in 0..<3 {
                    let y=top+6+CGFloat(row)*6
                    line([x+6,y,x+w-5,y],row == 0 && i==0 ? 0x829e99:0xb38969,1.65,0.8)
                }
                line([x+1.5,top+9,x+1.5,top+1.5,x+w-2,top+1.5],0xfffefa,1.6)
            }
        }
        let top:CGFloat=36+15*u
        let l:CGFloat=15+3*u
        let cover = path([8,85,l,top+3,l+3,top,94,top,98,top+4,90,86,87,89,11,89])
        ink(path([9,84,l-1,top-2,89,top-2,87,82]),0x74320b,0.38)
        paint(cover,[0xffdf58,0xffb122,0xe57d05,0xbd5502],1.8,0x6f3005,.diagonal)
        flecks(cover,71,0.11)
        line([10,85,l+1.5,top+4,l+4,top+1.6,94,top+1.6,96,top+3.3],0xffffb8,2.5)
        line([12,86,87,86,95,top+5],0xf4a019,1.7)
        local {
            cg.setLineDash(phase:0,lengths:[3,2])
            line([14,82,l+5,top+5,92,top+5,85,83,14,83],0xb87512,1.05,0.67)
        }
        if u > 0.01 { flash(19+u*58,top+1,5,sin(.pi*u)) }
    }

    func journal() {
        paint(box(8,8,83,89,9),[0x277361,0x0a4541,0x06241d],2,0x120e06)
        paint(box(16,79,71,14,4),[0xa65321,0xffeda3,0xa86121,0xf5c36c,0x703015],1.4,0x281d13)
        line([23,88,84,88],0x7a4517,1.5)
        line([21,91,85,91],0xffed9a,1.15)
        let leaf:CGFloat = 11*u
        paint(box(17,6,69,78,3),paper,1.4,umber)
        if u > 0 {
            for i in 0...3 {
                let y=17+CGFloat(i)*18
                line([70,y,81,y],0xbb8858,1)
            }
        }
        local {
            cg.translateBy(x:12,y:4)
            cg.scaleBy(x:1-u*0.15,y:1)
            cg.translateBy(x:-12,y:-4)
            let front=box(10,4,80,81,5)
            paint(front,[0x5ddbc0,0x1f9887,0x087269,0x004039],2,0x092722,.diagonal)
            flecks(front,130,0.15)
            edge(box(28,8,57,72,3),0x00423f,1.7)
            edge(box(30,10,54,68,2),0x65dab5,0.95,0.75)
            line([13,14,15,6,83,6],0xbbeeb4,1.45)
            // Rounded leather spine with brass bands.
            let spine=path([8,90,5,15,8,9,15,4,26,4,28,85,17,85,12,87,10,92])
            paint(spine,[0x03544e,0x3bb6a3,0x207c73,0x013732],1.2,0x093633,.x)
            line([18,6,20,82],0x7be3bb,1.3,0.57)
            for y:CGFloat in [19,63] {
                let band=path([6,y+5,11,y,18,y-2,26,y-2,27,y+5,18,y+5,12,y+7,6,y+12])
                paint(band,brass,0.9,umber,.x)
                line([7,y+6,12,y+1,18,y-1,25,y-1],pearl,1.1)
            }
            for corner in 0..<4 {
                local {
                    cg.translateBy(x:corner%2 == 0 ? 28:89, y:corner<2 ? 4:84)
                    cg.scaleBy(x:corner%2 == 0 ? 1:-1,y:corner<2 ? 1:-1)
                    let cap=path([0,0,14,0,14,5,8,5,5,8,5,13,0,13])
                    paint(cap,gold,1.1,0x754113,.sweep)
                    line([1,11,1,1,13,1],0xfff6be,1.3)
                    rivet(3,3,1.3)
                }
            }
            let claspX:CGFloat=61+leaf
            let shift:CGFloat=7*u
            pivot(90,43,15*u) {
                ink(box(claspX,36-shift,33,22,3),0x041817,0.65)
                paint(box(claspX,33-shift,34,21,2),[0xfff9a6,0xffbb1d,0xffd955,0xa9530a],1.55,umber)
                line([claspX+2,50-shift,claspX+2,35-shift,claspX+32,35-shift],pearl,1.4)
                paint(box(claspX+5,37-shift,13,13,2),[0x924b12,0x56250a],1,pearl)
                paint(box(claspX+7,38-shift,9,8,1),gold,0.7,0x804505,.sweep)
                line([claspX+22,35-shift,claspX+22,51-shift],0x975b15,1.5)
            }
        }
        flash(66+leaf,35-9*u,6,0.38+u*0.59)
    }

    func camera() {
        paint(box(11,14+u*5,17,11,2),nickel,1.5,dark,.x)
        line([13,16+u*5,25,16+u*5],pearl,1.2)
        paint(box(74,18,15,6,1),nickel,1,dark,.x)
        let base = box(3,22,94,64,6)
        paint(base,[0x8b7865,0xf2e9d9,0xa48f7c,0x6e6054,0xd7c9b9,0x817064],1.9,dark,.x)
        let leather=box(3,38,94,39,3)
        paint(leather,[0x171616,0x554d46,0x222221,0x373331,0x201f1f],1.4,dark,.x)
        flecks(leather,150,0.21)
        line([5,40,12,41,94,41],0x70685c,1.6)
        line([4,78,12,80,93,80],pearl,1.4)
        line([6,25,12,23.8,92,23.8],0xffffed,1.55)
        paint(path([33,23,39,15,43,13,66,13,70,15,75,24]),nickel,1.25,dark,.diagonal)
        paint(box(43,16,23,6,1),[0xe7d8cc,0x988878],0.7,0x665849)
        paint(box(78,27,14,9,1),[0x2a2421,0x394d58,0x0a1012],1.3,0x554c3a)
        line([80,29,87,29],0xbcf6ff,1.2)
        ink(box(46,29,24,5,1),0x332d25)
        rivet(37,31,2)
        paint(disc(23,47,2.8),[0xffdcb5,0xe1240c],1,0x2f1713)
        let x:CGFloat = 63
        let y:CGFloat = 61
        ink(disc(x-4,y+1,29.2),0x140f0c,0.72)
        paint(disc(x-2,y,28.2),nickel,1.6,dark,.x)
        paint(disc(x,y,26.7),[0x292321,0x6b6259,0x191513],1.6,dark,.sweep)
        for j in 0..<45 {
            pivot(x,y,CGFloat(j)*8) { line([x,35.5,x,39],0xffedc7,1,0.45) }
        }
        paint(disc(x,y,23.2),nickel,1,dark,.sweep)
        paint(disc(x,y,19),[0x3b3b49,0x090918,0x050611,0x29264e],1.6,dark,.diagonal)
        let rad:CGFloat=13-u*3
        pivot(x,y,80*u) {
            for i in 0..<7 {
                pivot(x,y,CGFloat(i)*360/7) {
                    line([x-7,y-rad+1,x+6,y-rad-2],0x7877a5,1,0.64)
                }
            }
        }
        ink(disc(x,y,rad),0x070515)
        paint(disc(x-6+u*10,y-7,5),[0xffffff,0x8f98d2,0x5533a1],0,dark,.diagonal)
        ink(disc(x-11+u*12,y-4,1.9),0xffe4ff)
        line([x+4,y+11,x+8,y+9,x+10,y+6],0x9289e4,1.9,0.8)
        flash(x-8+u*10,y-9,9,sin(.pi*u))
        flash(84,31,7,u*0.86)
    }

    func gear() {
        func toothRing(_ radius:CGFloat, _ bore:CGFloat, _ offset:CGFloat) -> CGPath {
            var xy = [CGFloat]()
            let tooth:[(CGFloat,CGFloat)] = [(-22.5,35),(-13,35),(-10,radius-2),(-8,radius),(8,radius),(10,radius-2),(13,35),(22.5,35)]
            for j in 0..<8 {
                for (a,r) in tooth {
                    let t=(CGFloat(j)*45+a)*CGFloat.pi/180
                    xy += [50+r*cos(t), 50+offset+r*sin(t)]
                }
            }
            let result=CGMutablePath()
            result.addPath(path(xy))
            result.addPath(disc(50,50+offset,bore))
            return result
        }
        pivot(50,50,65*u) {
            paint(toothRing(46,18.5,3),[0x1c1b19,0x90806f,0x443b32],2,dark,.x)
            let ring=toothRing(46,19.4,0)
            paint(ring,[0xfff7e7,0xc2b7a9,0x766e66,0xa79987,0x554e43],1.6,0x44392c,.diagonal)
            for i in 0..<8 {
                pivot(50,50,CGFloat(i)*45) {
                    paint(path([41,17,44,6,56,6,59,17]),[0x918a80,0xe5dacb,0xa79c8e],0,dark,.x)
                    line([42,16,44,5,56,5],pearl,1.7,0.94)
                    line([56,6,58,16],0x675849,1.7)
                }
            }
            let front = CGMutablePath()
            front.addPath(disc(50,50,34.4)); front.addPath(disc(50,50,21))
            paint(front,[0xf8f2ea,0xd3c7b7,0x9b9081,0x746758,0xaf9d85],1.4,0x514a41,.sweep)
            flecks(front,145,0.24)
            edge(disc(50,50,33),0xfffae7,1.8,0.79)
            edge(disc(50,50,23),0xfff5e3,1.1,0.63)
            for j in 0..<4 {
                pivot(50,50,CGFloat(j)*90) {
                    paint(disc(50,22,2),[0x6a6053,0xf8eedc],0.65,0x625649,.diagonal)
                    line([49,21,51,23],0x514738,0.85)
                }
            }
        }
        flash(25+30*u,25-8*u,6,0.44+u*0.45)
    }

    func chest() {
        let lidTop:CGFloat=23-19*u
        let gap:CGFloat=50-23*u
        let wood=[0xdd8738,0x964116,0x5b1c08,0x773813]
        let copper=[0xffc366,0xc05e21,0x73320b,0xe98034,0x703510]
        let body = box(7,43,86,44,4)
        paint(body,wood,2.2,dark)
        for j in 0...2 {
            let row:CGFloat=52+CGFloat(j)*11
            paint(box(9,row,82,10,1),[0xc16121,0x8f3a15,0x582508],1,0x46220b,.diagonal)
            line([10,row+1,89,row+1],0xf1a449,1,0.55)
        }
        flecks(body,140,0.24)
        paint(box(5,82,90,6,1),copper,1.2,umber)
        let lining = path([6,gap,94,gap,91,49,93,53,7,53,9,49])
        paint(lining,[0x4c2010,0x281008,0x693009,0x210e07],1.35,0x421b0e)
        if gap<47 {
            for x:CGFloat in [10,87] {
                line([x,gap,x,49],0xb7702b,2.4)
            }
            line([13,gap+4,84,gap+4],0x974919,1.4)
        }
        if u > 0 {
            for j in 0..<7 {
                let x:CGFloat=15+CGFloat(j)*11
                let y:CGFloat=50-u*CGFloat(j%3+1)*2
                paint(disc(x,y,6),j==3 || j==5 ? [0x8df9ea,0x0e9985]:gold,0.9,0x7c4109)
            }
        }
        let lid = path([5,gap,5,lidTop+13,9,lidTop+5,17,lidTop,82,lidTop,91,lidTop+5,95,lidTop+12,95,gap])
        paint(lid,[0x632009,0xdd8337,0xa14b1f,0x51220e],1.9,dark)
        flecks(lid,55,0.2)
        line([11,lidTop+6,89,lidTop+6],0xefaa5e,1.2)
        line([9,lidTop+13,90,lidTop+13],0x633111,1.5)
        line([9,lidTop+14,90,lidTop+14],0xee9242,1)
        for x:CGFloat in [16,75] {
            paint(box(x,52,9,35,1),copper,1,umber,.x)
            paint(box(x,lidTop,9,gap-lidTop,2),copper,1,umber,.x)
            rivet(x+4,79);rivet(x+4,lidTop+10)
        }
        paint(box(3,51,94,8,2),[0xe79a48,0x9d441b,0x4c1f0e],1.4,dark)
        paint(box(3,gap-5,94,8,2),[0xffbb51,0xb5571e,0x6c2a09],1.1,umber)
        for x:CGFloat in [20,79] { rivet(x,gap-1) }
        paint(box(40,51,20,21,2),brass,1.8,dark,.diagonal)
        paint(box(43,53,14,16,2),gold,1.2,umber)
        ink(disc(50,60,3),dark)
        ink(path([50,59,47,66,53,66]),dark)
        paint(box(42,gap-10,16,13,2),gold,1.1,umber)
        line([44,gap-8,56,gap-8],pearl,1.65)
        flash(63,40-8*u,8,u);flash(36,39,5,u)
    }

    func terminal() {
        let ivory=[0xfff5c9,0xe5b788,0xb88862,0x7b5636]
        paint(box(12,67,76,14,2),ivory,1.7,dark)
        let casePath=box(8,6,84,65,7)
        paint(casePath,ivory,1.8,dark,.diagonal)
        flecks(casePath,80,0.17)
        line([10,61,10,14,15,8,84,8],0xfffcec,2.3)
        paint(box(14,11,72,52,4),[0x977854,0xb59369,0xffefbd],1.2,0x6d4a2d)
        let glass=box(18,14,64,46,5)
        paint(glass,[0x041312,0x104644,0x051f22,0x081616],2,0x201f1b,.diagonal)
        ink(glass,0x39ffb2,0.13*u)
        if textured {
            for j in 0...15 {
                let y = 18 + CGFloat(j)*2.45
                line([22,y,78,y],0x59ffbc,0.55,0.17)
            }
        }
        let caret:[CGFloat] = [31,27,43,36,31,45]
        line(caret,0x22ffa1,8,0.22)
        line(caret,0x68ffca,4.1)
        let x:CGFloat=51+u*7
        line([x,45,x+11,45],0x79ffcf,3.9)
        if u>0 { line([50,38,50,44],0x79ffcf,3.8,u) }
        line([21,24,22,19,26,17,64,17],0xe4fffd,1.7,0.4)
        ink(path([55,16,77,16,80,20,80,39]),0xffffff,0.08)
        rivet(15,65,1.7)
        ink(box(71,64,10,2.5),0x39855f)
        ink(box(71,64,10,2.5),0x55ff97,u)
        paint(box(5,83,90,10,2),ivory,1.5,dark)
        paint(path([14,72,86,72,95,84,5,84]),[0xebc297,0xffefc9],1.1,0x694428)
        for row in 0..<2 {
            for j in 0..<9 {
                let y=CGFloat(row*6)+72+(row==0 && j==5 ? u*2:0)
                let x=CGFloat(j*8+14)
                if row==1 && (3...5).contains(j) {continue}
                paint(box(x,y,row==1 && j==2 ? 30:6,5,0.8),[0x8c8172,0x322e2b],0.85,0x32231a)
            }
        }
        line([8,85,92,85],pearl,1.45)
    }
}
