import AppKit

/// A denser illustrated inventory for serif grid launchers. A custom layout
/// or explicit item frames keep the author's own renderer.
enum WorldAlbum {
    static let columns=8,rows=5,pageSize=columns*rows
    static let search=NSRect(x:557,y:89,width:254,height:35)
    static func tile(_ i:Int,spacing:CGFloat)->NSRect{
        let gap=max(6,min(13,spacing*0.72))
        let width=(762-gap*CGFloat(columns-1))/CGFloat(columns)
        return NSRect(x:49+CGFloat(i%columns)*(width+gap),y:137+CGFloat(i/columns)*100,
                      width:width,height:91)
    }
    static func quick(_ i:Int)->NSRect{.init(x:54+CGFloat(i)*76,y:698,width:61,height:61)}
}

extension WorldCanvas {
    var showsAlbum:Bool{
        guard surface == .inventory,let recipe=theme.recipe,recipe.layout==nil else{return false}
        let style=recipe.style("launcher",phase)
        return style.font=="serif" && style.layout=="grid" && style.shape != "pixel" &&
            recipe.style("app-icons",phase).shape != "pixel" &&
            recipe.image("app-icons","frame",phase)==nil && recipe.image("launcher","frame",phase)==nil
    }
    func albumControls(_ set:(WorldHit,NSRect,String)->Void){
        set(.themes,.init(x:40,y:12,width:236,height:56),"切换主题，当前是"+theme.name)
        for (i,g) in WorldGroup.allCases.enumerated(){
            set(.group(g),.init(x:289+CGFloat(i)*80,y:8,width:76,height:62),g.rawValue)
        }
        let times:[WorldPhase?]=[nil]+theme.phases
        for (i,p) in times.enumerated(){
            set(.phase(p),.init(x:805+CGFloat(i)*43,y:18,width:40,height:42),p?.title ?? "跟随当前时段")
        }
        set(.scene,.init(x:1055,y:18,width:121,height:42),"回到场景")
        set(.close,.init(x:1195,y:17,width:43,height:43),"回到桌面  ⌘W")
        if !inventory.query.isEmpty {set(.clear,.init(x:777,y:92,width:29,height:29),"清除搜索")}
        for (i,a) in inventory.visible.enumerated(){
            set(.app(i),WorldAlbum.tile(i,spacing:iconSpacing),"打开"+a.title+"，右键切换常用")
        }
        if inventory.page>0 {set(.previousPage,.init(x:333,y:635,width:37,height:37),"上一页")}
        if inventory.page+1<inventory.pages {set(.nextPage,.init(x:478,y:635,width:37,height:37),"下一页")}
        if let app=inventory.selected{
            set(.launch,.init(x:862,y:552,width:263,height:49),"打开"+app.title)
            set(.star,.init(x:1140,y:552,width:50,height:49),inventory.slot(of:app.id) == nil ? "加入常用":"移出常用")
        }
        for i in 0..<WorldInventory.slots {
            let name=inventory.app(at:i).map{"打开"+$0.title+"  ⌘\(i+1) · 右键移出"} ?? "为第 \(i+1) 格选择应用"
            set(.quick(i),WorldAlbum.quick(i),name)
        }
        set(.previousWorld,.init(x:689,y:710,width:39,height:39),"上一个主题")
        set(.nextWorld,.init(x:761,y:710,width:39,height:39),"下一个主题")
        set(.scope,.init(x:835,y:696,width:194,height:60),"查看主题包含的组件和切换范围")
        if canApply && !applied && theme.file != nil && theme.supported {
            set(.apply,.init(x:1049,y:706,width:175,height:44),"仅应用桌面和包内主题栏")
        }else if canUndo{set(.undo,.init(x:1049,y:706,width:175,height:44),"撤销切换")}
        else if canReview && packageAvailable{set(.review,.init(x:1049,y:706,width:175,height:44),"选择主题组件")}
    }
}
