package com.example.lut_transformer

import android.content.Context
import java.io.Reader
import kotlin.math.roundToInt

object CubeParser {
    private val whitespace = Regex("\\s+")

    fun load(context: Context, assetPath: String, intensity: Float = 1f): Array<Array<IntArray>> =
        context.assets.open(assetPath).bufferedReader().use { parse(it, intensity) }

    internal fun parse(reader: Reader, intensity: Float = 1f): Array<Array<IntArray>> {
        require(intensity in 0f..1f) { "Expected LUT intensity in [0, 1]" }
        var size = 0
        var index = 0
        var cube: Array<Array<IntArray>> = emptyArray()

        fun channel(source: Int, value: String): Int {
            val target = value.toFloat()
            require(target.isFinite()) { "Non-finite LUT component" }
            val blended = source.toFloat() / (size - 1) * (1f - intensity) + target * intensity
            return (blended.coerceIn(0f, 1f) * 255f).roundToInt()
        }

        reader.forEachLine { line ->
            val text = line.substringBefore('#').trim()
            if (text.isEmpty()) return@forEachLine
            val parts = text.split(whitespace)
            when (parts.first().uppercase()) {
                "TITLE", "DOMAIN_MIN", "DOMAIN_MAX" -> return@forEachLine
                "LUT_3D_SIZE" -> {
                    require(size == 0 && parts.size == 2) { "Expected one size declaration" }
                    size = parts[1].toInt()
                    require(size in 2..128) { "LUT dimension must be between 2 and 128" }
                    cube = Array(size) { Array(size) { IntArray(size) } }
                }
                else -> {
                    require(parts.size == 3 && index < size * size * size) { "Unexpected RGB row" }
                    val r = index % size
                    val g = (index / size) % size
                    val b = index / (size * size)
                    cube[r][g][b] = (0xff shl 24) or (channel(r, parts[0]) shl 16) or
                        (channel(g, parts[1]) shl 8) or channel(b, parts[2])
                    index++
                }
            }
        }
        require(size > 0 && index == size * size * size) { "Incomplete 3D LUT" }
        return cube
    }
}
