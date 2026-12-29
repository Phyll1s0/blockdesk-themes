import AppKit

enum HeaderItem:String {
    case home="景匣", files="文件", apps="应用", view="显示", back="回到应用"
    case skin="桌面风格", network="网络", audio="声音", battery="电池", date="日期与时间"
}

private final class HeaderButton:NSButton {
    let key:HeaderItem
    private var hoverArea:NSTrackingArea?
    init(_ k:HeaderItem,_ r:NSRect){
        key=k
        super.init(frame:r)
        isBordered=false;title=""
        setAccessibilityElement(true);setAccessibilityEnabled(true)
        setAccessibilityRole(.button);setAccessibilityLabel(k.rawValue)
        target=self;action=#selector(triggerHeader)
    }
    required init?(coder:NSCoder){fatalError()}
    @objc private func triggerHeader(){(superview as? WorkshopHeader)?.trigger(key,from:frame)}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
    override func draw(_ dirtyRect:NSRect){}
    override func resetCursorRects(){addCursorRect(bounds,cursor:.pointingHand)}
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        if let old=hoverArea{removeTrackingArea(old)}
        let area=NSTrackingArea(rect:.zero,options:[.mouseEnteredAndExited,.activeAlways,.inVisibleRect],owner:self,userInfo:nil)
        addTrackingArea(area);hoverArea=area
    }
    override func mouseEntered(with event:NSEvent){(superview as? WorkshopHeader)?.hover=key}
    override func mouseExited(with event:NSEvent){(superview as? WorkshopHeader)?.hover=nil}
}

final class WorkshopHeader:NSView {
    var select:((HeaderItem,NSRect,WorkshopHeader)->Void)?
    fileprivate var hover:HeaderItem?{didSet{needsDisplay=true}}
    private var active:HeaderItem?
    private let skin=Skin.current
    private var data:LiveStatus
    private var buttons=[HeaderButton]()
    private let gap:ClosedRange<CGFloat>?
    private var time="",day=""
    private let stamp=DateFormatter(),clock=DateFormatter()
    private var night=false

    init(size:NSSize, gap:ClosedRange<CGFloat>?, data:LiveStatus){
        self.gap=gap;self.data=data
        super.init(frame:.init(origin:.zero,size:size))
        setAccessibilityElement(true);setAccessibilityRole(.group)
        setAccessibilityLabel("景匣主题菜单栏")
        stamp.locale=Locale(identifier:"zh_CN")
        stamp.dateFormat="M月d日 EEE"
        clock.locale=Locale(identifier:"zh_CN");clock.dateFormat="HH:mm"
        arrange()
        update(data,night:false)
    }
    required init?(coder:NSCoder){fatalError()}
    override var isOpaque:Bool{true}
    override func accessibilityChildren()->[Any]?{buttons.sorted{$0.frame.minX < $1.frame.minX}}
    fileprivate func trigger(_ key:HeaderItem,from r:NSRect){
        active=key;needsDisplay=true
        select?(key,r,self)
        active=nil;hover=nil
    }
    private func arrange(){
        buttons.forEach{$0.removeFromSuperview()};buttons=[]
        func add(_ key:HeaderItem,_ x:CGFloat,_ width:CGFloat){
            let b=HeaderButton(key,NSRect(x:x,y:0,width:width,height:bounds.height))
            buttons.append(b);addSubview(b)
        }
        let w=bounds.width
        var right=w-10
        let rightMin=gap.map{$0.upperBound+8} ?? min(w*0.5,396)
        func trailing(_ key:HeaderItem,_ width:CGFloat){
            if right-width >= rightMin{right-=width;add(key,right,width)}
        }
        trailing(.date,right-rightMin>=312 ? 158:62)
        if data.battery != nil{trailing(.battery,78)}
        trailing(.audio,38);trailing(.network,38)
        var left:CGFloat=10
        let limit=gap.map{$0.lowerBound-8} ?? right-6
        func leading(_ key:HeaderItem,_ width:CGFloat){
            if left+width<=limit{add(key,left,width);left+=width}
        }
        leading(.home,77);leading(.files,50);leading(.apps,50);leading(.view,50)
        let half:CGFloat=skin.name.count > 6 ? 80:66
        let center=round(w/2)
        if gap==nil && center-half>=left+42 && center+half<=right-10{
            leading(.back,42)
            add(.skin,center-half,half*2)
        }else{
            if limit-left >= 134{leading(.back,42)}
            if limit-left>=88{left+=4;leading(.skin,min(half*2,limit-left))}
        }
    }
    func update(_ status:LiveStatus,night:Bool,now:Date=Date()){
        let previous=data
        let fresh=clock.string(from:now),today=stamp.string(from:now)
        if previous.battery != status.battery || previous.charging != status.charging ||
            previous.pluggedIn != status.pluggedIn || previous.wifi != status.wifi ||
            previous.online != status.online || previous.viaWifi != status.viaWifi || previous.muted != status.muted ||
            previous.canAdjustVolume != status.canAdjustVolume ||
            previous.volume != status.volume || self.night != night || time != fresh || day != today{
            needsDisplay=true
        }else{return}
        self.night=night;time=fresh;day=today;data=status
        if (previous.battery==nil) != (data.battery==nil){arrange()}
        for b in buttons{
            var t=b.key.rawValue
            switch b.key{
            case .back:t+="  Esc"
            case .skin:t+=" · "+skin.name
            case .audio:t+=data.muted ? " · 已静音":(data.volume.map{" · \($0)%"} ?? " · 系统声音设置")
            case .battery:t+=" · \(data.battery ?? 0)%"+(data.charging ? " 充电中":data.pluggedIn ? " 已接电源":"")
            case .date:t+=" · "+day+" "+time
            case .network:t+=data.online ? " · 已连接":" · 暂无连接"
            default:break
            }
            b.toolTip=t;b.setAccessibilityLabel(t)
        }
    }
    override func draw(_ dirtyRect:NSRect){
        let s=skin
        HeaderArt.bar(bounds,skin:s)
        let ink=lakeColor(s.ink),accent=lakeColor(s.accent),deep=lakeColor(s.base)
        let y=round(bounds.midY)+1
        func label(_ str:String,_ x:CGFloat,_ w:CGFloat,_ color:NSColor,_ size:CGFloat=13.5,_ bold:Bool=false,_ digits:Bool=false){
            let weight:NSFont.Weight=bold ? .bold:.medium
            let f=digits ? NSFont.monospacedDigitSystemFont(ofSize:size,weight:weight):NSFont.systemFont(ofSize:size,weight:weight)
            let txt=NSAttributedString(string:str,attributes:[.font:f,.foregroundColor:color])
            let h=ceil(txt.size().height),length=min(w,ceil(txt.size().width)+1)
            txt.draw(with:NSRect(x:round(x-length/2),y:round(y-h/2),width:length,height:h),options:.truncatesLastVisibleLine)
        }
        func glyph(_ name:String,_ x:CGFloat,_ maxW:CGFloat,_ maxH:CGFloat,_ tint:NSColor){
            guard let im=NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(.init(paletteColors:[tint])) else{return}
            let k=min(maxW/im.size.width,maxH/im.size.height)
            let w=round(im.size.width*k),h=round(im.size.height*k)
            im.draw(in:.init(x:round(x-w/2),y:round(y-h/2),width:w,height:h))
        }
        for b in buttons{
            let r=b.frame,x=r.midX,hot=b.key==hover || b.key==active
            let panel=lakePath(.init(x:r.minX+2,y:y-12,width:r.width-4,height:24),s.tape ? 2:6)
            if hot || b.key == .skin{
                let fill=hot && s.tape ? ink:(hot || s.tape ? accent:accent.withAlphaComponent(0.11))
                fill.setFill();panel.fill()
                if !hot && !s.tape {lakeStroke(panel,accent.withAlphaComponent(0.52),0.8)}
            }
            let fg=hot ? deep:ink
            let color=hot ? deep:accent
            switch b.key{
            case .home:
                HeaderArt.emblem(in:.init(x:r.minX+6,y:y-12,width:24,height:24),skin:s)
                label("景匣",x+13,38,fg,14,true)
            case .files,.apps,.view:
                label(b.key.rawValue,x,r.width-2,fg,13.5,s.tape)
                if b.key == .view && night{glyph("moon.fill",x+18,7,8,color)}
            case .back:
                if !hot{accent.withAlphaComponent(0.33).setFill();NSRect(x:r.minX,y:y-7,width:1,height:14).fill()}
                glyph("arrow.uturn.backward",x,17,14,color)
            case .skin:
                let mark=s.tape ? deep:color
                label(s.name,x-7,r.width-37,s.tape ? deep:fg,13,true)
                glyph("chevron.down",r.maxX-17,10,6,mark)
            case .audio:
                let v=data.volume ?? 0
                let speaker=data.muted ? "speaker.slash.fill":v==0 ? "speaker.fill":v<34 ? "speaker.wave.1.fill":v<67 ? "speaker.wave.2.fill":"speaker.wave.3.fill"
                glyph(speaker,x,20,16,fg)
            case .network:
                let icon=data.online ? (data.viaWifi ? "wifi":"network"):(data.wifi==true ? "wifi.exclamationmark":"wifi.slash")
                glyph(icon,x,20,16,fg)
            case .battery:
                guard let n=data.battery else{continue}
                label("\(n)%",x-15,42,fg,12.5,true,true)
                let box=NSRect(x:x+8,y:y-6,width:23,height:12)
                lakeStroke(NSBezierPath(roundedRect:box,xRadius:3,yRadius:3),fg.withAlphaComponent(0.8),1.1)
                fg.setFill();NSRect(x:box.maxX+1.5,y:y-2,width:1.5,height:4).fill()
                (n<=15 && !data.pluggedIn && !hot ? lakeColor(0xff7254):color).setFill()
                NSBezierPath(roundedRect:.init(x:box.minX+2,y:y-4,width:round(CGFloat(n)*0.19),height:8),xRadius:1,yRadius:1).fill()
                if data.pluggedIn{
                    glyph(data.charging ? "bolt.fill":"powerplug.fill",box.midX,9,13,n>=70 ? (hot ? accent:deep):fg)
                }
            case .date:
                if r.width>80{
                    label(day,x-26,103,fg,12.5)
                }
                label(time,r.maxX-29,55,hot ? deep:accent,14,true,true)
            }
        }
    }
    func checkButtons(){
        let old=select
        var calls=[HeaderItem]()
        select={key,_,_ in calls.append(key)}
        defer{select=old}
        for b in buttons{
            let f=b.frame
            precondition(bounds.contains(f) && b.isAccessibilityElement())
            precondition(hitTest(.init(x:f.midX,y:f.midY))===b)
            precondition(!buttons.contains{$0 !== b && $0.frame.intersects(f)})
            if let gap=gap{precondition(f.maxX<=gap.lowerBound || f.minX>=gap.upperBound)}
            precondition(b.sendAction(b.action,to:b.target))
        }
        precondition(calls==buttons.map{$0.key})
        if bounds.width>=1024{
            precondition([HeaderItem.home,.files,.apps,.view,.back,.skin,.network,.audio,.date].allSatisfy{calls.contains($0)})
        }
    }
}

/// Visible only while the workshop itself holds the foreground. No screen
/// capture or global input hooks. Use the two physical ears on notched Macs.
final class HeaderPanel:NSPanel {
    override var canBecomeKey:Bool{false}
    override var canBecomeMain:Bool{false}
    override func constrainFrameRect(_ frameRect:NSRect,to screen:NSScreen?)->NSRect{frameRect}
    let bar:WorkshopHeader
    init(screen:NSScreen,data:LiveStatus){
        let f=screen.frame,h=max(36,screen.safeAreaInsets.top+6)
        let rect=NSRect(x:f.minX,y:f.maxY-h,width:f.width,height:h)
        var gap:ClosedRange<CGFloat>?
        if let a=screen.auxiliaryTopLeftArea,let b=screen.auxiliaryTopRightArea,a.maxX<b.minX{
            gap=(a.maxX-f.minX)...(b.minX-f.minX)
        }
        bar=WorkshopHeader(size:rect.size,gap:gap,data:data)
        super.init(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        isReleasedWhenClosed=false;title="景匣主题菜单栏"
        contentView=bar;isOpaque=true;hasShadow=false;isMovable=false
        acceptsMouseMovedEvents=true;animationBehavior = .none
        hidesOnDeactivate=true;becomesKeyOnlyIfNeeded=true
        collectionBehavior=[.canJoinAllSpaces,.stationary,.ignoresCycle,.fullScreenAuxiliary]
        level = .floating
        setFrame(rect,display:false)
    }
}
