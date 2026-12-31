import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct DesktopInspector:View {
    let art:DesktopArt
    let editArtwork:(()->Void)?
    @Environment(\.dismiss) private var dismiss
    @ViewState private var draft:SceneDraft
    @ViewState private var saved:SceneRevision?
    @ViewState private var tab:StudioTab
    @ViewState private var selection=0
    @ViewState private var work=""
    @ViewState private var message=""
    @ViewState private var warning=false
    @ViewState private var current=false
    @ViewState private var testing=false
    @ViewState private var testLabel=""
    @ViewState private var overrideDark:Bool?
    @ViewState private var crop=false
    @ViewState private var confirmReset=false
    @ViewState private var colorIndex=2
    @ViewState private var hex=""
    @ViewState private var systemDark=false

    // A preloaded snapshot is used only for offline documentation and UI tests.
    init(art:DesktopArt,initial:SceneRevision?=nil,page:StudioTab = .motion,editArtwork:(()->Void)?=nil){
        self.art=art;self.editArtwork=editArtwork
        _draft=ViewState(initialValue:SceneDraft(initial?.design ?? SceneDesign(skin:art.skin)))
        _saved=ViewState(initialValue:initial)
        _tab=ViewState(initialValue:page)
        _current=ViewState(initialValue:art.installed || initial != nil)
    }
    private var value:SceneDesign{draft.value}
    private var tuning:DesktopMotion.Tuning{value.appearance.tuning}
    private var busy:Bool{!work.isEmpty}
    private var dirty:Bool{saved?.design != value}
    private var dark:Bool{overrideDark ?? tuning.night(systemDark:systemDark)}
    private var invalid:String?{value.issue(night:art.night != nil)}
    private var selected:Int{min(selection,max(0,value.zones.count-1))}
    private var field:WritableKeyPath<SceneColors,Int>{SceneColors.colors[colorIndex].field}
    private var hexColor:String{SceneColors.hex(value.colors[keyPath:field])}
    private var actions:[LakeItem]{[.folder,.light,.compass,.terminal,.camera,.clock,.book,.gear,.downloads,.desktop,.applications,.sceneMenu,.mail,.radio,.assistant,.phone,.arcade,.chest]}
    private var issueText:String?{
        if let invalid{return invalid}
        if !hex.isEmpty && SceneColors.parse(hex)==nil{return "颜色需要 6 位十六进制数字，例如 #7DDEFA。"}
        return nil
    }
    private func notify(_ text:String="",error:Bool=false){message=text;warning=error}
    private func alter(_ change:(inout SceneDesign)->Void){
        var next=value;change(&next);draft.replace(next)
        notify()
    }
    private func link<T>(_ key:WritableKeyPath<SceneDesign,T>)->Binding<T>{
        Binding(get:{value[keyPath:key]},set:{newValue in alter{$0[keyPath:key]=newValue}})
    }
    private func doneGesture(_ active:Bool){
        if active{draft.begin()}else{draft.finish()}
    }
    private func refreshControls(){
        hex="";testLabel="";overrideDark=nil;selection=selected;notify()
    }
    private func setPage(_ new:StudioTab){
        draft.finish();tab=new;testing=false;testLabel="";hex="";notify()
    }
    private func save(){
        guard var record=saved,!busy,issueText==nil else{return}
        record.design=value
        work="正在保存…"
        let request=record
        Task { @MainActor in
            defer{work=""}
            do{
                let result=try await Task.detached{try StudioBridge.save(request,art:art)}.value
                saved=result
                if current{
                    let state=try await Task.detached{try DesktopStatus.command()}.value
                    if state.themeID != result.id{
                        current=false;notify("已保存到此主题。当前桌面已切换，没有改动其他主题。");return
                    }
                    if state.running && (state.revision != result.revision || ["等待响应","其他版本运行中"].contains(state.state)){
                        notify("已保存，桌面暂未确认。请停止桌面后重新启动。",error:true);return
                    }
                }
                dismiss()
            }catch{notify(error.localizedDescription,error:true)}
        }
    }
    @MainActor private func load() async{
        systemDark=NSApp.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
        guard saved==nil else{return}
        work="正在读取这套桌面的设置…"
        defer{work=""}
        do{
            let (revision,active)=try await Task.detached{(try StudioBridge.read(art),try DesktopStatus.command())}.value
            guard !Task.isCancelled else{return}
            saved=revision;draft=SceneDraft(revision.design);current=active.themeID==art.id
            if current && !active.running{notify("桌面已停止。设置会在下次启动时生效。")}
        }catch{notify(error.localizedDescription,error:true)}
    }
    private func export(){
        let panel=NSSavePanel()
        panel.allowedContentTypes=[UTType(filenameExtension:"scenepack") ?? .data]
        panel.canCreateDirectories=true
        panel.title="另存为桌面主题包"
        panel.message="包含原图、热点、动效、颜色和 Dock。仅供自用，不改变当前桌面。请选择新文件名。"
        let label=art.name.replacingOccurrences(of:"/",with:"-").replacingOccurrences(of:":",with:"-")
        panel.nameFieldStringValue=label+" · 桌面.scenepack"
        guard panel.runModal() == .OK,let file=panel.url else{return}
        let snapshot=value
        work="正在打包…"
        Task{@MainActor in
            defer{work=""}
            do{
                try await Task.detached{try SceneExport.create(snapshot,art:art,url:file)}.value
                notify("已导出「"+file.lastPathComponent+"」。")
                NSWorkspace.shared.activateFileViewerSelecting([file])
            }catch{notify(error.localizedDescription,error:true)}
        }
    }
    private var header:some View{
        HStack(spacing:12){
            Image(systemName:"slider.horizontal.3").font(.system(size:17,weight:.semibold))
                .foregroundStyle(accent).frame(width:36,height:36)
                .background(accent.opacity(0.1),in:RoundedRectangle(cornerRadius:11))
            VStack(alignment:.leading,spacing:3){
                Text(art.name).font(.system(size:18,weight:.semibold)).lineLimit(1)
                Text(current ? "正在编辑当前桌面":"编辑主题包内的桌面").font(.system(size:11)).foregroundStyle(.secondary)
            }
            Spacer()
            Group{
                Button{draft.undo();refreshControls()}label:{Image(systemName:"arrow.uturn.backward").frame(width:24,height:24)}
                    .disabled(!draft.canUndo).keyboardShortcut("z",modifiers:.command).accessibilityLabel("撤销编辑").help("撤销编辑  ⌘Z")
                Button{draft.redo();refreshControls()}label:{Image(systemName:"arrow.uturn.forward").frame(width:24,height:24)}
                    .disabled(!draft.canRedo).keyboardShortcut("z",modifiers:[.command,.shift]).accessibilityLabel("重做编辑").help("重做编辑  ⇧⌘Z")
                Divider().frame(height:17)
                Button("恢复默认"){confirmReset=true}.help("只还原当前主题的编辑内容")
                Button{export()}label:{
                    Label("导出桌面包",systemImage:"square.and.arrow.up")
                        .font(.system(size:12,weight:.medium)).padding(.horizontal,12).frame(height:31)
                        .background(.white.opacity(0.08),in:Capsule())
                }.disabled(issueText != nil || saved==nil).help("将当前草稿另存为一份含所选桌面外观的 .scenepack 文件")
            }.buttonStyle(.plain)
        }
    }
    private var pages:some View{
        HStack(spacing:2){
            ForEach(StudioTab.allCases,id:\.self){item in
                Button{setPage(item)}label:{
                    HStack(spacing:6){
                        if item==tab{Image(systemName:item == .zones ? "scope":item == .colors ? "paintpalette":item == .bars ? "rectangle.topthird.inset.filled":"sparkles").font(.caption)}
                        Text(item.rawValue)
                    }.font(.system(size:13,weight:.semibold))
                     .foregroundStyle(tab==item ? ink:Color.white.opacity(0.8)).frame(maxWidth:.infinity).frame(height:30)
                     .background(tab==item ? accent:.clear,in:RoundedRectangle(cornerRadius:8))
                     .contentShape(Rectangle())
                }.accessibilityLabel(item.rawValue).accessibilityAddTraits(tab==item ? .isSelected:[])
            }
        }.buttonStyle(.plain).padding(3).background(.white.opacity(0.065),in:RoundedRectangle(cornerRadius:11))
    }
    private func test(_ action:LakeItem?){
        if action == .light{let showNight = !dark;overrideDark = showNight;testLabel=showNight ? "夜晚预览":"白天预览"}
        else if let action{testLabel="会打开"+action.label}
        else{testLabel="这里没有热点"}
    }
    private var previewTools:some View{
        HStack(spacing:12){
            if art.night != nil{
                HStack(spacing:2){
                    ForEach([false,true],id:\.self){n in
                        Button{overrideDark=n;testLabel=""}label:{
                            Image(systemName:n ? "moon.stars.fill":"sun.max.fill")
                              .font(.system(size:13)).frame(width:32,height:24)
                              .foregroundStyle(dark==n ? ink:Color.white).background(dark==n ? Color.white:.clear,in:Capsule())
                        }.accessibilityLabel(n ? "查看夜景":"查看日景").help("只影响预览")
                    }
                }.padding(3).background(.white.opacity(0.09),in:Capsule())
            }
            if overrideDark != nil{
                Button("跟随设置"){overrideDark=nil;testLabel=""}.foregroundStyle(accent)
            }else{Text("预览").foregroundStyle(.secondary)}
            Spacer()
            Button{crop.toggle()}label:{
                Label(crop ? "本机裁切":"完整原图",systemImage:crop ? "display":"rectangle.expand.vertical")
            }.foregroundStyle(crop ? accent:Color.white).help("按主屏比例查看实际裁切")
            if tab == .zones {
                Button{testing.toggle();testLabel=""}label:{
                    Label(testing ? "继续编辑":"测试点击",systemImage:testing ? "pencil":"cursorarrow.click")
                        .padding(.horizontal,10).frame(height:28).background(accent.opacity(0.12),in:Capsule())
                }.foregroundStyle(accent)
            }
        }.buttonStyle(.plain).font(.system(size:12)).frame(height:32)
    }
    private var hint:String{
        if !testLabel.isEmpty{return testLabel+"。这里只预览，不会启动应用。"}
        if tab == .zones{return testing ? "点击物件试试，预览不会改变系统设置。":"拖动方框移动热点，拖动四角缩放。方向键可以微调。"}
        if tab == .bars{return "让上下栏和这套桌面用同一组图案。可以单独分享。"}
        if tab == .colors{return "上方是桌面淡纹，下方是 Dock 示意。换个颜色看看效果。"}
        if !value.appearance.enabled{return "动态效果已关闭。开启后可以在画面里试试涟漪。"}
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion{return "系统开启了「减少动态效果」，预览中的动效已暂停。"}
        if ProcessInfo.processInfo.isLowPowerModeEnabled{return "低电量模式下动效已暂停。"}
        return tuning.ripple ? "点一下空白处看涟漪，点物件可以试用快捷动作。":"点物件可以测试动作。点击涟漪已关闭。"
    }
    private var preview:some View{
        VStack(alignment:.leading,spacing:12){
            previewTools
            StudioCanvas(art:art,design:value,dark:dark,editing:tab == .zones && !testing,
                         chrome:tab == .colors || tab == .bars,crop:crop,selected:selected,
                         select:{selection=$0;testLabel=""},begin:{draft.begin()},
                         move:{i,zone in if value.zones.indices.contains(i){alter{$0.zones[i]=zone}}},
                         finish:{draft.finish()},preview:test)
                .frame(width:536,height:302).clipShape(RoundedRectangle(cornerRadius:14))
                .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(.white.opacity(0.13)).allowsHitTesting(false))
            HStack(spacing:7){
                Image(systemName:testLabel.isEmpty ? "hand.point.up.left":"checkmark.circle.fill").foregroundStyle(accent)
                Text(hint).font(.system(size:12)).foregroundStyle(.secondary).lineLimit(2)
            }.frame(minHeight:23)
        }.frame(width:536,alignment:.top)
    }
    private func slider(_ title:String,_ number:Binding<Double>,_ range:ClosedRange<Double>)->some View{
        VStack(spacing:2){
            HStack{Text(title);Spacer();Text("\(Int((number.wrappedValue*100).rounded()))%").monospacedDigit().foregroundStyle(accent)}
            Slider(value:number,in:range,step:0.05,onEditingChanged:doneGesture).accessibilityLabel(title)
        }
    }
    private func preset(_ title:String,_ icon:String,_ look:DesktopMotion.Tuning.Look,_ style:DesktopMotion.Tuning.Style,_ density:Double,_ speed:Double)->some View{
        Button{
            overrideDark=nil
            alter{$0.appearance.enabled=true;$0.appearance.tuning = .init(look:look,style:style,density:density,speed:speed)}
        }label:{
            Label(title,systemImage:icon).font(.system(size:12,weight:.medium)).frame(maxWidth:.infinity)
        }.buttonStyle(.bordered).controlSize(.regular)
    }
    private var motion:some View{
        VStack(alignment:.leading,spacing:12){
            HStack{
                Text("桌面外观")
                Spacer()
                Toggle("动态效果",isOn:link(\.appearance.enabled)).toggleStyle(.switch).controlSize(.small)
            }
            Picker("桌面外观",selection:link(\.appearance.tuning.look)){
                Text("跟随系统").tag(DesktopMotion.Tuning.Look.auto)
                Text("白天").tag(DesktopMotion.Tuning.Look.day)
                Text("夜晚").tag(DesktopMotion.Tuning.Look.night)
            }.labelsHidden().pickerStyle(.segmented)
            HStack(spacing:6){
                preset("水光","drop.fill",.day,.bubbles,1.35,0.85)
                preset("星夜","moon.stars.fill",.night,.stars,1.5,0.65)
                preset("随昼夜","sun.haze.fill",.auto,.mixed,1,1)
            }
            Divider()
            VStack(alignment:.leading,spacing:10){
                Text("漂浮效果")
                Picker("漂浮效果",selection:link(\.appearance.tuning.style)){
                    Text("混合").tag(DesktopMotion.Tuning.Style.mixed)
                    Text("星光").tag(DesktopMotion.Tuning.Style.stars)
                    Text("气泡").tag(DesktopMotion.Tuning.Style.bubbles)
                }.labelsHidden().pickerStyle(.segmented)
                slider("密度",link(\.appearance.tuning.density),0.25...2)
                slider("速度",link(\.appearance.tuning.speed),0.5...2)
                HStack{
                    Toggle("点击涟漪",isOn:link(\.appearance.tuning.ripple))
                    Spacer()
                    Toggle("灯光呼吸",isOn:link(\.appearance.tuning.glow)).disabled(!value.zones.contains{$0.action == .light})
                }.toggleStyle(.switch).controlSize(.small)
            }.disabled(!value.appearance.enabled)
            if art.night==nil{Text("这套主题只有一张底图，日夜选项会改变浮光。").font(.caption).foregroundStyle(.secondary)}
        }
    }
    private func numeric(_ label:String,_ key:WritableKeyPath<SceneZone,CGFloat>,_ minimum:Double,_ limit:Double)->some View{
        let z=value.zones[selected]
        let v=Binding<Double>(get:{Double(z[keyPath:key])},set:{n in
            let i=selected
            alter{$0.zones[i][keyPath:key]=CGFloat(n)}
        })
        return HStack(spacing:7){
            Text(label).font(.caption).frame(width:17,alignment:.leading)
            Slider(value:v,in:minimum...max(minimum+0.000001,limit),onEditingChanged:doneGesture)
                .disabled(limit<=minimum).accessibilityLabel("热点"+label)
            Text(String(format:"%.1f%%",100*v.wrappedValue)).monospacedDigit().font(.caption).frame(width:48,alignment:.trailing)
        }.controlSize(.small)
    }
    private func insertZone(){
        let unused=actions.first{a in !value.zones.contains(where:{$0.action==a})} ?? .folder
        if let new=value.vacant(item:unused){
            let id=value.zones.count;alter{$0.zones.append(new)}
            selection=id;testing=false;crop=false;testLabel=""
        }else{notify("没有足够的空位，请缩小已有热点。",error:true)}
    }
    private func deleteZone(){
        let i=selected
        guard value.zones.count>1 else{return}
        alter{$0.zones.remove(at:i)}
        selection=max(0,i-1);testing=false;testLabel=""
    }
    private var hotspotPane:some View{
        let z=value.zones[selected]
        let lastLight=art.night != nil && z.action == .light && value.zones.filter{$0.action == .light}.count==1
        return VStack(alignment:.leading,spacing:11){
            HStack{
                Text("热点  \(value.zones.count) / 16").foregroundStyle(.secondary)
                Spacer()
                Button{insertZone()}label:{Label("添加",systemImage:"plus")}.disabled(value.zones.count>=16).accessibilityLabel("添加热点")
                Button{deleteZone()}label:{Image(systemName:"trash")}.disabled(value.zones.count<=1 || lastLight)
                    .accessibilityLabel("删除热点").help(lastLight ? "需保留一个日夜切换热点":"删除当前热点")
            }
            Picker("选中热点",selection:Binding(get:{selected},set:{selection=$0;testing=false;testLabel=""})){
                ForEach(value.zones.indices,id:\.self){i in
                    Text("\(i+1)    "+value.zones[i].action.label).tag(i)
                }
            }.labelsHidden()
            Picker("点击时",selection:Binding(get:{z.action},set:{a in
                let i=selected;alter{$0.zones[i].action=a};testing=false;testLabel=""
            })){
                ForEach(actions,id:\.self){action in
                    Label(action.label,systemImage:action.icon).tag(action)
                }
            }
            Divider()
            VStack(spacing:7){
                numeric("左",\.x,0,1-z.w);numeric("上",\.y,0,1-z.h)
                numeric("宽",\.w,0.01,1-z.x);numeric("高",\.h,0.01,1-z.y)
            }
            if z.action == .light{
                Toggle("点灯只切换景匣桌面",isOn:link(\.localLight)).toggleStyle(.switch).controlSize(.small)
                Text(value.localLight ? "系统外观保持不变。":"跟随系统时，点灯将请求切换 macOS 外观。").font(.caption).foregroundStyle(.secondary)
            }else{
                Text("按住 Option 再按方向键调大小。按住 Shift 加快移动。").font(.caption).foregroundStyle(.secondary)
            }
            Button("还原这套主题的热点"){alter{$0.zones=SceneZone.defaultZones(art.skin)};selection=0;testing=false}
                .buttonStyle(.plain).font(.caption).foregroundStyle(accent)
        }
    }
    private var colorBinding:Binding<Color>{
        Binding(get:{Color(nsColor:lakeColor(value.colors[keyPath:field]))},set:{c in
            guard let rgb=NSColor(c).usingColorSpace(.sRGB) else{return}
            func channel(_ d:CGFloat)->Int{Int((min(1,max(0,d))*255).rounded())}
            let code=(channel(rgb.redComponent)<<16) | (channel(rgb.greenComponent)<<8) | channel(rgb.blueComponent)
            hex="";alter{$0.colors[keyPath:field]=code}
        })
    }
    private func palette(_ title:String,_ colors:SceneColors)->some View{
        Button(title){hex="";alter{$0.colors=colors}}.buttonStyle(.bordered).controlSize(.regular)
    }
    private var colorPane:some View{
        VStack(alignment:.leading,spacing:12){
            HStack{
                Text("主题颜色")
                Spacer()
                Text(String(format:"文字对比度 %.1f",value.colors.contrast))
                    .font(.caption).monospacedDigit().foregroundStyle(value.colors.contrast<4.5 ? Color.orange:accent)
            }
            HStack(spacing:6){
                ForEach(SceneColors.colors.indices,id:\.self){i in
                    let option=SceneColors.colors[i]
                    Button{colorIndex=i;hex=""}label:{
                        VStack(spacing:5){
                            RoundedRectangle(cornerRadius:9).fill(Color(nsColor:lakeColor(value.colors[keyPath:option.field])))
                                .frame(height:36).overlay(RoundedRectangle(cornerRadius:9).strokeBorder(colorIndex==i ? accent:.white.opacity(0.2),lineWidth:colorIndex==i ? 2:1))
                            Text(option.label).font(.caption).foregroundStyle(colorIndex==i ? accent:.secondary)
                        }.frame(maxWidth:.infinity)
                    }.buttonStyle(.plain).accessibilityLabel("选择"+option.label+"颜色")
                }
            }
            HStack(spacing:10){
                ColorPicker("取色",selection:colorBinding,supportsOpacity:false).labelsHidden().help("打开系统取色器")
                TextField("颜色",text:Binding(get:{hex.isEmpty ? hexColor:hex},set:{s in
                    hex=String(s.prefix(9))
                    if let n=SceneColors.parse(hex){alter{$0.colors[keyPath:field]=n}}
                })).textFieldStyle(.roundedBorder).font(.system(size:12,design:.monospaced))
                Button("还原此色"){hex="";alter{$0.colors[keyPath:field]=SceneDesign(skin:art.skin).colors[keyPath:field]}}
            }
            HStack{
                palette("原配色",SceneDesign(skin:art.skin).colors)
                palette("海蓝",.init(base:0x071b34,surface:0x153854,accent:0x7df5fa,signal:0xf9cb78,ink:0xebfdff))
                palette("暮紫",.init(base:0x1b1533,surface:0x393051,accent:0xd1b7ff,signal:0xff997b,ink:0xfff3f9))
            }
            Divider()
            if art.skin.modern{
                Picker("经典材质",selection:link(\.tape)){
                    Text("金属").tag(false);Text("磁带").tag(true)
                }.pickerStyle(.segmented)
            }
            Picker("图标大小",selection:link(\.appearance.dockSize)){
                Text("跟随系统").tag(0)
                ForEach([42,52,62,72],id:\.self){Text("\($0) pt").tag($0)}
            }
            Text(value.colors.contrast<4.5 ? "文字和面板颜色太接近，建议增加对比。":"只调整景匣桌面、上沿淡纹和 Dock，其他应用的颜色保持原样。")
                .font(.caption).foregroundStyle(value.colors.contrast<4.5 ? Color.orange:.secondary)
        }
    }
    private var footer:some View{
        HStack(spacing:12){
            if let text=issueText{Text(text).foregroundStyle(.orange)}
            else if busy{ProgressView().controlSize(.small);Text(work)}
            else if !message.isEmpty{Text(message).foregroundStyle(warning ? Color.orange:.secondary)}
            else{
                Image(systemName:dirty ? "pencil.circle":"checkmark.circle").foregroundStyle(accent)
                Text(current ? "仅保存到这套桌面。原主题包保持不变。":"仅保存设置，导入这套桌面后生效。").foregroundStyle(.secondary)
            }
            Spacer()
            Button("取消"){dismiss()}.keyboardShortcut(.cancelAction)
            Button(current ? "保存并应用":"保存到此主题",action:save).keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent).disabled(saved==nil || issueText != nil)
        }.font(.system(size:12)).lineLimit(2).frame(height:36).controlSize(.large)
    }
    var body:some View{
        VStack(alignment:.leading,spacing:18){
            header
            HStack(alignment:.top,spacing:24){
                preview
                VStack(alignment:.leading,spacing:17){
                    pages
                    Group{
                        switch tab{
                        case .motion:motion
                        case .zones:hotspotPane
                        case .colors:colorPane
                        case .bars:
                            BarControls(value:link(\.appearance.bars),colors:value.colors,preview:art.illustrated,supplied:art.previewBars,
                                        dirty:dirty,editArtwork:editArtwork)
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading)
                }.frame(width:264,alignment:.top)
            }.frame(height:393,alignment:.top)
            Divider()
            footer
        }.padding(.horizontal,26).padding(.vertical,20)
        .frame(width:876).background(ink).preferredColorScheme(.dark).tint(accent)
        .disabled(busy).interactiveDismissDisabled(busy || dirty)
        .task{await load()}
        .onChange(of:tuning.look){_,_ in overrideDark=nil;testLabel=""}
        .alert("还原这套桌面的原始设置？",isPresented:$confirmReset){
            Button("取消",role:.cancel){}
            Button("还原"){draft.replace(SceneDesign(skin:art.skin));refreshControls()}
        }message:{Text("还原动效、热点和外观。可以撤销，保存后才会生效。")}
    }
}
