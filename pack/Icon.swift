import AppKit

// Draw the same harbor at each icon size, with less detail in the Dock and menu bar.
// Artwork coordinates are in a 1024-point square, measured from the upper left.
private let space = CGColorSpace(name: CGColorSpace.sRGB)!
private typealias Stop = (CGFloat, Int, CGFloat)
private func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace:space, components:[
        CGFloat((hex >> 16) & 255)/255, CGFloat((hex >> 8) & 255)/255,
        CGFloat(hex & 255)/255, alpha
    ])!
}

private struct HarborIcon {
    let g: CGContext
    let size: Int
    var small: Bool { size <= 32 }

    func path(_ x: CGFloat, _ y: CGFloat, _ build: (CGMutablePath) -> Void) -> CGPath {
        let p = CGMutablePath()
        p.move(to:CGPoint(x:x,y:y))
        build(p)
        return p
    }

    func polygon(_ points: [(CGFloat,CGFloat)]) -> CGPath {
        path(points[0].0,points[0].1) { p in
            for (x,y) in points.dropFirst() { p.addLine(to:CGPoint(x:x,y:y)) }
            p.closeSubpath()
        }
    }

    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat = 0) -> CGPath {
        CGPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerWidth:r,cornerHeight:r,transform:nil)
    }

    func disk(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(ellipseIn:CGRect(x:x-r,y:y-r,width:r*2,height:r*2),transform:nil)
    }

    func fill(_ p: CGPath, _ hex: Int, _ alpha: CGFloat = 1) {
        g.addPath(p)
        g.setFillColor(color(hex,alpha))
        g.fillPath()
    }

    func stroke(_ p: CGPath, _ width: CGFloat, _ hex: Int, _ alpha: CGFloat = 1) {
        g.addPath(p)
        g.setStrokeColor(color(hex,alpha))
        g.setLineWidth(width)
        g.strokePath()
    }

    func gradient(_ stops: [Stop]) -> CGGradient {
        CGGradient(colorsSpace:space, colors:stops.map{color($0.1,$0.2)} as CFArray,
                   locations:stops.map{$0.0})!
    }

    func wash(_ p: CGPath, _ x: CGFloat, _ y: CGFloat, _ u: CGFloat, _ v: CGFloat, _ stops: [Stop]) {
        g.saveGState()
        g.addPath(p)
        g.clip()
        g.drawLinearGradient(gradient(stops),start:CGPoint(x:x,y:y),end:CGPoint(x:u,y:v),
                             options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        g.restoreGState()
    }

    func glow(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ hex: Int, _ alpha: CGFloat) {
        g.saveGState()
        g.translateBy(x:x,y:y)
        g.scaleBy(x:rx,y:ry)
        let light = gradient([(0,hex,alpha),(0.38,hex,0.46*alpha),(0.7,hex,0.11*alpha),(1,hex,0)])
        g.drawRadialGradient(light,startCenter:.zero,startRadius:0,endCenter:.zero,endRadius:1,options:[])
        g.restoreGState()
    }

    // The corners ease continuously into the sides instead of ending in quarter circles.
    var tile: CGPath {
        path(370,100) { p in
            p.addLine(to:CGPoint(x:654,y:100))
            p.curve(855,100,924,169,924,370)
            p.addLine(to:CGPoint(x:924,y:654))
            p.curve(924,855,855,924,654,924)
            p.addLine(to:CGPoint(x:370,y:924))
            p.curve(169,924,100,855,100,654)
            p.addLine(to:CGPoint(x:100,y:370))
            p.curve(100,169,169,100,370,100)
            p.closeSubpath()
        }
    }

    func sky() {
        wash(tile,510,100,480,635,[(0,0x080e38,1),(0.32,0x162a65,1),(0.66,0x087da0,1),
                                  (0.88,0x55d2c8,1),(1,0xc9fae1,1)])
        glow(843,296,318,348,0x4641aa,0.9)
        glow(210,427,460,249,0x1689bc,0.65)
        // Overlapping ribbons of light. The lower folds are sharp, the top diffuses into the sky.
        g.saveGState()
        g.setBlendMode(.screen)
        for i in 0...224 {
            let d = CGFloat(224-i)/224
            let h = d*223
            let ribbon = path(38-h*0.3,545-h) { p in
                p.curve(230-h*0.40,338-h,455-h*0.24,507-h,565-h*0.42,245-h)
                p.curve(608-h*0.42,139-h,648-h*0.25,89-h,872,34-h)
            }
            let intensity = pow(1-d,2.3)
            stroke(ribbon,4.3,0x13ffc2,intensity*0.25)
            let high = path(318-h*0.44,626-h) { p in
                p.curve(599-h*0.39,227-h,763-h*0.17,379-h,966,162-h)
            }
            stroke(high,4.3,0x356ad4,intensity*0.16)
            if d<0.12 {
                stroke(ribbon,4.3,0x36ff9a,0.12*(1-d/0.12))
                stroke(high,4.3,0x4ae6e0,0.09*(1-d/0.12))
            }
        }
        glow(472,347,202,145,0x01df9a,0.42)
        glow(594,150,102,153,0x13e6a3,0.48)
        g.restoreGState()

        if !small {
            for (x,y,r) in [(212,234,2),(259,187,3),(350,165,3),(407,201,5),(482,159,2),
                            (445,272,3),(378,347,2),(182,327,4),(143,369,2),(695,180,3),
                            (799,190,4),(881,289,3),(806,370,3),(734,338,3),(411,469,2)] {
                fill(disk(CGFloat(x),CGFloat(y),CGFloat(r)),0xeafeff,0.85)
            }
            for (x,y,r) in [(421,244,13),(747,222,19),(205,361,10)] {
                let x=CGFloat(x), y=CGFloat(y), r=CGFloat(r)
                glow(x,y,r*2,r*2,0xbceaff,0.55)
                fill(path(x,y-r){ p in
                    p.curve(x,y,x,y,x+r*0.82,y)
                    p.curve(x,y,x,y,x,y+r)
                    p.curve(x,y,x,y,x-r*0.82,y)
                    p.curve(x,y,x,y,x,y-r)
                },0xfffbe7)
            }
        }
        let moon = path(338,206) { p in
            p.curve(265,182,195,254,224,329)
            p.curve(254,405,365,405,399,318)
            p.curve(319,352,263,263,338,206)
        }
        glow(295,299,177,170,0x96fcea,0.35)
        wash(moon,280,195,304,383,[(0,0xffffff,1),(0.68,0xfffdd7,1),(1,0xffdf91,1)])
    }

    func coast() {
        let far = polygon([(47,528),(175,494),(237,527),(342,452),(395,497),(421,492),
                           (493,543),(558,523),(733,571),(813,474),(890,534),(943,475),(976,655),(51,653)])
        wash(far,304,462,298,622,[(0,0x2b5a96,1),(0.57,0x3d87aa,1),(1,0x96d4d0,1)])
        fill(polygon([(342,452),(314,507),(338,493),(350,514),(357,494),(395,497)]),0xbaffeb,0.74)
        fill(polygon([(342,452),(237,527),(284,528),(313,500)]),0x83d9d9,0.68)
        fill(polygon([(342,452),(357,494),(401,558),(384,501)]),0x314d8e,0.46)
        fill(polygon([(813,474),(810,516),(840,516),(867,555),(890,534)]),0x81dedc,0.54)
        let near = polygon([(40,438),(154,453),(193,492),(214,486),(308,559),(334,554),
                            (453,600),(518,620),(535,653),(20,654)])
        wash(near,162,467,292,668,[(0,0x113064,1),(0.7,0x17608a,1),(1,0x389aaa,1)])
        fill(polygon([(43,514),(170,559),(229,605),(297,616),(358,643),(36,649)]),0x0e345e)
        // Water under the islands.
        wash(box(60,632,920,338),506,631,502,931,[(0,0xa6f3d6,1),(0.16,0x38cbca,1),
            (0.45,0x137cb0,1),(0.73,0x204385,1),(1,0x0d1949,1)])
        glow(498,654,283,74,0xffefab,0.58)
        glow(294,750,125,236,0x57f8ea,0.43)
        for (x,y,w) in [(361,639,197),(363,652,116),(311,661,130),(295,677,88),(326,685,106),
                        (268,706,99),(291,733,78),(274,740,48),(221,765,130),(243,807,106),(211,863,63)] {
            let x=CGFloat(x), y=CGFloat(y), w=CGFloat(w)
            let h=small ? 9 : (y-632)/48+2.8
            fill(polygon([(x-w*0.5,y),(x-w*0.22,y-h*0.45),(x+w*0.5,y),(x+w*0.15,y+h)]),
                 y<690 ? 0xfff5ba : 0x9ff5ec,0.78)
        }
        if !small {
            for (x,y,w) in [(165,693,175),(424,691,46),(391,721,106),(276,712,33),(188,756,138),
                            (355,780,202),(266,856,165),(246,880,225),(575,645,93),(491,664,92)] {
                let x=CGFloat(x), y=CGFloat(y), w=CGFloat(w)
                fill(polygon([(x-w*0.5,y),(x+w*0.5,y-2),(x+21,y+4)]),0x154474,0.58)
            }
        }
        fill(polygon([(74,579),(170,623),(210,630),(235,648),(293,655),(203,659),(78,658)]),0x0a254c)
        fill(polygon([(57,710),(143,729),(176,748),(159,759),(199,787),(224,810),(170,818),(57,806)]),0x103568)
        fill(polygon([(65,739),(131,767),(153,798),(194,817),(241,830),(173,831),(72,805)]),0x081c48)
    }

    func beam() {
        let rays: [Stop] = [(0,0xffd788,0),(0.58,0xffd47f,0.42),(0.93,0xffdd84,0.88),(1,0xffefbc,0.99)]
        wash(polygon([(648,389),(650,439),(87,579),(77,413)]),91,493,648,419,rays)
        wash(polygon([(649,390),(650,437),(949,471),(959,365)]),992,392,657,414,rays)
        glow(653,415,235,139,0xffc15b,0.65)
    }

    func lighthouse() {
        let tower = path(583,459) { p in
            p.curve(582,526,567,630,538,720)
            p.addLine(to:CGPoint(x:761,y:720))
            p.curve(732,640,717,525,717,459)
            p.closeSubpath()
        }
        wash(tower,555,548,746,563,[(0,0xffe6a3,1),(0.16,0xfff8de,1),(0.44,0xfff3c8,1),
            (0.59,0xe4e9dc,1),(0.60,0x81accb,1),(0.86,0x4b72aa,1),(1,0x253977,1)])
        g.saveGState()
        g.addPath(tower);g.clip()
        wash(box(525,455,257,124),648,487,650,558,[(0,0x0e1a40,0.78),(1,0x253661,0)])
        wash(box(526,570,250,150),620,620,664,711,[(0,0xf6bb76,0),(1,0xecaa63,0.6)])
        let belt=path(538,544) { p in
            p.curve(622,530,682,537,755,550)
            p.addLine(to:CGPoint(x:757,y:607))
            p.curve(677,590,606,589,537,598)
            p.closeSubpath()
        }
        wash(belt,562,550,740,572,[(0,0xffbc5a,1),(0.23,0xff7546,1),(0.55,0xe84d32,1),
            (0.57,0xa53946,1),(1,0x462757,1)])
        g.restoreGState()
        fill(box(602,626,43,86,21),0x162c54)
        fill(box(609,634,29,72,14),0xffc857)
        if !small {
            fill(box(615,640,12,60,7),0xfff9c9)
            glow(621,670,59,64,0xffb44c,0.4)
            fill(box(690,615,14,32,7),0x22416e)
        }
        // Balcony and lantern room.
        fill(polygon([(531,461),(769,461),(722,505),(578,505)]),0x121c40)
        fill(polygon([(543,479),(632,480),(602,504),(578,505)]),0x365677)
        wash(box(530,453,240,26,10),545,457,746,473,[(0,0x305578,1),(0.5,0x18305c,1),(1,0x0a1239,1)])
        fill(box(565,353,170,107,9),0x201937)
        wash(box(578,360,144,93,4),646,363,646,453,[(0,0xff9830,1),(0.28,0xffec6a,1),
            (0.58,0xfffac0,1),(0.86,0xffb940,1),(1,0xff7926,1)])
        if !small {
            for x in [603,697] {fill(box(CGFloat(x)-4,356,8,100),0x7b3328)}
            stroke(path(532,419){ p in p.curve(592,429,703,429,768,419) },7,0x231f3b)
            for x in [532,557,743,768] {fill(box(CGFloat(x)-3,417,6,44,2),0x172140)}
        }
        glow(650,404,121,75,0xffbe36,0.8)
        glow(650,403,72,65,0xffef83,0.92)
        fill(disk(650,404,small ? 42:29),0xfffee4)
        glow(650,404,58,48,0xfffee4,0.76)
        // Sloped copper roof. One sunlit face follows the light on the tower.
        fill(box(644,248,12,56,6),0x142349)
        fill(disk(650,248,11),0xffc954)
        let roof = path(535,354) { p in
            p.curve(586,335,609,300,635,282)
            p.curve(643,275,656,275,665,282)
            p.curve(691,302,710,334,765,354)
            p.closeSubpath()
        }
        wash(roof,595,318,706,318,[(0,0x307993,1),(0.39,0x13315d,1),(1,0x090d30,1)])
        wash(polygon([(565,352),(646,279),(616,349)]),628,283,596,348,[(0,0x7ffbd8,0.78),(1,0x60c9bb,0.18)])
        wash(box(529,347,242,22,10),550,347,757,368,[(0,0x2f5268,1),(0.38,0x121937,1),(1,0x080d2b,1)])
        if !small {fill(box(571,367,159,4,2),0xffb04f)}
    }

    func shore() {
        for (x,y,h) in [(831,697,175),(781,698,100),(879,667,140),(923,679,222)] {
            let x=CGFloat(x), y=CGFloat(y), h=CGFloat(h)
            let tree=polygon([(x,y-h),(x-h*0.15,y-h*0.56),(x-h*0.08,y-h*0.6),
                (x-h*0.22,y-h*0.30),(x-h*0.1,y-h*0.34),(x-h*0.29,y),
                (x+h*0.29,y),(x+h*0.1,y-h*0.34),(x+h*0.22,y-h*0.3),(x+h*0.08,y-h*0.6),
                (x+h*0.15,y-h*0.56)])
            fill(tree,0x10325a)
        }
        let island = polygon([(336,854),(372,807),(449,784),(480,724),(561,691),(626,681),(688,694),
                              (738,683),(765,694),(833,647),(871,664),(929,621),(969,973),(194,967),(241,899),(299,893)])
        wash(island,611,684,652,919,[(0,0x10445a,1),(0.34,0x0c3053,1),(1,0x060d2d,1)])
        fill(polygon([(376,807),(448,784),(480,724),(561,691),(626,681),(552,714),(499,742),(478,795),(404,808)]),0x29968f)
        fill(polygon([(531,704),(566,687),(626,681),(690,693),(625,695),(585,705)]),0xfbbf52)
        fill(polygon([(478,795),(503,739),(575,708),(531,762),(529,778)]),0x17637c)
        fill(polygon([(833,647),(766,694),(739,684),(679,696),(706,708),(789,709)]),0x17707a)
        fill(polygon([(955,690),(871,707),(824,767),(720,756),(631,792),(591,846),(708,830),
                      (845,832),(779,866),(628,877),(537,952),(959,955)]),0x080e2c,0.84)
        // A warm footpath echoes the reflection on the water.
        let trail=path(620,690){ p in
            p.curve(581,723,757,721,651,758)
            p.curve(579,783,515,808,600,834)
            p.curve(730,874,604,900,566,947)
            p.addLine(to:CGPoint(x:358,y:947))
            p.curve(410,876,651,883,548,843)
            p.curve(437,798,558,776,620,753)
            p.curve(706,723,559,725,620,690)
        }
        wash(trail,626,690,522,929,[(0,0xffdd80,1),(0.21,0xf28b41,1),
             (0.5,0xa44447,1),(0.81,0x352a57,1),(1,0x13163a,1)])
        glow(619,692,114,52,0xffac4d,0.47)
    }

    func draw() {
        g.setLineCap(.round)
        g.setLineJoin(.round)
        g.saveGState()
        g.setShadow(offset:CGSize(width:0,height:-12),blur:21,color:color(0x021331,0.32))
        fill(tile,0x071637)
        g.restoreGState()
        g.addPath(tile)
        g.clip()
        sky()
        coast()
        beam()
        lighthouse()
        shore()
        stroke(tile,13,0x080d35,0.38)
        g.addPath(tile)
        g.setLineWidth(7)
        g.replacePathWithStrokedPath()
        g.clip()
        g.drawLinearGradient(gradient([(0,0xdfefff,0.58),(0.6,0x86d7ff,0.24),(1,0x836baa,0.14)]),
                             start:CGPoint(x:370,y:98),end:CGPoint(x:642,y:905),
                             options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
    }
}

private extension CGMutablePath {
    func curve(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ x: CGFloat, _ y: CGFloat) {
        addCurve(to:CGPoint(x:x,y:y),control1:CGPoint(x:x1,y:y1),control2:CGPoint(x:x2,y:y2))
    }
}

private func canvas(_ width: Int) -> CGContext {
    CGContext(data:nil,width:width,height:width,bitsPerComponent:8,bytesPerRow:4*width,space:space,
              bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
}

let root=URL(fileURLWithPath:CommandLine.arguments[1])
var images = [Int:Data]()
for points in [16,32,128,256,512] {
    for scale in 1...2 {
        let width=points*scale
        if images[width] == nil {
            let work=max(512,width*2)
            let g=canvas(work)
            g.translateBy(x:0,y:CGFloat(work))
            g.scaleBy(x:CGFloat(work)/1024,y:-CGFloat(work)/1024)
            HarborIcon(g:g,size:width).draw()
            let out=canvas(width)
            out.interpolationQuality = .high
            out.draw(g.makeImage()!,in:CGRect(x:0,y:0,width:width,height:width))
            images[width]=NSBitmapImageRep(cgImage:out.makeImage()!).representation(using:.png,properties:[:])!
        }
        let file="icon_\(points)x\(points)"+(scale==2 ? "@2x":"")+".png"
        try images[width]!.write(to:root.appendingPathComponent(file))
    }
}
