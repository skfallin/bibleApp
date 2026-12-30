#!/usr/bin/env python3
"""Builds Resources/Study/jesus.json: which part of each verse is spoken by Jesus.

Source: the World English Bible, public domain, whose files mark his words.
Download https://ebible.org/Scriptures/engwebp_usfm.zip, unzip it into a folder of its own, and run:

    python3 -I tools/gesu.py FOLDER

Each verse is chapter * 1000 + number, with the pieces he speaks in thousandths of the English verse.
The app looks for the same pieces in the Italian text: Sources/Speech.swift.
"""
import json
import pathlib
import re
import sys

out = pathlib.Path(__file__).resolve().parent.parent / "Resources" / "Study" / "jesus.json"
CODES = {"JHN": "JOH", "MRK": "MAR"}
TOKEN = re.compile(r"\\c (\d+)|\\v (\d+)|(\\wj\*)|(\\wj )|\\[a-z0-9+]+\*?|([^\\]+)")

books = {}
for path in sorted(pathlib.Path(sys.argv[1]).glob("*.usfm")):
    text = path.read_text("utf-8-sig")
    if "\\wj " not in text:
        continue
    text = re.sub(r"\\f .*?\\f\*|\\x .*?\\x\*", "", text, flags=re.S)
    text = re.sub(r"\\\+?w ([^|\\]*)(\|[^\\]*)?\\\+?w\*", r"\1", text)
    text = re.sub(r"\\(s\d?|d|r|ms\d?|mt\d?|toc\d|h|id|ide|rem|sp)\b[^\n]*", "", text)
    chapter, verse, spoken, verses = 0, 0, False, {}
    for c, v, end, start, words in TOKEN.findall(text):
        if c:
            chapter, verse = int(c), 0
        elif v:
            verse = chapter * 1000 + int(v)
            verses[verse] = []
        elif end or start:
            spoken = bool(start)
        elif verse and re.search(r"\w", words):
            verses[verse].append((spoken, len(" ".join(words.split())) + 1))
    found = {}
    for verse, parts in verses.items():
        whole, at, pieces = sum(n for _, n in parts), 0, []
        for spoken, n in parts:
            a, b = round(1000 * at / whole), round(1000 * (at + n) / whole)
            at += n
            if spoken and pieces and pieces[-1][1] == a:
                pieces[-1][1] = b
            elif spoken:
                pieces.append([a, b])
        if pieces:
            found[verse] = pieces
    code = re.sub(r"[^A-Z0-9]", "", path.name.split("-")[1])[:3]
    books[CODES.get(code, code)] = found

assert set(books) == {"MAT", "MAR", "LUK", "JOH", "ACT", "1CO", "2CO", "1TI", "REV"}, set(books)
assert books["JOH"][3003][0][1] == 1000 and 3002 not in books["JOH"]
out.write_text(json.dumps(books, separators=(",", ":")) + "\n")
print({b: len(v) for b, v in books.items()})
