#!/usr/bin/env python3
"""Builds Resources/Study, the Greek and Hebrew words behind each verse, with their meaning in Italian.

Sources, both CC BY 4.0. Download them into a folder of their own; STEPBible asks not to post copies, so they are not here:

- greek.tsv: MACULA Greek, Nestle 1904, by Biblica
  https://github.com/Clear-Bible/macula-greek (Nestle1904/tsv/macula-greek-Nestle1904.tsv)
- hebrew1.txt ... hebrew4.txt: TAHOT, by Tyndale House and STEPBible.org
  https://github.com/STEPBible/STEPBible-Data (Translators Amalgamated OT+NT)
- lexicon.txt: TBESH, same place (Lexicons)

The meanings are in studio.tsv beside this file, one line per word: key, tab, meanings from the commonest.
They were written with the help of AI from the lexicon and the use of each word. Correct them there and run again:

    python3 -I tools/studio.py FOLDER
"""
import collections
import csv
import json
import pathlib
import re
import sys
import unicodedata

here = pathlib.Path(__file__).resolve().parent
out = here.parent / "Resources" / "Study"
riv = here.parent / "Resources" / "Bible" / "riv"

BOOKS = """GEN EXO LEV NUM DEU JOS JDG RUT 1SA 2SA 1KI 2KI 1CH 2CH EZR NEH EST JOB PSA PRO ECC SOL ISA JER LAM EZE DAN HOS
JOE AMO OBA JON MIC NAH HAB ZEP HAG ZEC MAL MAT MAR LUK JOH ACT ROM 1CO 2CO GAL EPH PHI COL 1TH 2TH 1TI 2TI TIT PHM HEB
JAM 1PE 2PE 1JO 2JO 3JO JUD REV""".split()
CODES = {"EZK": "EZE", "SNG": "SOL", "JOL": "JOE", "NAM": "NAH", "JHN": "JOH", "MRK": "MAR", "PHP": "PHI", "JAS": "JAM",
         "1JN": "1JO", "2JN": "2JO", "3JN": "3JO"}
# In a list this long the reader sees some of the verses of each book.
MOST, SOME = 300, 8

# MARK: Italian

bible = {b: json.loads((riv / f"{b}.json").read_text()) for b in BOOKS}
WORD = re.compile(r"[a-zàèéìíòóùú]+")
seen, before = collections.Counter(), collections.defaultdict(collections.Counter)
for chapters in bible.values():
    for verse in (v for c in chapters for v in c):
        words = WORD.findall(verse.lower())
        seen.update(words)
        for a, b in zip(words, words[1:]):
            before[b][a] += 1
FEMALE = set("la una della alla nella dalla sulla questa quella mia tua sua nostra vostra le delle alle nelle dalle queste quelle".split())
MALE = set("il lo un uno del dello al allo nel nello dal dallo sul questo quel quello mio tuo suo nostro vostro i gli dei degli "
           "ai agli nei negli dai dagli questi quei quegli".split())
PLURALS = {"uomo": "uomini", "dio": "dèi", "bue": "buoi", "mano": "mani", "braccio": "braccia", "osso": "ossa",
           "labbro": "labbra", "ginocchio": "ginocchia", "dito": "dita", "miglio": "miglia", "uovo": "uova", "moglie": "mogli"}


def is_female(noun):
    word = noun.lower()
    f, m = (sum(n for a, n in before[word].items() if a in g) for g in (FEMALE, MALE))
    return f > m if f + m else word.endswith(("a", "tà", "tù", "ione", "ice"))


def plural(noun):
    """Only one that the Riveduta itself uses."""
    word, *rest = noun.split(" ")
    if word in PLURALS:
        many = PLURALS[word]
    elif word != word.lower() or len(word) < 3:
        return noun
    else:
        ends = {"io": ["i"], "co": ["chi", "ci"], "go": ["ghi", "gi"], "ca": ["che"], "ga": ["ghe"], "ia": ["ie"],
                "cia": ["ce", "cie"], "gia": ["ge", "gie"]}
        stem, tails = next(((word[:-n], ends[word[-n:]]) for n in (3, 2) if word[-n:] in ends),
                           (word[:-1], {"o": ["i"], "e": ["i"], "a": ["i"] if not is_female(word) else ["e"]}.get(word[-1], [])))
        many = max((stem + t for t in tails), key=lambda w: seen[w], default=word)
        if not seen[many]:
            return noun
    return " ".join([many, *rest])


def article(noun, many):
    word = noun.split(" ")[0]
    first, female = word[0].lower(), is_female(noun.split(" ")[0]) if not many else None
    if many:
        female = is_female(many)
        if female:
            return "le"
        return "gli" if re.match(r"[aeiouhèà]|s[^aeiou]|z|gn|ps|dèi", word.lower()) else "i"
    if first in "aeiouhèà":
        return "l’"
    if female:
        return "la"
    return "lo" if re.match(r"s[^aeiou]|z|gn|ps", word.lower()) else "il"


JOINED = {"in": "ne", "a": "a", "da": "da"}


def join(before, gloss):
    """in + il cielo = nel cielo"""
    m = re.match(r"(il|lo|la|i|gli|le) |l’", gloss)
    if not m or before not in JOINED:
        return f"{before} {gloss}"
    a = m[0].strip()
    a = {"il": "l", "i": "i", "gli": "gli"}.get(a, "l" + a)
    return JOINED[before] + a + ("" if a.endswith("’") else " ") + gloss[m.end():]


def with_article(noun, many=None):
    a = article(noun, many)
    return a + ("" if a == "l’" else " ") + noun


IRREGULAR = {"dire": "diss dic dett", "fare": "fec fac fatt", "essere": "è era eran fu sia son", "venire": "ven vien",
             "andare": "and vad va", "vedere": "ved vid vist", "prendere": "pres prend", "mettere": "mess mis mett",
             "avere": "ho ha hai hann ebbe avev", "uscire": "usc esc", "udire": "ud od", "morire": "mor muo",
             "sapere": "sa sepp sap", "nascere": "nac nat nasc", "vivere": "viv viss", "porre": "pos pon",
             "volere": "vol vuo", "potere": "pot può puo", "scrivere": "scri", "rispondere": "rispo", "stare": "sta ste"}


def matches(sense, words):
    word = max(sense.lower().split(" "), key=len)
    stems = IRREGULAR.get(word, "").split() or [word[:max(3, len(word) - (2 if len(word) <= 6 else 3))]]
    return any(w.startswith(s) and len(w) <= len(word) + 4 for w in words for s in stems)


# MARK: Words

meanings = dict(line.split("\t") for line in (here / "studio.tsv").read_text().splitlines())
meanings = {k: v.split("; ") for k, v in meanings.items()}


class Lexicon:
    """The words of one language, in the order they are met."""

    def __init__(self):
        self.ids, self.rows, self.places, self.counts = {}, [], [], []

    def id(self, key, lemma, translit, strong, kind):
        if key not in self.ids:
            self.ids[key] = len(self.rows)
            self.rows.append([lemma, translit, strong, collections.Counter(), meanings[key]])
            self.places.append({})
            self.counts.append(collections.Counter())
        i = self.ids[key]
        self.rows[i][3][kind] += 1
        return i

    def met(self, i, book, verse):
        self.places[i][BOOKS.index(book) * 1000000 + verse] = True
        self.counts[i][BOOKS.index(book)] += 1

    def write(self, name):
        verses = []
        for places in self.places:
            places = sorted(places)
            if len(places) > MOST:
                shelves = collections.defaultdict(list)
                for p in places:
                    shelves[p // 1000000].append(p)
                places = [s[i * len(s) // min(SOME, len(s))] for s in shelves.values() for i in range(min(SOME, len(s)))]
            verses.append(places)
        save(name, {
            "lemma": [r[0] for r in self.rows], "translit": [r[1] for r in self.rows], "strong": [r[2] for r in self.rows],
            "kind": [r[3].most_common(1)[0][0] for r in self.rows], "senses": [r[4] for r in self.rows],
            "books": [[x for pair in sorted(c.items()) for x in pair] for c in self.counts], "verses": verses})


def save(name, data):
    out.mkdir(exist_ok=True)
    (out / f"{name}.json").write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")))


def write_book(book, words):
    """words: (chapter, verse, (text, translit, lemma, form, gloss)), in the order of the original."""
    forms, notes = {}, {}
    chapters = [[[] for _ in c] for c in bible[book]]
    for c, v, (text, translit, lemma, note, gloss) in words:
        form = (text, translit, lemma, notes.setdefault(note, len(notes)), gloss)
        chapters[c - 1][v - 1].append(forms.setdefault(form, len(forms)))
    text, translit, lemma, note, gloss = map(list, zip(*forms))
    # "ad acqua", "ed essere".
    gloss = [re.sub(r"\b(a|e)(?= \1)", r"\1d", g) for g in gloss]
    save(book, {"text": text, "translit": translit, "lemma": lemma, "note": note, "gloss": gloss,
                "notes": list(notes), "verses": chapters})


def verse_words(book, c, v):
    return set(WORD.findall(bible[book][c - 1][v - 1].lower()))


PLAIN = {"in": "ne", "di": "de", "a": "a", "da": "da", "su": "su"}


def sense(key, words):
    options = meanings[key]
    # "nel" says "in" as well.
    if options[0] in PLAIN and any(re.fullmatch(PLAIN[options[0]] + "(l|i|llo|lla|lle|gli|ll)", word) for word in words):
        return options[0]
    return next((s for s in options if matches(s, words)), options[0])


# MARK: Greek

LETTERS = dict(zip("αβγδεζηθικλμνξοπρσςτυφχψω",
                   "a b g d e z ē th i k l m n x o p r s s t y ph ch ps ō".split()))
CASES = {"nominative": "nominativo", "genitive": "genitivo", "dative": "dativo", "accusative": "accusativo", "vocative": "vocativo"}
GENDERS = {"masculine": "maschile", "feminine": "femminile", "neuter": "neutro"}
NUMBERS = {"singular": "singolare", "plural": "plurale"}
PERSONS = {"first": "1ª", "second": "2ª", "third": "3ª"}
TENSES = {"aorist": "aoristo", "present": "presente", "imperfect": "imperfetto", "future": "futuro", "perfect": "perfetto",
          "pluperfect": "piuccheperfetto"}
VOICES = {"active": "attivo", "passive": "passivo", "middle": "medio", "middlepassive": "medio-passivo"}
MOODS = {"indicative": "indicativo", "participle": "participio", "infinitive": "infinito", "imperative": "imperativo",
         "subjunctive": "congiuntivo", "optative": "ottativo"}
DEGREES = {"superlative": "superlativo", "comparative": "comparativo"}
KINDS = {"noun": "nome", "verb": "verbo", "det": "articolo", "conj": "congiunzione", "pron": "pronome", "prep": "preposizione",
         "adj": "aggettivo", "adv": "avverbio", "ptcl": "particella", "num": "numero", "intj": "interiezione"}
PRONOUNS = {
    "ἐγώ": {"singular": ("io", "me"), "plural": ("noi", "noi")},
    "σύ": {"singular": ("tu", "te"), "plural": ("voi", "voi")},
}


def romanize(text):
    marks = unicodedata.normalize("NFD", text)
    out, rough = "", "\u0314" in marks
    letters = [c for c in marks.lower() if c in LETTERS or c == "\u0308"]
    for i, c in enumerate(letters):
        if c == "\u0308":
            continue
        near = letters[i - 1] if i else ""
        after = letters[i + 1] if i + 1 < len(letters) else ""
        if c == "υ" and near and near in "αεηο" and after != "\u0308":
            out += "u"
        elif c == "γ" and after and after in "γκξχ":
            out += "n"
        else:
            out += LETTERS[c]
    if rough:
        out = out[0] + "h" + out[1:] if out[0] == "r" else "h" + out
    return out.capitalize() if text[:1].isupper() else out


def greek_note(r):
    place = " ".join(filter(None, (CASES.get(r["case"]), GENDERS.get(r["gender"]), NUMBERS.get(r["number"]))))
    if r["mood"]:
        head = " ".join(filter(None, (MOODS[r["mood"]], TENSES.get(r["tense"]), VOICES.get(r["voice"]))))
        if r["person"]:
            place = f"{PERSONS[r['person']]} persona {NUMBERS[r['number']]}"
        return ", ".join(filter(None, (head, place)))
    person = f"{PERSONS[r['person']]} persona" if r["person"] and r["class"] == "pron" else ""
    return ", ".join(filter(None, (person, DEGREES.get(r["degree"]), place)))


def pronoun(r, after):
    """After a preposition the case is already said by it."""
    lemma, many, female = r["lemma"], r["number"] == "plural", r["gender"] == "feminine"
    if lemma == "αὐτός":
        top, low = ("essi", "loro") if many else ("ella", "lei") if female else ("esso", "esso") if r["gender"] == "neuter" else ("egli", "lui")
    else:
        top, low = PRONOUNS[lemma][r["number"]]
    if r["case"] == "nominative":
        return top
    return low if after else {"genitive": "di ", "dative": "a "}.get(r["case"], "") + low


THESE = {"οὗτος": ("questo", "questa", "questi", "queste"), "ὅδε": ("questo", "questa", "questi", "queste"),
         "ἐκεῖνος": ("quello", "quella", "quelli", "quelle")}


def riveduta(book, c, v, r):
    """The few verses that the Riveduta divides in another way."""
    word = int(r["ref"].split("!")[1])
    if (book, c, v) == ("REV", 12, 18):
        return book, 13, 1
    if (book, c, v) == ("3JO", 1, 15):
        return book, 1, 14
    if (book, c) == ("2CO", 13) and (v == 13 or v == 12 and word > 5):
        return book, 13, v + 1
    if (book, c, v) == ("ACT", 19, 40) and word > 21:
        return book, 19, 41
    return book, c, v


def greek(folder):
    lexicon, books = Lexicon(), collections.defaultdict(list)
    with open(folder / "greek.tsv", encoding="utf-8") as f:
        verses = collections.OrderedDict()
        for r in csv.DictReader(f, delimiter="\t", quoting=csv.QUOTE_NONE):
            book, c, v = re.match(r"(\w+) (\d+):(\d+)", r["ref"]).groups()
            place = riveduta(CODES.get(book, book), int(c), int(v), r)
            verses.setdefault(place, []).append(r)
    # The short ending of Mark, which the Riveduta does not have.
    del verses["MAR", 16, 99]
    for (book, c, v), rows in verses.items():
        words = verse_words(book, c, v)
        keys = [f"G{r['strong'].zfill(4)}|{r['lemma']}" for r in rows]
        glosses = []
        for i, r in enumerate(rows):
            gloss = sense(keys[i], words)
            if r["class"] == "noun" and r["type"] == "common" and r["number"] == "plural":
                gloss = plural(gloss)
            if r["lemma"] in ("αὐτός", "ἐγώ", "σύ") and r["case"] and r["number"]:
                gloss = pronoun(r, i > 0 and rows[i - 1]["class"] == "prep")
            if r["lemma"] in THESE and r["gender"]:
                gloss = THESE[r["lemma"]][(r["number"] == "plural") * 2 + (r["gender"] == "feminine")]
                # On its own ταῦτα is "queste cose", beside its noun "questi".
                beside = (o for o in rows[max(i - 1, 0):i + 2] if o is not r and o["class"] in ("noun", "det"))
                if (r["gender"], r["number"]) == ("neuter", "plural") and not any((o["gender"], o["number"]) == ("neuter", "plural") for o in beside):
                    gloss = gloss[:-1] + "e cose"
            glosses.append(gloss)
        for i, r in enumerate(rows):
            if r["class"] == "det" and r["lemma"] == "ὁ":
                same = lambda o: all(o[k] == r[k] for k in ("case", "gender", "number"))
                noun = next((j for j in range(i + 1, min(i + 6, len(rows))) if rows[j]["class"] == "noun" and same(rows[j])), None)
                if noun is None:
                    glosses[i] = {"feminine": ("la", "le")}.get(r["gender"], ("il", "i"))[r["number"] == "plural"]
                else:
                    one = sense(keys[noun], words)
                    glosses[i] = article(glosses[noun], one if glosses[noun] != one else None)
            name = r["type"] == "proper"
            strong = re.match(r"\d*", r["strong"])[0]
            word = lexicon.id(keys[i], r["lemma"], romanize(r["lemma"]), f"G{strong}", "nome proprio" if name else KINDS[r["class"]])
            lexicon.met(word, book, c * 1000 + v)
            text = r["text"].strip(" ,.;·:—()[]")
            books[book].append((c, v, (text, romanize(text), word, greek_note(r), glosses[i])))
    for book, words in books.items():
        write_book(book, words)
    lexicon.write("greek")


# MARK: Hebrew

STEMS = {"H": {"q": "qal", "N": "nifal", "p": "piel", "P": "pual", "h": "hifil", "H": "hofal", "t": "hitpael", "o": "polel",
               "O": "polal", "r": "hitpolel", "m": "poel", "M": "poal", "k": "palel", "K": "pulal", "Q": "qal passivo",
               "l": "pilpel", "L": "polpal", "f": "hitpalpel", "D": "nitpael", "j": "pealal", "i": "pilel", "u": "hotpaal",
               "c": "tifil", "v": "hishtafel", "w": "nitpalel", "y": "nitpoel", "z": "hitpoel"},
         "A": {"q": "peal", "Q": "peil", "u": "hitpeel", "p": "pael", "P": "itpaal", "M": "hitpaal", "a": "afel", "h": "hafel",
               "s": "safel", "e": "shafel", "H": "hofal", "i": "itpeel", "t": "hishtafel", "v": "ishtafel", "w": "hitafel",
               "o": "polel", "z": "itpoel", "r": "hitpolel", "f": "hitpalpel", "b": "hefal", "c": "tifel", "m": "poel",
               "l": "palpel", "L": "itpalpel", "O": "itpolel", "G": "ittafal"}}
ASPECTS = {"p": "perfetto", "i": "imperfetto", "w": "imperfetto narrativo", "q": "perfetto consecutivo", "u": "imperfetto con «e»",
           "r": "participio attivo", "s": "participio passivo", "v": "imperativo", "j": "iussivo", "h": "coortativo",
           "c": "infinito costrutto", "a": "infinito assoluto"}
GENDER = {"m": "maschile", "f": "femminile", "b": "maschile o femminile", "c": "", "x": ""}
NUMBER = {"s": "singolare", "p": "plurale", "d": "duale", "x": ""}
STATE = {"a": "", "c": "stato costrutto", "d": "stato determinato"}
HEBREW_KINDS = {"V": "verbo", "Np": "nome proprio", "N": "nome", "Ac": "numero", "Ao": "numero ordinale", "A": "aggettivo",
                "Pp": "pronome", "P": "pronome", "R": "preposizione", "C": "congiunzione", "c": "congiunzione", "D": "avverbio",
                "To": "segno dell’oggetto", "Tr": "pronome relativo", "Tn": "negazione", "Tm": "dimostrativo",
                "Ti": "particella interrogativa", "Tj": "interiezione", "Ta": "articolo", "Td": "articolo", "T": "particella",
                "S": "suffisso"}
BEFORE = {"H9001": "e", "H9002": "e", "H9003": "in", "H9004": "come", "H9005": "a", "H9006": "da", "H9007": "che", "H9008": "forse"}
PEOPLE = "me te te lui lei noi voi voi loro loro".split()
TITLES = {"H9009", "H9010"}


COUNTS = set("uno due tre quattro cinque sei sette otto nove dieci undici venti trenta quaranta cinquanta sessanta settanta novanta "
             "cento mille diecimila".split())
PLACES = {"fra", "davanti", "dopo", "sopra", "sotto", "per", "eccetto", "in mezzo"}


def hebrew_kind(morph, meaning):
    if morph[:2] == "Ac" and meaning not in COUNTS:
        # The same code marks the words of place and time.
        return "preposizione" if meaning in PLACES else "avverbio"
    return HEBREW_KINDS.get(morph[:2]) or HEBREW_KINDS.get(morph[:1], "particella")


def hebrew_note(morph, language):
    """One part of a word, from codes such as Vqp3ms or Ncfsa."""
    def marks(code):
        return " ".join(filter(None, (table.get(x, "") for x, table in zip(code, (GENDER, NUMBER)))))
    if morph[0] == "V" and len(morph) > 2:
        head = f"{STEMS[language].get(morph[1], '')} {ASPECTS.get(morph[2], '')}".strip()
        rest = morph[3:]
        if rest[:1] in "123" and rest:
            return f"{head}, {rest[0]}ª persona {marks(rest[1:3])}".strip()
        return ", ".join(filter(None, (head, marks(rest[:2]), STATE.get(rest[2:3], ""))))
    if morph[:2] in ("Pp", "Sp") and len(morph) >= 5:
        return f"{morph[2]}ª persona {marks(morph[3:5])}".strip()
    if morph[0] in "NA" and len(morph) > 3 and morph[:2] not in ("Np",):
        return ", ".join(filter(None, (marks(morph[2:4]), STATE.get(morph[4:5], ""))))
    return ""


def vowels(text):
    """Without the marks for chanting and the stresses."""
    return re.sub(r"[\u0591-\u05AF\u05BD\u05BE\u05C0\u05C3/]", "", text).strip()


def tidy(translit):
    """Syllables, stresses and parts of STEP's transliteration run together."""
    return re.sub(r"[./\-\\\s]+", "", translit).lower().lstrip("'’`").strip()


def hebrew_lexicon(folder):
    found = {}
    for line in open(folder / "lexicon.txt", encoding="utf-8"):
        c = line.rstrip("\n").split("\t")
        if len(c) >= 8 and re.match(r"H\d", c[0]) and "=" in c[1]:
            found.setdefault(c[1].split("=")[0].strip(), (c[3], c[4]))
    return found


def hebrew(folder):
    source, lexicon, books = hebrew_lexicon(folder), Lexicon(), collections.defaultdict(list)
    rows, plurals, nouns = [], collections.Counter(), collections.Counter()
    for i in range(1, 5):
        for line in open(folder / f"hebrew{i}.txt", encoding="utf-8"):
            m = re.match(r"([1-3A-Z][A-Za-z]{2})\.(\d+)\.(\d+)(?:\([^)]*\))?#\S+?=\S+\t", line)
            if not m:
                continue
            c = line.rstrip("\n").split("\t")
            strongs = [p for p in c[4].split("\\")[0].split("/")]
            main = next((j for j, p in enumerate(strongs) if "{" in p), None)
            strong = main is not None and re.search(r"\{(H\d+[A-Za-z]?)", strongs[main])
            if not strong or not c[5]:
                # Written in the margin of the manuscripts, with no word in the text.
                continue
            morphs = [p for p in c[5].split("\\")[0].split("/")]
            language, morphs[0] = morphs[0][0], morphs[0][1:]
            morph = morphs[min(main, len(morphs) - 1)]
            short = re.sub(r"[G-Z]$", "", strong[1])
            key = short + ("n" if morph.startswith("Np") else "")
            if morph[:2] == "Nc":
                nouns[key] += 1
                plurals[key] += morph[3:4] in ("p", "d")
            book = CODES.get(m[1].upper(), m[1].upper())
            # The title of a psalm is part of its first verse in the Riveduta.
            rows.append((book, int(m[2]), max(1, int(m[3])), c, strongs, main, strong[1], short, key, morphs, morph, language))
    for book, ch, v, c, strongs, main, strong, short, key, morphs, morph, language in rows:
        entry = source.get(strong) or source.get(short) or source.get(short + "G")
        word = lexicon.id(key, vowels(entry[0]), "yahweh" if key == "H3068n" else tidy(entry[1]), f"H{int(re.search(r'[0-9]+', short)[0])}",
                          hebrew_kind(morph, meanings[key][0]))
        lexicon.met(word, book, ch * 1000 + v)
        ids = [re.sub(r"[{}]", "", s)[:5] for s in strongs]
        lead, tail = ids[:main], ids[main + 1:]
        gloss = one = sense(key, verse_words(book, ch, v))
        if morph[:2] == "Nc" and morph[3:4] in ("p", "d") and plurals[key] < nouns[key] * 0.95:
            gloss = plural(one)
        if morph[0] == "S" and "H9020" <= short <= "H9049":
            gloss = PEOPLE[(int(short[1:]) - 9020) % 10]
        if short in ("H0834B", "H0834C", "H0834D"):
            # "Where", "of what", "as": the meaning already holds the preposition.
            lead = lead[:-1]
        has_article = morph[0] == "N" and morph[4:5] == "d" or morph[0] != "S" and any(s in TITLES for s in lead) or morph[0] != "S" and main > 0 and morphs[main - 1] == "Rd"
        person = next((s for s in tail if "H9020" <= s <= "H9049"), None)
        if morph[:2] == "To":
            gloss = "" if person else "(oggetto)"
        if has_article and morph[0] == "N" and gloss[0].islower():
            gloss = with_article(gloss, one if gloss != one else None)
        if person:
            who = PEOPLE[(int(person[1:]) - 9020) % 10]
            gloss = f"{gloss}{' di' if morph[0] == 'N' or morph[2:3] in ('r', 's') else ''} {who}".strip()
        for s in reversed(lead):
            gloss = join(BEFORE[s], gloss) if s in BEFORE else gloss
        notes = [hebrew_note(morph, language)]
        if has_article:
            notes.append("con l’articolo")
        if language == "A":
            notes.append("in aramaico")
        text = vowels(c[1].split("\\")[0])
        books[book].append((ch, v, (text, tidy(c[2].split("\\")[0]), word, ", ".join(filter(None, notes)), gloss)))
    for book, words in books.items():
        write_book(book, words)
    lexicon.write("hebrew")


if __name__ == "__main__":
    folder = pathlib.Path(sys.argv[1])
    greek(folder)
    hebrew(folder)
