import SwiftUI
import AppKit
import UniformTypeIdentifiers

// Produce a fully validated preview before replacing the previous draft.
// The draft and its previews have independent lifetimes in Model.
enum DraftPack{
    static func create(_ write:(URL)throws->Void)throws->(URL,Plan,URL){
        let tmp=try fresh()
        var keep=false,cache:URL?
        defer{
            if !keep{
                try? FileManager.default.removeItem(at:tmp)
                if let cache{try? FileManager.default.removeItem(at:cache)}
            }
        }
        let out=tmp.appendingPathComponent("edited.scenepack")
        try write(out)
        let path=try fresh();cache=path
        let raw=try run(["plan",out.path,"--thumbs",path.path]+LockGallery.flags)
        let preview=try JSONDecoder().decode(Plan.self,from:raw)
        keep=true;return (out,preview,path)
    }
}

struct BarSample:View {
    let options:SceneBars
    let source:String?
    let images:[String:String]
    let night:Bool
    var imagePath:String?=nil
    var inspecting:String?=nil
    var extraApps:Int=0
    @ViewState private var background:Skin?
    var body:some View{
        ZStack{
            LinearGradient(colors:[Color(red:0.09,green:0.20,blue:0.32),Color(red:0.17,green:0.34,blue:0.42),ink],startPoint:.topTrailing,endPoint:.bottomLeading)
            if let picture=imagePath.flatMap({NSImage(contentsOfFile:$0)}) ?? (night ? background?.nightImage:nil) ?? background?.customImage{
                GeometryReader{p in
                    Image(nsImage:picture).resizable().scaledToFill().frame(width:p.size.width,height:p.size.height).clipped()
                }
            }
            BarArtwork(skin:background ?? .orbit,options:options,night:night,inspecting:inspecting,extraApps:extraApps)
        }.task(id:[source ?? ""]+images.keys.sorted().flatMap{[$0,images[$0] ?? ""]}){
            let source=source,images=images
            let next=await Task.detached{
                var skin=source.flatMap{try? Skin.read(URL(fileURLWithPath:$0))} ?? .orbit
                skin.barImages=images.compactMapValues{SceneLayerStore.file($0)}
                return skin
            }.value
            if !Task.isCancelled{background=next}
        }
    }
}

private struct BarArtwork:NSViewRepresentable{
    let skin:Skin
    let options:SceneBars
    let night:Bool
    let inspecting:String?
    let extraApps:Int
    func makeNSView(context:Context)->Artwork{Artwork()}
    func updateNSView(_ v:Artwork,context:Context){
        v.skin=skin;v.skin.appearance.bars=options;v.skin.barNight=night
        v.focus=inspecting;v.extra=extraApps;v.needsDisplay=true
    }
    final class Artwork:NSView{
        var skin=Skin.orbit
        var focus:String?
        var extra=0
        // Representative apps are drawn locally. No application is launched.
        let samples:[(String,String)]=[("com.apple.Safari","safari.fill"),("com.microsoft.VSCode","chevron.left.forwardslash.chevron.right"),
            ("com.openai.codex","command"),("com.apple.Terminal","terminal.fill"),("com.apple.mail","envelope.fill"),
            ("com.apple.Music","music.note"),("com.apple.Notes","note.text"),("com.apple.Photos","photo.fill"),
            ("com.apple.systempreferences","gearshape.fill")]
        private var cache=[String:NSImage]()
        private func sampleIcon(_ tool:DockPiece)->NSImage?{
            guard case .program(let app)=tool else{return nil}
            let symbol=samples.first(where:{$0.0==app.id})?.1 ?? "app.fill"
            if let icon=cache[app.id]{return icon}
            let icon=NSWorkspace.shared.urlForApplication(withBundleIdentifier:app.id)
                .map{NSWorkspace.shared.icon(forFile:$0.path)} ?? NSImage(systemSymbolName:symbol,accessibilityDescription:nil)
            cache[app.id]=icon
            return icon
        }
        private func previewPieces()->[DockPiece]{
            let apps=samples.map{DockPiece.program(LakeApp(id:$0.0,title:$0.0,url:URL(fileURLWithPath:"/"),isRunning:true,pinned:false,active:false))}
            var target=focus.flatMap{slot in apps.first{SceneRail.layer($0)==slot}}
            if let focus,focus=="plate" || focus.hasPrefix("app."){
                let key=focus=="plate" ? "com.apple.calculator":String(focus.dropFirst(4))
                target = .program(LakeApp(id:key,title:key,url:URL(fileURLWithPath:"/"),isRunning:true,pinned:false,active:false))
            }
            var shown=target.map{[$0]} ?? []
            for app in apps where shown.count<extra && app != target{shown.append(app)}
            shown.insert(.cabinet,at:min(4,shown.count))
            return shown+[.home,.all,focus=="unfold" ? .unfold:.fold]
        }
        override func draw(_ rect:NSRect){
            // Desktop pixels end at the system menu. Preview the badge at its
            // native point size, without inventing clickable macOS menu titles.
            let inset:CGFloat=24
            let row=NSRect(x:bounds.minX,y:bounds.maxY-inset,width:bounds.width,height:inset)
            (skin.barNight ? NSColor.black:NSColor.white).withAlphaComponent(0.23).setFill()
            row.fill()
            HeaderArt.emblem(in:NSRect(x:row.maxX-32,y:row.minY+3,width:18,height:18),skin:skin)
            HeaderArt.ornament(in:bounds,menuHeight:inset,skin:skin)
            let rail=SceneRail(skin)
            let items=previewPieces(),count=CGFloat(items.count)
            let size=min(62,bounds.width/(count+1.6)),h=size*1.24
            let width=size*(count+0.52)
            let box=NSRect(x:bounds.midX-width/2,y:20,width:width,height:h)
            rail.bezel(box,cell:size)
            for (i,tool) in items.enumerated(){
                let cell=NSRect(x:bounds.midX+size*(CGFloat(i)-count/2),y:box.midY-size/2,width:size,height:size)
                let selected=tool == .home
                let phase:CGFloat=focus=="hover" && selected ? 1:0
                rail.bay(cell,phase:phase,active:selected,divider:selected)
                rail.art(tool,icon:sampleIcon(tool),in:cell.insetBy(dx:3,dy:3),phase:phase)
                if tool == .cabinet || selected || tool.running{rail.indicator(cell,active:selected)}
            }
        }
    }
}

/// The author replaces individual layers, with a real preview in the current scene.
/// Rebuilding uses the archive validator. No asset path is ever stored in the file.
struct BarEditor:View{
    @ObservedObject var m:Model
    let plan:Plan
    let file:URL
    private let original:Item?
    @Environment(\.dismiss) private var dismiss
    @ViewState private var files:[String:String]
    @ViewState private var options:SceneBars
    @ViewState private var night=false
    @ViewState private var working=false
    @ViewState private var note=""
    @ViewState private var chosen="dock"
    @ViewState private var extra=0
    @ViewState private var group=0
    private var named:[String]{
        Array(Set(files.keys.filter{$0.hasPrefix("app.")}.map{$0.hasSuffix("-dark") ? String($0.dropLast(5)):$0})).sorted()
    }
    private var groups:[[String]]{[
        ["top","mark","dock","folder","home","grid","fold","unfold"],
        ["slot","hover","selected","running","active","plate"],
        ["browser","editor","codex","terminal","mail","music","notes","photos","settings"],named]}
    private let names=["plate":"通用底座","top":"上沿淡纹","mark":"菜单徽记","dock":"Dock 底图","folder":"访达","home":"桌面","grid":"应用列表","fold":"收起","unfold":"展开",
                       "slot":"图标背景","hover":"鼠标悬停","selected":"当前窗口","running":"正在运行","active":"当前指示灯",
                       "browser":"浏览器","editor":"代码编辑器","codex":"Codex","terminal":"终端","mail":"邮件","music":"音乐","notes":"备忘录","photos":"照片","settings":"系统设置"]
    private func title(_ slot:String)->String{
        if let label=names[slot]{return label}
        return slot.split(separator:".").last.map{String($0)} ?? "单独指定"
    }
    private var key:String{chosen+(night ? "-dark":"")}
    private var wide:Bool{chosen=="top" || chosen=="dock"}
    private var blank:Bool{files.isEmpty && options==SceneBars()}
    private var source:String?{plan.rows.first{$0.key=="desktop"}?.designFile}
    private var changed:Bool{files != (original?.barImages ?? [:]) || options != (original?.bars ?? SceneBars())}
    init(m:Model,plan:Plan,file:URL){
        self.m=m;self.plan=plan;self.file=file
        let original=plan.rows.first{$0.key=="bars"}
        self.original=original
        _files=ViewState(initialValue:original?.barImages ?? [:])
        _options=ViewState(initialValue:original?.bars ?? SceneBars())
    }
    private func application(){
        let pick=NSOpenPanel()
        pick.title="给一个应用单独配图";pick.prompt="选择应用"
        pick.allowedContentTypes=[.applicationBundle]
        pick.directoryURL=URL(fileURLWithPath:"/Applications",isDirectory:true)
        pick.canChooseDirectories=false;pick.allowsMultipleSelection=false
        guard pick.runModal() == .OK,let url=pick.url else{return}
        guard let id=Bundle(url:url)?.bundleIdentifier?.lowercased(),!id.hasSuffix("-dark"),
              SceneLayerStore.slot("app."+id) else{note="这个应用没有可用的标识。原来的图标会保留。";return}
        chosen="app."+id;note=""
        choose()
    }
    private func choose(){
        let panel=NSOpenPanel()
        panel.title="选择"+(night ? "夜晚":"白天")+"的"+title(chosen)
        panel.allowedContentTypes=[.png];panel.canChooseDirectories=false
        guard panel.runModal() == .OK,let url=panel.url else{return}
        do{
            let info=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard info.isRegularFile==true,info.isSymbolicLink==false,(info.fileSize ?? 4194305)<=4194304,
                  let source=CGImageSourceCreateWithURL(url as CFURL,nil),CGImageSourceGetCount(source)==1,
                  (CGImageSourceGetType(source) as String?)==UTType.png.identifier,
                  let props=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
                  let w=props[kCGImagePropertyPixelWidth] as? Int,let h=props[kCGImagePropertyPixelHeight] as? Int else{
                throw Failure("请选择单帧 PNG，最大 4 MB。")
            }
            if wide{
                guard (128...8192).contains(w),(16...1024).contains(h),w>=2*h,w*h<=4194304 else{
                    throw Failure("横幅宽度至少是高度的两倍。建议用 1920 × 72 或 1440 × 240 的 PNG。")
                }
            }else if ["active","running"].contains(chosen){
                guard (8...1024).contains(w),(4...512).contains(h) else{throw Failure("请用小型指示灯图片，例如 192 × 48。")}
            }else if !(16...1024).contains(w) || !(16...1024).contains(h) || max(w,h)>2*min(w,h){
                throw Failure("请选择近方形的 PNG，建议 256 × 256。")
            }
            var updated=files;updated[key]=url.path
            guard SceneLayerStore.accepts(updated.keys) else{throw Failure("单独指定的应用图标最多 24 张，包含夜图。")}
            files=updated;note=""
        }catch{note=error.localizedDescription}
    }
    private func save(){
        let images=files,bars=options,remove=blank,digest=plan.digest,src=file
        working=true;note=""
        Task{
            defer{working=false}
            do{
                let output=try await Task.detached{
                    try DraftPack.create{out in
                        let tmp=out.deletingLastPathComponent()
                        var args=["share",src.path,out.path,"--mode","full","--expect",digest]
                        if remove{args.append("--no-bars")}
                        else{
                            let folder=tmp.appendingPathComponent("art")
                            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false)
                            guard SceneLayerStore.accepts(images.keys) else{throw Failure("未识别的图案。")}
                            var recipe=try JSONSerialization.jsonObject(with:JSONEncoder().encode(bars)) as? [String:Any] ?? [:]
                            if !images.isEmpty{recipe["art"]=images.keys.sorted()}
                            for (key,source) in images{
                                let url=URL(fileURLWithPath:source)
                                let info=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
                                guard info.isRegularFile==true,info.isSymbolicLink==false,(info.fileSize ?? 4194305)<=4194304 else{
                                    throw Failure("图案已变动，请重新选择。")
                                }
                                try Data(contentsOf:url).write(to:folder.appendingPathComponent("bar-"+key+".png"),options:.withoutOverwriting)
                            }
                            let config=folder.appendingPathComponent("bars.json")
                            try JSONSerialization.data(withJSONObject:recipe,options:.sortedKeys).write(to:config,options:.withoutOverwriting)
                            args+=["--bars",config.path]
                        }
                        _=try run(args)
                    }
                }.value
                m.acceptDraft(output.0,output.1,output.2,component:"bars")
                dismiss()
            }catch{note=error.localizedDescription}
        }
    }
    private func cell(_ slot:String)->some View{
        let id=slot+(night ? "-dark":"")
        let picture=files[id] ?? files[slot]
        return Button{chosen=slot;note=""}label:{
            VStack(spacing:5){
                ZStack{
                    if let picture,let image=SceneLayerStore.file(picture){
                        Image(nsImage:image).resizable().scaledToFit().opacity(files[id]==nil ? 0.54:1)
                    }else{Image(systemName:"plus").foregroundStyle(.secondary)}
                }.frame(width:75,height:34)
                Text(title(slot)).font(.system(size:11.5)).lineLimit(1)
            }.frame(width:95,height:70).background(chosen==slot ? accent.opacity(0.14):.white.opacity(0.045),in:RoundedRectangle(cornerRadius:10))
                .overlay(RoundedRectangle(cornerRadius:10).stroke(chosen==slot ? accent:.clear))
        }.buttonStyle(.plain).help("bar-"+id+".png")
    }
    private var grid:some View{
        LazyVGrid(columns:Array(repeating:.init(.fixed(95)),count:3),spacing:8){
            ForEach(groups[group],id:\.self){slot in cell(slot)}
        }
    }
    private var artworkHint:String{
        if chosen=="top"{return "淡纹只画在 Mac 菜单栏下方的桌面上。建议用透明 PNG，图案放在上半部。"}
        if chosen=="mark"{return "徽记显示在 Mac 菜单栏的景匣位置。建议用轮廓清楚的正方形透明 PNG。"}
        if night && files[key]==nil{return "没放夜图就沿用白天的图案。"}
        return group>=2 ? "图标用于背包、常用栏和景匣 Dock，应用本身保持原样。":"PNG 可带透明背景，原图会保留在包里。"
    }
    private var inspector:some View{
        VStack(alignment:.leading,spacing:13){
            Picker("图案",selection:$group){
                Text("上下栏").tag(0);Text("交互状态").tag(1);Text("常用应用").tag(2);Text("单独指定").tag(3)
            }.pickerStyle(.segmented).labelsHidden().onChange(of:group){_,g in chosen=groups[g].first ?? "";note=""}
            if group>=2 || chosen=="plate" || chosen=="folder"{
                Picker("应用图标",selection:Binding(get:{options.appIcons ?? ""},set:{options.appIcons=$0.isEmpty ? nil:$0})){
                    Text("沿用").tag("")
                    Text("Mac 原图").tag("system")
                    Text("主题图").tag("theme")
                }.pickerStyle(.segmented)
                if options.appIcons=="system"{
                    Text("已保留 Mac 应用原图标。主题图仍会随包保存。").font(.caption).foregroundStyle(.secondary)
                }
            }
            if group==3{
                Button(action:application){Label("选一个应用和图标…",systemImage:"plus.circle")}.buttonStyle(.link)
                if named.isEmpty{
                    Text("例如，给你常用的聊天软件画一个图标。主题包只会记录应用标识和图片。")
                        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
            }
            if group==3{
                ScrollView{grid}.frame(height:named.isEmpty ? 1:156)
            }else{grid}
            Divider()
            if !chosen.isEmpty{
            HStack{
                Text(title(chosen)).font(.headline).lineLimit(1).truncationMode(.middle)
                Spacer()
                if files[key] != nil{Button("移除"){files.removeValue(forKey:key);note=""}.buttonStyle(.plain).foregroundStyle(.secondary)}
                Button(files[key]==nil ? "选择 PNG…":"替换 PNG…",action:choose).buttonStyle(.bordered)
            }
            if wide{
                let cap=Binding<Double>(get:{Double((chosen=="dock" ? options.dockCap:options.topCap) ?? 95)},
                                        set:{v in if chosen=="dock"{options.dockCap=Int(v)}else{options.topCap=Int(v)}})
                let fit=Binding<String>(get:{(chosen=="dock" ? options.dockFit:options.topFit) ?? "stretch"},
                                        set:{v in if chosen=="dock"{options.dockFit=v}else{options.topFit=v}})
                HStack{Text("两端保护");Slider(value:cap,in:0...300,step:5);Text("\(Int(cap.wrappedValue))%").monospacedDigit().frame(width:45)}
                    .help("每一端保留的宽度，按横幅高度的百分比计算。")
                Picker("中间部分",selection:fit){
                    Text("拉伸").tag("stretch");Text("重复").tag("tile")
                }.pickerStyle(.segmented)
            }
            if chosen=="plate"{
                let scale=Binding<Double>(get:{Double(options.iconScale ?? (files[key]==nil && files[chosen]==nil ? 100:77))},
                    set:{options.iconScale=Int($0)})
                HStack{Text("原图大小");Slider(value:scale,in:55...100,step:1);Text("\(Int(scale.wrappedValue))%").monospacedDigit()}
                Text("没有专属图标的应用，会保留原图并加上这个底座。").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            if chosen.hasPrefix("app."){
                Text(String(chosen.dropFirst(4))).font(.system(size:11,design:.monospaced)).textSelection(.enabled).lineLimit(2)
            }
            Text(artworkHint)
                .foregroundStyle(.secondary).font(.callout).fixedSize(horizontal:false,vertical:true)
            }
        }.frame(width:301,alignment:.top)
    }
    var body:some View{
        VStack(spacing:18){
            HStack{
                Button("取消"){dismiss()}.buttonStyle(.plain).keyboardShortcut(.cancelAction)
                Spacer()
                Text("上下栏图案").font(.headline)
                Spacer()
                Button("完成",action:save).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .disabled(!changed || (blank && plan.rows.count<2))
            }
            HStack(alignment:.top,spacing:25){
                VStack(alignment:.leading,spacing:17){
                    HStack{
                        Text(plan.name).font(.title2.bold()).lineLimit(1)
                        Spacer()
                        Picker("时段",selection:$night){Text("白天").tag(false);Text("夜晚").tag(true)}
                            .labelsHidden().pickerStyle(.segmented).frame(width:138)
                    }
                    BarSample(options:options,source:source,images:files,night:night,inspecting:chosen,extraApps:extra)
                        .frame(width:479,height:282).clipShape(RoundedRectangle(cornerRadius:13))
                    HStack{
                        Text("预览 Dock")
                        Picker("预览 Dock",selection:$extra){
                            Text("精简").tag(0);Text("常用").tag(4);Text("放满").tag(9)
                        }.labelsHidden().pickerStyle(.segmented).frame(width:204)
                        Spacer()
                        Text("仅预览").font(.caption).foregroundStyle(.secondary)
                    }
                    HStack{
                        Text("共 "+String(files.count)+" 张图案").foregroundStyle(accent)
                        Spacer()
                        Button("还原本次修改"){files=original?.barImages ?? [:];options=original?.bars ?? SceneBars();note=""}
                            .buttonStyle(.link).disabled(!changed)
                    }
                    Text("在右侧选一处换图。点「完成」后先看预览，原包保留。")
                        .font(.callout).foregroundStyle(.secondary)
                }.frame(width:479)
                inspector
            }.frame(height:487,alignment:.top)
            HStack{
                if working{ProgressView().controlSize(.small);Text("正在核对图案…")}
                else if !note.isEmpty{Text(note).foregroundStyle(.orange)}
                Spacer()
            }.frame(height:24).lineLimit(2)
        }.padding(24).frame(width:860,height:633).background(ink)
         .tint(accent).environment(\.colorScheme,.dark).disabled(working).interactiveDismissDisabled(working)
    }
}
