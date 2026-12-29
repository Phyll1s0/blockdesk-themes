import AppKit
import SwiftUI
import AVFoundation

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
    var aerial=false
    private struct Clip:Decodable{let movie:String}
    @Environment(\.dismiss) private var dismiss
    @ViewState private var player:AVQueuePlayer?
    @ViewState private var loop:AVPlayerLooper?
    @ViewState private var message="正在检查视频文件…"
    var body:some View{
        VStack(spacing:16){
            HStack{
                Text(name+(aerial ? "  ·  锁屏视频预览":"  ·  屏保预览")).font(.title3).bold().lineLimit(1)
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
            Text("仅预览这段无声视频。不会锁定 Mac，也不会更换墙纸或屏保。").foregroundStyle(.secondary)
        }.padding(22).background(ink).preferredColorScheme(.dark)
        .task{
            do{
                let request=aerial ? ["wallpaper","preview",key]:["saver-preview",key]
                let clip=try await Task.detached{try JSONDecoder().decode(Clip.self,from:run(request))}.value
                let asset=AVURLAsset(url:URL(fileURLWithPath:clip.movie),options:[
                    AVURLAssetReferenceRestrictionsKey:AVAssetReferenceRestrictions.forbidAll.rawValue])
                guard try await asset.load(.isPlayable) else{throw Failure("无法播放这段视频。")}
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
