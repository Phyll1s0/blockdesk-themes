import Foundation

@main struct ExtractCommand {
    static func main()throws{
        guard CommandLine.arguments.count==2 else{exit(1)}
        let colors=SwatchSampler.file(URL(fileURLWithPath:CommandLine.arguments[1]))
        guard !colors.isEmpty else{exit(2)}
        FileHandle.standardOutput.write(try JSONEncoder().encode(colors))
    }
}
