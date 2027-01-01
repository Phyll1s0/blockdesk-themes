import Foundation
import MetalKit

// Emit the app's premultiplied BGRA frames. No screen or microphone capture.
@main struct GateMovie {
    @MainActor static func main()throws{
        guard let renderer=GateRenderer() else{exit(2)}
        let poster:MTLTexture?
        let tuner=CommandLine.arguments[1]=="--tuner" ? GateTuner(channel:"07",duration:1.15):nil
        if tuner != nil {poster=nil}
        else if CommandLine.arguments[1]=="--selected"{
            guard let sky=GatePoster.current(device:renderer.device) else{
                FileHandle.standardError.write(Data("请先在景匣中选择一段锁屏动画。\n".utf8))
                exit(3)
            }
            poster=sky
        }else{
            let file=URL(fileURLWithPath:CommandLine.arguments[1])
            poster=try MTKTextureLoader(device:renderer.device).newTexture(URL:file,options:[.SRGB:false])
        }
        let w=1280,h=720,frames=Int((60*(tuner?.duration ?? GatePlayback.duration)).rounded())
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
        desc.usage=[.renderTarget];desc.storageMode = .shared
        let texture=renderer.device.makeTexture(descriptor:desc)!
        var pixels=[UInt8](repeating:0,count:w*h*4)
        // Hold the selected poster before the gate rises.
        for frame in (tuner==nil ? 4:0)...frames{
            autoreleasepool{
                let t=Double(frame)/Double(frames)
                precondition(renderer.draw(texture,t,poster:poster,tuner:tuner))
                texture.getBytes(&pixels,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0)
                FileHandle.standardOutput.write(Data(pixels))
            }
        }
    }
}
