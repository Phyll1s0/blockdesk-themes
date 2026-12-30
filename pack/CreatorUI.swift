import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// This list documents the friendly input names. Only creator.make constructs a manifest.
struct CreatorPanel:View{
    @Environment(\.dismiss) private var dismiss
    @ViewState private var folder:URL?
    @ViewState private var names=Set<String>()
    @ViewState private var title=""
    @ViewState private var note=""
    @ViewState private var working=false
    @ViewState private var login=false
    let onCreated:(URL)->Void
    private var layerNames:[String]{
        names.filter{$0.hasPrefix("bar-") && $0.hasSuffix(".png") && $0.count>8 &&
            SceneLayerStore.slot(String($0.dropFirst(4).dropLast(4)))}
    }
    private var examples:[(String,String,String,[String])]{[
        ("macwindow","桌面","day.png  ·  night.png",["day.png","night.png"]),
        ("rectangle.topthird.inset.filled","主题上下栏","bar-top.png  ·  bar-dock.png  ·  …",["bars.json"]+layerNames),
        ("doc.on.doc","图标与标签","icon-folder.png  ·  icon-pdf.png  ·  …",["items.json"]+FileArtDraft.types.map{"icon-"+$0.0+".png"}),
        ("folder","访达背景","finder.png  ·  finder-dark.png",["finder.png","finder-dark.png"]),
        ("terminal","终端","terminal.png",["terminal.png"]),
        ("globe","Chrome","chrome.png  ·  可再加两张",["chrome.png","chrome-2.png","chrome-3.png"]),
        ("paintpalette","应用配色","palette.json  ·  不放就不改",["palette.json"]),
        ("lock.display","锁屏时循环","lock.mov  或  lock.mp4",["lock.mov","lock.mp4"]),
        ("door.left.hand.open","解锁后播放","entry.mov  或  entry.mp4",["entry.mov","entry.mp4"]),
        ("cursorarrow.click","交互与动效","zones.json  ·  appearance.json",["zones.json","appearance.json"])
    ]}
    private var included:Set<String>{names.intersection(Set(examples.flatMap{$0.3}))}
    private var hasEntry:Bool{!names.isDisjoint(with:["entry.mp4","entry.mov"])}
    private var ready:Bool{folder != nil && !included.isEmpty && !title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}
    private func read(_ url:URL){
        do{
            names=Set(try FileManager.default.contentsOfDirectory(atPath:url.path))
            title=url.lastPathComponent
            folder=url;login=false
            if included.isEmpty{note="没找到素材。请按右侧的文件名准备。"}
            else if names.contains("day.png") && !names.contains("zones.json"){
                note="未提供 zones.json。桌面右上角会有一个灯光热点，可在编辑器里移动。"
            }else{note=""}
        }catch{note=error.localizedDescription}
    }
    private func choose(){
        let panel=NSOpenPanel()
        panel.title="选择素材文件夹";panel.prompt="查看素材"
        panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.allowsMultipleSelection=false
        if panel.runModal() == .OK,let picked=panel.url{read(picked)}
    }
    private func starter(){
        let panel=NSSavePanel()
        panel.title="创建一个带日夜色板的文件夹";panel.nameFieldStringValue="海岸来信";panel.prompt="创建文件夹"
        guard panel.runModal() == .OK,let url=panel.url else{return}
        guard !FileManager.default.fileExists(atPath:url.path) else{note="请给新文件夹换一个名字。";return}
        working=true
        Task{
            defer{working=false}
            do{
                _=try await Task.detached{try run(["init",url.path])}.value
                read(url)
                NSWorkspace.shared.open(url)
            }catch{note=error.localizedDescription}
        }
    }
    private func build(){
        guard let folder else{return}
        let save=NSSavePanel()
        save.title="另存并预览";save.prompt="制作主题"
        save.nameFieldStringValue=title.replacingOccurrences(of:"/",with:"-")+".scenepack"
        save.allowedContentTypes=[UTType(filenameExtension:"scenepack") ?? .data]
        guard save.runModal() == .OK,let file=save.url else{return}
        guard !FileManager.default.fileExists(atPath:file.path) else{note="请用新文件名，已有的主题会保留。";return}
        let args=["make",folder.path,file.path,"--name",title]+(login && hasEntry ? ["--on-login"]:[])
        working=true
        Task{
            defer{working=false}
            do{
                _=try await Task.detached{try run(args)}.value
                onCreated(file);dismiss()
            }catch{note=error.localizedDescription}
        }
    }
    private var setup:some View{
        VStack(alignment:.leading,spacing:15){
            Image(systemName:"folder.badge.plus").symbolRenderingMode(.hierarchical)
                .font(.system(size:35,weight:.medium)).foregroundStyle(accent)
            Text("从一个文件夹开始").font(.system(size:23,weight:.semibold))
            Text("把一张横图命名为 day.png 就能开始。\n想换哪些地方，就放对应的素材。")
                .font(.system(size:13)).foregroundStyle(.secondary).lineSpacing(4).fixedSize(horizontal:false,vertical:true)
            Button(action:choose){
                HStack{
                    Image(systemName:"folder")
                    Text(folder?.lastPathComponent ?? "选择素材文件夹…").lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Image(systemName:"chevron.right").font(.caption)
                }.foregroundStyle(accent).padding(13).background(accent.opacity(0.10),in:RoundedRectangle(cornerRadius:11))
            }.buttonStyle(.plain)
            if let folder {
                HStack {
                    Text("识别到 "+String(included.count)+" 个文件").foregroundStyle(.secondary)
                    Spacer()
                    Button("重新检查"){let name=title,flag=login;read(folder);title=name;login=hasEntry && flag}.buttonStyle(.link)
                }.font(.callout)
                TextField("主题名称",text:$title).textFieldStyle(.roundedBorder)
                if hasEntry{Toggle("登录后也播放解锁片段",isOn:$login).help("复用同一段视频，登录项由使用者决定。")}
            }else{
                Button("还没有素材？生成示例文件夹",action:starter).buttonStyle(.link)
            }
            Spacer()
            Text("锁屏和解锁各放一段无声横屏视频。\n解锁片段 0.5–6 秒，验证后只播一次。")
                .lineSpacing(4).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }.padding(23).frame(width:300).background(.white.opacity(0.035),in:RoundedRectangle(cornerRadius:18))
    }
    var body:some View{
        VStack(alignment:.leading,spacing:18){
            HStack{
                Button("取消"){dismiss()}.keyboardShortcut(.cancelAction)
                Spacer()
                Text("做主题").font(.system(size:16,weight:.semibold))
                Spacer()
                Button("完整指南"){
                    if let doc=Bundle.main.resourceURL?.appendingPathComponent("Engine/guide.md"){
                        NSWorkspace.shared.open(doc)
                    }
                }.foregroundStyle(accent)
            }.buttonStyle(.plain)
            HStack(alignment:.top,spacing:22){
                setup
                VStack(alignment:.leading,spacing:0){
                    ForEach(examples.indices,id:\.self){i in
                        let item=examples[i]
                        let found=names.intersection(item.3).sorted()
                        HStack(spacing:12){
                            Image(systemName:item.0).font(.system(size:16)).frame(width:21).foregroundStyle(accent)
                            VStack(alignment:.leading,spacing:3){
                                Text(item.1).font(.system(size:13,weight:.medium))
                                Text(found.isEmpty ? item.2:found.joined(separator:"  ·  ")).font(.system(size:11.5,design:.monospaced))
                                    .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                            }
                            Spacer()
                            if !found.isEmpty{Image(systemName:"checkmark.circle.fill").foregroundStyle(accent)}
                        }.frame(maxHeight:.infinity)
                        if i<examples.count-1{Divider()}
                    }
                }.padding(.horizontal,4)
            }
            HStack(spacing:12){
                if working{ProgressView().controlSize(.small)}
                Text(working ? "正在检查素材和主题…":note.isEmpty ? "制作完成会先预览。原文件保留，不改动这台 Mac。":note)
                    .foregroundStyle(note.isEmpty ? Color.secondary:Color.orange).font(.callout).lineLimit(2).help(note)
                Spacer()
                Button(action:build){
                    Text("另存并预览…").fontWeight(.semibold).frame(width:130,height:35)
                        .foregroundStyle(ink).background(accent,in:RoundedRectangle(cornerRadius:10))
                }.buttonStyle(.plain).disabled(!ready)
            }.frame(height:37)
        }.padding(24).frame(width:738,height:558).background(ink)
            .tint(accent).environment(\.colorScheme,.dark)
            .disabled(working).interactiveDismissDisabled(working)
    }
}
