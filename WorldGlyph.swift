import AppKit

/// Original low-resolution inventory glyphs. A package can override any of
/// them using its existing Dock slots or an exact bundle-id layer. Drawing at
/// runtime keeps the same item recognizable in the Dock and in the grid.
enum WorldGlyph {
    static let patterns:[String:[String]]=[
        "browser":[
            "....#####....","..##..+..##..",".#...+.+...#.",".#..+...+..#.",
            "#...+...+...#","#..+.....+..#","#############","#..+.....+..#",
            "#...+...+...#",".#..+...+..#.",".#...+.+...#.","..##..+..##..","....#####...."],
        "editor":[
            ".............",".......++....",".......++....","...##.++##...",
            "..##..++.##..",".##...++..##.","##...++....##",".##..++...##.",
            "..##.++..##..","...#++..##...","....++.......","....++.......","............."],
        "codex":[
            ".....+++.....","....++#++....","...++###++...","..++##.##++..",
            ".++##...##++.","++##..+..##++","###..+++..###","++##..+..##++",
            ".++##...##++.","..++##.##++..","...++###++...","....++#++....",".....+++....."],
        "mail":[
            ".............",".............","#############","#++.......++#",
            "#.++.....++.#","#..++...++..#","#...++.++...#","#....+++....#",
            "#...........#","#...........#","#############",".............","............."],
        "music":[
            "........+++..","....+++++++..","..+++++++++..","..++....++...",
            "..++....++...","..++....++...","..++...####..","..++..#####..",
            "..++..####...","####.........","####.........","###..........","............."],
        "photos":[
            ".............","#############","#...........#","#..++.......#",
            "#..++....#..#","#.......###.#","#...#..#####.","#..###..####.",
            "#.#####..####","#######...###","#############",".............","............."],
        "notes":[
            "..########...","..#......##..","..#.......##.",".##.+++++..#.",
            "..#........#.",".##.++++++.#.","..#........#.",".##.++++...#.",
            "..#........#.",".##.++++++.#.","..#........#.","..##########.","............."],
        "app.com.tencent.xinwechat":[
            ".#########...","#.........#..","#..+...+..#..","#.........#..",
            "#......+++++.",".#####++...++","..##.++.....+","..#..+..#.#.+",
            ".....+......+",".....++....++","......++++++.","..........++.","...........+."],
        "app.com.tinyspeck.slackmacgap":[
            ".............","...##...++...","...##...++...","...##...++...",
            ".###########.",".###########.","...++...##...",".+++++++++++.",
            ".+++++++++++.","...++...##...","...++...##...","...++...##...","............."],
        "app.com.apple.preview":[
            "...####......","..#....#.....",".#......#....","#..++....#...",
            "#..+.....#...","#........#...",".#......#....","..#....##....",
            "...####.++...",".........++..","..........++.","...........++","............+"]
    ]

    static func tones(_ skin:Skin)->(background:Int,foreground:Int,accent:Int){
        let bg=WorldContrast.face(skin.layer("slot") ?? skin.layer("plate"),over:skin.surface)
        let ink=WorldContrast.ink([skin.ink,skin.base],on:bg)
        let accent=WorldContrast.ink([skin.accent,skin.signal,ink],on:bg,minimum:3)
        return (bg,ink,accent)
    }
    static func render(_ rows:[String], skin:Skin,tones:(background:Int,foreground:Int,accent:Int))->NSImage{
        let plate=skin.layer("slot") ?? skin.layer("plate")
        let foreground=lakeColor(tones.foreground)
        let accent=lakeColor(tones.accent)
        let grid=rows.map{Array($0)}
        return NSImage(size:NSSize(width:92,height:92),flipped:true){rect in
            if let plate{
                plate.draw(in:rect,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
            }else{
                lakeColor(tones.background).setFill()
                rect.insetBy(dx:4,dy:4).fill()
                lakeStroke(NSBezierPath(rect:rect.insetBy(dx:5,dy:5)),accent,4)
            }
            for (y,row) in grid.enumerated(){
                for (x,c) in row.enumerated() where c != "." {
                    (c == "+" ? accent:foreground).setFill()
                    NSRect(x:20+x*4,y:20+y*4,width:4,height:4).fill()
                }
            }
            return true
        }
    }
}
