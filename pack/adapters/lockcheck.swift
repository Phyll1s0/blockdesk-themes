// Read-only, unprivileged inspector for the optional macOS 15 aerial slot.
import Foundation
import AVFoundation
import VideoToolbox
import AppKit

func reject(_ reason: String) -> Never {
    print(reason)
    exit(2)
}

guard (2...3).contains(CommandLine.arguments.count) else { reject("请指定一个本地 MOV 文件。") }
let file = URL(fileURLWithPath: CommandLine.arguments[1])
let asset = AVURLAsset(url: file, options: [
    AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue
])
do {
    let tracks = try await asset.load(.tracks)
    guard tracks.count == 1, let track = tracks.first, track.mediaType == .video,
          try await asset.load(.isPlayable) else { reject("需要可独立播放的单轨无声视频。") }
    let seconds = try await asset.load(.duration).seconds
    let fps = try await track.load(.nominalFrameRate)
    let formats = try await track.load(.formatDescriptions)
    guard (1...600).contains(seconds), (12...240.1).contains(fps) else {
        reject("锁屏视频应为 1–600 秒，每秒 12–240 帧。")
    }
    guard formats.count == 1, let format = formats.first,
          CMFormatDescriptionGetMediaSubType(format) == kCMVideoCodecType_HEVC,
          let fields = CMFormatDescriptionGetExtensions(format) as? [String: Any],
          fields["BitsPerComponent"] as? Int == 10 else {
        reject("需要 10 位 HEVC MOV，请保留时间分层。")
    }
    let size = CMVideoFormatDescriptionGetDimensions(format)
    guard (640...4096).contains(size.width), (360...2304).contains(size.height),
          size.width >= size.height, try await track.load(.preferredTransform).isIdentity else {
        reject("锁屏视频应为横向画面，宽 640–4096、高 360–2304 像素，不带旋转。")
    }
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
    output.alwaysCopiesSampleData = false
    guard reader.canAdd(output) else { reject("无法检查视频分层。") }
    reader.add(output)
    guard reader.startReading() else { reject("无法读取视频帧。") }
    // Non-layered files may play once, then fail during the unlock ramp.
    var levels = Set<Int>()
    var hasAccess = false
    var samples = 0
    while let frame = output.copyNextSampleBuffer() {
        if frame.totalSampleSize == 0 { continue }
        samples += 1
        guard samples <= 145000, frame.numSamples == 1,
              let info = CMSampleBufferGetSampleAttachmentsArray(frame, createIfNecessary: false) as? [[String: Any]],
              let props = info.first,
              let layer = props[kCMSampleAttachmentKey_HEVCTemporalLevelInfo as String] as? [String: Any],
              let level = layer[kCMHEVCTemporalLevelInfoKey_TemporalLevel as String] as? Int else {
            reject("视频缺少完整的 HEVC 时间分层信息，解锁后可能黑屏。")
        }
        levels.insert(level)
        if props[kCMSampleAttachmentKey_HEVCTemporalSubLayerAccess as String] as? Bool == true {
            hasAccess = true
        }
    }
    guard reader.status == .completed, levels.count >= 2, hasAccess, samples > 1 else {
        reject("视频不完整，或缺少可切换的 HEVC 时间层。")
    }
    let preview = AVAssetImageGenerator(asset: asset)
    preview.maximumSize = CGSize(width: 960, height: 540)
    preview.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
    preview.requestedTimeToleranceBefore = preview.requestedTimeToleranceAfter
    for time in [0.0, seconds * 0.5, seconds - 0.1] {
        let frame = try await preview.image(at: CMTime(seconds: time, preferredTimescale: 600))
        if time == 0, CommandLine.arguments.count == 3 {
            let rep = NSBitmapImageRep(cgImage:frame.image)
            guard let data=rep.representation(using:.png,properties:[:]) else {reject("预览失败")}
            try data.write(to:URL(fileURLWithPath:CommandLine.arguments[2]),options:.withoutOverwriting)
        }
    }
    print(String(format: "%d × %d · %.1f 秒 · HEVC 10 位 · %d 个时间层", size.width, size.height, seconds, levels.count))
} catch {
    reject("视频读取或解码失败，请检查文件完整性。")
}
