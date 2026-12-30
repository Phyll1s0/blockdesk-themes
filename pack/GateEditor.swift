import AppKit
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

/// Local to one lock wallpaper, independent of the global on/off switch.
/// Loading a file, scrubbing and playing are read-only until the Save action.
struct GateEditor:View {
    let wallpaper:LockGallery.Clip
    let existing:URL?
    let changed:()->Void
    var store:GateClipStore = .shared
    @Environment(\.dismiss) private var dismiss
    @ViewState private var source:GateClipSource?
    @ViewState private var player:AVQueuePlayer?
    @ViewState private var trim:GateTrim?
    @ViewState private var busy:String?
    @ViewState private var issue:String?
    @ViewState private var picked=false
    @ViewState private var confirmReset=false
    @ViewState private var work:Task<Void,Never>?
    @ViewState private var seekID=0

    private func show(_ error:Error) {
        issue=(error as? GateClipError)?.message ?? "这段视频暂时无法使用。请检查文件和可用空间，或换一段本地录屏。"
    }
    private func select(){
        player?.pause()
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.quickTimeMovie,.mpeg4Movie,UTType(filenameExtension:"m4v") ?? .mpeg4Movie]
        panel.title="选择解锁片段"
        panel.message="选择一段自己的横向录屏。可以在下一步剪出开门的几秒，声音会自动去掉。"
        panel.prompt="选取"
        panel.canChooseDirectories=false
        panel.allowsMultipleSelection=false
        if panel.runModal() == .OK,let url=panel.url{load(url)}
    }
    private func load(_ url:URL,saved:Bool=false) {
        guard busy==nil else{return}
        issue=nil
        busy="正在读取画面"
        seekID+=1
        player?.pause()
        work=Task{@MainActor in
            defer{busy=nil}
            do{
                if saved{
                    guard try store.find(wallpaper.id)==url else{throw GateClipError("保存的片段已发生变化。")}
                }
                let next=try await GateClipSource.open(url)
                try Task.checkCancellation()
                let item=AVPlayerItem(asset:next.video)
                let queue=AVQueuePlayer()
                queue.isMuted=true
                queue.allowsExternalPlayback=false
                queue.actionAtItemEnd = .pause
                queue.insert(item,after:nil)
                source=next
                trim=next.trim
                player=queue
                picked = !saved
                seek(next.trim.start)
            }catch{if !Task.isCancelled{show(error)}}
        }
    }
    private func seek(_ seconds:Double,play:Bool=false) {
        guard let player,let trim else{return}
        player.pause()
        seekID+=1
        let token=seekID
        player.currentItem?.forwardPlaybackEndTime=play ? trim.range.end:.invalid
        let time=CMTime(seconds:seconds,preferredTimescale:60000)
        player.seek(to:time,toleranceBefore:.zero,toleranceAfter:.zero){ok in
            if ok && play{DispatchQueue.main.async{if token==seekID{player.play()}}}
        }
    }
    private func set(_ seconds:Double,position:Bool){
        guard var value=trim else{return}
        if position{value.move(to:seconds)}else{value.resize(to:seconds)}
        trim=value
        seek(position ? value.start:max(value.start,value.end-0.045))
    }
    private func save(){
        guard let trim,let source,busy==nil else{return}
        player?.pause()
        issue=nil
        busy="正在保存无声片段"
        let key=wallpaper.id
        work=Task{@MainActor in
            defer{busy=nil}
            do{
                try await store.save(source,cut:trim,key:key,expected:existing,
                    stillSelected:{GatePoster.currentID()==key})
                changed()
                dismiss()
            }catch{if !Task.isCancelled{show(error)}}
        }
    }
    private func reset(){
        guard let existing,busy==nil else{return}
        player?.pause()
        do{
            guard GatePoster.currentID()==wallpaper.id else{throw GateClipError("锁屏已切换。请重新打开。")}
            try store.reset(wallpaper.id,expected:existing)
            changed()
            dismiss()
        }catch{show(error)}
    }
    private var edited:Bool{picked || trim != source?.trim}
    private func stamp(_ time:Double)->String{
        let n=Int((time*100).rounded())
        return String(format:"%02d:%02d.%02d",n/6000,(n/100)%60,n%100)
    }
    private func adjust(_ title:String,_ value:Double,_ range:ClosedRange<Double>,position:Bool)->some View{
        let update:(Double)->Void={set(min(range.upperBound,max(range.lowerBound,$0)),position:position)}
        let binding=Binding(get:{value},set:update)
        return HStack(spacing:10) {
            Text(title).frame(width:36,alignment:.leading)
            Slider(value:binding,in:range.lowerBound...max(range.lowerBound+0.001,range.upperBound))
                .accessibilityLabel(title).disabled(range.upperBound==range.lowerBound)
            Text(position ? stamp(value):String(format:"%.2f 秒",value))
                .monospacedDigit().frame(width:84,alignment:.trailing)
            Stepper(title,value:binding,in:range,step:0.05).labelsHidden()
                .accessibilityLabel("微调"+title).help("每次调整 0.05 秒")
        }
    }
    private var display:some View {
        ZStack{
            Color.black
            if let player{
                SilentMovie(player:player)
            }else{
                if let poster=wallpaper.image{Image(nsImage:poster).resizable().scaledToFill()}
                LinearGradient(colors:[ink.opacity(0.33),ink.opacity(0.92)],startPoint:.top,endPoint:.bottom)
                if busy==nil{
                    VStack(spacing:12){
                        Image(systemName:"film.stack").font(.system(size:29,weight:.light)).foregroundStyle(accent)
                        Text("解锁时，接着播放你的视频").font(.title3.weight(.semibold))
                        Text("拖入横向 MOV 或 MP4，选出 0.5 到 6 秒").foregroundStyle(.secondary)
                        Button("选择录屏…"){select()}.controlSize(.large).padding(.top,2)
                    }
                }
            }
            if let busy{
                HStack(spacing:10){
                    ProgressView().controlSize(.small)
                    Text(busy)
                }.padding(14).background(ink.opacity(0.9),in:Capsule())
            }
        }.frame(width:542,height:270).clipped().clipShape(RoundedRectangle(cornerRadius:14))
            .overlay(RoundedRectangle(cornerRadius:14).stroke(.white.opacity(0.09)))
            .dropDestination(for:URL.self){items,_ in
                guard busy==nil,items.count==1,let url=items.first,url.isFileURL else{return false}
                load(url)
                return true
            }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:14){
            HStack(spacing:12){
                VStack(alignment:.leading,spacing:4){
                    Text("解锁视频").font(.system(size:20,weight:.semibold))
                    Text(wallpaper.name).lineLimit(1).foregroundStyle(accent)
                }
                Spacer()
                if player != nil{Button("换一段…"){select()}.disabled(busy != nil)}
                Button("取消"){dismiss()}.keyboardShortcut(.cancelAction).disabled(busy != nil)
            }
            display
            if let trim {
                HStack {
                    Button{seek(trim.start,play:true)}label:{Label("播放片段",systemImage:"play.fill")}
                    Text(stamp(trim.start)+"  –  "+stamp(trim.end))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    Spacer()
                    Button("重置范围"){self.trim=source?.trim;seek(0)}.buttonStyle(.link)
                }.disabled(busy != nil)
                VStack(spacing:8){
                    adjust("起点",trim.start,0...max(0,trim.total-GateTrim.minimum),position:true)
                    adjust("时长",trim.length,GateTrim.minimum...max(GateTrim.minimum,min(GateTrim.maximum,trim.total-trim.start)),position:false)
                }.disabled(busy != nil)
            }
            Text(issue ?? "只用于这张锁屏。景匣在本机保存无声副本，保留原文件。解锁后画面居中铺满屏幕，最后淡出到桌面。")
                .font(.system(size:12)).foregroundStyle(issue==nil ? Color.secondary:.orange)
                .fixedSize(horizontal:false,vertical:true)
            Divider()
            HStack{
                if existing != nil{
                    Button("恢复内置开门"){confirmReset=true}.buttonStyle(.link)
                }else{
                    Label("仅在系统验证通过后播放",systemImage:"lock.open").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("保存片段"){save()}.keyboardShortcut(.defaultAction)
                    .disabled(source==nil || !edited)
            }.disabled(busy != nil)
        }.frame(width:542).padding(22).font(.system(size:13))
            .background(ink).preferredColorScheme(.dark).tint(accent)
            .interactiveDismissDisabled(busy != nil)
            .onAppear{if let existing,source==nil{load(existing,saved:true)}}
            .onDisappear{seekID+=1;work?.cancel();player?.pause();player?.removeAllItems()}
            .alert("这张锁屏改回内置开门？",isPresented:$confirmReset){
                Button("取消",role:.cancel){}
                Button("恢复内置开门"){reset()}
            }message:{Text("这段无声副本会移到废纸篓。原录屏和其他锁屏的设置都保留。")}
    }
}
