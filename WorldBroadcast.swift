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
    func broadcastControls(_ set:(WorldHit,NSRect,String)->Void) {
        let b=visibleBoard,x=b.minX+29,y=b.minY+19
        set(.scene,.init(x:x,y:y,width:57,height:42),"回到场景  Esc")
        set(.close,.init(x:b.maxX-72,y:y,width:42,height:42),"回到桌面  ⌘W")
        for (i,t) in ([nil]+theme.phases as [WorldPhase?]).enumerated(){
            set(.phase(t),.init(x:b.maxX-318+44*CGFloat(i),y:y+2,width:38,height:38),t?.title ?? "跟随本地时间")
        }
        for (i,item) in stationRow.enumerated(){
            set(item.hit,.init(x:b.midX-486+81*CGFloat(i),y:b.maxY-96,width:76,height:90),item.title)
        }
        for (i,item) in channels.enumerated(){
            set(item.hit,.init(x:b.maxX-210,y:b.midY-162+CGFloat(i)*110,width:162,height:101),item.title)
        }
    }
    static let console=NSRect(x:207,y:124,width:866,height:552)
    func consoleControls(_ set:(WorldHit,NSRect,String)->Void) {
        set(.back,.init(x:995,y:153,width:46,height:38),"返回主菜单  Esc")
        for (i,t) in ([nil]+theme.phases as [WorldPhase?]).enumerated(){
            set(.phase(t),.init(x:758+CGFloat(i)*52,y:225,width:42,height:42),t?.title ?? "跟随本地时间")
        }
        for (i,size) in WorldHUDSize.allCases.enumerated(){
            set(.hud(size),.init(x:750+CGFloat(i)*90,y:292,width:84,height:37),"界面大小 · "+size.label)
        }
        for (i,opt) in sceneOptions.enumerated() {
            set(opt.hit,.init(x:489,y:352+CGFloat(i)*66,width:538,height:55),opt.title+(opt.on ? "，已开启":"，已关闭"))
        }
        set(.close,.init(x:847,y:587,width:181,height:44),"回到桌面  ⌘W")
    }
}

extension WorldPaint {
    func stationDial(_ view:WorldCanvas,_ r:NSRect,mode:String){
        let hot = view.highlighted == .themes
        box(r,hot ? marker:carbon.withAlphaComponent(0.91),carbon,width:2,round:r.height/2)
        let tag=NSRect(x:r.minX+3,y:r.minY+3,width:r.height-6,height:r.height-6)
        if let art=theme.recipe?.image("launcher","icon",phase){
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(ovalIn:tag).addClip()
            image(art,tag,cover:true)
            NSGraphicsContext.restoreGraphicsState()
        }else{
            disk(tag.midX,tag.midY,tag.width/2,marker)
            stencil(view.channel,tag,20,carbon)
        }
        let x=tag.maxX+9
        let fg=hot ? carbon:chalk
        let title=NSRect(x:x,y:r.minY+3,width:r.maxX-x-49,height:r.height*0.51)
        label(theme.name,title,14.5,fg,.heavy,.left)
        label(mode,.init(x:x,y:r.midY,width:title.width,height:r.height*0.41),10.5,hot ? carbon:pilot,.bold,.left)
        stencil(view.channel,.init(x:r.maxX-47,y:r.minY+1,width:35,height:r.height-2),24,fg)
    }

    func drawBroadcast(_ view:WorldCanvas){
        let a=view.paintBoard,b=view.visibleBoard
        wash(a,color:carbon,from:.init(x:0,y:b.minY-10),to:.init(x:0,y:b.minY+140),alpha:[0.76,0],stops:[0,1])
        wash(a,color:carbon,from:.init(x:0,y:b.maxY-201),to:.init(x:0,y:b.maxY),alpha:[0,0.6,1],stops:[0,0.78,1])
        stationButton(view,.scene,"arrow.uturn.backward",highlight:exitInk)
        let anchor=view.position(.scene)
        stationDial(view,.init(x:anchor.maxX+15,y:anchor.minY-4,width:292,height:50),
                    mode:"\(view.phase.title)   /   \(view.inventory.apps.count) 个应用")
        stationTimes(view)
        stationButton(view,.close,"xmark",highlight:exitInk)
        let banner=NSRect(x:b.maxX-221,y:b.midY-209,width:184,height:390)
        box(banner,carbon.withAlphaComponent(0.94),lakeColor(0x464546),width:2,round:14)
        let head=NSRect(x:banner.minX-7,y:banner.minY,width:banner.width+14,height:39)
        box(head,rubber,carbon,width:2,round:9)
        for x in [head.minX+8,head.maxX-33]{
            screenDots(.init(x:x,y:head.minY+12,width:22,height:17),spacing:7,color:carbon)
        }
        stencil("CHANNELS",head.insetBy(dx:38,dy:0),20,dust)
        let inv=view.inventory
        for (i,entry) in view.channels.enumerated(){
            let r=view.position(entry.hit),hot=view.highlighted==entry.hit
            let line=[marker,pilot,exitInk][i]
            NSGraphicsContext.saveGraphicsState()
            path(r,7).addClip()
            let bg=i==0 ? theme.recipe?.image("launcher","thumbnail",phase):nil
            image(bg ?? theme.picture([phase,.night,.dusk][i]),r,0.99,cover:true)
            wash(r,color:carbon,from:.init(x:r.minX,y:0),to:.init(x:r.maxX,y:0),alpha:[0.98,0.48,0],stops:[0,0.53,1])
            if i==1{
                for n in 0..<4{
                    if let app=inv.app(at:n){
                        item(app,in:.init(x:r.minX+8+CGFloat(n)*26,y:r.minY+23,width:37,height:37),view:view)
                    }
                }
            }else{
                symbol(entry.icon,.init(x:r.minX+15,y:r.minY+9,width:46,height:53),33,line,.heavy)
            }
            let cut=NSRect(x:r.minX,y:r.maxY-30,width:r.width,height:30)
            (hot ? marker:carbon.withAlphaComponent(0.91)).setFill();cut.fill()
            slash(.init(x:r.minX-8,y:cut.minY,width:45,height:30),hot ? carbon:line,tilt:9)
            stencil("0\(i+1)",.init(x:r.minX+1,y:cut.minY,width:31,height:30),13,hot ? marker:carbon)
            label(entry.title,cut.insetBy(dx:33,dy:0).offsetBy(dx:13,dy:0),14,hot ? carbon:chalk,.heavy)
            NSGraphicsContext.restoreGraphicsState()
            if hot{box(r,.clear,marker,width:2.5,round:7)}
        }
        let stripe=NSRect(x:banner.minX+17,y:banner.maxY-12,width:banner.width-34,height:4)
        hazard(stripe,ink:dust.withAlphaComponent(0.45),step:8)

        let footer=NSRect(x:a.minX,y:b.maxY-93,width:a.width,height:a.maxY-b.maxY+93)
        carbon.withAlphaComponent(0.63).setFill();footer.fill()
        carbon.setFill();NSRect(x:a.minX,y:b.maxY-38,width:a.width,height:footer.height-55).fill()
        for entry in view.stationRow{
            let r=view.position(entry.hit)
            let hot=view.highlighted==entry.hit || (view.highlighted==nil && entry.hit == .book)
            let fg=hot ? carbon:chalk
            if hot{box(r,marker,carbon,width:2.5,round:6)}
            let badge=NSRect(x:r.minX,y:r.minY+8,width:r.width,height:44)
            symbol(entry.icon,badge,27,hot ? fg:entry.hit == .themes ? marker:fg,.bold)
            label(entry.title,.init(x:r.minX,y:r.maxY-31,width:r.width,height:26),13,fg,.heavy)
        }
    }
}

extension WorldPaint {
    func drawConsole(_ view:WorldCanvas){
        let r=WorldCanvas.console
        carbon.withAlphaComponent(0.76).setFill();view.paintBoard.fill()
        box(r,rubber,carbon,width:5,round:24)
        slash(.init(x:233,y:154,width:66,height:34),marker,tilt:10)
        stencil(view.channel,.init(x:233,y:154,width:66,height:34),20,carbon)
        label("场景设置",.init(x:310,y:146,width:207,height:48),23,chalk,.heavy,.left)
        stationButton(view,.back,"xmark",highlight:exitInk)
        let side=NSRect(x:234,y:216,width:212,height:414)
        NSGraphicsContext.saveGraphicsState()
        path(side,12).addClip()
        image(theme.picture(phase),side,cover:true)
        wash(side,color:carbon,from:.init(x:0,y:side.midY),to:.init(x:0,y:side.maxY),alpha:[0,1],stops:[0,1])
        NSGraphicsContext.restoreGraphicsState()
        stencil("CH. "+view.channel,.init(x:251,y:531,width:176,height:54),32,marker,.left)
        label(theme.name,.init(x:251,y:579,width:178,height:31),14,chalk,.heavy,.left)
        for (i,name) in ["场景时段","界面大小"].enumerated(){
            let tile=NSRect(x:489,y:218+CGFloat(i)*66,width:538,height:55)
            box(tile,carbon,round:12)
            label(name,tile.insetBy(dx:19,dy:0),16,chalk,.heavy,.left)
        }
        stationTimes(view)
        for size in WorldHUDSize.allCases{
            let r=view.position(.hud(size)),on=size==view.inventory.hudSize
            box(r,on ? marker:rubber,view.highlighted == .hud(size) ? chalk:nil,round:r.height/2)
            label(size.label,r,13,on ? carbon:chalk,.heavy)
        }
        for opt in view.sceneOptions{
            let r=view.position(opt.hit),hot=view.highlighted==opt.hit
            box(r,hot ? chalk:carbon,round:12)
            symbol(opt.icon,.init(x:r.minX+12,y:r.minY,width:37,height:r.height),17,hot ? carbon:dust,.bold)
            label(opt.title,r.insetBy(dx:54,dy:0),16,hot ? carbon:chalk,.heavy,.left)
            let t=NSRect(x:r.maxX-96,y:r.midY-14,width:77,height:28)
            box(t,opt.on ? marker:rubber,round:14)
            label(opt.on ? "已开启":"已关闭",t,12,opt.on ? carbon:chalk,.bold)
        }
        stationButton(view,.close,"rectangle.portrait.and.arrow.right","回到桌面  ⌘W",primary:true)
    }
}
