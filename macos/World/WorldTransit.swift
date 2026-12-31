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
        place(.menu,l,t,72,57,"主菜单  Esc")
        place(.themes,l+78*k,t,298,55,"切换主题，当前是"+theme.name)
        let tools:[(WorldHit,String)]=[(.scenery,"隐藏界面  H"),(.search,"查找应用  ⌘F"),
                                        (.book,"应用仓库  B"),(.wheel,"快捷轮盘  Tab")] +
            (desktopLayer ? []:[(.close,"回到桌面  ⌘W")])
        for (i,action) in tools.enumerated(){
            place(action.0,r-CGFloat(tools.count-i)*68*k,t,60,72,action.1)
        }
        place(.atlas,r-165*k,t+85*k,161,161,"场景地图  M")
        let center=max(a.midY+49*k,t+395*k)
        for i in 0..<4 where !partyInPanel {
            guard let app=inventory.app(at:i) else{continue}
            let w:CGFloat=rack ? 169:210
            place(.quick(i),r-w*k,center+(-128+CGFloat(i)*65)*k,w,60,"打开"+app.title+"  \(i+1)")
        }
        place(.previousWorld,l,bottom-44*k,44,44,"上一个主题")
        place(.nextWorld,l+54*k,bottom-44*k,44,44,"下一个主题")
        if canApply && !applied && theme.file != nil && theme.supported{
            place(.apply,a.midX-96*k,bottom-49*k,192,49,switchTitle)
        }else if canUndo{place(.undo,a.midX-96*k,bottom-49*k,192,49,"撤销换装")}
    }

    static func sector(_ p:NSPoint)->Int?{
        let x=p.x-ringCenter.x,y=p.y-ringCenter.y
        guard (78...205).contains(hypot(x,y)) else{return nil}
        // Clockwise from twelve. The angle and the painted wedges use the same origin.
        return (Int((atan2(x,-y)/(.pi/4)).rounded())+8)%8
    }
}

extension WorldPaint {
    func caseKey(_ title:String,center:NSPoint,active:Bool=false) {
        let w:CGFloat=title.count>1 ? 34:21
        let cap=NSRect(x:center.x-w/2,y:center.y-9,width:w,height:18)
        box(cap,active ? marker:carbon,chalk.withAlphaComponent(0.54),width:1,round:7)
        label(title,cap,11,active ? carbon:chalk,.heavy)
    }

    func drawTransit(_ view:WorldCanvas){
        NSGraphicsContext.saveGraphicsState()
        let t=NSAffineTransform()
        t.scale(by:view.hudScale)
        t.concat()
        let menu=view.hudPosition(.menu),active=view.highlighted == .menu
        shadow(0.42,blur:3){
            box(menu,carbon,active ? marker:lakeColor(0x3D3F41),width:2.5,round:18)
            let tag=menu.insetBy(dx:9,dy:9)
            slash(tag,active ? marker:chalk,tilt:9)
            stencil("ME",tag.insetBy(dx:6,dy:0),20,carbon)
            slash(.init(x:menu.maxX-16,y:menu.minY-3,width:17,height:11),exitInk,tilt:3)
            stationDial(view,view.hudPosition(.themes),mode:(view.phaseOverride==nil ? "自动  /  ":"")+phase.title+"   ▾")
        }
        let actions:[(WorldHit,String,String)]=[(.scenery,"eye.fill","H"),(.search,"magnifyingglass","⌘F"),
                                                (.book,"shippingbox.fill","B"),(.wheel,"circle.grid.3x3.fill","Tab"),(.close,"xmark","⌘W")]
        for (hit,icon,key) in actions{
            let r=view.hudPosition(hit)
            guard r.width>0 else{continue}
            let hot=view.highlighted==hit
            shadow(0.96,blur:5){
                let b=NSRect(x:r.minX,y:r.minY,width:r.width,height:46)
                symbol(icon,b,hit == .close ? 21:29,hot ? marker:chalk,.heavy)
            }
            caseKey(key,center:.init(x:r.midX,y:r.maxY-13),active:hot)
        }
        let map=view.hudPosition(.atlas)
        let hot=view.highlighted == .atlas
        let cx=map.midX,cy=map.midY
        disk(cx,cy,78,carbon,hot ? marker:chalk.withAlphaComponent(0.67),2)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(ovalIn:map.insetBy(dx:6,dy:6)).addClip()
        if let art=theme.recipe?.image("launcher","map",phase){
            image(art,map.insetBy(dx:5,dy:5),0.65,stretch:true)
        }else{
            image(theme.picture(phase),map,0.32,cover:true)
        }
        disk(cx,cy,73,carbon.withAlphaComponent(0.18))
        for (i,point) in view.journey.landmarks.enumerated(){
            let frame=view.journey.imageFrame
            let x=cx+(point.target.midX-frame.midX)/max(1,frame.width)*137
            let y=cy+(point.target.midY-frame.midY)/max(1,frame.height)*133
            let color=i==view.pickedSite ? marker:chalk
            disk(x,y,9,carbon,color,1.2)
            symbol(point.icon,.init(x:x-7,y:y-7,width:14,height:14),9,color,.bold)
        }
        NSGraphicsContext.restoreGraphicsState()
        disk(cx,cy,12,carbon,marker,2)
        symbol("location.north.fill",.init(x:cx-11,y:cy-11,width:22,height:22),14,marker,.bold)
        caseKey("M",center:.init(x:cx,y:map.maxY-4),active:hot)
        if !view.partyInPanel{drawParty(view)}
        for (h,s) in [(WorldHit.previousWorld,"chevron.backward"),(.nextWorld,"chevron.forward")]{
            let r=view.hudPosition(h)
            disk(r.midX,r.midY,20,view.highlighted==h ? marker:carbon,chalk.withAlphaComponent(0.7),1.3)
            symbol(s,r,15,view.highlighted==h ? carbon:chalk,.heavy)
        }
        let next=view.hudPosition(.nextWorld)
        shadow{label("切换频道",.init(x:next.maxX+10,y:next.minY,width:145,height:next.height),16,chalk,.heavy,.left)}
        for hit in [WorldHit.apply,.undo]{
            let r=view.hudPosition(hit)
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

    func drawRackApp(_ app:LakeApp,index:Int,r:NSRect,hot:Bool,view:WorldCanvas) {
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
    func drawSegments(_ view:WorldCanvas){
        let c=WorldCanvas.ringCenter,index=view.wheelIndex ?? 0
        let inv=view.inventory
        carbon.withAlphaComponent(0.47).setFill()
        view.paintBoard.fill()
        stationButton(view,.back,"arrow.uturn.backward",highlight:exitInk)
        let a=view.position(.back)
        label(view.editingWheel ? "编辑轮盘":"快捷轮盘",.init(x:a.maxX+13,y:a.minY,width:230,height:a.height),19,chalk,.heavy,.left)
        disk(c.x,c.y,206,carbon.withAlphaComponent(0.65),carbon,2)
        for i in 0..<8{
            let r=view.position(.quick(i)),selected=i==index
            let mid=CGFloat(i)*45-90
            let wedge=NSBezierPath()
            wedge.appendArc(withCenter:c,radius:selected ? 211:204,startAngle:mid-22.15,endAngle:mid+22.15)
            wedge.appendArc(withCenter:c,radius:80,startAngle:mid+22.15,endAngle:mid-22.15,clockwise:true)
            wedge.close()
            (selected ? marker:rubber.withAlphaComponent(0.85)).setFill()
            wedge.fill()
            lakeStroke(wedge,carbon,1.5)
            let ink=selected ? carbon:chalk
            let imageRect=NSRect(x:r.midX-31,y:r.midY-37,width:62,height:62)
            if let app=inv.app(at:i){
                item(app,in:imageRect,view:view)
            }else{symbol("plus",imageRect,35,ink.withAlphaComponent(0.76),.bold)}
            stencil("\(i+1)",.init(x:r.midX-12,y:r.midY+22,width:24,height:16),13,ink)
        }
        disk(c.x,c.y,75,carbon,lakeColor(0x454649),3)
        for i in 0..<8{
            let a=CGFloat(i)*(.pi/4)
            disk(c.x+sin(a)*60,c.y-cos(a)*60,3,i==index ? marker:rubber)
        }
        stencil("CH. "+view.channel,.init(x:c.x-48,y:c.y-38,width:96,height:25),16,marker)
        let selectedApp=inv.app(at:index)
        label(selectedApp?.title ?? "空位",.init(x:c.x-54,y:c.y-10,width:108,height:35),16,chalk,.heavy)
        let editing=view.editingWheel
        stationButton(view,.wheelCenter,editing || selectedApp==nil ? "plus":"return",
                      (editing || selectedApp==nil) ? "为第 \(index+1) 格选择应用":"打开"+(selectedApp?.title ?? ""),primary:true)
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
        let routes=NSRect(x:x+9,y:v.minY+52,width:side.width-18,height:v.height-115)
        lakeShadow(15,-3,carbon.withAlphaComponent(0.30)){
            box(routes,carbon.withAlphaComponent(0.93),chalk.withAlphaComponent(0.32),width:1.6,round:17)
        }
        for (i,point) in view.journey.landmarks.enumerated(){
            let r=view.position(.landmark(i))
            let isHot=active==i
            if !r.isEmpty {
                if isHot {disk(r.midX,r.midY,30,.clear,marker,2)}
                lakeShadow(4,-1,carbon.withAlphaComponent(0.4)){
                    disk(r.midX,r.midY,isHot ? 23:18,isHot ? marker:carbon,carbon,1.4)
                    symbol(point.icon,r,17,isHot ? carbon:(i%2==0 ? marker:chalk),.bold)
                }
            }
            let tile=view.position(.route(i))
            box(tile.insetBy(dx:2,dy:2),isHot ? lakeColor(0x37383C):rubber,isHot ? marker:carbon,width:isHot ? 2.5:1,round:7)
            let name=point.item == .applications && view.storage ? "应用仓库":point.label
            symbol(point.icon,.init(x:tile.minX+11,y:tile.minY,width:34,height:tile.height),18,isHot ? marker:chalk,.bold)
            label(name,tile.insetBy(dx:53,dy:0),15,chalk,.bold,.left)
            stencil(String(format:"%02d",i+1),.init(x:tile.maxX-48,y:tile.minY,width:36,height:tile.height),14,isHot ? marker:dust)
        }
        let top=view.position(.themes)
        box(top,carbon,round:top.height/2)
        symbol("map.fill",.init(x:top.minX+14,y:top.minY,width:40,height:top.height),18,marker)
        label(theme.name,top.insetBy(dx:58,dy:0),17,chalk,.heavy,.left)
        stationTimes(view)
        stationButton(view,.scene,"xmark",highlight:exitInk)
        let header=NSRect(x:x+16,y:v.minY+61,width:side.width-32,height:48)
        box(header,carbon,round:10)
        label("场景导航",header.insetBy(dx:14,dy:0),18,chalk,.heavy,.left)
        let number=String(format:"%02d",view.journey.landmarks.count)
        hazard(.init(x:x+35,y:routes.maxY-18,width:max(1,side.width-70),height:6),ink:chalk.withAlphaComponent(0.22),step:9)
        stencil(number,header.insetBy(dx:15,dy:0),18,marker,.right)
        stationButton(view,.book,"shippingbox.fill",view.storage ? "应用仓库  B":"应用图鉴  B")
    }
}
