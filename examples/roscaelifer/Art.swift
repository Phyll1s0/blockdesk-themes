// Builds PNGs offline. The pack contains data only. Coordinates start at top left.
import AppKit

typealias F = CGFloat
guard CommandLine.arguments.count == 3 else { exit(2) }
let bars=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let maps=URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true)
for url in [bars,maps] {
    try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true)
}
let black=0x0D0D0E, steel=0x303137, lemon=0xF4F710, aqua=0x51DFFF, red=0xFF5036, chalk=0xF5F5F4
func canvas(_ file:URL,_ w:Int,_ h:Int,_ scale:Int,_ draw:()->Void)throws{
    let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w*scale,pixelsHigh:h*scale,
        bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
        bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    defer{NSGraphicsContext.restoreGraphicsState()}
    let ctx=NSGraphicsContext(bitmapImageRep:rep)!
    NSGraphicsContext.current=ctx
    ctx.cgContext.translateBy(x:0,y:F(h*scale))
    ctx.cgContext.scaleBy(x:F(scale),y:-F(scale))
    draw()
    // AppKit adds an eXIf tag on some systems. Export only the color and
    // pixel chunks produced by this renderer, as the portable reader expects.
    let bytes=rep.representation(using:.png,properties:[:])!
    var png=Data(bytes.prefix(8)),at=8
    while at+12<=bytes.count {
        let size=bytes[at..<at+4].reduce(0){$0*256+Int($1)}
        let tag=String(decoding:bytes[at+4..<at+8],as:UTF8.self)
        let end=at+12+size
        if tag != "eXIf" {png.append(bytes[at..<end])}
        at=end
    }
    try png.write(to:file,options:.withoutOverwriting)
}
func ink(_ n:Int,_ alpha:F=1)->NSColor{
    NSColor(srgbRed:F((n>>16)&255)/255,green:F((n>>8)&255)/255,blue:F(n&255)/255,alpha:alpha)
}
func box(_ x:F,_ y:F,_ w:F,_ h:F,_ paint:Int,_ corner:F=0,_ alpha:F=1){
    ink(paint,alpha).setFill()
    NSBezierPath(roundedRect:.init(x:x,y:y,width:w,height:h),xRadius:corner,yRadius:corner).fill()
}
func spot(_ x:F,_ y:F,_ radius:F,_ paint:Int,_ alpha:F=1){
    ink(paint,alpha).setFill()
    NSBezierPath(ovalIn:.init(x:x-radius,y:y-radius,width:radius*2,height:radius*2)).fill()
}
func line(_ points:[F],_ paint:Int,_ width:F=0,_ alpha:F=1){
    let path=NSBezierPath()
    path.move(to:.init(x:points[0],y:points[1]))
    for i in stride(from:2,to:points.count,by:2){
        path.line(to:.init(x:points[i],y:points[i+1]))
    }
    if width==0 {ink(paint,alpha).setFill();path.close();path.fill();return}
    ink(paint,alpha).setStroke()
    path.lineWidth=width;path.lineJoinStyle = .round;path.lineCapStyle = .round;path.stroke()
}
func hash(_ x:F,_ y:F,_ h:F,_ n:Int,_ pitch:F,_ color:Int){
    for i in 0..<n {
        let a=x+F(i)*pitch,b=a+pitch/2,d=h*0.62
        line([a,y+h,a+d,y,b+d,y,b,y+h],color)
    }
}
func chevron(_ x:F,_ y:F,_ size:F,_ color:Int){
    let h=size/2
    line([x,y,x+h*0.75,y,x+h*1.5,y+h,x+h*0.75,y+size,x,y+size,x+h*0.75,y+h],color)
}
func badge(){
    spot(32,32,31,black)
    spot(32,32,28,lemon)
    spot(32,32,24,black)
    chevron(14,18,28,lemon);chevron(30,18,28,lemon)
}
func bar(_ key:String,_ w:Int=64,_ h:Int=64,_ s:Int=3,_ draw:()->Void)throws{
    try canvas(bars.appendingPathComponent("bar-"+key+".png"),w,h,s,draw)
}
for night in [false,true] {
    let suffix=night ? "-dark":""
    let highlight=night ? aqua:lemon
    try bar("top"+suffix,960,36,2){
        hash(18,2,6,9,9,highlight)
        hash(854,2,6,9,9,highlight)
        for x:F in [120,805] {box(x,2,35,6,black,3,0.84);box(x+3,4,12,2,highlight,1)}
    }
    try bar("dock"+suffix,480,80,3) {
        line([0,20,16,4,55,4,61,7,419,7,425,4,464,4,480,20,480,60,
              464,76,16,76,0,60],black,0,0.96)
        box(13,9,454,63,steel,14,0.56)
        box(17,10,446,1,0x53545A)
        hash(18,69,6,6,7,highlight)
        hash(419,69,6,6,7,highlight)
        for x:F in [6,474] {
            for y:F in [24,56]{spot(x,y,2,0x7A7A7C);spot(x,y,1.1,black)}
            box(x-1.5,32,3,16,x<10 ? highlight:red,1.5)
        }
    }
    try bar("home"+suffix){badge()}
    try bar("mark"+suffix){badge()}
}
try bar("grid"){
    box(4,4,56,56,lemon,18)
    for x:F in [14,35] {for y:F in [14,35]{box(x,y,15,15,black,5)}}
}
try bar("folder"){
    box(4,9,26,18,aqua,5)
    box(4,16,56,40,aqua,6)
    box(9,22,46,20,0xC9F5FF,4)
    line([4,28,62,28,57,56,2,56],0x2293CC)
    hash(31,45,6,4,5,black)
}
for key in ["unfold","fold"]{
    try bar(key){
        spot(32,32,27,steel)
        let y:F=key=="fold" ? 39:25
        line([19,64-y,32,y,45,64-y],chalk,7)
    }
}
for key in ["running","active"]{
    try bar(key,48,12,3){
        let width:F=key=="running" ? 11:30
        box(24-width/2,3,width,6,key=="running" ? chalk:lemon,3)
    }
}
let layers=try FileManager.default.contentsOfDirectory(atPath:bars.path)
    .filter{$0.hasPrefix("bar-") && $0.hasSuffix(".png")}.map{String($0.dropFirst(4).dropLast(4))}.sorted()
let spec:[String:Any]=["appIcons":"system","iconScale":100,"topCap":165,"dockCap":65,
                       "topFit":"stretch","dockFit":"stretch","art":layers]
try JSONSerialization.data(withJSONObject:spec,options:[.prettyPrinted,.sortedKeys])
    .write(to:bars.appendingPathComponent("bars.json"),options:.withoutOverwriting)

try canvas(maps.appendingPathComponent("channel.png"),64,64,4){badge()}
// Stacked station terraces seen from above. A transparent surround lets the
// desktop supply the grid all the way to the edge of an ultrawide display.
try canvas(maps.appendingPathComponent("line.png"),800,500,2) {
    let stone=0xBABABA, lane=0x535457, walk=0x797B7E, roof=0xD6D6D4
    func floor(_ x:F,_ y:F,_ w:F,_ h:F,_ rise:F,_ color:Int,_ corner:F=2) {
        let shift=(x+w/2-400)/800*rise*0.43
        box(x+5,y+rise+4,w,h,0x26262D,corner,0.14)
        line([x,y+corner,x+w,y+corner,x+w-shift,y+rise+h,x-shift,y+rise+h],0x68686B)
        box(x-shift,y+rise,w,h,0x858689,corner)
        box(x,y,w,h,color,corner)
        line([x+corner,y+h-0.5,x+w-corner,y+h-0.5],0xE2E2E0,0.9,0.7)
    }
    func tower(_ x:F,_ y:F,_ w:F,_ h:F,_ rise:F){
        floor(x,y,w,h,rise,stone)
        floor(x+5,y-6,w-10,h-9,9,roof)
        floor(x+12,y-10,w*0.3,h*0.35,6,stone)
        box(x+w-18,y+6,7,h-26,0xB4B5B6)
    }
    func ring(_ x:F,_ y:F,_ r:F,_ rise:F){
        for v in stride(from:Int(rise),through:0,by:-1) {
            box(x-r,y-r*0.68+F(v),r*2,r*1.36,v==0 ? 0xC9C9C8:0x858688,r*0.68)
        }
        box(x-r*0.84,y-r*0.54,r*1.68,r*1.08,0x636569,r*0.54)
        box(x-r*0.57,y-r*0.39,r*1.14,r*0.78,0xADAFB0,r*0.39)
    }
    floor(83,73,603,320,24,stone,12)
    floor(18,244,758,107,23,stone,8)
    floor(103,365,620,79,16,stone,5)
    floor(348,153,230,304,14,walk,3)
    floor(112,80,562,133,8,walk,5)
    floor(226,22,356,147,10,stone,6)
    tower(237,39,98,81,36)
    tower(344,15,133,80,42)
    tower(493,48,73,62,23)
    floor(71,103,125,130,21,walk,4)
    ring(128,119,61,34)
    ring(128,108,28,8)
    for i in 0...6{tower(211+F(i)*56,152,45,38,19)}
    floor(562,77,167,132,24,stone)
    floor(578,78,136,117,13,lane,10)
    for n in 0..<3{
        let x=F(n)*36+595
        floor(x,78,22,84,10,0x909196)
        box(x+4,83,14,25,0x56575A)
    }
    floor(36,229,697,100,11,walk)
    floor(56,250,668,54,6,lane)
    for i in 0..<34{box(60+F(i)*19.5,276,10,2,stone)}
    for x:F in [110,232,555,664] {for i in 0...6{box(x,253+F(i)*7,21,3,0xB2B4B6)}}
    floor(388,185,126,40,16,0xAAAEB2)
    for x:F in [394,500]{floor(x,192,9,64,5,stone)}
    for j in 0...6{box(405,219+F(j)*4,95,2,0xC9C9CA)}
    for x:F in [124,350,523,650]{floor(x,311,37,69,9,lane)}
    floor(288,310,260,101,8,walk)
    ring(411,352,67,10)
    ring(411,347,41,6)
    floor(275,397,301,61,9,lane)
    for j in 0..<5{box(294,404+F(j)*9,269,2,0x727478)}
    floor(36,307,78,43,14,0xA9AAAB)
    floor(36,288,54,40,18,roof)
    tower(131,338,80,70,34)
    tower(210,372,59,57,21)
    tower(566,328,86,84,48)
    floor(671,321,68,98,20,0xADAFB0)
    ring(703,389,27,8)
    floor(160,441,82,18,8,walk)
    floor(646,429,89,18,9,walk)
}
try canvas(maps.appendingPathComponent("departure.png"),440,200,2){
    box(0,0,440,200,lemon);hash(4,7,18,25,17,black)
    for x:F in [119,214,309] {chevron(x,37,132,black);chevron(x,37,123,red)}
}
try canvas(maps.appendingPathComponent("print.png"),800,500,2){
    box(0,0,800,500,black)
    for j in 0...49{
        for i in 0...80 {
            let x=F(i)*10+F(j%2)*5,y=F(j)*10
            let a=abs(0.53+0.38*cos((x+y*0.6)/83))
            spot(x,y,3*a,0x868890,0.68)
        }
    }
    // Overlapping wayfinding decals sit behind the shelves. Keep this print
    // in a separate asset so another pack can replace it without redrawing UI.
    func stamp(_ x:F,_ y:F,_ angle:F,_ draw:()->Void) {
        NSGraphicsContext.saveGraphicsState()
        let tr=NSAffineTransform()
        tr.translateX(by:x,yBy:y);tr.rotate(byDegrees:angle);tr.concat()
        draw()
        NSGraphicsContext.restoreGraphicsState()
    }
    func express(_ x:F,_ y:F,_ tilt:F,_ color:Int) {
        stamp(x,y,tilt){
            box(-94,-47,188,94,chalk,14)
            box(-89,-42,178,84,black,10)
            box(-84,-37,168,74,color,8)
            for i:F in [-70,-16,38]{chevron(i,-30,60,black)}
        }
    }
    func roundel(_ x:F,_ y:F,_ color:Int){
        stamp(x,y,-17){
            spot(0,0,76,chalk);spot(0,0,71,black);spot(0,0,59,color)
            spot(0,0,38,black);spot(0,0,29,chalk)
            box(-79,-13,158,26,black,3)
            for i in 0..<6 {spot(-60+24*F(i),0,5,color)}
        }
    }
    express(31,24,-17,red)
    roundel(195,2,lemon)
    stamp(313,17,-14){
        box(-91,-76,182,152,black,23)
        for s:F in [0,8]{
            let c=s==0 ? chalk:black
            box(-75+s,-58+s,83-2*s,120-2*s,c,14-s)
            line([17+s,-58+s,77-s,-58+s,77-s,-28,46-s,62-s,16+s,62-s,45+s,-28,17+s,-28],c)
        }
        box(-52,-38,37,79,chalk,6);box(-46,-32,25,67,black,3)
    }
    express(501,-16,14,aqua)
    roundel(674,54,red)
    express(784,19,-9,lemon)
    stamp(49,467,-8){hash(-60,-29,82,19,37,0x45474C)}
    roundel(126,483,aqua)
    express(265,514,12,lemon)
    stamp(437,451,-13){
        box(-92,-44,184,88,chalk,12);box(-87,-39,174,78,0x25252B,9)
        for i in 0..<26{
            box(-73+F(i)*5.7,-29,F([2,3,1,5,3,2,3][i%7]),58,chalk)
        }
    }
    express(592,488,-16,red)
    roundel(801,455,lemon)
}
