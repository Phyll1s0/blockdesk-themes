import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct BarControls:View {
    @Binding var value:SceneBars?
    let colors:SceneColors
    var preview=Set<String>()
    var supplied:SceneBars?
    var dirty=false
    var editArtwork:(()->Void)?
    private var pictures:Set<String>{
        preview.union(value?.art.map{Set($0.keys)} ?? [])
    }
    private var tuned:Bool{
        guard let v=value else{return false}
        return v.opacity != nil || v.accent != nil || v.signal != nil
    }
    private func set<T>(_ path:WritableKeyPath<SceneBars,T?>,_ next:T?){
        var edited=value ?? SceneBars()
        edited[keyPath:path]=next
        value=edited == SceneBars() ? nil:edited
    }
    private func tint(_ title:String,_ path:WritableKeyPath<SceneBars,String?>,_ fallback:Int)->some View{
        let result=Binding<Color>(get:{
            let code=value?[keyPath:path].flatMap{SceneColors.parse($0)} ?? fallback
            return Color(nsColor:lakeColor(code))
        },set:{c in
            guard let rgb=NSColor(c).usingColorSpace(.sRGB) else{return}
            func channel(_ d:CGFloat)->Int{Int((min(1,max(0,d))*255).rounded())}
            let v=(channel(rgb.redComponent)<<16) | (channel(rgb.greenComponent)<<8) | channel(rgb.blueComponent)
            set(path,SceneColors.hex(v))
        })
        return HStack(spacing:5){
            ColorPicker(title,selection:result,supportsOpacity:false).labelsHidden().accessibilityLabel(title)
            Text(title)
            if value?[keyPath:path] != nil{Button{set(path,nil)}label:{Image(systemName:"xmark.circle")}.buttonStyle(.plain).help("跟随桌面配色")}
        }
    }
    var body:some View{
        VStack(alignment:.leading,spacing:14){
            HStack(spacing:9){
                Image(systemName:"photo.stack").font(.title2).foregroundStyle(accent)
                VStack(alignment:.leading,spacing:3){
                    Text(pictures.isEmpty ? "添加主题图案":"本主题有 "+String(pictures.count)+" 张图案").font(.headline)
                    Text("桌面上沿、Dock、应用和交互状态").font(.caption).foregroundStyle(.secondary)
                }
            }
            if let editArtwork{
                Button(action:editArtwork){
                    Label(pictures.isEmpty ? "选自己的图案…":"编辑这组图案…",systemImage:"photo.on.rectangle.angled")
                        .frame(maxWidth:.infinity)
                }.controlSize(.large).buttonStyle(.borderedProminent).disabled(dirty)
                Text(dirty ? "请先保存或撤销本次修改。":"可分别配白天和夜晚的图。没有夜图时沿用白天的。")
                    .fixedSize(horizontal:false,vertical:true).font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            if let source=supplied?.appIcons {
                Text(source=="system" ? "主题包保留了 Mac 应用原图标。":"主题包使用了自带的应用图标。")
                    .font(.caption).foregroundStyle(.secondary)
            }else{
                Picker("应用图标",selection:Binding(get:{value?.appIcons ?? ""},set:{set(\.appIcons,$0.isEmpty ? nil:$0)})){
                    Text("沿用").tag("")
                    Text("Mac 原图").tag("system")
                    Text("主题图").tag("theme")
                }.pickerStyle(.segmented)
            }
            if supplied?.opacity==nil{
                HStack{
                    Text("不透明度")
                    Slider(value:Binding(get:{Double(value?.opacity ?? 100)},set:{set(\.opacity,Int($0.rounded()))}),in:40...100,step:1)
                    Text(value?.opacity.map{String($0)+"%"} ?? "默认").monospacedDigit().frame(width:44)
                    Button{set(\.opacity,nil)}label:{Image(systemName:"arrow.uturn.backward")}.buttonStyle(.plain).disabled(value?.opacity==nil)
                }
            }
            HStack{
                if supplied?.accent==nil{tint("强调色",\.accent,colors.accent)}
                Spacer()
                if supplied?.signal==nil{tint("灯光色",\.signal,colors.signal)}
            }
            if supplied?.opacity != nil || supplied?.accent != nil || supplied?.signal != nil{
                Text("导入包已指定的配色和透明度以包内设置为准。").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }else{
                Text("颜色用在文字、指示灯和没有配图的部分。原图保留自己的颜色。")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            Button("还原颜色和透明度"){
                var next=value ?? SceneBars()
                next.opacity=nil;next.accent=nil;next.signal=nil
                value=next == SceneBars() ? nil:next
            }.buttonStyle(.link).disabled(!tuned)
        }
    }
}
