import AppKit

extension WorldCanvas {
    /// All positions are computed in the same space as the native hit regions.
    /// In the desktop layer the bottom reserve belongs to the user's actual Dock.
    func transitControls(_ set:(WorldHit,NSRect,String)->Void) {
        let k=hudScale,a=visibleBoard
        let l=a.minX+36*k,r=a.maxX-36*k,t=a.minY+29*k
        let floorInset=desktopLayer ? desktopBottomInset/max(0.01,scale):0
        let bottom=a.maxY-29*k-floorInset
        func place(_ hit:WorldHit,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ label:String){
            set(hit,.init(x:x,y:y,width:w*k,height:h*k),label)
        }
        place(.menu,l,t,72,58,"主菜单  Esc")
        place(.themes,l+74*k,t,247,57,"切换主题，当前是"+theme.name)
        let tools:[(WorldHit,String)]=[(.scenery,"隐藏界面  H"),(.search,"查找应用  ⌘F"),
                                        (.book,"应用仓库  B"),(.wheel,"快捷轮盘  Tab")] +
            (desktopLayer ? []:[(.close,"回到桌面  ⌘W")])
        for (i,action) in tools.enumerated(){
            place(action.0,r-CGFloat(tools.count-i)*63*k,t,59,75,action.1)
        }
        place(.atlas,r-226*k,t+95*k,169,191,"场景地图  M")
        for i in 0..<4 where !partyInPanel {
            guard let app=inventory.app(at:i) else{continue}
            if rack {
                place(.quick(i),r-CGFloat(4-i)*85*k,bottom-95*k,78,95,"打开"+app.title+"  \(i+1)")
            }else{
                let center=max(a.midY+54*k,t+427*k)
                place(.quick(i),r-210*k,center+(-128+CGFloat(i)*65)*k,210,60,"打开"+app.title+"  \(i+1)")
            }
        }
        place(.previousWorld,l,bottom-44*k,44,44,"上一个主题")
        place(.nextWorld,l+54*k,bottom-44*k,44,44,"下一个主题")
        if canApply && !applied && theme.file != nil && theme.supported{
            place(.apply,a.midX-96*k,bottom-49*k,192,49,switchTitle)
        }else if canUndo{place(.undo,a.midX-96*k,bottom-49*k,192,49,"撤销换装")}
    }

    static func sector(_ p:NSPoint,center:NSPoint=WorldCanvas.ringCenter,inner:CGFloat=78,outer:CGFloat=205)->Int?{
        let x=p.x-center.x,y=p.y-center.y
        guard (inner...outer).contains(hypot(x,y)) else{return nil}
        // Clockwise from twelve. The angle and the painted wedges use the same origin.
        return (Int((atan2(x,-y)/(.pi/4)).rounded())+8)%8
    }
}

extension WorldPaint {
    private func caseKey(_ title:String,center:NSPoint,active:Bool=false) {
        let w:CGFloat=title.count>1 ? 39:25
        let cap=NSRect(x:center.x-w/2,y:center.y-12,width:w,height:24)
        box(cap,active ? marker:.black,carbon,width:1.5,round:12)
        label(title,cap,13,active ? carbon:chalk,.heavy)
    }

    private func transitBadge(_ view:WorldCanvas,menu:NSRect,slot:NSRect){
        let hot=view.highlighted == .menu
        let selected=view.highlighted == .themes
        let track=slot.insetBy(dx:0,dy:1)
        box(track,carbon.withAlphaComponent(0.94),selected ? marker:.black,width:3,round:29)
        let lines=NSRect(x:slot.minX+16,y:slot.minY,width:slot.width-136,height:slot.height)
        label(phase.title,.init(x:lines.minX,y:lines.minY+2,width:lines.width,height:31),21,chalk,.black,.left)
        stencil((view.phaseOverride==nil ? "AUTO":"FIXED")+"  /  "+view.channel,
                .init(x:lines.minX,y:lines.midY+1,width:lines.width,height:23),12,dust,.left)
        let x=slot.maxX-86,y=slot.midY
        disk(x,y,22,.black,lakeColor(0x48494C),2)
        arc(x,y,19,200,335,phase.dark ? lakeColor(0xA77DFF):pilot,3.5)
        arc(x,y,19,21,161,phase.dark ? pilot:lakeColor(0xFFBB40),3.5)
        symbol(phase.icon,.init(x:x-13,y:y-13,width:26,height:26),15,phase.dark ? pilot:lakeColor(0xFFB737),.heavy)
        let badge=NSRect(x:slot.maxX-53,y:slot.midY-24,width:48,height:48)
        disk(badge.midX,badge.midY,24,rubber,selected ? marker:rubber,2)
        if let art=theme.recipe?.image("launcher","icon",phase){
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(ovalIn:badge).addClip()
            image(art,badge,cover:true)
            NSGraphicsContext.restoreGraphicsState()
        }else{stencil(view.channel,badge,19,marker)}
        let face=menu.insetBy(dx:4,dy:2)
        let plate=NSBezierPath(roundedRect:face,xRadius:13,yRadius:13)
        var shear=AffineTransform()
        shear.m21=0.26
        shear.tX = -0.26*face.midY
        plate.transform(using:shear)
        (hot ? marker:rubber).setFill();plate.fill()
        lakeStroke(plate,.black,4)
        symbol("line.3.horizontal",face,25,hot ? carbon:chalk,.black)
    }

    func drawTransit(_ view:WorldCanvas){
        // While Tab is open the edge controls are visual context only. Never
        // register a second set of app buttons underneath the wheel.
        let behind=view.surface == .wheel
        var backdrop=[WorldHit:NSRect]()
        if behind {view.transitControls{key,rect,_ in backdrop[key]=rect}}
        func frameFor(_ key:WorldHit)->NSRect {
            guard behind else{return view.hudPosition(key)}
            return (backdrop[key] ?? .zero).applying(.init(scaleX:1/view.hudScale,y:1/view.hudScale))
        }
        NSGraphicsContext.saveGraphicsState()
        let t=NSAffineTransform()
        t.scale(by:view.hudScale)
        t.concat()
        if !behind{shadow(0.56,blur:4){transitBadge(view,menu:frameFor(.menu),slot:frameFor(.themes))}}
        let actions:[(WorldHit,String,String)]=[(.scenery,"eye.fill","H"),(.search,"magnifyingglass","⌘F"),
                                                (.book,"shippingbox.fill","B"),(.wheel,"circle.grid.3x3.fill","Tab"),(.close,"xmark","⌘W")]
        for (hit,icon,key) in actions{
            let r=frameFor(hit)
            guard r.width>0 else{continue}
            let hot=view.highlighted==hit
            shadow(0.96,blur:5){
                let b=NSRect(x:r.minX,y:r.minY,width:r.width,height:46)
                symbol(icon,b,hit == .close ? 21:29,hot ? marker:chalk,.heavy)
            }
            caseKey(key,center:.init(x:r.midX,y:r.maxY-13),active:hot)
        }
        let map=frameFor(.atlas)
        let hot=view.highlighted == .atlas
        let cx=map.midX,cy=map.minY+84
        let dial=NSRect(x:cx-76,y:cy-76,width:152,height:152)
        disk(cx,cy,81,carbon.withAlphaComponent(0.88),.black,3)
        disk(cx,cy,77,.clear,hot ? marker:dust.withAlphaComponent(0.56),1.7)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(ovalIn:dial).addClip()
        if let art=theme.recipe?.image("launcher","map",phase){
            image(art,dial,0.52,stretch:true)
        }else{
            image(theme.picture(phase),dial,0.32,cover:true)
        }
        disk(cx,cy,76,carbon.withAlphaComponent(0.23))
        let frame=view.journey.imageFrame
        for (i,point) in view.journey.landmarks.enumerated(){
            let x=cx+(point.target.midX-frame.midX)/max(1,frame.width)*dial.width
            let y=cy+(point.target.midY-frame.midY)/max(1,frame.height)*dial.height
            let color=i==view.pickedSite ? marker:chalk
            disk(x,y,9,carbon,color,1.2)
            symbol(point.icon,.init(x:x-7,y:y-7,width:14,height:14),9,color,.bold)
        }
        NSGraphicsContext.restoreGraphicsState()
        disk(cx,cy,12,marker,carbon,2)
        symbol("location.north.fill",.init(x:cx-11,y:cy-11,width:22,height:22),14,carbon,.bold)
        caseKey("M",center:.init(x:cx,y:map.maxY-12),active:hot)
        if behind {
            NSGraphicsContext.restoreGraphicsState()
            return
        }
        if !view.partyInPanel{drawParty(view)}
        for (h,s) in [(WorldHit.previousWorld,"chevron.backward"),(.nextWorld,"chevron.forward")]{
            let r=frameFor(h)
            disk(r.midX,r.midY,20,view.highlighted==h ? marker:carbon,chalk.withAlphaComponent(0.7),1.3)
            symbol(s,r,15,view.highlighted==h ? carbon:chalk,.heavy)
        }
        let next=frameFor(.nextWorld)
        shadow{label("切换频道",.init(x:next.maxX+10,y:next.minY,width:145,height:next.height),16,chalk,.heavy,.left)}
        for hit in [WorldHit.apply,.undo]{
            let r=frameFor(hit)
            if r.isEmpty{continue}
            box(r,view.highlighted==hit ? marker:chalk,carbon,width:2,round:r.height/2)
            label(hit == .apply ? view.switchTitle:"撤销切换",r,16,carbon,.heavy)
        }
        NSGraphicsContext.restoreGraphicsState()
        if !view.desktopLayer,let index=view.pickedSite,view.journey.landmarks.indices.contains(index) {
            let point=view.journey.landmarks[index]
            let w=(point.label as NSString).size(withAttributes:[.font:font(12,.bold)]).width
            let r=view.hintRect(for:index,textWidth:w)
            box(r,carbon,marker,round:8)
            label("F",.init(x:r.minX+5,y:r.minY,width:18,height:r.height),12,marker,.heavy)
            label(point.label,.init(x:r.minX+24,y:r.minY,width:r.width-29,height:r.height),12,chalk,.bold)
        }
    }

    /// The desktop and the narrow rail use the same icon, rim and status dot.
    func rackBadge(_ app:LakeApp,at center:NSPoint,radius:CGFloat,hot:Bool,icons:NSCache<NSString,NSImage>) {
        let x=center.x,y=center.y,k=radius/35
        disk(x,y,radius,carbon.withAlphaComponent(0.86),.black,2*k)
        disk(x,y,30*k,hot ? marker:rubber,hot ? marker:chalk.withAlphaComponent(0.81),2.2*k)
        item(app,in:.init(x:x-24*k,y:y-24*k,width:48*k,height:48*k),icons:icons)
        if app.isRunning{disk(x+22*k,y+22*k,5*k,pilot,carbon,2*k)}
    }

    func drawRackApp(_ app:LakeApp,index:Int,r:NSRect,hot:Bool,view:WorldCanvas) {
        // The four actions sit above the local Dock. A rack used by a different
        // scene style still receives the host's wide, vertical companion slots.
        if view.transit && view.surface == .scene {
            let center=NSPoint(x:r.midX,y:r.minY+36)
            let x=center.x
            shadow(0.75,blur:4){
                rackBadge(app,at:center,radius:35,hot:hot,icons:view.icons)
                caseKey("\(index+1)",center:.init(x:x,y:r.maxY-12),active:hot)
            }
            if hot {
                let width=min(CGFloat(194),max(75,(app.title as NSString).size(withAttributes:[.font:font(14,.heavy)]).width+28))
                let right=view.visibleBoard.maxX/view.hudScale-9
                let chip=NSRect(x:min(x-width/2,right-width),y:r.minY-36,width:width,height:29)
                box(chip,carbon,round:14)
                label(app.title,chip.insetBy(dx:9,dy:0),14,chalk,.heavy)
            }
            return
        }
        let track=NSRect(x:r.minX,y:r.midY-19,width:r.width-11,height:38)
        let fg=hot ? carbon:chalk
        let bg=hot ? marker:carbon.withAlphaComponent(0.90)
        box(track,bg,carbon.withAlphaComponent(0.78),width:2,round:10)
        let x=track.maxX-19
        let seat=NSRect(x:x-25,y:r.midY-25,width:50,height:50)
        box(seat,hot ? marker:rubber,carbon,width:3,round:12)
        item(app,in:seat.insetBy(dx:3,dy:3),view:view)
        label(app.title,.init(x:track.minX+10,y:track.minY,width:track.width-59,height:track.height),13.5,fg,.heavy,.left)
        if app.isRunning {disk(x-18,r.midY+17,4,pilot,carbon,1)}
        caseKey("\(index+1)",center:.init(x:r.maxX-8,y:r.midY+19),active:hot)
    }
}

extension WorldPaint {
    func segmentWedge(_ center:NSPoint,index:Int,inner:CGFloat,outer:CGFloat)->NSBezierPath {
        let mid=CGFloat(index)*45-90
        let wedge=NSBezierPath()
        wedge.appendArc(withCenter:center,radius:outer,startAngle:mid-21.8,endAngle:mid+21.8)
        wedge.appendArc(withCenter:center,radius:inner,startAngle:mid+21.8,endAngle:mid-21.8,clockwise:true)
        wedge.close()
        return wedge
    }

    func drawSegments(_ view:WorldCanvas){
        let c=WorldCanvas.ringCenter,index=view.wheelIndex ?? 0
        let inv=view.inventory
        if view.transit{drawTransit(view)}
        carbon.withAlphaComponent(view.transit ? 0.28:0.47).setFill()
        view.paintBoard.fill()
        stationReturn(view,.back)
        let a=view.position(.back)
        label(view.editingWheel ? "编辑轮盘":"快捷轮盘",.init(x:a.maxX+13,y:a.minY,width:230,height:a.height),19,chalk,.heavy,.left)
        disk(c.x,c.y,82,carbon.withAlphaComponent(0.91),carbon,2)
        for i in 0..<8{
            let r=view.position(.quick(i)),selected=i==index
            let mid=CGFloat(i)*45-90
            let wedge=segmentWedge(c,index:i,inner:88,outer:204)
            (selected ? marker:carbon.withAlphaComponent(0.79)).setFill()
            wedge.fill()
            if selected{arc(c.x,c.y,83,mid-18,mid+18,marker,4)}
            let ink=selected ? carbon:chalk
            let imageRect=NSRect(x:r.midX-31,y:r.midY-37,width:62,height:62)
            if let app=inv.app(at:i){
                item(app,in:imageRect,view:view)
            }else{symbol("plus",imageRect,35,ink.withAlphaComponent(0.76),.bold)}
            stencil("\(i+1)",.init(x:r.midX-12,y:r.midY+22,width:24,height:16),13,ink)
        }
        let active=view.highlighted == .wheelCenter
        disk(c.x,c.y,74,active ? rubber:carbon,lakeColor(0x48494A),7)
        for i in 0..<8{
            let a=CGFloat(i)*(.pi/4)
            disk(c.x+sin(a)*66,c.y-cos(a)*66,3.5,i==index ? marker:rubber)
        }
        stencil("CH. "+view.channel,.init(x:c.x-48,y:c.y-41,width:96,height:25),14,marker)
        let selectedApp=inv.app(at:index)
        label(selectedApp?.title ?? "空位",.init(x:c.x-54,y:c.y-10,width:108,height:35),16,chalk,.heavy)
        let editing=view.editingWheel
        let verb=selectedApp==nil ? "添加":editing ? "替换":selectedApp?.isRunning==true ? "切换":"打开"
        label(verb+"  ↵",.init(x:c.x-45,y:c.y+21,width:90,height:24),12,active ? marker:dust,.bold)
        let hint=editing ? "选择要更换的快捷位":"右键更换     ·     1–8 打开     ·     Tab 返回"
        shadow(0.95,blur:5){label(hint,.init(x:c.x-210,y:c.y+224,width:420,height:34),15,chalk,.heavy)}
        stationButton(view,.editWheel,editing ? "checkmark":"pencil",editing ? "完成编辑":"编辑轮盘")
    }

    func drawTransitMap(_ view:WorldCanvas){
        let a=view.paintBoard,f=view.journey.imageFrame,v=view.visibleBoard
        let side=view.mapPanel,x=side.minX
        lakeColor(0xE2E0DC).setFill();a.fill()
        wash(a,color:lakeColor(0xB3B2B5),from:.init(x:0,y:a.maxY),to:.init(x:0,y:a.minY),alpha:[0.44,0],stops:[0,1])
        let gray=lakeColor(0x484950)
        for i in stride(from:a.minX,to:x,by:52){line(i,a.minY,i,a.maxY,gray.withAlphaComponent(0.11))}
        for y in stride(from:a.minY,to:a.maxY,by:52){line(a.minX,y,x,y,gray.withAlphaComponent(0.11))}
        let map=theme.recipe?.image("launcher","map",phase)
        image(map ?? theme.picture(phase),f,stretch:true)
        let active=view.pickedSite
        let routes=NSRect(x:x+13,y:v.minY+81,width:side.width-48,height:v.height-143)
        lakeShadow(13,-2,carbon.withAlphaComponent(0.36)){
            box(routes,lakeColor(0x1A1A1C,0.97),.black,width:2,round:15)
        }
        let head=NSRect(x:routes.minX+2,y:routes.minY+2,width:routes.width-4,height:48)
        box(head,lakeColor(0x474749),round:12)
        label("区域信息",head.insetBy(dx:15,dy:0),16,chalk,.heavy,.left)
        stencil("CH. "+view.channel,head.insetBy(dx:18,dy:0),13,dust,.right)
        let book=view.position(.book),hover=view.highlighted == .book
        box(book,hover ? marker:carbon,.black,width:2,round:12)
        symbol("shippingbox.fill",.init(x:book.minX+9,y:book.minY,width:38,height:book.height),21,hover ? carbon:marker,.bold)
        label(view.storage ? "应用仓库":"应用图鉴",book.insetBy(dx:52,dy:0),16,hover ? carbon:chalk,.heavy,.left)
        stencil(String(view.inventory.apps.count),book.insetBy(dx:39,dy:0),18,hover ? carbon:chalk,.right)
        symbol("chevron.right",.init(x:book.maxX-30,y:book.minY,width:20,height:book.height),15,hover ? carbon:chalk,.black)
        let title=NSRect(x:book.minX+7,y:book.maxY+1,width:book.width-14,height:37)
        label("场景导航",title,13,dust,.heavy,.left)
        stencil(String(format:"%02d",view.journey.landmarks.count),title,14,dust,.right)
        for (i,point) in view.journey.landmarks.enumerated(){
            let r=view.position(.landmark(i)),hot=active==i
            let ink:NSColor
            switch point.item{
            case .mail,.applications,.light:ink=marker
            case .sceneMenu,.camera:ink=pilot
            case .desktop,.terminal:ink=exitInk
            default:ink=chalk
            }
            if !r.isEmpty {
                if hot {disk(r.midX,r.midY,29,.clear,carbon,3);disk(r.midX,r.midY,27,.clear,marker,2.7)}
                lakeShadow(4,-1,carbon.withAlphaComponent(0.4)){
                    let pin=r.insetBy(dx:2,dy:3)
                    box(pin,hot ? marker:ink,carbon,width:3.5,round:point.app == nil ? 9:16)
                    symbol(point.icon,pin,18,carbon,.black)
                }
            }
            let tile=view.position(.route(i))
            box(tile,hot ? lakeColor(0x424245):lakeColor(0x2A2A2C),hot ? marker:carbon,width:hot ? 2:1,round:9)
            let name=point.item == .applications && view.storage ? "应用仓库":point.label
            symbol(point.icon,.init(x:tile.minX+9,y:tile.minY,width:35,height:tile.height),18,ink,.bold)
            label(name,tile.insetBy(dx:51,dy:0),15,chalk,.heavy,.left)
            stencil(String(format:"%02d",i+1),.init(x:tile.maxX-45,y:tile.minY,width:32,height:tile.height),14,hot ? marker:dust)
        }
        stationReturn(view,.scene)
        let location=view.position(.themes)
        let name=NSRect(x:location.minX,y:location.minY,width:location.width,height:36)
        shadow(0.95,blur:3){
            label(theme.name,name,20,view.highlighted == .themes ? marker:chalk,.black,.left)
        }
        stencil("CH. "+view.channel+"   /   MAP",.init(x:name.minX,y:name.maxY,width:203,height:17),12,carbon,.left)
        stationTimes(view)
        let help=NSRect(x:v.minX+39,y:v.maxY-66,width:318,height:36)
        box(help,carbon.withAlphaComponent(0.85),round:18)
        label("方向键选择      ↵ 使用      M 返回",help,14,chalk,.heavy)
    }
}
