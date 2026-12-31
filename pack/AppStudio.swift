import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum StylePage:String,Identifiable {case apps,share
    var id:String{rawValue}
}
struct AppTarget:Decodable,Identifiable {
    let key,name,role,mode,hint:String
    let installed:Bool
    let paths:[String]
    var id:String{key}
    var icon:NSImage?{
        if key=="codex"{
            guard installed,let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.openai.codex") else{return nil}
            return NSWorkspace.shared.icon(forFile:url.path)
        }
        let apps=["vscode":"Visual Studio Code","iterm":"iTerm","google":"Google Chrome"]
        let path="/Applications/"+(apps[key] ?? name)+".app"
        return installed && FileManager.default.fileExists(atPath:path) ? NSWorkspace.shared.icon(forFile:path):nil
    }
}
struct AppStyles:Decodable {
    let colors:AppPalette
    let targets:[AppTarget]
    let bytes,videoBytes:Int
    let videos:[String:VideoInfo]?
}
typealias StyleValues=[String:String]
struct AppPalette:Codable,Equatable {
    let format:String
    var light,dark:StyleValues
    var overrides:[String:[String:StyleValues]]?
    func values(_ look:String,_ role:String="general")->StyleValues{
        (look=="light" ? light:dark).merging(overrides?[role]?[look] ?? [:]){_,new in new}
    }
    mutating func set(_ key:String,_ hex:String,_ look:String,_ role:String){
        if role=="general"{
            if look=="light"{light[key]=hex}else{dark[key]=hex}
        }else{
            var changed=overrides ?? [:]
            changed[role,default:[:]][look,default:[:]][key]=hex
            overrides=changed
        }
    }
    func ratio(_ look:String,_ role:String)->Double{
        let c=values(look,role)
        func luma(_ k:String)->Double{
            let v=SceneColors.parse(c[k] ?? "") ?? 0
            func f(_ shift:Int)->Double{
                let n=Double((v>>shift)&255)/255
                return n<=0.04045 ? n/12.92:pow((n+0.055)/1.055,2.4)
            }
            return 0.2126*f(16)+0.7152*f(8)+0.0722*f(0)
        }
        let i=luma("ink")
        guard (luma("base")>i)==(look=="light") else{return 0}
        return ["base","surface"].map{let v=luma($0);return (max(i,v)+0.05)/(min(i,v)+0.05)}.min() ?? 0
    }
    var problem:String?{
        for (key,label) in [("general","通用"),("editor","编辑器"),("terminal","终端"),("reading","阅读")]{
            for phase in ["light","dark"] where ratio(phase,key)<4.5{
                return label+" · "+(phase=="light" ? "浅色":"深色")+"文字对比不足，请调整底色或文字。"
            }
        }
        return nil
    }
}
func paletteTint(_ hex:String?)->Color{
    let n=SceneColors.parse(hex ?? "") ?? 0
    return Color(.sRGB,red:Double(n>>16)/255,green:Double((n>>8)&255)/255,blue:Double(n&255)/255)
}

struct PaletteCanvas:View {
    let colors:AppPalette
    let look,role,name:String
    var border=true
    var picture:NSImage?=nil
    private var values:StyleValues{colors.values(look,role)}
    private var fg:Color{paletteTint(values["ink"])}
    private var bg:Color{paletteTint(values["base"])}
    private var surface:Color{paletteTint(values["surface"])}
    private var glow:Color{paletteTint(values["accent"])}
    private var mark:Color{paletteTint(values["signal"])}
    private var coding:Bool{role=="editor" || role=="terminal"}
    private var title:String{["editor":"Theme.swift","terminal":"终端","reading":"旅行手记"][role] ?? name}
    private var sidebar:some View{
        VStack(alignment:.leading,spacing:12){
            HStack(spacing:5){
                ForEach([Color.red,.orange,.green],id:\.self){Circle().fill($0).frame(width:7,height:7)}
            }.padding(.bottom,7)
            ForEach(Array((coding ? ["项目","代码","变更"]:["会话","收藏","归档"]).enumerated()),id:\.offset){i,name in
                HStack(spacing:6){
                    Image(systemName:(coding ? ["folder","chevron.left.forwardslash.chevron.right","clock"]:["bubble.left","star","tray"])[i])
                        .frame(width:12)
                    Text(name);Spacer(minLength:0)
                }.padding(.horizontal,7).frame(height:24).background(i==0 ? glow.opacity(0.18):.clear,in:RoundedRectangle(cornerRadius:6))
            }
            Spacer()
        }.font(.system(size:10,weight:.medium)).frame(width:74).padding(10).background(surface)
    }
    private var conversation:some View{
        VStack(alignment:.leading,spacing:8){
            HStack{
                Image(systemName:"waveform").foregroundStyle(glow)
                Text("刚才那张照片可以发我吗？").fontWeight(.medium)
                Spacer()
            }
            Text("发过去了。还有一张是\n傍晚拍的，你看看。")
                .lineSpacing(3).padding(9).background(surface,in:RoundedRectangle(cornerRadius:9))
            Spacer(minLength:0)
            HStack{Text("写下回复…").opacity(0.67);Spacer();Image(systemName:"arrow.up.circle.fill").font(.system(size:15)).foregroundStyle(glow)}
                .padding(7).overlay(RoundedRectangle(cornerRadius:8).stroke(fg.opacity(0.18)))
        }.font(.system(size:11))
    }
    private var code:some View{
        VStack(alignment:.leading,spacing:8){
            if role=="editor"{
                Text("// 主题强调色").foregroundStyle(fg.opacity(0.65))
                Text("let ").foregroundColor(mark)+Text("tint = ")+Text("\"\(values["accent"] ?? "")\"").foregroundColor(glow)
                Text("preview(tint)").padding(.vertical,4).frame(maxWidth:.infinity,alignment:.leading).background(surface)
                Spacer()
                Text("✓  已保存").foregroundStyle(glow)
            }else{
                Text("~  %  ").foregroundColor(mark)+Text("scenepack status")
                Text(name).foregroundStyle(glow).lineLimit(1)
                Text(look=="light" ? "浅色预览":"深色预览")
                HStack(spacing:5){Text("~  %").foregroundStyle(mark);Rectangle().fill(glow).frame(width:6,height:13)}
                Spacer()
            }
        }.font(.system(size:11,design:.monospaced))
    }
    private var article:some View{
        VStack(alignment:.leading,spacing:9){
            Text(name).lineLimit(1).font(.system(size:15,weight:.semibold,design:.serif))
            Rectangle().fill(mark).frame(width:26,height:2)
            Text("黄昏时，影子被拉得很长。\n街角那家小店亮起了灯。").lineSpacing(5)
            Spacer()
            Text("继续阅读  →").foregroundStyle(glow)
        }.font(.system(size:11))
    }
    var body:some View{
        ZStack{
            LinearGradient(colors:[glow.opacity(0.7),surface,mark.opacity(0.52)],startPoint:.topLeading,endPoint:.bottomTrailing)
            if let picture{
                GeometryReader{g in
                    Image(nsImage:picture).resizable().scaledToFill().frame(width:g.size.width,height:g.size.height).clipped()
                }
            }
            HStack(spacing:0){
                sidebar
                VStack(alignment:.leading,spacing:10){
                    HStack{Text(title).fontWeight(.semibold).lineLimit(1);Spacer();Image(systemName:"ellipsis")}
                    Rectangle().fill(fg.opacity(0.12)).frame(height:1)
                    if coding{code}else if role=="reading"{article}else{conversation}
                }.font(.system(size:11)).padding(13).frame(maxWidth:.infinity,alignment:.leading)
            }.foregroundStyle(fg).background(bg).clipShape(RoundedRectangle(cornerRadius:12))
                .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(LinearGradient(colors:[glow,mark],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:border ? 1.7:0))
                .shadow(color:Color.black.opacity(0.34),radius:12,y:6).padding(.horizontal,29).padding(.vertical,19)
        }.clipShape(RoundedRectangle(cornerRadius:15))
    }
}

struct AppStudio:View {
    @ObservedObject var m:Model
    let style:AppStyles
    let plan:Plan
    let file:URL
    @Environment(\.dismiss) private var dismiss
    @ViewState private var page:StylePage
    @ViewState private var draft:AppPalette
    @ViewState private var look:String
    @ViewState private var role="general"
    @ViewState private var choices:Set<String>
    @ViewState private var working=""
    @ViewState private var message=""
    @ViewState private var packMode="clip"
    @ViewState private var seconds=15
    @ViewState private var replacements=[String:URL]()
    @ViewState private var removed=Set<String>()
    @ViewState private var movie:PreviewMovie?
    @ViewState private var login:Bool
    @ViewState private var rememberApps:Bool
    @ViewState private var output:URL?
    @ViewState private var history=[AppPalette]()
    @ViewState private var copied=""
    @ViewState private var allApps=false
    @ViewState private var locations=false
    @ViewState private var withEdits=false
    @ViewState private var unify=false
    private var designFile:String?{plan.rows.first(where:{$0.key=="desktop"})?.designFile}
    private let roles=["general","editor","terminal","reading"]
    private let names=["通用","代码","终端","阅读"]
    private let fields=["base","surface","accent","signal","ink"]
    private let labels=["底色","面板","强调","灯光","文字"]
    init(m:Model,style:AppStyles,plan:Plan,file:URL,page:StylePage){
        self.m=m;self.style=style;self.plan=plan;self.file=file
        _page=ViewState(initialValue:page);_look=ViewState(initialValue:m.appLook)
        _draft=ViewState(initialValue:style.colors);_choices=ViewState(initialValue:m.appChoices)
        _packMode=ViewState(initialValue:Self.initialMode(plan))
        _login=ViewState(initialValue:style.videos?["entry"]?.events.contains("login")==true)
        _rememberApps=ViewState(initialValue:!Model.defaultTargets.isEmpty)
    }
    static func initialMode(_ p:Plan)->String{
        if p.rows.contains(where:{$0.key=="lock"}){return "clip"}
        return p.rows.allSatisfy{$0.key=="apps"} ? "colors":"full"
    }
    private var picturePath:String?{
        guard let pictures=plan.rows.first(where:{$0.key=="desktop"})?.pictures,!pictures.isEmpty else{return nil}
        return pictures[look=="dark" && pictures.count>1 ? 1:0]
    }
    private var contrast:Double{draft.ratio(look,role)}
    private var selected:[AppTarget]{style.targets.filter{choices.contains($0.key)}}
    private func change(_ fn:(inout AppPalette)->Void){
        var next=draft;fn(&next)
        guard next != draft else{return}
        history=Array((history+[draft]).suffix(40));draft=next
        output=nil;message="";copied=""
    }
    private func picker(_ key:String)->Binding<Color>{
        Binding(get:{paletteTint(draft.values(look,role)[key])},set:{value in
            guard let c=NSColor(value).usingColorSpace(.sRGB) else{return}
            func byte(_ x:CGFloat)->Int{max(0,min(255,Int((x*255).rounded())))}
            let hex=String(format:"#%02X%02X%02X",byte(c.redComponent),byte(c.greenComponent),byte(c.blueComponent))
            change{$0.set(key,hex,look,role)}
        })
    }
    private var swatches:some View{
        HStack(spacing:10){
            ForEach(fields.indices,id:\.self){i in
                let key=fields[i]
                let value=draft.values(look,role)[key] ?? ""
                VStack(spacing:6){
                    ColorPicker(labels[i],selection:picker(key),supportsOpacity:false)
                        .labelsHidden().controlSize(.large).accessibilityLabel(labels[i]).help("选取"+labels[i])
                    Text(labels[i]).font(.caption)
                    Button{
                        store(value);copied=value;message="已复制 "+value
                    }label:{Text(value).font(.system(size:10,design:.monospaced)).foregroundStyle(copied==value ? accent:.secondary)}
                        .buttonStyle(.plain).help("复制色值")
                }.frame(maxWidth:.infinity)
            }
        }.padding(.vertical,12).background(.white.opacity(0.043),in:RoundedRectangle(cornerRadius:12))
    }
    private var preview:some View{
        VStack(alignment:.leading,spacing:13){
            HStack(spacing:12){
                Text(plan.name).font(.system(size:19,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
                Picker("明暗",selection:$look){
                    Text("浅色").tag("light")
                    Text("深色").tag("dark")
                }.labelsHidden().pickerStyle(.segmented).frame(width:132)
            }
            PaletteCanvas(colors:draft,look:look,role:role,name:plan.name,border:choices.contains("focus"),picture:picturePath.flatMap{NSImage(contentsOfFile:$0)}).frame(height:238)
            HStack(spacing:2){
                ForEach(roles.indices,id:\.self){i in
                    Button{role=roles[i]}label:{
                        Text(names[i]).fontWeight(role==roles[i] ? .semibold:.regular).frame(maxWidth:.infinity).frame(height:26)
                            .background(role==roles[i] ? accent.opacity(0.16):.clear,in:Capsule())
                            .foregroundStyle(role==roles[i] ? accent:.secondary)
                    }.buttonStyle(.plain)
                }
            }
            swatches
            HStack{
                Text(String(format:"正文对比度  %.1f ∶ 1",contrast)).monospacedDigit()
                    .foregroundStyle(contrast>=4.5 ? accent:Color.orange)
                Spacer()
                if let path=picturePath{
                    Button("从画面取色"){sample(path)}.foregroundStyle(accent).help("根据当前壁纸重配日夜色板，保留用途单独指定的颜色")
                }
                Button("撤销"){if let last=history.popLast(){draft=last;message="";output=nil;copied=""}}.disabled(history.isEmpty)
                Button("重置"){change{$0=style.colors}}.disabled(draft==style.colors)
            }.font(.callout).buttonStyle(.plain)
            HStack{
                Text(role=="general" ? "通用色板是全套主题的底色。点色块调色，点色号复制。":"只调整当前用途和明暗模式。")
                    .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                if role != "general",draft.overrides?[role]?[look] != nil{
                    Spacer()
                    Button("跟随通用色板"){
                        change{p in
                            p.overrides?[role]?[look]=nil
                            if p.overrides?[role]?.isEmpty==true{p.overrides?[role]=nil}
                            if p.overrides?.isEmpty==true{p.overrides=nil}
                        }
                    }.buttonStyle(.plain).foregroundStyle(accent)
                }
            }.font(.caption)
        }.frame(width:398)
    }
    private func option(_ target:AppTarget)->some View{
        let chosen=choices.contains(target.key)
        return Button{
            if chosen{choices.remove(target.key)}else{choices.insert(target.key);role=target.role}
            message=""
        }label:{
            HStack(alignment:.center,spacing:11){
                if let image=target.icon{
                    Image(nsImage:image).resizable().frame(width:28,height:28)
                }else{
                    Image(systemName:target.key=="focus" ? "macwindow":"swatchpalette")
                        .font(.system(size:17)).frame(width:28,height:28).foregroundStyle(accent)
                }
                VStack(alignment:.leading,spacing:4){
                    HStack{
                        Text(target.name).font(.system(size:14,weight:.medium))
                        Text(target.mode).font(.caption).foregroundStyle(.secondary)
                    }
                    Text(target.hint).font(.system(size:11.5)).lineSpacing(2).foregroundStyle(.secondary)
                        .fixedSize(horizontal:false,vertical:true)
                    if chosen && locations{
                        Text(target.paths.joined(separator:"\n")).font(.system(size:10,design:.monospaced))
                            .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }
                }
                Spacer(minLength:1)
                Image(systemName:chosen ? "checkmark.circle.fill":"circle")
                    .font(.system(size:17)).foregroundStyle(chosen ? accent:Color.white.opacity(0.34))
            }.padding(11).background(chosen ? accent.opacity(0.08):.white.opacity(0.042),in:RoundedRectangle(cornerRadius:11))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(target.paths.joined(separator:"\n"))
            .accessibilityValue(chosen ? "已选择":"未选择")
    }
    private func copyRow(_ name:String,_ help:String)->some View{
        HStack(spacing:10){
            Image(systemName:name.hasPrefix("Codex") ? "chevron.left.forwardslash.chevron.right":"number")
                .frame(width:28).font(.system(size:16,weight:.medium)).foregroundStyle(accent)
            VStack(alignment:.leading,spacing:4){
                Text(name).font(.system(size:14,weight:.medium))
                Text(help).font(.system(size:11.5)).lineSpacing(2).foregroundStyle(.secondary)
                    .fixedSize(horizontal:false,vertical:true)
            }
            Spacer(minLength:0)
            let app=name.hasPrefix("Codex") ? "Codex":name
            Button(copied==app+look ? "已复制":(look=="dark" ? "复制深色":"复制浅色")){copyCode(app)}
                .disabled(draft.problem != nil).controlSize(.small)
        }.padding(11).background(.white.opacity(0.042),in:RoundedRectangle(cornerRadius:11))
    }
    private var selection:some View{
        VStack(alignment:.leading,spacing:10){
            HStack{
                Text("选择应用").font(.system(size:17,weight:.semibold))
                Spacer()
                if !choices.isEmpty{
                    Button{locations.toggle()}label:{Label(locations ? "收起路径":"查看路径",systemImage:"folder")}.buttonStyle(.plain).font(.caption).foregroundStyle(accent)
                }
                Text(choices.isEmpty ? "按需选择":"已选 "+String(choices.count)+" 项").foregroundStyle(accent)
            }
            Picker("范围",selection:$allApps){
                Text("常用").tag(false)
                Text("本机应用").tag(true)
            }.labelsHidden().pickerStyle(.segmented)
            Toggle("新主题也选这些应用",isOn:$rememberApps)
                .font(.callout).help("点返回预览后记住。只在这台 Mac 上预选，应用前可以修改。")
            ScrollView{
                VStack(alignment:.leading,spacing:8){
                    if !allApps{
                        ForEach(["codex","google","vscode","focus","common"],id:\.self){key in
                            if let target=style.targets.first(where:{$0.key==key && $0.installed}){option(target)}
                        }
                        copyRow("Codex 手动导入","不授权也可以复制到设置里的「外观」。")
                        copyRow("Slack","在「偏好设置 → 外观」的自定义主题中导入。")
                        Text("复制只写入剪贴板。手动导入的颜色需在原软件中切回。")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }else{
                        let installed=style.targets.filter{$0.role != "general" && $0.installed}
                        if installed.isEmpty{
                            Text("暂时没有识别到可单独适配的应用。可以去「常用」试试窗口描边或通用色板。")
                                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true).padding(.top,8)
                        }
                        ForEach(installed){option($0)}
                    }
                }.padding(.trailing,5).padding(.bottom,12)
            }.scrollIndicators(.visible)
        }
    }
    private func formatChoice(_ mode:String,_ title:String,_ detail:String,_ icon:String)->some View{
        Button{
            packMode=mode;output=nil;message=""
        }label:{
            HStack(spacing:15){
                Image(systemName:icon).font(.title2).frame(width:28).foregroundStyle(accent)
                VStack(alignment:.leading,spacing:5){
                    Text(title).font(.system(size:15,weight:.medium))
                    Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
                Spacer()
                Image(systemName:packMode==mode ? "checkmark.circle.fill":"circle").font(.title3)
                    .foregroundStyle(packMode==mode ? accent:.secondary)
            }.padding(.vertical,9).padding(.horizontal,12).background(packMode==mode ? accent.opacity(0.09):.white.opacity(0.04),in:RoundedRectangle(cornerRadius:13))
                .overlay(RoundedRectangle(cornerRadius:13).strokeBorder(packMode==mode ? accent.opacity(0.4):Color.clear))
        }.buttonStyle(.plain)
    }
    private func has(_ key:String)->Bool{
        !removed.contains(key) && (replacements[key] != nil || style.videos?[key] != nil)
    }
    private func resetReceipt(){
        message="";output=nil
    }
    private func chooseVideo(_ key:String){
        let panel=NSOpenPanel()
        panel.title=key=="lock" ? "选择一段锁屏视频":"选择 0.5 到 6 秒的解锁片段"
        panel.allowedContentTypes=[.quickTimeMovie,.mpeg4Movie]
        panel.allowsMultipleSelection=false;panel.canChooseDirectories=false
        guard panel.runModal() == .OK,let url=panel.url else{return}
        replacements[key]=url;removed.remove(key)
        if packMode=="colors" || packMode=="lite" || key=="lock" && style.videos?["lock"]==nil{
            packMode=has("lock") ? "clip":"full"
        }
        resetReceipt()
    }
    private func movieRow(_ key:String)->some View{
        let isLock=key=="lock",available=has(key),source=replacements[key]
        let info=style.videos?[key]
        let path=plan.rows.first(where:{$0.key==key})?.image
        return VStack(alignment:.leading,spacing:11){
            HStack{
                Label(isLock ? "锁屏时循环":"解锁后播放一次",systemImage:isLock ? "lock.display":"door.left.hand.open")
                    .font(.system(size:14,weight:.semibold))
                Spacer()
                if removed.contains(key) || source != nil{
                    Button("复原"){removed.remove(key);replacements[key]=nil;resetReceipt()
                        if isLock{packMode=has("lock") ? "clip":"full"}
                    }.buttonStyle(.link)
                }
                if available{
                    Button{
                        removed.insert(key);replacements[key]=nil
                        if isLock && packMode=="clip"{packMode="full"}
                        resetReceipt()
                    }label:{Image(systemName:"minus.circle")}.buttonStyle(.plain).foregroundStyle(.secondary)
                        .help("仅在另存时移除这段").accessibilityLabel(isLock ? "移除锁屏视频":"移除解锁片段")
                }
            }
            HStack(spacing:14){
                Button{movie=PreviewMovie(file,key,plan.digest,local:source)}label:{
                    ZStack{
                        Color.black.opacity(0.34)
                        if available,source==nil,let path,let pic=NSImage(contentsOfFile:path){
                            Image(nsImage:pic).resizable().scaledToFill().frame(width:112,height:66).clipped()
                        }
                        Image(systemName:available ? "play.circle.fill":"film")
                            .foregroundStyle(.white).font(.title).shadow(radius:5)
                    }.frame(width:112,height:66).clipShape(RoundedRectangle(cornerRadius:10))
                }.buttonStyle(.plain).disabled(!available).accessibilityLabel(isLock ? "播放锁屏原片":"播放解锁片段")
                VStack(alignment:.leading,spacing:6){
                    if available{
                        Text(source?.lastPathComponent ?? info?.detail ?? "").lineLimit(1).truncationMode(.middle)
                        Text(source==nil ? (info?.specification ?? ""):"另存前会核对画面与时长。").foregroundStyle(.secondary)
                    }else{
                        Text(isLock ? "一段无声风景":"无声短片，0.5–6 秒")
                        Text(removed.contains(key) ? "已从副本移除":"支持 MOV 和 MP4").foregroundStyle(.secondary)
                    }
                    Button(available ? "换一段…":"添加视频…"){chooseVideo(key)}.buttonStyle(.link)
                }.font(.system(size:11.5))
            }
        }.padding(14).background(.white.opacity(0.05),in:RoundedRectangle(cornerRadius:14))
    }
    private var media:some View{
        VStack(alignment:.leading,spacing:14){
            Text(plan.name).font(.system(size:21,weight:.semibold)).lineLimit(1)
            Text("原包 "+weight(style.bytes)+(style.videoBytes>0 ? "   ·   视频 "+weight(style.videoBytes):"   ·   没有视频")).foregroundStyle(.secondary)
            movieRow("lock")
            movieRow("entry")
            if has("entry") && !["colors","lite"].contains(packMode){
                Toggle("登录后也播放解锁片段",isOn:$login)
                Text("复用同一段。使用者需开启景匣登录自启动，验证前的画面仍由 Mac 显示。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }else{
                Text(["colors","lite"].contains(packMode) ? "右侧的选项不带视频。选择完整主题或添加新视频即可带上片段。":"两段视频分别保存，原包和本机设置保持不变。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            Spacer(minLength:0)
        }.frame(width:390,alignment:.leading).onChange(of:login){_,_ in resetReceipt()}
    }
    private var share:some View{
        VStack(alignment:.leading,spacing:10){
            Text("另存为 .scenepack").font(.system(size:18,weight:.semibold))
            if has("lock"){
                formatChoice("clip","原画短片","只截锁屏开头。保留图片和整段解锁动画。","scissors")
                if packMode=="clip"{
                    Picker("锁屏时长",selection:$seconds){
                        ForEach([5,10,15,30],id:\.self){s in Text("\(s) 秒").tag(s)}
                    }.pickerStyle(.segmented).onChange(of:seconds){_,_ in resetReceipt()}
                    if replacements["lock"]==nil,let length=style.videos?["lock"]?.seconds,length<=Double(seconds){
                        Text(String(format:"原片 %.2f 秒，将完整保留。",length)).font(.caption).foregroundStyle(accent)
                    }else{
                        Text("按原始帧截取约 \(seconds) 秒，不重新编码。").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            if plan.rows.contains(where:{$0.key != "apps"}) || has("lock") || has("entry"){
                formatChoice("full",has("lock") ? "完整原片":"完整主题","保留所选素材的完整长度和原始画质。","shippingbox")
            }
            if has("lock") || has("entry"){
                formatChoice("lite","不含视频","保留原图、桌面设计和应用配色。","photo.on.rectangle")
            }
            formatChoice("colors","只分享配色","只带日夜色板和分场景配色。","paintpalette")
            if packMode != "colors" {
                if designFile != nil{
                    Toggle("带上本机的热点、动效和上下栏图案",isOn:$withEdits)
                        .help("同名图案优先用本机保存的版本，其他图案沿用包内原图。不含登录、授权或安装记录。")
                }
                if plan.rows.contains(where:{["desktop","terminal","chrome"].contains($0.key)}){
                    Toggle("用深色色板统一包内的桌面、终端和 Chrome",isOn:$unify)
                        .help("覆盖桌面与 Chrome 颜色。终端优先用单独调整的深色。原文件保留。")
                }
            }
            Text(plan.license=="local-only" ? "这份主题标记为仅供自用，另存后仍会保留该标记。":"不会包含本机应用列表、授权和安装记录。分享前请确认素材可以公开。")
                .font(.callout).lineSpacing(3).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if let output{
                Button("在访达中显示"){NSWorkspace.shared.activateFileViewerSelecting([output])}.buttonStyle(.link)
            }
            Spacer(minLength:0)
        }.onChange(of:withEdits){_,_ in output=nil;message=""}
         .onChange(of:unify){_,_ in output=nil;message=""}
    }
    var body:some View{
        VStack(alignment:.leading,spacing:0){
            HStack{
                Button("取消"){dismiss()}.keyboardShortcut(.cancelAction).buttonStyle(.plain).foregroundStyle(.secondary)
                Spacer()
                Picker("页面",selection:$page){
                    Text("应用配色").tag(StylePage.apps)
                    Text("另存主题").tag(StylePage.share)
                }.labelsHidden().pickerStyle(.segmented).frame(width:236)
                Spacer()
                Text(has("entry") || plan.format=="scene.pack/3" ? "v3":"v2").font(.system(size:11,design:.monospaced)).foregroundStyle(.secondary).frame(width:36)
            }.padding(.horizontal,26).frame(height:57)
            Divider()
            HStack(alignment:.top,spacing:24){
                Group{if page == .apps{preview}else{media}}
                Divider()
                Group{if page == .apps{selection}else{ScrollView{share.padding(.trailing,4)}}}.frame(maxWidth:.infinity,alignment:.topLeading)
            }.padding(.horizontal,25).padding(.vertical,17)
            Divider()
            HStack{
                let note=draft.problem ?? (working.isEmpty ? message:working)
                if !working.isEmpty{ProgressView().controlSize(.small)}
                Text(note.isEmpty ? (page == .apps ? "这里是效果示意。返回预览后再决定是否应用。":"图片保持原样。带解锁动画或普通视频的主题需要景匣 1.7。"):note)
                    .font(.callout).foregroundStyle(draft.problem==nil ? Color.secondary:Color.orange).lineLimit(2).help(note)
                Spacer()
                Button{
                    if page == .apps{finish()}else{save()}
                }label:{
                    Text(page == .share ? "另存主题…":"返回预览").font(.system(size:14,weight:.semibold))
                        .padding(.horizontal,20).frame(height:35).foregroundStyle(ink)
                        .background(accent,in:RoundedRectangle(cornerRadius:10))
                }.buttonStyle(.plain).disabled(draft.problem != nil)
            }.padding(.horizontal,25).frame(height:59)
        }.frame(width:887,height:627).background(ink)
            .disabled(!working.isEmpty).interactiveDismissDisabled(!working.isEmpty)
            .environment(\.colorScheme,.dark).tint(accent)
            .sheet(item:$movie){PackMoviePlayer(movie:$0)}
            .onChange(of:look){_,_ in copied="";message=""}
    }
    private func sample(_ path:String){
        guard working.isEmpty else{return}
        struct Suggestion:Decodable{let colors:AppPalette}
        working="正在从当前画面取色"
        Task{
            defer{working=""}
            do{
                let result=try await Task.detached{
                    try JSONDecoder().decode(Suggestion.self,from:run(["palette","--image",path]))
                }.value
                change{$0.light=result.colors.light;$0.dark=result.colors.dark}
                role="general";message="已更新通用日夜配色，可撤销。"
            }catch{message=error.localizedDescription}
        }
    }
    private func store(_ value:String){
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value,forType:.string)
    }
    private func copyCode(_ name:String){
        guard working.isEmpty else{return}
        working="正在核对配色"
        let palette=draft,phase=look
        Task{
            defer{working=""}
            do{
                let code=try await Task.detached{
                    let dir=try fresh()
                    defer{try? FileManager.default.removeItem(at:dir)}
                    let choices=dir.appendingPathComponent("colors.json")
                    try JSONEncoder().encode(palette).write(to:choices)
                    let raw=try run(["codes",choices.path])
                    let values=try JSONDecoder().decode([String:[String:String]].self,from:raw)
                    guard let value=values[phase]?[name.lowercased()] else{throw Failure("配色内容不完整。")}
                    return value
                }.value
                store(code);copied=name+phase
                message="已复制 "+name+(phase=="dark" ? " 深色":" 浅色")+"配色。请到它的外观设置里导入。"
            }catch{message=error.localizedDescription}
        }
    }
    private func save(){
        let panel=NSSavePanel()
        panel.title="另存主题"
        panel.nameFieldStringValue=plan.id+"-"+packMode+".scenepack"
        panel.allowedContentTypes=[UTType(filenameExtension:"scenepack") ?? .data]
        guard panel.runModal() == .OK,let out=panel.url else{return}
        guard !FileManager.default.fileExists(atPath:out.path) else{message="请换一个文件名，原文件会保留。";return}
        generate(out)
    }
    private func finish(){
        if plan.rows.contains(where:{$0.key=="apps"}) && draft==style.colors{
            Model.defaults(rememberApps ? choices:[],look:look)
            m.acceptColors(choices,look:look,copy:nil,preview:nil,thumbs:nil);dismiss()
        }else if choices.isEmpty && draft==style.colors{
            Model.defaults([],look:look);dismiss()
        }else{generate(nil)}
    }
    private func generate(_ destination:URL?){
        guard working.isEmpty else{return}
        working=destination==nil ? "正在核对新版主题":"正在另存并核对"
        let mode=destination==nil ? "full":packMode,source=file,colors=draft,digest=plan.digest
        let mergeDesktop=destination != nil && mode != "colors" && withEdits ? designFile:nil
        let originalBars=plan.rows.first{$0.key=="bars"}
        let sync=destination != nil && mode != "colors" && unify
        var extra=[String]()
        if destination != nil && ["clip","full"].contains(mode){
            if mode=="clip" && has("lock"){extra+=["--seconds",String(seconds)]}
            for key in ["lock","entry"]{
                if let url=replacements[key]{extra+=["--"+key,url.path]}
                else if removed.contains(key){extra.append("--no-"+key)}
            }
            if has("entry"){extra.append(login ? "--on-login":"--unlock-only")}
        }
        let videoArgs=extra,includeColors=destination==nil || colors != style.colors || mode=="colors"
        Task{
            defer{working=""}
            do{
                let result=try await Task.detached{() throws -> (URL,Plan?,URL?,ShareReport) in
                    let dir=try fresh()
                    var retain=false
                    defer{if !retain{try? FileManager.default.removeItem(at:dir)}}
                    let out=destination ?? dir.appendingPathComponent("draft.scenepack")
                    let path=dir.appendingPathComponent("palette.json")
                    try JSONEncoder().encode(colors).write(to:path)
                    var args=["share",source.path,out.path,"--mode",mode,"--expect",digest]
                    if includeColors{args+=["--palette",path.path]}
                    if let mergeDesktop {
                        let art=try DesktopArt(file:URL(fileURLWithPath:mergeDesktop))
                            .previewing(originalBars?.bars,images:originalBars?.barImages ?? [:])
                        let snapshot=try StudioBridge.read(art)
                        let scene=dir.appendingPathComponent("edited.blockskin")
                        var portable=snapshot.design
                        if snapshot.design.appearance.bars?.art != nil,
                           let spec=try SceneExport.artwork(snapshot.design,art:art,in:dir,preferInstalled:true){
                            args+=["--bars",spec.path]
                            portable.appearance.bars=nil
                        }
                        try SceneExport.portable(portable,art:art).write(to:scene,options:.withoutOverwriting)
                        args+=["--desktop-edits",scene.path]
                    }
                    if sync{args.append("--sync-colors")}
                    let bytes=try JSONDecoder().decode(ShareReport.self,from:run(args+videoArgs))
                    if destination != nil{return (out,nil,nil,bytes)}
                    let thumbs=try fresh()
                    do{
                        let raw=try run(["plan",out.path,"--thumbs",thumbs.path]+LockGallery.flags)
                        let p=try JSONDecoder().decode(Plan.self,from:raw)
                        retain=true
                        return (out,p,thumbs,bytes)
                    }catch{try? FileManager.default.removeItem(at:thumbs);throw error}
                }.value
                if let destination{
                    output=destination;message=result.3.receipt
                }else{
                    Model.defaults(rememberApps ? choices:[],look:look)
                    m.acceptColors(choices,look:look,copy:result.0,preview:result.1,thumbs:result.2)
                    dismiss()
                }
            }catch{message=error.localizedDescription}
        }
    }
}
