// Inspect, or shorten from the beginning. Use compressed samples and verify the
// resulting stream before it can enter a ScenePack. There is no encoder here.
import Foundation
import AVFoundation
import AppKit
import CryptoKit

struct Problem: LocalizedError {
    var errorDescription: String?
    init(_ text: String) { errorDescription = text }
}
func require(_ test: Bool, _ message: String) throws {
    if !test { throw Problem(message) }
}
struct Movie {
    let url: URL, asset: AVURLAsset, track: AVAssetTrack, format: CMFormatDescription
    let duration: CMTime, scale: CMTimeScale, fps: Float, size: CMVideoDimensions, type: FourCharCode
    let bits: Int
    init(_ path: URL) async throws {
        url = path
        let resource = try path.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey,.volumeIsLocalKey])
        try require(resource.isRegularFile == true && resource.isSymbolicLink != true && resource.volumeIsLocal == true &&
                    (16...768*1024*1024).contains(resource.fileSize ?? 0), "请选择不超过 768 MiB 的本机视频。")
        asset = AVURLAsset(url:path, options:[
            AVURLAssetReferenceRestrictionsKey:AVAssetReferenceRestrictions.forbidAll.rawValue,
            AVURLAssetPreferPreciseDurationAndTimingKey:true])
        let tracks = try await asset.load(.tracks)
        guard tracks.count == 1, let video = tracks.first, video.mediaType == .video,
              try await asset.load(.isPlayable), try await !asset.load(.hasProtectedContent)
        else { throw Problem("请选择只有一条画面轨的无声视频。") }
        track = video
        duration = try await asset.load(.duration)
        (fps,scale) = try await video.load(.nominalFrameRate,.naturalTimeScale)
        let formats = try await video.load(.formatDescriptions)
        guard formats.count == 1, let fmt = formats.first else { throw Problem("请使用编码一致的视频。") }
        format = fmt
        type = CMFormatDescriptionGetMediaSubType(fmt)
        size = CMVideoFormatDescriptionGetDimensions(fmt)
        let ext = CMFormatDescriptionGetExtensions(fmt) as? [String:Any]
        bits = ext?["BitsPerComponent"] as? Int ?? 8
        try require([kCMVideoCodecType_H264,kCMVideoCodecType_HEVC].contains(type) &&
                    duration.isNumeric && (0.5...600).contains(duration.seconds) && (1...240.1).contains(fps) && scale > 0 &&
                    (320...4096).contains(size.width) && (180...2304).contains(size.height) && size.width >= size.height,
                    "请使用横向 H.264 或 HEVC 视频，时长 0.5 到 600 秒。")
        try require(try await video.load(.preferredTransform).isIdentity, "视频带有旋转，请先按正常方向导出。")
    }
    var summary:[String:Any] {
        ["seconds":duration.seconds,"fps":Double(fps),"width":Int(size.width),"height":Int(size.height),
         "codec":type == kCMVideoCodecType_HEVC ? "HEVC":"H.264","bits":bits]
    }
    func preview(_ url:URL?) async throws {
        let gen=AVAssetImageGenerator(asset:asset)
        gen.maximumSize=CGSize(width:960,height:540)
        for time in [0.0,duration.seconds/2,max(0,duration.seconds-0.1)] {
            let frame=try await gen.image(at:CMTime(seconds:time,preferredTimescale:60000))
            if time == 0,let url {
                guard let png=NSBitmapImageRep(cgImage:frame.image).representation(using:.png,properties:[:])
                else{throw Problem("无法生成预览。")}
                try png.write(to:url,options:.withoutOverwriting)
            }
        }
    }
    func reader() throws -> (AVAssetReader, AVAssetReaderTrackOutput) {
        let reader=try AVAssetReader(asset:asset)
        let out=AVAssetReaderTrackOutput(track:track,outputSettings:nil)
        out.alwaysCopiesSampleData=false
        try require(reader.canAdd(out),"无法读取原始视频帧。")
        reader.add(out)
        try require(reader.startReading(),"无法读取视频。")
        return (reader,out)
    }
    func matches(_ other:Movie)->Bool {
        guard size.width == other.size.width,size.height == other.size.height,type == other.type,
              abs(fps-other.fps)<0.02,bits == other.bits,
              let a=CMFormatDescriptionGetExtensions(format) as? [String:Any],
              let b=CMFormatDescriptionGetExtensions(other.format) as? [String:Any] else{return false}
        for key in ["ColorPrimaries","TransferFunction","YCbCrMatrix","FullRangeVideo","PixelAspectRatio","CleanAperture"] {
            if !NSDictionary(dictionary:[key:a[key] ?? NSNull()]).isEqual(to:[key:b[key] ?? NSNull()]){return false}
        }
        let box=type == kCMVideoCodecType_HEVC ? "hvcC":"avcC"
        let config=(a["SampleDescriptionExtensionAtoms"] as? [String:Any])?[box] as? Data
        return config != nil && config == (b["SampleDescriptionExtensionAtoms"] as? [String:Any])?[box] as? Data
    }
}
struct Sample:Equatable {
    let pts,dts,duration:CMTime
    let hash:SHA256.Digest
    let level:Int?
    let sublayer:Bool
    init(_ sample:CMSampleBuffer)throws {
        pts=sample.presentationTimeStamp
        dts=sample.decodeTimeStamp
        duration=sample.duration
        guard sample.numSamples==1,pts.isNumeric,pts >= .zero,duration.isNumeric,duration > .zero,
              let block=sample.dataBuffer,(1...64*1024*1024).contains(block.dataLength)
        else {throw Problem("不能无损截取这种时间轴，请选择完整原片。")}
        var data=Data(count:block.dataLength)
        let status=data.withUnsafeMutableBytes{ bytes in
            CMBlockBufferCopyDataBytes(block,atOffset:0,dataLength:bytes.count,destination:bytes.baseAddress!)
        }
        try require(status==noErr,"无法核对视频帧。")
        hash=SHA256.hash(data:data)
        let props=(CMSampleBufferGetSampleAttachmentsArray(sample,createIfNecessary:false) as? [[String:Any]])?.first
        let temporal=props?[kCMSampleAttachmentKey_HEVCTemporalLevelInfo as String] as? [String:Any]
        level=temporal?[kCMHEVCTemporalLevelInfoKey_TemporalLevel as String] as? Int
        sublayer=props?[kCMSampleAttachmentKey_HEVCTemporalSubLayerAccess as String] as? Bool == true
    }
}
func shorten(_ movie: Movie, _ seconds:Double, _ dest:URL) async throws -> [String:Any] {
    try require((0.5...600).contains(seconds) && !FileManager.default.fileExists(atPath:dest.path),
                "时长或新文件名无效。")
    guard movie.duration.seconds > seconds else {
        return movie.summary.merging(["trimmed":false,"originalSeconds":movie.duration.seconds]){a,_ in a}
    }
    let (reader,out)=try movie.reader()
    defer{reader.cancelReading()}
    let writer=try AVAssetWriter(outputURL:dest,fileType:dest.pathExtension=="mp4" ? .mp4:.mov)
    writer.movieTimeScale=movie.scale
    let input=AVAssetWriterInput(mediaType:.video,outputSettings:nil,sourceFormatHint:movie.format)
    input.mediaTimeScale=movie.scale
    try require(writer.canAdd(input),"不能直接封装原片，请选择完整原片。")
    writer.add(input)
    try require(writer.startWriting(),"无法创建无损短片。")
    defer{if writer.status == .writing{writer.cancelWriting()}}
    writer.startSession(atSourceTime:.zero)
    var frames=[Sample]()
    let limit=CMTime(seconds:seconds,preferredTimescale:movie.scale)
    // Keep a decode-order prefix. Stop *before* an out-of-range reference
    // frame and its B-frames. Never hide later footage behind an edit list.
    while let frame=out.copyNextSampleBuffer() {
        if frame.totalSampleSize==0 {continue}
        let sample=try autoreleasepool{try Sample(frame)}
        if sample.pts + sample.duration > limit {break}
        try require(frames.count<145000,"视频帧数过多。")
        let deadline=Date().addingTimeInterval(12)
        while !input.isReadyForMoreMediaData {
            try require(writer.status == .writing && Date()<deadline,"等待写入超时，请检查可用空间。")
            try await Task.sleep(nanoseconds:2_000_000)
        }
        try require(input.append(frame),"原始帧无法直接写入，请选择完整原片。")
        frames.append(sample)
    }
    var end=CMTime.zero
    for frame in frames.sorted(by:{$0.pts<$1.pts}) {
        try require(frame.pts==end,"原片时间轴不连续，请选择完整原片。")
        end=frame.pts+frame.duration
    }
    try require(reader.status != .failed && end.seconds >= max(0.5,seconds-0.5),"没有找到合适的无损截点，请选择完整原片。")
    writer.endSession(atSourceTime:end)
    input.markAsFinished()
    await writer.finishWriting()
    try require(writer.status == .completed,"无法完成无损短片。")
    let result=try await Movie(dest)
    try require(movie.matches(result) && result.duration==end,"截取后画面规格有变化，已停止。请选择完整原片。")
    let (check,stream)=try result.reader()
    var index=0
    while let frame=stream.copyNextSampleBuffer(){
        if frame.totalSampleSize==0 {continue}
        let sample=try autoreleasepool{try Sample(frame)}
        try require(index<frames.count && frames[index]==sample,"第 \(index+1) 帧或时间信息有变化，已停止。请选择完整原片。")
        index+=1
    }
    try require(check.status == .completed && index==frames.count,"短片缺少画面，请选择完整原片。")
    try await result.preview(nil)
    var summary=result.summary
    summary["originalSeconds"]=movie.duration.seconds
    summary["trimmed"]=true
    summary["verifiedFrames"]=index
    return summary
}
do {
    let args=CommandLine.arguments
    guard (2...4).contains(args.count) else{throw Problem("请指定一个本地视频。")}
    let movie=try await Movie(URL(fileURLWithPath:args[1]))
    var report=movie.summary
    if args.count==4 {
        guard let seconds=Double(args[2]) else{throw Problem("请输入截取秒数。")}
        report=try await shorten(movie,seconds,URL(fileURLWithPath:args[3]))
    }else if args.count==3 {
        try await movie.preview(args[2]=="--check" ? nil:URL(fileURLWithPath:args[2]))
    }
    FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject:report,options:.sortedKeys))
} catch {
    FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
    exit(2)
}
