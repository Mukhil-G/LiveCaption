import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import wave

import word_latency as latency


class ScorerTests(unittest.TestCase):
    def test_align(self):
        # Prefer the latest whole matching phrase and avoid counting insertions.
        text = "we are here now".split()
        words = "we are here but we are now".split()
        self.assertEqual(set(latency.align(text, words)), {4, 5, 6})

    def test_final_errors(self):
        labels = [{"word": w} for w in "mister <unk> came home".split()]
        self.assertEqual(latency.final_errors(labels, "Mr. Brown came home!"), 0)
        self.assertEqual(latency.final_errors(labels, "Mr. Brown stayed home!"), 1)
        self.assertEqual(latency.final_errors(labels, "Mr. Brown came back home!"), 1)
        self.assertEqual(latency.final_errors(labels, "Mr. Brown came!"), 1)

    def test_deadlines(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(
            latency, "WORK", Path(folder)
        ):
            root = Path(folder)
            labels = [
                dict(
                    word=w,
                    source="example",
                    split="dev_clean",
                    start=i * 500,
                    end=i * 500 + 400,
                )
                for i, w in enumerate("first second third fourth".split())
            ]
            (root / "reference.json").write_text(json.dumps(labels))
            with wave.open(str(root / "replay.wav"), "wb") as wav:
                wav.setparams((1, 2, 16000, 0, "NONE", ""))
                wav.writeframes(bytes(32000 * 3))
            # 'second' is flashed for 100 ms, 'third' is late, 'fourth' is never seen.
            log = root / "test.log"
            log.write_text(
                "FRAME 500 first\nFRAME 1100 first second\nFRAME 1200 first\n"
                "FRAME 2100 first third\nEND 3000\nFINAL first second third fourth\n"
            )
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                latency.score(log)
            self.assertIn(
                "all sustained within 400 ms 1 matched 3 / 4 within 400 ms 2 under 1 s 3",
                out.getvalue(),
            )
            log.write_text(log.read_text().replace("END 3000", "END 1000"))
            with self.assertRaises(ValueError):
                latency.score(log)


if __name__ == "__main__":
    unittest.main()
