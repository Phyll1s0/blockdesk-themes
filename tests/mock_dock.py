#!/usr/bin/env python3
"""Run with python3 tests/mock_dock.py /path/to/DockSession.swift on macOS. No Dock or preference access.
Replaces both storage adapters and all process control before compilation. Only the resulting
file-backed simulator runs, with its lock and test files inside a disposable test directory.
"""
from pathlib import Path
import subprocess, sys, tempfile, time
base=Path(__file__).resolve().parent
source=Path(sys.argv[1]).resolve() if len(sys.argv)>1 else base.parent/'macos/Dock/DockSession.swift'
program=source.read_text()
src=program.split('private enum DockStorage {')[0]
src=src.replace('FileManager.default.temporaryDirectory','URL(fileURLWithPath:FileManager.default.currentDirectoryPath)')
src+=r"""
private func save(_ map:[String:Any],_ name:String="state"){
    let data = try! PropertyListSerialization.data(fromPropertyList:map,format:.binary,options:0)
    try! data.write(to:URL(fileURLWithPath:name),options:.atomic)
}
private func load(_ name:String="state")->[String:Any]{
    guard let d=try? Data(contentsOf:URL(fileURLWithPath:name)) else{return [:]}
    return try! PropertyListSerialization.propertyList(from:d,options:[],format:nil) as! [String:Any]
}
private enum DockStorage {
    static func read()->([String:Any]?,String?){
        let d=load("mark")
        return (d["v2"] as? [String:Any],d["v1"] as? String)
    }
    static func store(_ map:[String:Any])->Bool{
        save(map.isEmpty ? [:]:["v2":map],"mark")
        return true
    }
}
private enum DockPrefs {
    static func read()->DockSnapshot{
        let state=load()
        var s=DockSnapshot(synchronized:true)
        for key in DockKey.allCases {
            let val=state[key.rawValue]
            s.keys[key] = .init(explicit:val,satisfied:key.matches(val),managed:state["forced"] as? String == key.rawValue)
        }
        return s
    }
    static func write(_ marker:DockMarker)->Bool{
        var state=load()
        for (key,val) in marker.values{
            switch val {
            case .absent: state[key.rawValue]=nil
            case .number(let n): state[key.rawValue]=n
            }
        }
        save(state)
        return true
    }
    static func dockPID()->pid_t?{100}
    static func reload(_ pid:pid_t)->Bool{pid==100 && load()["failure"]==nil}
    static func sameUser""" + program.split('    static func sameUser')[1].split('    private static func verified')[0]+'}'
src+=r"""
if DockSession.runHelperIfNeeded(){exit(0)}
let parent=DockSession(), h="autohide", d="autohide-delay"
let host:[String:Any]=[h:true,d:86400.0]
func equal(_ a:[String:Any],_ b:[String:Any])->Bool{
    guard NSDictionary(dictionary:a).isEqual(to:b) else{return false}
    for k in [h,d]{
        if let lhs=a[k] as? NSNumber,let rhs=b[k] as? NSNumber{
            if String(cString:lhs.objCType) != String(cString:rhs.objCType){return false}
        }
    }
    return true
}
func test(_ from:[String:Any],after:[String:Any]?=nil,restored:[String:Any]?=nil,legacy:String?=nil,stale:[String:Any]?=nil,denied:Bool=false) {
    save(from)
    save(legacy.map{["v1":$0]} ?? stale.map{["v2":$0]} ?? [:],"mark")
    do {
        try parent.begin()
        precondition(!denied && load()[h] as? Bool == true && load()[d] as? Double == 86400)
        if let x=after {save(x)}
        parent.end()
    }catch{precondition(denied,"unexpected failure \(error)")}
    precondition(equal(load(),restored ?? from),"input \(from) got \(load()) wanted \(restored ?? from)")
    precondition(load("mark").isEmpty,"marker remained")
}
if CommandLine.arguments.contains("crash"){
    save([d:0.875])
    try parent.begin()
    _exit(11)
}
test([:])
test([h:false,d:22])
test([h:0,d:0.0001341])
test([h:true])
test([d:86400.0])
test(host)
test([h:true,d:-0.15])
test([d:0.98],after:[h:true,d:0.22],restored:[d:0.22])
test([d:7],after:[h:false,d:86400.0],restored:[h:false,d:7])
test([:],after:[h:true],restored:[:])
test([:],after:[h:true,d:86400.0,"forced":d],restored:[d:86400.0,"forced":d])
test([h:true,d:0.22],restored:[d:0.22],legacy:"absent")
test([h:true],restored:[h:false],legacy:"disabled")
test([h:true],restored:[h:0],legacy:"numericZero")
test(host,restored:[h:false,d:0.2345],stale:[h:false,d:0.2345])
test([h:true,d:0.155],restored:[h:false,d:0.155],stale:[h:false,d:0.2345])
test([h:true,d:86400.0],restored:[h:true],stale:[d:"absent"])
test(["forced":d,d:0.75],denied:true)
test(["forced":h,h:false],denied:true)
test([d:"invalid"],denied:true)
test(["failure":true],denied:true)
save([:])
try parent.begin()
let twin=DockSession()
do{try twin.begin();fatalError("duplicate guard")}catch{print("PASS duplicate exclusion")}
parent.end()
precondition(load().isEmpty)
print("PASS 21 value, manual change, profile, legacy and recovery cases")
"""
for forbidden in ['kill(', 'CFPreferences','NSRunningApplication','FileManager.default.temporaryDirectory','/System/']:
    assert forbidden not in src
# Keep the simulated lock, generated executable and crash recovery files
# outside the checkout (including iCloud-synced or read-only source trees).
with tempfile.TemporaryDirectory(prefix='SceneDockTest-') as temp:
    d=Path(temp)
    (d/'main.swift').write_text(src)
    subprocess.run(['swiftc','-swift-version','5','main.swift','-o','simulator'],cwd=d,check=True)
    subprocess.run(['./simulator'],cwd=d,check=True)
    assert subprocess.run(['./simulator','crash'],cwd=d).returncode==11
    import plistlib
    for _ in range(100):
        if plistlib.loads((d/'mark').read_bytes())=={}: break
        time.sleep(.03)
    assert plistlib.loads((d/'state').read_bytes()) == {'autohide-delay':0.875}
    assert plistlib.loads((d/'mark').read_bytes()) == {}
    print('PASS parent crash and pipe cleanup')
