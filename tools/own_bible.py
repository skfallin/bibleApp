#!/usr/bin/env python3
"""Turns your own Nuova Riveduta (the laparola.net PDF), Riveduta 2020 (it_irb20.json)
or CEI 2008 (cei.json) into a file the app can bring in.

The text is under copyright: keep the file for yourself, and never in this repository. The PDF needs poppler
(`brew install poppler`). Run with:

    python3 -I tools/own_bible.py Bibbia.pdf ~/Documents/NuovaRiveduta.json
    python3 -I tools/own_bible.py it_irb20.json ~/Documents/Riveduta2020.json
    python3 -I tools/own_bible.py cei.json ~/Documents/CEI2008.json
"""
import html
import json
import pathlib
import re
import subprocess
import sys
import tempfile

CODES = """GEN EXO LEV NUM DEU JOS JDG RUT 1SA 2SA 1KI 2KI 1CH 2CH EZR NEH EST JOB PSA PRO ECC SOL ISA JER LAM EZE
DAN HOS JOE AMO OBA JON MIC NAH HAB ZEP HAG ZEC MAL MAT MAR LUK JOH ACT ROM 1CO 2CO GAL EPH PHI COL 1TH 2TH 1TI 2TI
TIT PHM HEB JAM 1PE 2PE 1JO 2JO 3JO JUD REV""".split()
CHAPTERS, VERSES = {"nr": 1189, "r20": 1189, "cei": 1338}, {"nr": 31105, "r20": 31106, "cei": 35631}
# The Catholic books, in the order the app has them: the 66 it shares and then the added ones.
CATHOLIC = CODES + "TOB JDT ESG WIS SIR BAR 1MA 2MA".split()
THEIRS = {"SNG": "SOL", "EZK": "EZE", "JOL": "JOE", "NAM": "NAH", "MRK": "MAR", "JHN": "JOH", "PHP": "PHI",
          "JAS": "JAM", "1JN": "1JO", "2JN": "2JO", "3JN": "3JO"}
# Verses the file of the Riveduta 2020 has stuck to the end of the one before: (book, chapter, verse, how it starts).
STUCK = [("GEN", 26, 35, "Esse furono causa"), ("1CH", 8, 40, "I figli di Ulam"), ("1CH", 11, 47, "Eliel, Obed"),
         ("JER", 15, 21, '"E ti libererò'), ("AMO", 3, 14, '"Il giorno che io'), ("1CO", 5, 13, "Quelli di fuori li")]
MATTHEW = CODES.index("MAT")
# The font of the names of the books.
TITLE = 3
# A line of cross references, as in "Ge 28:1–10; Sl 115:15".
REFERENCES = re.compile(r"(?:\d?\s?[A-Z][a-z]{0,3}\b|[\d:;,.–\-—()=\s]|\b(?:e|s|ss|v|vv|cfr|a|b|ecc)\b)+")


def lines(pdf):
    """(page, top, [(text, bold, italic, font)]) for each line of the PDF."""
    with tempfile.TemporaryDirectory() as folder:
        out = pathlib.Path(folder, "a")
        subprocess.run(["pdftohtml", "-xml", "-i", "-q", "-nodrm", pdf, out], check=True, stderr=subprocess.DEVNULL)
        xml = out.with_suffix(".xml").read_text(encoding="utf8")
    found, page = [], 0
    for line in xml.split("\n"):
        if m := re.match(r'<page number="(\d+)"', line):
            page = int(m[1])
        elif m := re.match(r'<text top="(-?\d+)" left="-?\d+"[^>]*?font="(\d+)">(.*)</text>', line):
            text = html.unescape(re.sub("<[^>]+>", "", m[3])).replace("\xa0", " ")
            run, top = (text, "<b>" in m[3], "<i>" in m[3], int(m[2])), int(m[1])
            if found and found[-1][0] == page and abs(found[-1][1] - top) <= 4:
                found[-1][2].append(run)
            else:
                found.append((page, top, [run]))
    return found


class Reading:
    def __init__(self):
        self.books, self.book, self.chapter, self.verse = {}, -1, 0, 0
        self.italics = []

    @property
    def here(self):
        return self.books[CODES[self.book]][self.chapter]

    def add(self, text):
        text = text.strip()
        while m := re.search(r"(?:^|(?<=\s))\[?%d(?=\s|\]|$)" % (self.verse + 1), text):
            self.here[self.verse] += " " + text[:m.start()]
            self.verse += 1
            self.here[self.verse] = "[" if m[0].startswith("[") else ""
            text = text[m.end():].strip()
        self.here[self.verse] += " " + text

    def settle(self, after):
        """Italic paragraphs in a chapter: section titles go, quotations and the headings of the psalms are text."""
        paragraphs, self.italics = [" ".join(p) for p in self.italics], []
        kept = 0
        if CODES[self.book] == "PSA" and self.verse == 1 and len(self.here[1].strip()) < 200 and not re.match(r"2\s", after):
            kept = len(paragraphs)
        elif self.book >= MATTHEW:
            kept = max([i + 1 for i, p in enumerate(paragraphs) if re.search(r'[.,;:!?»"\')]$', p)] or [0])
            if not (re.match(r"%d\s" % (self.verse + 1), after) or REFERENCES.fullmatch(after)
                    or after.startswith("Capitolo") or re.fullmatch(r"\d?[A-Z][a-z]+", after)):
                kept = len(paragraphs)
        for paragraph in paragraphs[:kept]:
            self.add(paragraph)

    def read(self, pdf):
        started, before, last = False, None, None
        for page, top, runs in lines(pdf):
            text = "".join(r[0] for r in runs).strip()
            if not text:
                continue
            italic = all(r[2] or not r[0].strip() for r in runs)
            if self.italics and not italic:
                self.settle(text)
            if runs[0][3] == TITLE:
                self.book += 1
                self.books[CODES[self.book]] = {}
                self.chapter = self.verse = 0
                started, before = False, None
                continue
            if self.book < 0:
                continue
            bold = all(r[1] or not r[0].strip() for r in runs)
            if bold and (m := re.fullmatch(r"(?:Capitolo|Salmo) (\d+)", text)):
                self.chapter, self.verse = int(m[1]), 0
                self.books[CODES[self.book]][self.chapter] = {0: ""}
                started, before, last = False, (page, top), "heading"
                continue
            new = before is None or before[0] != page or top - before[1] > 32
            before = (page, top)
            # The first verse has the name of the book in front, as in "Ge 1:1".
            m = re.match(r"(\d?\s?[A-Z][a-zA-Z]*)\.? (?:(\d+):)?1(?:\s|$)", text)
            if (m and not started and int(m[2] or 1) in (self.chapter, self.chapter + 1)
                    and not (last == "heading" and REFERENCES.fullmatch(text))):
                self.chapter, self.verse = int(m[2] or 1), 1
                self.books[CODES[self.book]][self.chapter] = {1: ""}
                started, last = True, "text"
                self.add(text[m.end():])
            elif not new and last == "references":
                pass
            elif not new and last == "italic" and italic:
                if self.italics:
                    self.italics[-1].append(text)
            elif new and italic:
                last = "italic"
                if started:
                    self.italics.append([text])
            elif new and REFERENCES.fullmatch(text) and re.search(r"\d", text):
                last = "references"
            elif started:
                last = "text"
                self.add(text)
        return {code: [[clean(chapter.get(i, "")) for i in range(1, max(chapter) + 1)] for _, chapter in sorted(chapters.items())]
                for code, chapters in self.books.items()}


def clean(text):
    text = re.sub(r"\s+", " ", re.sub(r"\([A-Z]{2,}\)", "", text))
    return re.sub(r"(?<=[a-zà-ù])– (?=[A-Z])", "–", text.replace("[ ", "[")).strip()


def riveduta_2020(file):
    found = json.loads(pathlib.Path(file).read_text(encoding="utf-8-sig"))
    books = {code: book["chapters"] for code, book in zip(CODES, found, strict=True)}
    for code, chapter, number, start in STUCK:
        verses = books[code][chapter - 1]
        before, after = verses[number - 2].split(" " + start)
        verses[number - 2:number - 1] = [before, start + after]
    # A note of the editors.
    books["PRO"][23][21] = books["PRO"][23][21].replace(" (versetti 23-34)", "")
    return books


def cei(found):
    """A verse takes the number of its label: letters (1a, 1b) stay together, in the order the edition prints them.
    A number the edition skips stays empty."""
    books = {}
    for book in found["books"]:
        code = THEIRS.get(book["id"], book["id"])
        for key, verses in book["chapters"].items():
            into, chapter = code, int(key)
            # Ester has the Greek text in the first ten chapters and the Hebrew one in the other ten.
            if code == "EST":
                into, chapter = ("ESG", chapter) if chapter <= 10 else ("EST", chapter - 10)
            for verse in verses:
                # "25,19" is a verse of the chapter before; "1 (9,22)" also gives the old number of a psalm.
                m = re.fullmatch(r"(?:(\d+),)?(\d+)[a-z]?(?: \(\d+,\d+\))?", verse["label"])
                numbers = books.setdefault(into, {}).setdefault(int(m[1] or chapter), {})
                numbers[int(m[2])] = f'{numbers.get(int(m[2]), "")} {verse["text"]}'
    return {code: [[" ".join(chapter.get(i, "").split()) for i in range(1, max(chapter) + 1)]
                   for _, chapter in sorted(books[code].items())] for code in CATHOLIC}


def main():
    source, out = sys.argv[1:]
    if not source.endswith(".json"):
        version, books = "nr", Reading().read(source)
    else:
        found = json.loads(pathlib.Path(source).read_text(encoding="utf-8-sig"))
        version, books = ("cei", cei(found)) if isinstance(found, dict) else ("r20", riveduta_2020(source))
    for chapter in (c for chapters in books.values() for c in chapters):
        for i in range(len(chapter) - 1):
            # A bracket opened just before a number belongs to the next verse.
            if chapter[i].endswith("["):
                chapter[i], chapter[i + 1] = chapter[i][:-1].strip(), "[" + chapter[i + 1]
    chapters = [c for b in books.values() for c in b]
    verses = [v for c in chapters for v in c]
    # The CEI skips some numbers, and writes a few in the text.
    wrong = [] if version == "cei" else [v for v in verses if not v or re.search(r"\d", v.replace("numero è 666", ""))]
    if list(books) != (CATHOLIC if version == "cei" else CODES) or len(chapters) != CHAPTERS[version] or len(verses) != VERSES[version] or wrong:
        sys.exit(f"Not the file this was made for: {len(books)} books, {len(chapters)} chapters, {len(verses)} verses, {len(wrong)} wrong")
    pathlib.Path(out).expanduser().write_text(json.dumps({"version": version, "books": books}, ensure_ascii=False), encoding="utf8")
    print(f"{len(books)} books, {len(chapters)} chapters, {len(verses)} verses")


if __name__ == "__main__":
    main()
