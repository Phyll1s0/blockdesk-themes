// Four original railway posters and carriage views for the public ScenePack demo.
// Coordinates are in a 1600 × 900 top-left canvas. No desktop or network input.
import AppKit

typealias F = CGFloat
struct Station {
    let g:CGContext
    let phase:Int
    let tone:[Int]
    init(_ context:CGContext,phase:Int){
        g=context; self.phase=phase
        // Zenith, horizon, mist, ridge, shadow, water, bright, warm, paper, sun, signal.
        tone=[
            [0x536CAB,0xFFD8AB,0xFFEECE,0xA597AE,0x415277,0x709AB3,0xFFDBAC,0xDA7B64,0xFBD9BA,0xFFF5C0,0xEC6444],
            [0x1764A1,0xB4ECE9,0xFFF5D7,0x66B4BD,0x226383,0x258BA7,0xFFE5A7,0xF69E57,0xFFF1CF,0xFFF0AF,0xF45432],
            [0x443A82,0xFFB058,0xFFC078,0xB65961,0x493963,0x424D87,0xFFB04D,0xF77245,0xFFCC94,0xFFE590,0xF63F34],
            [0x081336,0x246C91,0x6096AF,0x214C7E,0x162D5E,0x10365B,0x61D6EC,0xBB5A4A,0x86BBC8,0xFFF7C7,0xC03239]
        ][phase]
    }
    var dark:Bool {phase>1}
    let ink=0x0D2034,deep=0x09172A,blue=0x153451,glass=0x285275,brass=0xD89644,lit=0xFFE8A5
    var sky:Int{tone[0]};var edge:Int{tone[1]};var cloud:Int{tone[2]};var ridge:Int{tone[3]}
    var shade:Int{tone[4]};var water:Int{tone[5]};var light:Int{tone[6]};var copper:Int{tone[7]}
    var ivory:Int{tone[8]};var sun:Int{tone[9]};var signal:Int{tone[10]}
    func color(_ code:Int,_ a:F=1)->CGColor{
        CGColor(srgbRed:F(code>>16&255)/255,green:F(code>>8&255)/255,blue:F(code&255)/255,alpha:a)
    }
    func group(_ x:F=0,_ y:F=0,_ z:F=1,_ angle:F=0,_ draw:()->Void){
        g.saveGState();g.translateBy(x:x,y:y);g.scaleBy(x:z,y:z);g.rotate(by:angle)
        draw();g.restoreGState()
    }
    func path(_ xy:[F])->CGMutablePath{
        let p=CGMutablePath()
        p.move(to:.init(x:xy[0],y:xy[1]))
        for i in stride(from:2,to:xy.count,by:2){p.addLine(to:.init(x:xy[i],y:xy[i+1]))}
        return p
    }
    func line(_ xy:[F],_ code:Int,_ width:F=2,_ a:F=1){
        g.setStrokeColor(color(code,a));g.setLineWidth(width);g.addPath(path(xy));g.strokePath()
    }
    func shape(_ xy:[F],_ code:Int,_ a:F=1){
        g.setFillColor(color(code,a));g.addPath(path(xy));g.fillPath()
    }
    func box(_ x:F,_ y:F,_ w:F,_ h:F,_ code:Int,_ r:F=0,_ a:F=1){
        let rect=CGRect(x:x,y:y,width:w,height:h)
        g.setFillColor(color(code,a))
        if r>0 {g.addPath(CGPath(roundedRect:rect,cornerWidth:r,cornerHeight:r,transform:nil));g.fillPath()}
        else{g.fill(rect)}
    }
    func spot(_ x:F,_ y:F,_ r:F,_ code:Int,_ a:F=1){
        g.setFillColor(color(code,a));g.fillEllipse(in:.init(x:x-r,y:y-r,width:r*2,height:r*2))
    }
    func ring(_ x:F,_ y:F,_ r:F,_ code:Int,_ width:F,_ a:F=1){
        g.setStrokeColor(color(code,a));g.setLineWidth(width)
        g.strokeEllipse(in:.init(x:x-r,y:y-r,width:r*2,height:r*2))
    }
    func fade(_ y:F,_ h:F,_ first:Int,_ last:Int){
        let colors=[color(first),color(last)] as CFArray
        let ramp=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),colors:colors,locations:nil)!
        g.drawLinearGradient(ramp,start:.init(x:0,y:y),end:.init(x:0,y:y+h),options:[])
    }
    func glow(_ x:F,_ y:F,_ r:F,_ code:Int,_ a:F){
        let ramp=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),
          colors:[color(code,a),color(code,0)] as CFArray,locations:nil)!
        let mid=CGPoint(x:x,y:y)
        g.drawRadialGradient(ramp,startCenter:mid,startRadius:0,endCenter:mid,endRadius:r,options:[])
    }
    func label(_ text:String,_ x:F,_ y:F,_ size:F,_ tint:Int,_ spacing:F=0){
        let font=NSFont.systemFont(ofSize:size,weight:.black)
        let string=NSAttributedString(string:text,attributes:[.font:font,.kern:spacing,.foregroundColor:NSColor(cgColor:color(tint))!])
        let line=CTLineCreateWithAttributedString(string)
        group(x,y){
            g.scaleBy(x:1,y:-1);g.textMatrix = .identity
            g.textPosition=CGPoint(x:-F(CTLineGetTypographicBounds(line,nil,nil,nil))/2,y:-font.capHeight/2)
            CTLineDraw(line,g)
        }
    }
    func ticks(_ x:F,_ y:F,_ width:Int,_ step:F,_ c:Int,_ a:F=1){
        for i in 0..<width{
            let f=x+F(i)*step
            shape([f,y,f+step*0.56,y,f+step*0.2,y+8,f-step*0.36,y+8],c,a)
        }
    }
    func skyLine(){
        fade(0,600,sky,edge)
        let sx:F=[1090,1140,1118,1120][phase],sy:F=[366,205,328,188][phase]
        let size:F=[141,103,157,75][phase]
        glow(sx,sy,size*2.4,sun,phase==2 ? 0.56:0.27)
        spot(sx,sy,size,sun)
        ring(sx,sy,size+14,cloud,1.5,0.76);ring(sx,sy,size+19,cloud,1,0.35)
        if phase==3 {
            for i in 0..<116{
                let x=F((i*709)%1600),y=F((i*i*39+i*13)%367)
                if hypot(x-sx,y-sy)<size{continue}
                spot(x,y,i%5==0 ? 1.9:1,lit,0.8)
                if i%9==0{line([x-7,y,x+7,y],lit,1);line([x,y-7,x,y+7],lit,1)}
            }
        }
        for (x,y,z) in [(75,150,0.9),(500,260,1.34),(855,290,0.39),(1350,187,0.9),(1190,366,0.65),(90,359,1.22)] as [(F,F,F)]{
            group(x,y,z) {
                let c=cloud
                shape([-248,0,-153,-9,-114,-9,-41,-39,-4,-40,34,-68,91,-68,132,-27,166,-27,215,-9,268,-9,316,0],c,0.68)
                shape([-106,-10,-43,-39,10,-39,51,-66,88,-66,7,-14],c,0.53)
                line([-191,7,135,7],c,4,0.64);line([80,15,220,15],c,2,0.72)
            }
        }
        for i in 0...1{
            let base:F=435+F(i)*34
            var xy:[F]=[-30,615]
            for k in 0...28{
                let x=F(k)*63-30
                let y=base-F((k*53+i*17)%68)-70*abs(sin(F(k)*0.57+F(i)))
                xy += [x,y]
            }
            xy += [1770,615];shape(xy,i==0 ? ridge:shade,i==0 ? 0.69:0.43)
        }
        line([-20,254,647,100],cloud,2,0.74)
        line([243,197,648,102],cloud,1.3,0.93)
        group(655,99,1,-0.23){
            shape([-38,-3,-16,-4,-31,-24,-23,-24,4,-4,26,-3,35,0,23,3,4,4,-23,21,-31,21,-16,4,-38,4,-45,8,-48,-8],ivory)
            line([-25,1,28,1],copper,2)
        }
        for i in 0..<7 {
            let x=240+F(i*61%153),y=160+F(i*29%60)
            line([x-6,y-3,x,y,x+6,y-4],shade,1.5)
        }
    }

    func skyline(){
        for band in 0...1{
            for i in 0...39{
                let x=F(i*44+(band==0 ? 0:21))-35
                let h=F((i*137+31*band)%122+57)+(i%9==3 ? 90:0)
                let w=F((i*23)%37+24),y=F(610+11*band)-h
                let base=band==0 ? ridge:shade
                box(x,y,w,h,base)
                box(x,y,w*0.23,h,band==0 ? edge:water,0,0.5)
                if i%3==0{
                    box(x+w*0.21,y-10,w*0.55,10,base)
                    line([x+w/2,y-9,x+w/2,y-42],base)
                    spot(x+w/2,y-42,2,dark ? signal:ivory)
                }
                for j in 1...Int(h/12){
                    if i%4==1{box(x+4,y+F(j*11),w-9,3,light,0,0.31)}
                    else{for k in 0..<Int((w-6)/9) where (j*5+k*3+i)%5 != 2{
                        box(x+4+F(k)*9,y+F(j*11),4,5,(i+j+k)%4==1 ? lit:edge,0,dark ? 0.67:0.44)
                    }}
                }
            }
        }
        fade(597,303,water,shade)
        for i in 0..<440{
            let x=F(i*683%1610),y=F(601+(i*i%153+i*17)%276),w=F(i*223%54+5)
            let reflection=abs(x-1120)<(y-500)*0.51
            box(x,y,w,i%3==1 ? 3:1,reflection ? sun:(i%4==1 ? edge:sky),0,reflection ? 0.61:0.58)
        }
        for (x,y,z) in [(1379,690,0.54),(1164,654,0.29),(771,641,0.3)] as [(F,F,F)]{
            group(x,y,z){
                line([-4,-172,-4,0],deep,3)
                shape([0,-166,0,-17,60,-19],ivory)
                shape([-12,-128,-76,-17,-12,-18],lit)
                shape([-88,0,90,0,63,25,-70,25],ink)
                box(-80,4,162,5,signal)
            }
        }
    }
    func clock(){
        group(878,253){
            for w:F in [135,105,76,49,20] {
                let y=(w-76)*1.9-27
                box(-w,y,w*2,375-y,shade)
                box(-w+4,y,w*0.45,375-y,copper)
                box(-w+4,y,7,375-y,ivory)
                box(w-10,y,6,375-y,water)
                box(-w-6,y,2*w+12,7,ink)
                box(-w-5,y,2*w+10,3,ivory)
                for idx in 0..<3{
                    let x=F(idx)*8
                    box(w-29+x,y+16,4,350-y,deep,0,0.68)
                    box(-w+16+x,y+16,4,350-y,lit,0,0.62)
                }
            }
            for x:F in [-10,0,10]{
                let h:F = x==0 ? 84:36
                line([x,-136,x,-136-h],ink,4)
                spot(x,-137-h,3.5,signal)
            }
            box(-82,-72,164,159,ink,10)
            box(-72,-65,144,141,copper,10)
            ring(0,5,62,deep,16)
            spot(0,5,58,sun)
            ring(0,5,53,ivory,2)
            for i in 0..<60{
                group(0,5,1,F(i)*F.pi/30){
                    line([0,-52,0,i%5==0 ? -43:-49],ink,i%5==0 ? 4:1.3)
                }
            }
            let mark=F([390,618,1064,1285][phase])
            for (a,l,w) in [(mark*F.pi/360,30,6),(mark*F.pi/30,42,3.5)] as [(F,F,F)]{
                group(0,5,1,a){line([0,7,0,-l],ink,w)}
            }
            spot(0,5,5,signal)
            for n in 0..<7{
                let x=F(n*16)-51
                box(x,106,9,134,ink,3)
                for k in 0..<8{box(x+2,112+F(k*15),5,11,ivory,0,k%3==1 ? 0.8:0.3)}
            }
            box(-155,250,310,127,ink,6)
            box(-156,251,311,5,copper)
            box(-146,269,292,102,light,2)
            for i in 0...16{box(F(-144+i*17),275,9,98,glass)}
            box(-174,242,348,35,deep,3)
            label("S T A R P O R T",0,260,18,lit,1.6)
            box(-161,248,53,5,signal)
            box(113,248,43,5,light)
        }
    }
    func viaduct(){
        for i in 0...5{
            let x=1024+F(i*128),y=485-F(i*17)
            shape([x,y,x+28,y-5,x+37,609,x-13,609],shade)
            shape([x+21,y,x+28,y-5,x+37,609,x+27,609],ink)
            box(x-16,584,60,26,shade)
            box(x-12,593,53,5,light)
            shape([x-36,y+2,x+64,y-14,x+36,y+24,x-13,y+32],ink)
            line([x+11,y+16,x+10,581],ivory,3,0.52)
        }
        group(982,476,1,-0.135){
            box(0,0,690,27,deep);box(0,3,690,4,light)
            line([0,-13,689,-13],shade,2)
            for j in 0..<32{box(F(j*22),-13,2.5,17,ink)}
            for k in 0..<3{
                group(F(k*149+127),-46){
                    box(0,0,146,42,ink,7)
                    box(0,0,146,36,ivory,5)
                    box(0,4,146,8,signal,2)
                    box(1,29,144,4,signal)
                    for i in 0...9{
                        box(F(9+i*13),11,10,12,dark ? lit:blue,2)
                    }
                    for x:F in [12,122]{spot(x,42,5,deep)}
                }
            }
        }
    }
    func coast(){
        skyLine();skyline();clock();viaduct()
    }

    func train(){
        // The sides, glazing and door rails share a vanishing point off the left edge.
        func height(_ y:F,_ x:F)->F{550+(y-550)*(x+590)/1030}
        func panel(_ x:F,_ right:F,_ top:F,_ bottom:F,_ col:Int){
            shape([x,height(top,x),right,height(top,right),right,height(bottom,right),x,height(bottom,x)],col)
        }
        panel(-30,462,289,713,ink)
        panel(-30,464,308,677,signal)
        panel(-30,470,307,333,ivory)
        panel(-30,470,347,496,shade)
        panel(-30,470,499,536,ivory)
        panel(-30,470,541,548,brass)
        panel(-30,470,625,635,ink)
        panel(-30,470,637,641,light)
        panel(-30,470,666,708,blue)
        var right:F=451
        for i in 0..<8{
            let left=right-(right+590)*(i%3==0 ? 0.075:0.105)
            panel(left+6,right-6,358,479,deep)
            panel(left+10,right-10,363,471,dark ? light:glass)
            panel(left+15,right-16,363,383,shade)
            line([left+9,height(401,left),right-6,height(401,right)],ink,4)
            if i%3==0 {
                panel(left,left+3,340,663,ink)
                panel(right-3,right,340,663,ink)
                panel(left+9,right-21,597,604,shade)
                for x in [left+8,right-13]{
                    panel(x,x+3,552,581,lit)
                }
            }
            right=left
        }
        group(462,277) {
            let red=signal
            line([34,3,1,-23,52,-64,126,-64],ink,5)
            line([56,3,29,-25,76,-64],ink,3)
            line([-20,-65,135,-65],ink,5)
            for i in 0...1{box(F(49+i*93),-18,40,27,ink,8)}
            box(-19,0,266,416,deep,85)
            box(-15,6,262,382,ivory,73)
            box(-12,14,251,367,red,64)
            box(-11,244,250,101,red,15)
            box(-17,353,267,44,ink,17)
            box(-19,354,269,8,brass,4)
            box(-24,350,277,6,ivory,3)
            box(16,372,196,56,deep,12)
            for y:F in [376,385,394,403,412]{box(23,y,182,3,glass)}
            box(65,379,108,43,ink,8)
            box(76,388,84,34,deep,6)
            box(85,392,65,17,glass,3)
            for x:F in [10,185]{
                box(x,386,37,38,deep,9);box(x+3,390,31,7,shade,2)
            }
            box(-14,83,259,140,ivory,12)
            box(-11,65,254,134,ivory,22)
            box(-4,73,240,119,ink,18)
            for x:F in [5,122]{
                box(x,83,105,99,glass,12)
                group(){
                    g.addPath(CGPath(roundedRect:.init(x:x,y:83,width:105,height:99),cornerWidth:11,cornerHeight:11,transform:nil))
                    g.clip()
                    fade(83,101,shade,water)
                    shape([x-6,162,x+66,66,x+110,66,x+38,162],ivory,0.27)
                    for offset:F in [0,12,82]{
                        line([x-20+offset,173,x+47+offset,80],cloud,5,0.15)
                    }
                    shape([x-4,168,x+62,152,x+112,160,x+112,190,x-4,190],ink)
                }
                line([x+41,189,x+79,142],deep,4);line([x+88,162,x+72,103],deep,3)
            }
            box(59,24,115,40,deep,8);label("O R B I T",116,44,13,lit,0.8)
            for k in 0...2{
                let y=F(k*9+35)
                box(12,y,36,3,ivory,1.5);box(183,y,35,3,ivory,1.5)
            }
            for x:F in [24,208]{
                spot(x,261,27,ink);spot(x,261,22,brass);spot(x,261,17,lit)
                spot(x,261,11,sun)
                glow(x,261,dark ? 125:40,sun,dark ? 0.54:0.22)
                box(x-17,301,34,13,ink,5);box(x-10,305,20,6,signal,3)
            }
            for y:F in [238,243,248] {box(52,y,128,2,lit)}
            spot(116,253,47,ivory);spot(116,253,42,deep);ring(116,253,36,light,2)
            label("07",116,252,37,lit,-2)
            for i in 0...7{box(71+F(i)*12,316,7,19,ink,3)}
            for x:F in [-30,241]{box(x,133,17,41,ink,7)}
            line([1,34,5,26,19,15,47,10,187,10,201,13],lit,2)
        }
    }
    func platform(){
        // Sloping edge, ballast, two rails, ribs and tactile strip.
        shape([0,624,877,624,1600,809,1600,900,0,900],ink)
        for i in 0...23{
            let x=F(i)*42
            line([x-83,652,x+130,902],glass,15)
        }
        for x:F in [48,177,270,405]{
            line([x+469,624,x-171,900],deep,17)
            line([x+469,624,x-171,900],shade,8)
            line([x+469,624,x-171,900],ivory,2)
        }
        shape([896,610,1069,610,1600,778,1600,900,40,900],blue)
        shape([896,610,1060,610,1600,780,1600,900,151,900],dark ? glass:ridge)
        for i in 0...13{
            let x=F(201+i*136)
            line([974,610,x,908],ink,1.8,0.5)
        }
        for y:F in [627,636,647,662,685,720,770,839]{
            let x=900-(y-610)*2.57, right=1062+(y-610)*3.18
            line([x,y,right,y],ink,1.7,0.61);line([x,y+2,right,y+2],ivory,1,0.27)
        }
        shape([916,610,920,610,388,900,244,900],brass)
        for i in 0...58{
            let q=F(i)/58,progress=q*q,x=920-progress*639,y=610+progress*290
            line([x,y,x+progress*104,y],lit,1+progress*5)
        }
        line([151,900,896,610],ivory,5)
        line([994,609,1252,900],ivory,1.5,0.52)
        for i in 0...9{
            let z=0.13+F(i*i)*0.014,x=1053+z*457,y=605+z*149
            box(x,y-z*117,8*z,124*z,ink,2)
            spot(x+4*z,y-z*117,z*6,ivory)
        }
        line([1047,606,1610,647],deep,7)
        line([1047,612,1610,718],deep,3)
        line([1047,609,1610,672],ink,2)
    }
    func lamps(){
        for z:F in [0.14,0.23,0.37,0.62,1.09] {
            group(1065+z*389,608+z*161,z){
                shape([-20,0,-11,-78,-5,-410,5,-410,11,-78,20,0],ink)
                box(-24,-15,48,16,deep,3)
                box(-11,-300,22,16,ink,2)
                shape([-78,-429,0,-460,78,-429,78,-387,-78,-387],deep)
                box(-65,-421,130,23,lit,6)
                spot(0,-460,8,ink)
                spot(0,-461,4,light)
                box(-3,-383,2,295,light,0,0.64)
                glow(0,-416,dark ? 144:54,sun,dark ? 0.4:0.2)
            }
        }
    }

    func signs(){
        // The seven clickable landmarks are described by channel/zones.json.
        group(332,150){
            for x:F in [21,240] {box(x,-175,5,186,deep)}
            box(-7,-6,285,126,deep,12)
            box(-2,-2,273,114,ivory,9)
            box(2,2,265,106,ink,6)
            spot(40,42,29,light);label("07",40,42,25,deep,-1)
            label("星 港 总 站",163,41,30,lit,1)
            box(12,76,239,2,ivory);label("S T A R P O R T",133,93,11,light,2)
            for i in 0...3{spot(F(i%2)*253+8,F(i/2)*94+7,2,brass)}
        }
        group(160,607){
            box(-13,-488,26,718,deep)
            box(-13,-488,6,641,shade)
            box(-103,-162,212,320,deep,15)
            box(-96,-156,198,296,signal,10)
            box(-89,-146,176,278,copper,8)
            box(-104,102,214,47,ink,9)
            box(-79,-116,149,85,ink,6)
            box(-72,-110,136,70,water,2)
            ticks(-65,-102,8,14,light)
            label("TICKETS",-1,-68,19,lit,1)
            box(-87,-13,175,91,ivory,5)
            box(-69,0,80,12,deep,3)
            box(-60,6,61,11,lit,1)
            for i in 0..<6{box(-67+F(i%3)*28,29+F(i/3)*19,18,12,i==5 ? signal:ink,3)}
            spot(51,26,22,deep);ring(51,26,16,light,2)
            line([43,19,51,32,58,19],ivory,3)
            label("07     PASSES      •      EXPRESS",0,91,7,deep,0.5)
            for i in 0..<14{box(-79+F(i)*12,115,6,12,shade)}
            spot(0,-219,60,deep);spot(0,-219,54,ivory);spot(0,-219,46,signal)
            box(-63,-234,126,30,ink,3);label("S T A R P O R T",0,-219,10,lit)
        }
        group(1266,675){
            box(-28,21,56,31,ink,4);box(-14,-78,28,103,deep,3)
            box(-60,-137,120,138,ink,19)
            box(-55,-131,110,121,signal,14)
            box(-56,-100,112,25,deep,4)
            box(-39,-91,78,5,ivory)
            box(-23,-61,46,30,ivory,2)
            line([-22,-60,0,-43,22,-60],signal,3)
            box(-36,-122,72,5,copper,2)
        }
        group(1046,777,1.33){
            shape([-101,11,-39,10,106,42,-10,53,-122,59],deep,0.4)
            box(-15,-79,56,27,deep,6);box(-9,-73,44,18,shade,3)
            box(-67,-58,163,101,deep,12)
            box(-63,-52,155,86,brass,9);box(-59,-48,147,77,copper,7)
            for x:F in [-36,50]{box(x,-51,9,86,ink);box(x-2,-10,13,12,lit,2)}
            box(-64,-25,160,4,ink)
            for x:F in [-52,71]{spot(x,41,7,ink)}
            group(7,4,1,-0.16){box(-18,-14,42,28,lit,3);label("07",2,0,18,ink)}
        }
    }
    func desktop(){
        coast()
        platform()
        line([-9,178,669,216,1218,94,1660,-8],ink,2)
        line([-10,83,682,214,1306,129,1635,34],ink,2)
        train()
        shape([0,0,211,0,673,87,681,106,0,179],deep)
        shape([0,11,603,93,0,152],blue)
        for i in 0...10{
            let x=F(i*54)
            line([x,21+x*0.127,x+20,154-x*0.093],ink,10)
        }
        line([-10,154,680,96],shade,8)
        line([-10,171,677,108],copper,4)
        line([55,138,231,123],lit,8)
        line([338,115,480,104],lit,6)
        lamps()
        signs()
    }
    func interior(){
        box(0,0,1600,900,deep)
        group(-125,86,0.91){coast()}
        box(0,0,1600,69,blue)
        for y:F in [19,47,61]{box(0,y,1600,3,copper)}
        group(){
            let surround=CGRect(x:81,y:112,width:1104,height:518)
            let border=CGMutablePath()
            border.addRect(.init(x:0,y:67,width:1600,height:858))
            border.addRoundedRect(in:surround,cornerWidth:81,cornerHeight:81)
            g.addPath(border);g.setFillColor(color(blue));g.fillPath(using:.evenOdd)
            for (d,w,c) in [(6,19,deep),(19,8,ivory),(29,9,copper)] as [(F,F,Int)]{
                g.addPath(CGPath(roundedRect:surround.insetBy(dx:-d,dy:-d),cornerWidth:81+d,cornerHeight:81+d,transform:nil))
                g.setStrokeColor(color(c));g.setLineWidth(w);g.strokePath()
            }
            g.addPath(CGPath(roundedRect:surround,cornerWidth:81,cornerHeight:81,transform:nil))
            g.clip()
            for x:F in [20,339,864,1012]{
                shape([x,104,x+81,104,x-190,634,x-269,634],ivory,0.13)
                line([x+108,104,x-161,634],ivory,9,0.12)
            }
        }
        box(0,659,1600,241,deep)
        box(0,653,1600,18,copper,5)
        box(0,657,1600,5,ivory,2)
        for x:F in [286,1075]{
            box(x,99,31,543,deep,12)
            box(x+7,99,4,538,light,2)
            box(x+18,99,5,543,shade)
        }
        for x:F in [1231,1309,1387,1465,1543] {
            box(x,89,64,519,ink,24);box(x+6,91,51,516,shade,20)
            box(x+12,96,4,499,light,2,0.45)
        }
        for x:F in [1033,1167,1301,1435,1569]{
            box(x,527,196,395,deep,48)
            box(x+5,534,180,368,signal,34)
            box(x+12,538,176,385,copper,37)
            box(x+18,552,109,310,signal,26)
            box(x+24,561,6,183,lit,3,0.35)
        }
        for x:F in [274,988] {
            box(x,0,23,124,deep,7);box(x+7,4,9,109,brass)
            line([x+12,106,x-24,175,x+47,175,x+12,106],ink,20)
            line([x+12,106,x-24,175,x+47,175,x+12,106],ivory,11)
        }
        shape([68,665,847,665,1287,905,0,905,0,730],brass)
        shape([67,674,849,674,1260,902,-2,902,0,732],ivory)
        for i in 0...8 {line([45,695+F(i*23),896+F(i*40),695+F(i*23)],brass,2,0.57)}
        group(286,718,1.06,0.071) {
            box(-81,-23,284,96,ink,4,0.64);box(-76,-28,284,96,lit,4)
            box(-75,-24,48,87,signal,2);label("07",-52,14,25,ivory)
            label("BOUND FOR STARPORT",81,1,13,ink,0.6)
            for i in 0..<48 {box(-12+F(i*4),21,F(i%3+1),24,deep)}
        }
        group(842,674) {
            box(-57,-151,114,111,ink,15)
            shape([-61,-154,61,-154,44,-4,-43,-4],signal)
            box(-68,-170,136,26,ink,9);box(-57,-181,115,18,deep,5)
            box(-62,-148,122,6,ivory,2)
            spot(0,-78,38,lit);spot(0,-78,32,deep);label("07",0,-78,32,lit,-2)
            box(-43,-13,87,10,ink,2)
        }
        group(592,619,1.37,-0.032){
            box(-101,-83,200,149,deep,17)
            box(-78,-108,151,62,deep,11);box(-71,-101,137,32,shade,5)
            box(-65,-96,124,15,ivory,6)
            box(-97,-78,192,127,copper,11);box(-91,-73,179,113,ink,9)
            box(-84,-66,165,32,lit,4)
            for i in 0...29{
                box(-78+F(i)*5,-60,1.4,i%5==0 ? 14:7,ink)
            }
            box(10,-65,3,30,signal,1)
            for j in 0..<8{box(-78,F(j*7-22),91,3,shade,1.5)}
            spot(49,3,30,deep);spot(49,3,25,ivory);ring(49,3,21,ink,2)
            line([49,2,57,-10],signal,4)
            label("FM   07",-44,-41,7,deep,0.1)
        }
    }
    func paper(){
        let col=dark ? 0x101114:0xF5F0E2, accent=dark ? 0xF4F710:0x243946
        box(0,0,1600,900,col)
        for n in 0...18{
            let y=908-F(n*8)
            line([0,y-5,275,y-5,433,y-132,730,y-132,892,y,1600,y],accent,1.5,0.056)
        }
        for n in 1...7{ring(1470,780,114+F(n*10),accent,2,0.096)}
        label("07",1466,780,107,accent,-4)
        ticks(1338,861,27,10,accent,0.4)
    }
}

func render(_ directory:URL,_ phase:Int,_ name:String,_ mode:String) throws{
    let w=2560,h=1440
    let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,
        bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
        bytesPerRow:0,bitsPerPixel:0)!
    let context=NSGraphicsContext(bitmapImageRep:bitmap)!
    let cg=context.cgContext
    cg.translateBy(x:0,y:F(h));cg.scaleBy(x:F(w)/1600,y:-F(h)/900)
    let station=Station(cg,phase:phase)
    cg.setLineJoin(.round);cg.setLineCap(.round)
    switch mode{
    case "menu":station.interior()
    case "paper":station.paper()
    default:station.desktop()
    }
    let data=bitmap.representation(using:.png,properties:[:])!
    // Exclude the optional orientation tag. The manifest requires unrotated PNGs.
    var result=Data(data.prefix(8)),at=8
    while at+12<=data.count{
        let size=data[at..<at+4].reduce(0){$0*256+Int($1)}
        let tag=String(decoding:data[at+4..<at+8],as:UTF8.self)
        let end=at+12+size
        if tag != "eXIf"{result.append(data[at..<end])}
        at=end
    }
    try result.write(to:directory.appendingPathComponent(name+".png"),options:.withoutOverwriting)
}
#if CHANNEL_MOTION
try Departure.run()
#else
guard CommandLine.arguments.count==2 else{exit(2)}
let output=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
for (i,name) in ["dawn","day","dusk","night"].enumerated(){
    try autoreleasepool{
        try render(output,i,name,"scene")
        try render(output,i,"menu-"+name,"menu")
    }
}
try render(output,1,"finder","paper")
try render(output,3,"finder-dark","paper")
#endif
