import Foundation
import AVFoundation
import CryptoKit
import Metal
import VideoToolbox

// The local editor and the explicitly enabled pack component both produce
// private copies. Playback never follows a URL supplied by a theme.
struct GateClipError:LocalizedError {
    let message:String
    init(_ message:String){self.message=message}
    var errorDescription:String?{message}
}

struct GateTrim:Equatable {
    static let minimum=0.5,maximum=6.0
    let total:Double
    private(set) var start=0.0
    private(set) var length:Double
    var end:Double{start+length}
    init(_ seconds:Double)throws{
        guard seconds.isFinite,seconds>=Self.minimum else{throw GateClipError("视频至少需要半秒。")}
        total=seconds
        length=seconds<=Self.maximum ? seconds:3.0
    }
    mutating func move(to seconds:Double){
        guard seconds.isFinite else{return}
        start=max(0,min(total-Self.minimum,seconds))
        length=min(length,total-start)
    }
    mutating func resize(to seconds:Double){
        guard seconds.isFinite else{return}
        length=max(Self.minimum,min(Self.maximum,total-start,seconds))
    }
    var range:CMTimeRange{
        let from=CMTime(seconds:start,preferredTimescale:60000)
        let to=CMTime(seconds:end,preferredTimescale:60000)
        return CMTimeRange(start:from,end:to)
    }
}

struct GateClipSource {
    let video:AVMutableComposition
    let size:CGSize
    let fps:Int32
    let trim:GateTrim

    static func local(_ url:URL)throws->AVURLAsset{
        guard url.isFileURL, ["mp4","mov","m4v"].contains(url.pathExtension.lowercased()),
              url.standardizedFileURL.path==url.resolvingSymlinksInPath().path,
              let info=try? url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey]),
              info.isRegularFile==true,let size=info.fileSize,(16...2_147_483_648).contains(size)
        else{throw GateClipError("请选择本机的横向 MOV 或 MP4 文件，最大 2 GB。")}
        let f=try FileHandle(forReadingFrom:url)
        defer{try? f.close()}
        let head=try f.read(upToCount:12) ?? Data()
        guard head.count==12,let box=String(data:head[4..<8],encoding:.ascii),
              ["ftyp","moov","wide","mdat","free"].contains(box)
        else{throw GateClipError("文件不是可读的本地视频。")}
        return AVURLAsset(url:url,options:[
            AVURLAssetReferenceRestrictionsKey:AVAssetReferenceRestrictions.forbidAll.rawValue,
            AVURLAssetPreferPreciseDurationAndTimingKey:true])
    }

    static func open(_ url:URL) async throws -> Self {
        let asset=try local(url)
        let tracks=try await asset.loadTracks(withMediaType:.video)
        guard tracks.count==1,let input=tracks.first,try await asset.load(.isComposable),
              try await !asset.load(.hasProtectedContent) else{
            throw GateClipError("请使用含一条可编辑视频轨的本地录屏。")
        }
        let (time,size,transform,fps)=try await input.load(.timeRange,.naturalSize,.preferredTransform,.nominalFrameRate)
        let duration=time.duration.seconds
        guard duration.isFinite,duration<=3600, fps.isFinite,(1...240).contains(fps),
              size.width.isFinite,size.height.isFinite,
              (320...8192).contains(size.width),(180...4320).contains(size.height),
              size.width>=size.height,transform.isIdentity
        else{throw GateClipError("请使用横向录屏，最长一小时。旋转过的视频请先按正常方向导出。")}
        let trim=try GateTrim(duration)
        // No sound, captions, timecode, chapters or source file paths in the
        // preview or export. The original asset is never modified.
        let silent=AVMutableComposition()
        guard let track=silent.addMutableTrack(withMediaType:.video,preferredTrackID:kCMPersistentTrackID_Invalid)
        else{throw GateClipError("无法读取视频画面。")}
        try track.insertTimeRange(time,of:input,at:.zero)
        return Self(video:silent,size:size,fps:min(60,Int32(fps.rounded())),trim:trim)
    }

    // Export a new, self-contained video so playback never needs permission
    // to reopen the original recording or access a disconnected volume.
    func export(_ cut:GateTrim,to url:URL) async throws {
        guard trim.total==cut.total,cut.length>=GateTrim.minimum,cut.length<=GateTrim.maximum,
              cut.start>=0,cut.end<=trim.total+0.00001,!FileManager.default.fileExists(atPath:url.path),
              let input=video.tracks(withMediaType:.video).first,
              let session=AVAssetExportSession(asset:video,presetName:AVAssetExportPresetHighestQuality)
        else{throw GateClipError("无法准备这段录屏。请重新选择。")}
        let scale=min(1,1920/size.width,1080/size.height)
        let output=CGSize(width:floor(size.width*scale/2)*2,height:floor(size.height*scale/2)*2)
        let comp=AVMutableVideoComposition()
        comp.renderSize=output
        comp.frameDuration=CMTime(value:1,timescale:fps)
        let layer=AVMutableVideoCompositionLayerInstruction(assetTrack:input)
        layer.setTransform(CGAffineTransform(scaleX:output.width/size.width,y:output.height/size.height),at:.zero)
        let instruction=AVMutableVideoCompositionInstruction()
        instruction.timeRange=CMTimeRange(start:.zero,duration:video.duration)
        instruction.layerInstructions=[layer]
        comp.instructions=[instruction]
        session.videoComposition=comp
        session.timeRange=cut.range
        session.outputFileType = .mov
        session.outputURL=url
        session.metadata=[]
        session.fileLengthLimit=Int64(GateClipStore.limit)
        try Task.checkCancellation()
        await withTaskCancellationHandler(operation:{
            await withCheckedContinuation{done in session.exportAsynchronously{done.resume()}}
        },onCancel:{session.cancelExport()})
        try Task.checkCancellation()
        guard session.status == .completed else{throw GateClipError("转换失败，请换一段本地 MOV 或 MP4。")}
        let result=try Self.local(url)
        let tracks=try await result.load(.tracks)
        let length=try await result.load(.duration).seconds
        guard tracks.count==1,tracks[0].mediaType == .video,abs(length-cut.length)<0.12,
              let reader=try? await GateReader(url),reader.next() != nil
        else{throw GateClipError("无法核对生成的视频，已保留之前的设置。")}
    }
}

// One private, content-addressed copy per managed wallpaper. Changes are
// published atomically. Neither preview nor status creates a directory.
struct GateClipStore {
    static let limit=48*1024*1024
    static let shared=Self(root:FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Blockdesk Workshop/UnlockClips"))
    let root:URL
    private var fs:FileManager{.default}
    private static let conflict=GateClipError("解锁视频目录有变化。已保留文件，请重新打开核对。")
    private func directory(_ key:String)throws->URL {
        guard UUID(uuidString:key)?.uuidString==key else{throw Self.conflict}
        return root.appendingPathComponent(key,isDirectory:true)
    }
    private func valid(_ url:URL,folder:Bool)throws->Bool{
        var s=stat()
        if lstat(url.path,&s) != 0{
            if errno==ENOENT{return false}
            throw Self.conflict
        }
        guard (s.st_mode & S_IFMT)==(folder ? S_IFDIR:S_IFREG),s.st_uid==getuid(),s.st_mode & 0o022==0,
              url.standardizedFileURL.path==url.resolvingSymlinksInPath().path,
              folder || (s.st_nlink==1 && s.st_size>0 && s.st_size<=Self.limit)
        else{throw Self.conflict}
        return true
    }
    static func digest(_ data:Data)->String{
        SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
    }
    func find(_ key:String,verify:Bool=true)throws->URL? {
        let dir=try directory(key)
        guard try valid(root,folder:true),try valid(dir,folder:true) else{return nil}
        return try copyIn(dir,verify:verify)
    }
    private func copyIn(_ dir:URL,verify:Bool=true)throws->URL {
        guard try valid(dir,folder:true) else{throw Self.conflict}
        let list=try fs.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil)
        guard list.count==1,let file=list.first,try valid(file,folder:false),
              file.lastPathComponent.range(of:"^[a-f0-9]{64}[.]mov$",options:.regularExpression) != nil
        else{throw Self.conflict}
        if verify{
            let data=try Data(contentsOf:file,options:.mappedIfSafe)
            guard Self.digest(data)+".mov"==file.lastPathComponent else{throw Self.conflict}
        }
        return file
    }

    // Previous copies are recoverable from Trash. User originals are never
    // passed to the replacement/removal methods.
    static func recycle(_ url:URL)throws{try FileManager.default.trashItem(at:url,resultingItemURL:nil)}
    func save(_ source:GateClipSource,cut:GateTrim,key:String,expected:URL?,
              stillSelected:() -> Bool,recycle:(URL)throws->Void=Self.recycle) async throws {
        let dir=try directory(key)
        guard try find(key)==expected,stillSelected() else{throw Self.conflict}
        guard root.resolvingSymlinksInPath().path==root.standardizedFileURL.path else{throw Self.conflict}
        try fs.createDirectory(at:root,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        guard try valid(root,folder:true) else{throw Self.conflict}
        let temp=root.appendingPathComponent("景匣解锁片段-"+UUID().uuidString,isDirectory:true)
        try fs.createDirectory(at:temp,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        var staged=true
        defer{if staged{try? fs.removeItem(at:temp)}}
        let movie=temp.appendingPathComponent("silent.mov")
        try await source.export(cut,to:movie)
        guard try valid(movie,folder:false),chmod(movie.path,0o600)==0 else{throw Self.conflict}
        let digest=Self.digest(try Data(contentsOf:movie,options:.mappedIfSafe))
        try fs.moveItem(at:movie,to:temp.appendingPathComponent(digest+".mov"))
        try Task.checkCancellation()
        guard stillSelected(),try find(key)==expected else{throw Self.conflict}
        if expected?.lastPathComponent==digest+".mov"{return}
        let flags=UInt32(expected==nil ? RENAME_EXCL:RENAME_SWAP)
        guard renamex_np(temp.path,dir.path,flags)==0 else{throw Self.conflict}
        staged=false
        if let expected{
            do{
                guard try copyIn(temp).lastPathComponent==expected.lastPathComponent else{throw Self.conflict}
                try recycle(temp)
            }catch{
                // Undo the exchange only if both versions are still ours.
                // Preserve both directories if anything changed concurrently.
                if (try? copyIn(temp))?.lastPathComponent==expected.lastPathComponent,
                   (try? find(key))?.lastPathComponent==digest+".mov",
                   renamex_np(temp.path,dir.path,UInt32(RENAME_SWAP))==0{
                    staged=true
                    throw GateClipError("旧副本无法移到废纸篓，已恢复原来的解锁片段。")
                }
                throw GateClipError("解锁视频目录有变化，请重新打开核对。已保留现有文件。")
            }
        }
    }
    func reset(_ key:String,expected:URL,recycle:(URL)throws->Void=Self.recycle)throws{
        guard try find(key)==expected else{throw Self.conflict}
        try recycle(directory(key))
        // Only an empty, managed folder can be removed here.
        _=rmdir(root.path)
    }
}

// Only the importer creates this selection after the user checks the entry
// component. The portable manifest has no file paths or local record ids.
struct EntryChoice:Decodable,Equatable {
    let record,sha256,container:String
    let events:[String]
    static var root:URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Blockdesk Workshop/Packs")
    }
    var atLogin:Bool{events.contains("login")}
    private static let invalid=GateClipError("主题解锁片段已变化，请重新导入。")
    private static func regular(_ url:URL,limit:Int,optional:Bool=false)throws->Bool {
        var st=stat()
        guard lstat(url.path,&st)==0 else{
            if optional && errno==ENOENT{return false}
            throw invalid
        }
        guard st.st_mode & S_IFMT == S_IFREG,st.st_uid==getuid(),st.st_mode & 0o022==0,
              st.st_nlink==1,st.st_size>0,st.st_size<=limit,
              url.resolvingSymlinksInPath().path==url.standardizedFileURL.path else{throw invalid}
        return true
    }
    static func read(in base:URL=Self.root)throws->EntryChoice?{
        let url=base.appendingPathComponent("Entry.json")
        guard try regular(url,limit:4096,optional:true) else{return nil}
        let choice=try JSONDecoder().decode(Self.self,from:Data(contentsOf:url))
        guard choice.record.utf8.count==26,
              choice.record.range(of:"^[0-9]{8}-[0-9]{6}-[a-f0-9]{10}$",options:.regularExpression) != nil,
              choice.sha256.utf8.count==64,choice.sha256.range(of:"^[a-f0-9]{64}$",options:.regularExpression) != nil,
              ["mp4","mov"].contains(choice.container),
              [["unlock"],["unlock","login"]].contains(choice.events)
        else{throw invalid}
        return choice
    }
    func file(in base:URL=Self.root,verify:Bool)throws->URL{
        let path=base.appendingPathComponent("transactions/"+record+"/entry/clip."+container)
        guard try Self.regular(path,limit:128*1024*1024) else{throw Self.invalid}
        if verify, GateClipStore.digest(try Data(contentsOf:path,options:.mappedIfSafe)) != sha256{throw Self.invalid}
        return path
    }
}

// A fresh reader at each verified lock. Only self-contained, silent copies
// under the managed root reach the desktop process.
final class GateReader {
    private let reader:AVAssetReader,output:AVAssetReaderTrackOutput
    let seconds:Double
    init(_ url:URL) async throws {
        let asset=try GateClipSource.local(url)
        let (duration,tracks)=try await asset.load(.duration,.tracks)
        seconds=duration.seconds
        guard seconds.isFinite,(0.38...6.12).contains(seconds),
              tracks.count==1,let video=tracks.first,video.mediaType == .video else{
            throw GateClipError("解锁片段的轨道有变，请重新选择。")
        }
        let (size,transform,fps)=try await video.load(.naturalSize,.preferredTransform,.nominalFrameRate)
        guard transform.isIdentity,size.width>=size.height,
              (100...4096).contains(size.width),(80...2304).contains(size.height),
              (1...61).contains(fps)
        else{throw GateClipError("解锁片段的格式有变，请重新选择。")}
        reader=try AVAssetReader(asset:asset)
        output=AVAssetReaderTrackOutput(track:video,outputSettings:[
            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String:true])
        output.alwaysCopiesSampleData=false
        guard reader.canAdd(output) else{throw GateClipError("不能读取解锁片段。")}
        reader.add(output)
        guard reader.startReading() else{throw GateClipError("不能解码解锁片段。")}
    }
    func next()->CMSampleBuffer?{output.copyNextSampleBuffer()}
    deinit{reader.cancelReading()}
}

// Shared by all screens. Decode off the UI thread and keep only a few frames
// ahead of the display clock. The CVMetalTexture must live through GPU work.
final class GateFilm:@unchecked Sendable {
    final class Frame {
        let time:Double,texture:MTLTexture
        private let bridge:CVMetalTexture
        init?(_ sample:CMSampleBuffer,cache:CVMetalTextureCache) {
            guard let image=CMSampleBufferGetImageBuffer(sample) else{return nil}
            var temp:CVMetalTexture?
            guard CVMetalTextureCacheCreateTextureFromImage(nil,cache,image,nil,.bgra8Unorm,
                CVPixelBufferGetWidth(image),CVPixelBufferGetHeight(image),0,&temp)==kCVReturnSuccess,
                let temp,let surface=CVMetalTextureGetTexture(temp) else{return nil}
            bridge=temp
            texture=surface
            time=CMSampleBufferGetPresentationTimeStamp(sample).seconds
            if !time.isFinite{return nil}
        }
    }
    private let reader:GateReader,cache:CVMetalTextureCache
    private let queue=DispatchQueue(label:"studio.scenepack.unlock.decode",qos:.userInteractive)
    private let lock=NSLock()
    private var frames:[Frame],filling=false,ended=false
    let url:URL,duration:Double
    let opening:CGImage?
    // Retain only a bounded, standalone first frame after releasing a warm
    // decoder. Do not hold on to a pixel buffer, security scope or video track.
    private static func still(_ sample:CMSampleBuffer)->CGImage?{
        guard let buffer=CMSampleBufferGetImageBuffer(sample) else{return nil}
        var image:CGImage?
        guard VTCreateCGImageFromCVPixelBuffer(buffer,options:nil,imageOut:&image)==noErr,
              let image else{return nil}
        let scale=min(1,1920.0/Double(image.width),1080.0/Double(image.height))
        let w=max(1,Int((Double(image.width)*scale).rounded()))
        let h=max(1,Int((Double(image.height)*scale).rounded()))
        guard let space=CGColorSpace(name:CGColorSpace.sRGB),
              let context=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:space,
                                    bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else{return nil}
        context.interpolationQuality = .high
        context.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
        return context.makeImage()
    }
    init(url:URL,device:MTLDevice) async throws {
        let read=try await GateReader(url)
        var temp:CVMetalTextureCache?
        guard CVMetalTextureCacheCreate(nil,nil,device,nil,&temp)==kCVReturnSuccess,let temp,
              let sample=read.next(),let first=Frame(sample,cache:temp) else{
            throw GateClipError("无法读取首帧，已保留当前设置。")
        }
        self.url=url
        opening=Self.still(sample)
        cache=temp
        reader=read
        duration=read.seconds
        frames=[first]
    }
    func frame(at seconds:Double)->Frame {
        lock.lock()
        while frames.count>1 && frames[1].time<=seconds{frames.removeFirst()}
        let current=frames[0]
        if !filling && !ended && frames.count<4{
            filling=true
            queue.async{[weak self] in self?.fill()}
        }
        lock.unlock()
        return current
    }
    private func fill(){
        while true{
            let next=autoreleasepool{reader.next().flatMap{Frame($0,cache:cache)}}
            lock.lock()
            if let next{frames.append(next)}else{ended=true}
            let done=ended || frames.count>=4
            if done{filling=false}
            lock.unlock()
            if done{return}
        }
    }
}
