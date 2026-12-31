import AppKit

extension WorldPaint {
    func drawPicker(_ view:WorldCanvas){
        guard let slot=view.picker?.slot else{return}
        let inventory=view.inventory
        let dark=view.segments,steelHover=chalk.withAlphaComponent(0.18)
        let ink=dark ? chalk:WorldPicker.ink,hair=ink.withAlphaComponent(0.18)
        let panel=WorldPicker.panel,background=dark ? rubber:menuPaper
        let primary=dark ? marker:menuInk,secondary=dark ? dust:menuBlue
        let over=dark ? carbon:ivory,edge=dark ? lakeColor(0x45464B):menuGold
        let old=inventory.app(at:slot)
        skyInk.withAlphaComponent(0.50).setFill();view.paintBoard.fill()
        lakeShadow(26,-6,skyInk.withAlphaComponent(0.48)){
            box(panel,background,edge,width:1.4,round:14)
        }
        if dark {
            hazard(.init(x:708,y:150,width:135,height:10),ink:hair,step:12)
        }else{box(panel.insetBy(dx:5,dy:5),.clear,hair,round:10)}
        let n=NSRect(x:370,y:148,width:42,height:42)
        disk(n.midX,n.midY,21,primary,edge,1.3)
        label("\(slot+1)",n,20,over,.heavy)
        let heading=old == nil ? "添加应用":"更换应用"
        label(heading,.init(x:425,y:142,width:335,height:31),20,ink,.bold,.left,title:!dark,kern:1)
        let target=slot<4 ? "轮盘与右侧常用栏":"快捷轮盘"
        let detail=old.map{"当前是"+$0.title+"   ·   "+target} ?? target+"   ·   选中后直接保存"
        label(detail,.init(x:425,y:173,width:438,height:23),13,secondary,.medium,.left)
        let close=view.position(.back)
        disk(close.midX,close.midY,16,view.highlighted == .back ? (dark ? marker:menuGold):(dark ? carbon:menuInk))
        symbol("xmark",close,13,view.highlighted == .back ? (dark ? carbon:ink):ivory,.bold)
        let search=WorldPicker.search
        box(search,dark ? carbon:.white.withAlphaComponent(0.70),secondary.withAlphaComponent(0.60),round:19)
        symbol("magnifyingglass",.init(x:search.minX+11,y:search.minY,width:18,height:search.height),14,secondary)
        if !inventory.query.isEmpty {symbol("xmark.circle.fill",view.position(.clear),15,secondary)}
        for (i,app) in inventory.visible.enumerated(){
            let r=view.position(.app(i)),picked=inventory.selectedID==app.id
            let other=inventory.slot(of:app.id)
            let fg=picked ? over:ink
            box(r,picked ? primary:(dark ? carbon:.white.withAlphaComponent(0.4)),picked ? edge:hair,width:picked ? 1.5:0.7,round:6)
            item(app,in:.init(x:r.minX+9,y:r.midY-18,width:36,height:36),view:view)
            label(app.title,.init(x:r.minX+53,y:r.minY,width:r.width-(other == nil ? 66:106),height:r.height),14,fg,.semibold,.left)
            if let other{
                let chip=NSRect(x:r.maxX-48,y:r.midY-11,width:39,height:22)
                box(chip,other==slot ? (dark ? pilot:menuGold):fg.withAlphaComponent(0.10),round:11)
                label(other==slot ? "当前":"#\(other+1)",chip,11.5,other==slot ? (dark ? carbon:ink):fg,.bold)
            }
        }
        if inventory.visible.isEmpty{
            symbol("magnifyingglass",.init(x:430,y:352,width:420,height:55),32,secondary)
            label("没找到应用，试试英文名或中文名",.init(x:367,y:413,width:546,height:38),16,ink)
        }
        let selected=inventory.selected
        var note="点击应用即可保存，按 Esc 取消。"
        var verb="放入第 \(slot+1) 格"
        if let chosen=selected,let other=inventory.slot(of:chosen.id){
            if other==slot {note="这个应用已在第 \(slot+1) 格。";verb="保持原样"}
            else if old != nil {note="这两个位置会互换。";verb="和第 \(other+1) 格互换"}
            else{note="第 \(other+1) 格将会留空。";verb="移到第 \(slot+1) 格"}
        }
        label(note,.init(x:369,y:561,width:388,height:36),13,dark ? chalk:menuInk,.medium,.left)
        for (key,name) in [(WorldHit.previousPage,"chevron.left"),(.nextPage,"chevron.right")]{
            let r=view.position(key)
            if r.isEmpty{continue}
            disk(r.midX,r.midY,15,view.highlighted==key ? (dark ? steelHover:menuGold):.clear,hair)
            symbol(name,r,13,ink,.bold)
        }
        label("\(inventory.page+1) / \(inventory.pages)",.init(x:805,y:562,width:70,height:35),13,ink,.semibold)
        if old != nil{
            let clear=view.position(.clearSlot)
            box(clear,view.highlighted == .clearSlot ? (dark ? steelHover:menuGold):.clear,hair,round:21)
            label("清空这一格",clear,14,ink,.medium)
        }
        if selected != nil{
            let launch=view.position(.launch)
            box(launch,view.highlighted == .launch ? (dark ? marker:menuBlue):ink,round:21)
            label(verb+"  ↩",launch,14,over,.bold)
        }
    }
}
