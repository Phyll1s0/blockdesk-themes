import AppKit

extension WorldPaint {
    // Let authored color and art supply identity, preserving contrast for
    // unthemed app icons, white glyphs and dark text on the paper.
    var menuInk:NSColor {lakeColor(0x192D46).blended(withFraction:isLight ? 0.07:0.19,of:fill) ?? skyInk}
    var menuPaper:NSColor {lakeColor(0xF7F3E9).blended(withFraction:0.09,of:lakeColor(skin.signal)) ?? ivory}
    var menuGold:NSColor {lakeColor(0xEAC489).blended(withFraction:0.36,of:lakeColor(skin.signal)) ?? ivory}
    var menuBlue:NSColor {menuInk.blended(withFraction:0.26,of:lakeColor(skin.accent)) ?? menuInk}

    private func menuBacking(_ view:WorldCanvas){
        let panel=view.menuRect
        wash(view.visibleBoard,color:skyInk,from:.init(x:panel.maxX,y:0),to:.init(x:panel.maxX+200,y:0),
             alpha:[0.24,0.01],stops:[0,1])
        menuPaper.withAlphaComponent(0.92).setFill();panel.fill()
        wash(panel,color:menuPaper,from:.init(x:0,y:110),to:.init(x:0,y:panel.maxY),alpha:[0.9,0.27],stops:[0,1])
        line(panel.maxX,panel.minY,panel.maxX,panel.maxY,menuGold,1.7)
    }
    private func banner(_ rect:NSRect) {
        let picture=theme.picture(phase)
        NSGraphicsContext.saveGraphicsState();rect.clip()
        let h=max(rect.width*picture.size.height/max(1,picture.size.width),rect.height)
        image(picture,.init(x:rect.minX,y:rect.minY,width:rect.width,height:h),cover:true)
        wash(rect,color:menuBlue,from:.init(x:rect.minX,y:0),to:.init(x:rect.maxX,y:0),alpha:[0.83,0.55],stops:[0,1])
        wash(rect,color:menuInk,from:.init(x:0,y:rect.maxY),to:.init(x:0,y:rect.minY),alpha:[0.94,0.13],stops:[0,1])
        // A compass rose in the sky uses only the theme's own palette.
        let cx=rect.maxX-36,cy=rect.maxY-101
        for r in [CGFloat(72),77,94,123]{disk(cx,cy,r,.clear,menuGold.withAlphaComponent(0.28),1)}
        for i in 0..<16{
            let a=CGFloat(i)*(.pi/8)
            let ex=cx+cos(a)*80,ey=cy+sin(a)*80
            line(cx,cy,ex,ey,ivory.withAlphaComponent(0.13))
            jewel(ex,ey,i%2==0 ? 4:2,menuGold.withAlphaComponent(0.54))
        }
        NSGraphicsContext.restoreGraphicsState()
    }
    private func medallion(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat){
        disk(x,y,r,menuBlue,ivory,2.6);disk(x,y,r+3,.clear,menuGold,0.9)
        let inset=NSRect(x:x-r+1,y:y-r+1,width:r*2-2,height:r*2-2)
        // A menu hotspot is also a local portrait when the pack has no logo.
        if let mark=theme.recipe?.image("launcher","icon",phase){
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(ovalIn:inset).addClip()
            image(mark,inset,cover:true)
            NSGraphicsContext.restoreGraphicsState()
        }else if let zone=theme.skin.targets?.first(where:{$0.item == .sceneMenu}){
            let picture=theme.picture(phase),rect=zone.area
            let d=max(rect.width*picture.size.width,rect.height*picture.size.height*0.66)
            let scale=inset.width/max(1,d)
            let w=scale*picture.size.width,h=scale*picture.size.height
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(ovalIn:inset).addClip()
            image(picture,.init(x:x-w*rect.midX,y:y-h*(rect.minY+rect.height*0.37),width:w,height:h))
            NSGraphicsContext.restoreGraphicsState()
        }else if let mark=skin.layer("mark") ?? skin.layer("grid"){
            image(mark,inset.insetBy(dx:7,dy:7))
        }else{symbol("mountain.2.fill",inset,28,ivory)}
        shard(x,y+r+2,5,menuGold)
    }

    func drawMainMenu(_ view:WorldCanvas){
        let panel=view.menuRect,x=panel.minX,inv=view.inventory
        menuBacking(view)
        let bar=NSRect(x:x,y:panel.minY,width:53,height:panel.height)
        let slate=lakeColor(0x394256).blended(withFraction:isLight ? 0.055:0.15,of:fill) ?? menuInk
        slate.setFill();bar.fill()
        let face=NSRect(x:x+53,y:panel.minY,width:397,height:216-panel.minY)
        banner(face)
        line(x+53,216,x+450,216,menuGold,2.2)
        shadow(0.65,blur:3){
            medallion(x+119,75,41)
            let edit=view.position(.profile),hover=view.highlighted == .profile
            box(edit.insetBy(dx:6,dy:7),hover ? menuGold:ivory,round:2)
            symbol("pencil",edit,16,menuInk,.bold)
            label(theme.name,.init(x:x+182,y:26,width:205,height:40),22,ivory,.bold,.left,title:true,kern:0.65)
            let sub=phase.title+(view.phaseOverride == nil ? "   ·   自动换景":"   ·   预览")
            symbol(phase.icon,.init(x:x+179,y:71,width:22,height:24),14,menuGold)
            label(sub,.init(x:x+208,y:70,width:214,height:25),14,ivory,.medium,.left)
            let count=inv.apps.lazy.filter{$0.isRunning}.count
            label("应用图鉴",.init(x:x+181,y:107,width:147,height:24),15,ivory,.bold,.left)
            label("\(inv.apps.count)",.init(x:x+333,y:107,width:90,height:24),17,ivory,.bold,.right)
            line(x+183,138,x+422,138,ivory.withAlphaComponent(0.30))
            label("运行中",.init(x:x+181,y:144,width:144,height:22),13,ivory,.semibold,.left)
            label("\(count)",.init(x:x+341,y:144,width:82,height:22),14,ivory,.semibold,.right)
            label("快捷轮盘",.init(x:x+181,y:174,width:139,height:22),13,ivory,.semibold,.left)
            for i in 0..<WorldInventory.slots{
                let r=NSRect(x:x+307+CGFloat(i)*14.8,y:182,width:12,height:5)
                box(r,inv.app(at:i)==nil ? ivory.withAlphaComponent(0.34):lakeColor(0x8DF1D7),round:1)
            }
            let card=NSRect(x:x+75,y:137,width:89,height:24)
            box(card,skyInk.withAlphaComponent(0.44),ivory.withAlphaComponent(0.33),round:12)
            label("快捷位  \(inv.favoritesIDs.count)/8",card,12,ivory,.semibold,kern:0.6)
        }
        for entry in view.narrowRail {
            let r=view.position(entry.hit),hot=view.highlighted==entry.hit
            if entry.hit == .scene {
                disk(r.midX,r.midY,16,hot ? menuGold:ivory)
                disk(r.midX,r.midY,13,.clear,slate.withAlphaComponent(0.33))
                symbol(entry.icon,r,13,slate,.bold)
            }else{
                if hot{disk(r.midX,r.midY,19,ivory.withAlphaComponent(0.2))}
                symbol(entry.icon,r,21,hot ? ivory:menuGold,.semibold)
            }
        }
        line(x+51,panel.minY,x+51,panel.maxY,menuGold.withAlphaComponent(0.25))
        for entry in view.menuEntries {
            let r=view.position(entry.hit),hot=view.highlighted==entry.hit
            let tile=r.insetBy(dx:1.2,dy:1.2)
            let isSlot:Bool
            if case .quick=entry.hit {isSlot=true}else{isSlot=false}
            let shade=slate.blended(withFraction:hot ? 0.11:isSlot ? 0.01:0.04,of:ivory) ?? slate
            box(tile,shade,hot ? menuGold:slate.withAlphaComponent(0.4),width:hot ? 2:0.6,round:1.6)
            if hot{box(tile.insetBy(dx:3,dy:3),.clear,ivory.withAlphaComponent(0.84),round:1)}
            let icon=NSRect(x:r.midX-19,y:r.minY+9,width:38,height:38)
            if case .quick(let slot)=entry.hit{
                if let app=inv.app(at:slot) {item(app,in:icon,view:view)}
                else{symbol("plus",icon,19,ivory.withAlphaComponent(0.67))}
                label("\(slot+1)",.init(x:r.minX+5,y:r.minY+3,width:12,height:17),10.5,menuGold,.bold)
            }else{
                drawMenuGlyph(entry,in:icon,ink:hot ? menuGold:menuPaper,slate:shade)
            }
            label(entry.title,.init(x:r.minX+4,y:r.maxY-29,width:r.width-8,height:22),isSlot ? 12:13.3,hot ? menuGold:menuPaper,.semibold)
        }
        line(x+69,508,x+192,508,menuInk.withAlphaComponent(0.23))
        line(x+311,508,x+433,508,menuInk.withAlphaComponent(0.23))
        label("快捷应用",.init(x:x+192,y:494,width:119,height:27),14,menuInk,.bold,title:true,kern:1)
        label("Esc  收起菜单      ·      ⌘W  回到桌面",.init(x:x+57,y:732,width:387,height:33),12,menuInk.withAlphaComponent(0.84))
    }
    private func drawMenuGlyph(_ entry:WorldMenuEntry,in r:NSRect,ink:NSColor,slate:NSColor){
        let x=r.midX,y=r.midY
        switch entry.hit{
        case .group(.live):
            disk(x,y,14,.clear,ink,2)
            arc(x,y,17,208,331,ink)
            symbol("play.fill",r.offsetBy(dx:1,dy:0),12,ink,.bold)
        case .wheel,.editWheel:
            for i in 0..<8 {
                let a=CGFloat(i)*(.pi/4)
                jewel(x+sin(a)*14,y+cos(a)*14,3.5,ink)
            }
            disk(x,y,11,.clear,ink)
            if entry.hit == .editWheel{symbol("pencil",r,13,ink,.bold)}
            else{shard(x,y,8,ink)}
        case .group(.favorite):
            arc(x,y,15,20,160,ink,1.7)
            symbol("star.fill",r.offsetBy(dx:0,dy:-3),20,ink,.bold)
            shard(x-14,y-12,4,ink);shard(x+14,y-12,4,ink)
        case .book:
            let cover=r.insetBy(dx:6,dy:4)
            box(cover,ink,round:3)
            line(x-9,y-12,x-9,y+12,slate,1.1)
            line(x-8,y+11,x+11,y+11,slate,1)
            shard(x+2,y-2,8,slate)
        case .search:
            symbol(entry.icon,r,24,ink,.bold)
            shard(x-3,y-3,5,ink)
        default:symbol(entry.icon,r,26,ink,.semibold)
        }
    }

    func drawSceneSettings(_ view:WorldCanvas){
        let panel=view.menuRect,x=panel.minX+25,w=400 as CGFloat
        let ink=menuInk,hair=menuInk.withAlphaComponent(0.18)
        menuBacking(view)
        banner(.init(x:panel.minX,y:panel.minY,width:panel.width,height:130-panel.minY))
        label("场景设置",.init(x:x,y:28,width:268,height:42),25,ivory,.bold,.left,title:true)
        label(theme.name,.init(x:x,y:73,width:342,height:30),15,menuGold,.semibold,.left)
        let back=view.position(.back)
        disk(back.midX,back.midY,15,view.highlighted == .back ? menuGold:ivory)
        symbol("arrow.uturn.backward",back,14,ink,.bold)
        let sample=NSRect(x:x+23,y:155,width:354,height:222)
        image(theme.picture(phase),sample,cover:true)
        let multiplier=view.inventory.hudSize.factor
        let d=CGFloat(22)*multiplier
        disk(sample.minX+d+9,sample.minY+d+9,d,ink.withAlphaComponent(0.75),ivory,1.1)
        symbol("location.north.fill",.init(x:sample.minX+9,y:sample.minY+9,width:d*2,height:d*2),d*0.8,menuGold)
        for i in 0..<4{
            let radius=9*multiplier,cx=sample.maxX-12-radius,cy=sample.midY+CGFloat(i*22-33)*multiplier
            disk(cx,cy,radius,ink,ivory)
            if let a=view.inventory.app(at:i){
                item(a,in:.init(x:cx-radius+1,y:cy-radius+1,width:2*radius-2,height:2*radius-2),view:view)
            }
        }
        label("只在这台 Mac 上为当前主题保存",.init(x:x+25,y:381,width:350,height:34),13,ink.withAlphaComponent(0.74))
        for (y,title) in [(CGFloat(438),"场景时段"),(CGFloat(488),"界面大小")]{
            label(title,.init(x:x+27,y:y,width:113,height:36),15,ink,.bold,.left,title:true,kern:0.5)
        }
        func option(_ hit:WorldHit,selected:Bool)->(NSRect,NSColor){
            let r=view.position(hit)
            let hot=view.highlighted==hit
            box(r,selected ? ink:hot ? menuGold.withAlphaComponent(0.62):.clear,selected ? ink:hair,round:18)
            return (r,selected ? ivory:ink)
        }
        for time in [nil]+theme.phases{
            let (r,c)=option(.phase(time),selected:time==view.phaseOverride)
            symbol(time?.icon ?? "clock.arrow.circlepath",r,15,c,.semibold)
        }
        for size in WorldHUDSize.allCases{
            let (r,c)=option(.hud(size),selected:size==view.inventory.hudSize)
            label(size.label,r,13,c,.semibold)
        }
        line(x+24,535,x+w-24,535,hair)
        for entry in view.sceneOptions{
            let r=view.position(entry.hit)
            if view.highlighted==entry.hit{box(r,menuGold.withAlphaComponent(0.30),round:5)}
            symbol(entry.icon,.init(x:r.minX+4,y:r.minY,width:22,height:r.height),14,menuBlue,.bold)
            label(entry.title,.init(x:r.minX+37,y:r.minY,width:r.width-91,height:r.height),14,ink,.medium,.left)
            let toggle=NSRect(x:r.maxX-44,y:r.midY-10,width:37,height:20)
            box(toggle,entry.on ? menuBlue:ink.withAlphaComponent(0.23),round:10)
            disk(entry.on ? toggle.maxX-10:toggle.minX+10,r.midY,7.3,entry.on ? menuGold:ivory)
        }
        line(x+24,694,x+w-24,694,hair)
        let close=view.position(.close),hot=view.highlighted == .close
        box(close,hot ? menuBlue:ink,round:23)
        symbol("rectangle.portrait.and.arrow.right",.init(x:close.minX+20,y:close.minY,width:31,height:close.height),17,menuGold)
        label("回到桌面",close,16,ivory,.bold,title:true,kern:1)
        label("⌘W",.init(x:close.maxX-65,y:close.minY,width:50,height:close.height),12.5,menuGold,.semibold)
        label("Esc  返回主菜单",.init(x:x,y:767,width:w,height:26),12,ink.withAlphaComponent(0.72))
    }
}
