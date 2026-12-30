import AppKit
import SwiftUI
import AVFoundation

struct VideoInfo:Decodable {
    let bytes:Int
    let seconds,fps:Double?
    let width,height,bits:Int?
    let events:[String]
    let codec:String?
    var detail:String{
        guard let seconds,let width,let height else{return weight(bytes)}
        return String(format:"%.2f 秒  ·  %d × %d  ·  ",seconds,width,height)+weight(bytes)
    }
    var specification:String{
        guard let codec,let fps,let bits else{return ""}
        return codec+String(format:"  ·  %.0f fps  ·  %d 位",fps,bits)
    }
}
struct ShareReport:Decodable{
    let bytes:Int
    let format:String
    struct Cut:Decodable{let seconds:Double;let trimmed:Bool;let verifiedFrames:Int?}
    let clip:Cut?
    var receipt:String{
        var s="已另存  ·  "+weight(bytes)
        if let clip{
            s+=String(format:"  ·  锁屏 %.2f 秒",clip.seconds)
            if let count=clip.verifiedFrames,clip.trimmed{s+="  ·  已核对 "+String(count)+" 帧"}
            else{s+="  ·  完整保留"}
        }
        return s
    }
}
struct PreviewMovie:Identifiable{
    var id:UUID=UUID()
    let source:URL,key:String,digest:String
    let local:URL?
    init(_ file:URL,_ key:String,_ digest:String,local:URL?=nil){
        self.source=file;self.key=key;self.digest=digest;self.local=local
    }
}
/// Resolve a single verified member into private scratch storage only on demand.
struct PackMoviePlayer:View{
    let movie:PreviewMovie
    @Environment(\.dismiss) private var dismiss
    @ViewState private var player:AVQueuePlayer?
    @ViewState private var loop:AVPlayerLooper?
    @ViewState private var message="正在读取本机视频…"
    @ViewState private var scratch:URL?
    var body:some View{
        VStack(spacing:14){
            HStack{
                Text(movie.key=="entry" ? "解锁后播放一次":"锁屏循环").font(.title3.bold())
                Spacer()
                if let player,movie.key=="entry"{
                    Button("重播"){player.seek(to:.zero);player.play()}
                }
                Button("完成"){dismiss()}.keyboardShortcut(.cancelAction)
            }
            ZStack{
                Color.black
                if let player{SilentMovie(player:player)}
                else{Text(message).foregroundStyle(.secondary).padding()}
            }.frame(width:672,height:378).clipShape(RoundedRectangle(cornerRadius:15))
            Text("仅预览素材，保持静音。不会锁屏或改变 Mac 设置。").foregroundStyle(.secondary)
        }.padding(22).background(ink).preferredColorScheme(.dark)
        .task{
            do{
                let spec=movie
                let result=try await Task.detached{() throws -> (URL,URL?) in
                    if let url=spec.local{return (url,nil)}
                    let tmp=try fresh()
                    do{
                        struct File:Decodable{let name:String}
                        let report=try JSONDecoder().decode(File.self,from:run(["preview-video",spec.source.path,spec.key,tmp.path,"--expect",spec.digest]))
                        guard ["video.mov","video.mp4"].contains(report.name) else{throw Failure("视频预览路径异常。")}
                        return (tmp.appendingPathComponent(report.name),tmp)
                    }catch{try? FileManager.default.removeItem(at:tmp);throw error}
                }.value
                if Task.isCancelled{
                    if let path=result.1{try? FileManager.default.removeItem(at:path)}
                    return
                }
                scratch=result.1
                let asset=AVURLAsset(url:result.0,options:[
                    AVURLAssetReferenceRestrictionsKey:AVAssetReferenceRestrictions.forbidAll.rawValue])
                let tracks=try await asset.load(.tracks)
                guard tracks.count==1,tracks.first?.mediaType == .video,try await asset.load(.isPlayable)
                else{throw Failure("请选一条无声视频。")}
                try Task.checkCancellation()
                let queue=AVQueuePlayer()
                queue.isMuted=true
                queue.allowsExternalPlayback=false
                let item=AVPlayerItem(asset:asset)
                if spec.key=="entry"{queue.actionAtItemEnd = .pause;queue.insert(item,after:nil)}
                else{loop=AVPlayerLooper(player:queue,templateItem:item)}
                player=queue
                queue.play()
            }catch{message=error.localizedDescription}
        }.onDisappear{
            player?.pause();loop?.disableLooping();player?.removeAllItems();player=nil;loop=nil
            if let scratch{try? FileManager.default.removeItem(at:scratch)}
            scratch=nil
        }
    }
}
