import AppKit

// Offscreen artwork, safe-area geometry and controls. Do not activate the desktop
// or write system preferences when running this test.
@main struct HeaderTests {
    static func main() throws {
        let app=NSApplication.shared
        app.setActivationPolicy(.accessory)
        let before=app.currentSystemPresentationOptions
        let custom=try Skin.read(URL(fileURLWithPath:"macos/Resources/Sixth.blockskin"))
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
                // 20 slots at 52 pt exceed the available width on a 1024 pt screen.
                // Preserve all 16 apps and four controls by compressing each slot.
                precondition(shelf.tools.count == 20 && shelf.bounds.width <= room)
                precondition(shelf.cell == (width == 1024 ? 47 : 52))
                precondition(shelf.bounds.height + 6 == (width == 1024 ? 66 : 73))
            }
        }
        for skin in [Skin.orbit,Skin.lake,custom]{
            let icon=NativeMark.badge(skin)
            precondition(icon.size==NSSize(width:18,height:18) && !icon.isTemplate)
        }
        for screen in NSScreen.screens{
            let gap=MenuTrim.height(for:screen)
            precondition(gap>=screen.safeAreaInsets.top && gap>=screen.frame.maxY-screen.visibleFrame.maxY)
        }
        let b=NSRect(x:0,y:0,width:960,height:140)
        let source=URL(fileURLWithPath:"examples/fontaine/bars")
        var art=custom
        for slot in ["top","top-dark","mark","mark-dark"]{
            let png=source.appendingPathComponent("bar-"+slot+".png")
            art.barImages[slot]=NSImage(contentsOf:png)!
        }
        let eyes=[(0,0,24,24),(0,25,24,25),(32,0,24,32),(32,38,25,38),(38,64,38,64),(76,0,25,76)]
        for (cutout,visible,thickness,expected) in eyes{
            let h=MenuTrim.inset(cutout:CGFloat(cutout),visibleGap:CGFloat(visible),thickness:CGFloat(thickness))
            precondition(h==CGFloat(expected))
            let rect=HeaderArt.ornamentRect(b,menuHeight:h)
            precondition(rect.maxY==b.maxY-h && rect.height>0)
            for dark in [false,true]{
                art.barNight=dark
                let data=try artData(size:b.size){HeaderArt.ornament(in:b,menuHeight:h,skin:art)}
                let result=NSBitmapImageRep(data:data)!
                var inside:CGFloat=0,outside:CGFloat=0
                for y in 0..<result.pixelsHigh{
                    for x in stride(from:0,to:result.pixelsWide,by:5){
                        let value=result.colorAt(x:x,y:y)!.alphaComponent
                        // PNG rows run from the top of the bitmap.
                        if y<expected || y>=expected+Int(rect.height){outside=max(outside,value)}
                        else{inside=max(inside,value)}
                    }
                }
                precondition(outside==0 && inside>0.04 && inside<0.55,"Unexpected alpha \(inside) / \(outside) at inset \(h)")
            }
        }
        let opaque=NSImage(size:NSSize(width:128,height:32),flipped:false){r in
            NSColor.black.setFill();r.fill();return true
        }
        art.barImages=["top":opaque]
        let legacy=try artData(size:b.size){HeaderArt.ornament(in:b,menuHeight:32,skin:art)}
        let bitmap=NSBitmapImageRep(data:legacy)!
        let peak=(0..<bitmap.pixelsHigh).map{bitmap.colorAt(x:300,y:$0)!.alphaComponent}.max()!
        precondition(peak>0 && peak<=0.15)
        print("PASS · both artwork variants, 6 menu insets, no overlap, faint legacy banner")
        precondition(app.currentSystemPresentationOptions==before)
    }
}
