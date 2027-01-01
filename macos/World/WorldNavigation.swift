import AppKit

// Keep the wheel's primary action inside the hub for segmented themes and
// below the ring for illustrated themes.
extension WorldCanvas {
    static let ringCenter=NSPoint(x:640,y:385)
    static let ringRadius:CGFloat=141
    func ringControls(_ set:(WorldHit,NSRect,String)->Void){
        let c=Self.ringCenter
        for i in 0..<WorldInventory.slots {
            let angle=CGFloat(i)*(.pi/4)
            let point=NSPoint(x:c.x+sin(angle)*Self.ringRadius,y:c.y-cos(angle)*Self.ringRadius)
            let hitRadius:CGFloat=segments ? 34:39
            let title=inventory.app(at:i).map{(editingWheel ? "替换":"打开")+$0.title} ?? "添加应用"
            set(.quick(i),.init(x:point.x-hitRadius,y:point.y-hitRadius,width:hitRadius*2,height:hitRadius*2),"第 \(i+1) 格 · "+title)
        }
        set(.wheelCenter,segments ? .init(x:c.x-54,y:c.y-54,width:108,height:108):.init(x:c.x-122,y:c.y+201,width:244,height:42),wheelTitle)
        set(.editWheel,.init(x:visibleBoard.maxX-198,y:visibleBoard.maxY-79,width:161,height:44),
            editingWheel ? "完成编辑":"编辑轮盘")
    }

    // Leave the photograph intact, including the parts cropped from the
    // desktop. Keep every action available from the index on the right.
    var mapPanel:NSRect{
        let a=visibleBoard,w=min(408,round(a.width*0.258))
        return .init(x:a.maxX-w,y:a.minY,width:w,height:a.height)
    }
    var mapArea:NSRect{
        guard transit || theme.illustrated(at:phase) else{return WorldJourney.chart}
        let a=visibleBoard
        return .init(x:a.minX,y:a.minY+70,width:mapPanel.minX-a.minX,height:a.height-140)
    }
    func chartControls(_ set:(WorldHit,NSRect,String)->Void){
        let r=mapPanel,a=mapArea
        if transit {
            set(.scene,.init(x:a.minX+42,y:r.minY+17,width:65,height:44),"回到场景  M")
            set(.themes,.init(x:a.minX+118,y:r.minY+12,width:381,height:56),"切换主题")
            let times:[WorldPhase?]=[nil]+theme.phases
            for (i,p) in times.enumerated(){
                set(.phase(p),.init(x:r.maxX-31-CGFloat(times.count-i)*49,y:r.minY+20,width:41,height:41),p?.title ?? "自动换景")
            }
            set(.book,.init(x:r.minX+22,y:r.minY+134,width:r.width-66,height:55),storage ? "应用仓库  B":"应用图鉴  B")
            let h=min(68,(r.height-303)/CGFloat(max(1,journey.landmarks.count)))
            for (i,point) in journey.landmarks.enumerated(){
                let label=point.item == .applications && storage ? "应用仓库":point.label
                set(.route(i),.init(x:r.minX+23,y:r.minY+228+CGFloat(i)*h,width:r.width-68,height:h-3),label)
            }
            return
        }
        set(.scene,.init(x:r.maxX-55,y:r.minY+6,width:48,height:46),"回到场景  M")
        set(.themes,.init(x:a.minX+20,y:a.minY-63,width:380,height:50),"切换主题")
        let times:[WorldPhase?]=[nil]+theme.phases
        for (i,p) in times.enumerated(){
            set(.phase(p),.init(x:a.maxX-16-CGFloat(times.count-i)*52,y:a.minY-61,width:45,height:45),p?.title ?? "自动换景")
        }
        let h=min(66,(r.height-209)/CGFloat(max(1,journey.landmarks.count)))
        for (i,p) in journey.landmarks.enumerated(){
            set(.route(i),.init(x:r.minX+16,y:r.minY+119+CGFloat(i)*h,width:r.width-32,height:h-2),p.label)
        }
        set(.book,.init(x:r.minX+19,y:r.maxY-73,width:r.width-38,height:47),storage ? "应用仓库  B":"应用图鉴  B")
    }
}

extension WorldPaint {
    func drawRing(_ view:WorldCanvas){
        let c=WorldCanvas.ringCenter,radius=WorldCanvas.ringRadius
        let ink=skyInk.withAlphaComponent(0.45)
        let index=view.wheelIndex ?? 0
        let app=view.inventory.app(at:index)
        let center=NSBezierPath(ovalIn:.init(x:c.x-100,y:c.y-100,width:200,height:200))
        let ring=NSBezierPath(ovalIn:.init(x:c.x-181,y:c.y-181,width:362,height:362))
        ring.append(center)
        ring.windingRule = .evenOdd
        ink.setFill()
        ring.fill()
        lakeStroke(center,ivory.withAlphaComponent(0.55),1.5)
        let angle=CGFloat(index)*45-90
        let wedge=NSBezierPath()
        wedge.appendArc(withCenter:c,radius:182,startAngle:angle-22.5,endAngle:angle+22.5)
        wedge.appendArc(withCenter:c,radius:100,startAngle:angle+22.5,endAngle:angle-22.5,clockwise:true)
        wedge.close()
        NSGraphicsContext.saveGraphicsState()
        wedge.addClip()
        let d=angle*CGFloat.pi/180
        let dx=cos(d),dy=sin(d)
        NSGradient(colors:[lakeColor(0xE5A53D,0.92),lakeColor(0xFFDF88,0.94)])?.draw(
            from:.init(x:c.x+dx*85,y:c.y+dy*85),to:.init(x:c.x+dx*182,y:c.y+dy*182),options:[.drawsAfterEndingLocation,.drawsBeforeStartingLocation])
        NSGraphicsContext.restoreGraphicsState()
        arc(c.x,c.y,182,angle-22,angle+22,ivory,2.2)
        for i in 0..<WorldInventory.slots{
            let a=CGFloat(i)*(.pi/4),hot=i==index
            let r=view.position(.quick(i)),entry=view.inventory.app(at:i)
            let size:CGFloat=hot ? 58:49
            shadow(0.55,blur:4){
                if let entry {
                    item(entry,in:.init(x:r.midX-size/2,y:r.midY-size/2,width:size,height:size),view:view)
                }else{
                    symbol("plus",r,24,ivory,.bold)
                }
            }
            let distance=radius+32
            let n=NSRect(x:c.x+sin(a)*distance-8,y:c.y-cos(a)*distance-8,width:16,height:16)
            box(n,hot ? ivory:skyInk.withAlphaComponent(0.7),round:4)
            label("\(i+1)",n,10.5,hot ? skyInk:ivory,.bold)
        }
        let action=view.position(.wheelCenter),edit=view.position(.editWheel)
        let verb=app==nil ? "添加":view.editingWheel ? "替换":app?.isRunning==true ? "切换":"打开"
        let active=view.highlighted == .wheelCenter
        box(action,skyInk.withAlphaComponent(active ? 0.91:0.70),active ? brass:ivory.withAlphaComponent(0.4),round:21)
        label(verb,.init(x:action.minX+12,y:action.minY,width:53,height:action.height),14,brass,.semibold)
        line(action.minX+65,action.minY+11,action.minX+65,action.maxY-11,ivory.withAlphaComponent(0.5))
        label(app?.title ?? "第 \(index+1) 格",.init(x:action.minX+77,y:action.minY,width:action.width-90,height:action.height),17,ivory,.bold,.left)
        box(edit,view.editingWheel || view.highlighted == .editWheel ? brass:ivory,round:22)
        symbol(view.editingWheel ? "checkmark":"pencil",.init(x:edit.minX+14,y:edit.minY,width:28,height:edit.height),15,skyInk,.bold)
        label(view.editingWheel ? "完成编辑":"编辑轮盘",edit.offsetBy(dx:12,dy:0),16,skyInk,.bold)
        let help=NSRect(x:view.visibleBoard.minX+32,y:edit.minY,width:636,height:edit.height)
        let note=view.editingWheel ? "点一个位置更换应用，前四格也会出现在右侧":"右键更换    ·    1–8 打开    ·    Tab 返回"
        shadow(0.94,blur:4){label(note,help,15,ivory,.bold,.left)}
    }

    func drawChart(_ view:WorldCanvas){
        let a=view.mapArea,scene=view.journey.imageFrame,r=view.mapPanel
        let paper=lakeColor(0xEFE9DC),navy=lakeColor(0x3D4556),gold=lakeColor(0xAF894F)
        let area=view.paintBoard
        skyInk.withAlphaComponent(0.78).setFill()
        area.fill()
        image(theme.picture(phase),scene)
        skyInk.withAlphaComponent(0.13).setFill()
        scene.fill()
        drawLandmarks(view,atlas:true)
        let title=view.position(.themes)
        symbol("map.fill",.init(x:title.minX,y:title.minY,width:37,height:title.height),21,brass)
        label(theme.name,.init(x:title.minX+45,y:title.minY,width:title.width-45,height:title.height),19,
              view.highlighted == .themes ? brass:ivory,.bold,.left,title:true)
        for p in [nil]+theme.phases {
            let b=view.position(.phase(p)),selected=p==view.phaseOverride
            if selected || view.highlighted == .phase(p){
                disk(b.midX,b.midY,19,selected ? ivory:brass)
            }
            symbol(p?.icon ?? "clock.arrow.circlepath",b,17,selected || view.highlighted == .phase(p) ? navy:ivory)
        }
        label("方向键选择    ·    回车使用    ·    M 返回",.init(x:a.minX+29,y:a.maxY,width:a.width-58,height:68),15,ivory,.semibold,.left)
        paper.setFill()
        NSRect(x:r.minX,y:r.minY,width:r.width,height:area.maxY-r.minY).fill()
        navy.setFill()
        NSRect(x:r.minX,y:area.minY,width:r.width,height:r.minY-area.minY+58).fill()
        symbol("location.north.fill",.init(x:r.minX+15,y:r.minY,width:37,height:58),18,brass)
        label("场景地图",.init(x:r.minX+58,y:r.minY,width:r.width-120,height:58),19,brass,.bold,.left,title:true)
        symbol("xmark",view.position(.scene),18,view.highlighted == .scene ? brass:ivory,.heavy)
        let places=view.journey.landmarks
        label("可互动的物件",.init(x:r.minX+26,y:r.minY+63,width:r.width-92,height:49),15,navy,.semibold,.left)
        label("\(places.count)",.init(x:r.maxX-68,y:r.minY+63,width:39,height:49),16,gold,.bold,.right)
        line(r.minX+21,r.minY+109,r.maxX-21,r.minY+109,gold.withAlphaComponent(0.48))
        for (i,p) in places.enumerated(){
            let row=view.position(.route(i)),selected=i==view.pickedSite
            let color=selected ? ivory:navy
            if selected {box(row,navy,round:3)}
            let size=min(19,row.height*0.58)
            symbol(p.icon,.init(x:row.minX+7,y:row.minY,width:38,height:row.height),size,selected ? brass:gold)
            label(p.label,.init(x:row.minX+54,y:row.minY,width:row.width-92,height:row.height),min(16,size),color,.semibold,.left)
            symbol("chevron.right",.init(x:row.maxX-34,y:row.minY,width:24,height:row.height),12,color)
            if !selected{line(row.minX+8,row.maxY,row.maxX-8,row.maxY,navy.withAlphaComponent(0.13))}
        }
        if places.isEmpty{label("这套主题没有设置场景物件",r.insetBy(dx:18,dy:0),15,navy)}
        let b=view.position(.book)
        box(b,navy,view.highlighted == .book ? gold:nil,round:b.height/2)
        satchel(in:.init(x:b.minX+12,y:b.minY,width:39,height:b.height),size:22,ink:brass)
        label("打开应用图鉴",b,16,ivory,.bold)
    }
}
