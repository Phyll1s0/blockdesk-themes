import AppKit
import SwiftUI

struct MacWorldRole:Decodable,Identifiable{
    let key,state,detail:String
    let required,blocked:Bool
    var id:String {key}
    var label:String {
        ["interface":"交互界面","layout":"专属布局","launcher":"应用图鉴","desktop":"桌面","dock":"程序坞","app-icons":"应用图标","panel":"菜单栏",
         "terminal":"终端","toolkit":"全局控件","window":"窗口","file-manager":"访达","notification":"通知",
         "control-center":"控制中心","greeter":"登录窗口","boot":"开机画面","lock":"锁屏","entry":"进入动画"][key] ?? key
    }
    var status:String{blocked ? "缺少必需项":state=="native" ? "支持":state=="partial" ? "部分支持":"保留原配置"}
}
extension Plan {
    var blockedRoles:[MacWorldRole]{ (roles ?? []).filter(\.blocked) }
    func permits(_ selected:Set<String>)->Bool{
        blockedRoles.isEmpty && (selected.contains("desktop") || !(roles ?? []).contains(where:\.required))
    }
}
struct WorldSupport:View{
    let roles:[MacWorldRole]
    @ViewState private var showing=false
    var body:some View{
        Button{showing=true}label:{
            Label(roles.contains(where:\.blocked) ? "查看必需项":"主题兼容情况",systemImage:"list.bullet.rectangle")
        }.buttonStyle(.link).foregroundStyle(roles.contains(where:\.blocked) ? Color.orange:accent)
            .popover(isPresented:$showing){
                VStack(alignment:.leading,spacing:12){
                    Text("这套主题在 Mac 上能换什么").font(.title2.bold())
                    Text("这里列出主题的扩展外观和布局。原包和未启用的素材都会保留，实际更改范围以右侧勾选为准。")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    ScrollView{
                        VStack(alignment:.leading,spacing:9){
                            ForEach(roles){role in
                                HStack(alignment:.top){
                                    Text(role.label).fontWeight(.medium).frame(width:81,alignment:.leading)
                                    Text(role.status).foregroundStyle(role.blocked ? Color.orange:accent).frame(width:91,alignment:.leading)
                                    Text(role.detail).fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,alignment:.leading)
                                }
                                Divider()
                            }
                        }
                    }.frame(height:min(390,CGFloat(roles.count)*55))
                }.padding(20).frame(width:565).colorScheme(.dark)
            }
    }
}

extension Model {
    func showWorld(file:URL?=nil,expected:String?=nil) {
        if let window=worldWindow {window.show();return}
        guard available,let engine=WorldEngine.bundled() else{return}
        busy="正在准备应用图鉴"
        Task { [self] in
            do{
                let live=WorldWindow.liveTheme()
                let theme:WorldTheme
                if let source=file.map({WorldSource(name:$0.lastPathComponent,url:$0,digest:expected)}) ??
                    (live==nil ? engine.examples.first:nil) {
                    theme=try await Task.detached(priority:.userInitiated){try engine.load(source)}.value
                }else if let live{theme=live}
                else{throw Failure("请先打开一个带桌面的主题。")}
                let window=WorldWindow(theme:theme,engine:engine,active:live)
                window.allowReturn={GateSession.current == .desktop}
                window.review={ [weak self] source in
                    if let source {self?.load(source)}
                    else if let self,let active=live?.desktopID,
                            let card=self.themes.first(where:{$0.desktopID==active}) {self.open(card)}
                    else{self?.home()}
                }
                window.onClose={ [weak self] in self?.worldWindow=nil;self?.refresh() }
                window.didApply={ [weak self] in self?.refresh() }
                worldWindow=window
                busy=""
                window.show()
            }catch{busy="";self.error=error.localizedDescription}
        }
    }
}
