import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct LockVideoSource: Sendable {
    let name,key:String
}

struct LockGallery: Decodable, Sendable {
    struct Clip: Decodable, Identifiable, Sendable {
        let id,name,thumbnail:String
        // Only read fixed poster files, never paths provided by theme metadata.
        var image:NSImage? {
            guard let uuid=UUID(uuidString:id), uuid.uuidString==id else{return nil}
            let url=FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/com.apple.wallpaper/aerials/thumbnails")
                .appendingPathComponent(id+".png")
            guard url.path==thumbnail, url.resolvingSymlinksInPath().path==thumbnail else{return nil}
            return NSImage(contentsOf:url)
        }
    }
    let active:String?, idle:String, loaded:Bool, items:[Clip]
    var current:Clip? {items.first{$0.id==active}}
    static var supported:Bool {ProcessInfo.processInfo.operatingSystemVersion.majorVersion==27}
    static var flags:[String] {supported ? ["--native-lock"]:[]}

    static func perform(_ args:[String], execute:([String])throws->Data=run)throws->Self {
        var expected=args.last
        if args.first=="add" {
            struct Applied:Decodable{let selected:String}
            expected=try JSONDecoder().decode(Applied.self,from:execute(["wallpaper"]+args)).selected
        }
        let check = args.first=="add" || args.isEmpty ? ["status"]:args
        let data=try execute(["wallpaper"]+check)
        let result=try JSONDecoder().decode(Self.self,from:data)
        if args.first=="select" || args.first=="add" {
            guard result.loaded, let current=result.current,expected==current.id else {
                throw Failure("系统尚未加载所选视频。请重新检查。")
            }
        }else if args.first=="restore",result.active != nil{
            throw Failure("未能确认原墙纸。请重试。")
        }
        return result
    }
}

@MainActor final class LockLibrary:ObservableObject {
    @Published var snapshot:LockGallery?
    @Published var busy=false
    @Published var reading=false
    @Published var error:String?
    @Published var note:String?
    private var generation=0

    func refresh(){update([])}
    func update(_ args:[String]){
        guard LockGallery.supported, !busy else{return}
        if args.isEmpty && reading{return}
        generation+=1
        let request=generation
        busy = !args.isEmpty
        reading = args.isEmpty
        if busy{note=nil}
        error=nil
        Task{
            defer{if generation==request{busy=false;reading=false}}
            do{
                let result=try await Task.detached{try LockGallery.perform(args)}.value
                guard generation==request else{return}
                if args.isEmpty && (result.active != snapshot?.active || !result.loaded){note=nil}
                snapshot=result
                if !args.isEmpty {
                    note = args.first=="restore" ? "已恢复原墙纸。视频仍在这里，可随时重新选用。":
                        "系统已加载「"+(result.current?.name ?? "")+"」。用平常的锁屏键查看。"
                }
            }catch{
                if generation==request{self.error=error.localizedDescription;note=nil}
            }
        }
    }

    func chooseMovie(){
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.quickTimeMovie,.mpeg4Movie]
        panel.canChooseDirectories=false
        panel.allowsMultipleSelection=true
        panel.title="选择锁屏动画"
        panel.message="可选 1 到 3 段无声横向视频。景匣会自动转换，先用第一段作系统墙纸和锁屏动画。独立屏保与空闲计时保持原样。"
        panel.prompt="添加并使用"
        guard panel.runModal() == .OK else{return}
        guard (1...3).contains(panel.urls.count) else{
            error="一次最多添加 3 段视频。请重新选择。"
            return
        }
        var args=["add"]
        for file in panel.urls{
            let name=String(file.deletingPathExtension().lastPathComponent.prefix(60))
            args+=["--clip",name.hasPrefix("-") ? "视频 "+name:name,file.path]
        }
        update(args)
    }
    func use(_ source:LockVideoSource){
        update(["add","--saver",source.key,"--title="+source.name])
    }
    func openSettings(){
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.Wallpaper-Settings.extension")!)
    }
}

struct LockLibraryView:View {
    @ObservedObject var library:LockLibrary
    let source:LockVideoSource?
    @Environment(\.dismiss) private var dismiss
    @ViewState private var preview:LockGallery.Clip?
    private var active:LockGallery.Clip?{library.snapshot?.current}

    private func tile(_ item:LockGallery.Clip)->some View{
        let selected=active?.id==item.id && library.snapshot?.loaded==true
        return ZStack(alignment:.topLeading){
            Button{
                if !selected{library.update(["select",item.id])}
            }label:{
                VStack(alignment:.leading,spacing:8){
                    ZStack(alignment:.topTrailing){
                        Group{
                            if let image=item.image{Image(nsImage:image).resizable().scaledToFill()}
                            else{Color.white.opacity(0.05)}
                        }.frame(width:176,height:106).clipped()
                        if selected{
                            Image(systemName:"checkmark.circle.fill").symbolRenderingMode(.palette)
                                .foregroundStyle(ink,accent).font(.system(size:19)).padding(8)
                        }
                    }.clipShape(RoundedRectangle(cornerRadius:12))
                        .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(selected ? accent:.white.opacity(0.14),lineWidth:selected ? 2:1))
                    Text(item.name).font(.system(size:12,weight:.medium)).lineLimit(1)
                        .foregroundStyle(selected ? accent:.white)
                }.frame(width:176,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain).help(selected ? "正在使用":("设为锁屏动画 · "+item.name))
                .accessibilityLabel(item.name+(selected ? "，正在使用":"，设为锁屏动画"))
            Button{preview=item}label:{
                Image(systemName:"play.fill").font(.system(size:11,weight:.bold))
                    .frame(width:26,height:26).background(.black.opacity(0.6),in:Circle())
            }.buttonStyle(.plain).padding(6)
                .accessibilityLabel("预览"+item.name).help("只看视频，不切换墙纸")
        }.disabled(library.busy)
    }

    var body:some View{
        VStack(alignment:.leading,spacing:16){
            HStack {
                Text("锁屏动画").font(.title2.bold())
                Spacer()
                Button("完成"){dismiss()}.keyboardShortcut(.cancelAction).disabled(library.busy)
            }
            Text("点播放键先预览，点图片切换。锁屏时播放，解锁后停在当前帧。会同时更换系统墙纸，保留景匣桌面和空闲计时。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            let clips=library.snapshot?.items ?? []
            if !clips.isEmpty{
                ScrollView{
                    LazyVGrid(columns:Array(repeating:GridItem(.fixed(176)),count:3),spacing:16){
                        ForEach(clips){item in tile(item)}
                    }
                }.frame(height:clips.count>3 ? 286:138)
            }else{
                VStack(spacing:8){
                    Image(systemName:"play.rectangle.on.rectangle").font(.title).foregroundStyle(accent)
                    Text(source==nil ? "选择一段本地视频开始":"使用已导入主题的视频，或选择本地视频")
                        .font(.callout)
                }.frame(maxWidth:.infinity,minHeight:92).background(.white.opacity(0.045),in:RoundedRectangle(cornerRadius:14))
            }
            HStack(spacing:10){
                if let source{
                    Button("使用主题视频"){library.use(source)}.help("使用「"+source.name+"」的锁屏视频")
                        .buttonStyle(.borderedProminent)
                }
                Button("选择视频…"){library.chooseMovie()}
                Spacer()
                if active != nil{
                    Button("恢复原墙纸"){library.update(["restore"])}.buttonStyle(.link)
                        .help("恢复首次使用景匣前的系统墙纸，保留视频供以后选择")
                }
            }.disabled(library.busy)
            Divider()
            if library.busy{
                HStack{ProgressView().controlSize(.small);Text("正在准备视频并核对系统播放状态，转换较长的视频需要一些时间。")}
            }else if let error=library.error{
                Text(error).foregroundStyle(.orange).lineLimit(3).help(error)
                HStack{
                    Button("重新检查"){library.refresh()}
                    Button("打开墙纸设置"){library.openSettings()}.buttonStyle(.link)
                }
            }else{
                Text(library.note ?? "一次可加 3 段无声横向 MOV 或 MP4。在本机转换，保留原片。")
                    .foregroundStyle(library.note==nil ? Color.secondary:accent).fixedSize(horizontal:false,vertical:true)
            }
            Text("使用当前账户的系统航拍目录。macOS 更新后可能需要重新应用。无需辅助功能或管理员密码。")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }.font(.system(size:13)).padding(24).frame(width:600).background(ink)
            .preferredColorScheme(.dark).tint(accent).interactiveDismissDisabled(library.busy)
            .sheet(item:$preview){item in MoviePreview(name:item.name,key:item.id,aerial:true)}
    }
}
