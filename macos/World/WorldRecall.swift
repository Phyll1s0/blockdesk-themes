import Foundation

/// Only the validated local library can supply a remembered selection. Never
/// infer authority over other apps from a world ID, a file name or a manifest.
struct WorldRecall:Equatable {
    let key:String
    let revision:Int64
    let selected,targets:[String]
    let replace,native,workspace,asPack:Bool
    var immediate:Bool {workspace || asPack}
    let look:String

    init?(key:String,revision:Int64,components:[String],selected:[String],
          targets:[String],replace:Bool,native:Bool,look:String,workspace:Bool=false,asPack:Bool=false){
        let ids=Set(selected)
        guard key.utf8.count==64,key.utf8.allSatisfy({(48...57).contains($0) || (97...102).contains($0)}),
              !selected.isEmpty,ids.count==selected.count,ids.isSubset(of:components),
              ids.isSubset(of:WorldScope.rows.map(\.id)),!ids.contains("items"),
              !ids.contains("lock") || native,!replace || ids.contains("desktop"),
              !workspace || (!replace && !native && ids.contains("desktop") &&
                ids.isSubset(of:["desktop","bars","finder","terminal","apps"])),
              !asPack || (!workspace && !replace && ids.contains("desktop") && native==ids.contains("lock") &&
                ids.isSubset(of:["desktop","bars","finder","terminal","apps","lock","entry"])),
              asPack || workspace || replace || !ids.isSubset(of:["desktop","bars"]) else{return nil}
        self.key=key;self.revision=revision;self.selected=selected;self.targets=targets
        self.replace=replace;self.native=native;self.look=look;self.workspace=workspace;self.asPack=asPack
    }
    var arguments:[String]{["switch",key,"--revision",String(revision)]}
    struct Review:Decodable {
        struct Row:Decodable {let key,name,status,detail:String}
        let digest:String
        let rows:[Row]
        let selected:[String]
        let replace:Bool
        var workspace:Bool?=nil
        var asPack:Bool?=nil
        let roles:[WorldEngine.Info.Role]?
    }
    func confirmation(_ review:Review)throws ->String{
        guard review.digest==key,review.selected==selected,review.replace==replace,(review.workspace ?? false)==workspace,(review.asPack ?? false)==asPack,
              review.rows.count==selected.count,Set(review.rows.map(\.key))==Set(selected) else{
            throw Skin.Invalid("已保存的选择有变化，请重新打开主题。")
        }
        guard review.roles?.contains(where:\.blocked) != true else{throw Skin.Invalid("这套主题含有当前 Mac 无法启用的必需项。")}
        let skipped=review.rows.filter{$0.status != "ready" && $0.status != "same"}
        guard skipped.isEmpty else{throw Skin.Invalid(skipped.map{$0.name+" · "+$0.detail}.joined(separator:"\n"))}
        let changing=review.rows.filter{$0.status=="ready"}.map(\.name)
        let same=review.rows.filter{$0.status=="same"}.map(\.name)
        var lines=[String]()
        if !changing.isEmpty{lines.append("将更新"+changing.joined(separator:"、")+"。")}
        if !same.isEmpty{lines.append(same.joined(separator:"、")+"已就位。")}
        if selected.contains("apps"){
            lines.append("应用配色 · "+(look=="light" ? "浅色":"深色")+" · "+targets.joined(separator:"、"))
        }
        if selected.contains("desktop"){lines.append("将启动景匣桌面并按本机设置隐藏系统 Dock。")}
        if selected.contains("lock"){lines.append("锁屏会同时更换系统墙纸。")}
        if selected.contains("entry"){lines.append("登录或解锁后将播放包里的片段。")}
        if selected.contains("chrome"){lines.append("Chrome 只导出组件，仍需在浏览器中启用。")}
        lines.append(workspace ? "联动换装。保留锁屏、登录项和个人视频。":replace ? "已选整套切换。将收起未选择的访达背景、终端、应用配色、进入动画和系统墙纸效果。":"保留其他设置。")
        return lines.joined(separator:"\n")
    }
}
