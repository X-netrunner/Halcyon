"""Alive wallpaper worker: python3 tests/test_alive.py  (no downloads, no GPU)."""
import importlib.util, json, os, signal, subprocess, sys, tempfile, time, unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent.parent / "scripts/alive.py"
spec = importlib.util.spec_from_file_location("alive", SCRIPT)
A = importlib.util.module_from_spec(spec)
spec.loader.exec_module(A)


class Hardware(unittest.TestCase):
    def test_nvidia_6gb(self):
        hw = A.detect("NVIDIA GeForce RTX 4050 Laptop GPU, 6141, 5800\n", drm="/none", kfd="/none")
        self.assertEqual((hw["backend"], A.level_for(hw)), ("cuda", "mid"))
        self.assertEqual(A.ladder(hw, "mid"), [("cuda", 756), ("cuda", 518), ("cuda", 392), ("cpu", 518)])

    def test_big_full_and_none(self):
        big = A.detect("RTX 4080, 16376, 16000", drm="/none", kfd="/none")
        self.assertEqual(A.level_for(big), "high")
        self.assertEqual(A.level_for(big, "cpu"), "cpu")
        self.assertEqual(A.ladder(dict(big, free=300), "high")[0][0], "cpu")
        none = A.detect("", drm="/none", kfd="/none")
        self.assertEqual((none["backend"], A.level_for(none, "high")), ("cpu", "cpu"))

    def test_amd(self):
        with tempfile.TemporaryDirectory() as d:
            dev = Path(d, "card0/device")
            dev.mkdir(parents=True)
            (dev / "vendor").write_text("0x1002\n")
            (dev / "mem_info_vram_total").write_text(str(8 << 30))
            (dev / "mem_info_vram_used").write_text(str(1 << 30))
            hw = A.detect("", drm=d, kfd=d)
            self.assertEqual((hw["backend"], hw["total"], hw["free"]), ("rocm", 8192, 7168))
            (dev / "mem_info_vram_total").write_text(str(512 << 20))
            self.assertEqual(A.detect("", drm=d, kfd=d)["backend"], "cpu")


class Progress(unittest.TestCase):
    def test_pip_lines(self):
        p = A.pip_parser()
        self.assertIsNone(p("Collecting torch"))
        self.assertIsNone(p("  Downloading torch-2.15.0-cp314-none-manylinux.whl (900 MB)"))
        self.assertEqual(p("Progress 262144 of 1000000"), ("Downloading packages", "torch", 262144, 1000000))
        self.assertEqual(p("Installing collected packages: torch")[2:], (0, 0))


class Keys(unittest.TestCase):
    def test_content_and_version(self):
        with tempfile.TemporaryDirectory() as d:
            a, b = Path(d, "a.png"), Path(d, "b.png")
            a.write_bytes(b"same")
            b.write_bytes(b"same")
            first = A.key_for(a)
            self.assertEqual(first, A.key_for(b))
            b.write_bytes(b"other")
            self.assertNotEqual(first, A.key_for(b))
            old, A.PIPELINE = A.PIPELINE, "next"
            self.assertNotEqual(first, A.key_for(a))
            A.PIPELINE = old


sys.path.insert(0, str(SCRIPT.parent))
import alive_motion as M


class Motion(unittest.TestCase):
    def test_spans_and_copies(self):
        self.assertEqual(M.phrase_spans([101, 5, 9, 6, 7, 9, 102], 9), [[1], [3, 4]])
        box = (0.1, 0.1, 0.5, 0.5)
        self.assertEqual(len(M.nms([("hair", 0.9, box), ("hair", 0.5, box), ("water", 0.4, box)], 9)), 2)

    def test_mask_protects_anchors_and_drops_tiny(self):
        try:
            import numpy as np
            import PIL  # noqa: F401
        except ImportError:
            self.skipTest("needs numpy and Pillow")

        def box(x0, y0, x1, y1):
            m = np.zeros((200, 200), bool)
            m[y0:y1, x0:x1] = True
            return m
        rgb, counts = M.compose([("hair", box(20, 20, 120, 150)), ("grass", box(130, 100, 190, 190)),
                                 ("smoke", box(0, 0, 4, 4))], [box(50, 60, 90, 100)], (200, 200))
        self.assertEqual(counts, {"hair": 1, "grass": 1})
        self.assertEqual(int(rgb[80, 70].sum()), 0)                       # the face
        self.assertLess(int(rgb[30, 35, 1]), int(rgb[130, 35, 1]))        # hair: still at the top
        self.assertLess(int(rgb[182, 160, 1]), int(rgb[115, 160, 1]))     # grass: still at the bottom
        empty, none = M.compose([], [], (200, 200))
        self.assertEqual((none, int(empty.max())), ({}, 0))


class Blink(unittest.TestCase):
    def setUp(self):
        try:
            import numpy, PIL  # noqa: F401
        except ImportError:
            self.skipTest("needs numpy and Pillow")
        import alive_blink
        self.B = alive_blink

    def eye(self, rx=30, ry=14, hair=False):
        import numpy as np
        yy, xx = np.mgrid[0:80, 0:140]
        rgb = np.full((80, 140, 3), (235, 200, 180), np.uint8)
        mask = ((xx - 70) / rx) ** 2 + ((yy - 40) / ry) ** 2 <= 1
        rgb[mask] = (250, 250, 250)
        rgb[(xx - 70) ** 2 + (yy - 40) ** 2 <= (ry * 0.8) ** 2] = (50, 40, 90)
        if hair:
            rgb[(xx // 6 % 2 == 0) & ~mask] = (40, 20, 10)
        return rgb, mask

    def test_closes_a_clear_eye(self):
        patch, why = self.B.lid(*self.eye())
        self.assertEqual(why, "")
        self.assertGreater(int(patch[34, 70, 0]), 200)          # where the iris was: skin
        self.assertEqual(int(patch[0, 0, 3]), 0)                 # nothing outside the eye

    def test_leaves_doubtful_eyes_open(self):
        self.assertEqual(self.B.lid(*self.eye(rx=6, ry=3))[1], "too small")
        self.assertEqual(self.B.lid(*self.eye(rx=30, ry=3))[1], "not open")
        self.assertEqual(self.B.lid(*self.eye(hair=True))[1], "covered or turned away")

    def test_both_eyes_or_neither(self):
        ok = (40, object(), "")
        self.assertEqual(self.B.person([ok, ok]), "")
        self.assertEqual(self.B.person([ok, (40, None, "not open")]), "not open")
        self.assertEqual(self.B.person([ok, (15, object(), "")]), "turned away")

    def test_files(self):
        from PIL import Image
        rgb, mask = self.eye()
        with tempfile.TemporaryDirectory() as d:
            base = d + "/k.blink1"
            data = self.B.build(Image.fromarray(rgb), [((0, 0, 140, 80), [(40 / 140, 26 / 80, 100 / 140, 54 / 80)], [mask])], base, [])
            self.assertEqual(data["ready"], 1)
            self.assertTrue(all(0 <= v <= 1 for v in data["people"][0]["rect"]))
            self.assertTrue(Path(base + ".png").exists() and Path(base + ".p0.jpg").exists())


class Worker(unittest.TestCase):
    def run_worker(self, home, *args):
        r = subprocess.run([sys.executable, str(SCRIPT), *args], env=dict(os.environ, HOME=home),
                           capture_output=True, text=True, timeout=60)
        return [json.loads(x) for x in r.stdout.splitlines()]

    def test_asks_first_and_skips_video(self):
        with tempfile.TemporaryDirectory() as h:
            pic = Path(h, "a.png")
            pic.write_bytes(b"x")
            self.assertEqual(self.run_worker(h, "run", str(pic))[-1]["stage"], "need_setup")
            self.assertFalse(Path(h, ".local/share/halcyon/alive/venv").exists())
            self.assertEqual(self.run_worker(h, "run", "/x.mp4")[-1]["stage"], "skipped")
            self.assertEqual(self.run_worker(h, "detect", str(pic))[-1]["stage"], "need_motion")
            self.assertIn(self.run_worker(h, "blink", str(pic), "--level", "cpu")[-1]["stage"], ["skipped"])

    def test_cancel_kills_children_and_part_files(self):
        with tempfile.TemporaryDirectory() as d:
            part = Path(d, "x.part")
            part.write_text("half")
            code = (f"import importlib.util as u,signal\ns=u.spec_from_file_location('a',{str(SCRIPT)!r});a=u.module_from_spec(s);s.loader.exec_module(a)\n"
                    f"signal.signal(signal.SIGTERM,a.stop);a._partial.append({str(part)!r})\n"
                    "a.child(['sh','-c','echo $$; exec sleep 60'],lambda l:print(l,flush=True))")
            p = subprocess.Popen([sys.executable, "-c", code], stdout=subprocess.PIPE, text=True)
            pid = int(p.stdout.readline())
            p.send_signal(signal.SIGTERM)
            self.assertEqual(p.wait(10), 130)
            time.sleep(0.3)
            stat = Path(f"/proc/{pid}/stat")
            self.assertTrue(not stat.exists() or stat.read_text().split()[2] == "Z")
            self.assertFalse(part.exists())
            p.stdout.close()


if __name__ == "__main__":
    unittest.main()
