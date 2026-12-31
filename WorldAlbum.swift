import AppKit

/// A denser illustrated inventory for serif grid launchers. A custom layout
/// or explicit item frames keep the author's own renderer.
enum WorldAlbum {
    static let columns=8,rows=5,pageSize=columns*rows
    static let search=NSRect(x:905,y:16,width:206,height:35)
    static let grid=NSRect(x:72,y:90,width:740,height:545)
    static let paper=NSRect(x:860,y:90,width:346,height:387)
    static func tile(_ i:Int,spacing:CGFloat)->NSRect{
        let gap=max(8,min(17,spacing))
        let width=(grid.width-gap*CGFloat(columns-1))/CGFloat(columns)
        let height=(grid.height-gap*CGFloat(rows-1))/CGFloat(rows)
        return NSRect(x:grid.minX+CGFloat(i%columns)*(width+gap),
                      y:grid.minY+CGFloat(i/columns)*(height+gap),width:width,height:height)
    }
    static func quick(_ i:Int)->NSRect{.init(x:862+CGFloat(i)*43.5,y:524,width:38,height:45)}
}

extension WorldTheme {
    func illustrated(at phase:WorldPhase)->Bool{
        guard let recipe,recipe.layout==nil else{return false}
        let style=recipe.style("launcher",phase)
        return style.font=="serif" && style.layout=="grid" && style.shape != "pixel" &&
            recipe.style("app-icons",phase).shape != "pixel" &&
            recipe.image("app-icons","frame",phase)==nil && recipe.image("launcher","frame",phase)==nil
    }
}
extension WorldCanvas {
    var showsAlbum:Bool{surface == .inventory && theme.illustrated(at:phase)}
    func albumControls(_ set:(WorldHit,NSRect,String)->Void){
        set(.themes,.init(x:112,y:649,width:227,height:42),"切换主题，当前是"+theme.name)
        set(.previousWorld,.init(x:66,y:649,width:42,height:42),"上一个主题")
        set(.nextWorld,.init(x:343,y:649,width:42,height:42),"下一个主题")
        for (i,g) in WorldGroup.allCases.enumerated(){
            set(.group(g),.init(x:395+CGFloat(i)*80,y:3,width:60,height:60),g.rawValue)
        }
        let times:[WorldPhase?]=[nil]+theme.phases
        for (i,p) in times.enumerated(){
            set(.phase(p),.init(x:405+CGFloat(i)*39,y:652,width:36,height:36),p?.title ?? "跟随当前时段")
        }
        set(.scene,.init(x:1126,y:12,width:43,height:43),"回到场景")
        set(.close,.init(x:1190,y:12,width:43,height:43),"回到桌面  ⌘W")
        if !inventory.query.isEmpty {set(.clear,.init(x:WorldAlbum.search.maxX-34,y:19,width:29,height:29),"清除搜索")}
        for (i,a) in inventory.visible.enumerated(){
            set(.app(i),WorldAlbum.tile(i,spacing:iconSpacing),"打开"+a.title+"，右键切换常用")
        }
        if inventory.page>0 {set(.previousPage,.init(x:10,y:323,width:49,height:95),"上一页")}
        if inventory.page+1<inventory.pages {set(.nextPage,.init(x:1220,y:323,width:49,height:95),"下一页")}
        if let app=inventory.selected{
            set(.launch,.init(x:1040,y:716,width:166,height:44),"打开"+app.title)
            set(.star,.init(x:852,y:716,width:166,height:44),inventory.slot(of:app.id) == nil ? "加入常用":"移出常用")
        }
        for i in 0..<WorldInventory.slots {
            let name=inventory.app(at:i).map{"打开"+$0.title+"  ⌘\(i+1) · 右键移出"} ?? "为第 \(i+1) 格选择应用"
            set(.quick(i),WorldAlbum.quick(i),name)
        }
        set(.scope,.init(x:861,y:647,width:345,height:44),"查看主题包含的组件和切换范围")
        let action=NSRect(x:640,y:716,width:171,height:44)
        if canApply && !applied && theme.file != nil && theme.supported {
            set(.apply,action,"仅应用桌面和包内主题栏")
        }else if canUndo{set(.undo,action,"撤销切换")}
        else if canReview && packageAvailable{set(.review,action,"选择主题组件")}
    }
}
