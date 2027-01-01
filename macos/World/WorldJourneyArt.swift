import AppKit

// Native HUD. Keep the stage clear between the compass, party and wheel;
// the denser application list stays one action away.
extension WorldPaint {
    var skyInk:NSColor {lakeColor(0x0A172D)}
    var ivory:NSColor {lakeColor(0xFFF9E7)}
    var brass:NSColor {
        if pixel{return lakeColor(skin.signal)}
        return isLight ? lakeColor(0xFFD99B):gem.blended(withFraction:0.22,of:ivory) ?? ivory
    }
    func shadow(_ opacity:CGFloat=0.8,blur:CGFloat=5, _ body:()->Void) {
        NSGraphicsContext.saveGraphicsState()
        let shade=NSShadow()
        shade.shadowOffset=NSSize(width:0,height:-1.4)
        shade.shadowColor=skyInk.withAlphaComponent(opacity)
        shade.shadowBlurRadius=blur
        shade.set()
        body()
        NSGraphicsContext.restoreGraphicsState()
    }
    func disk(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat,_ color:NSColor,_ rim:NSColor?=nil,_ w:CGFloat=1){
        guard radius>0 else{return}
        let r=NSRect(x:x-radius,y:y-radius,width:2*radius,height:2*radius)
        let path=pixel ? path(r,0):NSBezierPath(ovalIn:r)
        color.setFill();path.fill()
        if let rim{lakeStroke(path,rim,w)}
    }
    func arc(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat,_ a:CGFloat,_ b:CGFloat,_ c:NSColor,_ w:CGFloat=1.2) {
        let p=NSBezierPath()
        p.appendArc(withCenter:.init(x:x,y:y),radius:radius,startAngle:a,endAngle:b)
        p.lineCapStyle = .round
        lakeStroke(p,c,w)
    }
    func shard(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat,_ c:NSColor){
        let p=NSBezierPath()
        for n in 0..<8 {
            let t=CGFloat(n)*(.pi/4)
            let r=radius*(n%2==0 ? 1:0.285)
            let v=NSPoint(x:x+sin(t)*r,y:y+cos(t)*r)
            if n==0{p.move(to:v)}else{p.line(to:v)}
        }
        p.close();c.setFill();p.fill()
    }
    private func key(_ value:String,x:CGFloat,y:CGFloat,hot:Bool=false) {
        let w:CGFloat=value.count>2 ? 39:value.count==2 ? 35:22
        let r=NSRect(x:x-w/2,y:y-10,width:w,height:20)
        box(r,hot ? brass:ivory,skyInk.withAlphaComponent(0.36),round:5)
        label(value,r,12,skyInk,.bold)
    }
    func drawJourney(_ view:WorldCanvas) {
        let area=view.paintBoard
        if !view.desktopLayer{
            base.setFill();area.fill()
            if (view.surface == .menu || view.surface == .settings),
               let art=theme.recipe?.image("launcher","background",phase){
                image(art,area,cover:true)
            }else{image(theme.picture(phase),view.sceneImageFrame,stretch:true)}
        }
        switch view.surface{
        case .menu:
            if view.hotbar {drawHotbarMenu(view)}
            else if view.broadcast{drawBroadcast(view)}
            else{drawMainMenu(view)}
        case .settings:if view.broadcast{drawConsole(view)}else{drawSceneSettings(view)}
        case .scope:drawScope(view)
        case .picker:if view.segments{drawSegmentPicker(view)}else{drawPicker(view)}
        case .layout:drawLayout(view)
        case .inventory:break
        case .atlas:
            if view.transit{drawTransitMap(view)}else if theme.illustrated(at:phase){drawChart(view)}else{drawAtlas(view)}
        case .wheel:
            if view.segments{drawSegments(view);return}
            if theme.illustrated(at:phase){
                NSGraphicsContext.saveGraphicsState()
                let t=NSAffineTransform()
                t.scale(by:view.hudScale);t.concat()
                drawCompass(view)
                drawTravelTools(view)
                if !view.partyInPanel {drawParty(view)}
                NSGraphicsContext.restoreGraphicsState()
                drawRing(view)
            }else{drawWheel(view)}
        case .scenery:
            let r=view.position(.scene)
            shadow{symbol("eye",r,19,ivory.withAlphaComponent(view.highlighted == .scene ? 1:0.44))}
        case .scene:
            if view.hotbar{drawHotbar(view);return}
            if view.transit{drawTransit(view);return}
            wash(area,color:skyInk,from:.init(x:0,y:area.maxY),to:.init(x:0,y:area.maxY-90*view.hudScale),
                 alpha:[0.34,0.15,0],stops:[0,0.52,1])
            NSGraphicsContext.saveGraphicsState()
            let t=NSAffineTransform()
            t.scale(by:view.hudScale);t.concat()
            drawCompass(view)
            drawTravelTools(view)
            if !view.partyInPanel {drawParty(view)}
            drawTravelFooter(view)
            NSGraphicsContext.restoreGraphicsState()
            if !view.desktopLayer{drawLandmarks(view,atlas:false)}
        }
    }

    private func drawCompass(_ view:WorldCanvas) {
        let r=view.hudPosition(.atlas),x=r.midX,y=r.midY
        let hot=view.highlighted == .atlas
        let ink=skyInk.withAlphaComponent(0.88)
        shadow(0.93,blur:7) {
            disk(x,y,70,ink,hot ? brass:ivory,2.3)
        }
        NSGraphicsContext.saveGraphicsState()
        let inset=r.insetBy(dx:9,dy:9)
        (pixel ? path(inset,0):NSBezierPath(ovalIn:inset)).addClip()
        // Project authored locations into a small nautical chart. The same
        // points are drawn over the full-size, uncropped picture in the atlas.
        if let chart=theme.recipe?.image("launcher","map",phase) {
            image(chart,inset,cover:true)
        }else{
            let ocean=lakeColor(phase.dark ? 0x1D5679:0x3B95AC)
            let land=lakeColor(phase.dark ? 0x458580:0x79A784)
            let shore=lakeColor(phase.dark ? 0xBBC386:0xE6D19D)
            ocean.setFill();r.fill()
            for i in 0..<14 {
                let a=CGFloat(i)*12
                line(r.minX+a,r.minY,r.minX+a,r.maxY,ivory.withAlphaComponent(0.11),0.6)
                line(r.minX,r.minY+a,r.maxX,r.minY+a,ivory.withAlphaComponent(0.11),0.6)
            }
            func island(_ coords:[(CGFloat,CGFloat)]) {
                let p=NSBezierPath()
                for (i,pt) in coords.enumerated() {
                    let v=NSPoint(x:x+pt.0,y:y+pt.1)
                    if i==0{p.move(to:v)}else{p.line(to:v)}
                }
                p.close()
                p.lineJoinStyle = .round
                lakeStroke(p,ivory.withAlphaComponent(0.29),8)
                lakeStroke(p,shore,3)
                land.setFill();p.fill()
            }
            island([(-81,-86),(33,-86),(25,-58),(15,-59),(12,-49),(-3,-41),(-8,-29),(-21,-28),(-18,-17),(-28,-9),(-32,4),(-44,6),(-50,-5),(-59,6),(-81,10)])
            island([(81,-57),(57,-53),(54,-28),(38,-23),(41,-13),(23,-3),(23,7),(7,15),(8,26),(-8,28),(-18,41),(-29,39),(-34,57),(-20,82),(81,82)])
            island([(-81,20),(-53,15),(-44,24),(-50,36),(-35,47),(-44,64),(-81,80)])
            line(x-46,y-27,x+22,y+21,shore,4.8)
            line(x-46,y-27,x+22,y+21,ink,2.1)
        }
        let scene=view.journey.imageFrame
        for (i,point) in view.journey.landmarks.enumerated(){
            let dx=(point.target.midX-scene.midX)/scene.width
            let dy=(point.target.midY-scene.midY)/scene.height
            let a=x+dx*99,b=y+dy*87
            disk(a,b,i==view.pickedSite ? 4:2.8,i==view.pickedSite ? brass:ivory,skyInk,1.2)
        }
        let needle=NSBezierPath()
        needle.move(to:.init(x:x+9,y:y-13))
        needle.line(to:.init(x:x+4,y:y+13))
        needle.line(to:.init(x:x-1,y:y+3))
        needle.line(to:.init(x:x-12,y:y+2));needle.close()
        lakeColor(0x57F6EC).setFill();needle.fill()
        lakeStroke(needle,ivory,1.7)
        NSGraphicsContext.restoreGraphicsState()
        if !pixel {
            arc(x,y,74,202,248,brass,1.4);arc(x,y,74,292,338,brass,1.4)
            for i in 0..<36 where i%9 != 0 {
                let a=CGFloat(i)*(.pi/18)
                let b:CGFloat=i%3==0 ? 74:72
                line(x+cos(a)*69,y+sin(a)*69,x+cos(a)*b,y+sin(a)*b,brass,0.84)
            }
        }
        shadow{
            shard(x-69,y,7,brass);shard(x+69,y,7,brass)
            disk(x,y-69,11,skyInk,brass,1.3)
            label("N",.init(x:x-10,y:y-78,width:20,height:19),12,ivory,.heavy)
            key("M",x:x,y:y+69,hot:hot)
        }
        let title=view.hudPosition(.themes)
        let lit=view.highlighted == .themes
        // Keep contrast local to the lettering, including over white clouds.
        shadow(0.94,blur:3){
            label(theme.name,.init(x:title.minX,y:title.minY,width:title.width-22,height:33),
                  20,skyInk.withAlphaComponent(0.66),.bold,.left,title:true,kern:0.7)
        }
        shadow(0.98,blur:6){
            label(theme.name,.init(x:title.minX,y:title.minY,width:title.width-22,height:33),
                  20,lit ? brass:ivory,.bold,.left,title:true,kern:0.7)
            let sub=phase.title+(view.phaseOverride == nil ? "":"  ·  预览")
            symbol(phase.icon,.init(x:title.minX,y:title.minY+35,width:18,height:20),14,brass)
            label(sub,.init(x:title.minX+24,y:title.minY+34,width:118,height:21),14,ivory,.semibold,.left)
            symbol("chevron.down",.init(x:title.minX+128,y:title.minY+34,width:23,height:21),11,brass,.bold)
        }
    }

    private func drawTravelTools(_ view:WorldCanvas) {
        let actions:[(WorldHit,String,String)]=[(.scenery,"eye","H"),(.search,"magnifyingglass","⌘F"),
            (.book,"books.vertical.fill","B"),(.menu,"sidebar.left",view.surface == .wheel ? "":"Esc"),
            (.close,"xmark","⌘W"),(.back,"xmark","Esc")]
        for (hit,icon,short) in actions {
            let r=view.hudPosition(hit),hot=view.highlighted==hit
            guard !r.isEmpty else{continue}
            shadow(0.96,blur:5){
                if hot {disk(r.midX,r.midY-4,25,skyInk.withAlphaComponent(0.61),brass,1.3)}
                if hit == .book,theme.illustrated(at:phase) {
                    satchel(in:r.offsetBy(dx:0,dy:-4),size:31,ink:hot ? brass:ivory)
                }else{symbol(icon,r.offsetBy(dx:0,dy:-4),hit == .close ? 21:25,hot ? brass:ivory,.bold)}
                if !short.isEmpty && (hot || (!view.desktopLayer && !theme.illustrated(at:phase))) {key(short,x:r.midX,y:r.maxY+6,hot:hot)}
            }
        }
    }

    func drawParty(_ view:WorldCanvas) {
        for i in 0..<4 {
            guard let app=view.inventory.app(at:i) else{continue}
            let hit:WorldHit=view.surface == .wheel ? .companion(i):.quick(i)
            let r=view.hudPosition(hit),hot=view.highlighted == hit
            if view.rack{drawRackApp(app,index:i,r:r,hot:hot,view:view);continue}
            if theme.illustrated(at:phase) {
                drawCompanion(app,slot:i,in:r,hot:hot,icons:view.icons)
                continue
            }
            let x=r.maxX-59,y=r.midY
            wash(r.insetBy(dx:0,dy:12),color:skyInk,from:.init(x:r.minX,y:y),to:.init(x:r.maxX,y:y),
                 alpha:[0,hot ? 0.83:0.48,0.7,0],stops:[0,0.34,0.78,1])
            shadow(0.96,blur:6){
                label(app.title,.init(x:r.minX-2,y:r.minY,width:r.width-98,height:r.height),
                      16,hot ? brass:ivory,.bold,.right)
                disk(x,y,28,skyInk.withAlphaComponent(0.89),hot ? brass:ivory.withAlphaComponent(0.89),1.5)
                if !pixel {arc(x,y,31,95,262,brass,hot ? 3.2:1.5)}
                item(app,in:.init(x:x-22,y:y-22,width:44,height:44),view:view)
                if app.isRunning {disk(x+17,y+21,4.7,lakeColor(0x71F0CC),skyInk,1.5)}
                key(String(i+1),x:r.maxX-11,y:y,hot:hot)
            }
        }
    }

    private func drawTravelFooter(_ view:WorldCanvas) {
        let r=view.hudPosition(.wheel),x=r.midX,y=r.midY
        let hot=view.highlighted == .wheel
        shadow {
            if theme.illustrated(at:phase){
                disk(x,y,39,menuBlue.withAlphaComponent(0.52),hot ? brass:ivory.withAlphaComponent(0.84),1.7)
                arc(x,y,42,194,341,hot ? ivory:lakeColor(0x80DDF3),2)
                if let action=skin.layer("mark"){
                    image(action,.init(x:x-25,y:y-25,width:50,height:50))
                }else{satchel(in:r,size:39,ink:ivory)}
                key("Tab",x:x,y:y+39,hot:hot)
            }else{
                disk(x,y,47,skyInk.withAlphaComponent(0.61),ivory,1.8)
                disk(x,y,34,.clear,brass.withAlphaComponent(0.72),1)
                for i in 0..<8 {
                    let a=CGFloat(i)*(.pi/4)
                    if !pixel {arc(x,y,51,CGFloat(i)*45+6,CGFloat(i)*45+39,hot ? ivory:brass,1.7)}
                    jewel(x+cos(a)*41,y+sin(a)*41,view.inventory.app(at:i) != nil ? 3.9:2,brass)
                }
                if let mark=skin.layer("mark") ?? skin.layer("grid"){
                    image(mark,NSRect(x:x-24,y:y-24,width:48,height:48))
                }else{shard(x,y,25,ivory);jewel(x,y,9,brass)}
                key("Tab",x:x,y:y+49,hot:hot)
            }
            let first=view.hudPosition(.previousWorld)
            for (hit,icon) in [(WorldHit.previousWorld,"chevron.left"),(.nextWorld,"chevron.right")] {
                let p=view.hudPosition(hit),active=view.highlighted==hit
                disk(p.midX,p.midY,18,skyInk.withAlphaComponent(0.45),active ? brass:ivory.withAlphaComponent(0.72),1.2)
                symbol(icon,p,15,active ? brass:ivory,.bold)
            }
            label("切换主题",.init(x:first.minX+110,y:first.minY,width:116,height:46),15,ivory,.bold,.left)
            let apply=view.hudPosition(.apply),undo=view.hudPosition(.undo)
            if !apply.isEmpty || !undo.isEmpty {
                let key:WorldHit=apply.isEmpty ? .undo:.apply
                let button=view.hudPosition(key)
                box(button,view.highlighted==key ? brass:ivory,skyInk.withAlphaComponent(0.67),round:24)
                label(key == .apply ? view.switchTitle:"撤销切换",button,17,skyInk,.bold)
            }
        }
    }

    func drawLandmarks(_ view:WorldCanvas,atlas:Bool){
        let active=view.pickedSite
        if atlas {
            for (i,point) in view.journey.landmarks.enumerated(){
                let r=view.position(.landmark(i))
                guard r.width>0 else{continue}
                let hover=active==i
                shadow(0.92,blur:6){
                    disk(r.midX,r.midY,hover ? 20:16,hover ? brass:skyInk,ivory,1.6)
                    symbol(point.icon,r,16,hover ? skyInk:ivory,.semibold)
                }
            }
        }else if let selected=active,view.journey.landmarks.indices.contains(selected){
            let marker=view.position(.landmark(selected))
            if marker.isEmpty{return}
            let point=view.journey.landmarks[selected]
            let w=(point.label as NSString).size(withAttributes:[.font:font(12,.semibold)]).width
            let note=view.hintRect(for:selected,textWidth:w)
            shadow(0.65,blur:3){
                box(note,skyInk.withAlphaComponent(0.77),ivory.withAlphaComponent(0.46),round:note.height/2)
                let f=NSRect(x:note.minX+6,y:note.midY-8,width:16,height:16)
                box(f,ivory,round:4)
                label("F",f,10,skyInk,.bold)
                label(point.label,.init(x:note.minX+27,y:note.minY,width:note.width-36,height:note.height),12,ivory,.semibold)
            }
        }
    }

    private func drawAtlas(_ view:WorldCanvas) {
        let area=view.paintBoard
        skyInk.withAlphaComponent(0.88).setFill();area.fill()
        let frame=WorldJourney.chart,scene=view.journey.imageFrame
        symbol("map.fill",.init(x:48,y:40,width:43,height:46),25,brass)
        label("场景地图",.init(x:96,y:38,width:112,height:51),22,ivory,.bold,.left,title:true)
        let title=view.position(.themes)
        label(theme.name,title.insetBy(dx:14,dy:0),17,view.highlighted == .themes ? ivory:brass,.semibold,.left)
        for p in [nil]+theme.phases {
            let c=view.position(.phase(p)),chosen=p==view.phaseOverride
            disk(c.midX,c.midY,21,chosen ? ivory:skyInk.withAlphaComponent(0.45),
                 view.highlighted == .phase(p) ? brass:ivory.withAlphaComponent(0.36))
            symbol(p?.icon ?? "clock.arrow.circlepath",c,18,chosen ? skyInk:ivory)
        }
        let back=view.position(.scene)
        disk(back.midX,back.midY,23,view.highlighted == .scene ? brass:ivory)
        symbol("xmark",back,18,skyInk,.heavy)
        line(48,110,1230,110,brass.withAlphaComponent(0.49))
        jewel(48,110,5,brass);jewel(1230,110,5,brass)
        box(frame.insetBy(dx:-4,dy:-4),skyInk,brass.withAlphaComponent(0.69),round:5)
        image(theme.picture(phase),scene)
        skyInk.withAlphaComponent(0.22).setFill();scene.fill()
        for i in 1..<8 {
            let x=scene.minX+scene.width*CGFloat(i)/8
            line(x,scene.minY,x,scene.maxY,ivory.withAlphaComponent(0.12),0.8)
        }
        for i in 1..<5 {
            let y=scene.minY+scene.height*CGFloat(i)/5
            line(scene.minX,y,scene.maxX,y,ivory.withAlphaComponent(0.12),0.8)
        }
        for x in [frame.minX,frame.maxX] {for y in [frame.minY,frame.maxY]{jewel(x,y,5,brass)}}
        drawLandmarks(view,atlas:true)
        let card=NSRect(x:889,y:135,width:341,height:535)
        box(card,lakeColor(0xF2EDDE),brass,round:8)
        box(card.insetBy(dx:6,dy:6),.clear,lakeColor(0xB6A27B,0.76),round:6)
        label("可互动的物件",.init(x:920,y:140,width:210,height:42),17,skyInk,.bold,.left,title:true)
        label(String(format:"%02d",view.journey.landmarks.count),.init(x:1132,y:143,width:66,height:36),16,lakeColor(0x96632B),.semibold,.right)
        for (i,p) in view.journey.landmarks.enumerated(){
            let row=view.position(.route(i)),active=i==view.pickedSite
            let c=active ? ivory:skyInk
            if active { box(row,skyInk,round:4) }
            let size:CGFloat=min(21,row.height*0.57)
            symbol(p.icon,.init(x:row.minX+12,y:row.minY,width:40,height:row.height),size,active ? brass:lakeColor(0x94602C),.semibold)
            label(p.label,.init(x:row.minX+64,y:row.minY,width:row.width-119,height:row.height),min(17,size),c,.semibold,.left)
            symbol("chevron.right",.init(x:row.maxX-35,y:row.minY,width:22,height:row.height),12,c)
            if !active{line(row.minX+12,row.maxY,row.maxX-12,row.maxY,lakeColor(0xAC926B,0.4))}
        }
        if view.journey.landmarks.isEmpty {
            label("这套主题没有设置场景物件",card.insetBy(dx:20,dy:0),16,skyInk)
        }
        label("点物件直接使用，或按方向键选择，回车打开。",.init(x:52,y:698,width:759,height:44),16,ivory,.medium,.left)
        let b=view.position(.book)
        box(b,view.highlighted == .book ? brass:ivory,round:26)
        label("打开应用图鉴",b,17,skyInk,.bold)
    }

    private func drawWheel(_ view:WorldCanvas) {
        let area=view.paintBoard
        skyInk.withAlphaComponent(0.67).setFill();area.fill()
        let cx:CGFloat=640,cy:CGFloat=392
        let index=view.wheelIndex ?? 0
        let app=view.inventory.app(at:index)
        let light=ivory.withAlphaComponent(0.38)
        disk(cx,cy,282,skyInk.withAlphaComponent(0.18),light,1.4)
        for i in 0..<8{
            let a=CGFloat(i)*45-90
            if !pixel{
                arc(cx,cy,164,a-20,a+20,i==index ? brass:light,i==index ? 6:2)
                arc(cx,cy,270,a-21,a+21,i==index ? brass:light,i==index ? 3:1.2)
            }
            let r=view.position(.quick(i))
            let hot=i==index
            let entry=view.inventory.app(at:i)
            let color=hot ? brass:entry != nil ? ivory:ivory.withAlphaComponent(0.68)
            disk(r.midX,r.midY,47,hot ? skyInk:skyInk.withAlphaComponent(0.57),color,hot ? 3:1.2)
            if let entry{
                item(entry,in:r.insetBy(dx:hot ? 15:19,dy:hot ? 15:19),view:view)
            }else{symbol("plus",r,24,color)}
            key(String(i+1),x:r.midX,y:r.maxY-4,hot:hot)
        }
        disk(cx,cy,139,skyInk.withAlphaComponent(0.75),light)
        disk(cx,cy,132,.clear,brass.withAlphaComponent(0.5))
        if let app{
            item(app,in:.init(x:cx-32,y:cy-81,width:64,height:64),view:view)
        }else{shard(cx,cy-46,22,brass)}
        label(app?.title ?? "第 \(index+1) 格",.init(x:cx-110,y:cy-12,width:220,height:44),22,ivory,.bold,title:true)
        let hint=app == nil ? "添加应用":view.editingWheel ? "替换或清空":app?.isRunning == true ? "切换到应用":"打开应用"
        label(hint,.init(x:cx-110,y:cy+37,width:220,height:29),15,brass)
        let edit=view.position(.editWheel)
        box(edit,view.editingWheel || view.highlighted == .editWheel ? brass:ivory,round:edit.height/2)
        symbol(view.editingWheel ? "checkmark":"pencil",.init(x:edit.minX+22,y:edit.minY,width:24,height:edit.height),15,skyInk,.bold)
        label(view.editingWheel ? "完成编辑":"编辑轮盘",edit.offsetBy(dx:8,dy:0),16,skyInk,.bold)
        let back=view.position(.back)
        disk(back.midX,back.midY,19,view.highlighted == .back ? brass:ivory)
        symbol("xmark",back,14,skyInk,.bold)
        label(view.editingWheel ? "点任意位置更换应用   ·   前四格也会出现在右侧":"点 ＋ 添加应用   ·   右键更换   ·   1–8 打开   ·   Tab 返回",
              .init(x:140,y:747,width:1000,height:29),14,ivory,.medium)
    }
}
