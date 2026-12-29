import AppKit
import SwiftUI

enum StudioTab:String,CaseIterable {case motion="动效",zones="热点",colors="外观"}

struct StudioCanvas:NSViewRepresentable {
    let art:DesktopArt
    let design:SceneDesign
    let dark:Bool,editing:Bool,chrome:Bool,crop:Bool
    let selected:Int
    let select:(Int)->Void
    let begin:()->Void
    let move:(Int,SceneZone)->Void
    let finish:()->Void
    let preview:(LakeItem?)->Void
    func makeNSView(context:Context)->SceneCanvasView{SceneCanvasView(frame:.zero)}
    func updateNSView(_ view:SceneCanvasView,context:Context){view.install(self)}
    static func dismantleNSView(_ view:SceneCanvasView,coordinator:()){view.detach()}
}

final class SceneCanvasView:NSView{
    private var options:StudioCanvas?
    private let effects=CALayer()
    private var capture:(index:Int,zone:SceneZone,handle:SceneZone.Handle,start:CGPoint)?
    private var stage=CGRect.zero
    private var plate=CGRect.zero
    private var lastSize=CGSize.zero
    private var watch=[NSObjectProtocol]()
    private var focused=false
    override var acceptsFirstResponder:Bool{true}
    override var mouseDownCanMoveWindow:Bool{false}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
    override func becomeFirstResponder()->Bool{focused=true;needsDisplay=true;return true}
    override func resignFirstResponder()->Bool{focused=false;needsDisplay=true;return true}
    private var active:Bool{
        guard let o=options else{return false}
        return DesktopMotion.state(enabled:o.design.appearance.enabled,
            reduced:NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
            power:ProcessInfo.processInfo.isLowPowerModeEnabled,thermal:ProcessInfo.processInfo.thermalState,
            asleep:false,paused:false,visible:true) == .playing
    }
    func install(_ value:StudioCanvas){
        if effects.superlayer==nil{
            wantsLayer=true;layer?.addSublayer(effects);effects.masksToBounds=true
            setAccessibilityElement(true);setAccessibilityRole(.group)
            setAccessibilityLabel("桌面画布")
            let changes:[(NotificationCenter,Notification.Name)]=[
                (NSWorkspace.shared.notificationCenter,NSWorkspace.accessibilityDisplayOptionsDidChangeNotification),
                (.default,.NSProcessInfoPowerStateDidChange),(.default,ProcessInfo.thermalStateDidChangeNotification),
                (.default,NSApplication.didChangeScreenParametersNotification)]
            for (center,name) in changes {
                watch.append(center.addObserver(forName:name,object:nil,queue:.main){[weak self] _ in
                    self?.layoutArt()
                })
            }
        }
        let previous=options
        options=value
        // Dragging a regular hotspot should not restart every particle.
        let lamp=previous?.design.zones.first{$0.action == .light}
        let changed=previous?.design.appearance != value.design.appearance ||
            previous?.design.colors != value.design.colors ||
            lamp != value.design.zones.first(where:{$0.action == .light}) ||
            previous?.dark != value.dark || previous?.art.id != value.art.id || previous?.crop != value.crop
        if changed {layoutArt()}
        else {needsDisplay=true;window?.invalidateCursorRects(for:self)}
        if value.editing && value.design.zones.indices.contains(value.selected){
            let z=value.design.zones[value.selected]
            setAccessibilityHelp("选中热点 "+z.action.label+"，可用箭头移动，按住 Option 调整大小。")
        }else{setAccessibilityHelp("点击物件测试交互。不会启动应用。")}
    }
    func detach(){
        for observer in watch{
            NotificationCenter.default.removeObserver(observer)
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        watch.removeAll();options=nil;effects.sublayers=nil
    }
    deinit{detach()}
    override func layout(){
        super.layout()
        if bounds.size != lastSize {layoutArt()}
    }
    // Stage: the visible monitor. Plate: the underlying art, left-aligned and
    // vertically centered in exactly the same way as the live desktop.
    private func layoutArt(){
        guard let o=options,bounds.width>0,bounds.height>0 else{return}
        lastSize=bounds.size
        let source=o.art.skin.scene=="orbit" ? CGSize(width:1672,height:941):o.art.skin.scene=="lake" ? CGSize(width:1585,height:992):o.art.day.size
        let target=o.crop ? (NSScreen.screens.first?.frame.size ?? source):source
        let k=min(bounds.width/target.width,bounds.height/target.height)
        stage=CGRect(x:bounds.midX-target.width*k/2,y:bounds.midY-target.height*k/2,width:target.width*k,height:target.height*k)
        let viewport=SceneViewport(image:source,screen:target,orbit:o.crop && o.art.skin.scene=="orbit")
        let p=viewport.plate
        plate=CGRect(x:stage.minX+p.minX*k,y:stage.minY+p.minY*k,width:p.width*k,height:p.height*k)
        needsDisplay=true
        window?.invalidateCursorRects(for:self)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer{CATransaction.commit()}
        effects.frame=stage;effects.sublayers=nil
        guard active else{return}
        let lamp=o.design.zones.first(where:{$0.action == .light}).map{region($0).offsetBy(dx:-stage.minX,dy:-stage.minY)}
        SceneAtmosphere.install(on:effects,skin:o.design.rendering(o.art.skin),night:o.dark,light:lamp,tuning:o.design.appearance.tuning)
    }
    func region(_ zone:SceneZone)->CGRect{
        .init(x:plate.minX+zone.x*plate.width,y:plate.maxY-(zone.y+zone.h)*plate.height,
              width:zone.w*plate.width,height:zone.h*plate.height)
    }
    private func corners(_ r:CGRect)->[(SceneZone.Handle,CGPoint)]{
        [(.nw,.init(x:r.minX,y:r.maxY)),(.ne,.init(x:r.maxX,y:r.maxY)),
         (.sw,.init(x:r.minX,y:r.minY)),(.se,.init(x:r.maxX,y:r.minY))]
    }
    private func marker(_ p:CGPoint,_ d:CGFloat)->CGRect{
        CGRect(x:p.x-d/2,y:p.y-d/2,width:d,height:d)
    }
    private func hit(_ point:CGPoint,options o:StudioCanvas)->(Int,SceneZone.Handle)?{
        guard stage.insetBy(dx:-5,dy:-5).contains(point) else{return nil}
        if o.editing && o.design.zones.indices.contains(o.selected) {
            let r=region(o.design.zones[o.selected])
            let touches=corners(r).filter{marker($0.1,15).contains(point)}
            if let target=touches.min(by:{a,b in
                hypot(a.1.x-point.x,a.1.y-point.y)<hypot(b.1.x-point.x,b.1.y-point.y)
            }){return (o.selected,target.0)}
        }
        guard stage.contains(point) else{return nil}
        if let i=o.design.zones.firstIndex(where:{region($0).contains(point)}){return(i,.move)}
        return nil
    }
    override func resetCursorRects(){
        guard let o=options else{return}
        for (i,z) in o.design.zones.enumerated(){
            let r=region(z)
            if r.intersects(stage){addCursorRect(r.intersection(stage),cursor:o.editing ? .openHand:.pointingHand)}
            if o.editing && i==o.selected{
                for (_,p) in corners(r){addCursorRect(marker(p,14),cursor:.crosshair)}
            }
        }
    }
    override func mouseDown(with event:NSEvent){
        window?.makeFirstResponder(self)
        beginPointer(at:convert(event.locationInWindow,from:nil))
    }
    func beginPointer(at point:CGPoint){
        guard let o=options else{return}
        if o.editing {
            guard let (i,h)=hit(point,options:o) else{return}
            o.select(i);o.begin()
            capture=(i,o.design.zones[i],h,point)
            needsDisplay=true
        }else if stage.contains(point){
            o.preview(hit(point,options:o).map{o.design.zones[$0.0].action})
            if active{
                SceneAtmosphere.ripple(at:CGPoint(x:point.x-stage.minX,y:point.y-stage.minY),on:effects,
                    color:o.design.colors.accent,tuning:o.design.appearance.tuning)
            }
        }
    }
    override func mouseDragged(with event:NSEvent){
        dragPointer(to:convert(event.locationInWindow,from:nil))
    }
    func dragPointer(to p:CGPoint){
        guard let o=options,let c=capture,o.editing,plate.width>0,plate.height>0 else{return}
        let delta=CGSize(width:(p.x-c.start.x)/plate.width,height:(c.start.y-p.y)/plate.height)
        o.move(c.index,c.zone.dragged(c.handle,by:delta))
    }
    override func mouseUp(with event:NSEvent){
        endPointer()
    }
    func endPointer(){
        if capture != nil{capture=nil;options?.finish();needsDisplay=true}
    }
    override func keyDown(with event:NSEvent){
        guard let o=options,o.editing,o.design.zones.indices.contains(o.selected),
              !event.modifierFlags.contains(.command),
              let (dx,dy): (CGFloat,CGFloat)=[123:(-1,0),124:(1,0),125:(0,1),126:(0,-1)][Int(event.keyCode)] else{
            super.keyDown(with:event);return
        }
        let step:CGFloat=event.modifierFlags.contains(.shift) ? 0.01:0.001
        let h:SceneZone.Handle=event.modifierFlags.contains(.option) ? .se:.move
        o.move(o.selected,o.design.zones[o.selected].dragged(h,by:CGSize(width:dx*step,height:dy*step)))
    }
    override func draw(_ rect:NSRect){
        guard let o=options,stage.width>0 else{return}
        lakeColor(0x060b13).setFill();bounds.fill()
        NSGraphicsContext.saveGraphicsState()
        defer{NSGraphicsContext.restoreGraphicsState()}
        NSBezierPath(rect:stage).addClip()
        NSGraphicsContext.current?.imageInterpolation = .high
        let image=(o.dark ? o.art.night:nil) ?? o.art.day
        if plate.height<stage.height-0.1,let ctx=NSGraphicsContext.current?.cgContext{
            for line in [plate.minY,plate.maxY]{
                ctx.saveGState();ctx.translateBy(x:0,y:line*2);ctx.scaleBy(x:1,y:-1)
                image.draw(in:plate,from:.zero,operation:.copy,fraction:1)
                ctx.restoreGState()
            }
        }
        image.draw(in:plate,from:.zero,operation:.copy,fraction:1)
        if o.art.skin.scene=="orbit" && o.design.colors.surface != Skin.orbit.surface,let ctx=NSGraphicsContext.current?.cgContext{
            ctx.saveGState();ctx.setBlendMode(.color)
            NSGradient(colors:[lakeColor(o.design.colors.surface,0.62),lakeColor(o.design.colors.signal,0.28)])?.draw(in:stage,angle:90)
            ctx.restoreGState()
        }
        if o.chrome{drawTheme(o)}
        if o.editing {
            if capture != nil {
                let grid=NSBezierPath()
                for i in 1...9{
                    let x=plate.minX+plate.width*CGFloat(i)/10,y=plate.minY+plate.height*CGFloat(i)/10
                    grid.move(to:.init(x:x,y:plate.minY));grid.line(to:.init(x:x,y:plate.maxY))
                    grid.move(to:.init(x:plate.minX,y:y));grid.line(to:.init(x:plate.maxX,y:y))
                }
                lakeStroke(grid,.white.withAlphaComponent(0.23),0.6)
            }
            let bad=o.design.conflicts
            for i in o.design.zones.indices where i != o.selected{
                zone(o.design.zones[i],number:i+1,active:false,invalid:bad.contains(i))
            }
            if o.design.zones.indices.contains(o.selected){
                zone(o.design.zones[o.selected],number:o.selected+1,active:true,invalid:bad.contains(o.selected))
            }
        }
    }
    private func zone(_ item:SceneZone,number:Int,active:Bool,invalid:Bool){
        let box=region(item)
        let tint=lakeColor(invalid ? 0xff6c70:active ? 0x64fada:0xfaffff)
        let path=NSBezierPath(roundedRect:box,xRadius:min(5,box.width*0.15),yRadius:min(5,box.height*0.15))
        tint.withAlphaComponent(active ? 0.18:0.055).setFill();path.fill()
        lakeStroke(path,NSColor.black.withAlphaComponent(0.53),active ? 3.2:2.5)
        lakeStroke(path,tint,active ? 1.9:1.15)
        if active {
            for (_,p) in corners(box) {
                let dot=NSBezierPath(roundedRect:marker(p,7.5),xRadius:1.6,yRadius:1.6)
                tint.setFill();dot.fill();lakeStroke(dot,lakeColor(0x051922),1.2)
            }
        }
        let title=active ? "\(number)  "+item.action.label:"\(number)"
        let label=NSAttributedString(string:title,attributes:[
            .font:NSFont.systemFont(ofSize:10.5,weight:.semibold),
            .foregroundColor:active ? lakeColor(0x071721):tint])
        let w=max(17,ceil(label.size().width)+10)
        let x=max(stage.minX,min(stage.maxX-w,box.midX-w/2))
        let y=active ? min(stage.maxY-17,box.maxY+5):max(stage.minY,min(stage.maxY-17,box.midY-8.5))
        let tag=CGRect(x:x,y:y,width:w,height:17)
        (active ? tint:lakeColor(0x081522,0.84)).setFill()
        NSBezierPath(roundedRect:tag,xRadius:6,yRadius:6).fill()
        label.draw(at:CGPoint(x:tag.midX-label.size().width/2,y:tag.midY-label.size().height/2))
    }
    private func drawTheme(_ o:StudioCanvas){
        let skin=o.design.rendering(o.art.skin)
        let bar=CGRect(x:stage.minX,y:stage.maxY-24,width:stage.width,height:24)
        HeaderArt.bar(bar,skin:skin)
        HeaderArt.emblem(in:CGRect(x:stage.minX+7,y:bar.minY+3,width:18,height:18),skin:skin)
        let title=NSAttributedString(string:skin.name,attributes:[
            .font:NSFont.systemFont(ofSize:10.5,weight:.semibold),.foregroundColor:lakeColor(skin.ink)])
        title.draw(at:CGPoint(x:stage.minX+31,y:bar.midY-title.size().height/2))
        guard skin.modern else{return}
        // The same vector bezel and built-in icons as LakeShelf. No personal apps.
        let rail:ThemedRail=skin.tape ? TapeRail(skin:skin):OrbitRail(skin:skin)
        let items:[DockPiece]=[.cabinet,.home,.all,.fold]
        let choice=o.design.appearance.dockSize
        let size=CGFloat(choice==0 ? 54:choice)*0.57
        let bezel=CGRect(x:stage.midX-2.2*size,y:stage.minY+10,width:4.4*size,height:size*1.27)
        rail.bezel(bezel,cell:size)
        for (i,item) in items.enumerated(){
            let cell=CGRect(x:bezel.minX+size*(0.2+CGFloat(i)),y:bezel.midY-size/2,width:size,height:size)
            rail.bay(cell,phase:0,active:i==1,divider:false)
            rail.art(item,icon:nil,in:cell.insetBy(dx:1.5,dy:1.5),phase:0)
        }
    }
}
