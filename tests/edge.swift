import Foundation
import CoreGraphics
@main struct EdgeTests {
    static func main(){
        var cadence=DockSampling()
        let outside=NSPoint(x:200,y:160)
        precondition(cadence.rate(at:outside,now:4,dragging:false)==30)
        precondition(cadence.rate(at:outside,now:4.7,dragging:false)==30)
        precondition(cadence.rate(at:outside,now:5,dragging:false)==10)
        precondition(cadence.rate(at:outside,now:5.1,dragging:true)==30)
        precondition(cadence.rate(at:outside,now:6,dragging:false)==10)
        let edge=NSPoint(x:200,y:1)
        precondition(cadence.rate(at:edge,now:6.1,dragging:false)==30)
        var trigger=EdgeTrigger()
        let display=NSRect(x:0,y:0,width:1400,height:900)
        let strip=NSRect(x:100,y:8,width:1200,height:74)
        func test(_ point:NSPoint,_ time:TimeInterval)->Bool{
            trigger.update(now:time,point:point,screen:display,bar:strip,atHome:false)
        }
        precondition(!test(edge,6.1) && !test(edge,6.13) && test(edge,6.17))
        precondition(test(outside,6.22) && !test(outside,6.5))
        print("PASS · idle, drag, pointer wake, edge dwell and timed dismissal")
        for screen in [NSRect(x:0,y:0,width:1920,height:1080),NSRect(x:-1470,y:124,width:1470,height:956)] {
            let bar=NSRect(x:screen.midX-500,y:screen.minY+6,width:1000,height:67)
            var state=EdgeTrigger()
            func sample(_ t:Double,_ y:CGFloat,_ home:Bool=false,_ hold:Bool=false,_ dx:CGFloat=0)->Bool{
                state.update(now:t,point:.init(x:screen.midX+dx,y:screen.minY+y),screen:screen,bar:bar,atHome:home,locked:hold)
            }
            precondition(sample(0,200,true))
            precondition(!sample(1,20) && !sample(2,50))
            precondition(!sample(3,1) && sample(3.08,0))
            precondition(sample(3.21,5) && sample(4,27))
            precondition(sample(5,180,false,true) && sample(6,230,false,true))
            precondition(sample(7,200) && !sample(7.3,200))
            precondition(!sample(8,0,false,false,2000) && !sample(9,0,false,false,2000))
            precondition(!sample(10,1) && sample(10.1,1))
            state.dismiss()
            precondition(!sample(11,1) && !sample(12,1))
            precondition(!sample(13,32) && !sample(14,0) && sample(14.06,0))
            precondition(sample(15,80,true) && !sample(16,0) && !sample(17,0))
            state.summon(now:18)
            precondition(sample(18,300) && sample(19.2,300) && sample(21,300) && !sample(21.5,300))
        }
        print("PASS · 2 displays, focus, dwell, travel gap, menu, out of bounds, close, keyboard")
    }
}
