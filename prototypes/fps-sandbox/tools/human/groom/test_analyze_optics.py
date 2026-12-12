import unittest
from PIL import Image
from analyze_optics import dominant, intersection, count, measure, compare, quantile


def img(*colors):
    image = Image.new("RGB", (len(colors), 1))
    image.putdata(colors)
    return image


class Tests(unittest.TestCase):
    def test_strict_label(self):
        image = img((0,255,0),(0,100,0),(100,130,0),(0,131,100),(255,0,0))
        self.assertEqual(list(dominant(image,1).tobytes()), [255,0,0,255,0])

    def test_intersection(self):
        self.assertEqual(count(intersection(dominant(img((0,255,0),(0,255,0)),1),
                                            dominant(img((255,0,0),(0,255,0)),1))),1)

    def test_metrics(self):
        mask = Image.new("L",(3,1),255)
        a = img((0,0,0),(128,128,128),(255,255,255))
        self.assertEqual(measure(a,mask)["p95_luma"],255)
        self.assertEqual(measure(a,mask)["p50_luma"],128)
        self.assertEqual(measure(a,mask)["near_white_fraction"],1/3)
        self.assertEqual(compare(a,a,mask)["rgb_mae"],0)
        self.assertEqual(compare(img((255,255,255),(255,255,255),(255,255,255)),a,mask)["luma_delta"],255-383/3)

    def test_empty(self):
        a = img((0,0,0))
        self.assertEqual(measure(a,Image.new("L",(1,1))),{"pixels":0})

if __name__ == "__main__":
    unittest.main()
