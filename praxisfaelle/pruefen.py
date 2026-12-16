#!/usr/bin/env python3
"""Fallkarten in praxisfaelle/ pruefen: Pflichtfelder, Zahlen gegen ihre Quellen, Woerter.

Geprueft wird je Fallkarte praxisfaelle/pf-NN-<kurzname>/README.md:
  - Titelzeile "# PF-NN: <Aussage>", NN passt zum Ordner; Entscheider-Block;
  - Feldtabelle mit allen Feldern der VORLAGE.md, keine internen Felder (Status, Herkunft,
    Freigabe);
  - alle Abschnitte der Vorlage, im Rot-Beweis ein nicht leerer bash-Block;
  - die Fallkarte steht in der Uebersicht praxisfaelle/README.md;
  - Zahlentabellen (Spalte "Quelle" mit `datei: schluessel`): jeder Wert stimmt mit der Quelle
    unter untersuchungen/u1-guard-haertung/ergebnisse/ ueberein;
  - keine absoluten Woerter (Wortgrenzen, ausser in Zitaten „…“ und in Code), auch in README und
    VORLAGE.

Quellenangaben:
  auswertung.txt: <schluessel>              Wert der Zeile "<schluessel> = <wert>"
  auswertung.txt: anzahl(<schluessel>)      Zahl der durch Leerzeichen getrennten Eintraege
  mutantenkurve.txt: <punkt>: <spalte>[+<spalte>]   Summe der Spalten in der Zeile <punkt>

Aufruf:  python3 praxisfaelle/pruefen.py [REPO]     Standard: Repo dieser Datei
Exit 0 = alles stimmt, 1 = Abweichung (Liste auf stdout). Nur Standardbibliothek.
"""
import csv
import pathlib
import re
import sys

FELDER = ["Fall-ID", "Klasse", "Methode(n)", "These(n)", "Untersuchung", "Belegstärke", "Stand",
          "Verfallsdatum"]
INTERN = ["Status", "Herkunft", "Freigabe"]
ABSCHNITTE = ["Lage", "Fehlannahme", "Wie gefunden", "Wirkung", "Gegenmittel", "Rot-Beweis",
              "Grenzen"]
VERBOTEN = re.compile(r"\b(beweist|garantiert|immer|nie|sicher|konform|zertifiziert|erfüllt)\b",
                      re.IGNORECASE)
ERGEBNISSE = pathlib.Path("untersuchungen/u1-guard-haertung/ergebnisse")


def ohne_zitate_und_code(text):
    text = re.sub(r"```.*?```", " ", text, flags=re.S)
    text = re.sub(r"`[^`]*`", " ", text)
    text = re.sub(r"<!--.*?-->", " ", text, flags=re.S)
    return re.sub(r"„[^“]*“", " ", text)


def woerter(name, text):
    return [f"{name}: absolutes Wort „{w}“" for w in
            sorted({m.group(0) for m in VERBOTEN.finditer(ohne_zitate_und_code(text))})]


def tabellenzeilen(text):
    return [[z.strip() for z in zeile.strip().strip("|").split("|")]
            for zeile in text.splitlines() if zeile.strip().startswith("|")]


def quellwert(repo, angabe):
    """Wert einer Quellenangabe als int; ValueError mit Grund, wenn nicht aufloesbar."""
    datei, _, rest = angabe.partition(":")
    datei, rest = datei.strip(), rest.strip()
    pfad = repo / ERGEBNISSE / datei
    if not pfad.is_file():
        raise ValueError(f"Quelldatei fehlt: {ERGEBNISSE / datei}")
    if datei == "auswertung.txt":
        werte = {}
        for zeile in pfad.read_text(encoding="utf-8").splitlines():
            if " = " in zeile and not zeile.startswith("#"):
                k, _, v = zeile.partition(" = ")
                werte[k.strip()] = v.strip()
        m = re.fullmatch(r"anzahl\((.+)\)", rest)
        schluessel = m.group(1) if m else rest
        if schluessel not in werte:
            raise ValueError(f"Schlüssel fehlt in {datei}: {schluessel}")
        return len(werte[schluessel].split()) if m else int(werte[schluessel])
    if datei == "mutantenkurve.txt":
        punkt, _, spalten = rest.rpartition(":")
        zeilen = {z["punkt"]: z for z in csv.DictReader(pfad.read_text(encoding="utf-8").splitlines())}
        if punkt.strip() not in zeilen:
            raise ValueError(f"Punkt fehlt in {datei}: {punkt.strip()}")
        return sum(int(zeilen[punkt.strip()][s.strip()]) for s in spalten.split("+"))
    raise ValueError(f"unbekannte Quelldatei: {datei}")


def pruefe_fallkarte(repo, karte, uebersicht):
    f = []
    name = str(karte.relative_to(repo))
    text = karte.read_text(encoding="utf-8")
    ordner = karte.parent.name
    m = re.match(r"pf-(\d\d)-[a-z0-9-]+$", ordner)
    if not m:
        return [f"{name}: Ordnername nicht pf-NN-<kurzname>"]
    nr = m.group(1)
    if not re.match(rf"# PF-{nr}: \S", text):
        f.append(f"{name}: Titelzeile nicht „# PF-{nr}: <Aussage>“")
    if "> **Für Entscheider:**" not in text:
        f.append(f"{name}: Entscheider-Block fehlt")
    zeilen = tabellenzeilen(text)
    felder = {z[0]: z[1] if len(z) > 1 else "" for z in zeilen}
    for feld in FELDER:
        if not felder.get(feld, "").strip():
            f.append(f"{name}: Feld „{feld}“ fehlt oder leer")
    if felder.get("Fall-ID", "").strip() not in ("", f"PF-{nr}"):
        f.append(f"{name}: Fall-ID passt nicht zum Ordner (PF-{nr})")
    for feld in INTERN:
        if feld in felder:
            f.append(f"{name}: internes Feld „{feld}“ gehört nicht in die Fallkarte")
    ueberschriften = re.findall(r"^## (.+?)\s*$", text, re.M)
    for a in ABSCHNITTE:
        if a not in ueberschriften:
            f.append(f"{name}: Abschnitt „## {a}“ fehlt")
    rot = re.search(r"^## Rot-Beweis\s*$(.*?)(?=^## |\Z)", text, re.M | re.S)
    if rot and not re.search(r"```bash\n\s*\S", rot.group(1)):
        f.append(f"{name}: Rot-Beweis ohne Befehl (```bash-Block)")
    if f"{ordner}/README.md" not in uebersicht:
        f.append(f"{name}: fehlt in praxisfaelle/README.md")
    # Zahlentabellen: Kopf "| Zahl | Wert | Quelle |"
    kopf = None
    for z in zeilen:
        if z[:3] == ["Zahl", "Wert", "Quelle"]:
            kopf = True
            continue
        if kopf and len(z) == 3 and z[2].startswith("`") and z[2].endswith("`"):
            try:
                soll = quellwert(repo, z[2].strip("`"))
            except ValueError as e:
                f.append(f"{name}: {z[0]}: {e}")
                continue
            if z[1] != str(soll):
                f.append(f"{name}: {z[0]}: Fallkarte {z[1]}, Quelle {soll} ({z[2].strip('`')})")
        elif kopf and not (len(z) >= 1 and set("".join(z)) <= set("-: ")):
            kopf = None
    f += woerter(name, text)
    return f


def pruefe(repo):
    repo = pathlib.Path(repo)
    basis = repo / "praxisfaelle"
    f = []
    for pflicht in ("README.md", "VORLAGE.md"):
        if not (basis / pflicht).is_file():
            f.append(f"praxisfaelle/{pflicht} fehlt")
    if f:
        return f
    uebersicht = (basis / "README.md").read_text(encoding="utf-8")
    vorlage = (basis / "VORLAGE.md").read_text(encoding="utf-8")
    for feld in FELDER:
        if f"| {feld} |" not in vorlage:
            f.append(f"praxisfaelle/VORLAGE.md: Feld „{feld}“ fehlt")
    for a in ABSCHNITTE:
        if f"## {a}" not in vorlage:
            f.append(f"praxisfaelle/VORLAGE.md: Abschnitt „## {a}“ fehlt")
    f += woerter("praxisfaelle/README.md", uebersicht)
    f += woerter("praxisfaelle/VORLAGE.md", vorlage)
    karten = sorted(basis.glob("pf-*/README.md"))
    if not karten:
        f.append("praxisfaelle/: keine Fallkarte")
    for karte in karten:
        f += pruefe_fallkarte(repo, karte, uebersicht)
    return f


def main():
    repo = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parent.parent)
    fehler = pruefe(repo)
    if fehler:
        print("Praxisfälle — Abweichungen:")
        for x in fehler:
            print("  " + x)
        return 1
    print(f"Praxisfälle stimmen ({len(sorted((repo / 'praxisfaelle').glob('pf-*/README.md')))} Fallkarten).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
