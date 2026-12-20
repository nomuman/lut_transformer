import Foundation
import AVFoundation
import CoreImage

struct CubeParser {
    enum CubeParserError: Error {
        case invalidSize
        case valueMismatch
        case invalidDataLine
    }

    static func load(url: URL) throws -> (Data, Int) {
        let content = try String(contentsOf: url, encoding: .utf8)
        var size = 0
        var values: [Float] = []
        for line in content.split(whereSeparator: \.isNewline) {
            let parts = line.prefix { $0 != "#" }.split(whereSeparator: \.isWhitespace)
            guard let key = parts.first?.uppercased() else { continue }
            switch key {
            case "TITLE", "DOMAIN_MIN", "DOMAIN_MAX":
                continue
            case "LUT_3D_SIZE":
                guard size == 0, parts.count == 2, let n = Int(parts[1]), (2...128).contains(n) else {
                    throw CubeParserError.invalidSize
                }
                size = n
                values.reserveCapacity(n * n * n * 4)
            default:
                guard size > 0, values.count < size * size * size * 4,
                      parts.count == 3,
                      let red = Float(parts[0]), red.isFinite,
                      let green = Float(parts[1]), green.isFinite,
                      let blue = Float(parts[2]), blue.isFinite else {
                    throw CubeParserError.invalidDataLine
                }
                values.append(contentsOf: [red, green, blue, 1])
            }
        }
        guard size > 0, values.count == size * size * size * 4 else {
            throw CubeParserError.valueMismatch
        }
        return (values.withUnsafeBufferPointer { Data(buffer: $0) }, size)
    }
}

final class VideoTransformer {
    private var session: AVAssetExportSession?
    private var cancelled = false

    func cancel() {
        cancelled = true
        session?.cancelExport()
    }

    func transform(
        inputPath: String,
        lutPath: String?,
        lutIntensity: Double,
        flipHorizontally: Bool,
        cropSquareSize: Int?,
        onProgress: @escaping (Double) -> Void,
        onCompleted: @escaping (String) -> Void,
        onError: @escaping (String, String?) -> Void
    ) {
        DispatchQueue.global(qos: .userInitiated).async {
            let inputURL = URL(fileURLWithPath: inputPath)
            let asset = AVURLAsset(url: inputURL)
            guard let track = asset.tracks(withMediaType: .video).first else {
                DispatchQueue.main.async { onError("NO_VIDEO_TRACK", "No video track found") }
                return
            }
            let naturalSize = track.naturalSize.applying(track.preferredTransform)
            let width = abs(naturalSize.width)
            let height = abs(naturalSize.height)
            let sourceSide = min(width, height)
            let side = cropSquareSize.map { CGFloat($0) } ?? sourceSide
            guard sourceSide > 0, side > 0 else {
                DispatchQueue.main.async { onError("VIDEO_SIZE", "Invalid frame size") }
                return
            }
            let scale = side / sourceSide
            let sx = flipHorizontally ? -scale : scale
            let transform = CGAffineTransform(
                a: sx, b: 0, c: 0, d: scale,
                tx: (side - width * sx) / 2, ty: (side - height * scale) / 2
            )

            let lut: (Data, Int)?
            if let lutPath = lutPath {
                do {
                    let url = URL(fileURLWithPath: lutPath)
                    lut = try CubeParser.load(url: url)
                } catch {
                    DispatchQueue.main.async { onError("LUT_PARSE_ERROR", error.localizedDescription) }
                    return
                }
            } else {
                lut = nil
            }
            let videoComposition = AVMutableVideoComposition(asset: asset, applyingCIFiltersWithHandler: { request in
                var processedImage = request.sourceImage.transformed(by: transform)

                let cropRect = CGRect(x: 0, y: 0, width: side, height: side)
                processedImage = processedImage.cropped(to: cropRect)

                if let (data, lutDimension) = lut, lutIntensity > 0 {
                    let filtered = processedImage.applyingFilter("CIColorCube", parameters: [
                        "inputCubeDimension": lutDimension,
                        "inputCubeData": data
                    ])
                    if lutIntensity < 1 {
                        processedImage = processedImage.applyingFilter("CIDissolveTransition", parameters: [
                            kCIInputTargetImageKey: filtered,
                            kCIInputTimeKey: lutIntensity
                        ])
                    } else {
                        processedImage = filtered
                    }
                }

                request.finish(with: processedImage, context: nil)
            })

            videoComposition.renderSize = CGSize(width: side, height: side)
            if track.minFrameDuration.isNumeric && track.minFrameDuration > .zero {
                videoComposition.frameDuration = track.minFrameDuration
            }

            let outputURL = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension("mp4")

            guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
                DispatchQueue.main.async { onError("EXPORT_SESSION", "Could not create export session") }
                return
            }
            export.outputURL = outputURL
            export.outputFileType = .mp4
            export.videoComposition = videoComposition
            export.shouldOptimizeForNetworkUse = true
            
            DispatchQueue.main.async {
                guard !self.cancelled else { return }
                self.session = export
                onProgress(0.0)
                export.exportAsynchronously {
                    DispatchQueue.main.async {
                        self.session = nil
                        if self.cancelled || export.status != .completed {
                            try? FileManager.default.removeItem(at: outputURL)
                            if !self.cancelled {
                                onError("EXPORT_FAILED", export.error?.localizedDescription)
                            }
                            return
                        }
                        onCompleted(outputURL.path)
                    }
                }
            }
        }
    }
}
