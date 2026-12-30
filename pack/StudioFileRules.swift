import SwiftUI
import AppKit
import UniformTypeIdentifiers

// A file rule is independent of where the recipient decides to apply it.
// Keep original PNG bytes, not the rendered thumbnail or a user's source path.
struct FileDecoration:Equatable{
    var image:Data?
    var color:String?
    var tag=""
    var tagColor:String?
    var empty:Bool{image==nil && color==nil && tag.isEmpty}
    static let labels:[(String,String,Color)]=[
        ("none","不指定",.secondary),("red","红色",.red),("orange","橙色",.orange),
        ("yellow","黄色",.yellow),("green","绿色",.green),("blue","蓝色",.blue),
        ("purple","紫色",.purple),("gray","灰色",.gray)]
    var dot:Color{Self.labels.first{$0.0==tagColor}?.2 ?? .secondary}
    static func png(_ url:URL)throws->Data{
        let info=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard info.isRegularFile==true,info.isSymbolicLink==false,
              let count=info.fileSize,(1...4194304).contains(count) else{throw Failure("请选择不超过 4 MB 的本地 PNG 文件。")}
        let data=try Data(contentsOf:url)
        guard let picture=SceneLayerStore.decode(data),picture.size.width==picture.size.height,
              (128...1024).contains(Int(picture.size.width)) else{
            throw Failure("请用 128 至 1024 像素的正方形单帧 PNG。")
        }
        return data
    }
    var problem:String?{
        if image != nil && color != nil{return "请选择原图或颜色中的一种。"}
        if let color,SceneColors.parse(color)==nil{return "请检查颜色。"}
        if !tag.isEmpty && (tag.unicodeScalars.count>24 || tag.trimmingCharacters(in:.whitespacesAndNewlines) != tag ||
            tag.rangeOfCharacter(from:CharacterSet(charactersIn:":/\\").union(.controlCharacters)) != nil){
            return "标签最多 24 个字符，首尾不留空格，不含路径符号。"
        }
        return nil
    }
    var json:[String:Any]{
        var dict=[String:Any]()
        if image != nil{dict["icon"]=true}
        if let color{dict["color"]=color}
        if !tag.isEmpty{
            dict["tag"]=tag
            if let tagColor{dict["tagColor"]=tagColor}
        }
        return dict
    }
}

struct FileArtDraft:Equatable{
    static let types=[("folder","文件夹"),("pdf","PDF"),("image","图像"),("text","笔记"),
                      ("document","文档"),("spreadsheet","表格"),("presentation","演示"),("code","代码"),
                      ("audio","音频"),("video","视频"),("archive","压缩包"),("font","字体"),
                      ("design","设计稿"),("book","电子书")]
    var rules=[String:FileDecoration]()
    var style="glass"
    init(){}
    init(_ item:Item?) throws{
        guard let item else{return}
        guard let source=item.rules,let style=item.itemStyle else{throw Failure("无法完整读取图标规则。请重新打开主题包。")}
        self.style=style
        for row in source{
            var rule=FileDecoration(color:row.color,tag:row.tag ?? "",tagColor:row.tagColor)
            if row.icon==true{
                guard let path=row.original else{throw Failure("缺少"+row.name+"的原图。")}
                rule.image=try FileDecoration.png(URL(fileURLWithPath:path))
            }
            rules[row.kind]=rule
        }
    }
    subscript(_ key:String)->FileDecoration{
        get{rules[key] ?? FileDecoration()}
        set{rules[key]=newValue.empty ? nil:newValue}
    }
    var problem:String?{
        for (key,name) in Self.types{
            if let problem=rules[key]?.problem{return name+"的"+problem}
        }
        return nil
    }
    func write(_ folder:URL)throws->URL{
        guard problem==nil,!rules.isEmpty,Set(rules.keys).isSubset(of:FileMark.symbols.keys) else{
            throw Failure(problem ?? "请至少设置一类文件。")
        }
        let spec:[String:Any]=["format":"scene.items/1","style":style,"rules":rules.mapValues{$0.json}]
        let dest=folder.appendingPathComponent("items.json")
        for (kind,rule) in rules{
            if let bytes=rule.image{
                try bytes.write(to:folder.appendingPathComponent("icon-"+kind+".png"),options:.withoutOverwriting)
            }
        }
        try JSONSerialization.data(withJSONObject:spec,options:[.sortedKeys,.withoutEscapingSlashes]).write(to:dest,options:.withoutOverwriting)
        return dest
    }
    func makePreview(_ src:URL,_ digest:String)throws->(URL,Plan,URL){
        try DraftPack.create{out in
            let flags=try rules.isEmpty ? ["--no-items"]:["--items",write(out.deletingLastPathComponent()).path]
            _=try run(["share",src.path,out.path,"--mode","full","--expect",digest]+flags)
        }
    }
}

private struct RuleGraphic:View{
    let kind,style:String
    let rule:FileDecoration
    @ViewState private var icon:NSImage?
    private struct Key:Equatable{let kind,style:String;let data:Data?;let color:String?}
    var body:some View{
        Group{
            if let icon{Image(nsImage:icon).resizable().scaledToFit()}
            else{
                Image(systemName:FileMark.symbols[kind] ?? "doc").resizable().scaledToFit().padding(12)
                    .foregroundStyle(.secondary.opacity(0.5))
            }
        }.task(id:Key(kind:kind,style:style,data:rule.image,color:rule.color)){
            if let bytes=rule.image{icon=SceneLayerStore.decode(bytes)}
            else if let code=rule.color,let rgb=SceneColors.parse(code){
                icon=try? FileMark.draw(kind,lakeColor(rgb),style)
            }else{icon=nil}
        }
    }
}

struct FileArtEditor:View{
    @ObservedObject var m:Model
    let plan:Plan
    let file:URL
    private let initial:FileArtDraft
    private let failed:String?
    @ViewState private var draft:FileArtDraft
    @ViewState private var kind:String
    @ViewState private var busy=false
    @ViewState private var message=""
    @Environment(\.dismiss) private var dismiss
    init(m:Model,plan:Plan,file:URL,select:String?=nil){
        self.m=m;self.plan=plan;self.file=file
        var current=FileArtDraft(),problem:String?
        do{current=try FileArtDraft(plan.rows.first{$0.key=="items"})}
        catch{problem=error.localizedDescription}
        initial=current;failed=problem
        _draft=ViewState(initialValue:current)
        _kind=ViewState(initialValue:select ?? FileArtDraft.types.first{current.rules[$0.0] != nil}?.0 ?? "folder")
    }
    private var rule:FileDecoration{draft[kind]}
    private var title:String{FileArtDraft.types.first{$0.0==kind}?.1 ?? ""}
    private var empty:Bool{draft.rules.isEmpty}
    private var changes:Bool{draft != initial && (!empty || !initial.rules.isEmpty)}
    private var colors:[String]{
        guard let pair=plan.style?.colors else{return []}
        return [pair.light,pair.dark].flatMap{look in ["accent","signal","surface","ink"].compactMap{look[$0]}}
    }
    private func change(_ action:(inout FileDecoration)->Void){
        var next=rule;action(&next);draft[kind]=next;message=""
    }
    private func image(){
        let panel=NSOpenPanel()
        panel.title="选择"+title+"的图标";panel.prompt="使用原图";panel.allowedContentTypes=[.png]
        panel.allowsMultipleSelection=false;panel.canChooseDirectories=false
        guard panel.runModal() == .OK,let url=panel.url else{return}
        do{
            let bytes=try FileDecoration.png(url)
            change{$0.color=nil;$0.image=bytes}
        }catch{message=error.localizedDescription}
    }
    private func applyColor(_ hex:String){change{$0.image=nil;$0.color=hex}}
    private var tint:Binding<Color>{
        Binding(get:{paletteTint(rule.color ?? colors.first ?? "#438BB8")},set:{value in
            guard let c=NSColor(value).usingColorSpace(.sRGB) else{return}
            func byte(_ d:CGFloat)->Int{Int((min(1,max(0,d))*255).rounded())}
            applyColor(String(format:"#%02X%02X%02X",byte(c.redComponent),byte(c.greenComponent),byte(c.blueComponent)))
        })
    }
    private func finish(){
        let recipe=draft,src=file,sha=plan.digest
        message="";busy=true
        Task{
            defer{busy=false}
            do{
                let copy=try await Task.detached{try recipe.makePreview(src,sha)}.value
                m.acceptDraft(copy.0,copy.1,copy.2,component:"items")
                dismiss()
            }catch{message=error.localizedDescription}
        }
    }
    private func tile(_ key:String,_ name:String)->some View{
        let item=draft[key]
        return Button{kind=key;message=""}label:{
            VStack(spacing:4){
                RuleGraphic(kind:key,style:draft.style,rule:item).frame(width:59,height:59)
                HStack(spacing:4){
                    if !item.tag.isEmpty{Circle().fill(item.dot).frame(width:6,height:6)}
                    Text(name).foregroundStyle(item.empty ? Color.secondary:.white).font(.system(size:12,weight:.medium)).lineLimit(1)
                }
            }.frame(maxWidth:.infinity).frame(height:88)
                .background(kind==key ? accent.opacity(0.11):Color.white.opacity(item.empty ? 0.02:0.05),in:RoundedRectangle(cornerRadius:10))
                .overlay(RoundedRectangle(cornerRadius:10).stroke(kind==key ? accent:.clear))
        }.buttonStyle(.plain).help(item.empty ? name+"保持原样":([name,item.tag].filter{!$0.isEmpty}).joined(separator:" · "))
    }
    private var grid:some View{
        VStack(alignment:.leading,spacing:12){
            HStack{
                Text(plan.name).font(.title2.bold()).lineLimit(1)
                Spacer()
                Text("已设置 "+String(draft.rules.count)+" 类").foregroundStyle(accent)
            }
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:8),count:4),spacing:8){
                ForEach(FileArtDraft.types.indices,id:\.self){i in
                    let pair=FileArtDraft.types[i]
                    tile(pair.0,pair.1)
                }
            }
            Text("灰色图标表示保持原样。小圆点表示这类文件会加上标签。")
                .font(.callout).foregroundStyle(.secondary)
        }.frame(width:405)
    }
    private var inspector:some View{
        VStack(alignment:.leading,spacing:14){
            HStack(spacing:14){
                RuleGraphic(kind:kind,style:draft.style,rule:rule).frame(width:70,height:70)
                VStack(alignment:.leading,spacing:5){
                    Text(title).font(.title3.bold())
                    Text(rule.image != nil ? "自定义 PNG":rule.color.map{"主题色  "+$0} ?? "保留原图标").foregroundStyle(.secondary)
                }
            }
            HStack{
                Button(action:image){Label(rule.image==nil ? "用自己的图…":"替换图片…",systemImage:"photo")}
                    .controlSize(.large)
                Spacer()
                Button("保留原图标"){change{$0.image=nil;$0.color=nil}}.buttonStyle(.link)
                    .disabled(rule.image==nil && rule.color==nil)
            }
            Text("正方形 PNG，边长 128 至 1024 像素。").font(.caption).foregroundStyle(.secondary)
            Divider()
            HStack{
                Text("也可以用主题色生成").font(.headline)
                Spacer()
                ColorPicker("选颜色",selection:tint,supportsOpacity:false).labelsHidden()
            }
            if !colors.isEmpty{
                HStack(spacing:9){
                    ForEach(colors.indices,id:\.self){index in
                        let hex=colors[index]
                        Button{applyColor(hex)}label:{
                            Circle().fill(paletteTint(hex)).frame(width:22,height:22)
                                .overlay(Circle().stroke(.white.opacity(0.25)))
                                .overlay(Circle().stroke(rule.color==hex ? Color.white:.clear,lineWidth:2).padding(-3))
                        }.buttonStyle(.plain).help(hex).accessibilityLabel("使用"+hex)
                    }
                }.padding(.horizontal,3)
            }
            if draft.rules.values.contains(where:{$0.color != nil}){
                Picker("配色图标",selection:$draft.style){
                    Text("浅底").tag("paper");Text("深底").tag("glass")
                }.pickerStyle(.segmented).help("对用颜色生成的图标生效，不改变你提供的 PNG。")
            }
            Divider()
            HStack{
                Text("访达标签").font(.headline)
                Spacer()
                if !rule.tag.isEmpty{Button("移除标签"){change{$0.tag="";$0.tagColor=nil}}.buttonStyle(.link)}
            }
            TextField("不填就不加标签",text:Binding(get:{rule.tag},set:{value in
                change{$0.tag=value;if value.isEmpty{$0.tagColor=nil}}
            })).textFieldStyle(.roundedBorder).controlSize(.large)
            if !rule.tag.isEmpty{
                HStack(spacing:12){
                    ForEach(FileDecoration.labels.indices,id:\.self){index in
                        let (key,name,color)=FileDecoration.labels[index]
                        Button{change{$0.tagColor=key=="none" ? nil:key}}label:{
                            ZStack{
                                Circle().fill(color).frame(width:19,height:19)
                                if index==0{Image(systemName:"minus").font(.caption2.bold())}
                            }.overlay(Circle().stroke((rule.tagColor ?? "none")==key ? Color.white:.clear,lineWidth:2).padding(-3))
                        }.buttonStyle(.plain).help(name).accessibilityLabel(name)
                    }
                }.padding(.horizontal,3)
            }
            Spacer(minLength:1)
            Button("清除这类文件的设置"){draft[kind]=FileDecoration();message=""}.buttonStyle(.link).disabled(rule.empty)
        }.frame(width:272,height:458,alignment:.top)
    }
    var body:some View{
        VStack(spacing:17){
            HStack{
                Button("取消"){dismiss()}.buttonStyle(.plain).keyboardShortcut(.cancelAction)
                Spacer()
                Text("文件图标与标签").font(.headline)
                Spacer()
                Button("完成",action:finish).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .disabled(!changes || failed != nil || draft.problem != nil || (empty && plan.rows.count<2))
            }
            HStack(alignment:.top,spacing:24){grid;Divider().frame(height:458);inspector}
            Divider()
            HStack{
                if busy{ProgressView().controlSize(.small);Text("正在生成预览…")}
                else if let issue=failed ?? draft.problem ?? (message.isEmpty ? nil:message){
                    Text(issue).foregroundStyle(.orange).lineLimit(2).help(issue)
                }else if empty && plan.rows.count<2 && !initial.rules.isEmpty{
                    Text("这是包里唯一的组件，至少保留一类文件。").foregroundStyle(.orange)
                }else{
                    Text("现在只编辑主题。应用时另选文件夹，核对要改的文件。").foregroundStyle(.secondary)
                }
                Spacer()
                Button("还原本次修改"){draft=initial;message=""}.buttonStyle(.link).disabled(!changes)
            }.font(.callout).frame(height:32)
        }.padding(24).frame(width:790,height:623).preferredColorScheme(.dark)
            .background(ink).tint(accent).disabled(busy).interactiveDismissDisabled(busy || changes)
    }
}
