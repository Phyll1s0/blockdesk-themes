import AppKit
import QuartzCore

enum DesktopMotion: String {
    case playing = "播放中", disabled = "已关闭", reduced = "系统减少动态效果"
    case power = "低电量模式", heat = "设备过热", asleep = "屏幕休眠"
    case covered = "桌面不可见", paused = "桌面已暂停"
    static let request = Notification.Name("studio.blockdesk.workshop.motion-request")
    static let response = Notification.Name("studio.blockdesk.workshop.motion-response")
    static let changed = Notification.Name("studio.blockdesk.workshop.motion-changed")
    struct Tuning: Codable, Equatable {
        enum Look: String, Codable, CaseIterable { case auto, day, night }
        enum Style: String, Codable, CaseIterable { case mixed, stars, bubbles }
        struct Invalid: LocalizedError {
            var errorDescription: String? { "请提供完整的桌面设置。密度范围为 0.25–2，速度范围为 0.5–2。" }
        }
        var look: Look = .auto
        var style: Style = .mixed
        var density: Double = 1
        var speed: Double = 1
        var ripple = true
        var glow = true

        func night(systemDark: Bool) -> Bool {
            look == .auto ? systemDark : look == .night
        }
        func count(_ baseline: Int) -> Int {
            max(1,Int((Double(baseline)*density).rounded()))
        }
        var valid: Bool { (0.25...2).contains(density) && (0.5...2).contains(speed) }
        static func parse(_ data: Data) throws -> Self {
            // Only six scalar fields are legal. None of their allowed names or
            // values contain a colon. Also reject duplicate members, which
            // JSONDecoder would silently discard, and trailing commas.
            guard data.count <= 1024, data.filter({$0 == 58}).count == 6,
                  !String(decoding:data,as:UTF8.self).filter({!$0.isWhitespace}).hasSuffix(",}"),
                  let value = try? JSONDecoder().decode(Self.self,from:data), value.valid else {
                throw Invalid()
            }
            return value
        }
    }
    static func notify() {
        DistributedNotificationCenter.default().postNotificationName(changed,object:nil,userInfo:nil,deliverImmediately:true)
    }
    struct Report:Codable {
        var enabled:Bool
        var running:Bool
        var state:String
        var layers=0
        var sample="none"
        var tuning=Tuning()
        var themeID=""
        var worldID:String?
        var revision="default"
        var hotspotCount=0
        var dockSize=0
        var unlockGate:Bool?
        var inventoryMode,inventoryEvent,inventoryPage,worldPhase:String?
        var inventoryVisible,inventoryAway,desktopScene:Bool?
        var sceneSize:String?
        var sideRailVisible,sideRailFolded,dockMirrored:Bool?
        var sideRailCount:Int?
        var unlockEffect,switchEffect:String?
        var gateFrames,lastGateChannel:Int?
        var gateVideo:Bool?
        var gateOpeningReady:Bool?
        var gateFirstFrameMS:Int?
        // Only a running host can attest to the decoded art, as distinct
        // from how many files the importer saved.
        var barLayers,expectedBarLayers:Int?
        var barNight,topArtwork,dockArtwork:Bool?
        var headerMode:String?
        var menuBadge:Bool?
        var menuInset:Double?
        var appVersion,appBuild:String?
        var dockPollHz:Int?

        // A full report can include both the unlock diagnostics and an open inventory.
        // Reject messages for other themes or revisions before displaying their state.
        static func live(_ data:Data, themeID:String, revision:String) -> Self? {
            guard data.count<=4096, let value=try? JSONDecoder().decode(Self.self,from:data),
                  value.running, value.tuning.valid, value.themeID==themeID,
                  value.revision==revision, DesktopMotion(rawValue:value.state) != nil else{return nil}
            return value
        }
    }

    static func state(enabled: Bool, reduced: Bool, power: Bool, thermal: ProcessInfo.ThermalState,
                      asleep: Bool, paused: Bool, visible: Bool) -> DesktopMotion {
        if !enabled { return .disabled }
        if reduced { return .reduced }
        if power { return .power }
        if thermal == .serious || thermal == .critical { return .heat }
        if asleep { return .asleep }
        if paused { return .paused }
        return visible ? .playing : .covered
    }
}

// The original scene stays cached in LakeWorld. Only small, shared sprites move.
// No display link, video decoder, window enumeration or image analysis.
enum SceneAtmosphere {
    private static let cadence = CAFrameRateRange(minimum: 12, maximum: 30, preferred: 24)

    private enum Kind { case star, pearl, glow }
    private static func texture(_ kind: Kind, tint: Int) -> CGImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(data:nil, width:96, height:96, bitsPerComponent:8,
                            bytesPerRow:0, space:space, bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x:48,y:48)
        let color = lakeColor(tint)
        let colors = [color.withAlphaComponent(kind == .pearl ? 0.18:0.95).cgColor,
                      color.withAlphaComponent(0.26).cgColor,color.withAlphaComponent(0).cgColor]
        let gradient = CGGradient(colorsSpace:space, colors:colors as CFArray, locations:[0,0.44,1])!
        ctx.drawRadialGradient(gradient, startCenter:.zero, startRadius:0, endCenter:.zero,
                               endRadius:48, options:[])
        ctx.setFillColor(NSColor.white.cgColor)
        if kind == .star {
            for _ in 0..<4 {
                ctx.move(to:.zero)
                ctx.addLine(to:CGPoint(x:0,y:39))
                ctx.addQuadCurve(to:CGPoint(x:39,y:0),control:CGPoint(x:4,y:4))
                ctx.fillPath()
                ctx.rotate(by:.pi/2)
            }
        } else if kind == .pearl {
            ctx.setStrokeColor(color.withAlphaComponent(0.95).cgColor)
            ctx.setLineWidth(3)
            ctx.strokeEllipse(in:CGRect(x:-32,y:-32,width:64,height:64))
            ctx.setStrokeColor(NSColor.white.cgColor)
            ctx.setLineWidth(6); ctx.setLineCap(.round)
            ctx.addArc(center:.zero,radius:26,startAngle:1.75,endAngle:2.55,clockwise:false)
            ctx.strokePath()
            ctx.fillEllipse(in:CGRect(x:13,y:-20,width:6,height:6))
        }
        return ctx.makeImage()!
    }

    static func install(on layer: CALayer, skin: Skin, night: Bool, light: CGRect?,
                        tuning: DesktopMotion.Tuning = .init()) {
        let box = layer.bounds
        guard tuning.valid, box.width > 0, box.height > 0 else { return }
        let pearl = texture(.pearl,tint:skin.accent)
        let gold = texture(.star,tint:skin.signal)
        let mist = texture(.glow,tint:skin.accent)
        let scale = min(1.5,max(0.78,box.height / 900))
        let start = CACurrentMediaTime()
        let count = tuning.count(min(46,max(24,Int(box.width/44))))
        for i in 0..<count {
            // Low-discrepancy sequences keep the density steady on wide and narrow displays.
            func fraction(_ step: CGFloat) -> CGFloat { (CGFloat(i+1)*step).truncatingRemainder(dividingBy:1) }
            let far = i % 3 == 2
            let bubble = tuning.style == .bubbles || (tuning.style == .mixed && i % 3 == 0)
            let haze = far && tuning.style == .mixed
            let size = (far ? 8 : bubble ? 22:16) * scale * (0.7 + 0.65*fraction(0.627))
            let dot = CALayer()
            dot.name = haze ? "mist" : bubble ? "bubble" : "star"
            dot.contents = haze ? mist : bubble ? pearl : gold
            dot.bounds = CGRect(x:0,y:0,width:size,height:size)
            let x = box.width * (0.02 + 0.96*fraction(0.618034))
            let y = box.height * (0.11 + 0.55*fraction(0.41421))
            let dy = box.height * (far ? 0.11 : 0.23 + 0.065*fraction(0.727))
            let dx = scale * (10 + 32*fraction(0.235)) * (i.isMultiple(of:2) ? 1:-1)
            let path = CGMutablePath()
            path.move(to:CGPoint(x:x,y:y))
            path.addCurve(to:CGPoint(x:x+dx,y:y+dy),
                          control1:CGPoint(x:x-dx*0.65,y:y+dy*0.35),
                          control2:CGPoint(x:x+dx*1.25,y:y+dy*0.68))
            let drift = CAKeyframeAnimation(keyPath:"position")
            drift.path = path
            drift.calculationMode = .paced
            let fade = CAKeyframeAnimation(keyPath:"opacity")
            let peak:Double = (night ? 0.87:0.78) * (far ? 0.7:1)
            fade.values = [0.0,peak*0.74,peak,peak*0.46,peak,0.0]
            fade.keyTimes = [0,0.15,0.30,0.51,0.74,1]
            let sizeChange = CAKeyframeAnimation(keyPath:"transform.scale")
            sizeChange.values = bubble ? [0.65,0.9,1.03,1.11] : [0.25,1.14,0.52,1,0.35]
            let group = CAAnimationGroup()
            group.duration = ((far ? 12:7) + 5*Double(fraction(0.724))) / tuning.speed
            let components = [drift,fade,sizeChange]
            components.forEach { $0.duration = group.duration }
            group.animations = components
            group.beginTime = start - Double(fraction(0.82843))*group.duration
            group.repeatCount = .infinity
            group.preferredFrameRateRange = cadence
            dot.opacity = 0
            layer.addSublayer(dot)
            dot.add(group,forKey:"drift")
        }

        illuminate(on:layer,skin:skin,night:night,light:light,tuning:tuning)
    }

    // A light hotspot is a reliable source of local illumination, whatever the scene.
    static func illuminate(on layer: CALayer, skin: Skin, night: Bool, light: CGRect?,
                           tuning: DesktopMotion.Tuning) {
        if tuning.valid, tuning.glow, let rect = light, layer.bounds.intersects(rect) {
            let scale = min(1.5,max(0.78,layer.bounds.height / 900))
            let lamp = CALayer()
            let radius = min(105*scale,max(24,rect.width*0.66))
            lamp.contents = texture(.glow,tint:skin.signal)
            lamp.bounds = CGRect(x:0,y:0,width:2*radius,height:2*radius)
            lamp.position = CGPoint(x:rect.midX,y:rect.midY-rect.height*0.09)
            let glow = CAKeyframeAnimation(keyPath:"opacity")
            glow.values = night ? [0.21,0.54,0.4,0.6,0.21] : [0.09,0.35,0.24,0.38,0.09]
            glow.duration = 4.8 / tuning.speed
            glow.repeatCount = .infinity
            glow.preferredFrameRateRange = cadence
            layer.addSublayer(lamp)
            lamp.add(glow,forKey:"breathe")
        }
    }

    // Reuse the existing desktop click. The pulse never handles input or changes hit testing.
    static func ripple(at point: CGPoint, on layer: CALayer, color: Int,
                       tuning: DesktopMotion.Tuning = .init()) {
        guard tuning.valid, tuning.ripple else { return }
        let ring = CAShapeLayer()
        ring.position = point
        ring.path = CGPath(ellipseIn:CGRect(x:-30,y:-30,width:60,height:60),transform:nil)
        ring.fillColor = nil
        ring.strokeColor = lakeColor(color).cgColor
        ring.lineWidth = 1.4
        let expand = CABasicAnimation(keyPath:"transform.scale")
        expand.fromValue = 0.1; expand.toValue = 1.7
        let fade = CABasicAnimation(keyPath:"opacity")
        fade.fromValue = 0.94; fade.toValue = 0
        let group = CAAnimationGroup()
        group.duration = 0.68 / tuning.speed
        expand.duration = group.duration; fade.duration = group.duration
        group.animations = [expand,fade]
        group.timingFunction = CAMediaTimingFunction(name:.easeOut)
        group.preferredFrameRateRange = cadence
        ring.opacity = 0
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak ring] in ring?.removeFromSuperlayer() }
        layer.addSublayer(ring)
        ring.add(group,forKey:"ripple")
        CATransaction.commit()
    }
}
