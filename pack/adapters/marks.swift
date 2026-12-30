// Produce preview artwork and let AppKit encode icons on disposable files.
// This process never calls setIcon on a user's documents or directories.
import AppKit
import ImageIO

private let files=FileManager.default
enum Invalid:Error{case request,image,encoding}
struct Rule:Decodable{var color:String?;var icon:Bool?}
struct Spec:Decodable{var style:String?;let rules:[String:Rule]}

private func render(_ spec:URL,_ out:URL,_ forks:Bool)throws{
    let data=try JSONDecoder().decode(Spec.self,from:Data(contentsOf:spec))
    for (type,rule) in data.rules {
        guard FileMark.symbols[type] != nil else{throw Invalid.request}
        let image:NSImage
        if rule.icon==true{
            let file=spec.deletingLastPathComponent().appendingPathComponent("icon-"+type+".png")
            guard let src=CGImageSourceCreateWithURL(file as CFURL,nil),CGImageSourceGetCount(src)==1,
                  let cg=CGImageSourceCreateImageAtIndex(src,0,nil),cg.width==cg.height,(128...1024).contains(cg.width) else{throw Invalid.image}
            image=NSImage(cgImage:cg,size:NSSize(width:cg.width,height:cg.height))
        }else if let text=rule.color,text.count==7,let rgb=Int(text.dropFirst(),radix:16){
            func c(_ shift:Int)->CGFloat{CGFloat(rgb>>shift & 255)/255}
            image=try FileMark.draw(type,NSColor(srgbRed:c(16),green:c(8),blue:c(0),alpha:1),data.style ?? "glass")
        }else{continue}
        guard let tiff=image.tiffRepresentation,let png=NSBitmapImageRep(data:tiff)?.representation(using:.png,properties:[:]) else{throw Invalid.encoding}
        try png.write(to:out.appendingPathComponent("icon-"+type+".png"),options:.withoutOverwriting)
        if forks{
            let scratch=out.appendingPathComponent(type+".tmp")
            try Data().write(to:scratch,options:.withoutOverwriting)
            defer{try? files.removeItem(at:scratch)}
            guard NSWorkspace.shared.setIcon(image,forFile:scratch.path,options:[]) else{throw Invalid.encoding}
            let fork=try Data(contentsOf:scratch.appendingPathComponent("..namedfork/rsrc"))
            guard fork.count<8*1024*1024,fork.range(of:Data("icns".utf8)) != nil else{throw Invalid.encoding}
            try fork.write(to:out.appendingPathComponent(type+".rsrc"),options:.withoutOverwriting)
        }
    }
}

// Metadata only. A second, descriptor-based check binds every edit to this preview.
private func eligible(_ root:URL)throws->[String]{
    let keys:Set<URLResourceKey>=[.isPackageKey,.isAliasFileKey,.isHiddenKey,.isSymbolicLinkKey,.isUbiquitousItemKey,
                                  .isReadableKey,.isWritableKey,.isRegularFileKey,.isDirectoryKey,.isUserImmutableKey]
    let folder=try root.resourceValues(forKeys:[.isPackageKey,.isDirectoryKey,.isSymbolicLinkKey,.isUbiquitousItemKey])
    guard folder.isDirectory==true,folder.isPackage != true,folder.isSymbolicLink != true,folder.isUbiquitousItem != true else{throw Invalid.request}
    let list=try files.contentsOfDirectory(at:root,includingPropertiesForKeys:Array(keys),options:[.skipsHiddenFiles,.skipsSubdirectoryDescendants])
    guard list.count<=2000 else{throw Invalid.request}
    return list.compactMap{file in
        guard let r=try? file.resourceValues(forKeys:keys),r.isPackage != true,r.isAliasFile != true,
              r.isHidden != true,r.isSymbolicLink != true,r.isUbiquitousItem != true,r.isUserImmutable != true,
              r.isReadable==true,r.isWritable==true,r.isRegularFile==true || r.isDirectory==true else{return nil}
        return file.lastPathComponent
    }
}

private func main()throws{
    let args=CommandLine.arguments
    guard args.count>=3,geteuid() != 0 else{throw Invalid.request}
    let url=URL(fileURLWithPath:args[2])
    switch args[1]{
    case "eligible":
        FileHandle.standardOutput.write(try JSONEncoder().encode(eligible(url)))
    case "icons","preview":
        guard args.count==4 else{throw Invalid.request}
        try render(url,URL(fileURLWithPath:args[3]),args[1]=="icons")
    case "refresh":
        NSWorkspace.shared.noteFileSystemChanged(url.path)
    default:throw Invalid.request
    }
}
do{try main()}catch{fputs("无法生成图标或读取此本机文件夹。\n",stderr);exit(1)}
