#!/usr/bin/env python3
"""Export einer Kodierung (CSV) pruefen und unveraendert nach rohdaten/ uebernehmen.

Die Kodierseite exportiert je Kodierer eine CSV. Diese Datei wird nicht von Hand bearbeitet:
Das Skript prueft sie und kopiert sie Byte fuer Byte. Danach steht ihr SHA-256 in
messung/SHA256SUMS (nach `auswerten.py --pruefsummen`).

Geprueft wird:
- Kopfzeile enthaelt befund_id, primaer, fa
- jede befund_id kommt genau einmal vor und steht in rohdaten/befunde.csv
- primaer ist K1..K8; sekundaer ist leer oder K1..K8; fa ist ja/nein
- mit --vollstaendig: alle Befunde aus befunde.csv sind kodiert
- falls die Spalte vorschlag_gesehen existiert: Werte nur nein / vor_wahl / nach_wahl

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


def pruefe(roh: bytes, befunde: set, vollstaendig: bool) -> list:
    fehler = []
    try:
        text = roh.decode("utf-8")
    except UnicodeDecodeError:
        return ["Datei ist kein UTF-8"]
    leser = csv.DictReader(io.StringIO(text, newline=""))
    kopf = leser.fieldnames or []
    for pflicht in ("befund_id", "primaer", "fa"):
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
        if "vorschlag_gesehen" in kopf and z["vorschlag_gesehen"] not in GESEHEN:
            fehler.append(f"Zeile {n}: {i} vorschlag_gesehen {z['vorschlag_gesehen']!r}")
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
