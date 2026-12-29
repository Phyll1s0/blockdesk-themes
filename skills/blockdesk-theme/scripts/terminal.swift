#!/usr/bin/env swift
// Apple Terminal adapter. Run "swift terminal.swift test" before applying.
import AppKit
import CryptoKit

typealias Row = [String:Any]
typealias Profiles = [String:Row]
let fm = FileManager.default
let profileName = "六分街 · 唱片"
let settings = "Window Settings"
let defaultsKey = "Default Window Settings"
let startupKey = "Startup Window Settings"
let selectors = [defaultsKey,startupKey]
let domain = "com.apple.Terminal" as CFString
let user = kCFPreferencesCurrentUser, host = kCFPreferencesAnyHost
let support = fm.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
    .appendingPathComponent("Blockdesk Workshop/Terminal",isDirectory:true)

struct Failure:Error,CustomStringConvertible {
    let description:String
    init(_ reason:String){description=reason}
}
func require(_ ok:Bool,_ message:String)throws {if !ok {throw Failure(message)}}
func same(_ a:Row,_ b:Row)->Bool{NSDictionary(dictionary:a).isEqual(to:b)}
func plist(_ row:Row)throws->Data {
    try PropertyListSerialization.data(fromPropertyList:row,format:.binary,options:0)
}
func read(_ file:URL)throws->Row {
    guard let d=try PropertyListSerialization.propertyList(from:Data(contentsOf:file),format:nil) as? Row else{
        throw Failure("Invalid Terminal preferences")
    }
    return d
}
func color(_ rgb:Int,_ a:CGFloat=1)->NSColor {
    NSColor(srgbRed:CGFloat(rgb>>16)/255,green:CGFloat((rgb>>8)&255)/255,blue:CGFloat(rgb&255)/255,alpha:a)
}
func archive(_ object:NSObject)throws->Data {
    try NSKeyedArchiver.archivedData(withRootObject:object,requiringSecureCoding:true)
}

// This native background has no baked-in text. Keep detail in the far corner
// and even the lightest marking well below the contrast of foreground glyphs.
func vinyl()throws->Data {
    let w=1920,h=1120
    guard let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,
                samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
                bytesPerRow:0,bitsPerPixel:0),let context=NSGraphicsContext(bitmapImageRep:bitmap) else{
        throw Failure("Cannot create background")
    }
    NSGraphicsContext.saveGraphicsState()
    defer{NSGraphicsContext.restoreGraphicsState()}
    NSGraphicsContext.current=context
    let cg=context.cgContext
    func fill(_ hex:Int,_ a:CGFloat=1){cg.setFillColor(color(hex,a).cgColor)}
    func disc(_ radius:CGFloat,_ hex:Int,_ alpha:CGFloat=1){
        fill(hex,alpha);cg.fillEllipse(in:CGRect(x:-radius,y:-radius,width:radius*2,height:radius*2))
    }
    func ring(_ r:CGFloat,_ width:CGFloat,_ hex:Int,_ alpha:CGFloat){
        cg.setLineWidth(width);cg.setStrokeColor(color(hex,alpha).cgColor)
        cg.strokeEllipse(in:CGRect(x:-r,y:-r,width:r*2,height:r*2))
    }
    fill(0x111218);cg.fill(CGRect(x:0,y:0,width:w,height:h))
    for y in stride(from:0,to:h,by:14){
        for x in stride(from:1180+(y%28 == 0 ? 7:0),to:w,by:14){
            let strength=max(0,CGFloat(x-1180)/740-CGFloat(y)/2700)
            let r=3.3*strength
            fill(0xc7cce3,0.13*strength)
            cg.fillEllipse(in:CGRect(x:CGFloat(x)-r,y:CGFloat(y)-r,width:r*2,height:r*2))
        }
    }
    cg.saveGState()
    cg.translateBy(x:1710,y:147)
    disc(462,0x0b0d11)
    ring(457,6,0xb1b0be,0.16)
    for i in 0..<37 {ring(CGFloat(442-7*i),i%6==0 ? 3:1.6,0xaaa9bc,i%6==0 ? 0.13:0.07)}
    ring(431,1,0xf3f0dd,0.12)
    ring(177,5,0x936355,0.3)
    disc(165,0x3d211e);disc(150,0x271c1d)
    ring(142,2,0xff653f,0.13);ring(101,6,0xff653f,0.13)
    disc(86,0x41221d);disc(38,0x141419);disc(17,0x464730)
    cg.rotate(by:.pi/7)
    for x in [-245,245] {
        for i in 0...4 {
            fill(0xdee8fe,0.025)
            cg.move(to:.zero)
            let angle=CGFloat(i)*0.065
            for angle in [angle,angle+0.045] {
                cg.addLine(to:CGPoint(x:cos(angle)*CGFloat(x)*1.82,y:sin(angle)*CGFloat(x)*1.82))
            }
            cg.closePath();cg.fillPath()
        }
    }
    cg.restoreGState()
    // Offset label perforations echo the record jacket along the bottom edge.
    for index in 0..<9 {
        let x=CGFloat(1164+index*24)
        fill(index>5 ? 0xd4ef41:0xa2a2af,index>5 ? 0.17:0.085)
        cg.move(to:.init(x:x,y:0));cg.addLine(to:.init(x:x+11,y:0))
        cg.addLine(to:.init(x:x+23,y:19));cg.addLine(to:.init(x:x+12,y:19));cg.closePath();cg.fillPath()
    }
    guard let png=bitmap.representation(using:.png,properties:[:]) else{throw Failure("PNG encoding failed")}
    return png
}
func styled(_ base:Row,name:String,image:URL?)throws->Row{
    var result=base
    result["type"]=settings;result["name"]=name
    if result["ProfileCurrentVersion"]==nil {result["ProfileCurrentVersion"]=2.07}
    if result["Font"]==nil {result["Font"]=try archive(NSFont.monospacedSystemFont(ofSize:11,weight:.regular))}
    let palette=[
        "Background":0x111218,"Text":0xfff6df,"TextBold":0xe1fa55,"Cursor":0xdbff35,"Selection":0x505635,
        "ANSIBlack":0x545562,"ANSIRed":0xff8063,"ANSIGreen":0xc6f554,"ANSIYellow":0xffc364,
        "ANSIBlue":0x80baff,"ANSIMagenta":0xf79bd1,"ANSICyan":0x70e6d5,"ANSIWhite":0xf2e9db,
        "ANSIBrightBlack":0x9595a2,"ANSIBrightRed":0xffa58a,"ANSIBrightGreen":0xe1ff78,
        "ANSIBrightYellow":0xffdf81,"ANSIBrightBlue":0xb1cfff,"ANSIBrightMagenta":0xffbfe7,
        "ANSIBrightCyan":0x9bf8ef,"ANSIBrightWhite":0xfff9ec
    ]
    for (key,rgb) in palette { result[key+"Color"]=try archive(color(rgb)) }
    result["CursorType"]=0;result["BackgroundBlur"]=0.0
    result["DisableANSIColor"]=false;result["UseBrightBold"]=true
    result["BackgroundImagePath"]=nil;result["BackgroundImageBookmark"]=nil
    if let url=image {result["BackgroundImageBookmark"]=try url.bookmarkData()}
    return result
}

struct Store {
    let folder:URL
    let fixture:URL?
    var journal:URL {folder.appendingPathComponent("Before.plist")}
    var background:URL {folder.appendingPathComponent("Vinyl.png")}
    func load()throws->Row {
        if let fixture {return try read(fixture)}
        try require(CFPreferencesSynchronize(domain,user,host),"Cannot read Terminal preferences")
        var row=Row()
        for k in selectors+[settings] {row[k]=CFPreferencesCopyValue(k as CFString,domain,user,host)}
        return row
    }
    func save(_ after:Row,previous:Row)throws {
        try require(same(try load(),previous),"Terminal changed its preferences. Retry after saving your work.")
        if let fixture {try plist(after).write(to:fixture,options:.atomic)}
        else {
            let absent=(selectors+[settings]).filter{after[$0]==nil}
            CFPreferencesSetMultiple(after as CFDictionary,absent as CFArray,domain,user,host)
        }
        try require(same(try load(),after),"Terminal did not save the requested settings")
    }
    func apply()throws {
        try fm.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let before=try load()
        if fm.fileExists(atPath:journal.path) {
            let previous=try read(journal)
            guard let added=previous["added"] as? Profiles, let current=before[settings] as? Profiles,
                  let choices=previous["selected"] as? [String:String],
                  choices.allSatisfy({before[$0.key] as? String == $0.value}),
                  added.allSatisfy({same(current[$0.key] ?? [:],$0.value)}) else{
                throw Failure("A backup exists and Terminal settings have changed. Use restore before reapplying.")
            }
            print("Already installed");return
        }
        var after=before
        let original=before[settings] as? Profiles ?? [:]
        var profiles=original, added=Profiles(), selected=[String:String](), source=[String:String]()
        let png=try vinyl()
        if fm.fileExists(atPath:background.path) {
            try require(try Data(contentsOf:background)==png,"Background already exists with different contents")
        } else {try png.write(to:background,options:.withoutOverwriting)}
        for key in selectors {
            let base=(before[key] as? String) ?? (before[defaultsKey] as? String) ?? "Basic"
            if let chosen=source[base] {selected[key]=chosen;after[key]=chosen;continue}
            let name=source.isEmpty ? profileName:profileName+" · 启动"
            try require(original[name]==nil,"There is already a Terminal profile named "+name)
            try require(original[base] != nil || original.isEmpty,"Cannot locate current profile")
            let profile=try styled(original[base] ?? [:],name:name,image:background)
            profiles[name]=profile;added[name]=profile;selected[key]=name;after[key]=name;source[base]=name
        }
        after[settings]=profiles
        let old=before.filter{selectors.contains($0.key)}
        let snapshot:Row=["old":old,"added":added,"selected":selected,"hadProfiles":before[settings] != nil,
                          "imageSHA":Data(SHA256.hash(data:png))]
        try plist(snapshot).write(to:journal,options:.withoutOverwriting)
        try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:journal.path)
        try save(after,previous:before)
        print("Installed",added.keys.sorted().joined(separator:", "),"·",original.count,"existing profiles preserved")
    }
    func restore()throws {
        let backup=try read(journal), before=try load()
        guard let added=backup["added"] as? Profiles,let old=backup["old"] as? Row,
              let selected=backup["selected"] as? [String:String], let prior=backup["hadProfiles"] as? Bool
        else {throw Failure("Invalid backup")}
        var after=before,profiles=before[settings] as? Profiles ?? [:]
        for key in selectors where before[key] as? String==selected[key] {
            if let name=old[key] as? String,profiles[name]==nil {throw Failure("Original profile is missing")}
            after[key]=old[key]
        }
        for (name,copy) in added {
            if let current=profiles[name],same(current,copy) {profiles[name]=nil}
            else if profiles[name] != nil {print("Keeping modified profile",name)}
        }
        after[settings]=prior || !profiles.isEmpty ? profiles:nil
        try save(after,previous:before)
        let bookmarkKey="BackgroundImageBookmark"
        if !profiles.values.contains(where:{p in
            guard let data=p[bookmarkKey] as? Data else{return false}
            var stale=false
            guard let url=try? URL(resolvingBookmarkData:data,options:[.withoutUI,.withoutMounting],bookmarkDataIsStale:&stale) else{return true}
            return url.standardizedFileURL == background.standardizedFileURL
        }),
                let bytes=try? Data(contentsOf:background),
                Data(SHA256.hash(data:bytes))==backup["imageSHA"] as? Data {try fm.removeItem(at:background)}
        try fm.removeItem(at:journal)
        print("Restored original preferences where unchanged")
    }
}
func test()throws{
    let tmp=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at:tmp,withIntermediateDirectories:true)
    defer{try? fm.removeItem(at:tmp)}
    let file=tmp.appendingPathComponent("test.plist")
    let s=Store(folder:tmp,fixture:file)
    let original:Row=[defaultsKey:"A",startupKey:"B",settings:["A":["name":"A","CommandString":"private","Font":Data([1,2])],"B":["name":"B"]]]
    try plist(original).write(to:file)
    try s.apply();try s.apply()
    let result=try s.load()
    let installed=(result[settings] as! Profiles)[profileName]!
    try require(installed["CommandString"] as? String=="private" && installed["Font"] as? Data==Data([1,2]),"Lost preferences")
    for (k,v) in installed where k.hasSuffix("Color") && k != "DisableANSIColor" {
        try require(try NSKeyedUnarchiver.unarchivedObject(ofClass:NSColor.self,from:v as! Data) != nil,"Invalid color")
    }
    var stale=false
    let image=try URL(resolvingBookmarkData:installed["BackgroundImageBookmark"] as! Data,bookmarkDataIsStale:&stale)
    try require(!stale && NSImage(contentsOf:image) != nil,"Invalid bookmark")
    try s.restore();try require(same(try s.load(),original),"Round trip failed")
    try s.apply()
    var edit=try s.load();var all=edit[settings] as! Profiles
    all[profileName]?["columnCount"]=100;edit[settings]=all;edit[defaultsKey]="B"
    try plist(edit).write(to:file);try s.restore()
    let retained=try s.load()
    try require(retained[defaultsKey] as? String=="B" && (retained[settings] as? Profiles)?[profileName]?["columnCount"] as? Int==100,"Lost user edit")
    print("PASS · profiles, ANSI colors, background, restore and user edits")
}
do {
    let s=Store(folder:support,fixture:nil)
    let args=Array(CommandLine.arguments.dropFirst())
    switch args.first {
    case "test":try test()
    case "apply":try s.apply()
    case "restore":try s.restore()
    case "export" where args.count==2:
        let url=URL(fileURLWithPath:args[1],isDirectory:true)
        try require(!fm.fileExists(atPath:url.path),"Choose an unused directory")
        try fm.createDirectory(at:url,withIntermediateDirectories:true)
        let record=url.appendingPathComponent("Vinyl.png")
        try vinyl().write(to:record,options:.withoutOverwriting)
        let d=try styled([:],name:profileName,image:record)
        try plist(d).write(to:url.appendingPathComponent(profileName+".terminal"),options:.withoutOverwriting)
    default:throw Failure("swift terminal.swift test | apply | restore | export NEW_FOLDER")
    }
} catch {
    FileHandle.standardError.write(Data((String(describing:error)+"\n").utf8));exit(1)
}
