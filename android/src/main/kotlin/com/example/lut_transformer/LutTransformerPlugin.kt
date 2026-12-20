package com.example.lut_transformer

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class LutTransformerPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private lateinit var methods: MethodChannel
    private lateinit var events: EventChannel
    private var engine: FlutterPlugin.FlutterPluginBinding? = null
    private var sink: EventChannel.EventSink? = null
    internal var transformer = VideoTransformer()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        engine = binding
        methods = MethodChannel(binding.binaryMessenger, "lut_transformer/method")
        methods.setMethodCallHandler(this)
        events = EventChannel(binding.binaryMessenger, "lut_transformer/event")
        events.setStreamHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getPlatformVersion" -> result.success("Android ${android.os.Build.VERSION.RELEASE}")
            "transformVideo" -> transform(call, result)
            else -> result.notImplemented()
        }
    }

    private fun transform(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("inputPath")
        val intensity = call.argument<Number>("lutIntensity")?.toFloat() ?: 1f
        val side = call.argument<Number>("cropSquareSize")?.toLong()
        if (path.isNullOrBlank() || intensity !in 0f..1f || (side != null && side !in 1L..Int.MAX_VALUE.toLong())) {
            result.error("INVALID_ARGUMENTS", "Invalid video path, LUT intensity or output size.", null)
            return
        }
        val binding = engine ?: return result.error("NO_ENGINE", "Plugin is detached.", null)
        val listener = sink ?: return result.error("NO_LISTENER", "Listen before starting an export.", null)
        val lut = call.argument<String>("lutAsset")?.let { binding.flutterAssets.getAssetFilePathByName(it) }
        val options = ExportOptions(path, lut, intensity, call.argument<Boolean>("flipHorizontally") ?: false, side?.toInt())
        transformer.transform(
            binding.applicationContext,
            options,
            onProgress = { progress ->
                if (sink === listener) listener.success(mapOf("progress" to progress))
            },
            onCompleted = { output ->
                if (sink === listener) {
                    listener.success(mapOf("progress" to 1.0, "outputPath" to output))
                    listener.endOfStream()
                }
            },
            onError = { code, message ->
                if (sink === listener) {
                    listener.error(code, message, null)
                    listener.endOfStream()
                }
            }
        )
        result.success(null)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
        transformer.cancel()
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        onCancel(null)
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
        engine = null
    }
}
