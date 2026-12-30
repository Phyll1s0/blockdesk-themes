import AppKit
import Darwin

// Only the embedded desktop helper writes this defaults domain. Each source
// owns one small value. Image bytes never enter preferences or notifications.
struct SceneProfiles {
    static let prefix="SceneDesignV1."
    static let standard=SceneProfiles(defaults:.standard,lock:FileManager.default.temporaryDirectory.appendingPathComponent("studio.blockdesk.design.lock"))
    let defaults:UserDefaults
    let lock:URL
    private var hasLegacy:Bool{
        defaults.data(forKey:"DesktopMotionTuning") != nil ||
        defaults.object(forKey:"DisableDesktopMotion") != nil ||
        defaults.object(forKey:"DockSize") != nil
    }
    private func exclusive<T>(_ job:() throws ->T)throws->T{
        let fd=open(lock.path,O_WRONLY|O_CLOEXEC|O_CREAT|O_NOFOLLOW|O_NONBLOCK,0o600)
        guard fd>=0 else{throw Skin.Invalid("无法取得桌面设置的写入权限。")}
        defer{close(fd)}
        var info=stat()
        guard fstat(fd,&info)==0,(info.st_mode & S_IFMT)==S_IFREG,info.st_uid==getuid(),info.st_nlink==1,
              flock(fd,LOCK_EX|LOCK_NB)==0 else{throw Skin.Invalid("正在保存其他改动，请稍后再试。")}
        defer{flock(fd,LOCK_UN)}
        defaults.synchronize()
        return try job()
    }
    func load(_ base:Skin,legacy:Bool=false)throws->SceneRevision{
        let key=SceneRevision.key(for:base)
        if let object=defaults.object(forKey:Self.prefix+key){
            guard let data=object as? Data,
                  let saved=try? SceneRevision.decode(SceneRevision.self,data),
                  saved.id==key,UUID(uuidString:saved.revision) != nil,
                  (try? saved.design.validated(for:base)) != nil else{
                throw Skin.Invalid("此主题的本地设置不能读取，已保留原记录。")
            }
            return saved
        }
        var design=SceneDesign(skin:base)
        if legacy && hasLegacy{
            if let old=defaults.data(forKey:"DesktopMotionTuning"),let tuning=try? DesktopMotion.Tuning.parse(old){
                design.appearance.tuning=tuning
            }
            design.appearance.enabled = !defaults.bool(forKey:"DisableDesktopMotion")
            let size=defaults.integer(forKey:"DockSize")
            if DockScale.presets.contains(size){design.appearance.dockSize=size}
            // Existing light shortcuts retain their previous meaning.
            design.localLight=false
        }
        return .init(id:key,revision:"default",design:design)
    }
    private func write(_ base:Skin,_ revision:SceneRevision)throws->SceneRevision{
        let design=try revision.design.validated(for:base)
        let next=SceneRevision(id:revision.id,revision:UUID().uuidString,design:design)
        let data=try JSONEncoder().encode(next)
        guard try SceneRevision.decode(SceneRevision.self,data)==next else{throw Skin.Invalid("无法核验桌面设置。")}
        defaults.set(data,forKey:Self.prefix+next.id)
        guard defaults.synchronize(),try load(base)==next else{throw Skin.Invalid("桌面设置没有保存成功。")}
        return next
    }
    func migrate(_ active:Skin)throws{
        guard hasLegacy else{return}
        try exclusive {
            guard hasLegacy else{return}
            let prior=try load(active,legacy:true)
            if prior.revision=="default" { _=try write(active,prior) }
            for key in ["DisableDesktopMotion","DesktopMotionTuning","DockSize"]{defaults.removeObject(forKey:key)}
            defaults.synchronize()
        }
    }
    @discardableResult
    func update(_ base:Skin,expected:SceneRevision?=nil,
                _ edit:(inout SceneDesign)throws->Void)throws->SceneRevision{
        try exclusive{
            var old=try load(base)
            if let expected,old.id != expected.id || old.revision != expected.revision{
                throw Skin.Invalid("主题或设置已经变化。请重新打开编辑器，原有改动未被覆盖。")
            }
            try edit(&old.design)
            return try write(base,old)
        }
    }
}

// The live host caches decoded pictures. A slider change should not decode
// multi-megabyte PNGs or recreate the Dock on each status request.
enum LiveDesign {
    private(set) static var base=Skin.lake
    private(set) static var snapshot=SceneRevision(id:"",revision:"default",design:SceneDesign(skin:.lake))
    static var value:SceneDesign{snapshot.design}
    static func select(_ skin:Skin){
        base=skin
        do{
            try SceneProfiles.standard.migrate(skin)
            snapshot=try SceneProfiles.standard.load(skin)
        }catch{
            NSLog("Scene settings: %@",error.localizedDescription)
            snapshot=SceneRevision(id:SceneRevision.key(for:skin),revision:"default",design:SceneDesign(skin:skin))
        }
        Skin.current=value.rendering(skin)
    }
    static func reload()throws{
        let defaults=SceneProfiles.standard.defaults
        defaults.synchronize()
        let object=defaults.data(forKey:SceneProfiles.prefix+snapshot.id)
        if object==nil && snapshot.revision=="default"{return}
        if let object,let result=try? SceneRevision.decode(SceneRevision.self,object),
           result.id==snapshot.id,UUID(uuidString:result.revision) != nil {
            guard result.revision != snapshot.revision else{return}
            _=try result.design.validated(for:base)
            snapshot=result
        }else{
            snapshot=try SceneProfiles.standard.load(base)
        }
        let night=Skin.current.barNight
        Skin.current=value.rendering(base);Skin.current.barNight=night
    }
    static func update(_ changes:(inout SceneDesign)->Void)throws{
        snapshot=try SceneProfiles.standard.update(base,expected:snapshot,changes)
        let night=Skin.current.barNight
        Skin.current=value.rendering(base);Skin.current.barNight=night
        DesktopMotion.notify()
    }
}
