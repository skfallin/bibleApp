#!/usr/bin/env python3
"""Builds Resources/Study/*-altrove.json, the passages that treat the same theme as each verse.

Source, CC BY: cross_references.txt from https://www.openbible.info/labs/cross-references/ (their zip file).
Download it into a folder of its own:

    python3 -I tools/altrove.py FOLDER

One file for each book: chapters of verses of passages, the most voted first. A passage is two numbers, its first
verse (book * 1000000 + chapter * 1000 + verse) and how many more follow.
"""
import collections
import json
import pathlib
import sys

here = pathlib.Path(__file__).resolve().parent
out = here.parent / "Resources" / "Study"
riv = here.parent / "Resources" / "Bible" / "riv"
MOST = 20

BOOKS = """GEN EXO LEV NUM DEU JOS JDG RUT 1SA 2SA 1KI 2KI 1CH 2CH EZR NEH EST JOB PSA PRO ECC SOL ISA JER LAM EZE DAN HOS
JOE AMO OBA JON MIC NAH HAB ZEP HAG ZEC MAL MAT MAR LUK JOH ACT ROM 1CO 2CO GAL EPH PHI COL 1TH 2TH 1TI 2TI TIT PHM HEB
JAM 1PE 2PE 1JO 2JO 3JO JUD REV""".split()
THEIRS = """Gen Exod Lev Num Deut Josh Judg Ruth 1Sam 2Sam 1Kgs 2Kgs 1Chr 2Chr Ezra Neh Esth Job Ps Prov Eccl Song Isa Jer Lam
Ezek Dan Hos Joel Amos Obad Jonah Mic Nah Hab Zeph Hag Zech Mal Matt Mark Luke John Acts Rom 1Cor 2Cor Gal Eph Phil Col
1Thess 2Thess 1Tim 2Tim Titus Phlm Heb Jas 1Pet 2Pet 1John 2John 3John Jude Rev""".split()
counts = [[len(chapter) for chapter in json.loads((riv / f"{code}.json").read_text())] for code in BOOKS]


def verse(name):
    book, chapter, number = name.split(".")
    book, chapter, number = THEIRS.index(book), int(chapter), int(number)
    # The numbers are those of the Riveduta, but for the last verse of 3 John.
    number = min(number, counts[book][chapter - 1])
    return book, chapter, number


found = collections.defaultdict(dict)
for line in (pathlib.Path(sys.argv[1]) / "cross_references.txt").read_text().splitlines()[1:]:
    source, target, votes = line.split("\t")[:3]
    if int(votes) < 1:
        continue
    first, *last = map(verse, target.split("-"))
    last = last[0] if last else first
    # One that goes into the next chapter stops at the end of its own.
    end = last[2] if last[:2] == first[:2] else counts[first[0]][first[1] - 1]
    start = first[0] * 1_000_000 + first[1] * 1000 + first[2]
    passages = found[verse(source)]
    passages[start] = max(passages.get(start, (0, 0)), (int(votes), max(end - first[2], 0)))

for i, code in enumerate(BOOKS):
    book = []
    for chapter, count in enumerate(counts[i], 1):
        book.append([])
        for number in range(1, count + 1):
            passages = found[i, chapter, number]
            best = sorted(passages, key=lambda start: (-passages[start][0], start))[:MOST]
            book[-1].append([n for start in best for n in (start, passages[start][1])])
    (out / f"{code}-altrove.json").write_text(json.dumps(book, separators=(",", ":")))
