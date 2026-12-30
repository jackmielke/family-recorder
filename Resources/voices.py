"""Says who is talking while Family Recorder records. The app starts this with the Python in ~/fun/voice-id and stops it
by closing its input. It uses the same voiceprints and the same rule as scribe.py there, so a voice it isn't sure of gets
no name. Everything stays on this Mac and nothing is kept.

In, on stdin: a kind byte, a 4-byte little-endian length, then that many bytes.
  0  sound: 16 kHz mono float32
  1  a finished line: {"id": 3, "words": [[start, end, "text"], ...]} with times in seconds since the first sound
Out, one JSON object a line:
  {"ready": ["Rose", ...]}   {"now": "Rose" | "?" someone else or not sure | "" nobody}
  {"id": 3, "lines": [{"a": 1.2, "p": "Rose" | "", "x": "..."}]}
"""
import json, os, queue, struct, sys, threading

os.environ["HF_HUB_OFFLINE"] = "1"                     # the model is on this Mac already
say_to = os.fdopen(os.dup(1), "w", buffering=1)
os.dup2(2, 1)                                          # libraries that print must not end up between the answers
sys.path.insert(0, os.environ.get("VOICE_HOME", os.path.expanduser("~/fun/voice-id")))
import numpy as np
import torch
import scribe

torch.set_num_threads(2)
SR, STEP, KEEP = scribe.SR, .5, 180                    # looks twice a second, remembers three minutes


def say(o):
    try:
        say_to.write(json.dumps(o) + "\n")
    except BrokenPipeError:
        os._exit(0)


class Sound:
    """The last few minutes, addressed by seconds since the start."""
    def __init__(self):
        self.x, self.start = np.zeros(0, "float32"), 0

    def add(self, b):
        self.x = np.concatenate([self.x, b])
        if len(self.x) > (KEEP + 30) * SR:
            cut = len(self.x) - KEEP * SR
            self.x, self.start = self.x[cut:].copy(), self.start + cut

    @property
    def end(self):
        return (self.start + len(self.x)) / SR

    def who(self, a, b, known):
        o = self.start / SR
        return scribe.match(scribe.embed(self.x, max(0, a - o), b - o), known) if b - o > 0.3 else ""


def utterances(words):
    """The same cut as scribe.py: a new voice can only start after a pause or a sentence."""
    out = []
    for a, b, x in words:
        c = out[-1] if out else None
        if c is None or a - c["b"] > .45 or c["x"].rstrip()[-1:] in tuple(".?!") and c["b"] - c["a"] >= 1:
            out.append({"a": a, "b": b, "x": x})
        else:
            c["x"] += x
            c["b"] = max(c["b"], b)
    return [u for u in out if u["x"].strip()]


def name(us, sound, known):
    for u in us:
        u["p"] = sound.who(u["a"], u["b"], known)
    for q, u, r in zip(us, us[1:], us[2:]):            # a short bit in the middle of one person's words is theirs
        if not u["p"] and q["p"] == r["p"] and u["b"] - u["a"] < scribe.LONG and u["a"] - q["b"] < .5 and r["a"] - u["b"] < .5:
            u["p"] = q["p"]
    lines = []
    for u in us:
        t = " ".join(u["x"].split())
        if lines and lines[-1]["p"] == u["p"]:
            lines[-1]["x"] += " " + t
        else:
            lines.append({"a": round(u["a"], 1), "p": u["p"], "x": t})
    return lines


class Now:
    """Who is talking at this moment. Keeps a name through a short gap, so it doesn't flicker."""
    def __init__(self):
        self.said, self.name, self.at, self.floor = None, "", -9, []

    def look(self, s, known):
        t = s.end
        z = s.x[-SR:]
        db = 10 * np.log10(float((z ** 2).mean()) + 1e-10)
        self.floor = (self.floor + [db])[-120:]
        lo, hi = np.percentile(self.floor, [5, 95])
        talking = db > max(-55, lo + .35 * (hi - lo) if hi - lo > 12 else hi - 12)
        p = ""
        if talking:
            # the short look notices a new voice sooner, the long one is surer
            p = s.who(t - 1.5, t, known) or s.who(t - 3, t, known)
            if p:
                self.name, self.at = p, t
            else:
                p = self.name if t - self.at <= 1.5 else "?"
        if p != self.said:
            self.said = p
            say({"now": p, "t": round(t, 1)})


def main():
    shown = {v: k.capitalize() for k, v in scribe.PEOPLE.items()}
    known = {shown[w]: v for w, v in scribe.prints().items()}
    if not known:
        return
    scribe.embed(np.zeros(SR, "float32"), 0, 1)        # loads the model
    say({"ready": list(known)})
    todo = queue.Queue()

    def read():
        f = sys.stdin.buffer
        while len(h := f.read(5)) == 5:
            k, n = struct.unpack("<BI", h)
            todo.put((k, f.read(n)))
        todo.put(None)

    threading.Thread(target=read, daemon=True).start()
    sound, now, looked = Sound(), Now(), 0
    while (m := todo.get()) is not None:
        if m[0] == 0:
            sound.add(np.frombuffer(m[1], "<f4"))
            # when behind, catch up first: an old answer to "who is talking now" is no use
            if sound.end - looked >= STEP and todo.qsize() < 8 and sound.end >= 1:
                looked = sound.end
                now.look(sound, known)
        else:
            o = json.loads(m[1])
            say({"id": o["id"], "lines": name(utterances(o["words"]), sound, known)})


if __name__ == "__main__":
    main()
