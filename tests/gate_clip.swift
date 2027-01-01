import Foundation
import AVFoundation
import MetalKit

// Use a dedicated test directory and synthetic/public test media only.
// Never read the real user's wallpaper, preferences or unlock clips.
@main struct GateClipTests {
    static func expectFailure(_ f:() throws -> Void) {
        do{try f();fatalError("expected an error")}catch{}
    }
    static func main() async throws {
        let args=CommandLine.arguments
        let home=URL(fileURLWithPath:args[1]).resolvingSymlinksInPath()
        let input=URL(fileURLWithPath:args[2]).resolvingSymlinksInPath()
        let root=home.appendingPathComponent("UnlockClips")
        let store=GateClipStore(root:root)
        let fs=FileManager.default
        let key=UUID().uuidString,other=UUID().uuidString
        let sourceBytes=try Data(contentsOf:input)
        @Sendable func recycle(_ dir:URL)throws{
            try FileManager.default.moveItem(at:dir,to:home.appendingPathComponent("trash-"+UUID().uuidString))
        }
        expectFailure{_ = try GateTrim(.nan)}
        expectFailure{_ = try GateTrim(0.2)}
        expectFailure{_ = try GateClipSource.local(URL(string:"https://example.invalid/file.mov")!)}
        expectFailure{_ = try store.find("../outside")}
        let source=try await GateClipSource.open(input)
        let tracks=try await source.video.load(.tracks)
        precondition(tracks.count==1 && tracks[0].mediaType == .video)
        var cut=source.trim
        precondition(cut.total>4)
        cut.move(to:-5);cut.resize(to:90)
        precondition(cut.start==0 && cut.length==min(6,cut.total))
        cut.move(to:.nan);cut.move(to:cut.total+1)
        precondition(cut.length==0.5 && cut.end==cut.total)
        cut.move(to:1.75);cut.resize(to:1.5)
        let initial=try store.find(key)
        precondition(initial==nil && !fs.fileExists(atPath:root.path))
        print("PASS · video-only source, bounded trim, no writes on read")
        try await store.save(source,cut:cut,key:key,expected:nil,stillSelected:{true},recycle:recycle)
        let first=try store.find(key)!
        let inactive=try store.find(other)
        precondition(inactive==nil)
        let movie=try GateClipSource.local(first)
        let (length,exported)=try await movie.load(.duration,.tracks)
        precondition(abs(length.seconds-1.5)<0.08 && exported.count==1 && exported[0].mediaType == .video)
        let reader=try await GateReader(first)
        var count=0
        while let _=reader.next(){count+=1}
        precondition(count>8)
        print("PASS · cropped silent movie, independently decoded",count,"frames")
        if let renderer=GateRenderer(){
            let film=try await GateFilm(url:first,device:renderer.device)
            let cfg=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:128,height:80,mipmapped:false)
            cfg.usage=[.renderTarget,.shaderRead];cfg.storageMode = .shared
            let canvas=renderer.device.makeTexture(descriptor:cfg)!
            precondition(GateTuner(channel:"-2",duration:1)==nil && GateTuner(channel:"4",duration:1)==nil)
            precondition(GateTuner(channel:"02",duration:.infinity)==nil && GateTuner(channel:"02",duration:0)==nil)
            var readings=[Data]()
            for number in ["07","42"]{
                let tuner=GateTuner(channel:number,duration:1.15)!
                for t:Double in [0,0.08,0.5,0.8,1] {
                    precondition(renderer.draw(canvas,t,tuner:tuner))
                    var block=[UInt8](repeating:0,count:128*80*4)
                    canvas.getBytes(&block,bytesPerRow:128*4,from:MTLRegionMake2D(0,0,128,80),mipmapLevel:0)
                    let alpha=stride(from:3,to:block.count,by:4).map{block[$0]}
                    if t<0.7 {precondition(alpha.allSatisfy{$0==255})}
                    if t==0.5 {readings.append(Data(block))}
                    if t==0.8 {precondition(alpha.contains(255) && alpha.contains(0))}
                    if t==1 {precondition(block.allSatisfy{$0==0})}
                }
            }
            precondition(readings.first != readings.last)
            print("PASS · independent tuner channels, opaque start, shutter and full release")
            guard let still=film.opening else{fatalError("Missing opaque opening still")}
            precondition(still.width<=1920 && still.height<=1080 && still.alphaInfo == .noneSkipLast)
            var colors=Set<Data>(),pts=Set<Double>()
            for index in 0...32{
                let t=Double(index)/32
                let frame=film.frame(at:t*film.duration)
                pts.insert(frame.time)
                precondition(renderer.draw(canvas,t,frame:frame))
                var pixels=[UInt8](repeating:0,count:128*80*4)
                canvas.getBytes(&pixels,bytesPerRow:128*4,from:MTLRegionMake2D(0,0,128,80),mipmapLevel:0)
                if index==32{precondition(pixels.allSatisfy{$0==0})}
                if index<=28{
                    precondition(stride(from:3,to:pixels.count,by:4).allSatisfy{pixels[$0]==255})
                }
                if (3...27).contains(index){
                    precondition(pixels[3]==255)
                    colors.insert(Data(pixels))
                }
                try await Task.sleep(nanoseconds:15_000_000)
            }
            precondition(pts.count>8 && colors.count>2)
            print("PASS · Metal replay, opaque opening through 87.5%, transparent ending, sample times",pts.count)
        }
        do{
            try await store.save(source,cut:cut,key:key,expected:first,stillSelected:{false},recycle:recycle)
            fatalError("stale scope")
        }catch is GateClipError{}
        cut.move(to:2.3);cut.resize(to:1.0)
        do{
            try await store.save(source,cut:cut,key:key,expected:first,stillSelected:{true},
                                 recycle:{_ in throw GateClipError("simulated unavailable Trash")})
            fatalError("missing rollback")
        }catch let error as GateClipError{precondition(error.message.contains("恢复"))}
        let afterFailure=try store.find(key)
        let remaining=try fs.contentsOfDirectory(atPath:root.path)
        precondition(afterFailure==first && remaining==[key])
        print("PASS · failed recycle restores the exact previous clip")
        try await store.save(source,cut:cut,key:key,expected:first,stillSelected:{true},recycle:recycle)
        let replacement=try store.find(key)!
        precondition(first != replacement)
        expectFailure{try store.reset(key,expected:first,recycle:recycle)}
        let original=try Data(contentsOf:input)
        precondition(original==sourceBytes)
        try store.reset(key,expected:replacement,recycle:recycle)
        let reset=try store.find(key)
        precondition(reset==nil && !fs.fileExists(atPath:root.path))
        print("PASS · isolated scope, stale edits rejected, recoverable replacement and reset, original intact")
        let dir=root.appendingPathComponent(key)
        try fs.createDirectory(at:dir,withIntermediateDirectories:true)
        let forged=dir.appendingPathComponent(String(repeating:"0",count:64)+".mov")
        try Data("edited".utf8).write(to:forged)
        expectFailure{_ = try store.find(key)}
        expectFailure{try store.reset(key,expected:forged,recycle:recycle)}
        try fs.createSymbolicLink(at:root.appendingPathComponent(other),withDestinationURL:dir)
        expectFailure{_ = try store.find(other)}
        print("PASS · damaged or redirected clips never play or get removed")
    }
}
