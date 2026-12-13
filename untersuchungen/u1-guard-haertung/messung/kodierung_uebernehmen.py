#!/usr/bin/env python3
"""Export einer Kodierung (CSV) pruefen und unveraendert nach rohdaten/ uebernehmen.

Die Kodierseite exportiert je Kodierer eine CSV. Diese Datei wird nicht von Hand bearbeitet:
Das Skript prueft sie und kopiert sie Byte fuer Byte. Danach steht ihr SHA-256 in
messung/SHA256SUMS (nach `auswerten.py --pruefsummen`).

Geprueft wird:
- Struktur: jeder Spaltenname kommt genau einmal vor; jede Zeile hat genau so viele Zellen wie
  die Kopfzeile (zu wenige und zu viele sind ein Fehler; Leerzeilen werden uebersprungen)
- Kopfzeile enthaelt befund_id, primaer, fa
- jede befund_id kommt genau einmal vor und steht in rohdaten/befunde.csv
- primaer ist K1..K8; sekundaer ist leer oder K1..K8; fa ist ja/nein
- mit --vollstaendig: alle Befunde aus befunde.csv sind kodiert
- Pflichtspalten vorschlag_gesehen, primaer_vor_vorschlag, gefolgt (Kodierhilfe-Protokoll)
- vorschlag_gesehen ist nein / vor_wahl / nach_wahl, und die Angaben passen zusammen:
  nein       -> primaer_vor_vorschlag und gefolgt leer (ohne Vorschlag gibt es nichts zu folgen)
  vor_wahl   -> primaer_vor_vorschlag leer (keine Wahl vor dem Vorschlag), gefolgt ja/nein
  nach_wahl  -> primaer_vor_vorschlag K1..K8 (die Wahl vor dem Oeffnen), gefolgt ja/nein
  Die Regeln folgen der Bedeutung der Spalten auf der Kodierseite; das Kodierbuch selbst
  definiert sie nicht.

Grenze: Der Export dokumentiert eine Angabe des Kodierablaufs (was die Kodierseite
protokolliert hat). Er ist kein unabhaengiger Nachweis, dass ein Vorschlag nie sichtbar war.

Aufruf:  python3 kodierung_uebernehmen.py EXPORT.csv ZIEL.csv [--vollstaendig]
Exit 0 = uebernommen, 1 = Export fehlerhaft (nichts geschrieben).
"""
import csv
import hashlib
import io
import pathlib
import shutil
import sys

HIER = pathlib.Path(__file__).resolve().parent
BEFUNDE = HIER.parent / "rohdaten" / "befunde.csv"
KLASSEN = {f"K{i}" for i in range(1, 9)}
GESEHEN = {"nein", "vor_wahl", "nach_wahl"}


def sichtbarkeit(z: dict) -> list:
    """Widersprueche zwischen vorschlag_gesehen, primaer_vor_vorschlag und gefolgt."""
    g, vor, gef = z["vorschlag_gesehen"], z["primaer_vor_vorschlag"], z["gefolgt"]
    if g not in GESEHEN:
        return [f"vorschlag_gesehen {g!r}"]
    if g == "nein":
        return [f"vorschlag_gesehen nein, aber {feld} {wert!r}"
                for feld, wert in (("primaer_vor_vorschlag", vor), ("gefolgt", gef)) if wert]
    fehler = []
    if gef not in ("ja", "nein"):
        fehler.append(f"vorschlag_gesehen {g}, gefolgt {gef!r}")
    if g == "vor_wahl" and vor:
        fehler.append(f"vorschlag_gesehen vor_wahl, aber primaer_vor_vorschlag {vor!r}")
    if g == "nach_wahl" and vor not in KLASSEN:
        fehler.append(f"vorschlag_gesehen nach_wahl, primaer_vor_vorschlag {vor!r}")
    return fehler


def pruefe(roh: bytes, befunde: set, vollstaendig: bool) -> list:
    fehler = []
    try:
        text = roh.decode("utf-8")
    except UnicodeDecodeError:
        return ["Datei ist kein UTF-8"]
    zeilen = [z for z in csv.reader(io.StringIO(text, newline="")) if z]
    kopf = zeilen[0] if zeilen else []
    for name in sorted({s for s in kopf if kopf.count(s) > 1}):
        fehler.append(f"Spalte doppelt: {name}")
    for n, z in enumerate(zeilen[1:], start=2):
        if len(z) != len(kopf):
            fehler.append(f"Zeile {n}: {len(z)} Zellen, Kopfzeile hat {len(kopf)}")
    if fehler:
        return fehler
    leser = [dict(zip(kopf, z)) for z in zeilen[1:]]
    for pflicht in ("befund_id", "primaer", "fa", "vorschlag_gesehen", "primaer_vor_vorschlag", "gefolgt"):
        if pflicht not in kopf:
            fehler.append(f"Spalte fehlt: {pflicht}")
    if fehler:
        return fehler
    gesehen = set()
    for n, z in enumerate(leser, start=2):
        i = z["befund_id"]
        if i in gesehen:
            fehler.append(f"Zeile {n}: {i} doppelt")
        gesehen.add(i)
        if i not in befunde:
            fehler.append(f"Zeile {n}: {i} steht nicht in befunde.csv")
        if z["primaer"] not in KLASSEN:
            fehler.append(f"Zeile {n}: {i} primaer {z['primaer']!r}")
        if z.get("sekundaer", "") not in KLASSEN | {""}:
            fehler.append(f"Zeile {n}: {i} sekundaer {z['sekundaer']!r}")
        if z["fa"] not in ("ja", "nein"):
            fehler.append(f"Zeile {n}: {i} fa {z['fa']!r}")
        fehler += [f"Zeile {n}: {i} {x}" for x in sichtbarkeit(z)]
    if vollstaendig and gesehen != befunde:
        fehler.append(f"nicht vollstaendig: es fehlen {sorted(befunde - gesehen)}")
    return fehler


def main(argv):
    if len(argv) < 3:
        print(__doc__.strip().splitlines()[0]); return 2
    quelle, ziel = pathlib.Path(argv[1]), pathlib.Path(argv[2])
    vollstaendig = "--vollstaendig" in argv
    with open(BEFUNDE, newline="", encoding="utf-8") as f:
        befunde = {z["befund_id"] for z in csv.DictReader(f)}
    roh = quelle.read_bytes()
    fehler = pruefe(roh, befunde, vollstaendig)
    if fehler:
        for x in fehler:
            print("FEHLER", x)
        return 1
    shutil.copyfile(quelle, ziel)
    assert ziel.read_bytes() == roh
    print(f"uebernommen: {ziel.name} sha256 {hashlib.sha256(roh).hexdigest()}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
