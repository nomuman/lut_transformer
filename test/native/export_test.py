"""Run on macOS with Xcode command line tools and ffmpeg."""

from pathlib import Path
from subprocess import PIPE, run
from tempfile import TemporaryDirectory
import unittest


ROOT = Path(__file__).resolve().parents[2]


class ExportTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temp = TemporaryDirectory()
        cls.addClassCleanup(temp.cleanup)
        cls.folder = Path(temp.name)
        run([
            "swiftc", "-swift-version", "5",
            ROOT / "ios/lut_transformer/Sources/lut_transformer/VideoTransformer.swift",
            ROOT / "test/native/ExportProbe.swift",
            "-o", cls.folder / "probe",
        ], check=True)
        cls.ffmpeg(
            "-f", "lavfi", "-i", "color=black:size=160x80:rate=15:duration=0.6",
            "-f", "lavfi", "-i", "sine=frequency=330:duration=0.6",
            "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", "input.mp4",
        )
        cls.ffmpeg(
            "-f", "lavfi", "-i",
            "color=white:size=160x80:rate=15:duration=0.6,"
            "drawbox=x=40:w=22:h=80:c=blue:t=fill,drawbox=x=98:w=22:h=80:c=red:t=fill",
            "-c:v", "libx264", "-pix_fmt", "yuv420p", "bars.mp4",
        )
        (cls.folder / "red.cube").write_text("LUT_3D_SIZE 2\n" + "1 0 0\n" * 8)

    @classmethod
    def ffmpeg(cls, *args):
        return run(["ffmpeg", "-loglevel", "error", *args], cwd=cls.folder,
                   check=True, stdout=PIPE, timeout=30).stdout

    def frame(self, video, cube, strength, size, mirror=False):
        target = self.folder / "result.mp4"
        target.unlink(missing_ok=True)
        run(["./probe", video, cube, str(strength), str(size),
             "flip" if mirror else "original", target],
            cwd=self.folder, check=True, timeout=60)
        data = self.ffmpeg("-i", target, "-frames:v", "1", "-f", "rawvideo",
                           "-pix_fmt", "rgb24", "pipe:1")
        self.assertEqual(len(data), size * size * 3)

        def pixel(x):
            start = (size * (size // 2) + int(x * size)) * 3
            return data[start:start + 3]

        return [pixel(x) for x in (0.07, 0.5, 0.93)]

    def test_strength_and_audio(self):
        levels = [self.frame("input.mp4", "red.cube", strength, 64)[1][0]
                  for strength in (0, 0.25, 0.5, 0.75, 1)]
        self.assertLess(levels[0], 10)
        self.assertGreater(levels[-1], 235)
        self.assertTrue(all(a < b for a, b in zip(levels, levels[1:])), levels)
        self.ffmpeg("-i", "result.mp4", "-map", "0:a:0", "-f", "null", "-")

    def test_square_framing_and_mirror(self):
        for size in (64, 112):
            for mirror in (True, False):
                with self.subTest(size=size, mirror=mirror):
                    pixels = self.frame("bars.mp4", "-", 0, size, mirror)
                    blue, white, red = pixels[::-1] if mirror else pixels
                    self.assertGreater(blue[2] - blue[0], 150)
                    self.assertGreater(min(white), 215)
                    self.assertGreater(red[0] - red[2], 150)

    def test_rejects_invalid_cubes(self):
        for cube in ("LUT_3D_SIZE 1\n1 0 0\n", "LUT_3D_SIZE 129\n",
                     "LUT_3D_SIZE 2\n" + "nan 0 0\n" * 8,
                     "LUT_3D_SIZE 2\n" + "1 0 0\n" * 7):
            (self.folder / "bad.cube").write_text(cube)
            result = run(["./probe", "input.mp4", "bad.cube", "1", "64", "original", "bad.mp4"],
                         cwd=self.folder, stdout=PIPE, timeout=60)
            self.assertEqual(result.returncode, 2)
            self.assertIn(b"LUT_PARSE_ERROR", result.stdout)


if __name__ == "__main__":
    unittest.main()
