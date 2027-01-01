import AppKit
import SwiftUI

struct ThemeCard:Decodable,Identifiable {
    let key,name,version:String
    let components,selected,targets:[String]
    let swatches:[String]?
    let look:String
    let updated:Int64
    let size:Int
    let hasCover,replace,native:Bool
    let desktopID,worldID:String?
    let workspace,asPack:Bool?
    let videoSeconds:Double?
    var id:String { key }
    var folder:URL? {
        guard key.utf8.count==64,key.utf8.allSatisfy({(48...57).contains($0) || (97...102).contains($0)}) else{return nil}
        let url=FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Blockdesk Workshop/Themes/"+key,isDirectory:true)
        return url.resolvingSymlinksInPath().path==url.path ? url:nil
    }
    var source:URL? {
        guard let url=folder?.appendingPathComponent("theme.scenepack"),url.resolvingSymlinksInPath().path==url.path else{return nil}
        return url
    }
    var image:NSImage? {
        guard hasCover,let url=folder?.appendingPathComponent("cover.png"),
              url.resolvingSymlinksInPath().path==url.path else{return nil}
        return NSImage(contentsOf:url)
    }
    var canActivate:Bool {
        !selected.isEmpty && (!selected.contains("lock") || (native && LockGallery.supported))
    }
    var summary:String {
        if selected.isEmpty {return "已收藏  ·  "+String(components.count)+" 个组件"}
        let labels=["desktop":"桌面","bars":"上下栏","items":"文件外观","finder":"访达","terminal":"终端","chrome":"Chrome","lock":"锁屏","apps":"配色","entry":"解锁"]
        return selected.compactMap{labels[$0]}.joined(separator:" · ")
    }
    var edition:String {
        if asPack==true{return "随包启用 · v"+version}
        if workspace==true{return "联动换装 · v"+version}
        var kind = components == ["apps"] ? "仅配色":"无视频"
        if components.contains("lock"){
            kind="锁屏"+(videoSeconds.map{String(format:" %.0f 秒",$0)} ?? "")
        }
        if components.contains("entry"){kind=components.contains("lock") ? kind+" + 解锁":"解锁动画"}
        return kind+" · "+ByteCountFormatter.string(fromByteCount:Int64(size),countStyle:.file)
    }
    var switchHint:String {
        (asPack==true ? "随包启用，保留未选项目。":workspace==true ? "联动换装，保留锁屏、屏保和个人视频。":replace ? "整套切换，收起未选择的访达、终端、应用配色和系统墙纸。" : "只更新所选组件。") +
        (selected.contains("desktop") ? "将启动桌面并隐藏系统 Dock。":"") +
        (selected.contains("bars") ? "应用主题上下栏。":"") +
        (selected.contains("lock") ? "同步更换系统墙纸。":"") +
        (selected.contains("entry") ? "启用解锁片段。":"") +
        (selected.contains("chrome") ? "Chrome 仅导出文件。":"") +
        (selected.contains("apps") ? "应用配色 · "+targets.joined(separator:"、"):"")
    }
}

struct ThemeShelf:Decodable {
    let themes:[ThemeCard]
    let skipped:Int
}

struct OffStep:Decodable,Identifiable {
    let key,name,state:String
    let detail:String?
    var id:String { key }
}

struct OffDetails:View {
    let report:ResultInfo
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        VStack(alignment:.leading,spacing:16){
            HStack {
                Image(systemName:"desktopcomputer").foregroundStyle(accent)
                Text(report.complete==true ? (report.workspace==true ? "工作区外观已暂停":"Mac 外观已恢复"):"部分设置需要检查").font(.title2.bold())
                Spacer()
                Button("完成"){dismiss()}.keyboardShortcut(.defaultAction)
            }
            Text(report.workspace==true ? "锁屏、登录和开门设置已保留。在主题库点「切换」即可恢复，桌面暂停期间不会播放开门动画。":"应用、主题和视频都还在。锁屏姓名、密码和计时保持原样。")
                .foregroundStyle(.secondary).font(.callout)
            ScrollView{
                VStack(alignment:.leading,spacing:9){
                    ForEach(report.checks ?? []){ check in
                        HStack(alignment:.firstTextBaseline){
                            Image(systemName:check.state=="attention" ? "exclamationmark.circle":"checkmark.circle.fill")
                                .foregroundStyle(check.state=="attention" ? Color.orange:accent)
                            Text(check.name).frame(width:114,alignment:.leading)
                            Spacer(minLength:4)
                            Text(check.detail ?? (check.state=="changed" ? "已恢复":"无需更改"))
                                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                                .fixedSize(horizontal:false,vertical:true)
                        }.padding(.vertical,3)
                    }
                    Divider()
                    Text("在 Codex、Slack 等软件里手动导入的配色，请在对应应用中切回。")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    if report.chrome==true {
                        Divider().padding(.vertical,4)
                        Label("Chrome 由浏览器管理",systemImage:"globe").font(.headline)
                        Text("如已启用，在扩展程序中关闭「景匣 · 新标签页」和「景匣 · Google 外观」，再到设置中的「外观」恢复默认主题。无需移除扩展。")
                            .font(.callout).lineSpacing(3).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        HStack{
                            Button("复制扩展页地址"){copy("chrome://extensions/")}
                            Button("复制外观页地址"){copy("chrome://settings/appearance")}
                            Spacer()
                            Text("粘贴到 Chrome 地址栏").foregroundStyle(.secondary).font(.caption)
                        }
                    }
                }.padding(.trailing,5)
            }
        }.padding(26).frame(width:498,height:report.chrome==true ? 534:422).background(ink)
            .environment(\.colorScheme,.dark)
    }
    private func copy(_ address:String){
        let board=NSPasteboard.general
        board.clearContents()
        board.setString(address,forType:.string)
    }
}

struct ThemeTile:View {
    @ObservedObject var m:Model
    let entry:ThemeCard?
    let active:Bool
    @ViewState private var cover:NSImage?
    private var name:String {entry?.name ?? "潮汐电台"}
    private func preview(){
        if let entry {m.open(entry)}
        else {m.sample()}
    }
    var body:some View {
        ZStack(alignment:.bottomTrailing){
            Button{preview()}label:{
                ZStack(alignment:.bottomLeading){
                    if let cover{
                        if let entry,Set(entry.components).isDisjoint(with:["desktop","finder","terminal","chrome"]){
                            ZStack{
                                LinearGradient(colors:[Color(red:0.11,green:0.2,blue:0.28),ink],startPoint:.topLeading,endPoint:.bottomTrailing)
                                Image(nsImage:cover).resizable().scaledToFit().padding(11)
                            }.frame(width:274,height:122)
                        }else{
                            Image(nsImage:cover).resizable().scaledToFill().frame(width:274,height:122).clipped()
                        }
                    }else if let colors=entry?.swatches,colors.count==5 {
                        LinearGradient(colors:[paletteTint(colors[0]),paletteTint(colors[1])],
                                       startPoint:.bottomLeading,endPoint:.topTrailing)
                        HStack(spacing:5){
                            ForEach(0..<5,id:\.self){ i in
                                RoundedRectangle(cornerRadius:14)
                                    .fill(paletteTint(colors[i]))
                                    .overlay(RoundedRectangle(cornerRadius:14).stroke(.white.opacity(0.15)))
                                    .frame(width:48,height:160)
                            }
                        }.rotationEffect(.degrees(25)).offset(x:52,y:4)
                            .frame(width:274,height:122).clipped().accessibilityHidden(true)
                    }else{
                        Color.white.opacity(0.06)
                        Image(systemName:"photo.stack").font(.largeTitle).foregroundStyle(.secondary).offset(x:17,y:-55)
                    }
                    LinearGradient(stops:[.init(color:.black.opacity(0.08),location:0),
                        .init(color:.black.opacity(0.15),location:0.34),.init(color:.black.opacity(0.85),location:1)],
                        startPoint:.top,endPoint:.bottom)
                    VStack(alignment:.leading,spacing:5){
                        HStack(spacing:5){
                            if active {Circle().fill(accent).frame(width:6,height:6)}
                            Text(active ? "桌面使用中":(entry?.edition ?? "内置"))
                                .font(.system(size:11,weight:.semibold))
                        }.padding(.horizontal,9).frame(height:22).background(.black.opacity(0.43),in:Capsule())
                        Spacer()
                        Text(name).font(.system(size:17,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.69)
                            .frame(width:181,alignment:.leading)
                        Text(entry?.summary ?? "日夜桌面 · 应用配色").font(.system(size:11.5))
                            .foregroundStyle(.white.opacity(0.81)).lineLimit(1).frame(width:196,alignment:.leading)
                    }.padding(.horizontal,14).padding(.vertical,13)
                }.frame(width:274,height:122).contentShape(Rectangle())
            }.accessibilityLabel("预览"+name+" "+(entry?.edition ?? "内置"))
                .help((entry.map{"v"+$0.version+" · "+$0.edition+"\n"} ?? "")+"查看组件和切换方式")
            if let card=entry {
                VStack(alignment:.trailing){
                    Menu{
                        Button("预览和选择组件"){preview()}
                        if card.canActivate {Button("按上次选择启用"){m.activate(card)}}
                        Divider()
                        Button("从主题库移除…"){m.forget(card)}
                    }label:{
                        Image(systemName:"ellipsis").frame(width:26,height:24).background(.black.opacity(0.48),in:Circle())
                    }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("管理"+name)
                    Spacer()
                    if card.canActivate {
                        Button{m.activate(card)}label:{
                            Text(entry?.workspace==true || entry?.asPack==true ? (active ? "再应用":"切换"):(active ? "应用":"启用")).font(.system(size:12,weight:.semibold))
                                .padding(.horizontal,13).frame(height:28)
                                .background(accent,in:Capsule()).foregroundStyle(ink)
                        }.help(card.switchHint).accessibilityLabel("启用"+name)
                    }else{previewButton}
                }.padding(12).frame(height:122)
            }else{previewButton.padding(12)}
        }.frame(width:274,height:122)
            .clipShape(RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(active ? accent:.white.opacity(0.16),lineWidth:active ? 1.5:1).allowsHitTesting(false))
            .buttonStyle(.plain)
            .task(id:entry?.id){
                if let item=entry{
                    cover=await Task.detached{item.image}.value
                }else{cover=NSImage(named:"Harbor")}
            }
    }
    private var previewButton:some View {
        Button{preview()}label:{
            Label("预览",systemImage:"arrow.up.right").labelStyle(.iconOnly).font(.system(size:13,weight:.medium))
                .frame(width:28,height:28).background(.white.opacity(0.17),in:Circle())
        }.accessibilityLabel("打开"+name)
    }
}
