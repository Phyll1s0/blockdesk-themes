import AppKit
import CryptoKit

/// Opt-in Finder icons for the original workshop and its four known children.
/// Do not enumerate a user's documents or replace custom artwork.
final class FinderWorkbench {
    private struct Item: Codable {
        let node:UInt64
        let device:UInt64
        let original:Data?
        var installed:Data?
        var theme:Data?
    }
    private struct OldInstall:Decodable{
        struct Entry:Decodable{let path:String;let node:UInt64;let icon:Data?}
        let objects:[Entry]
    }
    private let fm=FileManager.default
    private let root:URL
    private let state:URL
    private let legacy:URL
    private let names=["","项目","笔记","影像","声音"]
    init(root:URL,support:URL=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]){
        self.root=root.standardizedFileURL
        state=support.appendingPathComponent("Blockdesk Workshop/FinderIcons.plist")
        legacy=support.appendingPathComponent("studio.blockdesk.desktop/Before.json")
    }
    private func read()throws->[String:Item]{
        if !fm.fileExists(atPath:state.path){return [:]}
        return try PropertyListDecoder().decode([String:Item].self,from:Data(contentsOf:state))
    }
    private func save(_ items:[String:Item])throws{
        try fm.createDirectory(at:state.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        try PropertyListEncoder().encode(items).write(to:state,options:.atomic)
    }
    private func identity(_ u:URL)->(UInt64,UInt64)?{
        guard u.resolvingSymlinksInPath().path==u.path,let a=try? fm.attributesOfItem(atPath:u.path),
              a[.type] as? FileAttributeType == .typeDirectory,
              let n=a[.systemFileNumber] as? NSNumber,let d=a[.systemNumber] as? NSNumber else{return nil}
        return (n.uint64Value,d.uint64Value)
    }
    // Read the icon resource, without altering hidden files or Finder settings.
    private func picture(_ u:URL)->Data?{
        let f=u.appendingPathComponent("Icon\r")
        guard let a=try? fm.attributesOfItem(atPath:f.path),a[.type] as? FileAttributeType == .typeRegular,
              let raw=try? Data(contentsOf:f.appendingPathComponent("..namedfork/rsrc"),options:.mappedIfSafe),
              raw.count<8*1024*1024,let range=raw.range(of:Data("icns".utf8)),
              range.upperBound+4<=raw.count else{return nil}
        let n=raw[range.upperBound..<range.upperBound+4].reduce(0){($0<<8)+Int($1)}
        guard n>8,range.lowerBound+n<=raw.count else{return nil}
        return raw.subdata(in:range.lowerBound..<range.lowerBound+n)
    }
    private func previous(_ u:URL,node:UInt64,icon:Data)->Bool{
        guard let data=try? Data(contentsOf:legacy),let old=try? JSONDecoder().decode(OldInstall.self,from:data) else{return false}
        return old.objects.contains{$0.node==node && $0.path==u.path && $0.icon?.range(of:icon) != nil}
    }
    private func icon(_ name:String)throws->NSImage{
        let size=NSSize(width:512,height:512)
        let data=try artData(size:size){
            let cg=NSGraphicsContext.current!.cgContext
            cg.scaleBy(x:5.12,y:5.12)
            drawFinderFolder(name:name,in:NSRect(x:0,y:0,width:100,height:100))
        }
        guard let img=NSImage(data:data) else{throw CocoaError(.fileReadCorruptFile)}
        return img
    }
    @discardableResult func sync(enabled:Bool)throws->Int{
        guard identity(root) != nil else{return 0}
        var records=try read()
        let theme=Data(SHA256.hash(data:Skin.current.source))
        var count=0
        for name in names{
            let url=name.isEmpty ? root:root.appendingPathComponent(name,isDirectory:true)
            guard let (node,device)=identity(url) else{continue}
            let now=picture(url)
            var r:Item
            if let existing=records[name]{
                guard existing.node==node,existing.device==device else{continue}
                if now==existing.original && !enabled{
                    records[name]=nil;try save(records);continue
                }
                guard let saved=existing.installed,let now=now,Data(SHA256.hash(data:now))==saved else{continue}
                r=existing
                if enabled,r.theme==theme{count+=1;continue}
            }else{
                guard enabled else{continue}
                if let now=now{
                    guard previous(url,node:node,icon:now),NSImage(data:now) != nil else{continue}
                }else{
                    guard !fm.fileExists(atPath:url.appendingPathComponent("Icon\r").path),
                          let info=try? url.resourceValues(forKeys:[.customIconKey]),info.customIcon==nil else{continue}
                }
                r=Item(node:node,device:device,original:now)
                records[name]=r;try save(records)
            }
            let image:NSImage?
            if enabled{image=try icon(name)}
            else if let old=r.original{guard let original=NSImage(data:old) else{continue};image=original}
            else{image=nil}
            guard let check=identity(url),check==(node,device),picture(url)==now,
                  NSWorkspace.shared.setIcon(image,forFile:url.path,options:[]) else{continue}
            if enabled,let actual=picture(url){
                r.installed=Data(SHA256.hash(data:actual));r.theme=theme;records[name]=r
            }else if !enabled,picture(url)==r.original{records[name]=nil}
            else{continue}
            try save(records);count+=1
        }
        return count
    }
}
