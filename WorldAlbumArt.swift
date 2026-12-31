import AppKit
import CoreImage

// A single small, softened copy is reused while moving between items. The
// desktop image itself stays full resolution. Never sample other windows.
final class WorldAlbumBackground {
    private static let context=CIContext(options:[.cacheIntermediates:false])
    private var source:NSImage?
    private var result:NSImage?
    func image(_ picture:NSImage)->NSImage {
        if source === picture,let result{return result}
        guard let cg=picture.cgImage(forProposedRect:nil,context:nil,hints:nil) else{return picture}
        let factor=min(1,432/CGFloat(max(cg.width,cg.height)))
        let width=max(1,Int(CGFloat(cg.width)*factor)),height=max(1,Int(CGFloat(cg.height)*factor))
        guard let buffer=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:0,
            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return picture}
        buffer.interpolationQuality = .high
        buffer.draw(cg,in:CGRect(x:0,y:0,width:width,height:height))
        guard let small=buffer.makeImage() else{return picture}
        let input=CIImage(cgImage:small)
        let soft=input.clampedToExtent().applyingFilter("CIGaussianBlur",parameters:[kCIInputRadiusKey:4.8])
        guard let cgResult=Self.context.createCGImage(soft,from:input.extent) else{return picture}
        let image=NSImage(cgImage:cgResult,size:picture.size)
        result=image;source=picture
        return image
    }
}

extension WorldPaint {
    private var albumSlate:NSColor {lakeColor(0x373D4D)}
    private var parchment:NSColor {lakeColor(0xEDE6D6)}
    // The colour groups encode real locations, never a made-up app rating.
    private func itemTones(_ app:LakeApp,_ slot:Int?)->(top:NSColor,base:NSColor){
        let pair:(Int,Int)
        if let slot {pair=slot<4 ? (0x9A5C31,0xD39752):(0x695180,0xA27BC8)}
        else if app.pinned{pair=(0x425778,0x548DC1)}
        else if app.isRunning{pair=(0x356864,0x529782)}
        else{pair=(0x515968,0x848FA0)}
        return (lakeColor(pair.0),lakeColor(pair.1))
    }
    private func albumTile(_ view:WorldCanvas,_ app:LakeApp,_ i:Int){
        let r=view.position(.app(i)),inv=view.inventory
        let chosen=inv.selectedID==app.id
        let active=view.highlighted == .app(i)
        let slot=inv.slot(of:app.id),tones=itemTones(app,slot)
        let p=path(r,4)
        if chosen {
            let border=path(r.insetBy(dx:-2.2,dy:-2.2),6)
            lakeShadow(6,0,ivory.withAlphaComponent(0.65)){lakeStroke(border,ivory,2.4)}
        }
        parchment.setFill();p.fill()
        let field=NSRect(x:r.minX,y:r.minY,width:r.width,height:r.height-21)
        NSGraphicsContext.saveGraphicsState()
        p.addClip()
        // One folded corner reveals the paper underneath the drawing.
        let cut=NSBezierPath()
        cut.move(to:.init(x:r.minX,y:r.minY))
        cut.line(to:.init(x:r.maxX,y:r.minY))
        cut.line(to:.init(x:r.maxX,y:field.maxY-18))
        cut.curve(to:.init(x:r.maxX-19,y:field.maxY),
                  controlPoint1:.init(x:r.maxX,y:field.maxY-6),controlPoint2:.init(x:r.maxX-8,y:field.maxY))
        cut.line(to:.init(x:r.minX,y:field.maxY));cut.close()
        NSGradient(starting:tones.top,ending:tones.base)?.draw(in:cut,angle:65)
        if active{ivory.withAlphaComponent(0.10).setFill();cut.fill()}
        NSGraphicsContext.restoreGraphicsState()
        let d=min(r.width-10,field.height-6)
        item(app,in:.init(x:r.midX-d/2,y:field.midY-d/2,width:d,height:d),view:view)
        if let slot {
            let ribbon=NSRect(x:r.minX+4,y:r.minY,width:15,height:17)
            box(ribbon,albumSlate.withAlphaComponent(0.88),round:1.8)
            label(String(slot+1),ribbon,11.5,ivory,.bold)
            shadow(0.67,blur:2){
                symbol("star.fill",.init(x:r.midX-9,y:field.maxY-12,width:18,height:16),13,lakeColor(0xFFDB77))
            }
        }
        if app.isRunning{
            disk(r.maxX-7,r.minY+7,3.2,lakeColor(0xABF3BA),albumSlate,0.9)
        }
        let foot=NSRect(x:r.minX+3,y:field.maxY,width:r.width-6,height:21)
        let w=(app.title as NSString).size(withAttributes:[.font:font(12.5,.semibold)]).width
        label(app.title,foot,w>foot.width ? 11.2:12.5,albumSlate,.semibold)
    }

    private func albumDetail(_ view:WorldCanvas){
        let plate=WorldAlbum.paper,inv=view.inventory,ink=albumSlate
        guard let app=inv.selected else{
            shadow{
                satchel(in:.init(x:plate.minX,y:226,width:plate.width,height:66),size:54,ink:parchment)
                label(inv.query.isEmpty ? "这个分类还没有应用":"没有找到这个应用",
                      .init(x:plate.minX,y:299,width:plate.width,height:36),18,ivory,.semibold)
                label(inv.query.isEmpty ? "在顶部选择全部应用":"按 Esc 清空搜索",
                      .init(x:plate.minX,y:341,width:plate.width,height:24),14,ivory)
            }
            return
        }
        let slot=inv.slot(of:app.id),tones=itemTones(app,slot)
        let name=NSRect(x:plate.minX,y:plate.minY,width:plate.width,height:39)
        let hero=NSRect(x:name.minX,y:name.maxY,width:name.width,height:151)
        let paper=NSRect(x:name.minX,y:hero.maxY,width:name.width,height:plate.maxY-hero.maxY)
        lakeShadow(8,-2,skyInk.withAlphaComponent(0.21)){parchment.setFill();plate.fill()}
        NSGradient(starting:tones.top,ending:tones.base)?.draw(in:hero,angle:80)
        (tones.top.blended(withFraction:0.18,of:albumSlate) ?? tones.top).setFill();name.fill()
        let x=plate.minX+18
        label(app.title,name.insetBy(dx:17,dy:0),20,ivory,.bold,.left)
        let category=WorldGroup.category(app)
        shadow(0.45,blur:3){
            label(category.rawValue+"应用",.init(x:x,y:hero.minY+10,width:165,height:24),14,ivory,.medium,.left)
            label(app.isRunning ? "运行中":"未打开",.init(x:x,y:hero.maxY-85,width:150,height:36),23,ivory,.bold,.left)
            if let slot{
                symbol("star.fill",.init(x:x,y:hero.maxY-37,width:16,height:19),13,lakeColor(0xFFDC70))
                label("快捷位  \(slot+1)",.init(x:x+22,y:hero.maxY-40,width:115,height:25),14,ivory,.semibold,.left)
            }else{
                label(app.pinned ? "已固定到 Dock":"本机应用",.init(x:x,y:hero.maxY-40,width:159,height:25),14,ivory,.medium,.left)
            }
        }
        item(app,in:NSRect(x:hero.maxX-148,y:hero.midY-65,width:130,height:130),view:view)
        // Use the same action and status vocabulary as the actual controls.
        NSGraphicsContext.saveGraphicsState()
        paper.clip()
        for d in [CGFloat(45),57,101]{disk(paper.maxX-22,paper.maxY-28,d,.clear,menuGold.withAlphaComponent(0.18),1.4)}
        shard(paper.maxX-22,paper.maxY-28,38,menuGold.withAlphaComponent(0.12))
        NSGraphicsContext.restoreGraphicsState()
        let location:String,tip:String
        if let slot{
            location=slot<4 ? (inv.showsSideRail ? "场景和应用右侧的常用栏":"场景右侧的常用栏"):"快捷轮盘"
            tip="在场景里按 \(slot+1)，在背包里按 ⌘\(slot+1)。"
        }else{
            location="尚未加入快捷轮盘"
            tip=inv.favoritesIDs.count==WorldInventory.slots ? "轮盘已满，右键点击快捷位可移出应用。":"右键点应用或按空格加入常用。"
        }
        label(location,.init(x:x,y:paper.minY+14,width:309,height:28),15.5,ink,.semibold,.left)
        label(tip,.init(x:x,y:paper.minY+45,width:309,height:27),13.8,ink,.medium,.left)
        line(x,paper.minY+89,paper.maxX-18,paper.minY+89,ink.withAlphaComponent(0.2))
        let dock=app.pinned ? "已固定":app.isRunning ? "运行时显示":"未固定"
        label("Dock",.init(x:x,y:paper.minY+100,width:130,height:27),14,ink,.semibold,.left)
        label(dock,.init(x:x+129,y:paper.minY+100,width:177,height:27),14,ink,.medium,.right)
        let placement=NSRect(x:x,y:paper.maxY-55,width:plate.width-36,height:35)
        box(placement,ink.withAlphaComponent(0.065),ink.withAlphaComponent(0.10),round:1)
        label(slot == nil ? "空格  加入常用":"空格  移出常用",
              placement.insetBy(dx:10,dy:0),13,ink,.medium,.left)
        label("回车  打开",placement.insetBy(dx:10,dy:0),13,ink,.medium,.right)
    }
}

extension WorldPaint {
    private func albumHeader(_ view:WorldCanvas) {
        let area=view.paintBoard,inv=view.inventory
        let bar=NSRect(x:area.minX,y:area.minY,width:area.width,height:68-area.minY)
        lakeColor(0x212333,phase.dark ? 0.60:0.48).setFill();bar.fill()
        line(bar.minX,68,bar.maxX,68,ivory.withAlphaComponent(0.10))
        satchel(in:.init(x:49,y:8,width:44,height:50),size:32,ink:menuGold)
        let group:WorldGroup
        if case .group(let preview)=view.highlighted{group=preview}else{group=inv.group}
        let title=inv.query.isEmpty ? group.rawValue+(group == .live ? "":"应用"):"搜索结果"
        label("背包  /  "+title,.init(x:105,y:12,width:257,height:41),16,menuGold,.bold,.left,kern:0.45)
        for g in WorldGroup.allCases{
            let r=view.position(.group(g)),selected=g==inv.group
            let hot=view.highlighted == .group(g)
            if selected{
                disk(r.midX,r.midY,19,parchment)
                line(r.midX-19,65,r.midX+19,65,menuGold,2)
            }else if hot{disk(r.midX,r.midY,19,parchment.withAlphaComponent(0.2))}
            inventorySymbol(g,in:r,ink:selected ? albumSlate:hot ? ivory:parchment.withAlphaComponent(0.86))
        }
        let search=WorldAlbum.search
        box(search,skyInk.withAlphaComponent(0.24),parchment.withAlphaComponent(0.21),round:17)
        symbol("magnifyingglass",.init(x:search.minX+8,y:search.minY,width:21,height:search.height),14,ivory)
        if !inv.query.isEmpty{symbol("xmark.circle.fill",view.position(.clear),14,ivory)}
        let scene=view.position(.scene),close=view.position(.close)
        symbol("safari",scene,23,view.highlighted == .scene ? menuGold:parchment,.bold)
        disk(close.midX,close.midY,16,view.highlighted == .close ? menuGold:parchment)
        symbol("xmark",close,14,albumSlate,.heavy)
    }
    private func albumAction(_ view:WorldCanvas,_ hit:WorldHit,_ title:String,_ icon:String){
        let r=view.position(hit)
        guard !r.isEmpty else{return}
        let hot=view.highlighted==hit
        if hot{box(r.insetBy(dx:-2.5,dy:-2.5),.clear,ivory,width:1.4,round:25)}
        box(r,hot ? ivory:parchment,round:22)
        disk(r.minX+22,r.midY,13,albumSlate)
        symbol(icon,.init(x:r.minX+9,y:r.minY,width:26,height:r.height),12,menuGold,.bold)
        label(title,r.offsetBy(dx:9,dy:0),15.5,albumSlate,.bold,kern:0.35)
    }
    private func albumFooter(_ view:WorldCanvas) {
        let inv=view.inventory
        shadow(0.76,blur:3){
            for (hit,sym) in [(WorldHit.previousPage,"chevron.left"),(.nextPage,"chevron.right"),
                              (.previousWorld,"chevron.left"),(.nextWorld,"chevron.right")]{
                let r=view.position(hit)
                guard !r.isEmpty else{continue}
                let page=hit == .nextPage || hit == .previousPage
                symbol(sym,r,page ? 24:15,view.highlighted==hit ? menuGold:ivory,.bold)
            }
            let themeRect=view.position(.themes)
            label(theme.name,themeRect,15,view.highlighted == .themes ? menuGold:ivory,.semibold)
            for time in [nil]+theme.phases{
                let key=WorldHit.phase(time),r=view.position(key)
                if time==view.phaseOverride{disk(r.midX,r.midY,14,albumSlate.withAlphaComponent(0.67),menuGold,1)}
                symbol(time?.icon ?? "clock.arrow.circlepath",r,14,view.highlighted == key ? menuGold:ivory)
            }
            let count="\(inv.matches.count) 个应用    \(inv.page+1) / \(inv.pages)"
            label(count,.init(x:606,y:647,width:205,height:44),14,ivory,.semibold,.right)
            let scope=view.position(.scope)
            let hint=view.packageAvailable ? "主题组件  \(view.packageComponents.count)":"切换范围"
            label(hint,scope.insetBy(dx:29,dy:0),14,view.highlighted == .scope ? menuGold:ivory,.semibold,.right)
            symbol("chevron.right",NSRect(x:scope.maxX-25,y:scope.minY,width:24,height:44),12,ivory,.semibold)
        }
        line(67,699,1207,699,ivory.withAlphaComponent(0.26))
        box(.init(x:64,y:718,width:361,height:40),skyInk.withAlphaComponent(0.48),round:20)
        symbol("arrow.up.arrow.down",.init(x:79,y:718,width:22,height:40),13,menuGold,.bold)
        label("排序",.init(x:107,y:718,width:41,height:40),14,ivory,.semibold,.left)
        drawOrder(view)
        albumAction(view,.review,"选择组件","square.stack.3d.up.fill")
        albumAction(view,.apply,view.switchTitle,"desktopcomputer")
        albumAction(view,.undo,"撤销切换","arrow.uturn.backward")
        if let app=inv.selected{
            let starred=inv.slot(of:app.id) != nil
            albumAction(view,.star,starred ? "移出常用":"加入常用",starred ? "star.fill":"star")
            albumAction(view,.launch,app.isRunning ? "切换到应用":"打开应用","circle")
        }
    }
    private func albumShortcuts(_ view:WorldCanvas) {
        let inv=view.inventory
        shadow(0.76,blur:4){
            label("快捷轮盘",.init(x:861,y:484,width:170,height:34),15,ivory,.semibold,.left)
            label("\(inv.favoritesIDs.count) / 8",.init(x:1073,y:484,width:133,height:34),14,ivory,.medium,.right)
        }
        for i in 0..<WorldInventory.slots{
            let r=view.position(.quick(i)),hot=view.highlighted == .quick(i)
            let boxRect=NSRect(x:r.minX,y:r.minY,width:r.width,height:r.width)
            box(boxRect,skyInk.withAlphaComponent(hot ? 0.69:0.38),hot ? menuGold:ivory.withAlphaComponent(0.28),round:3)
            if let app=inv.app(at:i){item(app,in:boxRect.insetBy(dx:1,dy:1),view:view)}
            else{symbol("plus",boxRect,14,ivory)}
            shadow{
                label(String(i+1),r.offsetBy(dx:0,dy:25),11.5,ivory,.bold)
            }
        }
    }
    func drawAlbum(_ view:WorldCanvas){
        let area=view.paintBoard,inv=view.inventory
        albumSlate.setFill();area.fill()
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency{
            image(view.albumBackground.image(theme.picture(phase)),view.sceneImageFrame,stretch:true)
            wash(area,color:lakeColor(0x151726),from:.init(x:0,y:0),to:.init(x:0,y:750),
                 alpha:[0.74,0.54,0.30,0.51],stops:[0,0.19,0.63,1])
        }
        albumHeader(view)
        for (i,app) in inv.visible.enumerated(){albumTile(view,app,i)}
        albumDetail(view)
        albumShortcuts(view)
        albumFooter(view)
    }
}
