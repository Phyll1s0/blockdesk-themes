import AppKit

extension WorldCanvas {
    var stationRow:[WorldMenuEntry] {
        [.init(.book,"仓库","shippingbox.fill"),.init(.settings,"设置","gearshape.fill"),
         .init(.group(.favorite),"常用","star.fill"),.init(.group(.live),"运行中","waveform"),
         .init(.group(.chat),"交流","bubble.left.and.bubble.right.fill"),
         .init(.group(.create),"创作","paintbrush.pointed.fill"),.init(.group(.tools),"工具","wrench.and.screwdriver.fill"),
         .init(.search,"搜索","magnifyingglass"),.init(.atlas,"地图","map.fill"),
         .init(.wheel,"轮盘","circle.grid.3x3.fill"),.init(.scenery,"观景","eye.slash.fill"),
         .init(.themes,"频道","tv.fill")]
    }
    var channels:[WorldMenuEntry] {
        [.init(.scope,"主题组件","square.3.layers.3d.fill"),
         .init(.editWheel,"编辑轮盘","circle.grid.3x3.fill"),
         .init(.profile,"场景设置","slider.horizontal.3")]
    }
    // The strip and bottom commands are two different navigation groups.
    // Re-entering the row restores the command used to visit the strip.
    func moveBroadcast(_ code:UInt16){
        let row=stationRow,cards=channels
        guard !row.isEmpty,!cards.isEmpty else{return}
        if let index=cards.firstIndex(where:{$0.hit==highlighted}){
            if code==125 && index<cards.count-1 {highlighted=cards[index+1].hit}
            else if code==126 && index>0 {highlighted=cards[index-1].hit}
            else {highlighted=row.first(where:{$0.hit==stationFocus})?.hit ?? row[0].hit}
        }else{
            let index=row.firstIndex(where:{$0.hit==highlighted}) ?? 0
            stationFocus=row[index].hit
            if code==126 {highlighted=cards.last?.hit}
            else if code==125 {highlighted=cards.first?.hit}
            else {highlighted=row[(index+(code==123 ? -1:1)+row.count)%row.count].hit}
        }
        needsDisplay=true
    }
    var filmFrame:NSRect{
        let b=visibleBoard
        return .init(x:b.maxX-300,y:b.midY-272,width:224,height:488)
    }
    func broadcastControls(_ set:(WorldHit,NSRect,String)->Void) {
        let b=visibleBoard,x=b.minX+47,y=b.minY+17
        set(.scene,.init(x:x,y:y,width:63,height:42),"回到场景  Esc")
        set(.close,.init(x:b.maxX-80,y:y,width:42,height:42),"回到桌面  ⌘W")
        for (i,t) in ([nil]+theme.phases as [WorldPhase?]).enumerated(){
            set(.phase(t),.init(x:b.maxX-324+44*CGFloat(i),y:y+2,width:38,height:38),t?.title ?? "跟随本地时间")
        }
        let pitch=min(90,b.width*0.056)
        for (i,item) in stationRow.enumerated(){
            set(item.hit,.init(x:b.midX+(CGFloat(i)-6)*pitch+1,y:b.maxY-104,width:pitch-2,height:90),item.title)
        }
        for (i,item) in channels.enumerated(){
            set(item.hit,.init(x:filmFrame.minX+31,y:filmFrame.minY+52+CGFloat(i)*135,width:162,height:130),item.title)
        }
    }
}

extension WorldPaint {
    private func broadcastStatus(_ view:WorldCanvas){
        let anchor=view.position(.scene),b=view.visibleBoard
        stationReturn(view,.scene)
        let measured=(theme.name as NSString).size(withAttributes:[.font:font(14.5,.heavy)]).width
        let r=NSRect(x:anchor.maxX+16,y:anchor.minY-1,width:min(418,max(278,measured+119)),height:44)
        box(r,carbon,lakeColor(0x47474B),width:2,round:23)
        let badge=r.insetBy(dx:4,dy:4)
        let tag=NSRect(x:badge.minX,y:badge.minY,width:badge.height,height:badge.height)
        if let art=theme.recipe?.image("launcher","icon",phase){
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(ovalIn:tag).addClip()
            image(art,tag,cover:true)
            NSGraphicsContext.restoreGraphicsState()
        }else{symbol("sparkles.tv",tag,18,marker,.heavy)}
        let name=NSRect(x:tag.maxX+8,y:r.minY+3,width:r.width-108,height:24)
        label(theme.name,name,14.5,chalk,.heavy,.left)
        let meter=NSRect(x:name.minX,y:r.maxY-13,width:name.width,height:6)
        box(meter,lakeColor(0x414144),round:3)
        for i in 0..<WorldInventory.slots where view.inventory.app(at:i) != nil{
            let width=meter.width/CGFloat(WorldInventory.slots)
            box(.init(x:meter.minX+width*CGFloat(i),y:meter.minY,width:width-1,height:meter.height),pilot,round:2)
        }
        stencil(view.channel,.init(x:r.maxX-54,y:r.minY,width:43,height:31),24,chalk)
        stencil("CH",.init(x:r.maxX-51,y:r.midY+3,width:40,height:14),9,dust)
        let stats=[("square.grid.2x2.fill",view.inventory.apps.count,"应用"),("waveform",view.inventory.apps.filter{$0.isRunning}.count,"运行中")]
        for (i,stat) in stats.enumerated(){
            let cell=NSRect(x:b.maxX-650+CGFloat(i)*155,y:r.minY+3,width:144,height:38)
            box(cell,carbon,lakeColor(0x454549),width:2,round:20)
            label(stat.2,.init(x:cell.minX+12,y:cell.minY,width:53,height:38),13,dust,.bold,.left)
            stencil(String(format:"%02d",stat.1),.init(x:cell.minX+60,y:cell.minY,width:43,height:38),19,chalk,.right)
            symbol(stat.0,.init(x:cell.maxX-34,y:cell.minY,width:27,height:38),16,i==1 ? pilot:marker,.heavy)
        }
        stationTimes(view)
        stationButton(view,.close,"xmark",highlight:exitInk)
    }

    private func filmStrip(_ view:WorldCanvas) {
        let caseRect=view.filmFrame
        let metal=lakeColor(0x343438)
        let bed=caseRect.insetBy(dx:11,dy:20)
        shadow(0.82,blur:8){
            box(bed,.black,carbon,width:3,round:5)
            for y in [caseRect.minY+23,caseRect.maxY-41]{
                box(.init(x:caseRect.minX-4,y:y,width:caseRect.width+12,height:20),rubber,.black,width:2,round:6)
            }
        }
        for x in [bed.minX+4,bed.maxX-14]{
            for y in stride(from:caseRect.minY+51,to:caseRect.maxY-39,by:29){
                box(.init(x:x,y:y,width:10,height:16),metal,round:2)
            }
        }
        for (i,entry) in view.channels.enumerated(){
            let tile=view.position(entry.hit),hot=view.highlighted==entry.hit
            let bg=i==0 ? theme.recipe?.image("launcher","thumbnail",phase):nil
            let backdrop=bg ?? theme.picture([phase,.night,.dusk][i])
            let tint=[marker,pilot,exitInk][i]
            NSGraphicsContext.saveGraphicsState()
            tile.clip()
            image(backdrop,tile,cover:true)
            wash(tile,color:.black,from:.init(x:0,y:tile.minY),to:.init(x:0,y:tile.maxY),
                 alpha:[0.05,0.05,0.87,1],stops:[0,0.45,0.8,1])
            if i==1 {
                // Use real icons from this theme's wheel. Empty slots stay empty.
                let count=4
                for index in 0..<count{
                    let cx=tile.midX+CGFloat(index)*33-49
                    let app=view.inventory.app(at:index)
                    disk(cx,tile.minY+46,20,carbon,app==nil ? dust:chalk,1)
                    let r=NSRect(x:cx-18,y:tile.minY+28,width:36,height:36)
                    if let app{item(app,in:r,view:view)}else{symbol("plus",r,17,dust,.bold)}
                }
            }else if i==2{
                let patch=NSRect(x:tile.midX-33,y:tile.minY+18,width:66,height:56)
                box(patch,carbon.withAlphaComponent(0.9),tint,width:2,round:13)
                symbol(entry.icon,patch,33,tint,.black)
            }
            let caption=NSRect(x:tile.minX,y:tile.maxY-43,width:tile.width,height:37)
            if hot{marker.setFill();caption.insetBy(dx:0,dy:-8).fill()}
            label(entry.title,caption,17,hot ? carbon:chalk,.black)
            NSGraphicsContext.restoreGraphicsState()
            if hot{box(tile,.clear,marker,width:3,round:1)}
        }
        let head=NSRect(x:caseRect.minX-4,y:caseRect.minY,width:caseRect.width+8,height:53)
        let foot=NSRect(x:head.minX,y:caseRect.maxY-34,width:head.width,height:35)
        for cap in [head,foot]{
            box(cap,rubber,.black,width:2.5,round:9)
            wash(cap.insetBy(dx:3,dy:3),color:chalk,from:.init(x:0,y:cap.minY),to:.init(x:0,y:cap.maxY),alpha:[0.14,0],stops:[0,1])
            for x in [cap.minX+16,cap.maxX-41]{
                screenDots(.init(x:x,y:cap.midY-9,width:25,height:18),spacing:8,color:.black)
            }
        }
        stencil("CHANNEL",head.insetBy(dx:49,dy:0),28,.black)
        let slot=foot.insetBy(dx:51,dy:14)
        box(slot,.black,round:3)
        box(.init(x:slot.midX-11,y:slot.minY+1,width:22,height:slot.height-2),marker,round:2)
    }

    func drawBroadcast(_ view:WorldCanvas) {
        guard view.broadcastOpacity>0 else{return}
        let context=view.broadcastOpacity<1 ? NSGraphicsContext.current?.cgContext:nil
        context?.saveGState()
        context?.setAlpha(view.broadcastOpacity)
        context?.beginTransparencyLayer(auxiliaryInfo:nil)
        defer {context?.endTransparencyLayer();context?.restoreGState()}
        let a=view.paintBoard,b=view.visibleBoard
        let top=NSRect(x:a.minX,y:a.minY,width:a.width,height:b.minY+76-a.minY)
        let bottom=NSRect(x:a.minX,y:b.maxY-117,width:a.width,height:a.maxY-b.maxY+117)
        carbon.withAlphaComponent(0.83).setFill()
        top.fill();bottom.fill()
        NSColor.black.withAlphaComponent(0.9).setFill()
        NSRect(x:a.minX,y:b.maxY-44,width:a.width,height:bottom.height-73).fill()
        broadcastStatus(view)
        filmStrip(view)
        for entry in view.stationRow {
            let r=view.position(entry.hit)
            let hot=view.highlighted==entry.hit
            let fg=hot ? marker:chalk
            shadow(0.8,blur:4){
                let badge=NSRect(x:r.minX,y:r.minY+(hot ? -2:2),width:r.width,height:51)
                if entry.hit == .themes,let icon=theme.recipe?.image("launcher","icon",phase){
                    image(icon,.init(x:badge.midX-20,y:badge.midY-20,width:40,height:40))
                }else{
                    symbol(entry.icon,badge,hot ? 34:31,fg,.black)
                }
                label(entry.title,.init(x:r.minX,y:r.maxY-26,width:r.width,height:26),13.5,fg,.heavy)
            }
            if hot{box(.init(x:r.midX-12,y:r.maxY+2,width:24,height:3),marker,round:2)}
        }
    }
}
