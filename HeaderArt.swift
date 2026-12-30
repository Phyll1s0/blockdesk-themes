import AppKit

/// Artwork is part of the wallpaper view. The real status item is drawn separately.
enum HeaderArt {
    static func ornamentRect(_ b:NSRect,menuHeight:CGFloat)->NSRect{
        let top=b.maxY-max(0,menuHeight)
        let height=min(max(0,top-b.minY),min(52,max(22,(b.width/33).rounded())))
        return NSRect(x:b.minX,y:top-height,width:b.width,height:height)
    }

    // Older banners sometimes include an opaque background. Keep it very faint
    // so a legacy pack cannot paint a second menu beneath the system one.
    private static let densities=NSCache<NSImage,NSNumber>()
    private static func weight(_ image:NSImage)->CGFloat{
        if let cached=densities.object(forKey:image){return CGFloat(cached.doubleValue)}
        guard let source=image.cgImage(forProposedRect:nil,context:nil,hints:nil),
              let mask=CGContext(data:nil,width:32,height:8,bitsPerComponent:8,bytesPerRow:128,
                                 space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels=mask.data else{return 0.38}
        mask.interpolationQuality = .medium
        mask.draw(source,in:CGRect(x:0,y:0,width:32,height:8))
        let coverage=withExtendedLifetime(mask){
            stride(from:3,to:1024,by:4).reduce(0){$0+Int(pixels.load(fromByteOffset:$1,as:UInt8.self))}
        }
        let strength:CGFloat=coverage>256*170 ? 0.14:0.52
        densities.countLimit=24
        densities.setObject(NSNumber(value:Double(strength)),forKey:image)
        return strength
    }
    static func ornament(in bounds:NSRect,menuHeight:CGFloat,skin original:Skin){
        let s=original.appearance.bars?.tinted(original) ?? original
        let r=ornamentRect(bounds,menuHeight:menuHeight)
        let banner=s.layer("top")
        guard !r.isEmpty,banner != nil || s.appearance.bars?.top != nil,
              let g=NSGraphicsContext.current?.cgContext,g.boundingBoxOfClipPath.intersects(r) else{return}
        let strength=banner.map(weight) ?? 0.45
        let alpha=[0.0,0.7,1.0,0.82,0.0].map{CGColor(gray:1,alpha:CGFloat($0)*strength)}
        guard let fade=CGGradient(colorsSpace:CGColorSpaceCreateDeviceGray(),colors:alpha as CFArray,
                                  locations:[0,0.12,0.32,0.56,1]) else{return}
        g.saveGState();defer{g.restoreGState()}
        g.clip(to:r)
        g.beginTransparencyLayer(in:r,auxiliaryInfo:nil)
        if let banner{
            BarPaint.strip(banner,in:r,cap:s.appearance.bars?.topCap,fit:s.appearance.bars?.topFit)
        }else{
            g.saveGState()
            g.translateBy(x:r.minX,y:r.minY)
            let w=r.width,h=r.height
            if let style=s.appearance.bars?.top,style != "classic"{atmosphere(style,w,h,s)}
            else if s.tape{tapeTrim(w,h,s)}
            else if s.modern{orbitalTrim(w,h,s)}
            else{cabinTrim(w,h,s)}
            g.restoreGState()
        }
        g.setBlendMode(.destinationIn)
        g.drawLinearGradient(fade,start:.init(x:r.midX,y:r.maxY),end:.init(x:r.midX,y:r.minY),options:[])
        g.endTransparencyLayer()
    }

    static func emblem(in r:NSRect, skin original:Skin) {
        let s=original.appearance.bars?.tinted(original) ?? original
        guard !r.isEmpty,let g=NSGraphicsContext.current?.cgContext else{return}
        g.saveGState();defer{g.restoreGState()}
        if let image=s.layer("mark"){BarPaint.fit(image,in:r);return}
        let scale=min(r.width,r.height)/24
        g.clip(to:r)
        g.translateBy(x:r.midX,y:r.midY)
        g.scaleBy(x:scale,y:scale)
        switch s.appearance.bars?.mark {
        case "none":return
        case "moon":
            let p=circle(-1,0,9.6)
            g.saveGState();p.addClip();p.append(circle(3.7,3.4,8.8));p.windingRule = .evenOdd
            gradient(p,[s.ink,s.signal],-54)
            g.restoreGState();spark(4.5,2.4,4.6,s.accent)
            return
        case "star":spark(0,0,11,s.signal);spark(6,5,3.2,s.accent);return
        default:break
        }
        if s.tape {g.rotate(by:0.12)}
        else if s.modern {g.rotate(by:0.42)}
        g.translateBy(x:-12,y:-12)
        if s.tape {cassette(s)}
        else if s.modern {planet(g,s)}
        else {cabin(s)}
    }

    private static func spark(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ c:Int) {
        let q=r*0.24
        fill(poly([x,y+r,x+q,y+q,x+r*0.8,y,x+q,y-q,x,y-r,x-q,y-q,x-r*0.8,y,x-q,y+q]),c)
    }

    private static func atmosphere(_ style:String,_ w:CGFloat,_ h:CGFloat,_ s:Skin) {
        if style=="minimal"{strip(0,0,w,0.8,s.ink,0.23);return}
        if style=="aurora" {
            for n in 0..<4 {
                let curve=NSBezierPath(),phase=CGFloat(n)*1.37
                for i in 0...90 {
                    let t=CGFloat(i)/90
                    let y=(0.3+0.21*sin(t*9+phase)+0.13*cos(t*15-phase))*h
                    let point=NSPoint(x:t*w,y:y)
                    if i==0{curve.move(to:point)}else{curve.line(to:point)}
                }
                let color=n%2==0 ? s.accent:s.signal
                lakeStroke(curve,lakeColor(color,0.095),1)
                curve.line(to:.init(x:w,y:0));curve.line(to:.zero);curve.close()
                NSGradient(colors:[lakeColor(color,0.115),lakeColor(color,0)])?.draw(in:curve,angle:-90)
            }
        }else{
            var last:NSPoint?
            for i in 0...Int(w/26) {
                let x=CGFloat(i)*26+CGFloat(i*13%9),y=CGFloat((i*19+i*i)%13)/13*h*0.78+2
                let pt=NSPoint(x:x,y:y)
                if let last,i%5 != 0{
                    let p=NSBezierPath();p.move(to:last);p.line(to:pt)
                    lakeStroke(p,lakeColor(s.accent,0.13),0.8)
                }
                if i%7==0{spark(x,y,2.7,s.signal)}
                else{fill(circle(x,y,0.65),s.ink,0.42)}
                last=pt
            }
        }
        shade(.init(x:0,y:0,width:w,height:1.4),[lakeColor(s.accent,0.13),lakeColor(s.accent,0.83),
              lakeColor(s.signal,0.8),lakeColor(s.accent,0.6),lakeColor(s.accent,0.15)],0)
    }

    private static func tapeTrim(_ w:CGFloat,_ h:CGFloat,_ s:Skin) {
        let dots=NSBezierPath()
        for i in 0..<Int(w/5) {
            let x=CGFloat(i)*5
            if min(x,w-x)>w*0.37 {continue}
            for j in 0...2 {
                let y=h-2-CGFloat(j)*4-CGFloat(i%2)*2
                dots.append(circle(x,y,1.15-CGFloat(j)*0.24))
            }
        }
        fill(dots,0x000000,0.43)
        strip(0,0,w,4,0x09090b)
        strip(0,1,w,1,s.ink,0.17)
        let end=min(w*0.21,226)
        fill(poly([0,1,end,1,end+3,4,5,4,0,9]),s.accent)
        fill(poly([w,1,w-end*0.6,1,w-end*0.6+3,4,w-6,4,w,10]),s.signal)
        for i in 0..<5 {
            let x=end+4+CGFloat(i)*7
            fill(poly([x,1,x+4,1,x+7,4,x+3,4]),i==4 ? s.signal:s.accent)
            let y=w-end*0.6-6-CGFloat(i)*6
            fill(poly([y,1,y+3,1,y+6,4,y+3,4]),i==4 ? s.accent:s.signal)
        }
        for x:CGFloat in [9,14,19,24] {
            fill(poly([x,1,x+2,1,x+5,4,x+3,4]),s.base)
        }
    }

    private static func orbitalTrim(_ w:CGFloat,_ h:CGFloat,_ s:Skin) {
        let light=lakeColor(s.accent,0.085),clear=lakeColor(s.accent,0)
        shade(.init(x:0,y:3,width:w,height:h-3),[light,clear,clear,light],0)
        strip(0,0,w,3.5,0x030810)
        shade(.init(x:0,y:1,width:w,height:1),[lakeColor(s.accent),lakeColor(s.accent,0.32),
              lakeColor(s.signal,0.89),lakeColor(s.accent,0.32),lakeColor(s.accent)],0)
        for d:CGFloat in [1,-1] {
            let x:CGFloat=d==1 ? 0:w
            fill(poly([x,1,x+12*d,1,x+21*d,3,x+6*d,3,x,9]),s.accent)
            fill(poly([x+21*d,1,x+75*d,1,x+78*d,3,x+27*d,3]),s.ink,0.75)
            for i in 0...2 {
                let a=x+d*(83+CGFloat(i)*6)
                fill(poly([a,1,a+3*d,1,a+5*d,3,a+2*d,3]),s.accent,0.92-CGFloat(i)*0.2)
            }
            for j in 0..<Int(w/32) {
                let a=x+d*(110+CGFloat(j)*12)
                strip(a,2,0.6,j%5==0 ? 2:1,s.accent,0.35)
            }
            for k in 0..<Int(w/64) {
                let y=CGFloat(k*7%11)
                let px=x+d*CGFloat((k*181+43)%Int(max(w/2,1)))
                fill(circle(px,k%2==0 ? 4+y:h-y, k%3==0 ? 0.8:0.5),s.ink,k%3==0 ? 0.35:0.24)
            }
        }
    }

    private static func cabinTrim(_ w:CGFloat,_ h:CGFloat,_ s:Skin) {
        let grain=NSBezierPath()
        for i in 0..<Int(w/9) {
            let x=CGFloat((i*107)%Int(max(w,1)))
            let y=5+CGFloat(i*41%103)/103*(h-5)
            let n=CGFloat(18+(i*19)%97)
            grain.append(poly([x,y,x+n*0.5,y+0.75,x+n,y,x+n*0.52,y-0.25]))
        }
        fill(grain,s.accent,0.047)
        strip(0,0,w,4,0x160b07)
        shade(.init(x:0,y:0.65,width:w,height:2.5),[lakeColor(0xffdf94),lakeColor(0xb66d2e),lakeColor(0x673618)])
        strip(0,4,w,0.5,s.accent,0.39)
        for d:CGFloat in [1,-1] {
            let x:CGFloat=d==1 ? 0:w
            let cap=poly([x,0,x+42*d,0,x+34*d,4,x+9*d,4,x+3*d,10,x,15])
            gradient(cap,[0xffe59e,0xb26a28,0xffd981,0x8c4316],-65*d)
            edge(cap,0x2b1407,0.65)
            fill(circle(x+4*d,4,1.9),0x5a2c0a)
            fill(circle(x+4*d,4.45,1.14),0xffedb4)
            for v:CGFloat in [49,56] {
                let u=x+d*v
                fill(poly([u-2,2,u,4,u+2,2,u,0]),s.accent)
            }
        }
    }

    private static func planet(_ g:CGContext,_ s:Skin) {
        let ring=NSBezierPath(ovalIn:.init(x:0.6,y:9.1,width:22.8,height:5.8))
        edge(ring,s.signal,1.5)
        let sphere=circle(12,12,7.1)
        gradient(sphere,[s.ink,s.accent,0x317ab9,0x4e3997],-50)
        edge(sphere,s.accent,0.65)
        g.saveGState()
        sphere.addClip()
        fill(poly([4,15,11,13,21,14,22,12,10,11,4,12]),s.ink,0.24)
        fill(circle(9.7,16.1,1.12),s.ink,0.9)
        g.restoreGState()
        g.saveGState()
        g.clip(to:.init(x:0,y:0,width:24,height:12))
        edge(ring,s.base,2.7)
        edge(ring,s.ink,1.45)
        g.restoreGState()
        fill(poly([5,19,6.5,19.5,7,21.5,7.5,19.5,9,19,7.5,18.5,7,17,6.5,18.5]),s.ink)
        fill(circle(17,5,1.15),s.signal)
    }

    private static func cassette(_ s:Skin) {
        let black=0x09090b
        let shell=poly([1.5,6,3.5,4,20.5,4,22.5,6,22.5,18,20.5,20,3.5,20,1.5,18])
        fill(shell,s.accent)
        edge(shell,black,1)
        fill(poly([3.5,10,5,8.5,19,8.5,20.5,10,20.5,15,19,16.5,5,16.5,3.5,15]),black)
        for x:CGFloat in [7.5,16.5] {
            fill(circle(x,12.5,2.6),s.ink)
            fill(circle(x,12.5,1.15),black)
        }
        strip(4,17.3,9,1.2,black)
        strip(13.5,17.3,6.5,1.2,s.signal)
        fill(poly([5,5.2,6.2,7.5,17.8,7.5,19,5.2]),black)
        fill(circle(16,6.4,0.85),s.signal)
    }

    private static func cabin(_ s:Skin) {
        let dark=0x371805
        strip(16,14,3.4,6,0xb76725)
        strip(15.6,19,4.3,1.6,s.accent)
        let front=poly([4,3.1,4,13.3,12,20.2,20,13.3,20,3.1])
        gradient(front,[s.accent,0xf4a747,0xac5121])
        edge(front,0xffc46e,1)
        for y:CGFloat in [6.4,9.8,13.2] {strip(4.5,y,15,0.76,dark,0.5)}
        let roof=poly([1,13,12,22,23,13,21.5,10.5,12,18.4,2.5,10.5])
        edge(roof,dark,1.9)
        gradient(roof,[0xffefa9,0xffbc4e,0xd67224])
        edge(roof,s.accent,0.7)
        strip(2.7,2,18.6,1.8,s.accent)
        strip(6,3.8,5.4,8.2,dark)
        strip(7,3.8,3.4,7.2,0x85501f)
        fill(circle(9.5,7,0.6),s.ink)
        strip(12.6,6.2,5.9,6,dark)
        strip(13.4,7,4.3,4.4,0xfff4a2)
        strip(15.1,7,0.8,4.4,0xa15a1b)
        strip(13.4,8.8,4.3,0.8,0xa15a1b)
    }

    private static func poly(_ p:[CGFloat])->NSBezierPath {
        let path=NSBezierPath()
        path.move(to:.init(x:p[0],y:p[1]))
        for i in stride(from:2,to:p.count,by:2){path.line(to:.init(x:p[i],y:p[i+1]))}
        path.close()
        return path
    }
    private static func circle(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat)->NSBezierPath {
        NSBezierPath(ovalIn:.init(x:x-r,y:y-r,width:2*r,height:2*r))
    }
    private static func strip(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ c:Int,_ a:CGFloat=1) {
        lakeColor(c,a).setFill();NSRect(x:x,y:y,width:w,height:h).fill()
    }
    private static func fill(_ p:NSBezierPath,_ c:Int,_ a:CGFloat=1) {
        lakeColor(c,a).setFill();p.fill()
    }
    private static func edge(_ p:NSBezierPath,_ c:Int,_ width:CGFloat) {
        lakeColor(c).setStroke();p.lineWidth=width;p.lineJoinStyle = .round;p.stroke()
    }
    private static func shade(_ r:NSRect,_ colors:[NSColor],_ angle:CGFloat = -90) {
        NSGradient(colors:colors)?.draw(in:r,angle:angle)
    }
    private static func gradient(_ p:NSBezierPath,_ colors:[Int],_ angle:CGFloat = -90) {
        NSGradient(colors:colors.map{lakeColor($0)})?.draw(in:p,angle:angle)
    }
}

/// Map a wide strip onto any width. Caps are specified as a percentage of the
/// source height. The artwork keeps its proportions on different display scales.
enum BarPaint{
    static func fit(_ image:NSImage,in box:NSRect,alpha:CGFloat=1){
        let s=image.size
        guard s.width>0,s.height>0,!box.isEmpty else{return}
        let f=min(box.width/s.width,box.height/s.height)
        let w=s.width*f,h=s.height*f
        image.draw(in:NSRect(x:box.midX-w/2,y:box.midY-h/2,width:w,height:h),from:.zero,operation:.sourceOver,
                   fraction:alpha,respectFlipped:false,hints:[.interpolation:NSImageInterpolation.high.rawValue])
    }
    static func strip(_ image:NSImage,in r:NSRect,cap:Int?,fit:String?){
        let w=image.size.width,h=image.size.height
        guard w>1,h>0,r.width>1,r.height>0 else{return}
        let scale=r.height/h
        let source=min(max(0,(w-1)/2),h*CGFloat(cap ?? 95)/100)
        let tip=min(source*scale,max(0,(r.width-1)/2))
        let middle=r.width-2*tip
        func slice(_ x:CGFloat,_ length:CGFloat,_ dest:CGFloat,_ width:CGFloat){
            if width<=0 || length<=0{return}
            image.draw(in:NSRect(x:r.minX+dest,y:r.minY,width:width,height:r.height),
                       from:NSRect(x:x,y:0,width:length,height:h),operation:.sourceOver,fraction:1,
                       respectFlipped:false,hints:[.interpolation:NSImageInterpolation.high.rawValue])
        }
        slice(0,source,0,tip)
        slice(w-source,source,r.width-tip,tip)
        let tile=(w-2*source)*scale
        if fit=="tile",tile>=1,middle/tile<1024{
            var x:CGFloat=0
            while x<middle{
                let width=min(tile,middle-x)
                slice(source,width/scale,tip+x,width)
                x+=tile
            }
        }else{slice(source,w-2*source,tip,middle)}
    }
}
