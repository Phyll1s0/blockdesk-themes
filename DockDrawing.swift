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
        case .cabinet:return "访达"
        case .home:
            return "景匣桌面"
        case .all:return Skin.current.tape ? "启动台" : "全部应用与设置"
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
