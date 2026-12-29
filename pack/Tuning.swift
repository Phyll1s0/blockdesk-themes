import AppKit
import SwiftUI
import AVFoundation

// Use the desktop's renderer without importing its Dock or global controls.
struct Skin {
    let accent, signal:Int
    init(palette:[String:String]?=nil){
        func color(_ key:String,_ fallback:Int)->Int{
            guard let s=palette?[key],s.count==7,s.first=="#" else{return fallback}
            return Int(s.dropFirst(),radix:16) ?? fallback
        }
        accent=color("accent",0x71e9d3)
        signal=color("signal",0xffd680)
    }
}
func lakeColor(_ value:Int,_ alpha:CGFloat=1)->NSColor{
    NSColor(srgbRed:CGFloat(value>>16 & 255)/255,green:CGFloat(value>>8 & 255)/255,
            blue:CGFloat(value & 255)/255,alpha:alpha)
}

private final class TestCanvas:NSView {
    private let effects=CALayer()
    private var colors=Skin(),light:CGRect?,dark=false
    private var options=DesktopMotion.Tuning()
    private var active:Bool{
        DesktopMotion.state(enabled:true,reduced:NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
            power:ProcessInfo.processInfo.isLowPowerModeEnabled,thermal:ProcessInfo.processInfo.thermalState,
            asleep:false,paused:false,visible:true) == .playing
    }
    func set(_ art:DesktopArt,_ tuning:DesktopMotion.Tuning,_ night:Bool){
        if effects.superlayer==nil {wantsLayer=true; layer?.addSublayer(effects)}
        colors=art.colors;light=art.light;dark=night;options=tuning
        drawEffects()
    }
    override func layout(){
        super.layout()
        if effects.frame != bounds {drawEffects()}
    }
    private func drawEffects(){
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer{CATransaction.commit()}
        effects.frame=bounds
        effects.sublayers=nil
        guard active, bounds.width>0,bounds.height>0 else{return}
        let lamp=light.map{r in
            CGRect(x:r.minX*bounds.width,y:(1-r.maxY)*bounds.height,
                   width:r.width*bounds.width,height:r.height*bounds.height)
        }
        SceneAtmosphere.install(on:effects,skin:colors,night:dark,light:lamp,tuning:options)
    }
    override func mouseDown(with event:NSEvent){
        if active { SceneAtmosphere.ripple(at:convert(event.locationInWindow,from:nil),
                                          on:effects,color:colors.accent,tuning:options) }
    }
}
private struct TestSurface:NSViewRepresentable{
    let art:DesktopArt,options:DesktopMotion.Tuning,dark:Bool
    func makeNSView(context:Context)->TestCanvas{TestCanvas()}
    func updateNSView(_ view:TestCanvas,context:Context){view.set(art,options,dark)}
}

struct DesktopInspector:View {
    let art:DesktopArt,status:DesktopStatus
    @Environment(\.dismiss) private var dismiss
    @ViewState private var draft:DesktopMotion.Tuning
    @ViewState private var saving=false
    @ViewState private var message=""
    init(art:DesktopArt,status:DesktopStatus){
        self.art=art;self.status=status
        _draft=ViewState(initialValue:status.tuning)
    }
    private var dark:Bool{draft.night(systemDark:NSApp.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua)}
    private var hint:String{
        if !message.isEmpty{return message}
        if !status.running{return "设置会保存，下次启动桌面时生效。"}
        if !status.enabled{return "动态效果已关闭。应用后可在首页打开。"}
        if status.state != DesktopMotion.playing.rawValue{return "当前状态为「"+status.state+"」。恢复播放后可见。"}
        return "只调整景匣桌面，当前设置也会用于下一个主题。"
    }
    private func apply(){
        saving=true
        let selected=draft
        Task { @MainActor in
            defer{saving=false}
            do{
                let result=try await Task.detached{try DesktopStatus.command("--tune",tuning:selected)}.value
                guard result.tuning==selected else{throw Failure("桌面还没有响应，请稍后重试。")}
                dismiss()
            }catch{message=error.localizedDescription}
        }
    }
    private func slider(_ title:String,_ value:Binding<Double>,_ range:ClosedRange<Double>)->some View{
        VStack(spacing:3){
            HStack{Text(title);Spacer();Text("\(Int((value.wrappedValue*100).rounded()))%").monospacedDigit().foregroundStyle(accent)}
            Slider(value:value,in:range,step:0.05).accessibilityLabel(title)
        }
    }
    private var controls:some View{
        VStack(alignment:.leading,spacing:13){
            Text("桌面外观")
            Picker("桌面外观",selection:$draft.look){
                Text("跟随系统").tag(DesktopMotion.Tuning.Look.auto)
                Text("白天").tag(DesktopMotion.Tuning.Look.day)
                Text("夜晚").tag(DesktopMotion.Tuning.Look.night)
            }.labelsHidden()
            Text("漂浮效果")
            Picker("漂浮效果",selection:$draft.style){
                Text("混合").tag(DesktopMotion.Tuning.Style.mixed)
                Text("星光").tag(DesktopMotion.Tuning.Style.stars)
                Text("气泡").tag(DesktopMotion.Tuning.Style.bubbles)
            }.labelsHidden()
            slider("密度",$draft.density,0.25...2)
            slider("速度",$draft.speed,0.5...2)
            HStack{
                Toggle("点击涟漪",isOn:$draft.ripple)
                Spacer()
                Toggle("灯光呼吸",isOn:$draft.glow)
            }.toggleStyle(.switch).controlSize(.small)
        }.pickerStyle(.segmented).frame(width:250)
    }
    var body:some View{
        VStack(alignment:.leading,spacing:20){
            HStack(alignment:.firstTextBaseline){
                Text("调节桌面").font(.system(size:22,weight:.semibold))
                Text(art.name).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button("恢复默认"){draft = .init();message=""}.buttonStyle(.plain).foregroundStyle(accent)
            }
            HStack(alignment:.top,spacing:26){
                VStack(alignment:.leading,spacing:14){
                    Image(nsImage:(dark ? art.night:nil) ?? art.day)
                        .resizable().scaledToFill().frame(width:416,height:234).clipped()
                        .overlay(TestSurface(art:art,options:draft,dark:dark))
                        .clipShape(RoundedRectangle(cornerRadius:15))
                        .overlay(RoundedRectangle(cornerRadius:15).strokeBorder(.white.opacity(0.18)))
                    HStack(spacing:10){
                        Button("水光"){draft = .init(look:.day,style:.bubbles,density:1.35,speed:0.85)}
                        Button("星夜"){draft = .init(look:.night,style:.stars,density:1.5,speed:0.65)}
                        Spacer()
                        Text(draft.ripple ? "点一下画面试试涟漪":"点击涟漪已关闭").font(.caption).foregroundStyle(.secondary)
                    }
                    if art.night == nil {Text("这套主题的白天和夜晚共用一张底图。").font(.caption).foregroundStyle(.secondary)}
                }.frame(width:416)
                controls
            }
            Divider()
            HStack{
                Text(hint).foregroundStyle(message.isEmpty ? Color.secondary:.orange).font(.callout).fixedSize(horizontal:false,vertical:true)
                Spacer()
                Button("取消"){dismiss()}.keyboardShortcut(.cancelAction)
                Button(saving ? "应用中…":"应用",action:apply).keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }.controlSize(.large)
        }.padding(26).frame(width:744).background(ink).preferredColorScheme(.dark)
            .tint(accent).disabled(saving).interactiveDismissDisabled(saving)
    }
}

// The preview has no transport or audio controls. Keep AVKit's system
// presentation and its optional AirPlay routes out of this local player.
private final class SilentMovieView:NSView {
    let movie=AVPlayerLayer()
    override func makeBackingLayer()->CALayer {movie}
}
private struct SilentMovie:NSViewRepresentable {
    let player:AVQueuePlayer
    func makeNSView(context:Context)->SilentMovieView{
        let view=SilentMovieView()
        view.wantsLayer=true
        view.movie.videoGravity = .resizeAspect
        return view
    }
    func updateNSView(_ view:SilentMovieView,context:Context){view.movie.player=player}
    static func dismantleNSView(_ view:SilentMovieView,coordinator:()) {view.movie.player=nil}
}
struct MoviePreview:View{
    let name:String,key:String
    private struct Clip:Decodable{let movie:String}
    @Environment(\.dismiss) private var dismiss
    @ViewState private var player:AVQueuePlayer?
    @ViewState private var loop:AVPlayerLooper?
    @ViewState private var message="正在检查屏保文件…"
    var body:some View{
        VStack(spacing:16){
            HStack{
                Text(name+"  ·  屏保预览").font(.title3).bold().lineLimit(1)
                Spacer()
                if let player {
                    TimelineView(.periodic(from:.now,by:1)){_ in
                        let seconds=player.currentTime().seconds
                        if player.status == .failed || player.currentItem?.status == .failed {
                            Text("无法播放这段视频").foregroundStyle(.orange)
                        }else if seconds.isFinite {
                            Text("循环播放  " + String(format:"%02d:%02d",Int(seconds)/60,Int(seconds)%60))
                                .monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
                Button("完成"){dismiss()}.keyboardShortcut(.cancelAction)
            }
            ZStack{
                Color.black
                if let player{SilentMovie(player:player)}
                else{Text(message).foregroundStyle(.secondary).padding()}
            }.frame(width:704,height:396).clipShape(RoundedRectangle(cornerRadius:14))
            Text("这里只播放主题包里的无声视频。Mac 不会锁定，开机验证保持不变。").foregroundStyle(.secondary)
        }.padding(22).background(ink).preferredColorScheme(.dark)
        .task{
            do{
                let id=key
                let clip=try await Task.detached{try JSONDecoder().decode(Clip.self,from:run(["saver-preview",id]))}.value
                let asset=AVURLAsset(url:URL(fileURLWithPath:clip.movie))
                guard try await asset.load(.isPlayable) else{throw Failure("无法播放这段屏保视频。")}
                try Task.checkCancellation()
                let queue=AVQueuePlayer()
                queue.isMuted=true
                queue.allowsExternalPlayback=false
                loop=AVPlayerLooper(player:queue,templateItem:AVPlayerItem(asset:asset))
                player=queue
                queue.play()
            }catch{message=error.localizedDescription}
        }.onDisappear{
            player?.pause()
            loop?.disableLooping()
            player?.removeAllItems()
            player=nil;loop=nil
        }
    }
}
