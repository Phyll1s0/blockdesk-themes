import AVFoundation
import ImageIO
import UniformTypeIdentifiers

private struct Invalid: LocalizedError {
    let errorDescription: String?
    init(_ reason: String) { errorDescription = reason }
}

private func require(_ condition: Bool, _ message: String) throws {
    if !condition { throw Invalid(message) }
}

// Do not copy the source file's personal tags or other extended attributes.
private func copyMedia(_ input: URL, to output: URL) throws {
    if copyfile(input.path, output.path, nil, copyfile_flags_t(COPYFILE_DATA | COPYFILE_EXCL)) != 0 {
        throw Invalid("无法复制本地素材。")
    }
}

// Build-time only. Check the very copies that will be signed into the bundle.
private func prepare(_ input: URL, _ base: URL, paired: Bool) async throws {
    let info = try input.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
    try require(info.isRegularFile == true && info.isSymbolicLink != true, "请提供本地普通文件。")
    let ext = input.pathExtension.lowercased()
    if !paired && ["png", "jpg", "jpeg"].contains(ext) {
        let png = ext == "png"
        let output = base.appendingPathExtension(png ? "png" : "jpg")
        try copyMedia(input, to: output)
        guard let source = CGImageSourceCreateWithURL(output as CFURL, nil),
              CGImageSourceGetType(source) as String? == (png ? UTType.png : .jpeg).identifier,
              CGImageSourceGetCount(source) == 1,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              image.width > image.height,
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
        else { throw Invalid("请使用可解码的单帧横向 PNG 或 JPEG。") }
        print("OK · \(image.width)×\(image.height) · \(ext)")
        return
    }

    try require(ext == "mp4", "请提供一张横向 PNG/JPG，或一至三段横向无音轨 MP4。")
    let movie = base.appendingPathExtension("mp4")
    try copyMedia(input, to: movie)
    let asset = AVURLAsset(url: movie, options: [
        AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue
    ])
    let tracks = try await asset.load(.tracks)
    try require(tracks.count == 1 && tracks.first?.mediaType == .video, "只接受单视频轨、无音轨的 MP4。")
    let (playable, duration) = try await asset.load(.isPlayable, .duration)
    try require(playable && duration.seconds.isFinite && duration.seconds > 0, "视频无法在本机播放。")
    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    let frame = try await generator.image(at: .zero).image
    try require(frame.width > frame.height, "请使用横向视频。")
    let still = base.appendingPathExtension("png")
    guard let out = CGImageDestinationCreateWithURL(still as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw Invalid("无法创建视频首帧。") }
    CGImageDestinationAddImage(out, frame, nil)
    try require(CGImageDestinationFinalize(out), "无法写入视频首帧。")
    print("OK · \(frame.width)×\(frame.height) · \(duration.seconds)s · 无音轨")
}

@main struct Prepare {
    static func main() async {
        let args = CommandLine.arguments
        let resources = URL(fileURLWithPath: args[1], isDirectory: true)
        do {
            let names = args.count == 5 ? ["day", "dusk", "night"] : ["day", "night"]
            for (input, name) in zip(args.dropFirst(2), names) {
                try await prepare(URL(fileURLWithPath: input), resources.appendingPathComponent(name),
                                  paired: args.count > 3)
            }
        } catch {
            fputs("\(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }
}
