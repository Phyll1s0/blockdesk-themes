// Draw the compass base offline. Markers and the needle remain live AppKit controls.
import AppKit

let out=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
for night in [false,true] {
    let map=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:512,pixelsHigh:512,bitsPerSample:8,
        samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let context=NSGraphicsContext(bitmapImageRep:map)!
    NSGraphicsContext.current=context
    let g=context.cgContext
    g.translateBy(x:0,y:512)
    g.scaleBy(x:4,y:-4)
    typealias F=CGFloat
    func ink(_ day:Int,_ dark:Int)->NSColor{
        let c=night ? dark:day
        return NSColor(srgbRed:F((c>>16)&255)/255,green:F((c>>8)&255)/255,blue:F(c&255)/255,alpha:1)
    }
    let water=ink(0x438D89,0x164653),sand=ink(0xFAE2A6,0xD3A461),bank=ink(0xBA9655,0x846144)
    let hill=ink(0x759574,0x35606A),peak=ink(0x4D765B,0x234655),deck=ink(0xAC5535,0x83372B)
    func trace(_ list:[F],_ width:F,_ color:NSColor,_ fill:NSColor?=nil) {
        let p=NSBezierPath()
        p.move(to:NSPoint(x:list[0],y:list[1]))
        for i in stride(from:2,to:list.count,by:2){p.line(to:NSPoint(x:list[i],y:list[i+1]))}
        if let fill{p.close();fill.setFill();p.fill()}
        p.lineWidth=width;p.lineJoinStyle = .round;p.lineCapStyle = .round;color.setStroke();p.stroke()
    }
    water.setFill();NSRect(x:0,y:0,width:128,height:128).fill()
    for i in stride(from:4,through:124,by:12){
        let v=F(i)
        trace([v,0,v,128],0.45,sand.withAlphaComponent(0.16))
        trace([0,v,128,v],0.45,sand.withAlphaComponent(0.16))
    }
    for y:F in [54,67,85,96]{
        let x=y.truncatingRemainder(dividingBy:9)+9
        trace([x,y,x+13,y],1,sand.withAlphaComponent(0.45))
        trace([x+11,y+3,x+17,y+3],0.65,sand.withAlphaComponent(0.38))
    }
    let coast:[F]=[-6,49,12,42,9,32,28,25,42,28,52,21,64,30,63,40,74,46,94,45,96,54,87,64,87,75,78,78,72,90,57,94,43,111,29,113,24,132,133,132,133,-5,-6,-5]
    trace(coast,9,ink(0x83B8A2,0x285762),sand)
    trace(coast,3,sand,bank)
    trace([-4,40,11,32,36,14,61,18,76,33,86,30,106,41,117,24,135,19,138,-5,-5,-5],2,sand,hill)
    trace([50,6,64,13,73,8,81,16,87,8,98,-3,33,-3],1,hill,peak)
    trace([129,51,116,54,105,79,97,79,89,97,69,104,61,112,51,132,133,132],1.2,sand,hill)
    for x:F in [69,78,87]{
        trace([x,41,x-4,56],4.5,sand)
        trace([x,41,x-4,56],2.3,deck)
    }
    for i in 0..<4{
        let x=90+F(i)*7,y=70-F(i)*8
        trace([x,y,x+6,y-4,x+9,y+1,x+3,y+5],1,sand,deck)
    }
    let road:[F]=[44,114,49,93,73,82,89,74,103,55,99,43,78,30,63,32,50,24,32,35,12,32]
    trace(road,5.4,deck);trace(road,2.4,sand)
    trace([43,28,44,41,59,40,59,30],2,sand,deck)
    trace([38,32,51,22,64,32,51,29],1,sand,deck)
    for (x,y) in [(F(21),F(66)),(F(33),F(72))]{
        trace([x-4,y+3,x-1,y+5,x+5,y+2],1.6,sand)
        trace([x-3,y+1,x+1,y-6,x+2,y],0.7,sand,deck)
    }
    // AppKit adds an eXIf tag on some systems. Export only the color and
    // pixel chunks produced by this renderer, as the portable reader expects.
    let bytes=map.representation(using:.png,properties:[:])!
    var png=Data(bytes.prefix(8)),at=8
    while at+12<=bytes.count {
        let size=bytes[at..<at+4].reduce(0){$0*256+Int($1)}
        let tag=String(decoding:bytes[at+4..<at+8],as:UTF8.self)
        let end=at+12+size
        if tag != "eXIf" {png.append(bytes[at..<end])}
        at=end
    }
    try png.write(to:out.appendingPathComponent(night ? "harbor-night.png":"harbor.png"),options:.withoutOverwriting)
}
