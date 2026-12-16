#!/usr/bin/env python3
r"""T3-Pruefung: findet Spuren des internen Betriebs im Veroeffentlichungsumfang von U1.

Veroeffentlicht werden Befunde, Fundstellen im oeffentlichen Repo, Modellnamen und Versionen.
Nicht veroeffentlicht werden interne Ablagen, Lauf- und Materialkennungen, Benutzer- und
Logpfade sowie Ausfuehrungsdetails des Pruefers. Die Muster unten sind allgemein gehalten,
damit die Liste selbst nichts Internes nennt. Namen von Kunden, Personen und Systemen prueft
zusaetzlich das Herkunfts-Gate mit seiner privaten Begriffsliste (werkzeuge/herkunft-check.sh,
lokaler Schritt).

Geprueft werden Inhalte (Textendungen) und Dateinamen (alle Dateien), ohne Ruecksicht auf
Gross- und Kleinschreibung. Jede Zeile wird zusaetzlich normalisiert geprueft, bis sich nichts
mehr aendert, hoechstens vier Stufen: URL-dekodiert (%2F, %2f, auch doppelt kodiert), HTML-Entities aufgeloest (&#47;,
&#x2F;, &sol;), JSON-escaped Schraegstriche (\/) und Backslash-Pfade (C:\Users\..., a\b) als /.

Grenze: T3 ist eine konservative Hilfspruefung, kein Herkunftsbeweis. Die Klasse Logpfad trifft
absolute Pfade mit dem Segment log oder logs (/var/log, /var/log/app.log, auch hinter file://),
also auch allgemeine Beispiele. Relative Pfade (var/log, ./logs, ../log) trifft sie nicht.
http(s)-Links sind ausgenommen; ein Link endet an Leerraum oder an ) ] " ' < > ` , ;, ein
lokaler Pfad direkt dahinter wird weiter geprueft. Massgeblich bleibt das Herkunfts-Gate mit der
privaten Begriffsliste.

Aufruf:  python3 t3_pruefen.py [PFAD ...]
         Standard: untersuchungen/, praxisfaelle/ und changelog.d/ (Berichte, Fallkarten,
         Changelog-Fragmente)
Exit 0 = kein Treffer, 1 = Treffer (Datei:Zeile und Musterklasse), 2 = Pfad fehlt.
"""
import html
import pathlib
import re
import sys
import urllib.parse

MUSTER = {
    "Benutzerpfad": r"/Users/[^/\s]+/|/home/[^/\s]+/|~/Library/|\bLibrary/Logs\b",
    "Logpfad": r"(?<![\w.\\-])/(?:[^/\s]+/)*logs?(?![\w-])",
    "Uebergabedatei": r"\b\d{6}_[A-Z]{2}-[A-Z]{2,4}_",
    "Lauf-ID": r"\b\d{6}-\d{6}-[a-z0-9-]+-[0-9a-f]{8}\b",
    "Materialkennung": r"(?<![0-9a-f])[0-9a-f]{32}(?![0-9a-f])",
    "Ausfuehrung als anderer Benutzer": r"\bsudo\s+-n\b|\b[a-z]+-worker\b",
    "Rueckgabepfad": r"\brueckgabe/",
}
KOMPILIERT = {k: re.compile(m, re.IGNORECASE) for k, m in MUSTER.items()}
# Oeffentliche Links sind kein Logpfad (https://example.org/docs/logs/setup). Der Link endet an
# einer Linkgrenze, damit ein lokaler Pfad direkt dahinter nicht mit verschwindet.
URL = re.compile(r"\bhttps?:/{2}[^\s)\]\"'<>`,;]*", re.IGNORECASE)
ENDUNGEN = {".md", ".csv", ".txt", ".json", ".py", ".sh", ".tsv", ".yml", ".yaml"}


def normalisiere(text: str) -> str:
    """Eine Stufe: HTML-Entities, URL-Kodierung, JSON-escaped und Backslash-Schraegstriche."""
    text = urllib.parse.unquote(html.unescape(text))
    return text.replace("\\/", "/").replace("\\", "/")


def varianten(text: str):
    """Text plus seine normalisierten Formen (bis zu vier Stufen, bis nichts mehr aendert)."""
    yield text
    for _ in range(4):
        neu = normalisiere(text)
        if neu == text:
            return
        text = neu
        yield text


def klassen(text: str):
    gefunden = []
    for form in varianten(text):
        for klasse, m in KOMPILIERT.items():
            ziel = URL.sub(" ", form) if klasse == "Logpfad" else form
            if klasse not in gefunden and m.search(ziel):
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
    pfade = [pathlib.Path(a) for a in argv[1:]] or [repo / "untersuchungen", repo / "praxisfaelle", repo / "changelog.d"]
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
