import AppKit

// In-process only. Read live status, keep all test panels off screen, and
// dispatch the same NSButton actions as the interactive bar to a local recorder.
// No global preferences, audio writes, activation or UI automation.
@main struct HeaderTests {
    static func main() throws {
        let app=NSApplication.shared
        app.setActivationPolicy(.accessory)
        let before=app.currentSystemPresentationOptions
        let state=LiveStatus.read()
        let custom=try Skin.read(URL(fileURLWithPath:"Sixth.blockskin"))
        precondition(!NSScreen.screens.isEmpty)
        let programs=(0..<16).map{ n in
            LakeApp(id:"demo.\(n)",title:"Demo \(n)",url:Bundle.main.bundleURL,
                    isRunning:false,pinned:true,active:false)
        }
        for skin in [Skin.orbit, Skin.lake, custom]{
            Skin.current=skin
            let shelf=LakeShelf(frame:.zero)
            for width:CGFloat in [1024,1280,1470,1920]{
                let room=DockScale.available(width,system:true)
                for n:CGFloat in [16,32,42,48,52,64,72,80,96,128]{
                    shelf.configure(programs,available:room,requested:n,folded:false,system:true)
                    precondition(shelf.bounds.width<=room && shelf.cell<=n)
                    precondition(shelf.tools.count>=8)
                    for (i,item) in shelf.tools.enumerated(){
                        let slot=shelf.slot(i)
                        precondition(shelf.bounds.contains(slot))
                        precondition(shelf.index(NSPoint(x:slot.midX,y:slot.midY))==i)
                        if skin.modern,case .program=item{precondition(shelf.artSide(item)==shelf.cell)}
                    }
                    if width>=1470 && n==64{
                        precondition(shelf.tools.count==20 && shelf.bounds.size==NSSize(width:1295,height:79))
                        print("PASS",skin.name,Int(width),"16 apps, 4 controls, 85pt total height")
                    }
                }
                shelf.configure(programs,available:room,requested:52,folded:false)
                precondition(shelf.bounds.height+6==73)
            }
        }
        for skin in [Skin.orbit, Skin.lake, custom]{
            Skin.current=skin
            for screen in NSScreen.screens{
                let panel=HeaderPanel(screen:screen,data:state)
                let f=screen.frame
                if let strip=NativeEdge.layout(frame:f,visible:screen.visibleFrame,cutout:screen.safeAreaInsets.top){
                    let accent=NativeEdge(rect:strip)
                    precondition(accent.ignoresMouseEvents && !accent.canBecomeKey && !accent.canBecomeMain)
                    precondition(f.contains(strip) && !screen.visibleFrame.intersects(strip) && strip.height==3)
                    precondition(accent.frame==strip && !accent.isVisible)
                }
                precondition(!panel.isVisible && !panel.canBecomeKey && panel.hidesOnDeactivate)
                precondition(panel.frame.minX==f.minX && panel.frame.maxY==f.maxY && panel.frame.width==f.width)
                precondition(panel.frame.height>=screen.safeAreaInsets.top && panel.frame.size==panel.bar.bounds.size)
                panel.bar.checkButtons()
                guard let children=panel.bar.accessibilityChildren() as? [NSButton] else {fatalError("Missing buttons")}
                var hits=[HeaderItem]()
                panel.bar.select={key,rect,bar in
                    precondition(bar === panel.bar && rect.width>0)
                    hits.append(key)
                }
                defer{panel.bar.select=nil}
                for b in children{
                    let box=panel.convertToScreen(b.convert(b.bounds,to:nil))
                    precondition(panel.frame.contains(box))
                    if let left=screen.auxiliaryTopLeftArea,let right=screen.auxiliaryTopRightArea{
                        precondition(box.maxX<=left.maxX || box.minX>=right.minX)
                    }
                    precondition(b.accessibilityLabel()?.isEmpty==false)
                    b.performClick(nil)
                }
                precondition(hits.count==children.count && hits.contains(.home))
                if f.width>=1024{precondition(hits.contains(.battery)==(state.battery != nil))}
                print("PASS",skin.name,panel.frame,"buttons",hits.count)
            }
        }
        precondition(app.currentSystemPresentationOptions==before)
    }
}
