#!/usr/bin/env python3
"""Generate and score a timed replay of public LibriSpeech clips on macOS."""
import argparse
import array
import json
import math
from pathlib import Path
import random
import subprocess
import wave

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / ".build" / "words"
SPLITS = [("dev_clean", 6), ("dev_other", 7)]
SOURCE = "https://datasets-server.huggingface.co/rows?dataset=gilkeyio%2Flibrispeech-alignments&config=default"


def get(url):
    return subprocess.check_output(
        ["curl", "--proto", "=https", "--max-time", "60", "--retry", "2", "-fsSL", url]
    )


def prepare():
    WORK.mkdir(parents=True, exist_ok=True)
    pcm = array.array("h")
    labels = []
    rng = random.Random(42)
    for split, count in SPLITS:
        response = json.loads(get(f"{SOURCE}&split={split}&offset=0&length={count}"))
        for record in response["rows"]:
            row = record["row"]
            name = row["id"]
            flac = WORK / "clip.flac"
            wav = WORK / "clip.wav"
            flac.write_bytes(get(row["audio"][0]["src"]))
            subprocess.run(
                ["afconvert", "-f", "WAVE", "-d", "LEI16@16000", flac, wav], check=True
            )
            # afconvert may emit WAVE_FORMAT_EXTENSIBLE on older Python.
            raw = wav.read_bytes()
            pos = 12
            while raw[pos : pos + 4] != b"data":
                size = int.from_bytes(raw[pos + 4 : pos + 8], "little")
                pos += 8 + size + (size % 2)
                if pos >= len(raw):
                    raise ValueError("Missing WAV data")
            length = int.from_bytes(raw[pos + 4 : pos + 8], "little")
            clip = array.array("h", raw[pos + 8 : pos + 8 + length])
            offset = len(pcm) / 16000
            labels.extend(
                dict(
                    word=w["word"],
                    start=round(1000 * (offset + w["start"])),
                    end=round(1000 * (offset + w["end"])),
                    source=name,
                    split=split,
                )
                for w in row["words"]
            )
            print(split, name, len(clip) / 16000)
            if split.endswith("_other"):
                # Reproducible low-pass filtered noise at 12 dB SNR per utterance.
                noise = []
                value = 0
                for _ in clip:
                    value = 0.88 * value + rng.gauss(0, 1)
                    noise.append(value)
                scale = math.sqrt(
                    sum(x * x for x in clip) / sum(x * x for x in noise)
                ) * 10 ** (-12 / 20)
                clip = array.array(
                    "h",
                    (
                        min(32767, max(-32768, round(x + scale * y)))
                        for x, y in zip(clip, noise)
                    ),
                )
            pcm.extend(clip)
    pcm.extend([0] * 24000)
    (WORK / "reference.json").write_text(json.dumps(labels))
    with wave.open(str(WORK / "replay.wav"), "wb") as output:
        output.setparams((1, 2, 16000, 0, "NONE", ""))
        output.writeframes(pcm.tobytes())
    print(len(labels), "labels,", len(pcm) / 16000, "seconds")


def normalize(text):
    key = "".join(c for c in text.lower() if c.isalnum())
    return {"mr": "mister", "mrs": "missus", "dr": "doctor"}.get(key, key)


def align(visible, reference):
    """Semi-global alignment. Allow unmatched context on either side of a frame."""

    # Store scores for exact match (+3), insertion/deletion (-2), substitution (-1).
    # A final exact match gets one extra point. When an older phrase and
    # the current phrase compete, prefer a match at the live edge.
    def reward(i):
        return 4 if i == len(visible) - 1 else 3

    scores = [[0] * (len(reference) + 1)]
    for i, word in enumerate(visible):
        row = [-2 * (i + 1)]
        for j, expected in enumerate(reference):
            row.append(
                max(
                    scores[i][j] + (reward(i) if word == expected else -1),
                    row[j] - 2,
                    scores[i][j + 1] - 2,
                )
            )
        scores.append(row)
    i = len(visible)
    j = max(range(len(reference) + 1), key=lambda k: (scores[i][k], k))
    while i and j:
        same = visible[i - 1] == reference[j - 1]
        if scores[i][j] == scores[i - 1][j - 1] + (reward(i - 1) if same else -1):
            if same:
                yield j - 1
            i -= 1
            j -= 1
        elif scores[i][j] == scores[i][j - 1] - 2:
            j -= 1
        else:
            i -= 1


def final_errors(labels, text):
    """Word edit distance. Each untranscribed word can match one arbitrary token."""
    words = [normalize(w) for w in text.split() if normalize(w)]
    row = list(range(len(words) + 1))
    for i, label in enumerate(labels):
        key = normalize(label["word"])
        current = [i + 1]
        for j, token in enumerate(words):
            mismatch = label["word"] != "<unk>" and key != token
            current.append(min(row[j] + mismatch, current[j] + 1, row[j + 1] + 1))
        row = current
    return row[-1]


def score(path):
    labels = json.loads((WORK / "reference.json").read_text())
    first = {}
    visible_since = {}
    sustained = {}
    frames = 0
    final = None
    end = None
    for frame in path.read_text().splitlines():
        if frame.startswith("END "):
            end = int(frame.split()[1])
        if frame.startswith("FINAL "):
            final = frame[6:]
        if not frame.startswith("FRAME "):
            continue
        frames += 1
        _, stamp, text = frame.split(" ", 2)
        now = int(stamp)
        indices = [i for i, w in enumerate(labels) if now - 18000 <= w["start"] <= now]
        visible = [normalize(w) for w in text.split() if normalize(w)]
        reference = [normalize(labels[i]["word"]) for i in indices]
        # A finalized segment and the current rolling window may have a gap.
        # Match the live edge independently so older text cannot obscure it.
        current = {indices[j] for j in align(visible[-8:], reference)}
        # Reject flashes. An update remains on screen until the next one.
        for i, onset in visible_since.items():
            if now - onset >= 200:
                sustained.setdefault(i, onset)
        visible_since = {i: visible_since.get(i, now) for i in current}
        for i in current:
            first.setdefault(i, now)
    if final:
        with wave.open(str(WORK / "replay.wav"), "rb") as source:
            duration = round(source.getnframes() * 1000 / source.getframerate())
        if end is not None and abs(end - duration) > 500:
            raise ValueError("Replay duration does not match reference")
        # The fixture includes 1.5 s of trailing silence.
        for i, onset in visible_since.items():
            if (end or duration) - onset >= 200:
                sustained.setdefault(i, onset)
    if not frames:
        raise ValueError("No visible captions recorded")
    print(path.name, frames, "overlay updates")
    if final:
        total = sum(w["word"] != "<unk>" for w in labels)
        errors = final_errors(labels, final)
        print("Final word edits", errors, "/", total, f"({errors/total:.1%})")
    for split in [name for name, _ in SPLITS] + ["all"]:
        ids = [
            i
            for i, w in enumerate(labels)
            if w["word"] != "<unk>" and (split == "all" or w["split"] == split)
        ]
        times = sorted(max(0, first[i] - labels[i]["end"]) for i in ids if i in first)
        persistent = sum(
            i in sustained and sustained[i] - labels[i]["end"] <= 400 for i in ids
        )
        print(
            split,
            "sustained within 400 ms",
            persistent,
            "matched",
            len(times),
            "/",
            len(ids),
            "within 400 ms",
            sum(t <= 400 for t in times),
            "under 1 s",
            sum(t < 1000 for t in times),
            "p50 p90 p95 max (ms)",
            (
                [times[math.ceil(p * len(times)) - 1] for p in [0.5, 0.9, 0.95, 1]]
                if times
                else []
            ),
        )
    with Path(str(path) + ".tsv").open("w") as output:
        print(
            "index",
            "source",
            "word",
            "end_ms",
            "first_ms",
            "delay_ms",
            sep="\t",
            file=output,
        )
        for i, w in enumerate(labels):
            print(
                i,
                w["source"],
                w["word"],
                w["end"],
                first.get(i, "-"),
                first[i] - w["end"] if i in first else "-",
                sep="\t",
                file=output,
            )

    return final


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--holdout", action="store_true", help="Use independent test split"
    )
    parser.add_argument("logs", nargs="*", type=Path)
    options = parser.parse_args()
    if options.holdout:
        WORK = WORK / "holdout"
        SPLITS = [("test_clean", 10), ("test_other", 10)]
    if not options.logs:
        prepare()
    else:
        results = [score(path) for path in options.logs]
        if not all(results):
            raise SystemExit("Incomplete replay")
        if len(results) > 1:
            if len(set(results)) != 1:
                raise SystemExit("Final transcripts differ")
            print("Identical final transcripts")
