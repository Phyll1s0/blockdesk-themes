import SwiftUI
import AppKit

struct FileRule:Decodable,Identifiable{
    let kind,name:String
    let color,tag,tagColor,image,original:String?
    let icon:Bool?
    var id:String{kind}
    var marker:Color{
        ["blue":Color.blue,"green":.green,"gray":.gray,"purple":.purple,"yellow":.yellow,"red":.red,"orange":.orange][tagColor ?? ""] ?? .secondary
    }
}
struct FileChange:Decodable,Identifiable{
    let name,kind,tag,replaces:String
    let icon:Bool
    var id:String{name}
}
struct FileReview:Decodable{
    let review,folder,mode:String
    let count,skipped,icons,tags:Int
    let rows:[FileChange]
    var flags:[String]{["--item-folder",folder,"--item-mode",mode,"--item-review",review]}
    var name:String{URL(fileURLWithPath:folder).lastPathComponent}
    var summary:String{
        ([icons>0 ? String(icons)+" 个图标":nil,tags>0 ? String(tags)+" 个标签":nil] as [String?]).compactMap{$0}.joined(separator:"、")
    }
}

struct FileSamples:View{
    let rules:[FileRule]
    var body:some View{
        ZStack{
            LinearGradient(colors:[Color(red:0.135,green:0.184,blue:0.243),ink],startPoint:.topLeading,endPoint:.bottomTrailing)
            VStack(spacing:6){
                HStack(spacing:6){
                    ForEach([Color.red,Color.yellow,Color.green],id:\.self){c in Circle().fill(c.opacity(0.8)).frame(width:9,height:9)}
                    Spacer();Text("图标与标签预览").font(.caption.bold()).foregroundStyle(.secondary);Spacer()
                    Image(systemName:"square.grid.2x2").foregroundStyle(.secondary)
                }.padding(.horizontal,16).frame(height:27)
                Divider()
                ScrollView{
                    LazyVGrid(columns:Array(repeating:.init(.flexible()),count:4),spacing:14){
                        ForEach(rules){rule in
                            VStack(spacing:2){
                                Group{
                                    if let path=rule.image,let image=NSImage(contentsOfFile:path){
                                        Image(nsImage:image).resizable().scaledToFit()
                                    }else{Image(systemName:rule.kind=="folder" ? "folder.fill":"doc.fill").resizable().scaledToFit().foregroundStyle(.secondary).padding(12)}
                                }.frame(width:58,height:58)
                                Text(rule.name).font(.system(size:12,weight:.medium))
                                if let tag=rule.tag{
                                    HStack(spacing:4){Circle().fill(rule.marker).frame(width:6,height:6);Text(tag).lineLimit(1)}
                                        .font(.caption).foregroundStyle(.secondary).frame(maxWidth:85)
                                }
                            }.frame(height:93)
                        }
                    }.padding(.horizontal,12)
                }
            }.padding(.vertical,9)
        }
    }
}

struct FileScopeEditor:View{
    @ObservedObject var m:Model
    let file:URL
    let digest:String
    let rules:[FileRule]
    @Environment(\.dismiss) private var dismiss
    @ViewState private var work=false
    @ViewState private var scope:FileReview?
    @ViewState private var folder:URL?
    @ViewState private var mode:String
    @ViewState private var note=""
    private var icons:Bool{rules.contains{$0.image != nil}}
    private var tags:Bool{rules.contains{$0.tag != nil}}
    init(m:Model,file:URL,digest:String,rules:[FileRule]){
        self.m=m;self.file=file;self.digest=digest;self.rules=rules
        _mode=ViewState(initialValue:m.fileScope?.mode ?? (rules.contains{$0.image != nil} ? "icons":"tags"))
        _scope=ViewState(initialValue:m.fileScope)
        _folder=ViewState(initialValue:m.fileScope.map{URL(fileURLWithPath:$0.folder)})
    }
    private func choose(){
        let panel=NSOpenPanel()
        panel.title="仅预览此文件夹内的第一层";panel.prompt="核对改动"
        panel.allowsMultipleSelection=false;panel.canChooseFiles=false;panel.canChooseDirectories=true
        guard panel.runModal() == .OK,let target=panel.url else{return}
        folder=target;scan()
    }
    private func scan(){
        guard let folder else{return}
        scope=nil;note="";work=true
        let args=["review-items",file.path,folder.path,"--expect",digest,"--mode",mode]
        Task{
            defer{work=false}
            do{
                let report=try await Task.detached{try JSONDecoder().decode(FileReview.self,from:run(args))}.value
                scope=report
            }catch{note=error.localizedDescription}
        }
    }
    private func changeRow(_ item:FileChange)->some View{
        let rule=rules.first{$0.kind==item.kind}
        return HStack(spacing:10){
            if item.icon,let path=rule?.image,let image=NSImage(contentsOfFile:path){
                Image(nsImage:image).resizable().scaledToFit().frame(width:34,height:34)
            }else{Image(systemName:"tag").foregroundStyle(.secondary).frame(width:34)}
            Text(item.name).lineLimit(1).truncationMode(.middle).help(item.name)
            Spacer()
            if item.icon{Text("换图标").foregroundStyle(.secondary)}
            if !item.tag.isEmpty{
                Circle().fill(rule?.marker ?? .secondary).frame(width:8,height:8)
                Text(item.replaces.isEmpty ? "添加「"+item.tag+"」":item.replaces+" → "+item.tag).lineLimit(1).help(item.tag)
            }
        }.frame(minHeight:38)
    }
    var body:some View{
        VStack(alignment:.leading,spacing:17){
            HStack{
                Text("核对访达改动").font(.title2.bold());Spacer()
                Button("取消"){dismiss()}.buttonStyle(.plain).keyboardShortcut(.cancelAction)
            }
            HStack{
                Button(action:choose){Label(folder?.lastPathComponent ?? "选一个文件夹…",systemImage:"folder").lineLimit(1)}
                    .help(folder?.path ?? "只检查所选文件夹的第一层")
                Spacer()
                if tags && icons{
                    Picker("要更改的内容",selection:$mode){
                        Text("只改图标").tag("icons");Text("只改标签").tag("tags");Text("同时修改").tag("both")
                    }.frame(width:256).labelsHidden().pickerStyle(.segmented).onChange(of:mode){_,_ in scan()}
                }else{Text(icons ? "只改图标":"只改标签").foregroundStyle(accent)}
            }
            if let folder{Text(folder.path).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)}
            ZStack{
                RoundedRectangle(cornerRadius:14).fill(.white.opacity(0.04))
                if work{ProgressView("正在核对…")}
                else if let scope,scope.count>0{
                    ScrollView{
                        LazyVStack(alignment:.leading,spacing:5){
                            ForEach(scope.rows){item in changeRow(item);Divider()}
                        }.padding(14)
                    }
                }else{
                    VStack(spacing:11){
                        Image(systemName:"folder.badge.gearshape").font(.system(size:34)).foregroundStyle(accent)
                        Text(note.isEmpty ? (folder==nil ? "选一个文件夹，先看哪些文件会变。":"这一层没有需要更改的文件。"):note)
                            .multilineTextAlignment(.center).foregroundStyle(note.isEmpty ? Color.secondary:Color.orange)
                    }.padding()
                }
            }
            Text("只处理上面列出的项目。只替换景匣上次加的图标和标签。手动设置的内容、链接、应用包和下层文件都会保留。文件夹位置只存在本机。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack{
                if let scope{
                    Text("\(scope.count) 项"+(scope.summary.isEmpty ? "":" · "+scope.summary)+" · 跳过 \(scope.skipped) 项").foregroundStyle(accent)
                    Button(action:scan){Image(systemName:"arrow.clockwise")}.buttonStyle(.plain).help("重新核对")
                }
                Spacer()
                Button("加入本次选择"){
                    if let scope,scope.count>0{m.fileScope=scope;m.selected.insert("items");m.active="items";dismiss()}
                }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(scope?.count ?? 0<1)
            }
        }.padding(26).frame(width:600,height:530).background(ink)
            .environment(\.colorScheme,.dark).tint(accent).disabled(work).interactiveDismissDisabled(work)
    }
}
