// Original artwork for the example packs. This is an offline illustration
// tool, not code shipped in (or run by) a theme. The importer only sees PNGs.
// swift examples/BarArtwork.swift harbor|fontaine|travel|liyue <new artwork directory>
import AppKit

let args=CommandLine.arguments
guard args.count==3,["harbor","fontaine","travel","liyue"].contains(args[1]) else{exit(2)}
let liyue=args[1]=="liyue"
let travel=args[1]=="travel" || liyue
let water=args[1] != "harbor",out=URL(fileURLWithPath:args[2],isDirectory:true)
try FileManager.default.createDirectory(at:out,withIntermediateDirectories:false)
var night=false
typealias F=CGFloat
typealias P=NSBezierPath
let white=0xFFFFFF,deep=0x060F22
var sky:Int{water ? (night ? 0x142859:0x215998):(night ? 0x17384B:0x245C6F)}
var dark:Int{water ? (night ? 0x06122E:0x0A2A55):(night ? 0x071C2E:0x112E43)}
var gold:Int{water ? (night ? 0xF6B957:0xE8BD78):(night ? 0xFF9561:0xFA703E)}
var silk:Int{water ? 0xFFF3CF:0xFFF6D9}
var sea:Int{water ? (night ? 0x59B9FE:0x64D9FF):(night ? 0x54E4C6:0x7AF2EA)}
var pearl:Int{night ? 0xFFD883:0xE3FBFF}
var brass:[Int]{water ? [0x80502C,0xDBA55D,silk,0xF0C175,0x9E592B,0xFDD89A]:[0xFFDDB2,0xFA8358,0x84351F]}
func rgb(_ c:Int,_ a:F=1)->NSColor{
    NSColor(srgbRed:F((c>>16)&255)/255,green:F((c>>8)&255)/255,blue:F(c&255)/255,alpha:a)
}
func save(_ fn:()->Void){
    NSGraphicsContext.saveGraphicsState();fn();NSGraphicsContext.restoreGraphicsState()
}
func path(_ xy:[F],_ closed:Bool=true)->P{
    let p=P()
    for i in stride(from:0,to:xy.count,by:2){
        let pt=NSPoint(x:xy[i],y:xy[i+1])
        if i==0{p.move(to:pt)}else{p.line(to:pt)}
    }
    if closed{p.close()};return p
}
func disk(_ x:F,_ y:F,_ r:F)->P{P(ovalIn:NSRect(x:x-r,y:y-r,width:r*2,height:r*2))}
func box(_ x:F,_ y:F,_ w:F,_ h:F,_ r:F=0)->P{P(roundedRect:.init(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r)}
func gem(_ x:F,_ y:F,_ w:F,_ h:F)->P{path([x-w,y,x,y+h,x+w,y,x,y-h])}
func fill(_ p:P,_ c:Int,_ a:F=1){rgb(c,a).setFill();p.fill()}
func line(_ p:P,_ c:Int,_ w:F=1,_ a:F=1){
    rgb(c,a).setStroke();p.lineWidth=w;p.lineJoinStyle = .round;p.lineCapStyle = .round;p.stroke()
}
func draw(_ p:P,_ colors:[Int],_ angle:F = -90){
    NSGradient(colors:colors.map{rgb($0)})?.draw(in:p,angle:angle)
}
func light(_ x:F,_ y:F,_ r:F,_ color:Int,_ amount:F){
    NSGradient(colors:[rgb(color,amount),rgb(color,0)])?.draw(fromCenter:.init(x:x,y:y),radius:0,toCenter:.init(x:x,y:y),radius:r,options:[])
}
func turn(_ x:F,_ y:F,_ angle:F,_ fn:()->Void){
    save{
        let g=NSGraphicsContext.current!.cgContext
        g.translateBy(x:x,y:y);g.rotate(by:angle);fn()
    }
}
func ends(_ w:F,_ fn:()->Void){
    fn()
    save{
        let g=NSGraphicsContext.current!.cgContext;g.translateBy(x:w,y:0);g.scaleBy(x:-1,y:1);fn()
    }
}
func star(_ x:F,_ y:F,_ r:F,_ c:Int){
    var pts=[F]()
    for i in 0..<8{
        let t=F(i)*F.pi/4,d=r*(i%2==0 ? 1:0.26)
        pts.append(x+0.86*d*cos(t));pts.append(y+d*sin(t))
    }
    fill(path(pts),c)
}
func flower(_ x:F,_ y:F,_ r:F){
    light(x,y,r*1.6,sea,0.25)
    for i in 0..<5{
        turn(x,y,F(i)*2*F.pi/5){
            let leaf=P(ovalIn:.init(x:-r*0.34,y:0,width:r*0.68,height:r))
            draw(leaf,[0xD9F6FF,0x7EBCFF,0x305BC3]);line(leaf,0xDEEDFF,0.32,0.82)
        }
    }
    fill(disk(x,y,r*0.24),gold);star(x,y,r*0.55,silk)
}
func wave(_ w:F,_ y:F,_ a:F,_ cycles:F,_ phase:F)->P{
    var pts=[F]()
    for i in 0...240{
        let t=F(i)/240
        pts.append(w*t);pts.append(y+a*sin(phase+cycles*2*F.pi*t))
    }
    return path(pts,false)
}
func image(_ name:String,_ width:Int,_ height:Int,_ scale:Int=3,_ job:(F,F)->Void)throws{
    let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width*scale,pixelsHigh:height*scale,bitsPerSample:8,
        samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    save{
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
        NSGraphicsContext.current!.cgContext.scaleBy(x:F(scale),y:F(scale))
        job(F(width),F(height))
    }
    let suffix=night ? "-dark":""
    let data=rep.representation(using:.png,properties:[:])!
    try data.write(to:out.appendingPathComponent("bar-"+name+suffix+".png"),options:.withoutOverwriting)
}

// Negative space matters here. The desktop applies a vertical fade, leaving
// both the system menu and the wallpaper between the arches untouched.
func banner(_ w:F,_ h:F){
    if water{
        ends(w){
            let span:F=89
            let rim=night ? 0xB5E7FF:0x0D457D
            for j in 0...4{
                let x=F(j)*span+6
                let fade:[F]=[1,0.94,0.74,0.47,0.21]
                let alpha=fade[j]
                func arch(_ offset:F)->P{
                    let p=P()
                    p.move(to:NSPoint(x:x,y:6+offset))
                    p.curve(to:.init(x:x+span/2,y:25+offset),controlPoint1:.init(x:x+6,y:21+offset),
                            controlPoint2:.init(x:x+24,y:25+offset))
                    p.curve(to:.init(x:x+span,y:6+offset),controlPoint1:.init(x:x+span-24,y:25+offset),
                            controlPoint2:.init(x:x+span-6,y:21+offset))
                    return p
                }
                line(arch(-1.2),dark,3.0,0.46*alpha)
                line(arch(-1.1),rim,1.4,0.90*alpha)
                line(arch(0.6),night ? gold:0xFFE1A5,1.35,alpha)
                line(arch(3.8),rim,0.72,0.74*alpha)
                let crown=x+span/2
                fill(gem(crown,25,4.0,5.8),dark,0.88*alpha)
                fill(gem(crown,25,2.8,4.6),gold,alpha)
                fill(gem(crown,25,1.2,2.4),silk,alpha)
                for side:F in [-1,1]{
                    for n in 1...4{
                        let dx=F(n)*7.7
                        let y:F=29.5-0.0059*dx*dx
                        fill(disk(crown+side*dx,y,0.74),silk,0.8*alpha)
                    }
                    let pier=path([x+side*1.6,4,x+side*2.7,15,x+side*10.8,25.5,x+side*2.4,29],false)
                    line(pier,gold,1.05,alpha)
                }
                fill(gem(x,21,4.8,10.5),rim,0.7*alpha)
                fill(gem(x,21,2.6,6.8),silk,alpha)
                fill(gem(x,21,1.65,3.8),gold,alpha)
                if j%2==0{
                    line(path([crown,21,crown,16],false),silk,0.86,alpha)
                    light(crown,13,12,night ? gold:sea,0.63*alpha)
                    fill(gem(crown,13,2.9,4.8),deep,0.8*alpha)
                    fill(gem(crown,13,1.9,3.75),night ? 0xFFD18A:0xA3EAFF,alpha)
                }
            }
        }
    }else{
        // A radio signal scattered over the horizon, with no solid title strip.
        for i in 0...3{
            let p=wave(w,18+F(i)*2,3.8+F(i)*1.65,4+F(i),F(i)*0.54)
            line(p,dark,2.8,0.24);line(p,i==1 ? gold:sea,i==1 ? 1.65:1.12,0.88-F(i)*0.12)
        }
        for i in 0...120{
            let x=F(i)*8
            fill(box(x,28,0.92,i%5==0 ? 5.0:2),i%5==0 ? silk:sea,0.73)
        }
        ends(w){
            for i in 0..<29{
                let k=F(i)
                let length=2.5+(1+sin(k*0.77))*5.5
                fill(box(6+6*k,17-length/2,2.2,length,1),abs(i-11)<4 ? gold:pearl,0.94-k*0.023)
            }
            light(73,18,16,gold,0.43)
        }
    }
}

// A dedicated status-size lantern. The handle and outline survive at 18 pt.
func lamp(_ w:F,_ h:F){
    let halo=P()
    halo.appendArc(withCenter:.init(x:32,y:51),radius:9,startAngle:0,endAngle:180)
    line(halo,deep,7);line(halo,0xFFD383,3.5)
    let glass=path([12,40,52,40,46,11,18,11])
    draw(glass,night ? [0xFF8C30,0xFFE297,0xF9AF40]:[0x2D74C1,0x80E4FF,0x2476C1])
    line(glass,deep,6.4);line(glass,0xF7BF5C,2.5)
    let roof=path([6,41,25,51,39,51,58,41,53,36,11,36])
    fill(roof,deep);line(roof,deep,4.8)
    draw(roof,[0xFFEFAD,0xF5AF43,0xBE7935])
    for x:F in [22,42]{
        line(path([x,36,32+(x-32)*0.70,11],false),dark,2.8)
    }
    fill(box(13,4,38,10,3),deep)
    fill(box(17,7,30,4,2),0xFFD373)
    star(32,24,9.5,0xFFFEF0)
}

func bezel(_ w:F,_ h:F){
    if water{
        let q=path([1,h/2,6,h*0.72,6,h-15,18,h-3,42,h-3,49,h-1,w-49,h-1,w-42,h-3,w-18,h-3,w-6,h-15,w-6,h*0.72,w-1,h/2,w-6,h*0.28,w-6,15,w-18,3,w-42,3,w-49,1,49,1,42,3,18,3,6,15,6,h*0.28])
        draw(q,[sky,dark,night ? 0x0E1B40:0x2A548D,dark])
        line(q,0x4B2925,2.7);line(q,gold,1.8);line(q,silk,0.48)
        save{q.addClip()
            for i in 0...44{
                let x=F(i)*12.0
                line(path([x-20,0,x+22,h],false),sea,0.6,0.05)
                fill(disk(x,h-5.8,0.75),silk,0.47)
            }
        }
        for y in [F(4),h-4]{draw(box(44,y,w-88,1.3),brass)}
        ends(w){
            let scroll=P()
            scroll.move(to:.init(x:8,y:h/2))
            scroll.curve(to:.init(x:52,y:h-4),controlPoint1:.init(x:12,y:h-15),controlPoint2:.init(x:18,y:h-6))
            line(scroll,gold,1.4)
            line(path([8,h/2,12,18,22,8,52,4],false),gold,1.45)
            for i in 0..<3{
                turn(21+F(i)*6,9-F(i),0.42){draw(P(ovalIn:.init(x:-1.3,y:-1.2,width:7.4,height:2.6)),brass)}
            }
            draw(gem(9,h/2,7.5,16),brass)
            draw(gem(9,h/2,5.5,11.2),[white,sea,0x145BEF,0x0A2960],-62)
            line(gem(9,h/2,5.5,11.2),silk,0.75);star(8,h/2+3,3,silk)
            flower(19,h-10,5.8);flower(29,h-8,3.7)
            light(21,9,16,pearl,0.36)
        }
    }else{
        let pane=box(2,3,w-4,h-6,21)
        draw(pane,[night ? 0x366076:0xA7DBD9,sky,dark,dark,0x193C4C])
        line(pane,0x061A2B,2.4);line(pane,0xA9EAED,1,0.72)
        save{pane.addClip()
            for i in 0...3 {line(wave(w,9+F(i)*2.7,2,8,0.42*F(i)),sea,1.0,0.22)}
            fill(box(16,h-8,w-32,1),white,0.32)
            for i in 0...120{fill(box(F(i)*4,3,0.7,i%5==0 ? 4:2.3),sea,0.7)}
        }
        ends(w){
            for y in [F(15),h-15]{
                fill(disk(14,y,3.9),deep);draw(disk(14,y,3.1),[0xA9C8CC,0x2C485B])
                line(path([12.4,y-1.5,15.6,y+1.5],false),dark,1.25)
            }
            fill(box(6,h/2-12,9,24,4.5),deep)
            for i in 0..<4{
                let y=h/2-7.5+F(i)*5
                fill(box(8,y-1.5,5,3,1),i==3 ? gold:sea)
                light(10,y,6,i==3 ? gold:sea,0.35)
            }
        }
    }
}
func beacon(_ w:F,_ h:F){
    // Tower with two light cones / a suspended, fluted café lamp.
    if water{
        let bow=P()
        bow.appendArc(withCenter:.init(x:32,y:51),radius:9,startAngle:0,endAngle:180)
        line(bow,gold,2.7)
        draw(path([9,41,25,51,32,56,39,51,55,41,51,37,13,37]),brass)
        let window=path([15,38,49,38,43,10,21,10])
        draw(window,[night ? 0xEF832A:0x2D65B7,pearl,night ? 0xFFBA4B:sea]);line(window,deep,2.3)
        line(window,gold,1.45)
        for x:F in [24,40]{line(path([x,37,(x-32)*0.66+32,11],false),dark,1.6)}
        draw(box(17,6,30,6,2.2),brass)
        fill(gem(32,7,6,6),gold)
        light(32,25,24,pearl,0.63);star(32,25,10,white)
    }else{
        fill(path([4,40,4,57,31,50,60,57,60,40,31,47]),pearl,night ? 0.55:0.28)
        let tower=path([24,44,40,44,45,10,19,10])
        fill(tower,0xF1EDDE);line(tower,deep,1.6)
        fill(path([22,30,42,30,43,20,21,20]),gold)
        fill(box(26,44,12,9),pearl)
        fill(path([20,53,32,62,44,53]),gold)
        fill(box(19,42,26,4,1.8),dark)
        fill(box(29,8,6,10,2),dark)
        if night{light(32,48,14,gold,0.72);star(32,48,6,white)}
        for i in 0...2{line(wave(62,5+F(i)*3,1.6,2,0.54*F(i)),i==1 ? 0xF2FBFF:sea,2.6)}
    }
}
func folder(_ w:F,_ h:F){
    let rear=path([3,12,3,49,8,54,24,54,32,47,57,47,61,43,61,12])
    draw(rear,water ? brass:[0xFFAC76,0xCE4926])
    draw(box(7,14,50,29,3),[white,0xCADAE9])
    let front=box(2,8,60,31,6)
    draw(front,water ? [0x599BDF,0x203D8A,0x142960]:[0x78E5EA,0x27969B,0x195468])
    line(front,water ? gold:0xAEF0E6,1.2)
    if water{
        draw(gem(32,24,12,14),brass)
        draw(gem(32,24,9,11),[white,sea,0x1541AE])
        star(32,26,6,white)
        ends(w){line(path([6,30,14,23,22,23],false),gold,1)}
    }else{
        for i in 0...2{line(wave(48,14+F(i)*4,1.6,2,0.5*F(i)),i==2 ? silk:sea,2)}
        fill(disk(45,29,5.2),silk)
    }
}
func grid(_ w:F,_ h:F){
    let face=disk(32,32,27)
    draw(face,[sky,dark]);line(face,water ? gold:sea,1.45)
    for i in 0..<(water ? 12:24){
        turn(32,32,F(i)*2*F.pi/(water ? 12:24)){
            if water{draw(gem(0,22,1.6,4),brass)}
            else{fill(box(-0.7,19,1.4,i%3==0 ? 6:3.5,0.7),i%3==0 ? gold:sea)}
        }
    }
    if water{
        for x:F in [25,39]{for y:F in [25,39]{draw(gem(x,y,6,6),[silk,gold])}}
        star(32,32,5,white)
    }else{
        draw(disk(32,32,16),[0x6FA4AD,0x17313F]);fill(disk(32,32,12),dark)
        line(path([32,32,42,47],false),gold,3)
        fill(disk(32,32,3.2),silk)
    }
}
// Small pictograms designed for a 36–70 pt Dock. Keep recognizable semantics
// while borrowing materials, geometry and light from the scene.
let programs=["browser","editor","codex","terminal","mail","music","notes","photos","settings"]
func symbol(_ key:String){
    let bright=water ? silk:0xE7FFFA
    let edge=water ? gold:sea
    let cold=water ? sea:gold
    let lineColor=water ? 0xFFF3CB:0xDBFFF8
    let ink=water ? 0x113359:0x143543
    let gradient=[bright,edge,bright]
    func stroke(_ points:[F],_ width:F=3.6,_ c:Int?=nil){
        line(path(points,false),c ?? lineColor,width)
    }
    switch key{
    case "browser":
        draw(disk(32,32,24),[sky,dark]);line(disk(32,32,24),edge,2.5)
        for i in 0..<12{turn(32,32,F(i)*F.pi/6){
            fill(box(-0.85,17,1.7,4,0.85),i%3==0 ? bright:edge)
        }}
        turn(32,32,-0.62){
            draw(path([-6,0,0,25,6,0]),[white,cold]);draw(path([-6,0,0,-25,6,0]),[bright,edge])
            fill(disk(0,0,4),ink);line(disk(0,0,4),bright,1.6)
        }
    case "editor":
        let book=path([9,11,9,46,29,52,51,47,51,12,30,17])
        draw(book,[sky,dark]);line(book,edge,2.2)
        stroke([23,37,16,31,23,25],2.85)
        stroke([34,37,41,31,34,25],2.85)
        stroke([32,42,26,21],2.8,cold)
        draw(path([33,13,42,32,56,47,60,48,57,36,50,25]),gradient,-45)
        stroke([32,11,52,36],1.85,ink)
    case "codex":
        // An unfolding writing quill with a small cursor.
        draw(path([8,15,8,44,27,54,51,43,51,15,29,9]),[sky,dark])
        stroke([41,48,27,54,8,44,8,15,29,9,51,15,51,23],2.3,edge)
        stroke([16,37,25,30,16,23],3.3)
        stroke([28,23,36,23],3.5)
        draw(path([29,18,31,33,42,52,57,58,55,45,49,41,55,42,49,33,41,30,47,30,40,23]),[bright,edge,cold],-62)
        stroke([28,16,48,46],1.6,ink);star(48,16,7,cold)
    case "terminal":
        let shell=box(5,10,54,44,9)
        draw(shell,[sky,dark]);line(shell,edge,2.35)
        stroke([6,42,58,42],1.7,edge)
        for i in 0..<3{fill(disk(14+F(i)*7,48,1.9),i==1 ? cold:bright)}
        stroke([16,34,25,27,16,20],3.9)
        stroke([31,20,45,20],3.7,cold)
    case "mail":
        let envelope=box(4,11,56,40,6)
        draw(envelope,[bright,edge]);line(envelope,bright,1.4)
        stroke([7,14,28,33,36,33,57,14],2,ink)
        let flap=path([5,48,32,25,59,48,55,52,9,52])
        draw(flap,[white,bright,edge]);line(flap,ink,1.9)
        if water{draw(gem(32,26,6,9),[white,cold,sky]);line(gem(32,26,6,9),gold,1.7)}
        else{fill(disk(32,27,5.6),gold);line(disk(32,27,5.6),silk,1.3)}
    case "music":
        let record=disk(31,31,24)
        draw(record,[sky,dark]);line(record,edge,2)
        for radius:F in [15,19]{line(disk(31,31,radius),cold,0.9,0.6)}
        draw(path([23,20,23,47,48,53,48,25,44,24,44,43,27,39,27,19]),gradient)
        for (x,y):(F,F) in [(19,19),(40,24)]{
            draw(P(ovalIn:NSRect(x:x-8,y:y-6,width:16,height:12)),gradient)
        }
    case "notes":
        let page=box(11,6,42,50,5)
        draw(page,[bright,0xFFDBA0]);line(page,edge,1.4)
        for i in 0..<3{stroke([22,47-F(i)*11,39-F(i)*3,47-F(i)*11],2.8,ink)}
        draw(path([39,55,48,55,48,31,43,36,39,31]),[sky,cold])
        for i in 0..<4{fill(box(7,14+F(i)*11,10,4,2),edge);line(box(7,14+F(i)*11,10,4,2),ink,0.9)}
        star(41,17,7,sky)
    case "photos":
        for i in 0..<6{turn(32,32,F(i)*F.pi/3){
            let leaf=P(ovalIn:NSRect(x:-8,y:4,width:16,height:23))
            draw(leaf,[i%2==0 ? cold:edge,bright],60);line(leaf,ink,1)
        }}
        draw(disk(32,32,10),[sky,dark]);line(disk(32,32,10),edge,1.25)
        star(32,32,6,bright)
    case "settings":
        for i in 0..<8{turn(32,32,F(i)*F.pi/4){
            draw(box(-4.3,16,8.6,10,1.6),gradient)
        }}
        draw(disk(32,32,21),gradient);fill(disk(32,32,15),ink)
        line(disk(32,32,13),edge,1.6)
        draw(water ? gem(32,32,7,11):disk(32,32,8),[white,cold,sky],-60)
    default:break
    }
}
func mount(_ key:String){
    let backing=water ? path([6,16,6,48,16,58,48,58,58,48,58,16,48,6,16,6]) : box(4,4,56,56,15)
    draw(backing,[sky,dark,sky],-80)
    line(backing,water ? gold:sea,1.6,0.87)
    if water{
        for x:F in [6,58]{draw(gem(x,32,3.1,6.4),brass)}
        for y:F in [6,58]{fill(gem(32,y,5,2),silk)}
        light(31,42,21,sea,0.3)
    }else{
        line(box(7,7,50,50,12),silk,0.85,0.36)
        for x:F in [12,52]{fill(disk(x,12,1.7),gold)}
        fill(box(25,55,14,2.6,1.3),gold)
    }
    if key != "plate"{
        save{
            let g=NSGraphicsContext.current!.cgContext
            g.translateBy(x:32,y:32);g.scaleBy(x:0.785,y:0.785);g.translateBy(x:-32,y:-32)
            symbol(key)
        }
    }
}

// Low-contrast edge shading and two independent utility actions. The app
// silhouettes are supplied by macOS, so they don't need a second frame.
// Ginkgo fan leaves. The top strip decorates the two corners only. The
// system menu must continue to read as part of the underlying wallpaper.
func ginkgo(_ x:F,_ y:F,_ r:F,_ tilt:F){
    turn(x,y,tilt){
        let g=NSGraphicsContext.current!.cgContext
        g.scaleBy(x:r,y:r)
        let p=P()
        p.move(to:.zero)
        p.curve(to:.init(x:-0.87,y:0.58),controlPoint1:.init(x:-0.24,y:0.38),controlPoint2:.init(x:-0.52,y:0.25))
        p.curve(to:.init(x:-0.13,y:1.1),controlPoint1:.init(x:-0.72,y:0.99),controlPoint2:.init(x:-0.36,y:1))
        p.line(to:.init(x:0,y:0.78))
        p.line(to:.init(x:0.1,y:1.05))
        p.curve(to:.init(x:0.89,y:0.63),controlPoint1:.init(x:0.38,y:1.14),controlPoint2:.init(x:0.63,y:0.9))
        p.curve(to:.zero,controlPoint1:.init(x:0.6,y:0.2),controlPoint2:.init(x:0.2,y:0.37))
        p.close()
        draw(p,[0xFFF3B9,0xEDAF3A,0xAF6025])
        for d:F in [-0.53,-0.3,0.27,0.54] {
            line(path([0,0,d,0.83],false),0xFFE795,0.036,0.82)
        }
        line(path([0,0,0.04,-0.45],false),0xF6CA6A,0.065)
    }
}
func harborTrim(_ w:F,_ h:F){
    ends(w){
        line(path([0,36,37,31,59,23,99,22,119,19,213,19],false),0xFFDB83,0.9,0.6)
        line(path([0,20,24,21,68,30,108,30,122,26,172,26],false),0xFFE0A1,0.6,0.4)
        ginkgo(24,28,13,3.5)
        ginkgo(54,25,9,2.35)
        ginkgo(88,22,7,-2.46)
        for x:F in [130,140,180,201]{fill(disk(x,19,0.95),0xFFEAC8,0.82)}
    }
}
func lacquer(_ w:F,_ h:F){
    let tone=night ? 0x0D1C20:0x2D1F1C
    let field=box(4,4,w-8,h-8,24)
    NSGradient(colors:[rgb(tone,0.82),rgb(tone,0.5),rgb(tone,0.06)])?.draw(in:field,angle:90)
    let rail=NSRect(x:28,y:5,width:w-56,height:1.4)
    NSGradient(colors:[rgb(0xF1B761,0),rgb(0xFFDC95,0.82),rgb(0xF5BE62,0.50),rgb(0xF1B761,0)])?.draw(in:rail,angle:0)
    ends(w){
        line(path([6,42,6,26,14,18,14,12,21,12,28,5,70,5],false),0xFFDC95,1.1,0.8)
        ginkgo(17,17,8,-0.48)
        ginkgo(28,11,4.5,-0.81)
    }
}
func lantern(_ w:F,_ h:F){
    light(32,32,31,0xFBA03E,night ? 0.5:0.22)
    line(box(27,50,10,10,5),0x542020,3)
    line(path([32,17,32,9],false),0xFFDC75,2)
    draw(path([30,10,34,10,36,2,28,2]),[0xFF9D39,0xBA361D])
    let shade=path([11,44,23,53,41,53,53,44,51,24,40,16,24,16,13,24])
    draw(shade,[0xA52D1E,0xEC6932,0xA02812]);line(shade,0x38161A,2.4)
    draw(box(22,20,20,29,3),[0xE9903E,0xFFF4B5,0xF19A35])
    ends(w){
        line(path([13,42,22,47,22,22,14,26],false),0xFFD067,1.3)
        line(path([6,48,10,47,25,55,32,55],false),0x5B231B,4)
        line(path([6,48,10,47,25,55,32,55],false),0xFFCD67,1.6)
    }
    for y:F in [16,51]{draw(box(21,y,22,4,1.2),[0x58281A,0xF2BA67,0x7F471D])}
    ginkgo(31,31,8,-0.4)
    fill(disk(32,13,2.6),0x87D6AD)
}
func travelStrip(_ w:F,_ h:F){
    let field=box(3,3,w-6,h-6,(h-6)/2)
    let opacity:F=night ? 0.59:0.68
    NSGradient(colors:[rgb(0x152434,opacity),rgb(0x142133,opacity*0.66),rgb(0x152434,0)])?
        .draw(in:field,angle:90)
    let lineRect=NSRect(x:18,y:4,width:w-36,height:1.5)
    NSGradient(colors:[rgb(silk,0),rgb(silk,0.52),rgb(silk,0.52),rgb(silk,0)])?
        .draw(in:lineRect,angle:0)
}
func travelAction(_ key:String)throws{
    try image(key,64,64,4){_,_ in
        let ink=liyue ? 0xFFEBBE:0xF7F4E6
        let r:F=key=="fold" || key=="unfold" ? 18:27
        fill(disk(32,32,r),liyue ? 0x34201D:0x17243A,0.62)
        line(disk(32,32,r),ink,1.25,0.83)
        if key=="grid" {
            line(box(26,38,12,10,4),ink,2.9)
            let pack=box(18,16,28,17,4)
            pack.append(path([19,33,32,24,45,33]))
            for x:F in [22,40]{pack.append(box(x,19,2,9,1))}
            pack.windingRule = .evenOdd
            fill(pack,ink)
            fill(path([17,38,21,43,43,43,47,38,37,31,32,35,27,31]),ink)
            fill(gem(32,30,2.8,3.2),ink)
            ends(64){fill(box(14,20,2.7,10,1),ink)}
        }else if key=="folder"{
            fill(path([14,20,15,42,26,42,30,38,49,38,49,35,21,35,16,20]),ink)
            fill(path([18,20,23,32,51,32,45,20]),ink)
        }else if key=="home"{
            line(box(26,38,12,11,5),ink,2)
            fill(path([16,35,25,43,39,43,48,35]),ink)
            ends(64){line(path([19,34,22,20,27,18],false),ink,2.8)}
            line(path([22,17,42,17],false),ink,3)
            star(32,26,8,night ? pearl:ink)
        }else{
            turn(32,32,key=="unfold" ? .pi:0){
                line(path([-8,3,0,-4,8,3],false),ink,3)
            }
        }
    }
}
func travelState()throws{
    for key in ["selected","hover"]{
        try image(key,72,72,3){_,_ in
            let shade=key=="selected" ? (liyue ? 0xFFD37A:0xA6F6E7):silk
            light(36,35,35,shade,key=="selected" ? 0.40:0.33)
            if key=="hover" {
                line(disk(36,36,33),silk,1.6,0.92)
            }else{
                let p=P()
                p.appendArc(withCenter:NSPoint(x:36,y:36),radius:32,startAngle:206,endAngle:334)
                line(p,shade,2.0)
            }
        }
    }
    for key in ["running","active"]{
        try image(key,48,12,4){_,_ in
            let w:F=key=="running" ? 12:27
            fill(box(23-w/2,3,w+2,5,2.5),0x142439,0.65)
            fill(box(24-w/2,4,w,3,1.5),key=="running" ? silk:(liyue ? 0xFFC15C:0x92F6C6))
        }
    }
}
for darkVariant in [false,true]{
    night=darkVariant
    try image("top",960,36,2,liyue ? harborTrim:banner)
    if travel{
        try image("dock",480,80,3,liyue ? lacquer:travelStrip)
        try image("mark",64,64,3,liyue ? lantern:lamp)
        if liyue{try image("home",64,64,4,lantern)}else{try travelAction("home")}
        if !night{
            for key in ["grid","folder","fold","unfold"]{try travelAction(key)}
            try travelState()
        }
        continue
    }
    try image("dock",480,80,3,bezel)
    try image("home",64,64,4,beacon)
    try image("folder",64,64,4,folder)
    try image("grid",64,64,4,grid)
    try image("mark",64,64,3,water ? lamp:beacon)
    for program in programs+["plate"]{
        try image(program,64,64,4){_,_ in mount(program)}
    }
    if darkVariant{continue}
    for key in ["fold","unfold"]{
        try image(key,64,64){w,h in
            if key=="unfold"{
                let g=NSGraphicsContext.current!.cgContext;g.translateBy(x:0,y:h);g.scaleBy(x:1,y:-1)
            }
            if water{
                ends(w){
                    draw(path([31,18,8,35,4,45,25,38,32,27]),brass)
                    fill(gem(17,30,8,2),silk)
                }
                draw(gem(32,33,6,12),[white,sea,0x3277C9])
            }else{
                for y:F in [27,37]{line(path([14,y+5,32,y-6,50,y+5],false),y==27 ? sea:silk,4.3)}
            }
        }
    }
    for key in ["selected","hover"]{
        try image(key,64,64){_,_ in
            let c=key=="hover" ? sea:gold
            light(32,31,32,c,0.45)
            if water{
                ends(64){
                    line(path([6,20,6,43,15,53,23,53],false),c,1.2,0.86)
                    fill(gem(6,32,2.5,5),silk,0.74)
                }
            }else{line(box(6,6,52,52,16),c,1.4,0.63)}
        }
    }
    for key in ["running","active"]{
        try image(key,48,12,4){_,_ in
            let c=key=="active" ? gold:sea
            if water{
                fill(gem(24,6,23,1.7),c);draw(gem(24,6,10,5),brass)
                fill(gem(24,6,7,3.7),c);star(24,6,4,silk)
            }else{
                let n=key=="active" ? 3:1
                for i in -n...n{fill(box(22+F(i)*6,3,4,6,1.2),c)}
            }
        }
    }
}
let layers=try FileManager.default.contentsOfDirectory(atPath:out.path)
    .filter{$0.hasPrefix("bar-") && $0.hasSuffix(".png")}.map{String($0.dropFirst(4).dropLast(4))}.sorted()
var spec:[String:Any]=["iconScale":77,"topCap":260,"dockCap":70,"topFit":"stretch","dockFit":"stretch","art":layers]
if travel{spec["appIcons"]="system";spec["iconScale"]=100}
try JSONSerialization.data(withJSONObject:spec,options:[.prettyPrinted,.sortedKeys])
    .write(to:out.appendingPathComponent("bars.json"),options:.withoutOverwriting)
