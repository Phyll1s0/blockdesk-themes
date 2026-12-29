import AppKit

/// A charcoal cassette deck with fluorescent paper labels. Draw directly into
/// the shelf's y-up coordinate system, 100 units per cell, at any display scale.
struct TapeRail {
    private let base = Skin.current.base
    private let face = Skin.current.surface
    private let lime = Skin.current.accent
    private let red = Skin.current.signal
    private let paper = Skin.current.ink
    private let black = 0x070709

    private func canvas(_ r:NSRect, _ u:CGFloat, _ draw:(CGContext)->Void) {
        guard let cg=NSGraphicsContext.current?.cgContext else{return}
        cg.saveGState()
        defer{cg.restoreGState()}
        cg.translateBy(x:r.minX,y:r.minY)
        cg.scaleBy(x:u,y:u)
        draw(cg)
    }

    private func polygon(_ v:[CGFloat]) -> NSBezierPath {
        let p=NSBezierPath()
        p.move(to:.init(x:v[0],y:v[1]))
        for i in stride(from:2,to:v.count,by:2) {p.line(to:.init(x:v[i],y:v[i+1]))}
        p.close()
        return p
    }

    private func fill(_ p:NSBezierPath, _ color:Int, _ alpha:CGFloat=1) {
        lakeColor(color,alpha).setFill()
        p.fill()
    }

    private func stamp(_ p:NSBezierPath, _ color:Int, border:CGFloat=3.8) {
        fill(p,color)
        lakeStroke(p,lakeColor(black),border)
    }

    private func disk(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat) -> NSBezierPath {
        NSBezierPath(ovalIn:NSRect(x:x-radius,y:y-radius,width:radius*2,height:radius*2))
    }

    private func slash(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ lean:CGFloat) -> NSBezierPath {
        polygon([x,y,x+w,y,x+w+lean,y+h,x+lean,y+h])
    }

    private func turn(_ cg:CGContext,_ degrees:CGFloat) {
        cg.translateBy(x:50,y:50)
        cg.rotate(by:degrees * .pi/180)
        cg.translateBy(x:-50,y:-50)
    }

    func hint(_ label:String,center:NSPoint,size:CGFloat) {
        let text=NSAttributedString(string:label,attributes:[
            .font:NSFont.systemFont(ofSize:size,weight:.heavy),.foregroundColor:lakeColor(black),.kern:0.24])
        let m=text.size(), w=ceil(m.width)+45, h=ceil(m.height)+12
        let r=NSRect(x:round(center.x-w/2),y:round(center.y-h/2),width:w,height:h)
        canvas(r,1) { _ in
            stamp(slash(3,-3,w-7,h,7),red,border:2.8)
            stamp(slash(-1,0,w-7,h,7),lime,border:2.8)
            fill(polygon([8,5,11,h-5,18,h/2]),black)
            for i:CGFloat in [0,4] {fill(slash(w-14+i,4,2,h-8,4),black)}
            text.draw(at:.init(x:round(w/2-m.width/2),y:round(h/2-m.height/2)))
        }
    }

    func bezel(_ r:NSRect,cell:CGFloat) {
        let u=cell/100
        canvas(r,u) { cg in
            let w=r.width/u, h=r.height/u
            let outline=polygon([0,12,12,0,w-26,0,w,26,w,h-13,w-13,h,26,h,0,h-26])
            fill(outline,black)
            lakeStroke(outline,lakeColor(black),3)
            let shell=polygon([3,14,14,3,w-28,3,w-3,28,w-3,h-14,w-14,h-3,28,h-3,3,h-28])
            lakeGradient(shell,[0x48474b,face,base,face],angle:-90)
            lakeStroke(shell,lakeColor(paper,0.28),1.4)
            cg.saveGState()
            shell.addClip()

            // One batched halftone screen, plus short, irregular tape scuffs.
            let dots=NSBezierPath(), scuffs=NSBezierPath()
            for i in 0..<Int(w/9) {
                let x=CGFloat(i)*9, y=CGFloat(i%2)*4
                for j in 0..<4 {
                    dots.append(disk(x,h-14-CGFloat(j)*8-y,2.4-CGFloat(j)*0.38))
                }
                if i%3==1 {
                    let offset=CGFloat(i*11%9)
                    scuffs.append(slash(x,h-4-offset,CGFloat(4+i*19%53),0.85,2))
                    scuffs.append(slash(x,9+offset,CGFloat(5+i*47%29),0.75,2))
                }
            }
            fill(dots,black,0.52)
            fill(scuffs,paper,0.21)
            fill(slash(0,h-10,w,4,2),black)
            fill(slash(0,6,w,5,2),black)

            for far in [false,true] {
                cg.saveGState()
                if far {cg.translateBy(x:w,y:h);cg.rotate(by:.pi)}
                let span=min(0.34*w,172)
                fill(slash(-38,h-11,span+38,10,6),far ? red:lime)
                fill(polygon([0,h-63,10,h-52,10,h-29,33,h-6,31,h,0,h]),far ? red:lime)
                for k in 1...4 {
                    fill(slash(span-CGFloat(k)*10,h-12,4.7,12,7),black)
                }
                fill(slash(3,22,4,19,0),far ? lime:red)
                cg.restoreGState()
            }
            if w>300 {
                // A tiny strip of registration marks along the cassette spine.
                for k in 0..<7 {
                    let x=w*0.68+CGFloat(k)*8
                    fill(slash(x,h-10,CGFloat(k%3+2),7,3),paper,0.64)
                }
                fill(slash(26,4,63,6,5),paper,0.82)
                fill(slash(91,4,16,6,5),red)
                for i:CGFloat in [0,1,2] {fill(slash(w-41-i*15,h-11,10,9,6),lime)}
            }
            cg.restoreGState()
        }
    }

    func bay(_ r:NSRect,phase t:CGFloat,active:Bool,divider:Bool) {
        guard divider || t>0 || active else{return}
        canvas(r,r.width/100) { cg in
            if divider {
                for i in 0..<5 {fill(slash(-4,CGFloat(16+i*14),5,9,4),paper,0.64)}
            }
            guard t>0 || active else{return}
            let hue=active ? red:lime
            cg.setAlpha(active ? 1:t)
            let frame=polygon([0,10,9,0,87,0,95,8,100,92,91,101,15,101,6,92])
            stamp(frame,hue,border:4)
            fill(polygon([3,12,12,3,42,3,14,26]),black)
            fill(slash(20,0,50,11,6),black)
            for j:CGFloat in [0,1,2] {fill(slash(62+j*9,93,4,7,5),black)}
        }
    }

    func indicator(_ r:NSRect,active:Bool) {
        canvas(r,r.width/100) { _ in
            let n=active ? 3:1
            for i in 0..<n {
                let x=CGFloat(44+i*12-(n-1)*6)
                stamp(slash(x,2,10,7,4),active ? red:lime,border:1.2)
            }
        }
    }

    func art(_ tool:DockPiece,icon:NSImage?,in r:NSRect,phase t:CGFloat) {
        let u=r.width/100
        canvas(r,u) { cg in
            switch tool {
            case .program:
                // Tilt the whole printed sticker. Keep its logo, proportions
                // and transparent edges intact, including non-square artwork.
                turn(cg,4*t+2*sin(t * .pi))
                cg.setShadow(offset:.init(width:2.8*u,height:-4*u),blur:0,color:lakeColor(black).cgColor)
                icon?.draw(in:.init(x:0,y:0,width:100,height:100),from:.zero,operation:.sourceOver,
                           fraction:1,respectFlipped:false,hints:[.interpolation:NSImageInterpolation.high.rawValue])
            case .cabinet: folder(t)
            case .home: cassette(t,cg)
            case .all: index(t,cg)
            case .fold,.unfold: arrows(t,fold:tool == .fold)
            }
        }
    }

    private func folder(_ t:CGFloat) {
        stamp(polygon([5,15,3,82,9,89,40,89,50,80,86,80,92,74,92,16]),red)
        let y=70+23*t
        stamp(polygon([12,39,12,y-4,17,y,77,y,83,y-5,83,39]),paper,border:3)
        fill(slash(20,y-12,34,5,2),black)
        fill(slash(20,y-21,53,4,1),black)
        let h=62-16*t
        stamp(polygon([5,15,15,h-4,20,h+1,48,h+1,56,h-5,95,h-5,97,h-8,88,15,82,11,10,11]),lime)
        fill(slash(11,16,74,5,2),black,0.2)
        fill(slash(22,h-6,23,4,2),paper)
        fill(slash(52,23,26,12,4),black)
        for i:CGFloat in [0,5,13,17] {fill(slash(56+i,25,2,8,2),paper)}
    }

    private func cassette(_ t:CGFloat,_ cg:CGContext) {
        turn(cg,7-14*t)
        let shell=lakePath(.init(x:6,y:16,width:88,height:68),6)
        lakeStroke(shell,lakeColor(black),11)
        lakeStroke(shell,lakeColor(paper),6)
        fill(shell,face)
        fill(slash(11,71,78,9,0),black)
        fill(slash(13,73,47,5,4),red)
        fill(slash(63,73,10,5,4),lime)
        fill(slash(76,73,9,5,4),paper)
        let window=lakePath(.init(x:11,y:33,width:78,height:35),5)
        stamp(window,black,border:1.6)
        for x:CGFloat in [29,71] {
            fill(disk(x,51,14),paper)
            fill(disk(x,51,10),black)
            fill(disk(x,51,5),paper)
            for j in 0...2 {
                let a = (.pi * 2) * (CGFloat(j)/3+t*0.72)
                fill(disk(x+8*cos(a),51+8*sin(a),2.7),paper)
            }
        }
        fill(polygon([15,20,19,30,81,30,85,20]),paper)
        fill(slash(26,22,47,6,0),black)
        fill(disk(84,25,4),red)
    }

    private func index(_ t:CGFloat,_ cg:CGContext) {
        turn(cg,4+3*t)
        for i in -1...1 {for j in -1...1 {
            let offset:CGFloat=29+3*t
            let x=50+CGFloat(i)*offset,y=50+CGFloat(j)*offset
            let tile=lakePath(.init(x:x-12,y:y-12,width:24,height:24),4)
            stamp(tile,i==0 && j==0 ? red:i==j ? lime:paper,border:3)
            fill(slash(x-8,y-9,16,3,2),black,0.2)
        }}
    }

    private func arrows(_ t:CGFloat,fold:Bool) {
        let d:CGFloat=fold ? 1:-1
        for i in 0...1 {
            let y=50+d*(CGFloat(i)*24-11-7*t)
            let p=polygon([10,y+3*d,18,y+17*d,50,y+3*d,82,y+17*d,90,y+3*d,50,y-17*d])
            stamp(p,i==0 ? lime:paper,border:5)
        }
    }
}
