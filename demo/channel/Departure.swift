// An independent, seamless 15-second interlude. No screenshots or game assets.
// All elements use the same vector drawing API as the posters in Station.swift.
import AppKit

enum Departure {
    static let count=450
    static func run()throws{
        let args=CommandLine.arguments
        guard args.count==4,let width=Int(args[1]),(640...3840).contains(width),width%16==0,
              ["starport","transit"].contains(args[2]),let requested=Int(args[3]),(-1...count).contains(requested) else{
            fputs("width starport|transit frame (-1 for the full clip)\n",stderr);exit(2)
        }
        let height=width*9/16
        let info=CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let space=CGColorSpace(name:CGColorSpace.sRGB)!
        let size=width*height*4
        let memory=UnsafeMutableRawPointer.allocate(byteCount:size,alignment:64)
        defer{memory.deallocate()}
        guard let ctx=CGContext(data:memory,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:space,bitmapInfo:info) else{exit(3)}
        ctx.translateBy(x:0,y:F(height));ctx.scaleBy(x:F(width)/1600,y:-F(height)/900)
        ctx.setLineJoin(.round);ctx.setLineCap(.round)
        let painter=Station(ctx,phase:2)
        let frames=requested<0 ? 0..<count : requested..<(requested+1)
        for i in frames{
            try autoreleasepool{
                painter.departure(F(i % count)/F(count),transit:args[2]=="transit")
                ctx.flush()
                try FileHandle.standardOutput.write(contentsOf:Data(bytesNoCopy:memory,count:size,deallocator:.none))
            }
        }
    }
}

extension Station {
    private var gold:Int {0xFFCB48}
    private var sea:Int {0x44E9ED}
    private var enamel:Int {0x172335}
    private var white:Int {0xFFE8BC}

    private func duskSky(_ t:F){
        let a=t * (2*F.pi)
        fade(-1,299,0x17234D,0x8E547F)
        fade(297,272,0x8E547F,0xFFB356)
        box(0,568,1600,333,0xFFB356)
        glow(1154,354,448,0xFF8A31,0.82)
        spot(1154,354,181,0xFFDF81)
        g.saveGState();g.addEllipse(in:.init(x:973,y:173,width:362,height:362));g.clip()
        fade(170,369,0xFFF7BF,0xFF9842)
        for i in 0..<12{box(964,F(367+11*i),380,F(i)*0.4+1,0xE35C4D,0,0.77)}
        g.restoreGState()
        ring(1154,354,191,0xFFE5A6,1,0.45)
        for i in 0..<78{
            let x=F((i*731)%1621),y=F((i*i*127+73)%246)
            let glow=0.42+0.25*cos(a*2+F(i))
            if hypot(x-1154,y-354)>185{spot(x,y,i%8==0 ? 1.7:0.9,white,glow)}
        }
        for i in 0..<13{
            let scale=F((i*83)%97)/97+0.3
            let x=F((i*459)%1854-106)+scale*17*sin(a+F(i))
            group(x,F(i*143%233+115),scale){
                shape([-280,8,-173,3,-71,3,-34,-14,21,-15,54,-35,81,-35,104,-14,127,-14,151,1,272,7],0xFFC879,0.3)
                line([-123,8,179,8],white,1.35,0.64)
                line([-184,14,-10,14],white,1.1,0.4)
            }
        }
        for k in 0..<3{
            var xy:[F]=[-100,607]
            for i in 0...36{
                let y=411+F(k*47)-F((i*53+i*i*17+k*11)%73)-43*abs(sin(F(i)*0.66))
                xy += [F(i*51-70),y]
            }
            xy += [1800,640]
            shape(xy,[0xCC6460,0xA65061,0x563F60][k],0.8)
        }
        for i in 0...2{
            let x = (t*2070+F(394+i*713)).truncatingRemainder(dividingBy:2070)-224
            let y = F([168,254,312][i])+6*sin(a+F(i*3))
            group(x,y,F([65,35,23][i])/100){
                group(0,0,1,-0.045){
                    shape([-85,-7,-132,-36,-118,-39,-36,-15,-50,14,-126,29,-122,16],ink)
                    box(-29,15,69,23,ink,8)
                    box(-22,21,52,4,lit)
                    g.setFillColor(color(ink))
                    g.fillEllipse(in:.init(x:-94,y:-34,width:200,height:64))
                    g.setFillColor(color(copper))
                    g.fillEllipse(in:.init(x:-92,y:-33,width:193,height:44))
                    box(-74,-6,158,8,0xFFDC93,4)
                    for x:F in [-52,57]{line([x,-27,x,16],ink,5)}
                    spot(97,0,4,sea)
                    glow(98,0,28,sea,0.65)
                }
            }
        }
    }

    private func terminus(_ t:F,_ name:String){
        let a=t*(2*F.pi)
        // Atmospheric layers behind the platforms, each with its own light cadence.
        for band in 0..<2{
            for i in -1..<31{
                let x=F(i*57)+F(band*11),w=F(34+(i+5)*213%41)
                let h=F(65+((i+2)*117+band*83)%165),y=595-h+F(band*65)
                box(x,y,w,h+18,band==0 ? 0x684269:0x353456)
                box(x+1,y,w*0.25,h,band==0 ? 0xAE575D:0x6A4357)
                if i%4==0{
                    box(x+5,y-17,w-12,18,shade)
                    line([x+13,y-15,x+13,y-51],shade,3)
                    spot(x+13,y-51,2,signal)
                }
                for j in 1..<Int(h/13) where (j+i)%4 != 1 {
                    let flash=sin(F(j*101+i*33)+a)
                    box(x+4,y+F(j*12),w-10,3.5,flash>0 ? white:0xFF8748,0,0.43+0.27*flash)
                }
            }
        }
        // Raised cross-city railway, passing behind the clock and cable supports.
        group(-30,512,1,-0.06){
            for i in 0...11{
                let x=F(i*160)
                shape([x,0,x+63,0,x+46,45,x+48,197,x+18,197,x+19,45],0x272748)
                box(x+14,32,7,163,copper)
            }
            box(0,0,1720,24,0x20223C);box(0,0,1720,5,0xFBB266)
            for i in 0...80{box(F(i*22),-11,2,11,ink)}
            line([0,-11,1720,-11],ink,1.5)
            let x=1850-2780*((t+0.13).truncatingRemainder(dividingBy:1))
            for i in 0..<5{
                group(x+F(i*150),-56) {
                    box(0,0,147,53,ink,9)
                    box(1,2,145,43,white,7)
                    box(1,8,145,7,signal)
                    box(1,36,145,6,signal)
                    for j in 0..<10{box(F(6+j*14),16,10,15,0x644861,3)}
                    box(6,18,133,6,lit,2,0.68)
                    if i==0 {spot(0,30,6,sun);glow(-3,30,50,lit,0.74)}
                }
            }
        }
        // Central hall, glazed fanlight and fluted observation tower.
        group(446,281){
            for i in 0..<6{
                let w=224-F(i*32),y=F(173-i*54)
                box(-w,y,w*2,380-y,0x262941)
                box(-w,y,w*0.76,380-y,0x635063)
                box(w*0.45,y,w*0.55,380-y,0xAE6650)
                box(w-21,y,19,380-y,ivory)
                box(-w-4,y,w*2+8,6,enamel)
                box(-w+5,y+8,5,342-y,white)
                for k in 0...1{box(-w+14+F(k*8),y+12,4,334-y,ink)}
            }
            for x:F in [-37,0,37]{
                let y:F = x==0 ? -182:-142
                line([x,-99,x,y],ink,4);spot(x,y,3.8,0xFF512B)
                glow(x,y,27,0xFF4E23,0.51+0.39*cos(a*6))
            }
            box(-103,-91,206,190,0x202237,5)
            box(-98,-86,196,180,0xAD5C45,3)
            box(-95,-81,188,173,ink,2)
            spot(0,5,82,deep);spot(0,5,76,white)
            ring(0,5,80,0xDF7B46,3)
            for i in 0..<60 {group(0,5,1,F(i)*F.pi/30){line([0,-71,0,i%5==0 ? -58:-68],deep,i%5==0 ? 5:1.5)}}
            line([0,5,-35,-15],ink,7);line([0,5,29,-44],ink,5)
            group(0,5,1,a){line([0,15,0,-64],signal,2.5);spot(0,-62,3,signal)}
            spot(0,5,6,ink)
            for j in -5...5{
                let x=F(j*15)
                box(x-4,117,9,93,deep,2);box(x-2,120,4,85,0xFFB659)
                for k in 1...5{box(x-4,F(120+k*14),9,2,ink)}
            }
            box(-160,205,320,58,ink,3)
            box(-155,210,310,2,white)
            ticks(-145,223,4,8,gold);ticks(118,223,4,8,gold)
            label(name,0,236,23,white,2.2)
            for (r,c) in [(106,deep),(99,brass),(96,ink),(88,gold),(85,deep)]{
                spot(0,367,F(r),c)
            }
            for i in 0...16{
                group(0,367,1,F(i-8)*F.pi/16){line([0,-104,0,-62],ink,4)}
            }
            for x:F in [-195,-174,-153,-132,132,153,174,195]{
                box(x-7,279,14,58,deep,6);box(x-4,283,8,54,lit,4)
            }
            for i in -3...3{
                let x=F(i*17)
                box(x-5,312,10,22,glass,2)
                box(x-4,315,8,17,ivory,1,0.73)
            }
        }
    }

    private func express(_ t:F){
        let a=t*2*F.pi
        // Each fan has a near and far elliptic gimbal. Vents pivot as the tram brakes.
        group(1180+245*cos(a-0.7),315+62*sin(a+0.4),0.87+0.17*sin(a-0.8),-0.107+0.06*sin(a)){
            for x:F in [-193,145]{
                group(x,89,1,0.1*cos(a)){
                    box(-67,-12,134,48,deep,23)
                    box(-55,11,110,22,enamel,11)
                    for (y,rx,ry,col) in [(29,58,14,0x0C101D),(33,48,10,0x22BAC6),(35,30,6,0xD7FFFF)] as [(F,F,F,Int)]{
                        g.setFillColor(color(col))
                        g.fillEllipse(in:.init(x:-rx,y:y-ry,width:2*rx,height:2*ry))
                    }
                    glow(0,38,101,sea,0.68+0.074*sin(a*13))
                    for i in 0...9{
                        let k=F(i)
                        let d=(t*4+k/10).truncatingRemainder(dividingBy:1)
                        let offset=F((i*7)%10-5)*10
                        line([offset,46+d*56,offset+8*d,48+d*61],sea,1.7,(1-d)*0.47)
                    }
                }
            }
            shape([-265,-86,-246,-127,167,-128,233,-99,257,-70,259,53,190,98,-228,83,-272,58],deep)
            shape([-247,-113,-209,-142,167,-141,214,-115,237,-87,-258,-87],ivory)
            for n in 0..<3{
                let x=F(n*112-173)
                shape([x,-143,x+8,-152,x+84,-150,x+89,-143],ink)
                line([x+8,-148,x+78,-148],glass,2)
            }
            box(-262,-108,412,189,0x932930,22)
            box(-262,-99,410,154,0xD73326,16)
            box(-261,-75,387,107,0xFC593A,9)
            box(-263,-66,377,62,deep,8)
            for i in 0..<6{
                let x=F(i*61-253)
                box(x,-61,54,49,0x364668,4)
                box(x,-52,54,36,0x524D62,3)
                shape([x+3,-54,x+34,-54,x+12,-14,x+2,-14],ivory,0.24)
                line([x+1,-61,x+54,-61],lit,3)
                line([x+1,-18,x+54,-18],ink,3)
            }
            line([-262,-75,125,-75],ivory,4)
            line([-262,24,118,24],lit,7)
            line([-262,45,118,45],white,2)
            for x:F in [-209,25]{
                box(x,-65,49,136,deep,5);box(x+4,-60,41,128,0xB0332A,3)
                for k:F in [7,26] {box(x+k,-53,16,68,ink,3);box(x+k+2,-50,11,34,glass,2)}
                line([x+24,-55,x+24,66],ink,2)
                box(x+3,49,43,5,gold)
            }
            for x:F in [-134,-110,-86]{
                line([x+11,0,x,11,x+11,21],white,6)
            }
            box(-53,-4,49,37,deep,6);label("07",-29,15,25,white)
            for i in 0...15{box(-145+F(i*8),54,5,14,0x67242D,2)}
            shape([111,-98,153,-118,219,-108,249,-78,250,53,188,92,106,76],0x781E2C)
            box(103,-92,138,152,0xBF2B2E,20)
            box(117,-90,116,51,enamel,9)
            label("EXPRESS",175,-66,15,white,1.4)
            box(111,-39,130,77,deep,6)
            for x:F in [115,177]{
                box(x,-34,57,62,glass,6)
                shape([x+5,-32,x+44,-32,x+12,25,x+4,25],0xFFD7AA,0.33)
            }
            line([109,37,241,37],lit,6)
            for x:F in [126,220]{
                spot(x,52,10,deep);spot(x,52,6,0xFF9264)
            }
            box(131,69,94,8,ink,4)
            line([-225,77,94,77,160,91,221,70],ink,7)
            line([-252,-96,107,-96,156,-117,215,-108],white,3)
        }
    }

    private func waterfront(_ t:F){
        let a=t*2*F.pi
        fade(614,288,0xC85249,0x162645)
        for i in 0..<570{
            let x=F(i*431%1700)-55+sin(a*2+F(i))*14
            let y=F(i*23%286)+615
            let highlight=abs(x-1137)<68+0.57*(y-615)
            let size=F(i*17%51+7)*(0.95+0.24*sin(a+F(i)))
            box(x,y,size,F(1+i%3),highlight ? lit:(i%4==0 ? shade:ink),1,0.42+0.33*sin(a*3+F(i)))
        }
        // Stone quays separate the station entrances from their reflections.
        for k in 0..<2{
            let x=F(k*720-7),w=F(k==0 ? 724:912),y=F(612-k*14)
            box(x,y,w,22,deep)
            box(x,y,w,4,white)
            for i in 0..<(k==0 ? 26:33){
                let xx=x+F(i)*28
                box(xx,y-11,1.5,12,ink)
                box(xx,y+6,9,9,brass,2)
                for j in 0...3{
                    let xx=xx+7*sin(a*2+F(i+j))
                    box(xx,y+25+F(j*6),9+F(j*2),2.5,white,0,0.4-F(j)*0.08)
                }
            }
            line([x,y-11,x+w,y-11],ink,1.3)
        }
        // Foreground bridge in perspective. A local service crosses for 5 seconds.
        group(-10,770,1,-0.081){
            for i in 0...8{
                let x=F(i*226)
                shape([x-37,35,x+57,35,x+35,96,x+35,350,x-10,350,x-10,96],deep)
                line([x+57,47,x+33,95,x+33,355],copper,7)
            }
            let travel=((t+0.84).truncatingRemainder(dividingBy:1))*4970-1770
            for i in 0..<5{
                group(travel+F(i)*316,-112){
                    box(0,0,312,105,deep,16)
                    box(0,3,312,84,ivory,10)
                    box(0,8,312,17,0xBF3928)
                    box(0,30,312,51,enamel)
                    for j in 0..<11{
                        let x=F(9+j*27)
                        box(x,35,20,36,0xFFC775,3)
                        box(x,35,19,9,lit)
                        if j%3 != i%2{
                            spot(x+8,59,5,shade);box(x+2,65,12,6,shade,3)
                        }
                    }
                    box(0,82,311,12,signal)
                    for x:F in [18,277]{spot(x,102,10,ink)}
                    if i==4{spot(309,84,9,white);glow(318,81,134,light,0.91)}
                }
            }
            box(0,0,1650,48,deep)
            box(0,2,1650,6,brass)
            for i in 0..<41{
                let x=F(i*42)
                line([x,11,x+18,43,x+41,11],glass,4)
                line([x,-48,x,0],ink,3)
            }
            line([0,-47,1650,-47],ink,4)
            line([0,-17,1650,-17],deep,2)
        }
    }

    private func departureSignal(_ t:F){
        let a=t*2*F.pi
        let sway=sin(a)*4
        group(sway){
            line([-20,38,177,72,706,121,1236,99,1700,37],ink,3)
            line([-20,231,176,167,742,53,1027,-35],ink,1.7)
            line([4,21,175,92,748,192,1211,198,1640,159],ink,1.9)
            box(112,103,22,803,deep)
            box(104,95,38,182,enamel,11)
            box(102,764,40,156,deep)
            for y:F in [98,257,371,656,792]{box(96,y,54,11,glass,4);box(96,y,54,4,brass,2)}
            line([105,244,13,164,-34,164],deep,12)
            box(45,107,158,90,deep,18)
            box(47,110,154,5,gold)
            for (i,col) in [0xD73631,0xFFAA20,0x27FEC1].enumerated(){
                let x=F(i*46+78)
                spot(x,153,21,ink);spot(x,153,16,col,i==2 ? 1:0.31)
                if i==2{glow(x,153,61,col,0.44+0.09*cos(a*5))}
            }
            box(56,480,137,147,ink,15);box(61,485,127,137,white,11)
            box(67,491,115,125,deep,8)
            label("07",125,537,61,gold)
            label("LINE",125,588,19,white,4)
            for k in 0...2{box(67,647+F(k*18),114,7,ink,2)}
            box(0,871,1600,30,deep)
            line([-40,772,378,865,600,896],ink,8)
            line([1630,738,1190,859,891,903],ink,9)
        }
        // Fine flecks follow a closed orbit so there is no seam at frame 450.
        for i in 0..<46{
            let x=F(i*827%1670)+44*cos(a+F(i))
            let y=F(i*247%741)+78+32*sin(a+F(i*17))
            spot(x,y,1.1+F(i%5)/3,lit,0.41+0.3*sin(a*3+F(i)))
        }
    }

    func departure(_ t:F,transit:Bool){
        duskSky(t)
        terminus(t,transit ? "ROSCAELIFER":"STARPORT")
        waterfront(t)
        express(t)
        departureSignal(t)
    }
}
