import AppKit
import QuartzCore

// Build real layer trees without showing a window or changing settings.
@main struct MotionTest {
    typealias Tuning = DesktopMotion.Tuning

    // Core Graphics reports a top-left origin. AppKit uses the lower left of
    // the main display, including when a second display sits to the left.
    static func testFocusTrim() {
        func row(_ rect:CGRect,owner:Int=13,layer:Int=0,alpha:Double=1)->[String:Any] {
            [kCGWindowOwnerPID as String:owner,kCGWindowLayer as String:layer,
             kCGWindowAlpha as String:alpha,kCGWindowNumber as String:129,
             kCGWindowBounds as String:rect.dictionaryRepresentation]
        }
        let main=CGRect(x:0,y:0,width:1440,height:900)
        let left=CGRect(x:-1280,y:-60,width:1280,height:960)
        func target(_ rows:[[String:Any]])->TrimAnchor? {
            TrimAnchor.locate(rows,pid:13,top:main.maxY,screens:[main,left],own:99)
        }
        let window=CGRect(x:270,y:80,width:600,height:480)
        let payload=row(window)
        precondition(target([row(main,layer:12),row(window,owner:99),payload]) ==
                     TrimAnchor(number:129,rect:CGRect(x:270,y:340,width:600,height:480)))
        precondition(target([row(window.offsetBy(dx:-1370,dy:0))])?.rect.minX == -1100)
        for first in [row(main),row(window,owner:8),row(window,alpha:0.45),
                      row(window.offsetBy(dx:-600,dy:0)),row(CGRect(x:18,y:22,width:280,height:180))] {
            precondition(target([first,payload]) == nil)
        }
        precondition(target([[:]]) == nil)
        print("PASS · focus rim geometry, multiple displays, skip dialogs, occlusion and full screen")
    }

    static func testInput() throws {
        let text = #"{"look":"auto","style":"mixed","density":1,"speed":1,"ripple":true,"glow":true}"#
        let parsed = try Tuning.parse(Data(text.utf8))
        precondition(parsed == Tuning() && parsed.night(systemDark:true) && !parsed.night(systemDark:false))
        let report = DesktopMotion.Report(enabled:false,running:false,state:"未运行")
        let data = try JSONEncoder().encode(report)
        let back = try JSONDecoder().decode(DesktopMotion.Report.self,from:data)
        precondition(back.tuning == parsed && !back.running && !back.enabled)
        for (needle, replacement) in [
            ("auto","dark"), ("mixed","unknown"), ("1,", "2.0001,"),
            (#""speed":1"#, #""speed":0.49"#), (#""density":1"#, #""density":0.249"#),
            (#""speed":1"#, #""speed":"1""#), (#""density":1"#, #""density":false"#),
            (#""glow":true"#, #""glow":1"#), (#""ripple":true,"#, ""),
            ("}", #","other":1}"#), ("}", #","look":"night"}"#), ("}", ",}")
        ] {
            let invalid = text.replacingOccurrences(of:needle,with:replacement)
            precondition((try? Tuning.parse(Data(invalid.utf8))) == nil,invalid)
        }
        print("PASS · strict preference input, defaults and stopped status")
    }

    static func testLiveReport() throws {
        var report=DesktopMotion.Report(enabled:true,running:true,state:DesktopMotion.playing.rawValue)
        report.themeID=String(repeating:"e",count:64)
        report.worldID=String(repeating:"d",count:64)
        report.revision=UUID().uuidString
        report.appVersion="1.11.0"
        report.appBuild="29"
        report.dockPollHz=10
        report.gateFrames=75
        report.inventoryPage="scene"
        var raw=try JSONEncoder().encode(report)
        // A valid >1 KiB report with a future optional field must still be readable.
        raw.removeLast()
        raw.append(Data((",\"extension\":\""+String(repeating:"a",count:1024)+"\"}").utf8))
        func decode(_ data:Data)->DesktopMotion.Report?{
            DesktopMotion.Report.live(data,themeID:report.themeID,revision:report.revision)
        }
        precondition(decode(raw)?.appVersion=="1.11.0" && decode(raw)?.appBuild=="29" && decode(raw)?.dockPollHz==10)
        precondition(DesktopMotion.Report.live(raw,themeID:"other",revision:report.revision)==nil)
        precondition(DesktopMotion.Report.live(raw,themeID:report.themeID,revision:"stale")==nil)
        raw.append(Data(repeating:32,count:4096))
        precondition(decode(raw)==nil)
        report.running=false
        let stopped=try JSONEncoder().encode(report)
        precondition(decode(stopped)==nil)
        print("PASS · extended report, wrong session, stale revision, oversize and stopped host")
    }

    static func testTuning(_ scene:LakeWorld, layer:CALayer, count:Int, duration:Double) throws {
        let targets=scene.lakeTargets.map{$0.area}
        let low = Tuning(look:.night,style:.stars,density:0.25,speed:0.5,ripple:false,glow:false)
        let high = Tuning(look:.day,style:.bubbles,density:2,speed:2,ripple:true,glow:true)
        for value in [low,high] {
            let parsed=try Tuning.parse(JSONEncoder().encode(value))
            precondition(parsed == value)
            scene.tune(value,systemDark:value.look == .day)
            precondition(scene.night == (value.look == .night))
            precondition(!scene.lightActionTitle.contains("系统"))
            precondition(scene.motionReport.tuning == value)
            let particles=layer.sublayers!.filter{$0.animation(forKey:"drift") != nil}
            let expected=Int((value.density*Double(count)).rounded())
            precondition(particles.count == expected)
            precondition(particles.allSatisfy{$0.name == (value.style == .stars ? "star":"bubble")})
            let interval=particles.first!.animation(forKey:"drift")!.duration
            precondition(abs(duration/value.speed-interval)<0.0001)
            let light=layer.sublayers!.compactMap{$0.animation(forKey:"breathe")}.first
            precondition((light != nil) == (scene.hasNightLight && value.glow))
            if let light=light {precondition(abs(light.duration-4.8/value.speed)<0.0001)}
            let first=particles[0]
            scene.tune(value,systemDark:value.look != .day)
            precondition(layer.sublayers?.first === first)
            SceneAtmosphere.ripple(at:.zero,on:layer,color:scene.skin.accent,tuning:value)
            let ripple=layer.sublayers!.last?.animation(forKey:"ripple")
            precondition((ripple != nil) == value.ripple)
            if let ripple=ripple {precondition(abs(ripple.duration-0.68/value.speed)<0.0001)}
        }
        scene.motionState = .disabled
        scene.tune(low,systemDark:false)
        precondition(scene.night && (layer.sublayers?.isEmpty ?? true))
        scene.motionState = .playing
        precondition(layer.sublayers!.count == low.count(count))
        scene.tune(.init(),systemDark:true)
        precondition(scene.night && scene.lightActionTitle == "切换到系统浅色")
        scene.tune(.init(),systemDark:false)
        precondition(!scene.night && scene.lakeTargets.map{$0.area} == targets)
    }

    static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        try testInput()
        try testLiveReport()
        testFocusTrim()
        for skin in [Skin.lake, Skin.orbit] {
            Skin.current=skin
            let size=NSSize(width:1440,height:900)
            let scene=LakeWorld(size:size,picture:NSImage(size:size))
            let layer=scene.layer!.sublayers!.first{$0.name=="desktop.atmosphere"}!
            scene.motionState = .playing
            let count=layer.sublayers!.count-1
            let lamp=skin.modern ? "breathe":"glow"
            precondition(layer.sublayers!.last!.animation(forKey:lamp) != nil)
            scene.tune(Tuning(density:2,speed:2,glow:false),systemDark:false)
            precondition(layer.sublayers!.count==2*count)
            precondition(layer.sublayers!.allSatisfy{$0.animation(forKey:"spark") != nil})
            scene.tune(Tuning(style:.bubbles,glow:false),systemDark:false)
            precondition(layer.sublayers!.allSatisfy{$0.name=="bubble"})
        }
        print("PASS · built-in themes keep their original sparkle layouts and support tuning")
        func state(_ enabled: Bool = true, quiet: Bool = false, power: Bool = false,
                   heat: ProcessInfo.ThermalState = .nominal, asleep: Bool = false,
                   paused: Bool = false, visible: Bool = true) -> DesktopMotion {
            DesktopMotion.state(enabled:enabled, reduced:quiet, power:power, thermal:heat,
                                asleep:asleep, paused:paused, visible:visible)
        }
        precondition(state() == .playing && state(false) == .disabled)
        precondition(state(quiet:true) == .reduced && state(power:true) == .power)
        precondition(state(heat:.serious) == .heat && state(heat:.critical) == .heat)
        precondition(state(asleep:true) == .asleep && state(visible:false) == .covered)
        precondition(state(paused:true) == .paused)
        for file in CommandLine.arguments.dropFirst() {
            let skin=try Skin.read(URL(fileURLWithPath:file))
            Skin.current=skin
            let image=try skin.picture()
            for size in [NSSize(width:1280,height:720),NSSize(width:1470,height:956),NSSize(width:3840,height:2160)] {
                let scene=LakeWorld(size:size,picture:image)
                let layer=scene.layer!.sublayers!.first{$0.name=="desktop.atmosphere"}!
                precondition(layer.sublayers?.isEmpty ?? true)
                let targets=scene.lakeTargets.map{$0.area}
                scene.motionState = .playing
                let first=layer.sublayers!.first!
                let moving=layer.sublayers!.filter{$0.animation(forKey:"drift") != nil}
                precondition((24...46).contains(moving.count))
                for node in moving {
                    let cycle=node.animation(forKey:"drift") as! CAAnimationGroup
                    let move=cycle.animations![0] as! CAKeyframeAnimation
                    precondition(cycle.duration>4 && cycle.repeatCount.isInfinite && cycle.preferredFrameRateRange.maximum<=30)
                    precondition(move.keyPath=="position" && move.duration==cycle.duration)
                    precondition(move.path!.boundingBoxOfPath.height>size.height*0.1)
                    precondition(node.bounds.width<50 && node.contents != nil)
                }
                if scene.hasNightLight {precondition(layer.sublayers!.last!.animation(forKey:"breathe") != nil)}
                scene.motionState = .playing
                precondition(layer.sublayers!.first === first)
                scene.night=true
                precondition(layer.sublayers!.first !== first)
                precondition(scene.lakeTargets.map{$0.area} == targets)
                for reason: DesktopMotion in [.disabled, .reduced, .power, .heat, .paused, .covered, .asleep] {
                    scene.motionState=reason
                    precondition(layer.sublayers?.isEmpty ?? true)
                    scene.night.toggle()
                    precondition(layer.sublayers?.isEmpty ?? true)
                    scene.motionState = .playing
                    precondition(layer.sublayers!.count>=24)
                }
                SceneAtmosphere.ripple(at:.init(x:80,y:80),on:layer,color:skin.accent)
                precondition(layer.sublayers!.last!.animation(forKey:"ripple") != nil)
                try testTuning(scene,layer:layer,count:moving.count,duration:first.animation(forKey:"drift")!.duration)
            }
            print("PASS · density, speed, visual styles, toggles, local day/night, hotspots and energy policy ·",skin.name)
        }
    }
}
