#!/usr/bin/env python3
"""Builds Resources/Bible/nta and Resources/Bible/otb from their public sources.

Both are modern Italian Bibles under CC BY-SA 4.0:

- NTA, Nuova Traduzione Aperta: https://nta-nuova-traduzione-aperta.github.io
  (derived from the Open Translation Bible, Italian edition).
- Bibbia Aperta / Open Translation Bible, Italian: https://openbible.uk

Run with:

    python3 -I tools/aperte.py
"""
import concurrent.futures
import json
import pathlib
import urllib.parse
import urllib.request

CODES = [
    "GEN", "EXO", "LEV", "NUM", "DEU", "JOS", "JDG", "RUT", "1SA", "2SA",
    "1KI", "2KI", "1CH", "2CH", "EZR", "NEH", "EST", "JOB", "PSA", "PRO",
    "ECC", "SOL", "ISA", "JER", "LAM", "EZE", "DAN", "HOS", "JOE", "AMO",
    "OBA", "JON", "MIC", "NAH", "HAB", "ZEP", "HAG", "ZEC", "MAL",
    "MAT", "MAR", "LUK", "JOH", "ACT", "ROM", "1CO", "2CO", "GAL", "EPH",
    "PHI", "COL", "1TH", "2TH", "1TI", "2TI", "TIT", "PHM", "HEB", "JAM",
    "1PE", "2PE", "1JO", "2JO", "3JO", "JUD", "REV",
]

NTA_URL = "https://github.com/NTA-nuova-traduzione-aperta/bibbia/releases/latest/download/nta.json"
OTB_TREE_URL = "https://api.github.com/repos/OpenTranslationBible/open-bible/git/trees/main?recursive=1"
OTB_RAW = "https://raw.githubusercontent.com/OpenTranslationBible/open-bible/main/"

root = pathlib.Path(__file__).resolve().parent.parent / "Resources" / "Bible"


def clean(lines):
    return " ".join(" ".join(lines).split())


def build_nta():
    data = json.load(urllib.request.urlopen(NTA_URL, timeout=60))
    books = {}
    for book in data["books"]:
        code = CODES[book["book"] - 1]
        chapters = {}
        for verse in book["verses"]:
            chapters.setdefault(verse["c"], {})[verse["v"]] = clean([verse["x"]])
        books[code] = [
            [verses.get(v, "") for v in range(1, max(verses) + 1)]
            for _, verses in sorted(chapters.items())
        ]
    write("nta", books, data["meta"]["abbr"])


def build_otb():
    tree = json.load(urllib.request.urlopen(OTB_TREE_URL, timeout=60))
    paths = [
        item["path"] for item in tree["tree"]
        if item["type"] == "blob"
        and item["path"].startswith("lang/it-IT/")
        and "/json/" in item["path"]
        and item["path"].endswith(".json")
    ]

    def fetch(path):
        url = OTB_RAW + urllib.parse.quote(path)
        return path, json.load(urllib.request.urlopen(url, timeout=60))

    chapters = {i: {} for i in range(len(CODES))}
    with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
        for path, chapter in pool.map(fetch, paths):
            folder = path.split("/")[2]
            book = int(folder.split(".")[0]) - 1
            verses = {}
            for verse in chapter["verses"]:
                if "verse" not in verse:
                    continue
                lines = [line[2:] if line.startswith("> ") else line for line in verse["text"]]
                verses[verse["verse"]] = clean(lines)
            chapters[book][chapter["chapter"]] = verses

    books = {}
    for i, code in enumerate(CODES):
        books[code] = [
            [verses.get(v, "") for v in range(1, max(verses) + 1)]
            for _, verses in sorted(chapters[i].items())
        ]
    write("otb", books, "Bibbia Aperta")


def write(version, books, name):
    folder = root / version
    folder.mkdir(parents=True, exist_ok=True)
    for code, chapters in books.items():
        (folder / f"{code}.json").write_text(
            json.dumps(chapters, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    empty = [
        f"{code} {c}:{v}"
        for code, chapters in books.items()
        for c, chapter in enumerate(chapters, 1)
        for v, text in enumerate(chapter, 1)
        if not text
    ]
    print(version, name, len(books), "books",
          sum(len(ch) for chapters in books.values() for ch in chapters), "verses",
          len(empty), "empty")


build_nta()
build_otb()
