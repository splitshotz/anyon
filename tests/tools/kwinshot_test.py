"""Does kwinshot decode KWin ScreenShot2 pixel formats and row strides without swapping red and blue?"""
import os, subprocess, sys, tempfile, unittest

H = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, H + '/tools')
import kwinshot


def read_rgb(path):
    raw = subprocess.run(['magick', path, '-depth', '8', 'rgb:-'], check=True, capture_output=True).stdout
    return [tuple(raw[i:i + 3]) for i in range(0, len(raw), 3)]


class T(unittest.TestCase):
    def decode(self, fmt, w, h, stride, data):
        with tempfile.TemporaryDirectory() as d:
            out = os.path.join(d, 'shot.png')
            kwinshot.save_raw({'format': fmt, 'width': w, 'height': h, 'stride': stride}, data, out)
            return read_rgb(out)

    def test_rgbx_and_rgba(self):
        data = bytes([255, 0, 0, 255, 0, 128, 255, 255])
        for fmt in (16, 17, 18):  # Format_RGBX8888, Format_RGBA8888, Format_RGBA8888_Premultiplied
            self.assertEqual(self.decode(fmt, 2, 1, 8, data), [(255, 0, 0), (0, 128, 255)], fmt)

    def test_rgb32_and_argb32(self):
        if sys.byteorder == 'little':
            data = bytes([0, 0, 255, 255, 255, 128, 0, 255])
        else:
            data = bytes([255, 255, 0, 0, 255, 0, 128, 255])
        for fmt in (4, 5, 6):  # Format_RGB32, Format_ARGB32, Format_ARGB32_Premultiplied
            self.assertEqual(self.decode(fmt, 2, 1, 8, data), [(255, 0, 0), (0, 128, 255)], fmt)

    def test_rgb888_and_bgr888_padded_stride(self):
        rgb = bytes([255, 0, 0, 0, 128, 255, 0, 0, 10, 20, 30, 40, 50, 60, 0, 0])
        self.assertEqual(self.decode(13, 2, 2, 8, rgb), [(255, 0, 0), (0, 128, 255), (10, 20, 30), (40, 50, 60)])
        bgr = bytes([0, 0, 255, 255, 128, 0, 0, 0, 30, 20, 10, 60, 50, 40, 0, 0])
        self.assertEqual(self.decode(29, 2, 2, 8, bgr), [(255, 0, 0), (0, 128, 255), (10, 20, 30), (40, 50, 60)])

    def test_unknown_format(self):
        with self.assertRaises(ValueError):
            self.decode(999, 1, 1, 4, bytes(4))

    def test_short_buffer_or_stride(self):
        with self.assertRaises(ValueError):
            self.decode(16, 2, 1, 4, bytes(8))
        with self.assertRaises(ValueError):
            self.decode(16, 2, 1, 8, bytes(4))


if __name__ == '__main__':
    unittest.main()
