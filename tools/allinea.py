"""Finds which Greek or Hebrew word each Italian word stands for.

Nobody has aligned these translations by hand. The versions in Resources/Bible are read
beside the originals in Resources/Study: words that keep turning up in the same verses, at
about the same point, belong together (IBM Model 1 with a preference for the diagonal).
Writes Resources/Study/greek-links.json and hebrew-links.json:
  links  for each word of the lexicon, the Italian stems that translate it, in millionths
  none   the stems that translate nothing, in millionths
The app reads them in Links (Sources/Study.swift), which must cut the words like `stem`.

Run it again after tools/studio.py, which may renumber the lexicon: python3 tools/allinea.py
"""
import collections, json, math, pathlib, re
from concurrent.futures import ProcessPoolExecutor

ROOT = pathlib.Path(__file__).resolve().parent.parent / "Resources"
VERSIONS = ["riv", "dio", "fbl", "nta", "otb"]
NEW = "MAT MAR LUK JOH ACT ROM 1CO 2CO GAL EPH PHI COL 1TH 2TH 1TI 2TI TIT PHM HEB JAM 1PE 2PE 1JO 2JO 3JO JUD REV".split()
WORD = re.compile(r"[a-zàèéìíòóùú]+")
ACCENTS = str.maketrans("éíóú", "èìòù")
LETTERS = 5
SLOPE = 8     # how much a word prefers the same point of the verse; also in Links
NONE = .08    # how often a word translates nothing; also in Links
ROUNDS = 6
UNTRANSLATED = {"H0853", "H853"}  # the Hebrew object marker


def read(path):
    return json.loads((ROOT / path).read_text())


def stem(word):
    word = word.translate(ACCENTS)
    return word[:LETTERS] if len(word) > LETTERS else word[:-1] if len(word) == LETTERS else word


def stems(text):
    return [stem(w) for w in WORD.findall(text.lower())]


def prior(count, length):
    rows = []
    for j in range(length):
        row = [math.exp(-SLOPE * abs((j + .5) / length - (i + .5) / count)) for i in range(count)]
        total = sum(row) / (1 - NONE)
        rows.append([x / total for x in row])
    return rows


def pairs(books):
    for book in books:
        text = read(f"Study/{book}.json")
        for version in VERSIONS:
            for original, chapter in zip(text["verses"], read(f"Bible/{version}/{book}.json")):
                if len(original) != len(chapter):  # numbered in another way
                    continue
                for forms, verse in zip(original, chapter):
                    if forms and verse:
                        yield [text["lemma"][f] for f in forms], stems(verse)


def train(name, books):
    lexicon = read(f"Study/{name}.json")
    data = list(pairs(books))
    often = collections.Counter(s for _, words in data for s in words)
    commonest = {s for s, _ in often.most_common(150)}
    # What the lexicon says a word means counts like two more verses.
    data += [([i], words) for i, senses in enumerate(lexicon["senses"]) if (words := stems(" ".join(senses)))] * 2
    silent = {i for i, s in enumerate(lexicon["strong"]) if s in UNTRANSLATED}
    priors, odds, none = {}, None, {}
    for step in range(ROUNDS):
        counts, idle = collections.defaultdict(lambda: collections.defaultdict(float)), collections.defaultdict(float)
        for lemmas, words in data:
            size = len(lemmas), len(words)
            if size not in priors:
                priors[size] = prior(*size)
            tables = odds and [odds.get(l, {}) for l in lemmas]
            for s, row in zip(words, priors[size]):
                scores = [x * t.get(s, 1e-7) for x, t in zip(row, tables)] if odds else row
                rest = NONE * none.get(s, 1e-7) if odds else NONE
                total = sum(scores) + rest
                idle[s] += rest / total
                for l, x in zip(lemmas, scores):
                    if x > 1e-3 * total and l not in silent:
                        counts[l][s] += x / total
        if step >= 2:
            # A rare word gathers whatever has no place in its few verses: only what is typical of it stays.
            for found in counts.values():
                total = sum(found.values()) + 1
                for s in list(found):
                    share = found[s] / max(often[s], 1)
                    typical = found[s] / total * share >= .0015 or found[s] >= 15 and share >= .02
                    if not typical or s in commonest and share < .02:
                        idle[s] += found.pop(s)
        odds = {}
        for l, found in counts.items():
            total = sum(found.values()) + 1
            odds[l] = {s: x / total for s, x in found.items() if x > 1e-2}
        total = sum(idle.values()) + 1
        none = {s: x / total for s, x in idle.items() if x > 1e-2}
    whole = lambda table: {s: n for s, x in sorted(table.items()) if (n := round(x * 1e6))}
    result = {"links": [whole(odds.get(i, {})) for i in range(len(lexicon["lemma"]))], "none": whole(none)}
    path = ROOT / f"Study/{name}-links.json"
    path.write_text(json.dumps(result, ensure_ascii=False, separators=(",", ":")))
    return f"{path.name}: {sum(map(len, result['links']))} links, {path.stat().st_size // 1024} KB"


if __name__ == "__main__":
    books = [p.stem for p in (ROOT / "Study").glob("???.json")]
    with ProcessPoolExecutor() as pool:
        for line in pool.map(train, ["greek", "hebrew"], [NEW, sorted(set(books) - set(NEW))]):
            print(line)
