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
            let w=r.width/u,h=r.height/u
            func track(_ n:CGFloat) -> NSBezierPath {
                NSBezierPath(roundedRect:.init(x:n,y:n,width:w-2*n,height:h-2*n),
                             xRadius:27-n,yRadius:27-n)
            }
            let outline=track(0), rail=track(3)
            fill(outline,black)
            lakeStroke(outline,lakeColor(black),2)
            lakeGradient(rail,[0x46454d,face,base,base,0x26262d])
            lakeStroke(rail,lakeColor(paper,0.32),1.4)
            rail.addClip()
            // One continuous halftone surface under all the application icons.
            let dots=NSBezierPath()
            for i in 0..<Int(w/8) {
                let x=CGFloat(i)*8, y=CGFloat(i%2)*4
                for j in 0..<5 {
                    dots.append(disk(x,h-8-CGFloat(j)*8-y,2.5-CGFloat(j)*0.44))
                }
            }
            fill(dots,black,0.42)
            // Two wraps of print around a single object, no individual trays.
            for far in [false,true] {
                cg.saveGState()
                if far {cg.translateBy(x:w,y:h);cg.rotate(by:.pi)}
                let hue=far ? red:lime, length=min(w*0.37,116)
                fill(slash(-12,h-10,length,9,8),hue)
                for i:CGFloat in [0,1,2] {fill(slash(length-6+i*10,h-10,5,9,8),hue)}
                fill(polygon([0,h-56,8,h-42,8,h-30,28,h-9,28,h,0,h]),hue)
                cg.restoreGState()
            }
        }
    }

    func bay(_ r:NSRect,phase t:CGFloat,active:Bool,divider:Bool) {
        guard divider || t>0 || active else{return}
        canvas(r,r.width/100) { cg in
            if divider {
                fill(slash(-6,18,2.2,62,11),paper,0.48)
            }
            guard t>0 || active else{return}
            // A record peeks out from under the icon when it lifts.
            let hue=active ? red:lime
            cg.setAlpha(active ? 1:t)
            let disc=disk(50,51,47)
            fill(disc,hue,0.19)
            lakeStroke(disc,lakeColor(hue,0.55),2)
            for i:CGFloat in [0,1] {
                let p=NSBezierPath()
                let start=25+180*i+35*t
                p.appendArc(withCenter:.init(x:50,y:51),radius:48,startAngle:start,endAngle:start+62)
                p.lineCapStyle = .round
                lakeStroke(p,lakeColor(hue),5)
            }
        }
    }

    func indicator(_ r:NSRect,active:Bool) {
        canvas(r,r.width/100) { _ in
            let marks:[CGFloat]=active ? [32,44,56]:[44]
            for x in marks {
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
            case .cabinet: folder("Desktop",t,cg)
            case .home: cassette(t,cg)
            case .all: index(t,cg)
            case .fold,.unfold: arrows(t,fold:tool == .fold)
            }
        }
    }

    /// Unflipped AppKit target. Finder, the Dock and an exported ICNS can all
    /// use the same 100-unit artwork without sharing a view or a bitmap cache.
    func finderFolder(name:String, in rect:NSRect) {
        square(rect){cg in folder(name,0,cg)}
    }

    func appIcon(in rect:NSRect) {
        square(rect){cg in cassette(0,cg)}
    }

    private func square(_ rect:NSRect,_ draw:(CGContext)->Void) {
        guard !rect.isEmpty else{return}
        let side=min(rect.width,rect.height)
        let origin=NSRect(x:rect.midX-side/2,y:rect.midY-side/2,width:side,height:side)
        canvas(origin,side/100,draw)
    }

    // Symbols are intentionally drawn at small-icon stroke weights. No text,
    // folder name or path ever gets baked into a Finder icon.
    private enum Mark {
        case desktop, download, notes, pictures, audio, movies, tools, home, code, generic
        init(_ name:String) {
            switch name.lowercased() {
            case "桌面","desktop","finder","访达":self = .desktop
            case "下载","downloads","download":self = .download
            case "文稿","文档","笔记","notes","documents":self = .notes
            case "照片","图片","pictures","photos","images":self = .pictures
            case "声音","音乐","audio","music","sounds":self = .audio
            case "影像","影片","视频","movies","videos":self = .movies
            case "应用","应用程序","applications","apps":self = .tools
            case "用户","主目录","个人目录","home","~":self = .home
            case "项目","代码","projects","developer","code":self = .code
            default:self = .generic
            }
        }
    }

    private func folder(_ name:String,_ t:CGFloat,_ cg:CGContext) {
        let mark=Mark(name)
        let hue:Int
        switch mark {
        case .download,.movies: hue=red
        case .notes,.home: hue=paper
        case .pictures,.code: hue=0x77e9eb
        case .audio: hue=0xff98bc
        default: hue=lime
        }
        turn(cg,3+2*t)
        // The folder tab is cut from a second sheet. Keep the top silhouette
        // and thumb gap open even when Finder reduces the icon to 16 px.
        let back=NSBezierPath()
        back.move(to:.init(x:9,y:16))
        back.line(to:.init(x:6,y:78))
        back.curve(to:.init(x:14,y:86),controlPoint1:.init(x:6,y:83),controlPoint2:.init(x:9,y:86))
        back.line(to:.init(x:36,y:86))
        back.curve(to:.init(x:49,y:77),controlPoint1:.init(x:42,y:86),controlPoint2:.init(x:45,y:77))
        back.line(to:.init(x:82,y:77))
        back.curve(to:.init(x:89,y:70),controlPoint1:.init(x:86,y:77),controlPoint2:.init(x:89,y:75))
        back.line(to:.init(x:89,y:16));back.close()
        stamp(back,hue == red ? lime:red,border:4)
        fill(slash(11,77,23,3,2),paper,0.9)
        let h=69+11*t
        stamp(polygon([13,27,12,h-4,16,h,79,h,83,h-4,83,24]),paper,border:3)
        fill(slash(19,h-6,52,2,1),black,0.34)
        // A curved lip and a small diagonal crease echo a real document wallet.
        let front=NSBezierPath(),lip=60-10*t
        front.move(to:.init(x:8,y:23))
        front.line(to:.init(x:11,y:lip-8))
        front.curve(to:.init(x:20,y:lip),controlPoint1:.init(x:12,y:lip-2),controlPoint2:.init(x:14,y:lip))
        front.line(to:.init(x:56,y:lip))
        front.curve(to:.init(x:69,y:lip+5),controlPoint1:.init(x:62,y:lip),controlPoint2:.init(x:62,y:lip+5))
        front.line(to:.init(x:89,y:lip+5))
        front.curve(to:.init(x:95,y:lip-4),controlPoint1:.init(x:95,y:lip+5),controlPoint2:.init(x:96,y:lip+1))
        front.line(to:.init(x:88,y:22))
        front.curve(to:.init(x:79,y:14),controlPoint1:.init(x:87,y:16),controlPoint2:.init(x:84,y:14))
        front.line(to:.init(x:16,y:14))
        front.curve(to:.init(x:8,y:23),controlPoint1:.init(x:10,y:14),controlPoint2:.init(x:7,y:18))
        front.close()
        lakeStroke(front,lakeColor(black),5)
        fill(front,hue)
        cg.saveGState()
        front.addClip()
        fill(polygon([4,12,92,12,97,63,75,22,4,19]),black,0.16)
        fill(slash(12,lip-6,41,4,3),0xffffff,0.53)
        for i:CGFloat in [0,1,2] {fill(slash(64+i*7,23,3.6,10,6),black,0.90)}
        cg.translateBy(x:36,y:36-4*t)
        cg.scaleBy(x:1,y:1-0.19*t)
        cg.concatenate(.init(a:1,b:0,c:0.1,d:1,tx:0,ty:0))
        drawMark(mark)
        cg.restoreGState()
        lakeStroke(front,lakeColor(black),3)
    }

    private func drawMark(_ mark:Mark) {
        func line(_ xy:[CGFloat],_ width:CGFloat=4.2) {
            let path=NSBezierPath()
            path.move(to:.init(x:xy[0],y:xy[1]))
            for i in stride(from:2,to:xy.count,by:2){path.line(to:.init(x:xy[i],y:xy[i+1]))}
            path.lineCapStyle = .round
            lakeStroke(path,lakeColor(black),width)
        }
        switch mark {
        case .desktop:
            lakeStroke(NSBezierPath(roundedRect:.init(x:-14,y:-5,width:28,height:18),
                                    xRadius:3,yRadius:3),lakeColor(black),4)
            line([0,-5,0,-10]);line([-8,-11,8,-11])
        case .download:
            line([0,14,0,-3],5);line([-9,4,0,-5,9,4],5);line([-12,-12,12,-12])
        case .notes:
            line([-11,10,11,10]);line([-11,1,11,1]);line([-11,-8,3,-8])
        case .pictures:
            fill(disk(7,9,4.5),black)
            fill(polygon([-16,-10,-6,8,2,-3,7,2,16,-10]),black)
        case .audio:
            fill(disk(-8,-7,5.5),black);fill(disk(8,-4,5.5),black)
            line([-5,-7,-5,10,11,13,11,-4]);line([-5,7,11,10])
        case .movies:
            fill(polygon([-10,-13,13,0,-10,13]),black)
        case .tools:
            line([-11,-11,2,13],5);line([-1,9,11,-11],5);line([-13,-4,13,-4],4)
        case .home:
            line([-14,1,0,13,14,1]);fill(polygon([-10,1,0,9,10,1,10,-11,3,-11,3,-2,-3,-2,-3,-11,-10,-11]),black)
        case .code:
            line([-8,7,-15,0,-8,-7]);line([8,7,15,0,8,-7]);line([-3,-11,3,11])
        case .generic:
            fill(polygon([0,14,-14,-2,-4,-2,-7,-14,12,4,1,4,6,14]),black)
        }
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
        // An illustrated launch rocket over an LP replaces the old tile grid.
        turn(cg,4+8*t)
        let lp=disk(50,49,40)
        stamp(lp,black,border:7)
        lakeStroke(lp,lakeColor(paper),3.7)
        for radius:CGFloat in [24,29,34] {
            lakeStroke(disk(50,49,radius),lakeColor(paper,0.24),1.5)
        }
        let arc=NSBezierPath()
        arc.appendArc(withCenter:.init(x:50,y:49),radius:37,startAngle:100,endAngle:176)
        lakeStroke(arc,lakeColor(lime),4)
        // A swept fin and contrasting round viewport keep the launcher legible.
        cg.translateBy(x:3*t,y:3*t)
        fill(polygon([39,41,12,9,34,17,47,36]),red)
        fill(polygon([36,35,9,21,22,35]),lime)
        fill(polygon([43,32,25,5,39,13]),lime)
        stamp(polygon([33,54,20,53,33,68,48,68,64,50,65,33,49,20,49,34]),red,border:3)
        let rocket=NSBezierPath()
        rocket.move(to:.init(x:31,y:46))
        rocket.curve(to:.init(x:89,y:92),controlPoint1:.init(x:42,y:75),controlPoint2:.init(x:62,y:91))
        rocket.curve(to:.init(x:47,y:30),controlPoint1:.init(x:88,y:64),controlPoint2:.init(x:77,y:46))
        rocket.close()
        stamp(rocket,paper,border:4)
        stamp(disk(64,65,10),lime,border:4)
        fill(disk(67,69,3),0xffffff)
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
