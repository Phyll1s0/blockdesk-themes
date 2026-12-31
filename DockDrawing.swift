import AppKit

struct LakeApp: Equatable {
    let id: String
    let title: String
    let url: URL
    var isRunning: Bool
    var pinned: Bool
    var active: Bool
}

func lakePath(_ r:NSRect,_ cut:CGFloat) -> NSBezierPath {
    let p=NSBezierPath(), l=r.minX,h=r.maxY,b=r.minY,t=r.maxX
    p.move(to:.init(x:l+cut,y:b))
    for (x,y) in [(t-cut,b),(t,b+cut),(t,h-cut),(t-cut,h),(l+cut,h),(l,h-cut),(l,b+cut)] {
        p.line(to:.init(x:x,y:y))
    }
    p.close()
    return p
}
func lakeStroke(_ p:NSBezierPath, _ color:NSColor,_ width:CGFloat) {
    p.lineWidth=width;p.lineJoinStyle = .round;color.setStroke();p.stroke()
}
func lakeGradient(_ p:NSBezierPath, _ colors:[Int], angle:CGFloat = -90) {
    NSGradient(colors:colors.map{lakeColor($0)})?.draw(in:p,angle:angle)
}
func lakeShadow(_ blur:CGFloat,_ dy:CGFloat,_ color:NSColor,_ job:()->Void) {
    NSGraphicsContext.saveGraphicsState()
    let shadow=NSShadow()
    shadow.shadowColor=color;shadow.shadowOffset=NSSize(width:0,height:dy);shadow.shadowBlurRadius=blur;shadow.set()
    job()
    NSGraphicsContext.restoreGraphicsState()
}

// Both graphic rails share the existing slots, animation clock, and hit regions.
// Choose the renderer at construction time so icon caches remain theme-local.
protocol ThemedRail {
    func hint(_ label:String,center:NSPoint,size:CGFloat)
    func art(_ tool:DockPiece,icon:NSImage?,in r:NSRect,phase:CGFloat)
    func bezel(_ r:NSRect,cell:CGFloat)
    func bay(_ r:NSRect,phase:CGFloat,active:Bool,divider:Bool)
    func indicator(_ r:NSRect,active:Bool)
}
extension OrbitRail: ThemedRail {}
extension TapeRail: ThemedRail {}

// Never launch a user-supplied shell command. Slots represent an installed app or a built-in action.
enum DockPiece:Equatable {
    case program(LakeApp), cabinet, home, all, fold, unfold
    var id:String{
        switch self{
        case .program(let app): return app.id
        case .cabinet:return "#cabinet"
        case .home:return "#home"
        case .all:return "#all"
        case .fold:return "#fold"
        case .unfold:return "#unfold"
        }
    }
    var name:String{
        switch self{
        case .program(let app):return app.title
        case .cabinet:return "桌面文件夹"
        case .home:
            return "景匣桌面"
        case .all:return "应用图鉴"
        case .fold:return "收起工具栏"
        case .unfold:return "展开工具栏"
        }
    }
    var artifact:String?{
        if Skin.current.modern {return nil} // Keep every installed app's native artwork.
        switch id {
        case "#cabinet":return "folder"
        case "#home":return "chest"
        case "com.apple.Notes":return "book"
        case "com.apple.mail":return "mail"
        case "com.apple.systempreferences":return "gear"
        case "com.apple.Photos":return "camera"
        case "com.apple.Terminal":return "terminal"
        case "com.apple.Safari":return "compass"
        case "com.apple.clock":return "clock"
        default:return nil
        }
    }
    var running:Bool{if case .program(let a)=self{return a.isRunning};return false}
    var active:Bool{if case .program(let a)=self{return a.active};return false}
}

/// The preview and desktop share these paths. Only visual elements change,
/// launch targets and hit regions continue to belong to LakeShelf.
struct SceneRail:ThemedRail {
    let skin:Skin
    let options:SceneBars
    let inherited:ThemedRail
    let style:String
    init(_ source:Skin){
        let b=source.appearance.bars ?? SceneBars(),s=b.tinted(source)
        skin=s;options=b;style=b.dock ?? "classic"
        inherited=s.tape ? TapeRail(skin:s):OrbitRail(skin:s)
    }
    static func renderer(_ s:Skin)->ThemedRail?{
        if !s.barImages.isEmpty{return SceneRail(s)}
        if let b=s.appearance.bars,b.dock != nil || b.appIcons != nil || b.iconScale != nil || b.indicator != nil || b.opacity != nil || b.signal != nil || b.accent != nil {
            return SceneRail(s)
        }
        if s.tape{return TapeRail(skin:s)}
        if s.modern{return OrbitRail(skin:s)}
        return nil
    }
    private func rounded(_ r:NSRect,_ d:CGFloat)->NSBezierPath{
        NSBezierPath(roundedRect:r,xRadius:d,yRadius:d)
    }
    private func diamond(_ x:CGFloat,_ y:CGFloat,_ dx:CGFloat,_ dy:CGFloat)->NSBezierPath{
        let p=NSBezierPath()
        p.move(to:.init(x:x,y:y+dy));p.line(to:.init(x:x+dx,y:y))
        p.line(to:.init(x:x,y:y-dy));p.line(to:.init(x:x-dx,y:y));p.close();return p
    }
    private func shine(_ path:NSBezierPath,_ colors:[NSColor],_ angle:CGFloat = -90){
        NSGradient(colors:colors)?.draw(in:path,angle:angle)
    }
    private func veil(_ draw:()->Void){
        guard let g=NSGraphicsContext.current?.cgContext else{return}
        g.saveGState();defer{g.restoreGState()}
        g.setAlpha(CGFloat(options.opacity ?? 100)/100)
        g.beginTransparencyLayer(auxiliaryInfo:nil);draw();g.endTransparencyLayer()
    }
    func hint(_ label:String,center:NSPoint,size:CGFloat){
        inherited.hint(label,center:center,size:size)
    }
    func bezel(_ r:NSRect,cell:CGFloat){
        let s=skin,u=cell/100
        veil{
            if let artwork=s.layer("dock"){
                BarPaint.strip(artwork,in:r,cap:options.dockCap,fit:options.dockFit);return
            }
            if style=="classic"{inherited.bezel(r,cell:cell);return}
            let gems=style=="jewels",plain=style=="minimal"
            let p=gems ? lakePath(r,cell*0.31):rounded(r,plain ? cell*0.35:r.height/2)
            lakeShadow(12*u,-4*u,lakeColor(0x020611,0.58)){
                lakeColor(s.base,plain ? 0.75:0.6).setFill();p.fill()
            }
            if plain{lakeStroke(p,lakeColor(s.ink,0.2),1.1*u);return}
            if gems{
                shine(p,[lakeColor(s.signal,0.96),lakeColor(s.ink,0.97),lakeColor(s.signal,0.7),
                         lakeColor(s.surface),lakeColor(s.accent,0.95)],-55)
                let inset=lakePath(r.insetBy(dx:3.8*u,dy:3.8*u),cell*0.29)
                shine(inset,[lakeColor(s.surface),lakeColor(s.base),lakeColor(s.surface)],-80)
                lakeStroke(inset,lakeColor(s.base),1.6*u)
                lakeStroke(lakePath(r.insetBy(dx:7*u,dy:7*u),cell*0.27),lakeColor(s.signal,0.35),1.1*u)
                for x in [r.minX+10*u,r.maxX-10*u]{
                    let jewel=diamond(x,r.midY,6*u,15*u)
                    shine(jewel,[lakeColor(s.ink),lakeColor(s.accent),lakeColor(s.surface)],-65)
                    lakeStroke(jewel,lakeColor(s.signal,0.9),1.3*u)
                }
            }else{
                shine(p,[lakeColor(s.ink,0.29),lakeColor(s.accent,0.12),lakeColor(s.surface,0.34),lakeColor(s.base,0.48),lakeColor(s.accent,0.21)])
                lakeStroke(p,lakeColor(s.ink,0.49),1.6*u)
                lakeStroke(rounded(r.insetBy(dx:3*u,dy:3*u),r.height/2-3*u),lakeColor(s.accent,0.16),1*u)
                let edge=NSRect(x:r.minX+r.height*0.43,y:r.maxY-2*u,width:max(0,r.width-r.height*0.86),height:2*u)
                shine(rounded(edge,u),[lakeColor(s.ink,0),lakeColor(s.ink,0.82),lakeColor(s.ink,0.18),lakeColor(s.ink,0.63),lakeColor(s.ink,0)],0)
            }
        }
    }
    func bay(_ r:NSRect,phase:CGFloat,active:Bool,divider:Bool){
        let neutral=skin.layer("slot"),focus=active ? skin.layer("selected"):nil
        if neutral != nil || focus != nil || skin.layer("dock") != nil || skin.layer("hover") != nil{
            if let image=focus ?? neutral{BarPaint.fit(image,in:r)}
            if phase>0,let image=skin.layer("hover"){BarPaint.fit(image,in:r,alpha:phase)}
            return
        }
        if style=="classic"{veil{inherited.bay(r,phase:phase,active:active,divider:divider)};return}
        let s=skin,u=r.width/100,a=max(phase,active ? 0.76:0)
        if divider{
            let line=NSRect(x:r.minX-u,y:r.minY+r.height*0.22,width:1.6*u,height:r.height*0.56)
            shine(rounded(line,u),[lakeColor(s.ink,0),lakeColor(s.ink,0.56),lakeColor(s.ink,0)])
        }
        if style=="jewels"{
            let well=lakePath(r.insetBy(dx:3*u,dy:4*u),18*u)
            shine(well,[lakeColor(s.accent,0.08+0.3*a),lakeColor(s.base,0.4),lakeColor(s.signal,0.05+0.25*a)])
            lakeStroke(well,lakeColor(active ? s.signal:s.accent,0.20+0.63*a),1.5*u)
        }else if a>0{
            let well=rounded(r.insetBy(dx:4*u,dy:4*u),style=="glass" ? r.width/2:22*u)
            let c=active ? s.signal:s.accent
            shine(well,[lakeColor(c,0.04*a),lakeColor(c,0.15*a),lakeColor(c,0.35*a)])
            lakeStroke(well,lakeColor(c,0.37*a),1.2*u)
        }
    }
    func art(_ tool:DockPiece,icon:NSImage?,in r:NSRect,phase:CGFloat){
        if options.appIcons=="system",case .program=tool {
            if let icon{BarPaint.fit(icon,in:r)}
            return
        }
        if case .program(let app)=tool,let image=skin.layer("app."+app.id.lowercased()){
            BarPaint.fit(image,in:r);return
        }
        if let slot=Self.layer(tool),let image=skin.layer(slot){BarPaint.fit(image,in:r);return}
        if case .program=tool{
            let plate=skin.layer("plate")
            if let plate{BarPaint.fit(plate,in:r)}
            let inset=(100-CGFloat(options.iconScale ?? (plate==nil ? 100:77)))/200
            inherited.art(tool,icon:icon,in:r.insetBy(dx:r.width*inset,dy:r.height*inset),phase:phase);return
        }
        if style=="classic"{inherited.art(tool,icon:icon,in:r,phase:phase);return}
        let symbol:String
        switch tool{
        case .cabinet:symbol="folder.fill"
        case .home:symbol=style=="jewels" ? "sparkles":"moon.stars.fill"
        case .all:symbol="square.grid.2x2.fill"
        case .fold:symbol="chevron.down"
        default:symbol="chevron.up"
        }
        let u=r.width/100,s=skin
        if style != "minimal" && tool != .fold && tool != .unfold {
            let tile=r.insetBy(dx:11*u,dy:11*u)
            let p=style=="jewels" ? lakePath(tile,18*u):rounded(tile,26*u)
            shine(p,[lakeColor(s.ink,0.18),lakeColor(s.accent,0.17),lakeColor(s.surface,0.7)])
            lakeStroke(p,lakeColor(s.ink,0.4),1.4*u)
        }
        let config=NSImage.SymbolConfiguration(pointSize:r.width*0.5,weight:.semibold)
            .applying(.init(paletteColors:[lakeColor(tool == .home ? s.signal:s.ink),lakeColor(s.accent)]))
        if let image=NSImage(systemSymbolName:symbol,accessibilityDescription:nil)?.withSymbolConfiguration(config){
            let fit=min(51*u/image.size.width,51*u/image.size.height)
            let w=fit*image.size.width,h=fit*image.size.height
            image.draw(in:NSRect(x:r.midX-w/2,y:r.midY-h/2,width:w,height:h))
        }
    }
    func indicator(_ r:NSRect,active:Bool){
        if let image=(active ? skin.layer("active"):nil) ?? skin.layer("running"){
            let h=r.height*0.175
            BarPaint.fit(image,in:.init(x:r.minX+0.17*r.width,y:r.minY-h*0.41,width:r.width*0.66,height:h))
            return
        }
        var kind=options.indicator ?? "auto"
        if kind=="auto"{
            if style=="classic"{inherited.indicator(r,active:active);return}
            kind=style=="jewels" ? "diamond":style=="glass" ? "dash":"dot"
        }
        let s=skin,u=max(0.4,r.width/100),x=r.midX,y=r.minY+2*u,d:CGFloat=(active ? 4.7:3.3)*u
        let gem:NSBezierPath
        if kind=="diamond"{gem=diamond(x,y,d*1.48,d)}
        else{
            let w=kind=="dot" ? d*2:(active ? 32:16)*u,h=kind=="dot" ? d*2:4.5*u
            gem=rounded(.init(x:x-w/2,y:y-h/2,width:w,height:h),h/2)
        }
        let color=lakeColor(active ? s.signal:s.accent)
        lakeShadow(5*u,0,color){color.setFill();gem.fill()}
        lakeStroke(gem,lakeColor(s.ink,0.77),u)
    }
}

extension SceneRail{
    static func layer(_ item:DockPiece)->String?{
        switch item{
        case .home:return "home"
        case .cabinet:return "folder"
        case .fold:return "fold"
        case .unfold:return "unfold"
        case .all:return "grid"
        case .program(let app):
            switch app.id.lowercased(){
            case "com.apple.safari","com.google.chrome","org.mozilla.firefox","com.microsoft.edgemac","company.thebrowser.browser":return "browser"
            case "com.microsoft.vscode","com.vscodium","com.todesktop.230313mzl4w4u92":return "editor"
            case "com.openai.codex":return "codex"
            case "com.apple.terminal","com.googlecode.iterm2","com.mitchellh.ghostty":return "terminal"
            case "com.apple.mail":return "mail"
            case "com.apple.music","com.spotify.client":return "music"
            case "com.apple.notes":return "notes"
            case "com.apple.photos":return "photos"
            case "com.apple.systempreferences":return "settings"
            default:return nil
            }
        }
    }
}
