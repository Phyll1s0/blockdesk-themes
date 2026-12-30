// The theme editor and the Finder helper draw the same colored icons.
import AppKit

enum FileMark {
    enum DrawingError:Error{case image}
    static let symbols=["folder":"folder.fill","pdf":"doc.richtext","image":"photo",
        "text":"text.alignleft","document":"doc.text","spreadsheet":"tablecells","presentation":"rectangle.on.rectangle",
        "code":"chevron.left.forwardslash.chevron.right","audio":"waveform","video":"play.fill",
        "archive":"archivebox","font":"textformat","design":"pencil.tip","book":"book"]
    static func draw(_ type:String,_ color:NSColor,_ style:String)throws->NSImage{
        let size=NSSize(width:512,height:512)
        guard let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:512,pixelsHigh:512,bitsPerSample:8,
            samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0),
            let ctx=NSGraphicsContext(bitmapImageRep:rep) else{throw DrawingError.image}
        rep.size=size
        NSGraphicsContext.saveGraphicsState()
        defer{NSGraphicsContext.restoreGraphicsState()}
        NSGraphicsContext.current=ctx
        let cg=ctx.cgContext
        cg.scaleBy(x:5.12,y:5.12)
        func mixed(_ amount:CGFloat,_ shade:NSColor)->NSColor{color.blended(withFraction:amount,of:shade) ?? color}
        func fill(_ p:NSBezierPath,_ row:[NSColor],_ angle:CGFloat = -90){
            NSGradient(colors:row)?.draw(in:p,angle:angle)
        }
        func rim(_ p:NSBezierPath,_ tint:NSColor,_ width:CGFloat){
            tint.setStroke();p.lineWidth=width;p.stroke()
        }
        func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat)->NSBezierPath{
            NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r)
        }
        func shadow(_ draw:()->Void){
            cg.saveGState();cg.setShadow(offset:CGSize(width:0,height:-2.5),blur:3.1,color:mixed(0.54,.black).withAlphaComponent(0.44).cgColor)
            draw();cg.restoreGState()
        }
        let light=style=="paper",folder=type=="folder"
        let ink=mixed(0.68,.black),pale=mixed(0.87,.white)
        if folder {
            let rear=NSBezierPath()
            rear.move(to:.init(x:6,y:23));rear.line(to:.init(x:6,y:77))
            rear.curve(to:.init(x:15,y:86),controlPoint1:.init(x:6,y:83),controlPoint2:.init(x:8,y:86))
            rear.line(to:.init(x:35,y:86))
            rear.curve(to:.init(x:55,y:78),controlPoint1:.init(x:45,y:86),controlPoint2:.init(x:44,y:78))
            rear.line(to:.init(x:85,y:78))
            rear.curve(to:.init(x:94,y:69),controlPoint1:.init(x:92,y:78),controlPoint2:.init(x:94,y:76))
            rear.line(to:.init(x:94,y:23));rear.close()
            shadow{fill(rear,[color,mixed(0.45,.black)])}
            fill(rect(12,24,76,47,5),[pale,mixed(0.4,.white)])
            fill(rect(15,22,71,44,4),[.white,pale])
            let front=rect(5,13,90,49,8)
            shadow{fill(front,light ? [pale,mixed(0.24,.white)]:[mixed(0.34,.white),color,mixed(0.25,.black)],-72)}
            rim(front,.white.withAlphaComponent(0.5),0.65)
            fill(rect(12,57,48,1,0.5),[.white.withAlphaComponent(0.7),.white.withAlphaComponent(0.01)],0)
        }else{
            let page=rect(16,7,68,86,11)
            shadow{fill(page,light ? [.white,pale]:[mixed(0.25,.white),color,mixed(0.32,.black)],-72)}
            rim(page,.white.withAlphaComponent(0.65),0.75)
            let tab=rect(23,73,27,7,3.5)
            fill(tab,light ? [color,mixed(0.24,.black)]:[.white,pale],-18)
            fill(rect(23,65,45,2,1),[ink.withAlphaComponent(0.35),ink.withAlphaComponent(0.05)],0)
        }
        guard let symbol=symbols[type] else{throw DrawingError.image}
        let name=folder ? "sparkles":symbol
        let config=NSImage.SymbolConfiguration(pointSize:36,weight:.semibold)
            .applying(.init(paletteColors:[light ? ink:.white,light ? color:pale]))
        guard let glyph=NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(config) else{throw DrawingError.image}
        let scale=min(40/glyph.size.width,(folder ? 29:34)/glyph.size.height)
        let w=glyph.size.width*scale,h=glyph.size.height*scale
        glyph.draw(in:NSRect(x:50-w/2,y:(folder ? 37:38)-h/2,width:w,height:h))
        let image=NSImage(size:size);image.addRepresentation(rep)
        return image
    }
}
