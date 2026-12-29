import AppKit

/// Drawn by the desktop view in its own window. No status-bar height overlay
/// or event monitor: macOS keeps the entire native menu and control center.
enum MenuTrim {
    static func height(for screen:NSScreen)->CGFloat{
        let y=max(screen.safeAreaInsets.top,screen.frame.maxY-screen.visibleFrame.maxY)
        return min(64,max(0,y))
    }
    static func rect(_ bounds:NSRect,_ top:CGFloat)->NSRect{
        let w:CGFloat=146
        return .init(x:floor(bounds.midX-w/2),y:bounds.maxY-top-25,width:w,height:25)
    }
    private static func line(_ color:NSColor,_ width:CGFloat,_ points:[NSPoint]){
        guard let start=points.first else{return}
        let p=NSBezierPath();p.move(to:start)
        for pt in points.dropFirst(){p.line(to:pt)}
        color.setStroke();p.lineWidth=width;p.stroke()
    }
    private static func polygon(_ points:[NSPoint],_ color:NSColor){
        guard let start=points.first else{return}
        let p=NSBezierPath();p.move(to:start)
        for pt in points.dropFirst(){p.line(to:pt)}
        p.close();color.setFill();p.fill()
    }
    static func draw(_ b:NSRect,top:CGFloat,skin s:Skin,backing:Bool=false,highlight:Bool=false){
        let tab=rect(b,top)
        let y=tab.maxY
        let deep=lakeColor(s.base)
        let accent=lakeColor(s.accent)
        let edge=s.tape ? 0x101113 : (s.modern ? s.base:0x29190f)
        let shade=lakeColor(edge)
        shade.setFill()
        NSRect(x:0,y:y-1,width:b.width,height:top+1).fill()
        let blend=NSGradient(colors:[shade,lakeColor(edge,0.62),lakeColor(edge,0.0)])!
        blend.draw(from:NSPoint(x:0,y:y),to:NSPoint(x:0,y:y-(s.tape ? 24:51)),options:[])
        if backing{return}
        let left=tab.minX,right=tab.maxX
        let border=lakeColor(s.accent,s.tape ? 0.98:0.50)
        func pt(_ x:CGFloat,_ dy:CGFloat)->NSPoint{.init(x:x,y:y+dy)}
        let outline=[pt(left,0),pt(left+13,-20),pt(left+18,-24),pt(right-18,-24),pt(right-13,-20),pt(right,0)]
        polygon(outline,highlight || s.tape ? accent:deep)
        line(border,s.tape ? 2:1.15,[pt(0,-0.5)]+outline+[pt(b.width,-0.5)])
        for d:CGFloat in [-1,1]{
            let x=d<0 ? left:right
            if s.tape{
                for i in 0..<6{
                    let v=x+d*CGFloat(9+i*8)
                    polygon([pt(v,-1),pt(v+d*5,-1),pt(v+d*2,-7),pt(v-d*3,-7)],i==0 ? lakeColor(s.signal):accent)
                }
            }else{
                line(accent,1.7,[pt(x+d*6,-3),pt(x+d*35,-3)])
                for i in 0..<3{
                    let t=x+d*CGFloat(40+6*i)
                    line(lakeColor(s.accent,0.78-0.16*CGFloat(i)),2,[pt(t,-3),pt(t+d*2.5,-3)])
                }
            }
        }
        let fg=s.tape || highlight ? deep:lakeColor(s.ink)
        let mark=s.tape || highlight ? deep:accent
        let text=NSAttributedString(string:s.name,attributes:[.font:NSFont.systemFont(ofSize:11.5,weight:s.tape ? .heavy:.semibold),.foregroundColor:fg])
        let width=min(76,ceil(text.size().width))
        let x=round(tab.midX-width/2)
        let z=tab.midY+1
        let x0=x-12
        if s.tape{
            lakePath(.init(x:x0-4,y:z-4,width:12,height:8),1).fill(with:mark)
            for dx:CGFloat in [-1,4]{
                accent.setFill();NSBezierPath(ovalIn:.init(x:x0+dx-1.45,y:z-1.45,width:2.9,height:2.9)).fill()
            }
        }else if s.modern{
            mark.setFill();NSBezierPath(ovalIn:.init(x:x0-2.5,y:z-3.5,width:7,height:7)).fill()
            let ring=NSBezierPath(ovalIn:.init(x:-6.2,y:-1.6,width:12.4,height:3.2))
            var tr=AffineTransform();tr.translate(x:x0+1,y:z);tr.rotate(byDegrees:25)
            ring.transform(using:tr);lakeStroke(ring,mark,1)
        }else{
            polygon([.init(x:x0-4,y:z+0.2),.init(x:x0+1,y:z+5),.init(x:x0+6,y:z+0.2),
                     .init(x:x0+5,y:z-4),.init(x:x0-3,y:z-4)],mark)
        }
        let lineBox=NSRect(x:x,y:round(z-text.size().height/2),width:width+1,height:ceil(text.size().height))
        text.draw(with:lineBox,options:.truncatesLastVisibleLine)
        let v=x+width+9
        line(mark,1.25,[.init(x:v-3,y:z+1.5),.init(x:v,y:z-1.5),.init(x:v+3,y:z+1.5)])
    }
}
private extension NSBezierPath{
    func fill(with color:NSColor){color.setFill();fill()}
}

final class ThemeTab:NSButton {
    var openMenu:(()->Void)?
    private var tracking:NSTrackingArea?
    override init(frame:NSRect){
        super.init(frame:frame)
        title="";isBordered=false
        setAccessibilityElement(true);setAccessibilityRole(.button);setAccessibilityEnabled(true)
        setAccessibilityLabel("桌面风格");toolTip="切换桌面风格"
        target=self;action=#selector(choose)
    }
    required init?(coder:NSCoder){fatalError()}
    @objc private func choose(){openMenu?()}
    override func draw(_ dirtyRect:NSRect){}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
    override func resetCursorRects(){addCursorRect(bounds,cursor:.pointingHand)}
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        if let t=tracking{removeTrackingArea(t)}
        let t=NSTrackingArea(rect:.zero,options:[.mouseEnteredAndExited,.activeAlways,.inVisibleRect],owner:self,userInfo:nil)
        addTrackingArea(t);tracking=t
    }
    override func mouseEntered(with event:NSEvent){(superview as? LakeWorld)?.tabLit=true}
    override func mouseExited(with event:NSEvent){(superview as? LakeWorld)?.tabLit=false}
}
