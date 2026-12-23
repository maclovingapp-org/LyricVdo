#!/usr/bin/env python3
"""Trial, not part of the app: can a Bengali speech model place known lyrics in a sung song?

    script/align_trial.py selftest                        checks the matching alone, needs nothing
    script/align_trial.py run MODEL_FOLDER SONG LYRICS [REFERENCE.lrc]

"run" needs Python 3.12 with torch and transformers, ffmpeg, the macOS voice Piya and a model that is already in
MODEL_FOLDER. It never downloads anything. It prints numbers only; the line times go to SONG.trial.lrc.

How the result is judged, decided before the first run:
1. Generated speech with known line starts must come out within 300 ms. Otherwise the trial itself is broken.
2. The real lyrics must fit the song better than the same lines in reverse order.
3. Lines that repeat should keep the same spacing each time they are sung. This is a hint, not proof.
4. Only a REFERENCE timed by a person says how accurate it is. Useful means 80% of line starts within 300 ms.
"""
import math
import os
import re
import subprocess
import sys
import tempfile
import unicodedata

RATE = 16000
FRAME = 0.02


def align(scores, tokens, blank):
    """The best path of `tokens`, in order, through `scores` (a list of log probabilities per frame).
    Returns (first frame, last frame, mean log probability) for each token."""
    states = [blank]
    for token in tokens:
        states += [token, blank]
    count = len(states)
    if len(scores) < len(tokens):
        raise ValueError("the audio is too short for these lyrics")
    low = -math.inf
    best = [low] * count
    best[0] = scores[0][blank]
    best[1] = scores[0][states[1]]
    came = [bytearray(count)]
    for row in scores[1:]:
        new = [low] * count
        step = bytearray(count)
        for s in range(count):
            value, move = best[s], 0
            if s >= 1 and best[s - 1] > value:
                value, move = best[s - 1], 1
            # The blank between two different tokens may be skipped.
            if s >= 2 and s % 2 == 1 and states[s] != states[s - 2] and best[s - 2] > value:
                value, move = best[s - 2], 2
            if value > low:
                new[s] = value + row[states[s]]
                step[s] = move
        best = new
        came.append(step)
    s = count - 1 if best[-1] >= best[-2] else count - 2
    spans = [None] * len(tokens)
    for frame in range(len(scores) - 1, -1, -1):
        if s % 2 == 1:
            index = s // 2
            first, last, total = spans[index] or (frame, frame, 0.0)
            spans[index] = (frame, last, total + scores[frame][states[s]])
        s -= came[frame][s]
    return [(first, last, total / (last - first + 1)) for first, last, total in spans]


def read_lyrics(path):
    rows = open(path, encoding="utf-8-sig").read().splitlines()
    return [r for r in rows if r.strip() and not re.fullmatch(r"\s*\[[^\]]*\]\s*", r)]


def tokens_for(lines, vocab, composed):
    """Letters as the model spells them. The vocabulary has য় both as one sign and as two, so both are tried."""
    tokens, owner = [], []
    for number, line in enumerate(lines):
        text = unicodedata.normalize("NFC", line)
        if composed:
            for two, one in (("য়", "য়"), ("ড়", "ড়"), ("ঢ়", "ঢ়")):
                text = text.replace(two, one)
        words = ["".join(c for c in word if c in vocab and c not in "|_।") for word in text.split()]
        for character in "|".join(w for w in words if w) + "|":
            tokens.append(vocab[character])
            owner.append(number)
    return tokens, owner


def line_start(letters):
    """After a pause the model often misses the first sound, and a letter without evidence can land anywhere in the
    gap. So the first letter it is at least half sure of sets the start, if that is one of the first four."""
    for skipped, (first, _, score) in enumerate(letters[:4]):
        if score >= math.log(0.5):
            return max(letters[0][0], first - 5 * skipped)
    return letters[0][0]


def place(scores, lines, vocab, blank, composed):
    tokens, owner = tokens_for(lines, vocab, composed)
    space = vocab["|"]
    result = [[] for _ in lines]
    for token, number, span in zip(tokens, owner, align(scores, tokens, blank)):
        if token != space:
            result[number].append(span)
    placed = [(line_start(line) * FRAME, (line[-1][1] + 1) * FRAME, sum(x[2] for x in line) / len(line)) for line in result]
    letters = [x[2] for line in result for x in line]
    return placed, sum(letters) / len(letters)


def repeats(lines, placed):
    """Differences in spacing between neighbouring lines that are sung again later, in seconds."""
    pairs, found = {}, []
    for i in range(len(lines) - 1):
        key = (lines[i], lines[i + 1])
        gap = placed[i + 1][0] - placed[i][0]
        if key in pairs:
            found.append(abs(gap - pairs[key]))
        else:
            pairs[key] = gap
    return sorted(found)


def load_audio(path):
    import numpy
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "1", "-ar", str(RATE), "-"],
                         check=True, capture_output=True).stdout
    return numpy.frombuffer(raw, dtype=numpy.float32).copy()


def listen(model, audio):
    """Log probabilities for the whole song, in 20 s windows that overlap by 4 s, keeping the middle of each."""
    import torch
    hop, size, edge = 320, 20 * RATE, 2 * RATE
    rows = []
    total = len(audio) // hop
    start = 0
    with torch.inference_mode():
        while len(rows) < total:
            left = max(0, start - edge)
            part = torch.from_numpy(audio[left:start + size - edge])
            if len(part) < RATE:
                part = torch.nn.functional.pad(part, (0, RATE - len(part)))
            part = (part - part.mean()) / (part.var() + 1e-7).sqrt()
            out = torch.log_softmax(model(part[None]).logits[0].float(), -1)
            skip = (start - left) // hop
            wanted = min((size - 2 * edge) // hop, total - len(rows))
            kept = out[skip:skip + wanted].tolist()
            # The model gives one frame less than the audio has at the end of a window.
            kept += [kept[-1] if kept else out[-1].tolist()] * (wanted - len(kept))
            rows += kept
            start += size - 2 * edge
    return rows


def control(folder):
    """Six spoken lines with a pause before each, and where each one starts. Faint noise (-60 dB) lies under all of it.
    line_start was designed on other sentences, so these test it."""
    import numpy
    lines = ["গতকাল বাজারে অনেক মানুষ ছিল", "দুপুরে আমরা একসাথে ভাত খাই", "পাহাড়ের ওপারে একটা ছোট গ্রাম আছে",
             "কাল সকালে ট্রেন ধরতে হবে", "বইটা টেবিলের উপরে রেখে দাও", "আমার বন্ধু ভালো গান গাইতে পারে"]
    parts, starts, length = [], [], 0
    for number, line in enumerate(lines):
        path = os.path.join(folder, f"{number}.aiff")
        subprocess.run(["say", "-v", "Piya", "-r", str((130, 175, 210)[number % 3]), "-o", path, line], check=True)
        voice = load_audio(path)
        loud = numpy.flatnonzero(numpy.abs(voice) > 0.02)
        voice = voice[loud[0]:loud[-1] + 1]
        pause = numpy.zeros(int(RATE * (1.5 + number % 3)), dtype=numpy.float32)
        starts.append((length + len(pause)) / RATE)
        parts += [pause, voice]
        length += len(pause) + len(voice)
    parts.append(numpy.zeros(RATE, dtype=numpy.float32))
    audio = numpy.concatenate(parts)
    noise = numpy.random.default_rng(1).normal(0, 0.001, len(audio))
    return lines, starts, (audio + noise).astype(numpy.float32)


def summary(errors):
    errors = sorted(errors)
    close = sum(e <= 0.3 for e in errors)
    return f"median {errors[len(errors) // 2] * 1000:.0f} ms, worst {errors[-1] * 1000:.0f} ms, within 300 ms {close}/{len(errors)}"


def run(folder, song, lyrics, reference=None):
    os.environ["HF_HUB_OFFLINE"] = "1"
    import json
    from transformers import Wav2Vec2ForCTC
    vocab = json.load(open(os.path.join(folder, "vocab.json"), encoding="utf-8"))
    model = Wav2Vec2ForCTC.from_pretrained(folder, local_files_only=True).eval()
    blank = model.config.pad_token_id
    with tempfile.TemporaryDirectory() as temporary:
        spoken, starts, audio = control(temporary)
    scores = listen(model, audio)
    tries = []
    for composed in (True, False):
        placed, fit = place(scores, spoken, vocab, blank, composed)
        tries.append((fit, composed, [abs(p[0] - s) for p, s in zip(placed, starts)]))
    _, composed, errors = max(tries)
    print("CONTROL speech:", summary(errors))
    if max(errors) > 0.3:
        sys.exit("The control failed, so the song would say nothing.")
    lines = read_lyrics(lyrics)
    scores = listen(model, load_audio(song))
    placed, fit = place(scores, lines, vocab, blank, composed)
    _, wrong = place(scores, lines[::-1], vocab, blank, composed)
    print(f"SONG {len(lines)} lines, fit {fit:.2f}, lines in reverse order {wrong:.2f} (nearer 0 is better)")
    spacing = repeats(lines, placed)
    if spacing:
        print("REPEATED lines, difference in spacing:", summary(spacing))
    with open(song + ".trial.lrc", "w", encoding="utf-8") as file:
        for line, (start, _, _) in zip(lines, placed):
            file.write(f"[{int(start // 60):02d}:{start % 60:05.2f}]{line}\n")
    if reference:
        known = [int(m[1]) * 60 + float(m[2]) for m in re.finditer(r"^\[(\d+):(\d+(?:\.\d+)?)\]\s*\S", open(reference, encoding="utf-8-sig").read(), re.M)]
        if len(known) != len(lines):
            sys.exit(f"The reference has {len(known)} lines and the lyrics {len(lines)}.")
        print("ACCURACY against the reference:", summary([abs(p[0] - k) for p, k in zip(placed, known)]))
    else:
        print("ACCURACY unknown: no reference times")


def selftest():
    def frames(path, size=4):
        return [[math.log(0.91) if i == t else math.log(0.03) for i in range(size)] for t in path]
    spans = align(frames([0, 0, 1, 1, 0, 2, 3, 3, 0]), [1, 2, 3], 0)
    assert [s[:2] for s in spans] == [(2, 3), (5, 5), (6, 7)], spans
    # The same letter twice needs a blank between.
    assert [s[:2] for s in align(frames([1, 0, 1, 0]), [1, 1], 0)] == [(0, 0), (2, 2)]
    vocab = {c: i for i, c in enumerate("_|abc")}
    path = [0] * 50 + [2, 0, 3, 1] + [0] * 100 + [4, 2, 1] + [0] * 20
    placed, fit = place(frames(path, 5), ["ab", "ca"], vocab, 0, True)
    assert abs(placed[0][0] - 1.0) < 1e-9 and abs(placed[1][0] - 154 * FRAME) < 1e-9, placed
    assert fit > place(frames(path, 5), ["ca", "ab"], vocab, 0, True)[1]
    sure, unsure = math.log(0.9), math.log(0.01)
    assert line_start([(10, 10, unsure), (90, 92, sure)]) == 85 and line_start([(10, 10, sure), (90, 92, sure)]) == 10
    assert line_start([(88, 88, unsure), (90, 92, sure)]) == 88 and line_start([(10, 10, unsure)] * 4 + [(90, 92, sure)]) == 10
    both = {"য": 2, "়": 3, "য়": 4, "|": 1}
    assert tokens_for(["য়"], both, True)[0] == [4, 1] and tokens_for(["য়"], both, False)[0] == [2, 3, 1]
    assert repeats(["a", "b", "x", "a", "b"], [(0,), (2,), (5,), (9,), (11.5,)]) == [0.5]
    print("selftest passed")


if __name__ == "__main__":
    if sys.argv[1:] == ["selftest"]:
        selftest()
    elif len(sys.argv) in (5, 6) and sys.argv[1] == "run":
        run(*sys.argv[2:])
    else:
        sys.exit(__doc__)
