package com.example.lut_transformer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class CubeParserTest {
    private val red = "LUT_3D_SIZE 2\n" + "1 0 0\n".repeat(8)

    @Test
    fun identityUsesRedAsTheFastestChangingDimension() {
        val text = """
            # Identity
            TITLE "Untinted"
            LUT_3D_SIZE 2
            0 0 0
            1 0 0
            0 1 0
            1 1 0
            0 0 1
            1 0 1
            0 1 1
            1 1 1 # white
        """.trimIndent()
        val cube = CubeParser.parse(text.reader())
        assertEquals(2, cube.size)
        assertEquals(0xff000000.toInt(), cube[0][0][0])
        assertEquals(0xffff0000.toInt(), cube[1][0][0])
        assertEquals(0xff00ff00.toInt(), cube[0][1][0])
        assertEquals(0xff0000ff.toInt(), cube[0][0][1])
        assertEquals(0xffffffff.toInt(), cube[1][1][1])
    }

    @Test
    fun blendsFromOriginalToFilteredColor() {
        val reds = listOf(0f, 0.25f, 0.5f, 0.75f, 1f).map {
            (CubeParser.parse(red.reader(), it)[0][0][0] ushr 16) and 255
        }
        assertEquals(listOf(0, 64, 128, 191, 255), reds)
    }

    @Test
    fun rejectsMalformedCubes() {
        for (input in listOf(
            "", "1 0 0", "LUT_3D_SIZE 1\n1 0 0", "LUT_3D_SIZE 129", "LUT_3D_SIZE 65536",
            red + "1 0 0", red + red, red.dropLast(6),
            red.replaceFirst("1 0 0", "NaN 0 0"), red.replaceFirst("1 0 0", "1 0")
        )) {
            assertThrows(IllegalArgumentException::class.java) { CubeParser.parse(input.reader()) }
        }
    }
}
