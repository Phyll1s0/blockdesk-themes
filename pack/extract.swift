import Foundation
import CoreGraphics
import ImageIO

// Analyze local artwork only. The original image and dominant swatches never leave the device.
enum SwatchSampler {
    struct Bin {var r=0,g=0,b=0,count=0}
    static func colors(_ image:CGImage)->[String] {
        let side=96
        var pixels=[UInt8](repeating:0,count:side*side*4)
        pixels.withUnsafeMutableBytes{ptr in
            guard let ctx=CGContext(data:ptr.baseAddress,width:side,height:side,bitsPerComponent:8,bytesPerRow:side*4,
               space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else{return}
            ctx.interpolationQuality = .medium
            ctx.draw(image,in:CGRect(x:0,y:0,width:side,height:side))
        }
        var bins=[Int:Bin]()
        for i in stride(from:0,to:pixels.count,by:4) where pixels[i+3]>=192{
            let a=Int(pixels[i+3]),r=Int(pixels[i])*255/a,g=Int(pixels[i+1])*255/a,b=Int(pixels[i+2])*255/a
            let id=(r>>5)*64+(g>>5)*8+(b>>5)
            var bin=bins[id,default:Bin()]
            bin.r+=r;bin.g+=g;bin.b+=b;bin.count+=1
            bins[id]=bin
        }
        var pool=bins.keys.sorted().compactMap{key->(r:Int,g:Int,b:Int,weight:Double)? in
            let bin=bins[key]!,n=bin.count
            guard n>=3 else{return nil}
            let r=bin.r/n,g=bin.g/n,b=bin.b/n
            let sat=Double(max(r,g,b)-min(r,g,b))/255
            let brightness=Double(max(r,g,b)+min(r,g,b))/510
            let score=sqrt(Double(n))*(0.06+sat)*(1-abs(brightness-0.58))
            return (r,g,b,score)
        }
        var result=[String]()
        while !pool.isEmpty && result.count<6{
            let best=pool.max{$0.weight<$1.weight}!
            result.append(String(format:"#%02X%02X%02X",best.r,best.g,best.b))
            pool.removeAll{item in
                let dr=item.r-best.r,dg=item.g-best.g,db=item.b-best.b
                return dr*dr+dg*dg+db*db<74*74
            }
        }
        return result
    }
    static func file(_ url:URL)->[String]{
        guard let source=CGImageSourceCreateWithURL(url as CFURL,nil),CGImageSourceGetCount(source)==1,
              let cg=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:320] as CFDictionary) else{return []}
        return colors(cg)
    }
}
