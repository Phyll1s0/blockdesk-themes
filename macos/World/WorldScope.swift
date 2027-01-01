import AppKit

/// Show the contents independently of the two components quick switching
/// handles. Availability is a manifest fact, not a claim that a host adapter
/// has installed anything or obtained permission.
enum WorldScope {
    struct Row {
        let id,title,detail:String
        init(_ id:String,_ title:String,_ detail:String){self.id=id;self.title=title;self.detail=detail}
        var quick:Bool{id=="desktop" || id=="bars"}
        func state(in keys:[String])->String{
            if keys.isEmpty{return "未读取"}
            if !keys.contains(id){return "未包含"}
            if quick{return "随桌面切换"}
            if id=="chrome"{return "另选 · 导出"}
            return "另选"
        }
    }
    static let panel=NSRect(x:308,y:75,width:664,height:650)
    static let rows:[Row]=[
        .init("desktop","桌面与图鉴","场景、物件和应用图鉴"),
        .init("bars","桌面上沿与 Dock","主题图案和应用图标"),
        .init("finder","访达背景","文件夹窗口的背景图"),
        .init("items","文件外观","需选择文件或文件夹"),
        .init("terminal","终端","终端配置和背景"),
        .init("apps","应用配色","可选择适配的应用"),
        .init("chrome","Chrome","导出后在浏览器内启用"),
        .init("lock","动态锁屏","系统墙纸或屏保，视系统支持而定"),
        .init("entry","登录与解锁","验证通过后播放片段")
    ]
}
extension WorldCanvas{
    func scopeControls(_ set:(WorldHit,NSRect,String)->Void){
        set(.back,.init(x:904,y:104,width:40,height:40),"返回  Esc")
        if let saved=remembered{
            set(.recall,.init(x:536,y:645,width:207,height:48),saved.asPack ? "随包启用":saved.workspace ? "立即联动换装":"核对上次选择的 \(saved.selected.count) 项")
        }
        if canReview{set(.review,.init(x:759,y:645,width:176,height:48),packageAvailable ? "到景匣选择要应用的组件":"打开景匣")}
        if canApply && !applied && theme.file != nil && theme.supported{
            set(.apply,.init(x:346,y:645,width:174,height:48),"仅应用桌面和包内主题栏")
        }else if canUndo{
            set(.undo,.init(x:346,y:645,width:174,height:48),"撤销最近的快速切换")
        }
    }
}
extension WorldPaint{
    func drawScope(_ view:WorldCanvas){
        let keys=view.packageComponents
        let dark=view.broadcast || view.storage
        let panel=WorldScope.panel,ink=dark ? chalk:WorldPicker.ink,weak=ink.withAlphaComponent(0.69)
        let gold=dark ? marker:menuGold,blue=dark ? pilot:menuBlue
        let entry=theme.recipe?.interface?.entry
        let sync=view.remembered?.immediate==true && view.remembered?.targets.contains("google")==true &&
            view.remembered?.selected.contains("apps")==true
        skyInk.withAlphaComponent(0.47).setFill();view.paintBoard.fill()
        lakeShadow(22,-6,skyInk.withAlphaComponent(0.45)){box(panel,dark ? rubber:menuPaper,dark ? lakeColor(0x48494B):menuGold,width:1.5,round:12)}
        if dark{
            hazard(.init(x:824,y:115,width:66,height:12),ink:gold,step:11)
        }else{box(panel.insetBy(dx:6,dy:6),.clear,ink.withAlphaComponent(0.19),round:8)}
        label("主题组件",.init(x:346,y:101,width:139,height:42),23,ink,.bold,.left,title:!dark)
        label(theme.name,.init(x:495,y:105,width:dark ? 321:389,height:35),15,blue,.semibold,.left)
        let linked=view.remembered?.workspace==true
        let note=view.remembered?.asPack==true ? "按上次选择启用勾选项。缺少的影片和未选的项目保持原样。":linked ? "联动已选的 \(view.remembered?.selected.count ?? 0) 项，保留系统锁屏和个人视频。":keys.isEmpty ? "没有找到这份主题的原包，请在景匣中选择文件。":"包内有 \(keys.count) 项。快速切换只更新桌面和包内主题栏，其他设置保持原样。"
        label(note,.init(x:347,y:146,width:589,height:30),14,ink,.medium,.left)
        let back=view.position(.back)
        disk(back.midX,back.midY,16,view.highlighted == .back ? gold:(dark ? carbon:ink))
        symbol("xmark",back,13,view.highlighted == .back ? (dark ? carbon:ink):ivory,.bold)
        for (i,row) in WorldScope.rows.enumerated(){
            let y=CGFloat(193+i*44)
            let transition=row.id=="entry" ? entry:nil
            let browser=row.id=="chrome" && sync && !keys.contains("chrome")
            let active=keys.contains(row.id) || transition != nil || browser
            let c=active ? ink:weak
            let r=NSRect(x:344,y:y,width:592,height:43)
            if i%2==0 {box(r,dark ? carbon:.white.withAlphaComponent(0.41),round:4)}
            if view.remembered?.selected.contains(row.id)==true{
                symbol("checkmark.circle.fill",.init(x:r.minX+7,y:y,width:19,height:43),13,blue,.semibold)
            }
            let title = transition != nil ? "切换与解锁":row.title
            let detail:String
            if let transition {
                let trigger=transition.events.map{$0 == .switched ? "换入":"解锁"}.joined(separator:"、")
                detail="电视调频 · "+trigger+"时播放"
            }else if browser{detail="Google 配色需要启用同步扩展"}
            else if dark && row.id=="desktop"{detail="桌面、应用仓库和场景入口"}
            else{detail=row.detail}
            label(dark && row.id=="desktop" ? "桌面与仓库":title,.init(x:r.minX+31,y:y,width:137,height:43),14.5,c,.semibold,.left)
            label(detail,.init(x:516,y:y,width:281,height:43),13.5,c,.regular,.left)
            let tag=NSRect(x:812,y:y+8,width:114,height:27)
            let follows=linked && view.remembered?.selected.contains(row.id)==true
            let included=follows || row.quick || transition != nil || browser
            if active{box(tag,included ? blue:gold.withAlphaComponent(dark ? 0.16:0.59),round:14)}
            let state=transition != nil ? "随主题":browser ? "应用配色":follows ? "联动":row.state(in:keys)
            label(state,tag,13,active && included ? (dark ? carbon:ivory):c,.semibold)
        }
        let hint=linked ? "勾号表示联动项。应用配色按本机记录切换，个人文件和登录设置保持原样。":view.remembered==nil ? "这里显示包内内容。点「选择组件」查看实际支持情况。":"勾号表示上次选择。启用前会先核对这台 Mac 上的可用项和更改范围。"
        label(hint,
              .init(x:346,y:592,width:590,height:33),13,weak,.medium,.left)
        for (hit,title) in [(WorldHit.apply,"仅换桌面"),(.undo,"撤销切换"),(.recall,linked ? "联动换装":"按上次选择…"),(.review,keys.isEmpty ? "打开景匣":"选择组件…")]{
            let r=view.position(hit)
            if r.isEmpty{continue}
            let hot=view.highlighted==hit
            box(r,hot ? (dark ? gold:blue):hit == .review ? ink:.clear,ink.withAlphaComponent(0.3),round:24)
            label(title,r,16,hot || hit == .review ? (dark ? carbon:ivory):ink,.bold)
        }
    }
}
