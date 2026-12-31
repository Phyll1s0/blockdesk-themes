import AppKit

/// SceneLayout 1. The Python reader enforces the complete public grammar
/// before writing this renderer's private recipe. Recheck the rendering and
/// interaction bounds when loading a previously saved recipe.
struct WorldLayout:Decodable {
    struct Action:Decodable {
        let id:String
        let surface,phase:String?
        let number:Int?
    }
    struct Node:Decodable {
        let type:String
        let id,role,text,label,bind,align,arrangement,icon,asset,source:String?
        let expand:Bool?
        let width,height,gap,padding,icon_size,columns:Int?
        let action:Action?
        let children:[Node]?
        var fontSize:CGFloat {role=="title" ? 19:role=="eyebrow" ? 11:role=="muted" ? 12:14}
        var iconSide:CGFloat {icon == nil ? 0:CGFloat(icon_size ?? 28)}
    }
    struct Surface:Decodable {
        let presentation,title:String
        let edge:String?
        let width,height:Int
        let style:WorldStyle?
        let root:Node
    }
    let format,entry:String
    let required:Bool?
    let surfaces:[String:Surface]

    func check(images:Set<String>)throws{
        let error=Skin.Invalid("专属布局的控件、大小或配图无效。")
        guard format=="scene.layout/1",(2...4).contains(surfaces.count),
              surfaces[entry]?.presentation=="window",
              surfaces.values.filter({$0.presentation=="edge"}).count==1 else{throw error}
        var count=0
        func walk(_ n:Node,_ depth:Int,_ edge:Bool)throws{
            count+=1
            guard count<=128,depth<=12,(0...24).contains(n.padding ?? 0),(0...24).contains(n.gap ?? 0),
                  (n.text?.count ?? 0)<=120,(n.label?.count ?? 0)<=96,
                  (16...64).contains(n.icon_size ?? 28), (2...6).contains(n.columns ?? 4),
                  (16...256).contains(n.width ?? 16),(16...256).contains(n.height ?? 16)
            else{throw error}
            for p in [n.icon,n.asset].compactMap({$0}) where !images.contains(p){throw error}
            switch n.type{
            case "column","row":
                guard let children=n.children,!children.isEmpty else{throw error}
                for child in children{try walk(child,depth+1,edge)}
            case "label","spacer","image":break
            case "search":guard !edge else{throw error}
            case "collection":guard !edge,n.source=="apps.installed" else{throw error}
            case "button":
                guard let a=n.action else{throw error}
                switch a.id{
                case "open":guard surfaces[a.surface ?? ""]?.presentation=="window" else{throw error}
                case "close":guard !edge else{throw error}
                case "preview_phase":guard WorldPhase(rawValue:a.phase ?? "") != nil else{throw error}
                case "terminal","workspace","follow_clock":break
                default:throw error
                }
            default:throw error
            }
        }
        for s in surfaces.values {
            guard ["edge","window"].contains(s.presentation),
                  (16...1920).contains(s.width),(16...1920).contains(s.height),
                  (0...40).contains(s.style?.radius ?? 0),(0...8).contains(s.style?.border ?? 0)
            else{throw error}
            try walk(s.root,1,s.presentation=="edge")
        }
    }
}

/// Geometry is recalculated in the Mac preview's safe area. System controls
/// always occupy the strip above this area, independently of the theme.
struct WorldLayoutPage {
    typealias Node=WorldLayout.Node
    struct Tile {
        let node:Node
        let rect:NSRect
        let style:WorldStyle
        var hit:WorldHit?
    }
    var cards=[(rect:NSRect,style:WorldStyle)]()
    var tiles=[Tile]()
    var collection:NSRect?
    var search:NSRect?
    var searchTitle="搜索应用"
    var columns=1
    var cells=[NSRect]()
    var opened:String?
    var valid=true
    var previewOnly=false
    var style=WorldStyle()

    func caption(_ node:Node,view:WorldCanvas)->String {
        switch node.bind{
        case "world.name":return view.theme.name
        case "world.phase":return view.phase.title
        case "clock.local":return DateFormatter.localizedString(from:Date(),dateStyle:.none,timeStyle:.short)
        case "workspace.active":return "Mac · 仅预览"
        default:return node.text ?? node.label ?? ""
        }
    }
    private func fit(_ node:Node,_ view:WorldCanvas)->NSSize {
        switch node.type{
        case "row","column":
            let row=node.type=="row",sizes=(node.children ?? []).map{fit($0,view)}
            let gap=CGFloat(max(0,sizes.count-1)*(node.gap ?? 0)),inset=CGFloat((node.padding ?? 0)*2)
            let axis=sizes.reduce(CGFloat(0)){$0+(row ? $1.width:$1.height)}+gap
            let cross=sizes.map{row ? $0.height:$0.width}.max() ?? 0
            return NSSize(width:(row ? axis:cross)+inset,height:(row ? cross:axis)+inset)
        case "button":
            let side=node.iconSide
            let width=node.label ?? ""
            let w=(width as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:14,weight:.semibold)]).width
            return .init(width:max(33,ceil(w)+22+(side>0 ? side+7:0)),height:max(34,side+14))
        case "label":
            let caption=caption(node,view:view)
            let width=(caption as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:node.fontSize,weight:.semibold)]).width+CGFloat(caption.count)
            return .init(width:min(640,ceil(width)+8),height:node.fontSize+7)
        case "image":return .init(width:CGFloat(node.width ?? 16),height:CGFloat(node.height ?? 16))
        case "search":return .init(width:170,height:40)
        case "collection":return .init(width:224,height:118)
        default:return .zero
        }
    }
    private mutating func place(_ node:Node,in rect:NSRect,style:WorldStyle,view:WorldCanvas){
        let row=node.type=="row"
        let r=rect
        if row || node.type=="column" {
            if node.role=="surface" {tiles.append(Tile(node:node,rect:r,style:style))}
            let children=node.children ?? []
            let sizes=children.map{fit($0,view)}
            let p=CGFloat(node.padding ?? 0),g=CGFloat(node.gap ?? 0)
            guard r.width>2*p,r.height>2*p else{valid=false;return}
            let box=r.insetBy(dx:p,dy:p)
            let extent=(row ? box.width:box.height)-CGFloat(max(0,children.count-1))*g
            guard extent>0 else{valid=false;return}
            let along=sizes.map{row ? $0.width:$0.height}
            let total=along.reduce(0,+)
            let flexible=children.filter{$0.expand==true}.count
            let extra=max(0,extent-total)/CGFloat(max(1,flexible))
            let k=min(1,extent/max(1,total))
            var origin=row ? box.minX:box.minY
            for (i,child) in children.enumerated(){
                let length=along[i]*k+(child.expand==true ? extra:0)
                let available=row ? box.height:box.width
                let natural=row ? sizes[i].height:sizes[i].width
                let align=child.align ?? (row ? "center":"fill")
                let size=align=="fill" ? available:min(available,natural)
                let offset=(available-size)*(align=="end" ? 1:align=="center" ? 0.5:0)
                let childRect=row ? NSRect(x:origin,y:box.minY+offset,width:length,height:size)
                                  : NSRect(x:box.minX+offset,y:origin,width:size,height:length)
                if child.type != "spacer" {place(child,in:childRect,style:style,view:view)}
                origin+=length+g
            }
            return
        }
        var tile=Tile(node:node,rect:r,style:style)
        switch node.type{
        case "button":
            if node.action?.id=="workspace" {previewOnly=true}
            else if r.width<24 || r.height<22 {valid=false}
            else{tile.hit = .layoutAction(tiles.count)}
        case "search":
            if r.width<125 || r.height<31 {valid=false}
            search=r
            searchTitle=node.label ?? "搜索应用"
        case "collection":
            if r.width<132 || r.height<79 {valid=false}
            collection=r
            self.style=style
            let list=node.arrangement=="list"
            columns=list ? 1:min(node.columns ?? 4,max(1,Int(r.width/86)))
            let rows=max(1,min(14,Int((r.height-36)/(list ? 42:77))))
            let h=max(1,(r.height-36)/CGFloat(rows)),w=max(1,r.width/CGFloat(columns))
            cells=(0..<(columns*rows)).map{ i in
                NSRect(x:r.minX+CGFloat(i%columns)*w+3,y:r.minY+CGFloat(i/columns)*h+2,
                       width:max(1,w-6),height:max(1,h-4))
            }
        default:break
        }
        tiles.append(tile)
    }
    mutating func prepare(_ model:WorldLayout,view:WorldCanvas) {
        let selected=opened
        self=WorldLayoutPage()
        opened=selected
        guard let edge=model.surfaces.values.first(where:{$0.presentation=="edge"}) else{valid=false;return}
        let area=NSRect(x:26,y:88,width:1228,height:689)
        var remaining=area
        var frame=area
        let width=min(CGFloat(edge.width),area.width),height=min(CGFloat(edge.height),area.height)
        switch edge.edge {
        case "top","bottom":
            frame.size.height=height
            remaining.size.height-=height+16
            if edge.edge=="bottom"{frame.origin.y=area.maxY-height}else{remaining.origin.y+=height+16}
        case "left","right":
            frame.size.width=width
            remaining.size.width-=width+16
            if edge.edge=="right"{frame.origin.x=area.maxX-width}else{remaining.origin.x+=width+16}
        default:valid=false;return
        }
        let barStyle=edge.style ?? WorldStyle()
        cards.append((frame,barStyle))
        place(edge.root,in:frame,style:barStyle,view:view)
        if let selected,let s=model.surfaces[selected],s.presentation=="window" {
            let w=min(CGFloat(s.width),remaining.width),h=min(CGFloat(s.height),remaining.height)
            let window=NSRect(x:remaining.midX-w/2,y:remaining.midY-h/2,width:w,height:h)
            let style=s.style ?? WorldStyle()
            cards.append((window,style))
            place(s.root,in:window,style:style,view:view)
        }
        if !valid{cards=[];tiles=[];cells=[];collection=nil;search=nil}
    }
}

extension WorldCanvas {
    func layoutControls(_ set:(WorldHit,NSRect,String)->Void){
        set(.book,.init(x:26,y:22,width:157,height:46),"回到应用图鉴")
        set(.close,.init(x:1205,y:23,width:47,height:45),"关闭图鉴  ⌘W")
        if custom.opened==nil{
            set(.layoutHome,.init(x:990,y:22,width:198,height:46),"重新打开主题窗口")
        }
        for tile in custom.tiles{
            guard let hit=tile.hit,let action=tile.node.action else{continue}
            let title=action.id=="terminal" ? "打开本机终端":tile.node.label ?? ""
            set(hit,tile.rect,title)
        }
        if let bar=custom.search,!inventory.query.isEmpty{
            set(.clear,.init(x:bar.maxX-32,y:bar.midY-14,width:29,height:28),"清除搜索")
        }
        guard let area=custom.collection,!custom.cells.isEmpty else{return}
        inventory.setCapacity(custom.cells.count)
        for (i,app) in inventory.visible.enumerated() {
            set(.app(i),custom.cells[i],"打开"+app.title)
        }
        if inventory.page>0{set(.previousPage,.init(x:area.minX,y:area.maxY-32,width:39,height:31),"上一页")}
        if inventory.page+1<inventory.pages{set(.nextPage,.init(x:area.maxX-39,y:area.maxY-32,width:39,height:31),"下一页")}
    }
    func useLayoutAction(_ index:Int) {
        guard surface == .layout,custom.tiles.indices.contains(index),custom.tiles[index].hit == .layoutAction(index),
              let action=custom.tiles[index].node.action else{return}
        switch action.id {
        case "open":changeLayout(action.surface)
        case "close":changeLayout(nil)
        case "terminal":
            // No pack label, string, argument or environment is passed on.
            if let app=inventory.apps.first(where:{$0.id.caseInsensitiveCompare("com.apple.Terminal") == .orderedSame}){
                onOpen?(app)
            }else{say("这台 Mac 上未找到终端。")}
        case "follow_clock":setLight(nil)
        case "preview_phase":
            if let time=WorldPhase(rawValue:action.phase ?? ""){setLight(time)}
        default:break
        }
    }
}

extension WorldPaint {
    struct LayoutTint {
        let background,foreground,border,accent,muted,indicator,onIndicator,onAccent,secondary:NSColor
        let corner:CGFloat
        init(_ style:WorldStyle,_ skin:Skin) {
            let b=style.tint("background",skin:skin,fallback:skin.base)
            let f=style.tint("foreground",skin:skin,fallback:skin.ink)
            let a=style.tint("accent",skin:skin,fallback:skin.accent)
            let inkTone=WorldContrast.ink([f],on:b)
            let accentTone=WorldContrast.ink([a,inkTone],on:b,minimum:3)
            let readableInk=lakeColor(inkTone)
            let signal=style.tint("indicator",skin:skin,fallback:skin.signal)
            indicator=lakeColor(signal)
            onIndicator=lakeColor(WorldContrast.ink([],on:signal))
            onAccent=lakeColor(WorldContrast.ink([],on:accentTone))
            let delta=WorldContrast.ratio(inkTone,skin.surface)
            secondary=delta>=4.5 ? lakeColor(skin.surface):lakeColor(b)
            background=lakeColor(b);foreground=readableInk
            border=lakeColor(style.tint("border",skin:skin,fallback:skin.signal))
            accent=lakeColor(accentTone)
            muted=readableInk.withAlphaComponent(0.79)
            corner=style.shape=="pixel" || style.shape=="rectangle" ? 0:CGFloat(style.radius ?? 12)
        }
    }
    func drawLayout(_ v:WorldCanvas) {
        let layout=v.custom
        let shade=lakeColor(0x091424)
        wash(v.visibleBoard,color:shade,from:.init(x:0,y:0),to:.init(x:0,y:350),
             alpha:[0.83,0.46,0.19],stops:[0,0.3,1])
        for (h,title) in [(WorldHit.book,"‹  应用图鉴"),(.layoutHome,"打开主题窗口"),(.close,"关闭")] {
            let r=v.position(h)
            if r.isEmpty{continue}
            box(r,shade.withAlphaComponent(0.85),NSColor.white.withAlphaComponent(v.highlighted==h ? 1:0.5),round:22)
            if h == .close{symbol("xmark",r,18,.white,.semibold)}
            else{label(title,r,16,.white,.semibold)}
        }
        let caption=layout.previewOnly ? "布局预览  ·  Linux 工作区不可用":"布局预览"
        label(caption,.init(x:204,y:22,width:314,height:46),15,.white,.semibold,.left)
        label(theme.name,.init(x:536,y:22,width:392,height:46),18,.white,.semibold,.left)
        if !layout.valid {
            let r=NSRect(x:320,y:345,width:640,height:112)
            box(r,shade,.white,round:14)
            label("布局太密，无法安全操作。请回到应用图鉴。",r,19,.white)
            return
        }
        for (r,style) in layout.cards{
            let c=LayoutTint(style,skin)
            lakeShadow(23,-6,shade.withAlphaComponent(0.56)){
                box(r,c.background.withAlphaComponent(0.97),c.border,width:CGFloat(style.border ?? 1),round:c.corner)
            }
        }
        for tile in layout.tiles{
            let n=tile.node,r=tile.rect,c=LayoutTint(tile.style,skin)
            let color=n.role=="muted" ? c.muted:n.role=="eyebrow" || n.role=="accent" ? c.accent:c.foreground
            NSGraphicsContext.saveGraphicsState()
            defer{NSGraphicsContext.restoreGraphicsState()}
            r.clip()
            switch n.type{
            case "row","column":
                box(r,c.secondary,round:min(9,c.corner))
            case "label":
                label(layout.caption(n,view:v),r,n.fontSize,color,n.role=="title" ? .bold:.medium,
                      n.align=="center" ? .center:n.align=="end" ? .right:.left,kern:n.role=="eyebrow" ? 0.7:0)
            case "button":
                let active=tile.hit != nil && tile.hit==v.highlighted
                let unavailable=n.action?.id=="workspace"
                let chosen=(n.action?.id=="preview_phase" && n.action?.phase==v.phaseOverride?.rawValue) ||
                           (n.action?.id=="follow_clock" && v.phaseOverride==nil)
                let filled=n.role=="accent" || chosen || active
                let bg=unavailable ? c.secondary.withAlphaComponent(0.52):filled ? c.accent:c.secondary
                box(r,bg,unavailable ? nil:c.border.withAlphaComponent(active || chosen ? 1:0.45),width:chosen ? 2:1,round:min(c.corner,9))
                // Keep the system target unambiguous whatever label was authored.
                let terminal=n.action?.id=="terminal"
                let name=terminal ? "终端":n.label ?? ""
                var textRect=r.insetBy(dx:4,dy:0)
                if let key=n.icon,let img=theme.recipe?.image(resource:key) {
                    let d=min(r.height-6,n.iconSide,r.width*0.38)
                    image(img,.init(x:r.minX+7,y:r.midY-d/2,width:d,height:d),unavailable ? 0.4:1)
                    textRect.origin.x+=d+4
                    textRect.size.width-=d+4
                }
                if textRect.width>0{
                    label(name,textRect,14,unavailable ? c.foreground.withAlphaComponent(0.39):filled ? c.onAccent:color,.semibold)
                }
            case "image":if let asset=n.asset,let img=theme.recipe?.image(resource:asset) {image(img,r)}
            case "search":
                box(r,c.secondary,c.border,round:min(10,c.corner))
                symbol("magnifyingglass",.init(x:r.minX+7,y:r.minY,width:22,height:r.height),14,c.foreground)
                if !v.inventory.query.isEmpty{symbol("xmark.circle",v.position(.clear),16,c.foreground)}
            case "collection":
                let inventory=v.inventory
                for (i,app) in inventory.visible.enumerated(){
                    let cell=layout.cells[i],picked=inventory.selectedID==app.id
                    box(cell,picked ? c.indicator:c.secondary,
                        picked ? c.indicator:c.border.withAlphaComponent(0.72),
                        width:picked ? 2:1,round:min(10,c.corner))
                    let list=layout.columns==1 || cell.height<60
                    let d=max(10,list ? min(37,cell.height-6):min(58,cell.height-26))
                    let icon=NSRect(x:list ? cell.minX+11:cell.midX-d/2,y:list ? cell.midY-d/2:cell.midY-d/2-10,width:d,height:d)
                    item(app,in:icon,view:v)
                    let name=list ? NSRect(x:icon.maxX+14,y:cell.minY,width:cell.maxX-icon.maxX-34,height:cell.height):
                                    NSRect(x:cell.minX+4,y:cell.maxY-24,width:cell.width-8,height:22)
                    if name.width>0{label(app.title,name,14,picked ? c.onIndicator:c.foreground,.semibold,list ? .left:.center)}
                    if app.isRunning{jewel(cell.maxX-12,cell.minY+12,3,picked ? c.onIndicator:c.accent)}
                }
                if inventory.visible.isEmpty{label("没有搜到应用",r,16,c.foreground)}
                if inventory.page>0{symbol("chevron.left",v.position(.previousPage),14,c.foreground)}
                if inventory.page+1<inventory.pages{symbol("chevron.right",v.position(.nextPage),14,c.foreground)}
                label("\(inventory.page+1)  /  \(inventory.pages)",.init(x:r.minX+39,y:r.maxY-32,width:r.width-78,height:32),13,c.muted)
            default:break
            }
        }
    }
}
