// Tidal Radio • original procedural artwork for ScenePack
// swiftc -O Harbor.swift -o harbor && ./harbor output [--movie]
import AppKit
import AVFoundation

private let tau = Double.pi * 2
private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
private typealias Point = (Double,Double)
private func color(_ v:Int, _ a:Double=1) -> CGColor {
    CGColor(srgbRed:Double(v >> 16)/255,green:Double((v >> 8) & 255)/255,blue:Double(v & 255)/255,alpha:min(1,max(0,a)))
}
private struct Random {
    var state:UInt64
    init(_ seed: UInt64=17) {state=seed}
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 32) / 4294967296
    }
    mutating func range(_ a:Double,_ b:Double) -> Double {a+(b-a)*next()}
}
private final class Painter {
    var c:CGContext
    let width:Int, height:Int
    var backdrop: CGImage?, cape: CGImage?
    let style:String
    var daytime:Bool {style=="day" || style=="finder-day"}
    // Match the materials on the night and day sides of the same headland.
    private static let sunlight:[Int:Int] = [
        // Outer harbor and firs
        0x273754:0x246386, 0x2d4261:0x4b85a0, 0xffdea5:0xfffcdd,
        0x11354b:0x438980, 0x0a2639:0x237675, 0x08182b:0x146069,
        0x061325:0x0d4255, 0x050f20:0x092f44, 0x0f233c:0x236879,
        0x0d2038:0x254b69, 0x0b1c32:0x365774, 0x081628:0x234761,
        // Basalt, grass and foam
        0x0b192d:0x263e5b, 0x253252:0x52789b, 0x151f37:0x3d587a,
        0x354059:0x96aaba, 0x425069:0xffedc9, 0x58627a:0xcbd0c4,
        0x124241:0x6bae61, 0x478575:0xd6eb84, 0x82c5c4:0xf4ffff,
        // Radio cabins and glass
        0x643a39:0xf27b50, 0x1c2639:0xac4e49, 0x0b162a:0x254962,
        0x07192a:0x753335, 0x101527:0x29485d, 0xe58f58:0xffe0a9,
        0xffaa50:0x245079, 0xffdd8a:0x65b5d4, 0xffdb8e:0x24466d,
        // Tower
        0xf6c5a1:0xfffcf1, 0xc94e3a:0xff532f, 0xbe4e3d:0xeb422b,
        0xffde99:0xfff4cf, 0x313350:0x7498c9, 0x202544:0x3a588d,
        0x411f2e:0xb6725c, 0x17192b:0x44628a, 0x172239:0x28455c,
        0xffad4d:0x306292, 0xffe295:0x8cc7e8, 0xffc772:0x8ad2ee,
        0x4d2934:0xbb3c34, 0xc95737:0xff7852, 0xffac66:0xff5330
    ]
    func ink(_ col:Int, _ alpha:Double) -> CGColor {
        color(daytime ? Self.sunlight[col] ?? col : col,alpha)
    }
    let moonX:Double, moonY:Double
    var phase: Double=0
    init(_ pixels:Int, style:String) {
        width=pixels; height=pixels*9/16; self.style=style
        moonX=style=="chrome" ? 283 : 510
        moonY=style=="chrome" ? 320 : 290
        c=Painter.surface(pixels)
    }
    static func surface(_ width:Int) -> CGContext {
        let h=width*9/16
        let context=CGContext(data:nil,width:width,height:h,bitsPerComponent:8,bytesPerRow:width*4,space:colorSpace,
            bitmapInfo:CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        context.translateBy(x:0,y:Double(h)); context.scaleBy(x:Double(width)/1600,y:-Double(width)/1600)
        return context
    }
    func path(_ points:[Point],_ closed:Bool=true) {
        c.beginPath()
        c.move(to:CGPoint(x:points[0].0,y:points[0].1))
        for p in points.dropFirst(){c.addLine(to:CGPoint(x:p.0,y:p.1))}
        if closed{c.closePath()}
    }
    func poly(_ pts:[Point],_ col:Int,_ a:Double=1){
        path(pts);c.setFillColor(ink(col,a));c.fillPath()
    }
    func line(_ pts:[Point],_ col:Int,_ w:Double=1,_ a:Double=1){
        path(pts,false);c.setStrokeColor(ink(col,a));c.setLineWidth(w);c.strokePath()
    }
    func rect(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ col:Int,_ a:Double=1){
        c.setFillColor(ink(col,a)); c.fill(CGRect(x:x,y:y,width:w,height:h))
    }
    func circle(_ x:Double,_ y:Double,_ r:Double,_ col:Int,_ a:Double=1){
        c.setFillColor(ink(col,a)); c.fillEllipse(in:CGRect(x:x-r,y:y-r,width:2*r,height:2*r))
    }
    func fade(_ from:Point,_ to:Point,_ colors:[CGColor]){
        let fill=CGGradient(colorsSpace:colorSpace,colors:colors as CFArray,locations:nil)!
        c.drawLinearGradient(fill,start:CGPoint(x:from.0,y:from.1),end:CGPoint(x:to.0,y:to.1),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
    }
    func glow(_ x:Double,_ y:Double,_ r:Double,_ col:Int,_ a:Double=1){
        let colors=[color(col,a),color(col,a*0.42),color(col,a*0.10),color(col,0)]
        let fill=CGGradient(colorsSpace:colorSpace,colors:colors as CFArray,locations:[0,0.2,0.55,1])!
        let point=CGPoint(x:x,y:y)
        c.drawRadialGradient(fill,startCenter:point,startRadius:0,endCenter:point,endRadius:r,options:[])
    }
    func reuse(_ image:CGImage){
        c.saveGState();c.translateBy(x:0,y:900);c.scaleBy(x:1,y:-1)
        c.draw(image,in:CGRect(x:0,y:0,width:1600,height:900))
        c.restoreGState()
    }
    func cloud(_ x:Double,_ y:Double,_ size:Double,_ opacity:Double,_ rng:inout Random) {
        c.saveGState()
        c.translateBy(x:x,y:y)
        let sign=rng.next()>0.5 ? -1.0:1.0
        c.scaleBy(x:size*sign,y:size*rng.range(0.78,1.05))
        c.setAlpha(opacity)
        c.beginTransparencyLayer(auxiliaryInfo:nil)
        c.clip(to:CGRect(x:-266,y:-164,width:515,height:164))
        // A softly lit bank topped by smaller scallops.
        c.beginPath()
        c.addEllipse(in:CGRect(x:-209,y:-32,width:416,height:49))
        let lobes:[Point]=[(-155,29),(-108,47),(-63,68),(-6,85),(55,62),(103,41),(149,24)].map{
            ($0.0+rng.range(-8,8),$0.1*rng.range(0.72,1.17))
        }
        for (cx,r) in lobes {
            let cy = -0.43*r+rng.range(-8,2)
            c.addEllipse(in:CGRect(x:cx-r,y:cy-r,width:2*r,height:2*r))
            for _ in 0..<13 {
                let a=rng.range(0,Double.pi),d=rng.range(0.08,0.24)*r
                c.addEllipse(in:CGRect(x:cx+(r-d*0.56)*cos(a)-d,y:cy-(r-d*0.56)*sin(a)-d,width:2*d,height:2*d))
            }
        }
        c.clip()
        fade((-30,-117),(8,6),[color(0xffffff),color(0xfffef1),color(0xc3eaff)])
        for (cx,r) in lobes {
            let w=r*rng.range(0.72,1.02)
            let x=cx+21*sign,y = -0.15*r
            circle(x,y,w,0xb2d9f4,0.39)
            for j in 0..<8 {
                let a=Double(j)*0.39
                circle(x+w*cos(a),y-w*sin(a),w*rng.range(0.17,0.41),0xbddff6,0.35)
            }
            circle(cx+8,-0.1*r,r*0.43,0xe6f7ff,0.45)
        }
        fade((0,-55),(0,4),[color(0xd6f0ff,0),color(0x9ed6eb,0.62)])
        c.endTransparencyLayer()
        c.restoreGState()
        for i in 0..<11 {
            let u=x+size*rng.range(-254,93),v=y+size*rng.range(-12,6)
            let w=size*rng.range(43,196)
            poly([(u,v),(u+w*0.2,v-size*3),(u+w,v-size*7),(u+w*0.41,v)],i%3==0 ? 0xffffff:0xc9edff,opacity*0.6)
        }
    }
    func blueSky() {
        fade((0,0),(0,654),[0x1467aa,0x2e9ada,0x62c7f0,0xaeeafa,0xfff8d9].map{color($0)})
        glow(moonX,moonY,494,0xfffbce,0.69)
        var rng=Random(424)
        for _ in 0..<23 {
            let x=rng.range(-630,1560), y=rng.range(8,416),w=rng.range(183,652)
            poly([(x,y),(x+w*0.61,y-w*0.09),(x+w,y-w*0.12),(x+w*0.43,y-w*0.055)],0xfaffff,rng.range(0.04,0.12))
        }
        cloud(126,206,0.92,0.88,&rng)
        cloud(319,213,0.47,0.69,&rng)
        cloud(780,178,0.31,0.48,&rng)
        cloud(1463,206,1.32,0.97,&rng)
        cloud(1177,222,0.5,0.74,&rng)
        cloud(174,383,0.77,0.75,&rng)
        cloud(725,409,0.54,0.63,&rng)
        cloud(973,424,0.93,0.84,&rng)
        cloud(85,407,1.3,0.96,&rng)
    }
    func sky() {
        if daytime {blueSky();return}
        fade((0,0),(0,656),[0x071127,0x10264a,0x16486a,0x6ba7bb,0xffb891].map{color($0)})
        glow(785,609,395,0xf6a392,0.68)
        // Add two shifting curtains of light in linear columns.
        guard let data=c.data?.assumingMemoryBound(to:UInt8.self) else{return}
        let scale=Double(width)/1600
        for x0 in 0..<width {
            let x=Double(x0)/scale
            let drift=x+26*sin(phase)+18*sin(x*0.009+phase)
            let stripe=sin(drift*0.094+5*sin(x*0.006+phase))*0.064
            let wisp=0.9+0.05*sin(drift*0.46)+stripe+0.035*sin(drift*0.75)
            let y1=235-0.195*x+87*sin(drift*0.006-1.7)+34*sin(drift*0.011+0.8)+8*cos(drift*0.025-0.8)
            let y2=330-0.153*x+80*sin(drift*0.005+1.6)+29*cos(drift*0.013+2.0)
            let a1=0.69+0.26*cos(x*0.013+phase)
            let a2=0.32+0.28*sin(x*0.009-0.4+phase)
            for j in 0..<Int(520*scale){
                let y=Double(j)/scale
                let v=y-y1, u=y-y2
                let f1=exp(v>0 ? -v/18:v/112)*a1
                let f2=exp(u>0 ? -u/24:u/100)*a2
                let t=(f1+f2)*wisp
                let violet=f1*max(0,min(-v/135,1.3))
                let p=data+(j*width+x0)*4
                p[0]=UInt8(min(255,Double(p[0])+96*t+66*violet))
                p[1]=UInt8(min(255,Double(p[1])+166*t-102*violet))
                p[2]=UInt8(min(255,Double(p[2])+33*t+45*violet))
            }
        }
    }
    func farShore(){
        var rng=Random(919)
        for _ in 0..<1450 {
            let x=rng.range(0,1600),y=rng.range(0,510),q=pow(rng.next(),7)
            if daytime {continue}
            let a=(0.20+q*0.8)*max(0,1-y/540)
            circle(x,y,0.42+q,0xe3f8ff,a)
            if q>0.92 {
                glow(x,y,8,0xcff1ff,a*0.6)
                line([(x-3,y),(x+3,y)],0xf2faff,0.75,a*0.78)
                line([(x,y-5),(x,y+5)],0xf2faff,0.78,a*0.89)
            }
        }
        for (x,y,d) in [(845.0,185.0,112.0),(212,236,52)] {
            if daytime {continue}
            line([(x,y),(x+d,y-d*0.52)],0xe4ffff,0.8,0.4)
            line([(x,y),(x+d*0.3,y-d*0.156)],0xe0ffff,1.2,0.66)
            glow(x,y,7,0xcdffff,0.85)
        }
        glow(moonX,moonY,207,daytime ? 0xfff8d9:0xbdf4ed,daytime ? 0.92:0.47)
        glow(moonX,moonY,83,0xffedbb,daytime ? 0.99:0.59)
        circle(moonX,moonY,34,daytime ? 0xfffffc:0xfffbd9)
        c.saveGState()
        c.addEllipse(in:CGRect(x:moonX-34,y:moonY-34,width:68,height:68));c.clip()
        for _ in 0..<30{
            circle(moonX+rng.range(-34,34),moonY+rng.range(-34,34),rng.range(1,10),0xf7be90,daytime ? 0:0.08)
        }
        c.restoreGState()
        for k in 0..<44{
            let x=rng.range(-150,1530),y=rng.range(338,545)
            let w=rng.range(44,310),h=rng.range(1.2,10)
            let tint = daytime ? 0xffffff : (k%3==0 ? 0xf7bda8:0x325978)
            poly([(x,y),(x+0.25*w,y-h*0.3),(x+0.45*w,y-h),(x+w,y-h*0.74),(x+w*0.65,y-h*0.18)],tint,rng.range(0.08,0.27))
        }
        let peaks:[[Point]]=[
            [(0,386),(182,438),(239,410),(324,451),(413,413),(447,458),(520,493),(592,456),(705,529),(806,494),(882,512),(961,469),(1220,529),(1600,410)],
            [(0,371),(120,448),(222,411),(348,492),(436,514),(482,480),(571,540),(675,554),(756,562),(905,537),(994,521),(1032,495),(1380,522),(1600,390)],
            [(0,415),(67,462),(131,451),(273,519),(390,541),(490,566),(546,576),(731,600),(863,585),(948,554),(1065,569),(1280,544),(1600,450)],
            [(0,477),(100,500),(186,535),(289,558),(352,582),(488,594),(565,616),(935,609),(1010,590),(1270,580),(1600,456)]]
        for (k,p) in peaks.enumerated(){
            let ridge=rough(p,&rng,k==0 ? 10:6)
            let base=632.0+Double(k)*3
            c.saveGState()
            path(ridge+[(1600,base),(0,base)]);c.clip()
            let peaks = daytime ? [0x91bcd5,0x699ebe,0x367ea6,0x266280] : [0x646784,0x355477,0x1b3e60,0x102942]
            let foothills = daytime ? [0xebf8e6,0xcbe6ed,0x99d5dd,0x73aec9] : [0xb998a1,0x827d96,0x48637e,0x233b58]
            fade((0,412+Double(k)*47),(0,base),[color(peaks[k]),color(foothills[k])])
            for i in 1..<ridge.count where i%2==0 {
                let pt=ridge[i]
                poly([ridge[i-1],pt,(pt.0+47,pt.1+73),(pt.0+15,pt.1+28)],0xf4c2b5,0.052)
            }
            c.restoreGState()
        }
        for j in 0..<20 {
            let x=623+Double(j)*15,y=471+10*sin(Double(j)*0.75)+rng.range(-12,12)
            let w=rng.range(2.5,8)
            if j%3==1 {line([(x-w,y-w*0.3),(x,y),(x+w*0.8,y-w*0.7)],0x273754,1.4)}
        }
        for i in 0..<150 {
            let x=rng.range(100,953),h=rng.range(1,8),y=619+3*sin(0.03*x)
            rect(x,y-h,4,h+13,0x2d4261,0.8)
            if i%3==0 {circle(x+1.5,y-h+1,0.8,0xffdea5,0.9)}
        }
    }
    func rough(_ pts:[Point],_ random: inout Random,_ height:Double) -> [Point] {
        var out=[Point]()
        for k in 1..<pts.count{
            let (x,y)=pts[k-1],(x1,y1)=pts[k]
            let n=max(1,Int((x1-x)/6))
            for j in 0..<n {
                let r=Double(j)/Double(n)
                out.append((x+(x1-x)*r,y+(y1-y)*r+random.range(-height,height)*sin(.pi*r)))
            }
        }
        out.append(pts.last!)
        return out
    }
    func ocean(){
        c.saveGState();c.clip(to:CGRect(x:0,y:628,width:1600,height:280))
        let sea = daytime ? [0x84dfed,0x2aa9ce,0x167bac,0x12577e] : [0x527a96,0x23496d,0x102643,0x09152c]
        fade((0,628),(0,900),sea.map{color($0)})
        glow(735,614,288,daytime ? 0xc8ffff:0xffb099,0.37)
        glow(moonX,633,148,daytime ? 0xfffbe1:0x8bc7d4,daytime ? 0.94:0.52)
        var rng=Random(1337)
        for _ in 0..<3300 {
            let x=rng.range(-60,1600),z=rng.next(),y=629+z*z*272
            let t=sin(phase+y*0.8),w=rng.range(3,52)*(0.32+z)
            let u=x+sin(phase+x*0.043+y)*5
            let a=rng.range(0.05,0.25)
            let col = rng.next()>0.57 ? (daytime ? 0xf2ffff:0x82bbd6) : (daytime ? 0x034877:0x010b22)
            line([(u,y),(u+w,y+t*0.6)],col,0.5+z*z*1.4,a)
        }
        for (x0,col,span) in [(moonX,0xfff2c4,1.0),(730,0xffbe95,1.6),(1051,0xffa04a,0.5)]{
            for _ in 0..<235 {
                let z=rng.next(), y=628+z*z*258
                let drift=sin(phase*2+y*0.4)
                let a=(0.8+drift*0.18)*rng.range(0.2,1)*(1-0.68*z)
                let x=x0+rng.range(-1,1)*rng.range(0.1,1)*(11+95*z)*span+drift*8
                let w=rng.range(1,20)*(z+0.4)
                rect(x,y,w,0.65+z,daytime ? 0xfffee8:col,a*(x0==moonX ? (daytime ? 1.4:0.9):0.45))
            }
        }
        if daytime {
            for i in 0..<132 {
                let x=rng.range(180,991),y=rng.range(643,892)
                let r=rng.range(0.4,2.1)
                line([(x-r*3,y),(x+r*3,y)],0xfbfff4,r*0.8,0.8)
                if i%4==0 {
                    line([(x,y-r*2),(x,y+r*2)],0xffffff,r*0.65,0.9)
                    glow(x,y,9,0xfffde5,0.52)
                }
            }
        }
        c.restoreGState()
    }
    func pine(_ x:Double,_ y:Double,_ h:Double,_ col:Int,_ rng:inout Random) {
        rect(x-h*0.012,y-h,h*0.024,h,col)
        for i in 0..<12 {
            let r=Double(i)/12
            let w=h*(0.036+0.14*r),b=y-h+r*h*0.76
            for dir in [-1.0,1.0]{
                let d=dir*w*rng.range(0.7,1.2)
                poly([(x,b-h*0.035),(x+d*0.50,b+h*0.06),(x+d*0.40,b+h*0.06),
                      (x+d,b+h*0.138),(x+d*0.6,b+h*0.12),(x+d*0.68,b+h*0.14),(x,b+h*0.12)],col)
            }
        }
    }
    func hut(_ x:Double,_ y:Double,_ s:Double){
        c.saveGState(); c.translateBy(x:x,y:y); c.scaleBy(x:s,y:s)
        rect(0,-53,144,56,0x1b2a3d)
        poly([(0,-49),(38,-93),(75,-50),(75,0),(0,0)],0x643a39)
        rect(77,-53,68,56,0x1c2639)
        for i in stride(from:-48,through:-3,by:5){rect(0,Double(i),145,1.2,0x07192a,0.43)}
        rect(102,-100,12,28,0x1b1720)
        rect(101,-100,15,2,0xaf7570)
        poly([(38,-93),(124,-93),(154,-48),(72,-48)],0x0b162a)
        line([(-8,-45),(38,-93),(76,-45)],0x101527,8)
        line([(-8,-50),(38,-97),(124,-97)],0xe58f58,2)
        for xx in [11.0,48.0,86.0,115.0]{
            let y=xx<70 ? -39.0 : -38
            rect(xx-2,y-2,19,25,0x08182c)
            rect(xx,y,15,21,0xffaa50)
            rect(xx,y+6,15,8,0xffdd8a)
            line([(xx+7,y),(xx+7,y+22)],0x6e3931,1.8)
            line([(xx,y+8),(xx+15,y+8)],0x683327,1.7)
            if !daytime {glow(xx+7,y+11,47,0xff962e,0.38)}
        }
        rect(32,-32,11,32,0x2d1e26)
        circle(38,-64,6,0xffdb8e)
        if !daytime {glow(38,-64,26,0xff9a37,0.46)}
        c.restoreGState()
    }
    func lighthouse(){
        let x=1232.0
        c.saveGState();c.translateBy(x:x,y:0)
        poly([(-50,562),(-23,353),(23,353),(49,562)],0xf6c5a1)
        c.saveGState()
        path([(-50,562),(-23,353),(23,353),(49,562)]);c.clip()
        rect(-56,412,111,51,0xc94e3a)
        rect(-56,516,111,58,0xbe4e3d)
        poly([(-30,352),(-13,352),(-29,562),(-64,562)],0xffde99,0.51)
        poly([(-2,352),(12,352),(23,562),(-9,562)],0x313350,0.39)
        poly([(12,352),(44,352),(72,562),(17,562)],0x202544,0.77)
        for i in stride(from:367,through:559,by:7){rect(-62,Double(i),124,0.55,0x411f2e,0.20)}
        poly([(-35,357),(40,357),(37,388),(-34,369)],0x17192b,0.55)
        c.restoreGState()
        for y in [395.0,441,494]{
            rect(-12,y-9,9,17,0x172239)
            rect(-11,y-8,6,11,0xffad4d)
            rect(-10,y-8,4,7,0xffe295)
            if !daytime {glow(-8,y-4,21,0xff8f29,0.60)}
        }
        rect(-18,525,23,33,0x261d28)
        poly([(-43,345),(43,345),(27,363),(-27,363)],0x141930)
        rect(-44,342,88,6,0x0b1426)
        rect(-44,342,88,1.5,0xffb569)
        for j in stride(from:-40,through:40,by:8){rect(Double(j),325,1.7,18,0x121728)}
        rect(-41,325,83,2,0x121728)
        rect(-41,333,83,1.1,0x121728)
        rect(-23,312,46,30,0x281d26)
        rect(-23,291,46,29,0xffc772)
        for j in stride(from:-24,through:24,by:12){rect(Double(j),290,2,33,0x331c29)}
        rect(-25,320,50,4,0x492736)
        rect(-31,287,62,5,0x17142a)
        poly([(-31,287),(0,263),(31,287)],0x4d2934)
        poly([(-31,287),(0,263),(-6,287)],0xc95737)
        rect(-1.3,243,2.6,24,0x16172a)
        circle(0,243,2.6,0xffac66)
        if !daytime {glow(0,243,11,0xff9760,0.85)}
        c.restoreGState()
    }
    func ridge(){
        var rng=Random(481)
        for _ in 0..<108 {
            let x=rng.range(1268,1641)
            pine(x,565,rng.range(43,126)+(x-1268)*0.34,0x11354b,&rng)
        }
        for _ in 0..<73 {
            let x=rng.range(1260,1641)
            pine(x,574,rng.range(20,111)+(x-1268)*0.28,0x0a2639,&rng)
        }
        let contour:[Point]=[(789,673),(827,631),(865,623),(886,607),(944,607),(978,579),(1033,574),(1069,556),(1143,558),(1181,549),(1244,557),(1334,521),(1423,539),(1601,466)]
        let land=rough(contour,&rng,4)
        let edge=rough([(778,680),(902,681),(942,712),(1124,727),(1184,785),(1324,790),(1450,819),(1604,877)],&rng,7)
        poly(land+edge.reversed(),0x0b192d)
        c.saveGState();path(land+edge.reversed());c.clip()
        for i in 0..<78 {
            let x=rng.range(766,1600),y=rng.range(530,785)
            let w=rng.range(23,113),h=rng.range(29,144)
            let p=[(x,y),(x+w*0.5,y-10),(x+w,y+2),(x+w*0.63,y+h*0.7),(x-w*0.4,y+h)]
            poly(p,i%3==0 ? 0x253252:0x151f37,0.74)
            poly([p[0],p[1],p[4]],0x354059,0.63)
            poly([p[0],p[1],p[2],(x+w*0.4,y+6)],0x425069,0.59)
            line([p[0],p[4]],0x58627a,1,0.36)
        }
        poly(land+land.reversed().map{($0.0-19,$0.1+22)},0x124241)
        line(land,0x478575,3,0.7)
        c.restoreGState()
        for j in 0..<45 {
            let x=767+Double(j)*8
            let y=681+max(0,(x-885)*0.192)+rng.range(-1,5)
            rect(x,y,rng.range(4,30),1.5,0x82c5c4,0.44)
        }
        lighthouse()
        hut(1003,576,1.0)
        hut(1298,558,0.79)
        // Aerial mast with a tiny beacon and two guy wires.
        line([(952,589),(969,409),(985,585)],0x132137,3)
        line([(886,612),(969,443),(1040,570)],0x192339,1)
        for i in 0..<16 {
            let y=427+Double(i)*9
            let r=(y-410)*0.091
            line([(969-r,y),(969+r,y+9),(969-r,y+9)],0x122238,1.3)
        }
        rect(968,369,2,76,0x131d35)
        for y in [388.0,404,419]{rect(958,y,22,2,0x192437)}
        if !daytime {glow(969,369,17,0xff553a,0.92)}
        circle(969,369,2.3,daytime ? 0xff5037:0xffae67)
        for _ in 0..<58{
            let x=rng.range(1298,1670)
            pine(x,681+(x-1300)*0.28,rng.range(84,203)+(x-1300)*0.64,0x08182b,&rng)
        }
        let bank=rough([(895,917),(969,859),(1088,831),(1206,740),(1283,724),(1429,598),(1610,579)],&rng,15)
        poly(bank+[(1600,912)],0x061325)
        for _ in 0..<62{
            let x=rng.range(1114,1628)
            pine(x,898,rng.range(12,143)+(x-1150)*0.59,0x050f20,&rng)
        }
        for _ in 0..<25 {
            let x=rng.range(-10,183)
            pine(x,666-x*0.03,rng.range(37,129)*(184-x)/185,0x0f233c,&rng)
        }
        poly(rough([(-12,626),(76,646),(151,672),(218,678)],&rng,5)+[(0,681)],0x0d2038)
        for j in 0..<15 {
            let x=rng.range(-30,300),y=rng.range(802,929)
            poly([(x-79,y+33),(x-35,y-6),(x+29,y-9),(x+65,y+13),(x+100,906),(x-80,905)],j%3==0 ? 0x0b1c32:0x081628)
        }
        for _ in 0..<38{
            let x=rng.range(-45,237)
            pine(x,921,(247-x)*rng.range(0.46,1.17),0x061325,&rng)
        }
    }
    // On unlock the lighthouse swings towards the viewer, then fades.
    func beacon(){
        let progress=min(1,phase/tau)
        let t=progress*progress*(3-2*progress)
        let a=style=="arrival" ? 0.37-1.14*t:0.09+sin(phase)*0.25
        let v=max(0,cos(phase))
        c.saveGState();c.translateBy(x:1232,y:305)
        c.rotate(by:a)
        path([(0,-4),(-898,-86),(-898,86),(0,4)]);c.clip()
        fade((0,0),(-905,0),[color(0xffe3a0,0.36+v*0.21),color(0xffde99,0.12+v*0.08),color(0xffda85,0)])
        c.restoreGState()
        glow(1232,305,142,0xff9b4c,0.32+v*0.27)
        glow(1232,305,56,0xffae48,0.91)
        glow(1232,305,25,0xfff3ac,1)
        circle(1232,305,8,0xfffded)
        line([(1193,305),(1271,305)],0xffefad,1.35,0.79)
    }
    func frame(_ t:Double)->CGImage {
        phase=t*tau
        c=Painter.surface(width)
        sky()
        let skyLayer=c
        if backdrop==nil {c=Painter.surface(width);farShore();backdrop=c.makeImage()}
        if cape==nil {c=Painter.surface(width);ridge();cape=c.makeImage()}
        c=skyLayer
        reuse(backdrop!)
        ocean()
        reuse(cape!)
        if !daytime {beacon()}
        if style=="arrival"{
            let x=min(1,max(0,(t-0.23)/0.77)),s=x*x*(3-2*x)
            let pulse=sin(t*Double.pi)
            glow(1232,305,230+s*1470,0x8FECCA,s*0.62)
            glow(1232,305,68+s*880,0xFFE5A4,s*0.86)
            for i in 0..<4{
                let r=12.0+Double(i)*11+130*s
                c.setLineWidth(1.5)
                c.setStrokeColor(color(0xFFDFB4,(0.7-Double(i)*0.13)*pulse))
                c.strokeEllipse(in:CGRect(x:1232-r,y:305-r,width:2*r,height:2*r))
            }
            glow(1232,305,27+80*pulse,0xFFF6CC,0.7)
            circle(1232,305,7+6*pulse,0xFFFCE4)
        }
        if style=="terminal"{
            fade((0,430),(1500,430),[color(0x061127,0.84),color(0x071128,0.77),color(0x0b142d,0.29),color(0x061127,0.46)])
        }else if style=="finder-day"{
            // The file list occupies the middle and upper part of the window.
            fade((0,0),(0,900),[color(0xf2f8ff,0.65),color(0xdff5fa,0.43),color(0xffedd3,0.18)])
        }else if style=="finder"{
            fade((0,0),(0,900),[color(0x23324c,0.64),color(0x2e4265,0.28),color(0x162840,0.12)])
        }else if style=="chrome"{
            glow(713,419,553,0x10203d,0.69)
        }
        return c.makeImage()!
    }
}

let args=CommandLine.arguments
guard args.count>=2 else{exit(2)}
let folder=URL(fileURLWithPath:args[1],isDirectory:true)
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
if !args.contains("--movie-only") && !args.contains("--entry-only") {
for (name,phase) in [("desktop",0.0),("day",0.0),("terminal",0.42),("chrome",0.23),("finder",0.68),("finder-day",0.68)] {
    let frame=Painter(1600,style:name).frame(phase)
    let data=NSBitmapImageRep(cgImage:frame).representation(using:.png,properties:[:])!
    try data.write(to:folder.appendingPathComponent(name+".png"),options:.atomic)
    print(name,data.count)
}
}

private func movie(_ target: URL,arrival:Bool=false) throws {
    let w=1280,h=720
    let fps:Int32=24
    let total=arrival ? 66:10*fps
    guard !FileManager.default.fileExists(atPath:target.path) else{
        throw NSError(domain:"TidalRadio",code:2,userInfo:[NSLocalizedDescriptionKey:"Choose a new movie destination."])
    }
    let writer=try AVAssetWriter(outputURL:target,fileType:.mov)
    let input=AVAssetWriterInput(mediaType:.video,outputSettings:[
        AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:w,AVVideoHeightKey:h,
        AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:9_000_000,AVVideoExpectedSourceFrameRateKey:fps,
            AVVideoMaxKeyFrameIntervalKey:fps,AVVideoAllowFrameReorderingKey:false]])
    input.expectsMediaDataInRealTime=false
    let adapter=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[
        kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String:w,kCVPixelBufferHeightKey as String:h,
        kCVPixelBufferCGImageCompatibilityKey as String:true,
        kCVPixelBufferCGBitmapContextCompatibilityKey as String:true])
    guard writer.canAdd(input) else{throw NSError(domain:"TidalRadio",code:3)}
    writer.add(input)
    guard writer.startWriting() else{throw writer.error!}
    writer.startSession(atSourceTime:.zero)
    let painter=Painter(w,style:arrival ? "arrival":"desktop")
    for i:Int32 in 0..<total {
        while !input.isReadyForMoreMediaData {
            guard writer.status == .writing else{throw writer.error!}
            Thread.sleep(forTimeInterval:0.005)
        }
        try autoreleasepool{
            var out:CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil,adapter.pixelBufferPool!,&out)==kCVReturnSuccess,
                  let pixel=out else{throw NSError(domain:"TidalRadio",code:4)}
            let image=painter.frame(Double(i)/Double(total))
            CVPixelBufferLockBaseAddress(pixel,[])
            let g=CGContext(data:CVPixelBufferGetBaseAddress(pixel),width:w,height:h,bitsPerComponent:8,
                bytesPerRow:CVPixelBufferGetBytesPerRow(pixel),space:colorSpace,
                bitmapInfo:CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
            g.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
            CVPixelBufferUnlockBaseAddress(pixel,[])
            guard adapter.append(pixel,withPresentationTime:CMTime(value:Int64(i),timescale:fps)) else{throw writer.error!}
        }
        if i%fps==0 {print("Movie frame",i);fflush(stdout)}
    }
    writer.endSession(atSourceTime:CMTime(value:Int64(total),timescale:fps))
    input.markAsFinished()
    let done=DispatchSemaphore(value:0)
    writer.finishWriting{done.signal()};done.wait()
    guard writer.status == .completed else{throw writer.error!}
    print("Saved",target.lastPathComponent)
}

if args.contains("--movie") || args.contains("--movie-only") {
    try movie(folder.appendingPathComponent("source.mov"))
}

if args.contains("--entry-only") {
    try movie(folder.appendingPathComponent("entry.mov"),arrival:true)
}
