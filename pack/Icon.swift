import AppKit
let root=URL(fileURLWithPath:CommandLine.arguments[1])
let rgb:(Int)->NSColor={n in NSColor(srgbRed:CGFloat(n>>16)/255,green:CGFloat((n>>8)&255)/255,blue:CGFloat(n&255)/255,alpha:1)}
for n in [16,32,128,256,512] {
    for s in 1...2{
        let w=n*s
        let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:w,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        let gc=NSGraphicsContext(bitmapImageRep:rep)!
        NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current=gc
        gc.cgContext.scaleBy(x:CGFloat(w)/1024,y:CGFloat(w)/1024)
        let border=NSBezierPath(roundedRect:NSRect(x:90,y:90,width:844,height:844),xRadius:194,yRadius:194)
        NSGradient(starting:rgb(0x102134),ending:rgb(0x193f46))!.draw(in:border,angle:68)
        border.lineWidth=9;rgb(0x33525f).setStroke();border.stroke()
        for (y,a,b) in [(188,0x206296,0x43a3c3),(323,0x1a9b9f,0x75e7be),(458,0x60dfc2,0xd7fff1)] {
            let c=CGFloat(y+168)
            let path=NSBezierPath()
            path.move(to:NSPoint(x:232,y:c-14))
            path.line(to:NSPoint(x:477,y:c-141))
            path.curve(to:NSPoint(x:547,y:c-141),controlPoint1:NSPoint(x:500,y:c-153),controlPoint2:NSPoint(x:524,y:c-153))
            path.line(to:NSPoint(x:792,y:c-14))
            path.curve(to:NSPoint(x:792,y:c+32),controlPoint1:NSPoint(x:815,y:c-2),controlPoint2:NSPoint(x:815,y:c+20))
            path.line(to:NSPoint(x:547,y:c+160))
            path.curve(to:NSPoint(x:477,y:c+160),controlPoint1:NSPoint(x:524,y:c+172),controlPoint2:NSPoint(x:500,y:c+172))
            path.line(to:NSPoint(x:232,y:c+32))
            path.curve(to:NSPoint(x:232,y:c-14),controlPoint1:NSPoint(x:209,y:c+20),controlPoint2:NSPoint(x:209,y:c-2))
            path.close(); NSGradient(starting:rgb(a),ending:rgb(b))!.draw(in:path,angle:80)
            path.lineWidth=7;rgb(0x132e3d).setStroke();path.stroke()
        }
        rgb(0x1c565c).setFill()
        let mountain=NSBezierPath();mountain.move(to:.init(x:359,y:617));mountain.line(to:.init(x:481,y:695));mountain.line(to:.init(x:550,y:636));mountain.line(to:.init(x:606,y:659));mountain.line(to:.init(x:677,y:613));mountain.line(to:.init(x:510,y:531));mountain.close();mountain.fill()
        NSBezierPath(ovalIn:.init(x:546,y:676,width:49,height:49)).fill()
        NSGraphicsContext.restoreGraphicsState()
        try rep.representation(using:.png,properties:[:])!.write(to:root.appendingPathComponent("icon_\(n)x\(n)"+(s==2 ? "@2x":"")+".png"))
    }
}
