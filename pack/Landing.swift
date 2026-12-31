import AppKit
import SwiftUI
import Combine

struct Landing:View {
    @ObservedObject var m:Model
    @ViewState private var art = DesktopArt.sample
    @ViewState private var status = DesktopStatus.empty
    @ViewState private var night = true
    @ViewState private var probe:Task<Void,Never>?
    @ViewState private var modified=false
    @ViewState private var details=false
    @ViewState private var page=0
    @ViewState private var automation=false
    @ViewState private var movie=false
    @ViewState private var creator=false
    @ViewState private var made:URL?
    private var saver:Recent?{m.history.first{$0.saverKey != nil}}

    private func update(_ action:String?=nil){
        guard m.busy.isEmpty else{return}
        if action=="--ensure-desktop" && !m.confirm("启动景匣桌面？","运行时默认隐藏系统 Dock。点「恢复原貌」即可关闭景匣效果。","启动"){return}
        if action != nil {m.busy="正在更新桌面";m.resetNote()}
        let previousID=status.themeID
        probe?.cancel()
        probe=Task { @MainActor in
            do{
                let next=try await Task.detached{try DesktopStatus.command(action,themeID:previousID)}.value
                guard !Task.isCancelled else{return}
                if action==nil {
                    let latest=try await Task.detached{try DesktopArt.read()}.value
                    guard !Task.isCancelled else{return}
                    if art?.id != latest.id {modified=false}
                    art=latest
                    if !modified && latest.installed {
                        night=next.tuning.look == .auto ? NSApp.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua : next.tuning.look == .night
                    }
                }
                // Never enable the sample's controls with the active desktop's status.
                status=next
            }catch{
                if !Task.isCancelled{m.error=error.localizedDescription}
            }
            if action != nil {m.busy=""}
        }
    }
    private var phase:some View {
        HStack(spacing:2){
            ForEach([false,true],id:\.self){isNight in
                Button{
                    modified=true
                    withAnimation(.easeInOut(duration:0.24)){night=isNight}
                }label:{
                    Image(systemName:isNight ? "moon.stars.fill":"sun.max.fill")
                        .font(.system(size:14)).frame(width:35,height:27)
                        .foregroundStyle(night==isNight ? ink:.white)
                        .background(night==isNight ? Color.white:.clear,in:Capsule())
                }.accessibilityLabel(isNight ? "预览夜景":"预览日景")
            }
        }.padding(3).background(.black.opacity(0.46),in:Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.22))).help("只切换预览，不改变系统外观")
    }
    private var header:some View {
        HStack(spacing:8){
            Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:40,height:40)
            Text("景匣").font(.system(size:22,weight:.bold))
            Text("SCENEPACK").font(.system(size:10,weight:.semibold)).tracking(2.3)
                .foregroundStyle(.white.opacity(0.72)).padding(.leading,3)
            Spacer()
            Button{made=nil;creator=true}label:{
                Label("做主题",systemImage:"wand.and.stars")
                    .font(.system(size:13,weight:.semibold)).padding(.horizontal,14).frame(height:34)
                    .background(.black.opacity(0.36),in:Capsule())
                    .overlay(Capsule().stroke(.white.opacity(0.22)))
            }.help("打开创作指南，或把素材文件夹做成主题包")
            Button{m.choose()}label:{
                Label("打开主题包",systemImage:"plus")
                    .font(.system(size:13,weight:.semibold)).padding(.horizontal,17).frame(height:34)
                    .background(.ultraThinMaterial,in:Capsule())
                    .overlay(Capsule().stroke(.white.opacity(0.25)))
            }.help("也可以将 .scenepack 文件拖进窗口")
            Button{m.off()}label:{
                Label("恢复原貌",systemImage:"power")
                    .font(.system(size:13,weight:.semibold)).padding(.horizontal,17).frame(height:34)
                    .background(Color.white.opacity(0.95),in:Capsule()).foregroundStyle(ink)
            }.help("一键关闭景匣效果和登录自启动。保留主题、编辑和视频，Chrome 请单独确认。")
        }
    }
    private func actions(_ art:DesktopArt)->some View{
        HStack(spacing:17){
            VStack(alignment:.leading,spacing:9){
                HStack(spacing:7){
                    Circle().fill(status.running ? accent:Color.white.opacity(0.76)).frame(width:7,height:7)
                    Text(art.installed ? (status.running ? "当前桌面   ·   "+status.state+status.layerSummary : "桌面未启动   ·   预览"):"内置主题预览")
                        .font(.system(size:12,weight:.medium)).foregroundStyle(.white.opacity(0.88))
                }
                Text(art.name).font(.system(size:33,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.52)
            }.shadow(color:.black.opacity(0.36),radius:7)
            Spacer(minLength:5)
            Button{m.showWorld()}label:{
                Label("应用图鉴",systemImage:"square.grid.2x2.fill")
                    .font(.system(size:14,weight:.semibold)).padding(.horizontal,17).frame(height:38)
                    .background(.ultraThinMaterial,in:Capsule())
                    .overlay(Capsule().stroke(.white.opacity(0.42)))
            }.help("从当前桌面进入，按主题陈列和启动本机应用。")
            Button{m.editor=art}label:{
                Label("编辑桌面",systemImage:"slider.horizontal.3")
                    .font(.system(size:14,weight:.semibold)).padding(.horizontal,17).frame(height:38)
                    .background(status.running ? accent:Color.white.opacity(0.15),in:Capsule())
                    .foregroundStyle(status.running ? ink:Color.white)
            }.disabled(status.state=="正在查看")
            if art.installed || status.running {
                if status.running{
                    Toggle("动态效果",isOn:Binding(get:{status.enabled},set:{update($0 ? "--motion-on":"--motion-off")}))
                        .toggleStyle(.switch).controlSize(.small).fixedSize()
                }
                if !status.running {Button{update("--ensure-desktop")}label:{
                    Label("启动桌面",systemImage:"play.fill")
                        .font(.system(size:14,weight:.medium)).padding(.horizontal,18).frame(height:38)
                        .background(status.running ? Color.white.opacity(0.15):accent,in:Capsule())
                        .foregroundStyle(status.running ? .white:ink)
                }.help("只开启已保存的桌面和 Dock，不切换其他组件")}
            }else{
                Button{m.sample()}label:{
                    Label("试试这套主题",systemImage:"eye").fontWeight(.semibold)
                        .padding(.horizontal,18).frame(height:38).background(accent,in:Capsule()).foregroundStyle(ink)
                }
            }
        }
    }
    private var hero:some View {
        ZStack{
            if let art{Image(nsImage:art.day).resizable().scaledToFill().frame(width:920,height:342).clipped()}
            if let picture=art?.night{
                Image(nsImage:picture).resizable().scaledToFill().frame(width:920,height:342).clipped().opacity(night ? 1:0)
            }
            LinearGradient(stops:[.init(color:.black.opacity(0.52),location:0),.init(color:.clear,location:0.36),
                                  .init(color:.clear,location:0.48),.init(color:ink,location:1)],startPoint:.top,endPoint:.bottom)
            VStack(alignment:.trailing,spacing:16){
                header
                if art?.night != nil{phase}
                Spacer()
                if let art{actions(art)}
                else{Text("打开主题包来预览自己的桌面。")}
            }.padding(.horizontal,34).padding(.top,37).padding(.bottom,29)
        }.frame(width:920,height:342)
    }
    private var entries:[ThemeCard?] {
        var rows=m.themes.map{Optional($0)}
        if !m.themes.contains(where:{$0.desktopID != nil && $0.desktopID==DesktopArt.sample?.id}){
            rows.append(nil)
        }
        return rows
    }
    private var pageCount:Int{max(1,(entries.count+2)/3)}
    private var addTile:some View{
        Button{m.choose()}label:{
            VStack(spacing:7){
                Image(systemName:"plus").font(.system(size:17,weight:.medium)).foregroundStyle(accent)
                Text("添加主题").font(.system(size:14,weight:.medium))
                Text("拖入 .scenepack 或点这里选文件").font(.caption).foregroundStyle(.secondary)
            }.frame(width:274,height:122)
                .background(Color.white.opacity(0.035),in:RoundedRectangle(cornerRadius:16))
                .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(.white.opacity(0.2),style:StrokeStyle(lineWidth:1,dash:[5,5])))
                .contentShape(Rectangle())
        }
    }
    private var shelf:some View{
        let cards=entries
        let first=min(page,pageCount-1)*3
        return VStack(alignment:.leading,spacing:0){
            HStack(spacing:11){
                Text("我的主题").font(.system(size:17,weight:.semibold))
                if m.report != nil{
                    Button{details=true}label:{
                        Label(m.note,systemImage:m.report?.complete==true ? "checkmark.circle.fill":"exclamationmark.circle.fill")
                            .foregroundStyle(m.report?.complete==true ? accent:Color.orange)
                        Text("详情").underline()
                    }.help("查看每项结果")
                }else if !m.note.isEmpty {
                    Text(m.note).foregroundStyle(accent).lineLimit(1).help(m.note)
                }else if m.skipped>0 {
                    Text("有 "+String(m.skipped)+" 份副本无法核对，已保留。").foregroundStyle(Color.orange)
                }else{
                    Text("点封面选组件，点启用沿用上次的选择").foregroundStyle(.secondary)
                }
                if let url=m.exported{Button("显示文件"){NSWorkspace.shared.open(url)}.foregroundStyle(accent).fixedSize()}
                Spacer(minLength:4)
                if pageCount>1{
                    Button{page=max(0,page-1)}label:{Image(systemName:"chevron.left").frame(width:24,height:24)}
                        .disabled(page==0).accessibilityLabel("上一页主题")
                    Text("\(page+1) / \(pageCount)").monospacedDigit().foregroundStyle(.secondary)
                    Button{page=min(pageCount-1,page+1)}label:{Image(systemName:"chevron.right").frame(width:24,height:24)}
                        .disabled(page+1>=pageCount).accessibilityLabel("下一页主题")
                }
            }.frame(height:56).font(.system(size:12))
            HStack(spacing:15){
                ForEach(first..<min(cards.count,first+3),id:\.self){ index in
                    let card=cards[index]
                    ThemeTile(m:m,entry:card,active:status.running && status.themeID==(card?.desktopID ?? (card==nil ? DesktopArt.sample?.id:nil)))
                        .id(card?.key ?? "built-in")
                }
                if cards.count-first<3{addTile}
                if cards.count==1{
                    Button{m.sample("finder")}label:{
                        ZStack(alignment:.bottomLeading){
                            Image(nsImage:NSImage(named:"Daylight") ?? NSImage()).resizable().scaledToFill()
                                .frame(width:274,height:122).clipped()
                            LinearGradient(colors:[.clear,.black.opacity(0.72)],startPoint:.top,endPoint:.bottom)
                            Label("访达日夜对照",systemImage:"folder").font(.headline).padding(15)
                        }.frame(width:274,height:122).clipShape(RoundedRectangle(cornerRadius:16))
                    }
                }
            }.frame(maxWidth:.infinity,alignment:.leading).frame(height:122)
        }.padding(.horizontal,34)
    }
    private var footer:some View{
        HStack(spacing:16){
            Button{
                if let card=m.themes.first(where:{$0.desktopID==art?.id && $0.desktopID != nil}) ?? m.themes.first{
                    if let url=card.source{m.load(url,card:card,showStyle:true)}
                }else{m.sample("apps")}
            }label:{Label("应用配色",systemImage:"paintpalette")}
            Button{m.resetNote();automation=true}label:{Label("自动化与锁屏",systemImage:"lock.display")}
            Button{if let chrome=m.chrome {m.assistant=chrome}else{m.sample("chrome")}}label:{
                Label("Chrome 外观",systemImage:"globe")
            }
            if saver != nil {Button{movie=true}label:{Label("演示屏保",systemImage:"play.rectangle")}}
            Spacer()
            if !m.history.isEmpty {
                Button{m.undo()}label:{Label("撤销最近一次",systemImage:"arrow.uturn.backward")}
            }
            Menu{
                if status.running { Button("仅停止桌面"){update("--quit-and-restore")} }
                Button("应用连接…"){m.links=true}
                Button("预览潮汐电台"){m.sample()}
                Button("访达日夜对照"){m.sample("finder")}
                Divider()
                Button("清理主题导入记录…"){m.uninstall(themesOnly:true)}
                Button("卸载景匣…"){m.uninstall()}
            }label:{Label("更多",systemImage:"ellipsis.circle")}.menuStyle(.borderlessButton).fixedSize()
            Text("v"+(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""))
                .foregroundStyle(.tertiary)
        }.font(.system(size:12.5)).foregroundStyle(.secondary).padding(.horizontal,35).frame(height:80)
    }
    var body:some View {
        VStack(spacing:0){
            hero
            shelf
            footer
        }.background(ink).buttonStyle(.plain)
            .onChange(of:m.revision){_,_ in page=0;update()}
            .onChange(of:pageCount){_,n in page=min(page,n-1)}
            .sheet(isPresented:$creator,onDismiss:{
                if let url=made{made=nil;m.load(url)}
            }){CreatorPanel{made=$0}}
            .sheet(isPresented:$details){if let r=m.report{OffDetails(report:r)}}
            .sheet(isPresented:$automation,onDismiss:{m.refresh();update()}){
                AutomationPanel(themeVideo:saver.flatMap{ entry in
                    entry.saverKey.map{LockVideoSource(name:entry.name,key:$0)}
                })
            }
            .onChange(of:m.editor?.id){_,id in if id==nil{modified=false;update()}}
            .onReceive(DistributedNotificationCenter.default().publisher(for:Skin.changed)
                .debounce(for:.milliseconds(250),scheduler:RunLoop.main)){_ in update()}
            .sheet(isPresented:$movie){
                if let recent=saver,let key=recent.saverKey{MoviePreview(name:recent.name,key:key)}
            }
            .onAppear{update()}
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in update();if m.available{m.refresh()}}
            .onReceive(DistributedNotificationCenter.default().publisher(for:Notification.Name("studio.blockdesk.workshop.motion-changed"))
                .debounce(for:.milliseconds(300),scheduler:RunLoop.main)){_ in update()}
            .onChange(of:m.history.map(\.id)){_,_ in update()}
            .onDisappear{if m.busy.isEmpty{probe?.cancel()}}
    }
}

struct FinderPreview:View {
    let image:NSImage
    let night:Bool
    @ViewState private var original=false
    var body:some View{
        ZStack(alignment:.bottomTrailing){
            (night ? ink:Color.white)
            Image(nsImage:image).resizable().aspectRatio(contentMode:.fit)
                .opacity(original ? 1:(night ? 0.33:0.42))
            if !original{
                VStack(spacing:0){
                    HStack(spacing:6){
                        ForEach([Color.red,.orange,.green],id:\.self){color in Circle().fill(color).frame(width:9)}
                        Text("访达预览").fontWeight(.medium).padding(.leading,7);Spacer()
                    }.frame(height:36)
                    Divider()
                    ForEach(["工作文档","旅行照片","桌面主题","音乐收藏"],id:\.self){file in
                        HStack(spacing:9){
                            Image(systemName:"folder.fill").foregroundStyle(.cyan)
                            Text(file)
                            Spacer()
                            Text("文件夹").foregroundStyle(.secondary).font(.caption)
                        }.padding(.horizontal,12).frame(height:33)
                         .background(file=="工作文档" ? Color.blue.opacity(0.2):.clear,in:RoundedRectangle(cornerRadius:6))
                    }
                    Spacer()
                }.padding(.horizontal,16).environment(\.colorScheme,night ? .dark:.light)
                    .foregroundStyle(night ? .white:ink)
            }
            Button(original ? "查看文件名":"原图"){original.toggle()}.buttonStyle(.plain)
                .font(.caption).padding(.horizontal,10).padding(.vertical,6)
                .background(.black.opacity(0.54),in:Capsule()).foregroundStyle(.white).padding(10)
        }
    }
}
