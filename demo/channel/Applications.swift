import AppKit

/// Fixed system apps, without reading the user’s Dock or running processes.
enum DemoApps {
    static func trialCatalog()->[LakeApp] {
        var result=catalog()
        // Match pictured folders and browser controls without enumerating the user's apps.
        for (id,title,path) in [("com.apple.finder","访达","/System/Library/CoreServices/Finder.app"),
                                ("com.apple.Safari","Safari","/Applications/Safari.app")] {
            let url=URL(fileURLWithPath:path)
            if Bundle(url:url)?.bundleIdentifier==id {
                result.append(LakeApp(id:id,title:title,url:url,isRunning:false,pinned:false,active:false))
            }
        }
        return result
    }

    static func catalog() -> [LakeApp] {
        let source = [
            ("Music","音乐"), ("Photos","照片"), ("Maps","地图"), ("Mail","邮件"),
            ("Utilities/Terminal","终端"), ("Notes","备忘录"), ("Calendar","日历"), ("Books","图书"),
            ("Clock","时钟"), ("Messages","信息"), ("Calculator","计算器"), ("Preview","预览"),
            ("Weather","天气"), ("Contacts","通讯录"), ("Reminders","提醒事项"), ("Freeform","无边记"),
            ("Podcasts","播客"), ("VoiceMemos","语音备忘录"), ("Home","家庭"), ("App Store","App Store"),
            ("Utilities/Activity Monitor","活动监视器"), ("Shortcuts","快捷指令"), ("TV","视频"),
            ("QuickTime Player","QuickTime"), ("Dictionary","词典"), ("TextEdit","文本编辑"),
            ("Utilities/Disk Utility","磁盘工具"), ("Utilities/Console","控制台"), ("Automator","自动操作"),
            ("Stickies","便笺"), ("Font Book","字体册"), ("System Settings","系统设置"),
            ("Photo Booth","照片亭"), ("FaceTime","FaceTime"), ("Utilities/Grapher","绘图器"),
            ("Image Capture","图像捕捉"), ("Utilities/Screenshot","截屏"), ("Stocks","股市"),
            ("Chess","国际象棋"), ("Utilities/Script Editor","脚本编辑器")
        ]
        return source.enumerated().compactMap { index, entry in
            let url = URL(fileURLWithPath:"/System/Applications/\(entry.0).app")
            guard let id=Bundle(url:url)?.bundleIdentifier, id.lowercased().hasPrefix("com.apple.") else{return nil}
            return LakeApp(id:id, title:entry.1, url:url, isRunning:[0,2,4].contains(index), pinned:index<8, active:index==0)
        }
    }
}
