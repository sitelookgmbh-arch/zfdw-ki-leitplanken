#!/usr/bin/env python3
"""T3-Pruefung: findet Spuren des internen Betriebs im Veroeffentlichungsumfang von U1.

Veroeffentlicht werden Befunde, Fundstellen im oeffentlichen Repo, Modellnamen und Versionen.
Nicht veroeffentlicht werden interne Ablagen, Lauf- und Materialkennungen, Benutzer- und
Logpfade sowie Ausfuehrungsdetails des Pruefers. Die Muster unten sind allgemein gehalten,
damit die Liste selbst nichts Internes nennt. Namen von Kunden, Personen und Systemen prueft
zusaetzlich das Herkunfts-Gate mit seiner privaten Begriffsliste (werkzeuge/herkunft-check.sh,
lokaler Schritt).

Geprueft werden Inhalte (Textendungen) und Dateinamen (alle Dateien), ohne Ruecksicht auf
Gross- und Kleinschreibung und zusaetzlich URL-dekodiert (%2F, %2f, auch doppelt kodiert).

Aufruf:  python3 t3_pruefen.py [PFAD ...]
         Standard: untersuchungen/ und changelog.d/ (Bericht samt Changelog-Fragment)
Exit 0 = kein Treffer, 1 = Treffer (Datei:Zeile und Musterklasse), 2 = Pfad fehlt.
"""
import pathlib
import re
import sys
import urllib.parse

MUSTER = {
    "Benutzerpfad": r"/Users/[^/\s]+/|/home/[^/\s]+/|~/Library/|\bLibrary/Logs\b",
    "Logpfad": r"(?<![\w.-])/(?:[^/\s]+/)*logs?/",
    "Uebergabedatei": r"\b\d{6}_[A-Z]{2}-[A-Z]{2,4}_",
    "Lauf-ID": r"\b\d{6}-\d{6}-[a-z0-9-]+-[0-9a-f]{8}\b",
    "Materialkennung": r"(?<![0-9a-f])[0-9a-f]{32}(?![0-9a-f])",
    "Ausfuehrung als anderer Benutzer": r"\bsudo\s+-n\b|\b[a-z]+-worker\b",
    "Rueckgabepfad": r"\brueckgabe/",
}
KOMPILIERT = {k: re.compile(m, re.IGNORECASE) for k, m in MUSTER.items()}
ENDUNGEN = {".md", ".csv", ".txt", ".json", ".py", ".sh", ".tsv", ".yml", ".yaml"}


def varianten(text: str):
    """Text plus seine URL-dekodierten Formen (bis zu drei Stufen, bis nichts mehr aendert)."""
    yield text
    for _ in range(3):
        neu = urllib.parse.unquote(text)
        if neu == text:
            return
        text = neu
        yield text


def klassen(text: str):
    gefunden = []
    for form in varianten(text):
        for klasse, m in KOMPILIERT.items():
            if klasse not in gefunden and m.search(form):
                gefunden.append(klasse)
    return gefunden


def dateien(pfade):
    for wurzel in pfade:
        if wurzel.is_file():
            yield wurzel, wurzel.parent
        else:
            for p in sorted(wurzel.rglob("*")):
                if p.is_file():
                    yield p, wurzel


def pruefe(pfade, ausnahme: pathlib.Path):
    treffer = []
    for p, wurzel in dateien(pfade):
        if p.resolve() == ausnahme:
            continue
        name = f"{wurzel.name}/{p.relative_to(wurzel).as_posix()}"
        for klasse in klassen(p.relative_to(wurzel).as_posix()):
            treffer.append(f"{name}: Dateiname: {klasse}")
        if p.suffix.lower() not in ENDUNGEN:
            continue
        # SHA256SUMS enthaelt absichtlich 64-stellige Pruefsummen; 32er-Muster trifft dort nicht.
        for n, zeile in enumerate(p.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            for klasse in klassen(zeile):
                treffer.append(f"{name}:{n}: {klasse}")
    return treffer


def main(argv):
    hier = pathlib.Path(__file__).resolve()
    repo = hier.parents[3]
    pfade = [pathlib.Path(a) for a in argv[1:]] or [repo / "untersuchungen", repo / "changelog.d"]
    fehlend = [p for p in pfade if not p.exists()]
    for p in fehlend:
        print(f"Pfad fehlt: {p}")
    if fehlend:
        return 2
    treffer = pruefe(pfade, hier)
    for t in treffer:
        print("TREFFER", t)
    print(f"T3-Pruefung {', '.join(p.name + ('/' if p.is_dir() else '') for p in pfade)}: {len(treffer)} Treffer")
    return 1 if treffer else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
