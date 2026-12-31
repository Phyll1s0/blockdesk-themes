import AppKit

enum WorldContrast {
    static func light(_ color:Int)->Double {
        func linear(_ shift:Int)->Double{
            let v=Double(color >> shift & 255)/255
            return v<=0.04045 ? v/12.92:pow((v+0.055)/1.055,2.4)
        }
        return linear(16)*0.2126+linear(8)*0.7152+linear(0)*0.0722
    }
    static func ratio(_ a:Int,_ b:Int)->Double{
        let x=light(a),y=light(b)
        return (max(x,y)+0.05)/(min(x,y)+0.05)
    }
    static func ink(_ candidates:[Int],on background:Int,minimum:Double=4.5)->Int {
        if let match=candidates.first(where:{ratio($0,background)>=minimum}){return match}
        return ratio(0,background)>ratio(0xffffff,background) ? 0:0xffffff
    }

    /// Sample the central face, ignoring the ornamental border. Composite
    /// transparency over the same surface used behind the glyph.
    static func face(_ plate:NSImage?,over surface:Int)->Int {
        guard let plate,let cg=plate.cgImage(forProposedRect:nil,context:nil,hints:nil),
              let space=CGColorSpace(name:CGColorSpace.sRGB) else{return surface}
        var bytes=[UInt8](repeating:0,count:36)
        return bytes.withUnsafeMutableBytes{ buffer in
            guard let ctx=CGContext(data:buffer.baseAddress,width:3,height:3,bitsPerComponent:8,
                bytesPerRow:12,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return surface}
            let rect=CGRect(x:0,y:0,width:3,height:3)
            ctx.setFillColor(lakeColor(surface).cgColor);ctx.fill(rect)
            ctx.interpolationQuality = .high
            ctx.draw(cg,in:rect)
            let rgb=buffer.bindMemory(to:UInt8.self)
            return (Int(rgb[16]) << 16) | (Int(rgb[17]) << 8) | Int(rgb[18])
        }
    }
}
