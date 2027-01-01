import Foundation
import CoreGraphics

/// Keep dwell, grace and hide deadlines in EdgeTrigger on the monotonic clock.
/// Slow down only once the pointer is still. No mouse monitors or extra permissions.
struct DockSampling {
    static let movingHz = 30
    static let restingHz = 10
    private var lastPoint: NSPoint?
    private var lastMovement: TimeInterval = 0

    mutating func rate(at point: NSPoint, now: TimeInterval, dragging: Bool) -> Int {
        if dragging || point != lastPoint || now < lastMovement {
            lastMovement = now
            lastPoint = point
        }
        return now - lastMovement >= 0.8 ? Self.restingHz : Self.movingHz
    }
}

/// Pure state machine, in AppKit global screen coordinates (origin at bottom left).
/// No transparent hit window or event tap. Each display has its own trigger.
struct EdgeTrigger {
    private(set) var visible=false
    private var edgeStart:Double?
    private var awayStart:Double?
    private var graceUntil=0.0
    private var inhibited=false
    private var suppressedAtHome=false
    private var home=false

    mutating func dismiss() {
        visible=false;inhibited=true;suppressedAtHome=home
        edgeStart=nil;awayStart=nil;graceUntil=0
    }
    mutating func summon(now:Double) {
        visible=true;inhibited=false;suppressedAtHome=false
        graceUntil=now+2.2;awayStart=nil
    }
    mutating func update(now:Double,point:NSPoint,screen:NSRect,bar:NSRect,
                         atHome:Bool,locked:Bool=false) -> Bool {
        let here=point.x>=screen.minX && point.x<screen.maxX && point.y>=screen.minY && point.y<screen.maxY
        let edge=here && point.y<=screen.minY+3
        if home != atHome {
            home=atHome;suppressedAtHome=false
            if !atHome {dismiss()}
        }
        if !edge {inhibited=false;edgeStart=nil}
        if atHome && !suppressedAtHome {visible=true;awayStart=nil;return true}
        if visible && locked {awayStart=nil;return true}
        if edge && !inhibited {
            if edgeStart == nil {edgeStart=now}
            if now - (edgeStart ?? now) >= 0.045 {
                visible=true;suppressedAtHome=false
            }
        }
        guard visible else{return false}
        // Leave a corridor for moving up from the display edge, including the bottom gap.
        let held=here && (edge || (point.x >= bar.minX-8 && point.x <= bar.maxX+8 && point.y <= bar.maxY+7))
        if held || now < graceUntil {awayStart=nil}
        else {
            if awayStart == nil {awayStart=now}
            if now - (awayStart ?? now) >= 0.24 {visible=false;awayStart=nil}
        }
        return visible
    }
}
