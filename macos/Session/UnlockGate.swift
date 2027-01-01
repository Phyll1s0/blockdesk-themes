import AppKit
import MetalKit
import ImageIO

// A small analytic scene. A ray intersects the stone portal and the two
// separately hinged doors. The framebuffer carries premultiplied alpha.
// No pixels are read from the display or the window beneath this one.
private let gateMetal = #"""
#include <metal_stdlib>
using namespace metal;
struct Varying {float4 pos [[position]];};
vertex Varying gate_vertex(uint i [[vertex_id]]) {
    float2 p=float2((i<<1u)&2u,i&2u);
    return {float4(p*2.0-1.0,0.,1.)};
}
constant float3 gold=float3(1.,.77,.40);
constant float3 ivory=float3(1.,.962,.807);
constant float3 sky=float3(.39,.845,1.);
constant float3 ink=float3(.018,.064,.171);
float sat(float a){return clamp(a,0.f,1.f);}
float inside(float d,float aa){return 1.-smoothstep(-aa,aa,d);}
float line(float d,float w,float aa){return inside(abs(d)-w,aa);}
float box(float2 p,float2 halfSize){
    float2 q=abs(p)-halfSize;
    return min(max(q.x,q.y),0.f)+length(max(q,0.f));
}
float tri(float2 p,float aspect){return abs(p.x)+aspect*abs(p.y);}
float flare(float2 p){
    float2 q=abs(p);
    return exp(-length(q)*5.) + .8*exp(-min(q.x,q.y)*100.-max(q.x,q.y)*2.5);
}
float hash(float2 p){return fract(sin(dot(p,float2(185.13,63.14)))*4824.14);}
float arch(float2 p){
    float x=abs(p.x);
    return max(x-.515,max(-1.-p.y, p.y-1.04+.35*x+.4*x*x));
}
float ring(float2 p,float r,float width,float aa){return line(length(p)-r,width,aa);}
float3 moulding(float d,float3 base,float aa){
    float3 c=base*(.61+.23*cos(153.*d)+.16*sin(311.*d));
    c=mix(c,gold*.93,line(d-.098,.012,aa));
    c=mix(c,ivory,line(d-.103,.003,aa));
    c=mix(c,ivory,line(d-.018,.009,aa));
    c+=sky*.65*line(d-.049,.003,aa);
    return c;
}
float3 doorSurface(float2 p,float angle,float onset,float aa){
    float x=p.x;
    float y=p.y;
    float k=arch(p);
    float3 base=mix(float3(.035,.125,.252),float3(.20,.45,.62),sat(.55+.47*y));
    base+=float3(.05,.07,.08)*cos(21.*y+15.*x);
    base+=.037*float3(.4,.88,1.)*sin(60.*x+4.*sin(y*6.));
    float panel=max(k+.075,.065-x);
    float edge=line(panel,.009,aa)+.65*line(panel+.035,.0025,aa);
    float3 tint=base*(.65+.25*cos(x*33.));
    tint=mix(tint,ink*.6,inside(panel,aa)*.34);
    tint+=.25*sky*exp(-5.*length(p));
    float2 q=p-float2(0,.049);
    float r=length(q);
    float theta=atan2(q.y,q.x);
    float diamond=tri(q,.54)-.352;
    float inlaid=tri(q,.435)-.316;
    float star=min(tri(q,.18)-.084,tri(q.yx,.36)-.126);
    float2 rot=float2(q.x+q.y,q.x-q.y)*.7071;
    star=min(star, min(tri(rot,.22),tri(rot.yx,.22))-.042);
    float lattice=line(inlaid,.004,aa)+line(diamond,.006,aa)+line(inlaid+.035,.0023,aa);
    lattice+=ring(q,.255,.005,aa)+ring(q,.271,.002,aa);
    lattice+=line(fract(theta*6.3662+.5)-.5,.04,aa)*line(r-.264,.01,aa);
    lattice+=line(tri(q-float2(0.,.745),.65)-.078,.006,aa);
    lattice+=line(tri(q+float2(0.,.815),.62)-.068,.006,aa);
    lattice+=line(abs(x-.337)+.39*abs(abs(y)-.562)-.053,.005,aa);
    float3 metal=mix(float3(.53,.32,.18),ivory,sat(.52+.55*sin(y*7.+x*5.)));
    tint=mix(tint,metal,sat(edge+lattice));
    tint+=sky*.3*exp(-abs(diamond)*110.);
    tint=mix(tint,ivory,inside(star,aa));
    tint+=gold*exp(-r*9.)*(.42+.42*onset);
    tint+=sky*(.15+.6*onset)*ring(q,.196,.004,aa);
    tint=mix(tint,metal,line(x-.019,.012,aa));
    tint+=ivory*exp(-62.*x)*(.23+.60*onset);
    tint+=.65*sky*exp(-abs(k+.021)*73.);
    return tint*(1.-.29*sin(angle)) + .09*sky*sin(angle);
}
float3 particles(float2 uv,float t) {
    float3 c=0.;
    for(int i=0;i<3;i++){
        float z=float(i)+1.;
        float2 pos=uv*(10.+z*4.)/(1.+1.6*t*t)-float2(.27*z,t*(1.7+.23*z));
        float2 g=floor(pos);
        float rand=hash(g+13.*z);
        float2 p=fract(pos)-(.23+.54*float2(rand,hash(g+5.*z)));
        float brightness=pow(sat(.49+.51*cos(rand*32.+t*7.)),4.);
        c+=mix(gold,sky,rand)*flare(p*3.5)*brightness*step(.61,rand);
    }
    return c;
}
// An original channel ident. Color bars, pixel segments and the shutter are
// generated from coordinates alone, never from the user's screen or a file.
float segmentDigit(float2 p,int digit,float aa){
    const int bits[10]={63,6,91,79,102,109,125,7,127,111};
    int mask=bits[clamp(digit,0,9)];
    float2 d[7]={float2(0,-2),float2(1,-1),float2(1,1),float2(0,2),
                 float2(-1,1),float2(-1,-1),float2(0)};
    float v=0.;
    for(int i=0;i<7;i++){
        if((mask & (1<<i))==0)continue;
        float2 q=abs(p-d[i]);
        if(i==1 || i==2 || i==4 || i==5)q=q.yx;
        float sd=max(max(q.y-.20,q.x-.97),q.x+q.y-1.025);
        v=max(v,inside(sd,aa));
    }
    return v;
}
float4 signalCard(float2 px,float2 size,float t,int channel){
    float2 uv=(px-0.5*size)/min(size.x,size.y);
    float aa=1.25/min(size.x,size.y);
    float2 p=uv*(1.+.06*dot(uv,uv));
    float3 dark=float3(.036,.038,.043),warm=float3(.96,.98,.071);
    float3 ice=float3(.12,.90,1.),fire=float3(1.,.29,.115);
    float wake=smoothstep(.018,.246,t);
    float key=smoothstep(.195,.37,t);
    float2 q=p;
    float y=abs(p.y);
    float shift=(1.-smoothstep(.156,.408,t))*.052;
    q.x+=shift*sign(sin(q.y*48.+floor(t*52.)));
    float2 grid=abs(fract((q+.025)*20.)-.5);
    float3 c=dark+float3(.021)*step(min(grid.x,grid.y),.016);
    // On-air bars and an alignment reticle above and below the readout.
    float radius=length(q);
    float divisions=atan2(q.y,q.x)*9.549297;
    float major=step(abs(fract(divisions/5.+.5)-.5),.022);
    float tick=step(abs(fract(divisions+.5)-.5),.058);
    c+=float3(.17)*line(radius-.337,.001,aa);
    c+=mix(float3(.26),warm*.76,major)*tick*line(radius-.354,.008+major*.007,aa);
    c+=ice*line(radius-.316,.001,aa)*step(.57,cos(atan2(q.y,q.x)*2.+t*4.));
    float2 s=abs(q);
    c=mix(c,float3(.92),line(s.x-.44,.0014,aa)*inside(s.y-.112,aa));
    c=mix(c,float3(.92),line(s.y,.0014,aa)*line(s.x-.44,.022,aa));
    int i=clamp(int((q.x+.196)/.056),0,6);
    float3 bars[7]={float3(.98),warm,ice,float3(.25,.9,.40),float3(.85,.24,.67),fire,float3(.2,.32,.95)};
    float b=inside(box(float2(q.x,y-.236),float2(.196,.027)),aa);
    c=mix(c,bars[i],b);
    float2 card=q*float2(1.,1.+.05*(1.-key));
    card.x+=.215*card.y;
    float panel=box(card,float2(.243,.159))-.013;
    c=mix(c,warm,inside(panel,aa));
    c=mix(c,dark,line(panel+.010,.002,aa));
    float stripe=step(.5,fract((card.x+.5*q.y)*33.));
    c=mix(c,dark,inside(box(float2(abs(card.x)-.193,card.y),float2(.018,.106)),aa)*stripe);
    float unit=.050+.007*key;
    float2 d=card/unit;
    float crawl=(1.-key)*5.;
    d.y+=crawl;
    float a=segmentDigit(d+float2(1.55,0),channel/10,aa/unit);
    float v=segmentDigit(d-float2(1.55,0),channel%10,aa/unit);
    c=mix(c,dark,max(a,v)*inside(abs(card.y)-.14,aa));
    c=mix(c,fire,inside(box(float2(s.x-.354,q.y+.13),float2(.028,.009)),aa));
    c=mix(c,ice,inside(box(float2(s.x-.354,q.y-.13),float2(.028,.009)),aa));
    float sweep=abs(p.y-(t-.49)*1.6);
    c+=float3(.038)*exp(-sweep*50.);
    c*=.96+.04*cos(px.y*2.0944);
    float band=inside(y-wake*.88,aa);
    float glow=.5*exp(-y*155.)*(1.-wake);
    c=mix(dark,c,band)+glow*warm;
    // Open the shutter into the already composed desktop. Return premultiplied alpha.
    float opening=smoothstep(.696,.986,t);
    float shutter=abs(uv.y+.14*uv.x)/(.5+.07*size.x/size.y)*min(size.x/size.y,1.);
    float border=shutter-mix(-.08,1.2,opening);
    c=mix(c,warm,line(border-.026,.018,aa));
    float alpha=smoothstep(0.,.005,border)*(1.-smoothstep(.915,.998,t));
    return float4(saturate(c)*alpha,alpha);
}
fragment float4 gate_fragment(Varying in [[stage_in]],constant float4& params [[buffer(0)]],
                              constant int& channel [[buffer(1)]], texture2d<float> poster [[texture(0)]]){
    float t=params.z;
    if(channel>=0){return signalCard(in.pos.xy,params.xy,t,channel);}
    // A video replaces the whole illustration. Preserve its proportions,
    // crop about its centre, and fade directly back to the desktop.
    if(params.w<0.){
        constexpr sampler videoSampler(coord::normalized,address::clamp_to_edge,filter::linear);
        float ratio=(params.x/params.y)/(-params.w);
        float2 q=(in.pos.xy/params.xy-.5)*min(float2(1.),float2(ratio,1./ratio))+.5;
        // Enter fully opaque. A fade from transparent would expose the
        // desktop during the first 3.5% of every unlock clip.
        float opacity=1.-smoothstep(.875,1.,t);
        return float4(poster.sample(videoSampler,q).rgb,1.)*opacity;
    }
    float life=smoothstep(0.,.07,t)*(1.-smoothstep(.773,.986,t));
    float2 uv=(in.pos.xy-.5*params.xy)/params.y;
    uv.y=-uv.y;
    float ascent=smoothstep(.015,.245,t);
    float open=smoothstep(.235,.711,t);
    float angle=1.545*open;
    float zoom=smoothstep(.3,1.,t);
    float depth=max(.01,5.1-1.34*ascent-3.94*zoom);
    float2 ray=float2(abs(uv.x),uv.y)/1.17;
    float2 p=depth*ray;
    p.y+=.085*(1.-ascent);
    float x=p.x,y=p.y;
    float aa=clamp(depth/(params.y*1.17),.0001f,.009f);
    float d=arch(p);
    float base=box(p-float2(.6,-.966),float2(.146,.073));
    float pillar=box(p-float2(.606,-.136),float2(.065,.775));
    float cap=tri(p-float2(.601,.666),.72)-.105;
    float crest=tri(p-float2(0,1.087),.69)-.111;
    float stone=min(min(base,pillar),min(crest,cap));
    float shell=min(max(d-.132,-d),stone);
    float over=inside(shell,aa);
    float cut=inside(d,aa);
    float3 marble=mix(float3(.37,.456,.628),float3(.985,.898,.712),sat((y+1.5)*.39));
    float3 frame=moulding(d,marble,aa);
    float stripe=abs(x-.606);
    float3 posts=marble*(.77+.18*cos(109.*stripe)+.13*cos(297.*stripe));
    posts=mix(posts,gold,line(stripe-.048,.006,aa));
    posts=mix(posts,ivory,line(stripe-.041,.002,aa));
    posts+=.37*sky*line(stripe,.005,aa);
    frame=mix(frame,posts,inside(pillar,aa));
    frame=mix(frame,moulding(-base,marble,aa),inside(base,aa));
    float jewel=min(cap,crest);
    frame=mix(frame,mix(ink,sky,sat(-jewel*10.)),inside(jewel,aa));
    frame=mix(frame,gold,line(jewel+.012,.012,aa));
    frame+=ivory*exp(-abs(jewel+.08)*65.);
    frame+=.75*gold*line(shell+.004,.004,aa);
    frame+=.42*sky*exp(-abs(d)*22.);

    // Intersect the rotated planes, measured in local space from each hinge.
    float along=(.515-x)/max(.002,cos(angle)+ray.x*sin(angle));
    float z=depth+along*sin(angle);
    float2 leaf=float2(.515-along,ray.y*z+.085*(1.-ascent));
    float leafMask=inside(max(max(-leaf.x,-along),arch(leaf)),aa)*cut;
    float pulse=smoothstep(.125,.285,t)*(1.-smoothstep(.27,.51,t));
    // The open aperture extends behind the hinged planes. Avoid evaluating
    // unbounded highlights on the invisible side of the door (Inf * 0).
    float3 panel=doorSurface(clamp(leaf,float2(0.,-1.1),float2(.52,1.1)),angle,pulse,aa);
    float3 interior=mix(float3(.24,.63,.85),float3(.66,.84,.90),sat(.82-.88*length(uv)));
    float3 color=mix(interior,panel,leafMask);
    color=mix(color,frame,over);
    float solid=sat(cut+over);
    float beam=exp(-abs(leaf.x)*29.)*cut*(.2+open);
    float reveal=smoothstep(-.09,.1,2.7*ascent-1.22-y);
    float dissolve=smoothstep(.455,.821,t);
    float opening=(1.-leafMask)*(1.-over);
    float dist=length(uv*float2(1.48,.93));
    float3 light=sky*.09*exp(-max(d,0.)*4.);
    light+=gold*.78*exp(-abs(2.7*ascent-1.22-y)*30.)*solid;
    light+=ivory*flare((p-float2(0,.05))*1.9)*pulse*.58;
    light+=gold*flare((p-float2(.601,.667))*3.)*.6*ascent;
    light+=sky*beam*.62;
    float haloAngle=atan2(uv.y,abs(uv.x));
    float rays=.74+.14*sin(21.*haloAngle+.5)+.12*cos(33.*haloAngle-1.);
    light+=ivory*rays*exp(-4.3*dist)*smoothstep(.22,.56,t)*(.32+.11*opening);
    float orbit=ring(p,.87+.54*ascent,.0025,aa)+ring(p,.92+.54*ascent,.0015,aa);
    light+=gold*orbit*.45*ascent*(1.-solid);
    light+=particles(uv,t)*(.42+.66*open);
    float alpha=solid*reveal*(1.-opening*(.11+.89*dissolve))+.27*(1.-solid)*(1.-.62*open);
    alpha=sat(alpha);
    float3 premul=mix(ink,color,solid)*alpha + light*(1.-dissolve);
    float power=max(max(premul.x,premul.y),premul.z);
    // Soft highlight roll-off; every RGB channel is bounded by alpha.
    float peak=min(power,.78+.22*(1.-exp(-max(0.f,power-.78)*4.)));
    premul*=peak/max(.00001f,power);
    float4 result=float4(saturate(premul),sat(max(alpha,peak)))*life;
    // Reuse only the local thumbnail of the selected ScenePack aerial.
    // Reveal the user's real windows through the portal. The rest of the
    // background recedes with the frame as the camera passes through.
    if(params.w>0.){
        constexpr sampler s(coord::normalized,address::clamp_to_edge,filter::linear);
        float2 uv2=in.pos.xy/params.xy-.5;
        float ratio=(params.x/params.y)/params.w;
        uv2*=min(float2(1.),float2(ratio,1./ratio))/(1.+.022*ascent+.10*zoom);
        float3 bg=poster.sample(s,uv2+.5).rgb;
        float cover=smoothstep(0.,.037,t)*(1.-smoothstep(.625,.925,t));
        cover*=1.-cut*opening*dissolve;
        result+=float4(bg,1.)*cover*(1.-result.a);
    }
    return result;
}
"""#

/// Shared by the desktop transition and its in-app preview.
final class GateRenderer {
    let device:MTLDevice
    private let stub:MTLTexture
    private let pipeline:MTLRenderPipelineState
    private let queue:MTLCommandQueue
    init?(){
        guard let d=MTLCreateSystemDefaultDevice(),let q=d.makeCommandQueue() else{return nil}
        let blank=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:1,height:1,mipmapped:false)
        guard let stub=d.makeTexture(descriptor:blank) else{return nil}
        self.stub=stub
        device=d;queue=q
        do{
            let library=try d.makeLibrary(source:gateMetal,options:nil)
            let config=MTLRenderPipelineDescriptor()
            config.vertexFunction=library.makeFunction(name:"gate_vertex")
            config.fragmentFunction=library.makeFunction(name:"gate_fragment")
            config.colorAttachments[0].pixelFormat = .bgra8Unorm
            pipeline=try d.makeRenderPipelineState(descriptor:config)
        }catch{NSLog("Gate renderer: %@",error.localizedDescription);return nil}
    }
    @discardableResult
    func draw(_ texture:MTLTexture,_ t:Double,poster:MTLTexture?=nil,frame:GateFilm.Frame?=nil,
              tuner:GateTuner?=nil,drawable:CAMetalDrawable?=nil)->Bool{
        let pass=MTLRenderPassDescriptor()
        let target=pass.colorAttachments[0]!
        target.texture=texture;target.loadAction = .dontCare;target.storeAction = .store
        guard let cmd=queue.makeCommandBuffer(),let enc=cmd.makeRenderCommandEncoder(descriptor:pass) else{return false}
        enc.setRenderPipelineState(pipeline)
        let picture=frame?.texture ?? poster
        let ratio=(picture.map{Float($0.width)/Float($0.height)} ?? 0)*(frame==nil ? 1 : -1)
        enc.setFragmentTexture(picture ?? stub,index:0)
        var data=SIMD4<Float>(Float(texture.width),Float(texture.height),Float(t),ratio)
        enc.setFragmentBytes(&data,length:MemoryLayout.size(ofValue:data),index:0)
        var channel=Int32(tuner?.channel ?? -1)
        enc.setFragmentBytes(&channel,length:MemoryLayout.size(ofValue:channel),index:1)
        enc.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        enc.endEncoding()
        if let drawable{cmd.present(drawable)}
        if let frame{cmd.addCompletedHandler{_ in withExtendedLifetime(frame){}}}
        cmd.commit()
        if drawable==nil{cmd.waitUntilCompleted();return cmd.status == .completed}
        return true
    }
}

/// The thumbnail is a fixed path derived from the current OS selection. Never
/// follow a URL from an imported pack, a notification or a wallpaper manifest.
enum GatePoster {
    typealias Map=[String:Any]
    static func selected(_ index:Map)->String?{
        guard (index["Spaces"] as? Map ?? [:]).isEmpty,(index["Displays"] as? Map ?? [:]).isEmpty,
              let all=index["AllSpacesAndDisplays"] as? Map,let kind=all["Type"] as? String,
              ["individual","linked"].contains(kind),
              let block=all[kind=="individual" ? "Desktop":"Linked"] as? Map,
              let content=block["Content"] as? Map,
              let rows=content["Choices"] as? [Map],rows.count==1,
              rows[0]["Provider"] as? String=="com.apple.wallpaper.choice.aerials",
              let data=rows[0]["Configuration"] as? Data,
              let config=try? PropertyListSerialization.propertyList(from:data,format:nil) as? Map,
              let id=config["assetID"] as? String,UUID(uuidString:id)?.uuidString==id else{return nil}
        return id
    }

    private static func read(_ url:URL)->Data?{
        guard url.resolvingSymlinksInPath().path==url.path,
              let attrs=try? url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey]),
              attrs.isRegularFile==true,let size=attrs.fileSize,size>0,size<=8*1024*1024 else{return nil}
        return try? Data(contentsOf:url)
    }

    private static var root:URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/com.apple.wallpaper")
    }
    static func currentID()->String?{
        guard ProcessInfo.processInfo.operatingSystemVersion.majorVersion==27 else{return nil}
        guard let raw=read(root.appendingPathComponent("Store/Index.plist")),
              let index=try? PropertyListSerialization.propertyList(from:raw,format:nil) as? Map,
              let id=selected(index),
              let data=read(root.appendingPathComponent("aerials/manifest/entries.json")),
              let assets=(try? JSONSerialization.jsonObject(with:data) as? Map)?["assets"] as? [Map],
              assets.contains(where:{($0["id"] as? String)==id && ($0["previewImage"] as? String)=="https://scenepack.invalid/"+id+".png"})
        else{return nil}
        return id
    }
    static func current(device:MTLDevice)->MTLTexture?{
        guard let id=currentID(),
              let bytes=read(root.appendingPathComponent("aerials/thumbnails/"+id+".png")),
              let src=CGImageSourceCreateWithData(bytes as CFData,nil),
              let info=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
              let w=info[kCGImagePropertyPixelWidth] as? Int,let h=info[kCGImagePropertyPixelHeight] as? Int,
              (1...1920).contains(w),(1...1080).contains(h),
              let image=CGImageSourceCreateImageAtIndex(src,0,nil) else{return nil}
        return try? MTKTextureLoader(device:device).newTexture(cgImage:image,options:[.SRGB:false])
    }
}

enum GateSettings {
    static let key="UnlockGateEnabled"
    // Local switch. Enabled only by the manager or by applying the separately
    // selected entry component, never by opening or previewing a package.
    static var enabled:Bool {
        let domain="studio.scenepack.importer" as CFString
        _=CFPreferencesAppSynchronize(domain)
        return CFPreferencesCopyAppValue(key as CFString,domain) as? Bool == true
    }
}

/// Local policy. A theme, including a required v4 role, cannot opt the user in.
enum InventoryArrival:String, CaseIterable {
    case off, login, unlock, both
    static let key="InventoryArrivalV1"
    var loginEnabled:Bool{self == .both || self == .login}
    var unlockEnabled:Bool{self == .both || self == .unlock}
    var title:String{
        switch self{
        case .off:return "仅手动打开"
        case .login:return "仅登录后"
        case .unlock:return "仅解锁后"
        case .both:return "登录和解锁后"
        }
    }
    private static let domain="studio.scenepack.importer" as CFString
    static var current:Self{
        _=CFPreferencesAppSynchronize(domain)
        let raw=CFPreferencesCopyAppValue(key as CFString,domain) as? String
        return Self(rawValue:raw ?? "") ?? .off
    }
    func store()->Bool{
        CFPreferencesSetAppValue(Self.key as CFString,rawValue as CFString,Self.domain)
        return CFPreferencesAppSynchronize(Self.domain) && Self.current==self
    }
}

enum GateSession {
    case locked,desktop,unknown
    static func state(_ session:[String:Any]?)->Self{
        guard let session else{return .unknown}
        if let value=session["CGSSessionScreenIsLocked"]{
            guard let locked=value as? Bool else{return .unknown}
            if locked{return .locked}
        }
        guard session["kCGSSessionOnConsoleKey"] as? Bool == true,
              session["kCGSessionLoginDoneKey"] as? Bool == true else{return .unknown}
        return .desktop
    }
    static var current:Self{state(CGSessionCopyCurrentDictionary() as? [String:Any])}
}

/// Notifications are hints. Pair an observed lock with a verified return to
/// this user's desktop. Launch, wake and repeated unlocks cannot arm the effect.
struct LoginArrival {
    static func requested(_ event:NSAppleEventDescriptor?)->Bool {
        guard let event,event.eventID==AEEventID(kAEOpenApplication) else{return false}
        let flag=AEKeyword(keyAELaunchedAsLogInItem)
        return event.paramDescriptor(forKeyword:AEKeyword(keyAEPropData))?.enumCodeValue == flag ||
               event.paramDescriptor(forKeyword:flag)?.booleanValue == true
    }
    enum Action {case wait,play,skip}
    static func action(isLogin:Bool,allowed:Bool,session:GateSession,retries:Int)->Action{
        guard isLogin,allowed else{return .skip}
        switch session{
        case .desktop:return .play
        case .locked:return .skip
        case .unknown:return retries>0 ? .wait:.skip
        }
    }
}

struct GateLatch {
    static let lock=Notification.Name("com.apple.screenIsLocked")
    static let unlock=Notification.Name("com.apple.screenIsUnlocked")
    private(set) var armed=false
    mutating func observe(_ event:Notification.Name,session:GateSession,enabled:Bool)->Bool{
        if event==Self.lock{
            armed=enabled && session == .locked
            return false
        }
        guard event==Self.unlock else{return false}
        defer{armed=false}
        return armed && enabled && session == .desktop
    }
}

/// A bounded, local graphic. It never changes the stored personal movie.
struct GateTuner:Equatable {
    let channel:Int
    let duration:Double
    init?(channel:String,duration:Double){
        guard channel.utf8.count==2,channel.utf8.allSatisfy({(48...57).contains($0)}),
              let index=Int(channel),duration.isFinite,(0.5...1.8).contains(duration) else{return nil}
        self.channel=index;self.duration=duration
    }
}

// Use an ordinary, non-activating desktop panel only after the session check.
// Under the Metal view there can be an opaque copy of the first video frame.
// It stays put until Metal confirms presentation on this particular screen.
private final class GatePanel:NSPanel {
    override var canBecomeKey:Bool{false}
    override var canBecomeMain:Bool{false}
    let surface:MTKView
    private var cover:CALayer?

    init(screen:NSScreen,device:MTLDevice,opening:CGImage?,tuning:Bool){
        let bounds=screen.frame
        let area=NSRect(origin:.zero,size:bounds.size)
        surface=MTKView(frame:area,device:device)
        super.init(contentRect:bounds,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        isOpaque=false;backgroundColor = .clear;hasShadow=false
        hidesOnDeactivate=false;isReleasedWhenClosed=false
        level = .floating
        collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle,.stationary]
        ignoresMouseEvents=true;isExcludedFromWindowsMenu=true;animationBehavior = .none
        setAccessibilityElement(false)
        surface.isPaused=true
        surface.colorPixelFormat = .bgra8Unorm
        surface.clearColor=MTLClearColorMake(0,0,0,0)
        surface.layer?.isOpaque=false
        surface.preferredFramesPerSecond=60
        surface.autoResizeDrawable=false
        let scale=min(screen.backingScaleFactor,2560/max(bounds.width,bounds.height))
        surface.drawableSize=CGSize(width:round(bounds.width*scale),height:round(bounds.height*scale))
        let root=NSView(frame:area)
        root.wantsLayer=true
        if opening != nil || tuning {
            let layer=CALayer()
            if tuning {layer.backgroundColor=CGColor(gray:0.037,alpha:1)}
            layer.frame=area;layer.contentsGravity = .resizeAspectFill
            layer.masksToBounds=true;layer.contents=opening;layer.isOpaque=true
            root.layer?.addSublayer(layer)
            cover=layer
        }
        root.addSubview(surface)
        contentView=root
    }
    func clearCover(){
        guard let cover else{return}
        CATransaction.begin();CATransaction.setDisableActions(true)
        cover.removeFromSuperlayer()
        CATransaction.commit()
        self.cover=nil
    }
}

@MainActor final class GatePlayback:NSObject,MTKViewDelegate {
    static let shared=GatePlayback()
    static let duration=1.55
    private var renderer:GateRenderer?
    private var tuner:GateTuner?
    private(set) var lastChannel:Int?
    private var poster:MTLTexture?
    private var film:GateFilm?
    private var loading:Task<GateFilm?,Never>?
    private var source:URL?
    private var invalidSource=false
    private var waiting=false
    private var onFinish:((Bool)->Void)?
    private(set) var usedVideo:Bool?
    private var panels=[GatePanel]()
    // In-memory only. No lock timestamps, screen data or account identifiers.
    private(set) var presentedFrames:Int?
    private var opening:CGImage?
    private(set) var openingReady:Bool?
    private(set) var firstFrameMS:Int?
    private var requested=0.0
    private var began:Double?
    private var generation=0
    var playing:Bool{waiting || !panels.isEmpty}

    nonisolated private static func selectedClip(verify:Bool)throws->URL?{
        if let pack=try EntryChoice.read(){return try pack.file(verify:verify)}
        guard let key=GatePoster.currentID() else{return nil}
        return try GateClipStore.shared.find(key,verify:verify)
    }
    private func currentClip()->URL?{try? Self.selectedClip(verify:false)}

    private func decode(_ url:URL,device:MTLDevice)->Task<GateFilm?,Never>{
        Task.detached(priority:.userInitiated){
            guard !Task.isCancelled,(try? Self.selectedClip(verify:true))==url else{return nil}
            return try? await GateFilm(url:url,device:device)
        }
    }

    func prepare(tuner:GateTuner?=nil){
        generation+=1
        let token=generation
        loading?.cancel()
        loading=nil;source=nil;film=nil;opening=nil;poster=nil
        invalidSource=false
        self.tuner=tuner
        if renderer==nil{renderer=GateRenderer()}
        guard let renderer,tuner==nil else{return}
        let url:URL
        do {
            guard let choice=try Self.selectedClip(verify:false) else{
                poster=GatePoster.current(device:renderer.device);return
            }
            url=choice
        }catch{invalidSource=true;return}
        source=url
        let job=decode(url,device:renderer.device)
        loading=job
        Task{@MainActor [weak self] in
            guard let clip=await job.value,let self,self.generation==token,
                  !job.isCancelled,self.source==clip.url else{return}
            self.opening=clip.opening
            self.film=clip
            self.loading=nil
        }
        // A long lock releases the decoder, but keeps a small first frame.
        // No window or layer is attached to the display while locked.
        DispatchQueue.main.asyncAfter(deadline:.now()+15){[weak self] in
            guard let self,self.generation==token else{return}
            self.loading?.cancel();self.loading=nil;self.film=nil
        }
    }

    @discardableResult
    func play(on screens:[NSScreen],prepared:Bool=false,tuner:GateTuner?=nil,finished:((Bool)->Void)?=nil)->Bool{
        if playing{stop()}
        requested=CACurrentMediaTime()
        guard !screens.isEmpty,!NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              GateSession.current == .desktop else{stop();return false}
        if !prepared || renderer==nil || self.tuner != tuner || (tuner==nil && source != currentClip()){
            prepare(tuner:tuner)
        }
        guard !invalidSource,let renderer,GateSession.current == .desktop else{stop();return false}
        generation+=1
        let token=generation
        onFinish=finished
        presentedFrames=0;usedVideo=false;firstFrameMS=nil
        lastChannel=tuner?.channel
        openingReady=opening != nil || tuner != nil
        if let source,film==nil{
            waiting=true
            let job=loading ?? decode(source,device:renderer.device)
            loading=job
            if opening != nil{
                guard open(on:screens) else{return false}
                CATransaction.flush()
            }
            Task{@MainActor [weak self] in
                let clip=await job.value
                guard let self,self.generation==token,self.waiting else{return}
                guard let clip,self.currentClip()==clip.url else{self.stop();return}
                self.loading=nil
                self.film=clip
                self.opening=clip.opening
                self.start(on:screens,token:token)
            }
            // A slow or unreadable file must never interrupt later activity.
            DispatchQueue.main.asyncAfter(deadline:.now()+0.45){[weak self] in
                guard let self,self.generation==token,self.waiting else{return}
                self.stop()
            }
        }else{start(on:screens,token:token)}
        return playing
    }

    private func open(on screens:[NSScreen])->Bool{
        guard let renderer,GateSession.current == .desktop,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else{stop();return false}
        if panels.isEmpty{
            panels=screens.map{GatePanel(screen:$0,device:renderer.device,opening:opening,tuning:tuner != nil)}
            for panel in panels{panel.orderFrontRegardless()}
        }
        return true
    }
    private func start(on screens:[NSScreen],token:Int){
        guard open(on:screens) else{return}
        waiting=false
        usedVideo=film != nil
        began=nil
        for panel in panels{
            panel.surface.delegate=self
            // Submit an opaque first drawable in this run loop, without waiting
            // for the next display-link callback to start rendering.
            panel.surface.draw()
            panel.surface.isPaused=false
        }
        CATransaction.flush()
        // If no drawable is available, never leave a static panel behind.
        DispatchQueue.main.asyncAfter(deadline:.now()+0.45){[weak self] in
            guard let self,self.generation==token,self.began==nil else{return}
            self.stop()
        }
    }
    func stop(){
        generation+=1
        waiting=false
        loading?.cancel();loading=nil;source=nil
        film=nil;opening=nil;began=nil;tuner=nil
        for panel in panels{
            panel.surface.isPaused=true;panel.surface.delegate=nil
            panel.orderOut(nil)
            panel.contentView=nil
        }
        panels.removeAll()
        poster=nil
        let callback=onFinish
        onFinish=nil
        callback?((presentedFrames ?? 0)>0)
    }
    func mtkView(_ view:MTKView,drawableSizeWillChange size:CGSize){}
    func draw(in view:MTKView){
        guard !waiting,let panel=panels.first(where:{$0.surface===view}),
              let drawable=view.currentDrawable else{return}
        let now=CACurrentMediaTime()
        let interval=tuner?.duration ?? film?.duration ?? Self.duration
        let token=generation
        if began==nil{
            began=now
            DispatchQueue.main.asyncAfter(deadline:.now()+interval+0.06){[weak self] in
                guard let self,self.generation==token else{return}
                self.stop()
            }
        }
        let elapsed=max(0,now-(began ?? now))
        let t=min(1,elapsed/interval)
        drawable.addPresentedHandler{[weak self,weak panel] result in
            let time=result.presentedTime
            guard time>0 else{return}
            DispatchQueue.main.async{[weak self,weak panel] in
                guard let self,self.generation==token,let panel else{return}
                panel.clearCover()
                guard panel===self.panels.first else{return}
                if self.firstFrameMS==nil{
                    self.firstFrameMS=Int((max(0,time-self.requested)*1000).rounded())
                }
                self.presentedFrames=(self.presentedFrames ?? 0)+1
            }
        }
        renderer?.draw(drawable.texture,t,poster:poster,frame:film?.frame(at:elapsed),tuner:tuner,drawable:drawable)
    }
}
