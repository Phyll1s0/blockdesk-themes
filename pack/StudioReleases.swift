import Foundation

/// Only a manual request reads the public release list. Never execute or download an asset.
struct MacRelease {
    static let installed = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
    static let build = Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? ""
    #if arch(arm64)
    static let architecture = "arm64"
    #else
    static let architecture = "x86_64"
    #endif
    private static let project = "Phyll1s0/scene-pack"
    let tag:String
    let version:String
    var page:URL { URL(string:"https://github.com/\(Self.project)/releases/tag/\(tag)")! }

    private struct Release:Decodable {
        struct Asset:Decodable {let name,state:String;let size:Int}
        let tag_name:String
        let draft,prerelease:Bool
        let assets:[Asset]
    }

    // Match both the platform-specific names and the Mac packages published before 1.11.
    private static func match(_ item:Release, arch:String) -> MacRelease? {
        guard !item.draft,!item.prerelease else{return nil}
        let tag=item.tag_name
        let legacy=tag.hasPrefix("v")
        let prefix=legacy ? "v":"macos-v"
        guard tag.hasPrefix(prefix) else{return nil}
        let version=String(tag.dropFirst(prefix.count))
        let components=version.split(separator:".",omittingEmptySubsequences:false)
        guard components.count==3, components.allSatisfy({ part in
            guard let n=Int(part), n>=0, n<=999999 else{return false}
            return String(n)==part
        }) else{return nil}
        let names=legacy ? ["ScenePack-Mac-\(arch).zip"]:
            ["ScenePack-macOS-\(version)-\(arch).zip","ScenePack-macOS-\(version)-universal.zip"]
        guard item.assets.contains(where:{names.contains($0.name) && $0.state=="uploaded" && $0.size>0}) else{return nil}
        return MacRelease(tag:tag,version:version)
    }
    static func latest(in data:Data, arch:String=architecture)throws -> MacRelease? {
        let releases=try JSONDecoder().decode([Release].self,from:data)
        return releases.compactMap {match($0,arch:arch)}.max {
            $0.version.compare($1.version,options:.numeric) == .orderedAscending
        }
    }
    func summary(comparedTo local:String) -> String {
        switch version.compare(local,options:.numeric){
        case .orderedDescending:return "有可用的 Mac 更新  \(version)"
        case .orderedSame:return "已是最新 Mac 正式版"
        case .orderedAscending:return "本机版本高于 Mac 正式版 \(version)"
        }
    }
    // A busy release channel on another platform can push the newest Mac build off page 1.
    // Read only numbered pages of this repository. A partial result cannot certify "up to date".
    static func checkPages(arch:String=architecture,
                           fetch:(Int) async throws -> (Data,Bool)) async throws -> MacRelease? {
        var best:MacRelease?
        for page in 1...10 {
            try Task.checkCancellation()
            let (data,more)=try await fetch(page)
            if let found=try latest(in:data,arch:arch),
               best.map({ $0.version.compare(found.version, options:.numeric) == .orderedAscending }) ?? true {
                best=found
            }
            if !more {return best}
        }
        throw URLError(.dataLengthExceedsMaximum)
    }
    static func check() async throws -> MacRelease? {
        let session=URLSession(configuration:.ephemeral)
        defer{session.invalidateAndCancel()}
        return try await checkPages { page in
            let url=URL(string:"https://api.github.com/repos/\(project)/releases?per_page=100&page=\(page)")!
            var request=URLRequest(url:url,timeoutInterval:12)
            request.setValue("application/vnd.github+json",forHTTPHeaderField:"Accept")
            request.setValue("ScenePack-macOS",forHTTPHeaderField:"User-Agent")
            let (data,response)=try await session.data(for:request)
            guard let http=response as? HTTPURLResponse,http.statusCode==200,http.url?.host=="api.github.com",
                  data.count<=8*1024*1024 else {throw URLError(.badServerResponse)}
            return (data, http.value(forHTTPHeaderField:"Link")?.contains("rel=\"next\"") == true)
        }
    }
}
