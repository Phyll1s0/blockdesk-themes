import AppKit

/// Only explicit edits in the Mac desktop may reach persistent-apps. A
/// theme import, a refresh or enabling sync never writes the user's Dock.
final class DockMirror {
    typealias Tile=[String:Any]
    typealias Rows=[Tile]
    enum Edit {
        case insert([LakeApp]), remove(LakeApp), move(LakeApp,Int)
    }
    enum Issue:LocalizedError {
        case unavailable,managed,changed,invalid,ambiguous,failed,reload
        var errorDescription:String? {
            switch self {
            case .unavailable:return "暂时读不到系统 Dock，已保留原来的排列。"
            case .managed:return "此 Mac 的 Dock 排列受管理，无法修改。"
            case .changed:return "系统 Dock 刚刚变了。已重新读取，请再操作一次。"
            case .invalid:return "请选择本机上可运行的应用。访达的位置由 Mac 管理。"
            case .ambiguous:return "无法确定是哪个图标，请直接在系统 Dock 里调整。"
            case .failed:return "系统 Dock 没有确认这次修改，已重新读取实际排列。"
            case .reload:return "修改已保存。系统 Dock 尚未刷新，重新登录后请检查排列。"
            }
        }
    }
    private let read:()throws->Rows
    private let save:(Rows,Rows)throws->Void
    private(set) var snapshot:Rows?
    private var pending:DispatchWorkItem?
    var onVerified:((Issue?)->Void)?
    init(read:@escaping ()throws->Rows=NativePins.read,
         save:@escaping (Rows,Rows)throws->Void=NativePins.save) {
        self.read=read;self.save=save
    }
    func disconnect(_ catalog:LakeCatalog) {
        pending?.cancel();pending=nil
        snapshot=nil;catalog.mirror(nil)
    }
    @discardableResult func refresh(_ catalog:LakeCatalog)throws->Bool {
        let current=try read()
        if let snapshot,Self.same(snapshot,current){return false}
        catalog.mirror(current)
        snapshot=current
        return true
    }
    func edit(_ action:Edit,catalog:LakeCatalog)throws{
        guard let before=snapshot else{throw Issue.unavailable}
        let pins=catalog.list().filter{$0.pinned && $0.id.lowercased() != "com.apple.finder"}
        let visible=pins.map(\.id)
        let after=try Self.edited(action,in:before,visible:visible)
        guard !Self.same(before,after) else{return}
        do{
            try save(before,after)
            try refresh(catalog)
            verify(action,catalog:catalog,before:before,expected:after,visible:visible,retry:true)
        }catch{
            _=try? refresh(catalog)
            throw error
        }
    }

    // On exit, Dock can finish resolving a newly added item's bookmark
    // and flush the old order over a second edit. Only replay that specific
    // edit once, on fresh rows, when every GUID, app and path still matches
    // the previous order and macOS actually supplied a missing bookmark.
    static func sameLayout(_ a:Rows,_ b:Rows)->Bool{
        guard a.count==b.count else{return false}
        return zip(a,b).allSatisfy{old,new in
            if (old as NSDictionary).isEqual(to:new){return true}
            func path(_ row:Tile)->String?{
                guard let data=row["tile-data"] as? Tile,let file=data["file-data"] as? Tile,
                      let value=file["_CFURLString"] as? String,let url=URL(string:value),url.isFileURL else{return nil}
                return url.standardizedFileURL.path
            }
            return old["GUID"] as? Int != nil && old["GUID"] as? Int == new["GUID"] as? Int &&
                id(old) != nil && id(old)==id(new) && path(old) != nil && path(old)==path(new)
        }
    }
    static func finishedBookmark(_ a:Rows,_ b:Rows)->Bool{
        sameLayout(a,b) && zip(a,b).contains {old,new in
            (old["tile-data"] as? Tile)?["book"]==nil && (new["tile-data"] as? Tile)?["book"] is Data
        }
    }
    private func verify(_ action:Edit,catalog:LakeCatalog,before:Rows,expected:Rows,visible:[String],retry:Bool){
        pending?.cancel()
        let check=DispatchWorkItem{[weak self,weak catalog] in
            guard let self,let catalog else{return}
            self.pending=nil
            do{
                try self.refresh(catalog)
                guard let actual=self.snapshot else{throw Issue.unavailable}
                if Self.sameLayout(actual,expected) {self.onVerified?(nil);return}
                guard retry,Self.finishedBookmark(before,actual) else{throw Issue.changed}
                let rebased=try Self.edited(action,in:actual,visible:visible)
                try self.save(actual,rebased)
                try self.refresh(catalog)
                self.verify(action,catalog:catalog,before:actual,expected:rebased,visible:visible,retry:false)
            }catch{
                _=try? self.refresh(catalog)
                self.onVerified?(error as? Issue ?? .failed)
            }
        }
        pending=check
        DispatchQueue.main.asyncAfter(deadline:.now()+0.65,execute:check)
    }
    static func same(_ a:Rows,_ b:Rows)->Bool{(a as NSArray).isEqual(to:b)}
    static func id(_ item:Tile)->String?{
        guard item["tile-type"] as? String=="file-tile",let data=item["tile-data"] as? Tile else{return nil}
        if let id=data["bundle-identifier"] as? String,!id.isEmpty{return id}
        guard let file=data["file-data"] as? Tile,let text=file["_CFURLString"] as? String,
              let url=URL(string:text),url.isFileURL,url.pathExtension.lowercased()=="app" else{return nil}
        return Bundle(url:url)?.bundleIdentifier
    }
    static func edited(_ change:Edit,in rows:Rows,visible:[String])throws->Rows{
        var result=rows
        func permitted(_ app:LakeApp)->Bool {
            let reserved=["com.apple.finder","com.apple.dock","com.apple.systemuiserver","studio.blockdesk.workshop"]
            return !app.id.isEmpty && !app.id.hasPrefix("path:") && !reserved.contains(app.id.lowercased())
        }
        func index(_ app:LakeApp)throws->Int{
            guard permitted(app) else{throw Issue.invalid}
            let matches=rows.indices.filter{id(rows[$0])==app.id}
            guard matches.count==1,let i=matches.first else{throw Issue.ambiguous}
            return i
        }
        switch change{
        case .insert(let apps):
            for app in apps{
                let url=app.url.standardizedFileURL
                guard permitted(app),url.isFileURL,url.pathExtension.lowercased()=="app",
                      let bundle=Bundle(url:url),bundle.bundleIdentifier==app.id,
                      let binary=bundle.executableURL,FileManager.default.isExecutableFile(atPath:binary.path)
                else{throw Issue.invalid}
                if result.contains(where:{id($0)==app.id}){continue}
                let file:Tile=["_CFURLString":url.absoluteString,"_CFURLStringType":15]
                let data:Tile=["file-data":file,"file-type":41,"bundle-identifier":app.id,
                               "file-label":url.deletingPathExtension().lastPathComponent]
                var guid=Int.random(in:1...Int(Int32.max))
                while result.contains(where:{$0["GUID"] as? Int==guid}){guid=Int.random(in:1...Int(Int32.max))}
                result.append(["GUID":guid,"tile-type":"file-tile","tile-data":data])
            }
        case .remove(let app):
            result.remove(at:try index(app))
        case .move(let app,let delta):
            let old=try index(app)
            let ids=Set(visible)
            let slots=rows.indices.filter{idx in id(rows[idx]).map(ids.contains) ?? false}
            guard let start=slots.firstIndex(of:old),slots.compactMap({id(rows[$0])})==visible else{
                throw Issue.ambiguous
            }
            let target=min(slots.count-1,max(0,start+delta))
            var tiles=slots.map{rows[$0]}
            let moving=tiles.remove(at:start)
            tiles.insert(moving,at:target)
            // Preserve opaque bookmarks, GUIDs, spacer tiles, unavailable
            // applications and their positions. Only reorder known slots.
            for (i,tile) in zip(slots,tiles){result[i]=tile}
        }
        return result
    }
}

private enum NativePins {
    private static let domain="com.apple.dock" as CFString
    private static let key="persistent-apps" as CFString
    private static func editable()->Bool{
        !CFPreferencesAppValueIsForced(key,domain) &&
        CFPreferencesCopyValue(key,domain,kCFPreferencesCurrentUser,kCFPreferencesCurrentHost)==nil &&
        !["contents-immutable","static-only"].contains{(CFPreferencesCopyAppValue($0 as CFString,domain) as? NSNumber)?.boolValue==true}
    }
    static func read()throws->DockMirror.Rows{
        guard CFPreferencesAppSynchronize(domain),
              let rows=CFPreferencesCopyAppValue(key,domain) as? DockMirror.Rows else{throw DockMirror.Issue.unavailable}
        return rows
    }
    static func save(_ before:DockMirror.Rows,_ after:DockMirror.Rows)throws{
        guard let pid=DockSession.dockProcess() else{throw DockMirror.Issue.unavailable}
        let current=try read()
        guard editable() else{throw DockMirror.Issue.managed}
        guard let local=CFPreferencesCopyValue(key,domain,kCFPreferencesCurrentUser,kCFPreferencesAnyHost) as? DockMirror.Rows,
              DockMirror.same(current,before),DockMirror.same(local,before) else{throw DockMirror.Issue.changed}
        // A single preference, no import/export of the domain. Never restore
        // an older snapshot over someone else's newer change.
        CFPreferencesSetValue(key,after as CFArray,domain,kCFPreferencesCurrentUser,kCFPreferencesAnyHost)
        guard CFPreferencesSynchronize(domain,kCFPreferencesCurrentUser,kCFPreferencesAnyHost),
              DockMirror.same(try read(),after) else{throw DockMirror.Issue.failed}
        guard DockSession.reloadDock(pid) else{throw DockMirror.Issue.reload}
    }
}
