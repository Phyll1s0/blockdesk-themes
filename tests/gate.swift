import Foundation
import MetalKit

// Pure event sequences and off-screen textures. Never send a system
// notification, request a permission, lock the screen or read the live poster.
func testGate()throws{
    typealias L=GateLatch
    var latch=L()
    let valid=["kCGSessionLoginDoneKey":true,"kCGSSessionOnConsoleKey":true]
    precondition(GateSession.state(nil) == .unknown)
    precondition(GateSession.state(["kCGSessionLoginDoneKey":true]) == .unknown)
    precondition(GateSession.state(valid) == .desktop)
    let invalid:[String:Any]=["kCGSessionLoginDoneKey":true,"kCGSSessionOnConsoleKey":true,"CGSSessionScreenIsLocked":"?"]
    precondition(GateSession.state(invalid) == .unknown)
    precondition(GateSession.state(["CGSSessionScreenIsLocked":true]) == .locked)
    precondition(!latch.observe(L.unlock,session:.desktop,enabled:true))
    precondition(!latch.observe(L.lock,session:.desktop,enabled:true))
    precondition(!latch.observe(L.unlock,session:.desktop,enabled:true))
    for (start,end,system,expected) in [(false,true,GateSession.desktop,false),(true,false,.desktop,false),
                                         (true,true,.locked,false),(true,true,.unknown,false),(true,true,.desktop,true)]{
        precondition(!latch.observe(L.lock,session:.locked,enabled:start))
        precondition(!latch.observe(NSWorkspace.screensDidWakeNotification,session:.desktop,enabled:true))
        precondition(latch.observe(L.unlock,session:system,enabled:end)==expected)
        precondition(!latch.observe(L.unlock,session:.desktop,enabled:end))
        precondition(!latch.armed)
    }
    for mode in InventoryArrival.allCases{
        var inv = GateLatch()
        precondition(mode.loginEnabled == (mode == .both || mode == .login))
        precondition(!inv.observe(L.unlock,session:.desktop,enabled:mode.unlockEnabled))
        precondition(!inv.observe(L.lock,session:.locked,enabled:mode.unlockEnabled))
        precondition(inv.observe(L.unlock,session:.desktop,enabled:mode.unlockEnabled) == (mode == .both || mode == .unlock))
        precondition(!inv.observe(L.unlock,session:.desktop,enabled:mode.unlockEnabled))
    }
    let key=UUID().uuidString
    func index(_ id:String,_ kind:String)throws->[String:Any]{
        let config=try PropertyListSerialization.data(fromPropertyList:["assetID":id],format:.binary,options:0)
        let row:[String:Any]=["Provider":"com.apple.wallpaper.choice.aerials","Configuration":config]
        let group:[String:Any]=["Type":kind,kind=="linked" ? "Linked":"Desktop":["Content":["Choices":[row]]]]
        return ["AllSpacesAndDisplays":group]
    }
    for kind in ["individual","linked"]{
        var accepted=try index(key,kind)
        precondition(GatePoster.selected(accepted)==key)
        accepted["Spaces"]=["one":1]
        precondition(GatePoster.selected(accepted)==nil)
    }
    for id in ["/tmp/another.png","..","http://example.invalid/",key.lowercased()]{
        let unsafe=try index(id,"individual")
        precondition(GatePoster.selected(unsafe)==nil)
    }
    print("PASS · verified session, paired unlock only, duplicate suppression and bounded poster selection")
    guard MTLCreateSystemDefaultDevice() != nil else{
        print("SKIP · Metal unavailable")
        return
    }
    guard let renderer=GateRenderer() else{fatalError("Gate shader failed to build")}
    let w=320,h=180
    let cfg=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
    cfg.usage=[.renderTarget,.shaderRead];cfg.storageMode = .shared
    let texture=renderer.device.makeTexture(descriptor:cfg)!
    let poster=renderer.device.makeTexture(descriptor:cfg)!
    let area=MTLRegionMake2D(0,0,w,h)
    var sky=[UInt8](repeating:120,count:w*h*4)
    poster.replace(region:area,mipmapLevel:0,withBytes:&sky,bytesPerRow:w*4)
    func sample(_ t:Double,withPoster:Bool=false)->[UInt8]{
        precondition(renderer.draw(texture,t,poster:withPoster ? poster:nil))
        var pixels=[UInt8](repeating:0,count:w*h*4)
        texture.getBytes(&pixels,bytesPerRow:w*4,from:area,mipmapLevel:0)
        for n in stride(from:0,to:pixels.count,by:4){
            precondition(max(pixels[n],pixels[n+1],pixels[n+2])<=pixels[n+3])
            if pixels[n+3]>200{
                precondition(pixels[n]>0 || pixels[n+1]>0 || pixels[n+2]>0,"Invalid black pixel in the aperture")
            }
        }
        return pixels
    }
    let middle=(h/2*w+w/2)*4
    for mode in [false,true]{
        precondition(sample(0,withPoster:mode).allSatisfy{$0==0})
        precondition(sample(1,withPoster:mode).allSatisfy{$0==0})
        precondition(sample(0.25,withPoster:mode)[middle+3]==255)
        precondition(sample(0.84,withPoster:mode)[middle+3]==0)
    }
    let inside=sample(0.25,withPoster:true)
    precondition(inside[3]==255 && inside[0]>30)
    for t in stride(from:0.1,to:1,by:0.024){_ = sample(t)}
    print("PASS · Metal frames, clipping, opacity, transparent ends and reveal with or without a wallpaper")
}

func testGallery()throws{
    let id=UUID().uuidString
    let item=["id":id,"name":"Sky","thumbnail":"untrusted"]
    var calls=[[String]](),isLoaded=true,selected:String?=id
    func execute(_ args:[String])throws->Data{
        calls.append(args)
        if args[1]=="add"{return try JSONSerialization.data(withJSONObject:["selected":id])}
        var data:[String:Any]=["items":[item],"idle":"Sky","loaded":isLoaded]
        data["active"]=selected
        return try JSONSerialization.data(withJSONObject:data)
    }
    let added=try LockGallery.perform(["add","--saver","key"],execute:execute)
    precondition(added.current?.id==id && added.current?.image==nil)
    precondition(calls==[["wallpaper","add","--saver","key"],["wallpaper","status"]])
    StudioTests.reject{_ = try LockGallery.perform(["select","wrong"],execute:execute)}
    StudioTests.reject{_ = try LockGallery.perform(["restore"],execute:execute)}
    selected="unrelated"
    StudioTests.reject{_ = try LockGallery.perform(["add","--saver","key"],execute:execute)}
    selected=id
    isLoaded=false
    StudioTests.reject{_ = try LockGallery.perform(["select",id],execute:execute)}
    StudioTests.reject{_ = try LockGallery.perform(["add","--saver","key"],execute:execute)}
    selected=nil
    let restored=try LockGallery.perform(["restore"],execute:execute)
    precondition(restored.current==nil)
    print("PASS · wallpaper actions verify the player and selection, untrusted poster and failed restore rejected")
}
