"""Cases found on real pictures: outlines must move, protected things must not."""
import os, sys, unittest
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "scripts"))
try:
    import numpy as np
    import alive_motion as M
except ImportError:
    np = None


@unittest.skipIf(np is None, "needs numpy and Pillow")
class Outline(unittest.TestCase):
    def test_label_reaches_past_the_edge_but_not_into_protected(self):
        hair, face = np.zeros((200, 400), bool), np.zeros((200, 400), bool)
        hair[40:160, 100:200] = True
        face[40:160, 201:260] = True
        out, _ = M.compose([("hair", hair)], [face], (400, 200))
        self.assertEqual(out[150, 98, 0], 32)          # just outside the old edge
        self.assertGreater(out[150, 98, 1], 100)
        self.assertEqual(out[150, 210, 0], 0)          # the face stays still


if __name__ == "__main__":
    unittest.main()
