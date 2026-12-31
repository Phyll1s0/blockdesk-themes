import AppKit

enum WorldGroup: String, CaseIterable {
    case all = "全部", favorite = "常用", live = "运行中", create = "创作", chat = "交流", tools = "工具"
    var symbol:String {
        switch self {
        case .all:return "square.grid.2x2.fill"
        case .favorite:return "star.fill"
        case .live:return "play.circle.fill"
        case .create:return "paintbrush.pointed.fill"
        case .chat:return "bubble.left.and.bubble.right.fill"
        case .tools:return "wrench.and.screwdriver.fill"
        }
    }
    static func category(_ app: LakeApp) -> WorldGroup {
        let key=app.id.lowercased()
        if ["mail","messages","wechat","wework","chat","slack","discord","telegram","facetime",
            "whatsapp","teams","zoom","lark","dingtalk"].contains(where:key.contains) { return .chat }
        if ["openai","vscode","xcode","photos","figma","affinity","adobe","notion","notes",
            "terminal","ghostty","iterm","music","garageband","pages","keynote","numbers","freeform",
            "logic","jetbrains","obsidian","pixelmator","davinci","cursor","editor"].contains(where:key.contains) { return .create }
        return .tools
    }
}

enum WorldOrder:String, CaseIterable {
    case wheel, running, category, name
    var label:String {
        switch self{
        case .wheel:return "快捷"
        case .running:return "运行"
        case .category:return "类别"
        case .name:return "名称"
        }
    }
    var help:String {
        switch self{
        case .wheel:return "按轮盘编号排列，再显示运行中的应用，其余按名称排序"
        case .running:return "运行中的应用在前，同组按名称排序"
        case .category:return "按创作、交流、工具分组，组内按名称排序"
        case .name:return "按应用名称排序"
        }
    }
}

final class WorldInventory {
    static let slots=8, columns=5, rows=3, pageSize=columns*rows
    static let favorites=UserDefaults(suiteName:"studio.scenepack.inventory") ?? .standard
    private let defaults: UserDefaults
    private(set) var capacity=WorldInventory.pageSize
    private(set) var apps=[LakeApp]()
    // A hole belongs to its numbered slot. Legacy lists are valid prefixes.
    private var slotIDs=Array(repeating:"",count:WorldInventory.slots)
    var favoritesIDs:[String] {slotIDs.filter{!$0.isEmpty}}
    var firstFour:[LakeApp] {(0..<4).compactMap{app(at:$0)}}
    func slot(of id:String)->Int? {id.isEmpty ? nil:slotIDs.firstIndex(of:id)}
    func app(at index:Int)->LakeApp? {
        guard slotIDs.indices.contains(index),!slotIDs[index].isEmpty else{return nil}
        return apps.first{$0.id==slotIDs[index]}
    }
    private(set) var themeID=""
    private(set) var group: WorldGroup = .all
    private(set) var order:WorldOrder = .wheel
    private var orderKey:String {"Inventory.Order."+themeID}
    private(set) var page=0
    private(set) var selectedID: String?
    private(set) var query=""
    private(set) var matches=[LakeApp]()
    var selected: LakeApp? { matches.first { $0.id == selectedID } }
    var pages:Int { max(1,(matches.count+capacity-1)/capacity) }
    var visible:[LakeApp] { Array(matches.dropFirst(page * capacity).prefix(capacity)) }
    var favorites:[LakeApp] { favoritesIDs.compactMap { id in apps.first { $0.id == id } } }
    var preferenceKey:String { "Inventory.Favorites."+themeID }
    private var sceneKey:String { "Inventory.OpenScene."+themeID }
    private var sceneDefault=false
    var opensScene:Bool {
        get { (defaults.object(forKey:sceneKey) as? Bool) ?? sceneDefault }
        set {
            guard !themeID.isEmpty else{return}
            defaults.set(newValue,forKey:sceneKey)
        }
    }
    // Separate per-theme preference. Follow the chosen landing page until
    // the user explicitly overrides automatic return for this theme.
    private var returnKey:String { "Inventory.ReturnToScene."+themeID }
    var returnsToScene:Bool {
        get { (defaults.object(forKey:returnKey) as? Bool) ?? opensScene }
        set {
            guard !themeID.isEmpty else{return}
            defaults.set(newValue,forKey:returnKey)
        }
    }
    // Only the local user can place controls over other apps. Never read
    // these flags from an imported theme, or store them in a shared pack.
    func rememberSideFavorites(){
        if !themeID.isEmpty,showsSideRail,!favoritesIDs.isEmpty,defaults.object(forKey:preferenceKey)==nil{
            saveSlots()
        }
    }
    var showsSideRail:Bool {
        get {!themeID.isEmpty && defaults.bool(forKey:"Inventory.SideRail."+themeID)}
        set {
            guard !themeID.isEmpty else{return}
            defaults.set(newValue,forKey:"Inventory.SideRail."+themeID)
            rememberSideFavorites()
        }
    }
    var foldsSideRail:Bool {
        get {!themeID.isEmpty && defaults.bool(forKey:"Inventory.SideFolded."+themeID)}
        set {if !themeID.isEmpty{defaults.set(newValue,forKey:"Inventory.SideFolded."+themeID)}}
    }
    // The desktop follows the user's chosen landing page until overridden.
    var showsDesktopHUD:Bool {
        get { !themeID.isEmpty && ((defaults.object(forKey:"Inventory.DesktopHUD."+themeID) as? Bool) ?? opensScene) }
        set {if !themeID.isEmpty {defaults.set(newValue,forKey:"Inventory.DesktopHUD."+themeID)}}
    }
    var hudSize:WorldHUDSize {
        get {WorldHUDSize(rawValue:defaults.string(forKey:"Inventory.HUDSize."+themeID) ?? "") ?? .compact}
        set {if !themeID.isEmpty {defaults.set(newValue.rawValue,forKey:"Inventory.HUDSize."+themeID)}}
    }
    private var search=[String:String]()
    private static let first=["com.openai.codex","com.google.chrome","com.microsoft.vscode","com.apple.terminal",
                              "com.apple.finder","com.apple.notes","com.apple.mail","com.apple.music","com.apple.photos",
                              "com.apple.systempreferences","com.apple.safari","com.tencent.xinwechat","com.tinyspeck.slackmacgap",
                              "com.apple.calendar","com.apple.preview"]
    init(defaults:UserDefaults = WorldInventory.favorites) { self.defaults=defaults }

    static func folded(_ text:String) -> String {
        text.folding(options:[.widthInsensitive,.diacriticInsensitive,.caseInsensitive],locale:Locale(identifier:"en_US_POSIX"))
            .lowercased().filter { !$0.isWhitespace }
    }
    /// Adopt only the local wheel and its sort order on a *first* activation.
    /// Never carry over screen overlays or any other host privileges.
    func seedWheel(from previous:String, to next:String) {
        guard previous != next,!previous.isEmpty,!next.isEmpty else{return}
        let key="Inventory.Favorites."
        guard defaults.object(forKey:key+next)==nil,
              let slots=defaults.stringArray(forKey:key+previous),slots.count<=Self.slots else{return}
        defaults.set(slots,forKey:key+next)
        let sort="Inventory.Order."
        if defaults.object(forKey:sort+next)==nil,let order=defaults.string(forKey:sort+previous),
           WorldOrder(rawValue:order) != nil {defaults.set(order,forKey:sort+next)}
    }
    func update(_ list:[LakeApp],theme:String,start:String?=nil) {
        sceneDefault=start=="scene"
        var seen=Set<String>()
        let unique = list.filter{!$0.id.isEmpty && seen.insert($0.id).inserted}
        let rank = Dictionary(uniqueKeysWithValues:unique.map { app in
            (app.id, Self.first.firstIndex(of:app.id.lowercased()) ?? (app.pinned ? 80 : app.isRunning ? 90:100))
        })
        apps = unique.sorted { a,b in
            if rank[a.id] != rank[b.id] { return rank[a.id]! < rank[b.id]! }
            if a.title==b.title { return a.id < b.id }
            return a.title.localizedStandardCompare(b.title) == .orderedAscending
        }
        search=Dictionary(uniqueKeysWithValues:apps.map { item in
            let alias:[String:String]=["com.openai.codex":"GPT ChatGPT Codex","com.apple.finder":"访达 文件 文件夹 Finder",
                    "com.apple.terminal":"终端 Shell 命令行 Terminal","com.apple.systempreferences":"设置 Settings",
                    "com.tencent.xinwechat":"微信 WeChat","com.microsoft.vscode":"Visual Studio Code vscode 代码"]
            let name=item.url.deletingPathExtension().lastPathComponent
            return (item.id,Self.folded(item.title+" "+name+" "+item.id+" "+(alias[item.id.lowercased()] ?? "")))
        })
        let changed = theme != themeID
        themeID=theme
        order=WorldOrder(rawValue:defaults.string(forKey:orderKey) ?? "") ?? .wheel
        slotIDs=Array(repeating:"",count:Self.slots)
        let pinned=apps.filter{$0.pinned}.prefix(Self.slots-2).map(\.id)
        let initial=pinned.isEmpty ? apps.prefix(5).map(\.id):pinned
        let stored=defaults.stringArray(forKey:preferenceKey) ?? initial
        var used=Set<String>()
        for (i,id) in stored.prefix(Self.slots).enumerated() where seen.contains(id) && !id.isEmpty {
            if used.insert(id).inserted {slotIDs[i]=id}
        }
        if changed { group = .all; query=""; selectedID=nil }
        filter(keeping:!changed)
    }
    func setCapacity(_ count:Int){
        let value=max(1,min(count,96))
        if capacity != value{
            capacity=value
            filter(keeping:true)
        }
    }
    func arrange(_ value:WorldOrder) {
        guard !themeID.isEmpty else{return}
        order=value
        defaults.set(value.rawValue,forKey:orderKey)
        filter(keeping:false)
    }
    func choose(_ newGroup:WorldGroup) {
        group=newGroup
        filter(keeping:false)
    }
    func find(_ text:String) {
        if !text.isEmpty && query.isEmpty { group = .all }
        query=text
        filter(keeping:false)
    }
    private func filter(keeping:Bool) {
        let term=Self.folded(query)
        let source=group == .favorite ? favorites:apps
        matches=source.filter { app in
            guard term.isEmpty || search[app.id]?.contains(term) == true else {return false}
            switch group {
            case .all,.favorite:return true
            case .live:return app.isRunning
            default:return WorldGroup.category(app)==group
            }
        }
        // Sorting the displayed results never renumbers a wheel slot, writes
        // a Dock preference, or changes the catalog's initial suggestions.
        let rank=Dictionary(uniqueKeysWithValues:matches.map{ app ->(String,Int) in
            switch order {
            case .wheel:return (app.id,slot(of:app.id) ?? (app.isRunning ? Self.slots:Self.slots+1))
            case .running:return (app.id,app.isRunning ? 0:1)
            case .category:
                let group=WorldGroup.category(app)
                return (app.id,group == .create ? 0:group == .chat ? 1:2)
            case .name:return (app.id,0)
            }
        })
        matches.sort{a,b in
            let l=rank[a.id] ?? 0,r=rank[b.id] ?? 0
            if l != r{return l<r}
            let names=a.title.localizedStandardCompare(b.title)
            return names == .orderedSame ? a.id<b.id:names == .orderedAscending
        }
        if keeping, let index=matches.firstIndex(where:{$0.id==selectedID}) { page=index/capacity }
        else { page=0;selectedID=matches.first?.id }
    }
    func select(_ app:LakeApp) {
        guard let index=matches.firstIndex(where:{$0.id==app.id}) else{return}
        selectedID=app.id
        page=index/capacity
    }
    func move(_ by:Int) {
        guard let i=matches.firstIndex(where:{$0.id==selectedID}) else{return}
        select(matches[max(0,min(matches.count-1,i+by))])
    }
    func go(_ index:Int) {
        guard (0..<pages).contains(index),page != index else{return}
        page=index
        selectedID=visible.first?.id
    }
    private func saveSlots(){
        guard !themeID.isEmpty else{return}
        var stored=slotIDs
        while stored.last=="" {stored.removeLast()}
        defaults.set(stored,forKey:preferenceKey)
    }
    @discardableResult func assign(_ app:LakeApp,to index:Int)->Bool{
        guard !themeID.isEmpty,slotIDs.indices.contains(index),!app.id.isEmpty,
              apps.contains(where:{$0.id==app.id}) else{return false}
        if let other=slot(of:app.id) {
            slotIDs.swapAt(index,other)
        }else{slotIDs[index]=app.id}
        saveSlots()
        filter(keeping:true)
        return true
    }
    @discardableResult func remove(at index:Int)->Bool{
        guard !themeID.isEmpty,slotIDs.indices.contains(index),!slotIDs[index].isEmpty else{return false}
        slotIDs[index]=""
        saveSlots()
        filter(keeping:true)
        return true
    }
    func toggle(_ app:LakeApp) -> Bool {
        if let index=slot(of:app.id){return remove(at:index)}
        guard let index=slotIDs.firstIndex(of:"") else{return false}
        return assign(app,to:index)
    }
}
