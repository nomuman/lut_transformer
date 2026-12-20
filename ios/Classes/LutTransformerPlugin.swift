import Flutter
import UIKit
import AVFoundation

public class LutTransformerPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private var eventSink: FlutterEventSink?
  private var transformer: VideoTransformer?
  private var registrar: FlutterPluginRegistrar?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let methodChannel = FlutterMethodChannel(name: "lut_transformer/method", binaryMessenger: registrar.messenger())
    let eventChannel = FlutterEventChannel(name: "lut_transformer/event", binaryMessenger: registrar.messenger())
    let instance = LutTransformerPlugin()
    registrar.addMethodCallDelegate(instance, channel: methodChannel)
    eventChannel.setStreamHandler(instance)
    instance.registrar = registrar
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getPlatformVersion":
      result("iOS " + UIDevice.current.systemVersion)
    case "transformVideo":
      guard let args = call.arguments as? [String: Any],
            let inputPath = args["inputPath"] as? String else {
        result(FlutterError(code: "INVALID_ARGUMENTS", message: "Missing inputPath", details: nil))
        return
      }
      let lutAsset = args["lutAsset"] as? String
      let flipHorizontally = args["flipHorizontally"] as? Bool ?? false
      let cropSquareSize = args["cropSquareSize"] as? Int
      let lutIntensity = args["lutIntensity"] as? Double ?? 1.0

      guard eventSink != nil else {
        result(FlutterError(code: "NO_LISTENER", message: "Listen before starting an export.", details: nil))
        return
      }

      var lutPath: String?
      if let asset = lutAsset {
        guard let key = registrar?.lookupKey(forAsset: asset),
              !key.isEmpty,
              let path = Bundle.main.path(forResource: key, ofType: nil) else {
          result(FlutterError(code: "LUT_NOT_FOUND", message: "The LUT asset is missing.", details: nil))
          return
        }
        lutPath = path
      }

      let job = VideoTransformer()
      transformer = job
      job.transform(
        inputPath: inputPath,
        lutPath: lutPath,
        lutIntensity: lutIntensity,
        flipHorizontally: flipHorizontally,
        cropSquareSize: cropSquareSize,
        onProgress: { [weak self, weak job] progress in
          guard let job = job, self?.transformer === job else { return }
          self?.eventSink?(["progress": progress])
        },
        onCompleted: { [weak self, weak job] output in
          guard let job = job, self?.transformer === job else { return }
          self?.transformer = nil
          self?.eventSink?(["progress": 1.0, "outputPath": output])
          self?.eventSink?(FlutterEndOfEventStream)
        },
        onError: { [weak self, weak job] code, message in
          guard let job = job, self?.transformer === job else { return }
          self?.transformer = nil
          self?.eventSink?(["progress": 0.0, "errorCode": code, "errorMessage": message ?? "Video export failed"])
          self?.eventSink?(FlutterEndOfEventStream)
        }
      )
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    self.eventSink = events
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    transformer?.cancel()
    transformer = nil
    self.eventSink = nil
    return nil
  }
}
