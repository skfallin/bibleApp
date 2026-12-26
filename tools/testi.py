#!/usr/bin/env python3
"""Builds Resources/Bible from the public domain texts on eBible.org.

Download https://ebible.org/Scriptures/<id>_vpl.zip for ita1927, ita1885 and itafb, unzip each one, then:

    python3 -I tools/testi.py ita1927_vpl.txt ita1885_vpl.txt itafb_vpl.txt

One file per book: a list of chapters, each a list of verses. A verse the edition leaves out is "".
"""
import json, pathlib, re, sys

NOTE = re.compile(r"\s*\([HG]\d+-\d+\)\s*")  # numbering notes such as "(H26-34)", not part of the text
assert NOTE.sub(" ", "fra me e te. (H24-1) Poi").strip() == "fra me e te. Poi"
assert NOTE.sub(" ", "Rabbì (che vuol dire: Maestro)") == "Rabbì (che vuol dire: Maestro)"

root = pathlib.Path(__file__).resolve().parent.parent / "Resources" / "Bible"
for version, source in zip(["riv", "dio", "fbl"], sys.argv[1:], strict=True):
    books = {}
    for line in pathlib.Path(source).read_text(encoding="utf-8-sig").splitlines():
        if not line.strip():
            continue
        code, number, text = re.fullmatch(r"(\w{3}) (\d+:\d+) ?(.*)", line).groups()
        chapter, verse = map(int, number.split(":"))
        chapters = books.setdefault(code, [])
        if chapter == len(chapters) + 1:
            chapters.append([])
        assert chapter == len(chapters), line
        assert verse > len(chapters[-1]), line
        chapters[-1] += [""] * (verse - 1 - len(chapters[-1]))
        chapters[-1].append(NOTE.sub(" ", text).strip())
    folder = root / version
    folder.mkdir(parents=True, exist_ok=True)
    for code, chapters in books.items():
        (folder / f"{code}.json").write_text(
            json.dumps(chapters, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    empty = [f"{c} {i+1}:{j+1}" for c, b in books.items() for i, ch in enumerate(b) for j, v in enumerate(ch) if not v]
    print(version, len(books), "books", sum(len(ch) for b in books.values() for ch in b), "verses", len(empty), "empty")
    print("  ", " ".join(e for e in empty if not e.startswith("SIR")), "| SIR:", sum(e.startswith("SIR") for e in empty))
