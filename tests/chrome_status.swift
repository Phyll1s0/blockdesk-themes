// swiftc pack/ChromeState.swift tests/chrome_status.swift -o /tmp/chrome-status
import Foundation

@main struct StatusTests {
    static func main() throws {
        let root=URL(fileURLWithPath:"/tmp/本地示例/Chrome/1234567890abcdef1111",isDirectory:true)
        func entry(_ part:ChromePart, _ state:String) -> [String:String] {
            ["location":"UNPACKED", "path":part.folder(in:root).path,
             "type":part == .theme ? "TYPE_THEME":"TYPE_EXTENSION", "registry_status":state]
        }
        func parse(_ entries:[[String:String]]) -> [ChromePart:ChromeStatus]? {
            let data=try! JSONSerialization.data(withJSONObject:entries,options:[.prettyPrinted])
            return ChromeStatus.read(String(decoding:data,as:UTF8.self),root:root)
        }
        let theme=entry(.theme,"ENABLED"),tab=entry(.newtab,"DISABLED"),google=entry(.google,"BLOCKLISTED")
        precondition(parse([theme,tab,google]) == [.theme:.enabled,.newtab:.disabled,.google:.blocked])
        let raw=String(decoding:try JSONSerialization.data(withJSONObject:[google]),as:UTF8.self)
        let g=ChromePart.google.folder(in:root)
        precondition(ChromeStatus.extensionState(raw,folder:g) == .blocked)
        precondition(ChromeStatus.extensionState(raw.replacingOccurrences(of:"BLOCKLISTED",with:"ENABLED"),folder:g) == .enabled)
        precondition(ChromeStatus.extensionState(raw,folder:root) == .notFound)
        let enabled=raw.replacingOccurrences(of:"BLOCKLISTED",with:"ENABLED")
        precondition(ChromeStatus.extensionState(enabled,folder:g,version:"1.2.0") == .pending)
        let versioned=enabled.replacingOccurrences(of:"{",with:"{\"version\":\"1.2.0\",")
        precondition(ChromeStatus.extensionState(versioned,folder:g,version:"1.2.0") == .enabled)
        precondition(ChromeStatus.extensionState(versioned,folder:g,version:"1.1.0") == .pending)
        precondition(ChromeStatus.extensionState("malformed",folder:g) == .unknown)
        precondition(parse([entry(.newtab,"TERMINATED")])?[.newtab] == .stopped)
        precondition(parse([entry(.newtab,"BLOCKED")])?[.newtab] == .blocked)
        precondition(parse([entry(.newtab,"OTHER")])?[.newtab] == .unknown)
        precondition(parse([theme,theme])?[.theme] == .unknown)
        var other=theme;other["path"]=other["path"]!+"2"
        precondition(parse([other])?[.theme] == .notFound)
        other=theme;other["type"]="TYPE_EXTENSION"
        precondition(parse([other])?[.theme] == .unknown)
        other=theme;other["location"]="INTERNAL"
        precondition(parse([other])?[.theme] == .unknown)
        other=theme;other.removeValue(forKey:"registry_status")
        precondition(parse([other]) == nil)
        precondition(parse([]) == nil)
        precondition(ChromeStatus.read("<html>",root:root) == nil)
        precondition(ChromeFooter.page(in:root)=="chrome-extension://ogknoabfennhdfihneakekfbhgocboon/index.html")
        precondition(ChromeFooter.page(in:root) != ChromeFooter.page(in:root.appendingPathComponent("other")))
        let sync=URL(fileURLWithPath:"/tmp/Google",isDirectory:true)
        precondition(ChromeFooter.syncedPage(in:sync)=="chrome-extension://"+ChromeFooter.extensionID(for:sync)+"/tab.html")
        precondition(ChromeFooter.syncedPage(in:sync) != ChromeFooter.page(in:sync))
        precondition(ChromeFooter.syncedPage(in:sync) != ChromeFooter.syncedPage(in:root))
        precondition(ChromeFooter.checked(NSNumber(value:1))==true)
        precondition(ChromeFooter.checked("0")==false)
        precondition(ChromeFooter.checked(nil)==nil)
        precondition(ChromeFooter.checked(NSNumber(value:2))==nil)
        precondition(ChromeFooter.checked("unknown")==nil)
        let expectedID=ChromeFooter.extensionID(in:root)
        let empty=ChromeInstallEvidence()
        var present=empty
        present.observe("0.10.0 ID: "+expectedID+" Inspect views",id:expectedID)
        precondition(present.hasNewTab)

        // Disabled preference, Google-only install and closing a chooser
        // have no effect. A success toast without the expected ID is not enough.
        precondition(ChromeFooterTrigger(.assisted(.newtab),enabled:false,before:empty)==nil)
        precondition(ChromeFooterTrigger(.assisted(.google),enabled:true,before:empty)==nil)
        var first=ChromeFooterTrigger(.assisted(.newtab),enabled:true,before:empty)!
        precondition(!first.completed(empty))
        var wrong=empty
        wrong.observe("ID: "+expectedID+"x",id:expectedID)
        wrong.observe("Extension loaded",id:expectedID)
        precondition(!first.completed(wrong))
        precondition(first.completed(present))
        precondition(!first.completed(present))

        // Drops may only produce a new extension card, with no toast.
        var drag=ChromeFooterTrigger(.drag(.newtab),enabled:true,before:empty)!
        precondition(drag.completed(present))
        var manager=ChromeFooterTrigger(.manager,enabled:true,before:empty)!
        precondition(!manager.completed(present))
        var success=present
        success.observe("Extension loaded",id:expectedID)
        precondition(manager.completed(success))
        var existing=ChromeFooterTrigger(.manager,enabled:true,before:present)!
        precondition(!existing.completed(success))
        var stale=present
        stale.observe("Extension loaded",id:expectedID)
        var repeatInstall=ChromeFooterTrigger(.assisted(.newtab),enabled:true,before:stale)!
        precondition(!repeatInstall.completed(stale))
        precondition(!repeatInstall.completed(empty))
        precondition(!repeatInstall.completed(present))
        precondition(repeatInstall.completed(stale))

        var themeInstall=ChromeFooterTrigger(.assisted(.theme),enabled:true,before:present)!
        precondition(!themeInstall.completed(stale))
        var banner=present
        banner.observeTheme("Installed theme \"Other\"")
        precondition(!themeInstall.completed(banner))
        banner.observeTheme("Installed theme \"景匣 · 标签栏\"")
        precondition(themeInstall.completed(banner))
        var themeOnly=ChromeFooterTrigger(.assisted(.theme),enabled:true,before:empty)!
        precondition(!themeOnly.completed(.init(installedTheme:true)))
        var oldBanner=ChromeFooterTrigger(.assisted(.theme),enabled:true,before:banner)!
        precondition(!oldBanner.completed(banner))
        print("Chrome status, install events and footer checks passed")
    }
}
