#!/usr/bin/env python3
"""T3-Pruefung: findet Spuren des internen Betriebs in untersuchungen/.

Veroeffentlicht werden Befunde, Fundstellen im oeffentlichen Repo, Modellnamen und Versionen.
Nicht veroeffentlicht werden interne Ablagen, Lauf- und Materialkennungen, Benutzer- und
Logpfade sowie Ausfuehrungsdetails des Pruefers. Die Muster unten sind allgemein gehalten,
damit die Liste selbst nichts Internes nennt. Namen von Kunden, Personen und Systemen prueft
zusaetzlich das Herkunfts-Gate mit seiner privaten Begriffsliste (werkzeuge/herkunft-check.sh,
lokaler Schritt).

Aufruf:  python3 t3_pruefen.py [VERZEICHNIS]     Standard: untersuchungen/
Exit 0 = kein Treffer, 1 = Treffer (Datei:Zeile und Musterklasse), 2 = Verzeichnis fehlt.
"""
import pathlib
import re
import sys

MUSTER = {
    "Benutzerpfad": r"/Users/[^/\s]+/|/home/[^/\s]+/|~/Library/|\bLibrary/Logs\b",
    "Uebergabedatei": r"\b\d{6}_[A-Z]{2}-[A-Z]{2,4}_",
    "Lauf-ID": r"\b\d{6}-\d{6}-[a-z0-9-]+-[0-9a-f]{8}\b",
    "Materialkennung": r"(?<![0-9a-f])[0-9a-f]{32}(?![0-9a-f])",
    "Ausfuehrung als anderer Benutzer": r"\bsudo\s+-n\b|\b[a-z]+-worker\b",
    "Rueckgabepfad": r"\brueckgabe/",
}
ENDUNGEN = {".md", ".csv", ".txt", ".json", ".py", ".sh", ".tsv"}


def pruefe(wurzel: pathlib.Path, ausnahme: pathlib.Path):
    treffer = []
    for p in sorted(wurzel.rglob("*")):
        if not p.is_file() or p.suffix not in ENDUNGEN or p.resolve() == ausnahme:
            continue
        # SHA256SUMS enthaelt absichtlich 64-stellige Pruefsummen; 32er-Muster trifft dort nicht.
        for n, zeile in enumerate(p.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            for klasse, m in MUSTER.items():
                if re.search(m, zeile):
                    treffer.append(f"{p.relative_to(wurzel)}:{n}: {klasse}")
    return treffer


def main(argv):
    hier = pathlib.Path(__file__).resolve()
    wurzel = pathlib.Path(argv[1]) if len(argv) > 1 else hier.parents[2]
    if not wurzel.is_dir():
        print(f"Verzeichnis fehlt: {wurzel}")
        return 2
    treffer = pruefe(wurzel, hier)
    for t in treffer:
        print("TREFFER", t)
    print(f"T3-Pruefung {wurzel.name}/: {len(treffer)} Treffer")
    return 1 if treffer else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
