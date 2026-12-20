import Foundation

@main
struct ExportProbe {
    static func main() {
        let args = CommandLine.arguments
        VideoTransformer().transform(
            inputPath: args[1],
            lutPath: args[2] == "-" ? nil : args[2],
            lutIntensity: Double(args[3])!,
            flipHorizontally: args[5] == "flip",
            cropSquareSize: Int(args[4]),
            onProgress: { _ in },
            onCompleted: { path in
                do {
                    try FileManager.default.moveItem(atPath: path, toPath: args[6])
                    exit(0)
                } catch {
                    print(error.localizedDescription)
                    exit(1)
                }
            },
            onError: { code, _ in
                print(code)
                exit(2)
            }
        )
        dispatchMain()
    }
}
