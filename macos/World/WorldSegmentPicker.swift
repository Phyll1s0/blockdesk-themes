import AppKit

/// Search and select an application without losing the other seven slots.
/// Only committing a choice or explicitly clearing a slot writes preferences.
struct SegmentPicker {
    static let columns=4,rows=3,pageSize=columns*rows
    static let panel=NSRect(x:164,y:111,width:952,height:578)
    static let search=NSRect(x:198,y:196,width:472,height:39)
    static let center=NSPoint(x:891,y:373)
    static let radius:CGFloat=178
    static func cell(_ index:Int)->NSRect {
        .init(x:198+CGFloat(index%columns)*120,y:249+CGFloat(index/columns)*112,width:112,height:104)
    }
    static func target(_ index:Int)->NSRect {
        let angle=CGFloat(index)*(.pi/4)
        return .init(x:center.x+sin(angle)*126-30,y:center.y-cos(angle)*126-30,width:60,height:60)
    }
    static func sector(_ point:NSPoint)->Int? {
        WorldCanvas.sector(point,center:center,inner:75,outer:radius)
    }
}

extension WorldCanvas {
    func segmentPickerControls(_ slot:Int,_ set:(WorldHit,NSRect,String)->Void){
        set(.back,.init(x:1034,y:131,width:52,height:36),"取消选择  Esc")
        if !inventory.query.isEmpty{set(.clear,.init(x:636,y:201,width:29,height:29),"清除搜索")}
        for (i,app) in inventory.visible.enumerated(){
            let other=inventory.slot(of:app.id)
            let action:String
            if let other,other==slot{action="保持第 \(slot+1) 格不变"}
            else if let other,inventory.app(at:slot) != nil{action="交换第 \(slot+1) 格和第 \(other+1) 格"}
            else{action="放入第 \(slot+1) 格"}
            set(.app(i),SegmentPicker.cell(i),app.title+" · "+action)
        }
        for i in 0..<WorldInventory.slots {
            let current=inventory.app(at:i)?.title ?? "空位"
            set(.targetSlot(i),SegmentPicker.target(i),"第 \(i+1) 格 · "+current+(slot==i ? "，已选":"  ⌘\(i+1)"))
        }
        if inventory.page>0{set(.previousPage,.init(x:515,y:611,width:38,height:38),"上一页")}
        if inventory.page+1<inventory.pages{set(.nextPage,.init(x:632,y:611,width:38,height:38),"下一页")}
        if inventory.app(at:slot) != nil{set(.clearSlot,.init(x:710,y:611,width:121,height:41),"清空第 \(slot+1) 格")}
        if let app=inventory.selected{set(.launch,.init(x:848,y:611,width:227,height:41),"选用"+app.title+"  ↩")}
    }
}

extension WorldPaint {
    func drawSegmentPicker(_ view:WorldCanvas){
        guard let slot=view.picker?.slot else{return}
        let inv=view.inventory,area=SegmentPicker.panel,c=SegmentPicker.center
        let old=inv.app(at:slot),rim=lakeColor(0x424244)
        carbon.withAlphaComponent(0.77).setFill()
        view.paintBoard.fill()
        screenDots(view.paintBoard,spacing:9,color:.black.withAlphaComponent(0.16))
        lakeShadow(24,-4,carbon){
            box(area,carbon,.black,width:6,round:21)
            box(area.insetBy(dx:2,dy:2),.clear,rim,width:1.8,round:19)
        }
        let heading=NSRect(x:168,y:115,width:944,height:65)
        box(heading,lakeColor(0x1E1E20),round:17)
        label("快捷轮盘",.init(x:201,y:128,width:180,height:40),21,chalk,.black,.left)
        stencil("CH. "+view.channel,.init(x:323,y:132,width:93,height:34),15,dust,.left)
        stationButton(view,.back,"xmark",highlight:exitInk)
        let search=SegmentPicker.search
        box(search,.black,rim,width:1.5,round:20)
        symbol("magnifyingglass",.init(x:search.minX+9,y:search.minY,width:22,height:search.height),15,dust,.bold)
        if !inv.query.isEmpty{symbol("xmark.circle.fill",view.position(.clear),16,dust)}
        for (i,app) in inv.visible.enumerated(){
            let r=view.position(.app(i)),selected=app.id==inv.selectedID
            let occupied=inv.slot(of:app.id)
            box(r,selected ? rim:rubber,selected ? marker:.black,width:selected ? 2.5:1,round:13)
            let foot=NSRect(x:r.minX+2,y:r.maxY-30,width:r.width-4,height:28)
            box(foot,selected ? marker:.black.withAlphaComponent(0.35),round:10)
            label(app.title,foot.insetBy(dx:4,dy:0),13,selected ? carbon:chalk,.heavy)
            item(app,in:.init(x:r.midX-30,y:r.minY+8,width:60,height:60),view:view)
            if let occupied{
                let badge=NSRect(x:r.maxX-24,y:r.minY-3,width:23,height:23)
                disk(badge.midX,badge.midY,11,marker,carbon,2)
                stencil("\(occupied+1)",badge,14,carbon)
            }
        }
        if inv.visible.isEmpty{
            let r=NSRect(x:198,y:356,width:472,height:60)
            symbol("magnifyingglass",r,32,dust)
            label("没找到应用，试试别的名字",r.offsetBy(dx:0,dy:44),15,chalk,.semibold)
        }
        disk(c.x,c.y,SegmentPicker.radius+3,.black)
        for i in 0..<WorldInventory.slots {
            let key=WorldHit.targetSlot(i)
            let r=view.position(key),hot=view.highlighted==key,picked=i==slot
            let wedge=segmentWedge(c,index:i,inner:75,outer:SegmentPicker.radius)
            (picked ? marker:hot ? rim:rubber).setFill()
            wedge.fill()
            if hot && !picked{lakeStroke(wedge,marker,2)}
            if let app=inv.app(at:i){
                item(app,in:r.insetBy(dx:4,dy:4),view:view)
            }else{
                symbol("plus",r,29,picked ? carbon:dust,.heavy)
            }
            let angle=CGFloat(i)*(.pi/4)
            let num=NSRect(x:c.x+sin(angle)*89-10,y:c.y-cos(angle)*89-10,width:20,height:20)
            stencil("\(i+1)",num,13,picked ? carbon:dust)
        }
        disk(c.x,c.y,69,carbon,rim,5)
        let center=NSRect(x:c.x-57,y:c.y-31,width:114,height:31)
        label("第 \(slot+1) 格",center,17,marker,.heavy)
        label(old?.title ?? "空位",center.offsetBy(dx:0,dy:29),14,chalk,.bold)
        let info=NSRect(x:706,y:565,width:370,height:29)
        label("点扇区或按 ⌘1–8 选位置",info,13,dust,.semibold)
        let chosen=inv.selected.flatMap{inv.slot(of:$0.id)}
        let action:String
        if chosen==slot {action="保持原样"}
        else if let chosen,old != nil{action="和第 \(chosen+1) 格互换"}
        else{action=(chosen == nil ? "放入":"移到")+"第 \(slot+1) 格"}
        label("点击应用保存    Esc 取消",.init(x:202,y:610,width:272,height:40),14,dust,.bold,.left)
        stencil("\(inv.page+1) / \(inv.pages)",.init(x:553,y:611,width:79,height:38),16,chalk)
        stationButton(view,.previousPage,"chevron.left")
        stationButton(view,.nextPage,"chevron.right")
        stationButton(view,.clearSlot,"minus.circle","清空该格")
        stationButton(view,.launch,"return",action,primary:true)
    }
}
