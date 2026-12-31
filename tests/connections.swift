// In-memory settings buttons. This test never opens Codex or touches a pasteboard.
import Foundation

struct Failure:Error{
    let message:String
    init(_ message:String){self.message=message}
}
@MainActor final class MockButtons:AppearanceButtons{
    var current:[String:ThemeCode]
    var fail:String?
    var writes=[String]()
    init(_ raw:[String:String])throws{
        current=[:]
        for (phase,text) in raw {current[phase]=try ThemeCode(text,phase:phase)}
    }
    func copy(_ phase:String)async throws->ThemeCode{current[phase]!}
    func apply(_ value:ThemeCode)async throws{
        writes.append(value.phase)
        if fail==value.phase{throw Failure("button unavailable")}
        current[value.phase]=value
    }
}
@main struct Checks{
    @MainActor static func main()async throws{
        func read(_ arg:Int)throws->[String:String]{
            let data=try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[arg]))
            let doc=try JSONDecoder().decode([String:[String:String]].self,from:data)
            return doc.compactMapValues{$0["codex"]}
        }
        let key="scene-test."+UUID().uuidString
        let prefs=UserDefaults(suiteName:key)!
        defer{prefs.removePersistentDomain(forName:key)}
        let a=try read(1),b=try read(2)
        let base=a.mapValues{$0.replacingOccurrences(of:"\"code\":null",with:"\"code\":\"Sample Font\"")}
        let modern=base.mapValues{$0.replacingOccurrences(of:"\"theme\":{",with:"\"theme\":{\"accentSource\":\"chatgpt\",")}
        let updated=try MockButtons(modern),current=updated.current
        _=try await AppearanceTransaction.update(updated,desired:b,prefs:prefs)
        precondition(updated.current.values.allSatisfy{$0.text.contains("\"accentSource\":\"custom\"") && $0.text.contains("Sample Font")})
        _=try await AppearanceTransaction.update(updated,desired:nil,prefs:prefs)
        precondition(updated.current==current)
        let original=try ThemeCode(modern["dark"]!,phase:"dark")
        let lower=try ThemeCode(modern["dark"]!.replacingOccurrences(of:"#82E5FA",with:"#82e5fa"),phase:"dark")
        precondition(lower==original)
        precondition((try? ThemeCode(modern["light"]!.replacingOccurrences(of:"chatgpt",with:"external"),phase:"light"))==nil)
        let mock=try MockButtons(base),before=mock.current
        let invalid=try? ThemeCode("codex-theme-v1:{\"variant\":\"light\"}",phase:"light")
        precondition(invalid==nil)
        precondition((try? ThemeCode(a["dark"]!,phase:"light"))==nil)
        precondition((try? ThemeCode(a["dark"]!.replacingOccurrences(of:"\"theme\":",with:"\"command\":1,\"theme\":"),phase:"dark"))==nil)
        _=try await AppearanceTransaction.update(mock,desired:b,prefs:prefs)
        precondition(!AppearanceTransaction.matchesLastCheck(b,prefs:prefs))
        AppearanceTransaction.rememberCheck(b,prefs:prefs)
        precondition(AppearanceTransaction.matchesLastCheck(b,prefs:prefs))
        precondition(!AppearanceTransaction.matchesLastCheck(a,prefs:prefs))
        let journal=prefs.data(forKey:AppearanceTransaction.key)!
        prefs.removeObject(forKey:AppearanceTransaction.key)
        precondition(!AppearanceTransaction.matchesLastCheck(b,prefs:prefs))
        prefs.set(journal,forKey:AppearanceTransaction.key)
        AppearanceTransaction.rememberCheck(nil,prefs:prefs)
        precondition(!AppearanceTransaction.matchesLastCheck(b,prefs:prefs))
        let loaded=mock.current
        precondition(loaded != before && loaded.values.allSatisfy{$0.text.contains("Sample Font")})
        let backup=try AppearanceTransaction.saved(prefs)
        precondition(backup.count==2 && backup.mapValues{$0.original}==base)
        _=try await AppearanceTransaction.update(mock,desired:b,prefs:prefs)
        precondition(mock.writes.count==2)
        _=try await AppearanceTransaction.update(mock,desired:nil,prefs:prefs)
        precondition(mock.current==before && prefs.data(forKey:AppearanceTransaction.key)==nil)
        mock.fail="dark"
        do{_=try await AppearanceTransaction.update(mock,desired:b,prefs:prefs);fatalError("broken button ignored")}catch{}
        precondition(mock.current==before && prefs.data(forKey:AppearanceTransaction.key)==nil)
        mock.fail=nil
        _=try await AppearanceTransaction.update(mock,desired:b,prefs:prefs)
        mock.current["dark"]=try ThemeCode(a["dark"]!,phase:"dark")
        let changed=mock.current
        do{_=try await AppearanceTransaction.update(mock,desired:nil,prefs:prefs);fatalError("manual change lost")}catch{}
        precondition(mock.current==changed)
        mock.current=loaded
        _=try await AppearanceTransaction.update(mock,desired:a,prefs:prefs)
        precondition(mock.current==before && prefs.data(forKey:AppearanceTransaction.key)==nil)
        print("PASS · two phases, font preservation, idempotence, rollback, conflict and restore")
    }
}
