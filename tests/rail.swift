import AppKit

// Opt-in integration check for a logged-in Mac. A sample panel briefly appears
// on each screen. No input events are sent, no apps are launched or switched.
@main struct RailTest {
    static func main(){
        NSApplication.shared.setActivationPolicy(.accessory)
        func pulse(_ secs:TimeInterval) {RunLoop.main.run(until:Date(timeIntervalSinceNow:secs))}
        for skin in [Skin.orbit,Skin.lake]{
            Skin.current=skin
            for screen in NSScreen.screens {
                let f=screen.frame,rail=WorkRail(screen:screen)
                rail.refresh([],screen:screen,size:52,active:false,cabinet:false)
                let edge=CGPoint(x:f.midX,y:f.minY),away=CGPoint(x:f.midX,y:f.minY+240)
                rail.dismiss();rail.poll(away,9)
                rail.poll(edge,10);rail.poll(edge,10.1)
                pulse(0.22)
                precondition(rail.window.isVisible && rail.window.alphaValue>0.99)
                precondition(f.contains(rail.rect) && rail.rect.minY >= f.minY+6)
                precondition(!rail.window.ignoresMouseEvents && rail.shelf.bounds.size==rail.rect.size)
                rail.poll(away,11);rail.poll(away,11.3)
                pulse(0.18)
                precondition(!rail.window.isVisible && rail.window.ignoresMouseEvents)
                print("PASS",skin.name,rail.rect,"hidden after exit")
            }
        }
    }
}
