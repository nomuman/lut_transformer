package com.example.lut_transformer

import android.content.Context
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.mockito.ArgumentMatchers.anyString
import org.mockito.ArgumentMatchers.eq
import org.mockito.Mockito.mock
import org.mockito.Mockito.mockingDetails
import org.mockito.Mockito.verify
import org.mockito.Mockito.verifyNoInteractions
import org.mockito.Mockito.`when`

class LutTransformerPluginTest {
    private val plugin = LutTransformerPlugin()
    private val result = mock(MethodChannel.Result::class.java)
    private val transformer = mock(VideoTransformer::class.java)
    private val sink = mock(EventChannel.EventSink::class.java)
    private val binding = mock(FlutterPlugin.FlutterPluginBinding::class.java)

    @Before
    fun attach() {
        val assets = mock(FlutterPlugin.FlutterAssets::class.java)
        `when`(binding.binaryMessenger).thenReturn(mock(BinaryMessenger::class.java))
        `when`(binding.applicationContext).thenReturn(mock(Context::class.java))
        `when`(binding.flutterAssets).thenReturn(assets)
        `when`(assets.getAssetFilePathByName("red.cube")).thenReturn("flutter_assets/red.cube")
        plugin.transformer = transformer
        plugin.onAttachedToEngine(binding)
        plugin.onListen(null, sink)
    }

    private fun request(vararg options: Pair<String, Any?>) {
        plugin.onMethodCall(MethodCall("transformVideo", mapOf(*options)), result)
    }

    @Test
    fun resolvesAssetsAndForwardsFramingOptions() {
        request("inputPath" to "video.mp4", "lutAsset" to "red.cube", "lutIntensity" to 0.25,
            "flipHorizontally" to true, "cropSquareSize" to 640)
        verify(result).success(null)
        val options = mockingDetails(transformer).invocations.single().arguments[1]
        assertEquals(ExportOptions("video.mp4", "flutter_assets/red.cube", 0.25f, true, 640), options)
    }

    @Test
    fun defaultsToFullStrengthWithoutMirroringOrResizing() {
        request("inputPath" to "input.mov")
        val options = mockingDetails(transformer).invocations.single().arguments[1]
        assertEquals(ExportOptions("input.mov", null, 1f, false, null), options)
    }

    @Test
    fun rejectsMissingInput() {
        request("inputPath" to null)
        verify(result).error(eq("INVALID_ARGUMENTS"), anyString(), eq(null))
        verifyNoInteractions(transformer)
    }

    @Test
    fun requiresListenerAfterCancellation() {
        plugin.onCancel(null)
        request("inputPath" to "input.mov")
        verify(transformer).cancel()
        verify(result).error(eq("NO_LISTENER"), anyString(), eq(null))
    }

    @Test
    fun detachingEngineStopsExport() {
        plugin.onDetachedFromEngine(binding)
        request("inputPath" to "input.mov")
        verify(transformer).cancel()
        verify(result).error(eq("NO_ENGINE"), anyString(), eq(null))
    }

    @Test
    fun version() {
        plugin.onMethodCall(MethodCall("getPlatformVersion", null), result)
        verify(result).success("Android ${android.os.Build.VERSION.RELEASE}")
    }

    @Test
    fun unknownMethod() {
        plugin.onMethodCall(MethodCall("missing", null), result)
        verify(result).notImplemented()
    }
}
