package com.example.lut_transformer

import android.content.Context
import android.media.MediaMetadataRetriever
import android.net.Uri
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.effect.Presentation
import androidx.media3.effect.ScaleAndRotateTransformation
import androidx.media3.effect.SingleColorLut
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.EditedMediaItemSequence
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Transformer
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

internal data class ExportOptions(
    val input: String,
    val lut: String?,
    val intensity: Float,
    val mirror: Boolean,
    val side: Int?
)

internal class VideoTransformer {
    private var job: Job? = null

    fun transform(
        context: Context,
        options: ExportOptions,
        onProgress: (Double) -> Unit,
        onCompleted: (String) -> Unit,
        onError: (String, String?) -> Unit
    ) {
        cancel()
        job = CoroutineScope(Dispatchers.Main).launch {
            onProgress(0.0)
            var transformer: Transformer? = null
            var output: File? = null
            var finished = false
            try {
                val composition = withContext(Dispatchers.IO) { prepare(context, options) }
                val file = File.createTempFile("transformed_", ".mp4", context.cacheDir)
                output = file
                val listener = object : Transformer.Listener {
                    override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                        if (!isActive || finished) return
                        finished = true
                        output = null
                        onCompleted(file.absolutePath)
                    }

                    override fun onError(
                        composition: Composition,
                        exportResult: ExportResult,
                        exception: ExportException
                    ) {
                        if (!isActive || finished) return
                        finished = true
                        onError("TRANSFORM_FAILED", exception.localizedMessage)
                    }
                }

                val exporter = Transformer.Builder(context)
                    .setVideoMimeType(MimeTypes.VIDEO_H264)
                    .addListener(listener)
                    .build()
                transformer = exporter
                exporter.start(composition, file.absolutePath)
                val holder = ProgressHolder()
                var previous = 0
                while (isActive && !finished) {
                    delay(200)
                    if (finished) break
                    if (exporter.getProgress(holder) == Transformer.PROGRESS_STATE_AVAILABLE &&
                        holder.progress > previous && holder.progress < 100
                    ) {
                        previous = holder.progress
                        onProgress(previous / 100.0)
                    }
                }
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                if (!finished) onError("SETUP_FAILED", error.localizedMessage)
            } finally {
                if (!finished) transformer?.cancel()
                output?.delete()
            }
        }
    }

    fun cancel() {
        job?.cancel()
        job = null
    }

    private fun prepare(context: Context, options: ExportOptions): Composition {
        val effects = mutableListOf<Effect>()
        options.lut?.let { path ->
            val cube = CubeParser.load(context, path, options.intensity)
            effects.add(SingleColorLut.createFromCube(cube))
        }
        if (options.mirror) {
            effects.add(ScaleAndRotateTransformation.Builder().setScale(-1f, 1f).build())
        }
        val side = options.side ?: shorterSide(options.input)
        effects.add(Presentation.createForWidthAndHeight(
            side, side, Presentation.LAYOUT_SCALE_TO_FIT_WITH_CROP
        ))
        val input = MediaItem.fromUri(Uri.fromFile(File(options.input)))
        val item = EditedMediaItem.Builder(input)
            .setEffects(Effects(emptyList(), effects))
            .build()
        val sequence = EditedMediaItemSequence.withAudioAndVideoFrom(listOf(item))
        return Composition.Builder(listOf(sequence)).build()
    }

    private fun shorterSide(input: String): Int {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(input)
            val width = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull()
            val height = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull()
            require(width != null && height != null && width > 0 && height > 0) { "Missing video dimensions" }
            return minOf(width, height)
        } finally {
            retriever.release()
        }
    }
}
