import AppKit
import SwiftUI
import Combine

// Never expose a path supplied by a theme as a process to launch.
struct DesktopStatus: Decodable {
    let running, enabled: Bool
    let state: String
    let tuning: DesktopMotion.Tuning
    static let empty = Self(running:false, enabled:true, state:"正在查看", tuning:.init())
    static func command(_ action:String?=nil,tuning:DesktopMotion.Tuning?=nil) throws -> Self {
        let host=Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/SceneDesktop.app/Contents/MacOS/Workshop")
        func invoke(_ flag:String) throws -> Data {
            let task=Process(), pipe=Pipe()
            task.executableURL=host
            task.arguments=[flag]
            if flag=="--tune",let tuning{
                task.arguments=[flag,String(decoding:try JSONEncoder().encode(tuning),as:UTF8.self)]
            }
            task.standardOutput=pipe
            task.standardError=FileHandle.nullDevice
            try task.run()
            let result=pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            guard task.terminationStatus == 0 else{
                throw Failure("桌面操作未完成，请检查是否仍在运行旧版本，或有尚未关闭的对话框。")
            }
            return result
        }
        if let action { _ = try invoke(action) }
        var result=try JSONDecoder().decode(Self.self,from:invoke("--motion-status"))
        // A fresh desktop can still be creating its windows when launch returns.
        for _ in 0..<2 where result.state=="等待响应" && !Task.isCancelled {
            result=try JSONDecoder().decode(Self.self,from:invoke("--motion-status"))
        }
        return result
    }
}

struct DesktopArt {
    let name:String
    let day:NSImage
    let night:NSImage?
    var installed:Bool = true
    var colors=Skin()
    var light:CGRect?=CGRect(x:0.292,y:0.274,width:0.054,height:0.096)
    static var sample:Self {
        Self(name:"潮汐电台",day:NSImage(named:"Daylight")!,night:NSImage(named:"Harbor"),installed:false)
    }
    static func read() -> Self {
        struct Zone:Decodable{let action:String;let rect:[CGFloat]}
        struct Art:Decodable{
            let name:String;let png,nightPng:Data?
            let palette:[String:String]?
            let hotspots:[Zone]?
        }
        let url=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/Application Support/Blockdesk Workshop/Skins/Active.blockskin")
        let res=Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/SceneDesktop.app/Contents/Resources")
        guard let attrs=try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
              attrs.isRegularFile==true,attrs.isSymbolicLink==false,(attrs.fileSize ?? Int.max)<=16*1024*1024,
              var raw=try? Data(contentsOf:url) else{return .sample}
        if raw==Data("tape".utf8),let skin=try? Data(contentsOf:res.appendingPathComponent("Sixth.blockskin")) {raw=skin}
        if raw==Data("lake".utf8) || raw==Data("orbit".utf8){
            let lake=raw==Data("lake".utf8)
            if let image=NSImage(contentsOf:res.appendingPathComponent(lake ? "Workshop.png":"Orbit.png")){
                return Self(name:lake ? "湖畔小屋":"轨道空间站",day:image,night:nil)
            }
        }
        guard let a=try? JSONDecoder().decode(Art.self,from:raw),
              let image=a.png.flatMap({NSImage(data:$0)}) ?? NSImage(contentsOf:res.appendingPathComponent("Orbit.png"))
        else{return .sample}
        let rect=a.hotspots?.first{$0.action=="light"}?.rect
        let lamp=rect.flatMap{r -> CGRect? in
            guard r.count==4,r.allSatisfy({(0...1).contains($0)}) else{return nil}
            return CGRect(x:r[0],y:r[1],width:r[2],height:r[3])
        }
        return Self(name:a.name,day:image,night:a.nightPng.flatMap{NSImage(data:$0)},
                    colors:Skin(palette:a.palette),light:lamp)
    }
}

private struct SceneTile: View {
    let title,caption,icon:String
    let image:NSImage
    var body: some View {
        ZStack(alignment:.bottomLeading) {
            Image(nsImage:image).resizable().scaledToFill().frame(width:274,height:125).clipped()
            LinearGradient(colors:[ink.opacity(0.04),ink.opacity(0.85)],startPoint:.top,endPoint:.bottom)
            LinearGradient(colors:[ink.opacity(0.55),.clear],startPoint:.leading,endPoint:.trailing)
            VStack(alignment:.leading,spacing:5){
                HStack{
                    Image(systemName:icon).font(.system(size:18,weight:.medium))
                    Spacer()
                    Image(systemName:"arrow.up.right").font(.system(size:12,weight:.medium))
                        .padding(7).background(.black.opacity(0.24),in:Circle())
                }
                Spacer()
                Text(title).font(.system(size:17,weight:.semibold))
                Text(caption).font(.system(size:12)).lineLimit(1).foregroundStyle(.white.opacity(0.77))
            }.padding(.horizontal,17).padding(.vertical,14)
        }.frame(width:274,height:125).clipShape(RoundedRectangle(cornerRadius:16))
          .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(.white.opacity(0.13)))
          .contentShape(Rectangle())
    }
}

struct Landing:View {
    @ObservedObject var m:Model
    @ViewState private var art = DesktopArt.sample
    @ViewState private var status = DesktopStatus.empty
    @ViewState private var night = true
    @ViewState private var probe:Task<Void,Never>?
    @ViewState private var modified=false
    @ViewState private var chromePicture:NSImage?
    @ViewState private var inspector=false
    @ViewState private var movie=false
    private var saver:Recent?{m.history.first{$0.saverKey != nil}}

    private func update(_ action:String?=nil){
        guard m.busy.isEmpty else{return}
        if action=="--ensure-desktop" && !m.confirm("启动景匣桌面？","运行时默认隐藏系统 Dock。点「停止桌面」即可恢复。","启动"){return}
        if action != nil {m.busy="正在更新桌面"}
        probe?.cancel()
        probe=Task { @MainActor in
            do{
                let next=try await Task.detached{try DesktopStatus.command(action)}.value
                guard !Task.isCancelled else{return}
                status=next
                if action==nil {
                    art=await Task.detached{DesktopArt.read()}.value
                    if !modified && art.installed {
                        night=next.tuning.look == .auto ? NSApp.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua : next.tuning.look == .night
                    }
                }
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
            if saver != nil {
                Button{movie=true}label:{
                    Label("演示屏保",systemImage:"play.rectangle")
                        .font(.system(size:13,weight:.medium)).padding(.horizontal,16).frame(height:34)
                        .background(.black.opacity(0.4),in:Capsule())
                }.help("播放主题包里的无声视频，不锁定电脑")
            }
            Button{m.choose()}label:{
                Label("打开主题包",systemImage:"plus")
                    .font(.system(size:13,weight:.semibold)).padding(.horizontal,17).frame(height:34)
                    .background(.ultraThinMaterial,in:Capsule())
                    .overlay(Capsule().stroke(.white.opacity(0.25)))
            }.help("也可以将 .scenepack 文件拖进窗口")
        }
    }
    private var actions:some View{
        HStack(spacing:17){
            VStack(alignment:.leading,spacing:9){
                HStack(spacing:7){
                    Circle().fill(status.running ? accent:Color.white.opacity(0.76)).frame(width:7,height:7)
                    Text(art.installed ? (status.running ? "当前桌面   ·   "+status.state : "桌面已停止"):"内置主题预览")
                        .font(.system(size:12,weight:.medium)).foregroundStyle(.white.opacity(0.88))
                }
                Text(art.name).font(.system(size:33,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.52)
            }.shadow(color:.black.opacity(0.36),radius:7)
            Spacer(minLength:5)
            Button{inspector=true}label:{
                Label("调节桌面",systemImage:"slider.horizontal.3")
                    .font(.system(size:14,weight:.semibold)).padding(.horizontal,17).frame(height:38)
                    .background(status.running ? accent:Color.white.opacity(0.15),in:Capsule())
                    .foregroundStyle(status.running ? ink:Color.white)
            }.disabled(status.state=="正在查看")
            if art.installed || status.running {
                if status.running{
                    Toggle("动态效果",isOn:Binding(get:{status.enabled},set:{update($0 ? "--motion-on":"--motion-off")}))
                        .toggleStyle(.switch).controlSize(.small).fixedSize()
                }
                Button{update(status.running ? "--quit-and-restore":"--ensure-desktop")}label:{
                    Label(status.running ? "停止桌面":"启动桌面",systemImage:status.running ? "stop.fill":"play.fill")
                        .font(.system(size:14,weight:.medium)).padding(.horizontal,18).frame(height:38)
                        .background(status.running ? Color.white.opacity(0.15):accent,in:Capsule())
                        .foregroundStyle(status.running ? .white:ink)
                }.help(status.running ? "退出桌面并还原系统 Dock":"启动当前主题")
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
            Image(nsImage:art.day).resizable().scaledToFill().frame(width:920,height:385).clipped()
            if let picture=art.night{
                Image(nsImage:picture).resizable().scaledToFill().frame(width:920,height:385).clipped().opacity(night ? 1:0)
            }
            LinearGradient(stops:[.init(color:.black.opacity(0.52),location:0),.init(color:.clear,location:0.36),
                                  .init(color:.clear,location:0.48),.init(color:ink,location:1)],startPoint:.top,endPoint:.bottom)
            VStack(alignment:.trailing,spacing:16){
                header
                if art.night != nil{phase}
                Spacer()
                actions
            }.padding(.horizontal,34).padding(.top,37).padding(.bottom,29)
        }.frame(width:920,height:385)
    }
    var body:some View {
        VStack(spacing:0){
            hero
            HStack(spacing:15){
                Button{m.sample()}label:{
                    SceneTile(title:"潮汐电台",caption:"预览内置主题",icon:"water.waves",image:NSImage(named:"Harbor")!)
                }
                Button{m.sample("finder")}label:{
                    SceneTile(title:"访达日夜对照",caption:"看看文件名在亮暗背景上的效果",icon:"folder",image:NSImage(named:"Daylight")!)
                }
                Button{if let chrome=m.chrome{m.assistant=chrome}else{m.sample("chrome")}}label:{
                    SceneTile(title:"Chrome 外观",caption:m.chrome?.name ?? "预览标签页和工具栏",icon:"globe",image:chromePicture ?? NSImage(named:"Browser")!)
                }
            }
            HStack(spacing:21){
                if !m.history.isEmpty{
                    Button{m.undo()}label:{Label("撤销最近一次",systemImage:"arrow.uturn.backward")}
                    Button("还原所有主题…"){m.uninstall(themesOnly:true)}
                }else{Text("将 .scenepack 主题包拖到这里，先预览再导入。")}
                Spacer()
                Text("景匣 "+(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""))
                    .foregroundStyle(.tertiary)
                Button("卸载景匣…"){m.uninstall()}
            }.font(.system(size:12)).foregroundStyle(.secondary).padding(.horizontal,36).frame(height:90)
        }.background(ink).buttonStyle(.plain)
            .sheet(isPresented:$inspector,onDismiss:{modified=false;update()}){
                DesktopInspector(art:art,status:status)
            }
            .sheet(isPresented:$movie){
                if let recent=saver,let key=recent.saverKey{MoviePreview(name:recent.name,key:key)}
            }
            .onAppear{update()}
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in update()}
            .task(id:m.chrome?.id){
                chromePicture=nil
                if let theme=m.chrome,let root=try? await theme.verified(),!Task.isCancelled{
                    chromePicture=NSImage(contentsOf:root.appendingPathComponent("newtab/scene.png"))
                }
            }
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
