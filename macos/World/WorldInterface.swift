import AppKit

/// A theme can opt into each desktop surface separately. No cross-pack defaults.
struct WorldInterface: Decodable {
    enum Surface: String, Decodable { case transit, broadcast, storage, rack, segments }
    struct Entry: Decodable, Equatable {
        enum Event: String, Decodable { case unlock, switched = "switch" }
        let effect:String
        let durationMs:Int
        let events:[Event]
        var duration:Double { Double(durationMs) / 1000 }
        var valid:Bool {
            effect == "tuner" && (500...1800).contains(durationMs) &&
                !events.isEmpty && events.count <= 2 && Set(events).count == events.count
        }
    }
    let scene,menu,inventory,rail,wheel:Surface?
    let channel:String?
    let entry:Entry?

    func check()throws{
        let components:[(Surface?,Surface)]=[(scene,.transit),(menu,.broadcast),(inventory,.storage),(rail,.rack),(wheel,.segments)]
        guard components.allSatisfy({$0.0 == nil || $0.0 == $0.1}),
              entry != nil || components.contains(where:{$0.0 != nil}),
              entry?.valid != false,
              channel.map({$0.utf8.count==2 && $0.utf8.allSatisfy{(48...57).contains($0)}}) ?? true
        else{throw Skin.Invalid("这套主题的界面或入场效果无法识别。")}
    }

    func transition(for event:Entry.Event)->Entry?{
        guard let entry,entry.valid,entry.events.contains(event) else{return nil}
        return entry
    }
}

extension WorldCanvas {
    var design:WorldInterface? {theme.recipe?.interface}
    var channel:String {design?.channel ?? "01"}
    var transit:Bool {design?.scene == .transit}
    var broadcast:Bool {design?.menu == .broadcast}
    var storage:Bool {design?.inventory == .storage}
    var segments:Bool {design?.wheel == .segments}
    var rack:Bool {design?.rail == .rack}
}
