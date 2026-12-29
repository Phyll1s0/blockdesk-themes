// Shared by the pack authoring CLI and the local lock gallery. Usage: swift encode.swift input.mov output.mov [loops]
// Re-encode one local, silent, landscape clip. Never install or modify the source.
import Foundation
import AVFoundation
import VideoToolbox

struct Failure: Error {
    let message: String
    init(_ message: String) { self.message = message }
}

func requireOK(_ status: OSStatus, _ name: String) throws {
    guard status == noErr else { throw Failure("硬件编码失败（\(name)，\(status)）。请检查本机 HEVC Main 10 支持。") }
}

let scale: CMTimeScale = 240000
let limit = 768 * 1024 * 1024

// Preserve the encoder's sample attachments. Remuxing flattened frames can
// remove the temporal groups required during the macOS unlock transition.
final class Output {
    let writer: AVAssetWriter
    private var stream: AVAssetWriterInput?
    private let lock = NSLock()
    private var failure: Failure?
    private var frames = 0
    private var layers = Set<Int>()
    private var access = false

    init(_ url: URL) throws {
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    }

    func receive(_ status: OSStatus, _ flags: VTEncodeInfoFlags, _ sample: CMSampleBuffer?) {
        lock.lock()
        defer { lock.unlock() }
        guard failure == nil else { return }
        guard status == noErr, !flags.contains(.frameDropped), let frame = sample,
              let format = frame.formatDescription else {
            failure = Failure("视频编码丢帧，已停止。")
            return
        }
        if stream == nil {
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: format)
            input.expectsMediaDataInRealTime = false
            input.mediaTimeScale = scale
            guard writer.canAdd(input) else { failure = Failure("无法创建视频轨。"); return }
            writer.add(input)
            guard writer.startWriting() else { failure = Failure("无法创建输出文件。"); return }
            writer.startSession(atSourceTime: .zero)
            stream = input
        }
        guard let input = stream,
              let entries = CMSampleBufferGetSampleAttachmentsArray(frame, createIfNecessary: false) as? [[String:Any]],
              let entry = entries.first,
              let temporal = entry[kCMSampleAttachmentKey_HEVCTemporalLevelInfo as String] as? [String:Any],
              let layer = temporal[kCMHEVCTemporalLevelInfoKey_TemporalLevel as String] as? Int else {
            failure = Failure("本机编码器没有产生 HEVC 时间层。")
            return
        }
        layers.insert(layer)
        if entry[kCMSampleAttachmentKey_HEVCTemporalSubLayerAccess as String] as? Bool == true { access = true }
        let timeout = Date().addingTimeInterval(12)
        while !input.isReadyForMoreMediaData {
            guard writer.status == .writing, Date() < timeout else {
                failure = Failure("等待写入超时，请检查可用空间。")
                return
            }
            Thread.sleep(forTimeInterval: 0.002)
        }
        guard input.append(frame) else { failure = Failure("编码帧写入失败。"); return }
        frames += 1
    }

    func check() throws {
        lock.lock()
        defer { lock.unlock() }
        if let error = failure { throw error }
    }

    func finish(expected: Int, end: CMTime) async throws {
        try check()
        guard frames == expected, layers.count >= 2, access, let input = stream else {
            throw Failure("输出缺帧或缺少时间层，请检查硬件编码能力。")
        }
        writer.endSession(atSourceTime: end)
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw Failure("无法完成视频写入。") }
    }
}

func encode(_ file: URL, to destination: URL, loops: Int) async throws {
    let fs = FileManager.default
    let info = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .volumeIsLocalKey])
    guard info.isRegularFile == true, info.isSymbolicLink != true, info.volumeIsLocal == true,
          ["mov", "mp4"].contains(file.pathExtension.lowercased()),
          destination.pathExtension.lowercased() == "mov" else {
        throw Failure("请提供本地 MOV 或 MP4 原片，输出扩展名须为 .mov。")
    }
    guard !fs.fileExists(atPath: destination.path) else { throw Failure("输出已存在，请换一个文件名。") }
    let source = AVURLAsset(url: file, options: [
        AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue
    ])
    let tracks = try await source.load(.tracks)
    if tracks.contains(where: { $0.mediaType == .audio }) {
        throw Failure("原生锁屏只接受无声视频。原片含音轨，请先导出不含音轨的版本。")
    }
    guard tracks.count == 1, let track = tracks.first, track.mediaType == .video,
          try await source.load(.isPlayable) else { throw Failure("需要可独立播放的单轨视频。") }
    let length = try await source.load(.duration).convertScale(scale, method: .default)
    let duration = CMTimeMultiply(length, multiplier: Int32(loops))
    let fps = Double(try await track.load(.nominalFrameRate))
    let size = try await track.load(.naturalSize)
    guard duration.isNumeric, (1...600).contains(duration.seconds), (12...240.1).contains(fps),
          (640...4096).contains(size.width), (360...2304).contains(size.height),
          size.width >= size.height, try await track.load(.preferredTransform).isIdentity else {
        throw Failure("要求总时长 1–600 秒，帧率 12–240，横向且未旋转，尺寸 640×360 到 4096×2304。")
    }
    let formats = try await track.load(.formatDescriptions)
    guard let format = formats.first, formats.count == 1,
          let fields = CMFormatDescriptionGetExtensions(format) as? [String:Any] else {
        throw Failure("请使用单一编码和尺寸的原片。")
    }
    let transfer = fields[kCVImageBufferTransferFunctionKey as String] as? String
    if transfer == kCVImageBufferTransferFunction_ITU_R_2100_HLG as String ||
        transfer == kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ as String {
        throw Failure("请先导出 SDR 版本，避免 HDR 锁屏偏色。")
    }
    let outputURL = destination.deletingLastPathComponent().appendingPathComponent(".blockdesk-\(UUID().uuidString).mov")
    defer { try? fs.removeItem(at: outputURL) }
    let sink = try Output(outputURL)
    let pixels = kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
    let dimensions = [kCVPixelBufferPixelFormatTypeKey as String: pixels]
    var session: VTCompressionSession?
    let encoder = [kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: true] as CFDictionary
    try requireOK(VTCompressionSessionCreate(
        allocator: nil, width: Int32(size.width), height: Int32(size.height),
        codecType: kCMVideoCodecType_HEVC, encoderSpecification: encoder, imageBufferAttributes: dimensions as CFDictionary,
        compressedDataAllocator: nil, outputCallback: { ctx, _, status, flags, sample in
            if let ctx { Unmanaged<Output>.fromOpaque(ctx).takeUnretainedValue().receive(status, flags, sample) }
        }, refcon: Unmanaged.passUnretained(sink).toOpaque(), compressionSessionOut: &session), "启动")
    guard let vt = session else { throw Failure("没有可用的硬件编码器。") }
    defer {
        VTCompressionSessionInvalidate(vt)
        if sink.writer.status == .writing { sink.writer.cancelWriting() }
    }
    func set(_ key: CFString, _ value: CFTypeRef) throws {
        try requireOK(VTSessionSetProperty(vt, key: key, value: value), key as String)
    }
    // Leave headroom for the container and variable bitrate overshoot.
    let budget = Double(limit) * 8 * 0.88 / duration.seconds
    let rate = min(budget, max(3_000_000, min(18_000_000, 6.0 * size.width * size.height)))
    try set(kVTCompressionPropertyKey_ProfileLevel, kVTProfileLevel_HEVC_Main10_AutoLevel)
    try set(kVTCompressionPropertyKey_RealTime, kCFBooleanFalse)
    try set(kVTCompressionPropertyKey_AllowTemporalCompression, kCFBooleanTrue)
    try set(kVTCompressionPropertyKey_AllowFrameReordering, kCFBooleanTrue)
    try set(kVTCompressionPropertyKey_ExpectedFrameRate, NSNumber(value: fps))
    try set(kVTCompressionPropertyKey_BaseLayerFrameRate, NSNumber(value: fps / 2))
    try set(kVTCompressionPropertyKey_MaxKeyFrameInterval, NSNumber(value: Int(fps * 5)))
    try set(kVTCompressionPropertyKey_AverageBitRate, NSNumber(value: Int(rate)))
    try set(kVTCompressionPropertyKey_ColorPrimaries,
            (fields[kCVImageBufferColorPrimariesKey as String] as? String ?? kCVImageBufferColorPrimaries_ITU_R_709_2 as String) as CFString)
    try set(kVTCompressionPropertyKey_TransferFunction,
            (transfer ?? kCVImageBufferTransferFunction_ITU_R_709_2 as String) as CFString)
    try set(kVTCompressionPropertyKey_YCbCrMatrix,
            (fields[kCVImageBufferYCbCrMatrixKey as String] as? String ?? kCVImageBufferYCbCrMatrix_ITU_R_709_2 as String) as CFString)
    try requireOK(VTCompressionSessionPrepareToEncodeFrames(vt), "准备")

    var total = 0
    var last = CMTime.invalid
    for loop in 0..<loops {
        // Decode each pass sequentially. Memory consumption stays independent of clip length.
        let reader = try AVAssetReader(asset: source)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: dimensions)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw Failure("无法打开视频轨。") }
        reader.add(output)
        guard reader.startReading() else { throw Failure("原片无法解码。") }
        let offset = CMTimeMultiply(length, multiplier: Int32(loop))
        var first: CMTime?
        while let sample = output.copyNextSampleBuffer() {
            try autoreleasepool {
                guard let image = sample.imageBuffer else { return }
                try sink.check()
                let stamp = sample.presentationTimeStamp
                let origin = first ?? stamp
                first = origin
                let relative = CMTimeSubtract(stamp, origin).convertScale(scale, method: .default)
                let pts = CMTimeAdd(offset, relative)
                guard total < 145000, pts.isNumeric, (!last.isValid || pts > last), relative < length else {
                    throw Failure("帧数过多或时间戳异常。")
                }
                last = pts
                let span = sample.duration.isNumeric && sample.duration > .zero
                    ? sample.duration.convertScale(scale, method: .default)
                    : CMTime(seconds: 1 / fps, preferredTimescale: scale)
                try requireOK(VTCompressionSessionEncodeFrame(
                    vt, imageBuffer: image, presentationTimeStamp: pts, duration: min(span, length - relative),
                    frameProperties: nil, sourceFrameRefcon: nil, infoFlagsOut: nil), "编码")
                total += 1
            }
        }
        guard reader.status == .completed, first != nil else { throw Failure("未能读取完整原片。") }
        if loops > 1 { print("已读取 \(loop + 1) / \(loops) 轮"); fflush(stdout) }
    }
    try requireOK(VTCompressionSessionCompleteFrames(vt, untilPresentationTimeStamp: .invalid), "输出")
    try await sink.finish(expected: total, end: duration)
    let check = AVURLAsset(url: outputURL)
    let seconds = try await check.load(.duration).seconds
    guard abs(seconds - duration.seconds) < 0.01, try await check.load(.isPlayable),
          let bytes = try outputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize,
          bytes <= limit else { throw Failure("输出不完整或超过 768 MiB，请缩短片段或减少循环次数。") }
    try fs.moveItem(at: outputURL, to: destination)
    print(String(format: "已导出 HEVC 10 位分层视频 · %.3f 秒 · %d 帧", seconds, total))
}

let args = CommandLine.arguments
guard [3, 4].contains(args.count),
      let loops = Int(args.count == 4 ? args[3] : "1"), (1...600).contains(loops) else {
    print("用法  swift encode.swift input.mov output.mov [循环次数 1–600]")
    exit(2)
}
do {
    try await encode(URL(fileURLWithPath: args[1]), to: URL(fileURLWithPath: args[2]), loops: loops)
} catch {
    let reason = (error as? Failure)?.message ?? error.localizedDescription
    FileHandle.standardError.write(Data((reason + "\n").utf8))
    exit(1)
}
