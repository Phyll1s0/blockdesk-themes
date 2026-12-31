import AppKit

// Shared artwork for the illustrated inventory, the in-scene party and
// the narrow nonactivating strip used while another app has focus.
extension WorldPaint {
    private func emblem(_ r:NSRect,_ size:CGFloat,_ body:()->Void){
        NSGraphicsContext.saveGraphicsState()
        defer{NSGraphicsContext.restoreGraphicsState()}
        let t=NSAffineTransform()
        t.translateX(by:r.midX,yBy:r.midY)
        t.scale(by:size/32)
        t.concat()
        body()
    }
    private func silhouette(_ points:[(CGFloat,CGFloat)])->NSBezierPath{
        let p=NSBezierPath()
        for (x,y) in points{
            if p.isEmpty{p.move(to:.init(x:x,y:y))}else{p.line(to:.init(x:x,y:y))}
        }
        p.close()
        return p
    }
    func satchel(in r:NSRect,size:CGFloat,ink:NSColor){
        emblem(r,size){
            let handle=path(.init(x:-6,y:-14,width:12,height:9),4)
            lakeStroke(handle,ink,2.3)
            let flap=silhouette([(-13,-5),(-10,-10),(10,-10),(13,-5),(4,0),(0,-3),(-4,0)])
            ink.setFill();flap.fill()
            let body=path(.init(x:-12,y:-2,width:24,height:15),3.5)
            body.append(silhouette([(-10,-2),(0,5.9),(10,-2)]))
            for x in [CGFloat(-8.8),6.9]{
                body.append(path(.init(x:x,y:1.1,width:1.9,height:8),0.9))
            }
            body.windingRule = .evenOdd
            body.fill()
            jewel(0,1.5,2.5,ink)
            for x in [CGFloat(-15.6),13]{
                box(.init(x:x,y:2,width:2.6,height:8),ink,round:1.1)
            }
        }
    }
    func inventorySymbol(_ group:WorldGroup,in r:NSRect,ink:NSColor){
        if group == .all{satchel(in:r,size:25,ink:ink);return}
        emblem(r,25){
            ink.setFill()
            switch group{
            case .favorite:
                let flag=silhouette([(-10,-13),(10,-13),(10,14),(0,8),(-10,14)])
                flag.append(silhouette([(0,-10),(2,-4),(8,-2),(2,0),(0,6),(-2,0),(-8,-2),(-2,-4)]))
                flag.windingRule = .evenOdd;flag.fill()
            case .live:
                silhouette([(-6,-13),(14,0),(-6,13),(-1,0)]).fill()
                silhouette([(-15,-9),(-6,-4),(-5,0),(-6,4),(-15,9),(-12,0)]).fill()
            case .create:
                let plume=silhouette([(-10,9),(-9,-2),(-6,-8),(-5,-4),(-4,-10),(4,-13),(14,-14),
                                      (10,-5),(4,-3),(9,-3),(4,3),(-2,4),(2,5),(-6,9),(-8,9),(6,-7)])
                plume.fill()
                line(-13,14,0,0,ink,2)
            case .chat:
                let letter=path(.init(x:-14,y:-10,width:28,height:20),2.5)
                letter.append(silhouette([(-13,-8),(0,0),(13,-8),(0,5)]))
                letter.windingRule = .evenOdd;letter.fill()
                jewel(0,2,3,ink)
            case .tools:
                let cog=NSBezierPath()
                for i in 0..<32{
                    let a=CGFloat(i)*(.pi/16)+(.pi/32)
                    let d:CGFloat=i%4<2 ? 14:10.5
                    let point=NSPoint(x:d*cos(a),y:d*sin(a))
                    if i==0{cog.move(to:point)}else{cog.line(to:point)}
                }
                cog.close()
                cog.append(NSBezierPath(ovalIn:NSRect(x:-6,y:-6,width:12,height:12)))
                cog.windingRule = .evenOdd;cog.fill()
            case .all:break
            }
        }
    }

    // The line reflects a real process state. It never invents a level or
    // progress value. The arrow indicates the frontmost app.
    func companionPortrait(_ app:LakeApp,center:NSPoint,radius:CGFloat,hot:Bool,icons:NSCache<NSString,NSImage>){
        let x=center.x,y=center.y
        if skin.appearance.bars?.appIcons=="system"{
            let d=radius*(hot ? 2.12:1.96)
            if hot || app.active{disk(x,y,radius,ivory.withAlphaComponent(0.22),ivory.withAlphaComponent(0.79),1.25)}
            shadow(0.78,blur:4){
                item(app,in:NSRect(x:x-d/2,y:y-d/2,width:d,height:d),icons:icons)
            }
            return
        }
        let rim=hot || app.active ? brass:ivory.withAlphaComponent(0.88)
        let rect=NSRect(x:x-radius,y:y-radius,width:radius*2,height:radius*2)
        shadow(0.66,blur:3){
            disk(x,y,radius,skyInk.withAlphaComponent(0.78),rim,hot ? 1.8:1.1)
        }
        let p=NSBezierPath(ovalIn:rect.insetBy(dx:0.8,dy:0.8))
        let tint=app.active ? menuGold:menuBlue
        NSGradient(starting:tint.withAlphaComponent(0.25),ending:tint.withAlphaComponent(0.74))?.draw(in:p,angle:75)
        let d=radius*(hot ? 1.68:1.55)
        item(app,in:NSRect(x:x-d/2,y:y-d/2,width:d,height:d),icons:icons)
    }
    func drawCompanion(_ app:LakeApp,slot:Int,in r:NSRect,hot:Bool,icons:NSCache<NSString,NSImage>){
        let x=r.maxX-54,y=r.midY
        let bar=NSRect(x:x-103,y:y+10,width:68,height:3.1)
        let mint=lakeColor(0x92E77A)
        let ribbon=NSRect(x:r.minX+14,y:y-23,width:r.width-5,height:46)
        wash(ribbon,color:skyInk,from:.init(x:ribbon.minX,y:y),to:.init(x:ribbon.maxX,y:y),
             alpha:[0,hot ? 0.55:0.24,hot ? 0.63:0.4,0],stops:[0,0.5,0.70,1])
        shadow(0.88,blur:3){
            label(app.title,.init(x:bar.maxX-122,y:y-18,width:122,height:26),
                  16,hot ? brass:ivory,.semibold,.right)
            box(bar.insetBy(dx:-1,dy:-1),skyInk.withAlphaComponent(0.79),round:2.4)
            box(bar,app.isRunning ? mint:ivory.withAlphaComponent(0.34),round:1.5)
            let key=NSRect(x:r.maxX-21,y:y-10,width:21,height:20)
            box(key,hot ? menuGold:ivory,round:4)
            label(String(slot+1),key,13,skyInk,.bold)
        }
        companionPortrait(app,center:.init(x:x,y:y),radius:25,hot:hot,icons:icons)
        if app.active{
            ivory.setFill();silhouette([(bar.minX-12,y+7),(bar.minX-6,y+11),(bar.minX-12,y+15)]).fill()
        }
    }
}
