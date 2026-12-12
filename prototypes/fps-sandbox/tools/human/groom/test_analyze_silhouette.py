import unittest
from PIL import Image
from analyze_silhouette import compare, labels, count, require_pose_alignment


def img(*colors):
    out = Image.new("RGB", (len(colors), 1))
    out.putdata(colors)
    return out


G, B, K = (0, 255, 0), (0, 0, 255), (0, 0, 0)


class Tests(unittest.TestCase):
    def test_partition(self):
        a = labels(img(G, B, K, (0, 30, 0), (0, 100, 100)))
        self.assertEqual([count(a[k]) for k in ("hair", "body", "background")], [1, 1, 2])

    def test_silhouette(self):
        r = compare(img(K, G, G, B), img(G, K, G, G), img(K, K, K, B))
        self.assertEqual(r["silhouette"], {"reference_pixels": 2, "actual_pixels": 2, "missing_pixels": 1, "extra_pixels": 1, "iou": 1/3})

    def test_changes_and_matched_pose(self):
        ref = img(G, B, K, G)
        prev = img(K, G, G, G)
        actual = prev
        r = compare(actual, ref, img(K, B, K, K), prev)
        for k in ("newly_hair", "newly_body", "newly_background"):
            self.assertEqual(r["label_errors"][k]["pixels"], 1)
            self.assertGreater(r["label_errors"][k]["rgb_mae"], 0)
        exact = compare(ref, ref, img(K, B, K, K), prev)
        self.assertEqual(exact["label_errors"]["newly_body"]["rgb_mae"], 0)

    def test_non_temporal_pose_control(self):
        require_pose_alignment(False, img(G), img(G), img(B), img(B), 30, "native")
        with self.assertRaises(ValueError):
            require_pose_alignment(False, img(G), img(K), img(B), img(B), 30, "native")
        require_pose_alignment(True, img(G), img(K), img(B), img(B), 30, "taa")

    def test_empty(self):
        r = compare(img(K), img(K), img(K))
        self.assertIsNone(r["silhouette"]["iou"])
        self.assertIsNone(r["label_errors"]["hair_union"]["rgb_mae"])


if __name__ == "__main__":
    unittest.main()
