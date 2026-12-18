#!/usr/bin/env python3
"""Fallkarten in praxisfaelle/ pruefen: Pflichtfelder, Zahlen gegen ihre Quellen, Woerter.

Geprueft wird je Fallkarte praxisfaelle/pf-NN-<kurzname>/README.md:
  - HTML-Kommentare zaehlen nicht (unsichtbar); ein offener Kommentar ist ein Fehler;
  - Titelzeile "# PF-NN: <Aussage>", NN passt zum Ordner; Entscheider-Block mit Inhalt;
  - Feldtabelle (Kopf "Feld | Wert") mit allen Feldern der VORLAGE.md, kein Feld doppelt; keine
    internen Felder (Status, Herkunft, Freigabe) in irgendeiner Schreibweise, auch nicht als
    Textzeile "Status: ...";
  - alle Abschnitte der Vorlage, je genau einmal und nicht leer; im Rot-Beweis ein bash-Block
    mit mindestens einer Befehlszeile (nicht nur Kommentar);
  - die Fallkarte steht in der Uebersicht praxisfaelle/README.md;
  - Zahlentabellen (jede Tabelle mit Spalte "Quelle"): jede Zeile hat eine Quelle
    `datei: schluessel`, und ihr Wert stimmt mit der Quelle unter
    untersuchungen/u1-guard-haertung/ergebnisse/ oder im Fallordner ueberein; was sich nicht
    auswerten laesst, ist eine Abweichung;
  - keine absoluten Woerter (Wortgrenzen, ausser in Zitaten „…“ und in Code), auch in README und
    VORLAGE.

Quellenangaben:
  auswertung.txt: <schluessel>              Wert der Zeile "<schluessel> = <wert>"
  auswertung.txt: anzahl(<schluessel>)      Zahl der durch Leerzeichen getrennten Eintraege
  mutantenkurve.txt: <punkt>: <spalte>[+<spalte>]   Summe der Spalten in der Zeile <punkt>
  ./<name>.txt: <schluessel>                 Wert der Zeile "<schluessel> = <wert>" in einer Datei
                                             im Ordner der Fallkarte (aggregierte Zahlen); der
                                             Wert der Fallkarte darf ein Dezimalkomma tragen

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


def ohne_kommentare(text):
    """HTML-Kommentare entfernen; sie sind auf der Seite unsichtbar und zaehlen nicht."""
    return re.sub(r"<!--.*?-->", "", text, flags=re.S)


def norm(zelle):
    """Feldname ohne Gross/Klein, Markdown-Hervorhebung, Doppelpunkt und Leerraum."""
    return re.sub(r"[\s*_`:]", "", zelle).casefold()


def zellen(zeile):
    return [z.strip() for z in zeile.strip().strip("|").split("|")]


def ist_trenner(z):
    return bool(z) and all(re.fullmatch(r":?-+:?", c) for c in z)


def gliedern(text):
    """Zeilenweise: Abschnitte (Titel, Textzeilen, Codebloecke) und Tabellen ausserhalb von Code.

    Liefert (abschnitte, tabellen, fehler). abschnitte: Liste von dicts mit titel (None fuer den
    Kopf), text (Zeilen), code (Liste von (sprache, inhalt)). tabellen: Liste von Zeilenlisten.
    """
    abschnitte = [{"titel": None, "text": [], "code": [], "tabellen": []}]
    tabellen, tabelle, fehler = [], None, []
    zaun, sprache, code = None, "", []
    for zeile in text.splitlines():
        if zaun:
            if zeile.strip().startswith(zaun) and not zeile.strip().lstrip(zaun[0]):
                abschnitte[-1]["code"].append((sprache, "\n".join(code)))
                zaun = None
            else:
                code.append(zeile)
            continue
        m = re.match(r"^\s{0,3}(`{3,}|~{3,})\s*([^\s`]*)", zeile)
        if m:
            tabelle = None
            zaun, sprache, code = m.group(1), m.group(2), []
            continue
        if zeile.strip().startswith("|"):
            if tabelle is None:
                tabelle = []
                tabellen.append(tabelle)
                abschnitte[-1]["tabellen"].append(tabelle)
            tabelle.append(zellen(zeile))
            continue
        tabelle = None
        m = re.match(r"^## (.+?)\s*$", zeile)
        if m:
            abschnitte.append({"titel": m.group(1), "text": [], "code": [], "tabellen": []})
            continue
        abschnitte[-1]["text"].append(zeile)
    if zaun:
        fehler.append("Codeblock nicht geschlossen")
    return abschnitte, tabellen, fehler


def befehl_vorhanden(inhalt):
    return any(z.strip() and not z.strip().startswith("#") for z in inhalt.splitlines())


def schluesselwerte(pfad, eindeutig=False):
    """Werte `schluessel = wert` einer Datei. Mit eindeutig=True ist ein doppelter Schluessel ein
    Fehler (ValueError), auch bei gleichem Wert; sonst gewinnt der letzte (Verhalten der U1-Quellen)."""
    werte = {}
    for zeile in pfad.read_text(encoding="utf-8").splitlines():
        if " = " in zeile and not zeile.startswith("#"):
            k, _, v = zeile.partition(" = ")
            k = k.strip()
            if eindeutig and k in werte:
                raise ValueError(f"Schlüssel doppelt in ./{pfad.name}: {k}")
            werte[k] = v.strip()
    return werte


def quellwert(repo, angabe, fallordner=None):
    """Wert einer Quellenangabe (int fuer U1, Text fuer den Fallordner); ValueError mit Grund,
    wenn nicht aufloesbar."""
    datei, _, rest = angabe.partition(":")
    datei, rest = datei.strip(), rest.strip()
    if datei.startswith("./"):
        # Nur eine Datei direkt im Ordner der Fallkarte, kein Unterordner, kein "..".
        if fallordner is None or not re.fullmatch(r"\./[a-z0-9-]+\.txt", datei):
            raise ValueError(f"Quelle im Fallordner nicht zulässig: {datei}")
        pfad = fallordner / datei[2:]
        # Die Datei muss physisch im Fallordner liegen: kein Symlink, auch der aufgeloeste Pfad
        # liegt direkt im aufgeloesten Fallordner (fail-closed).
        if pfad.is_symlink():
            raise ValueError(f"Quelle im Fallordner ist ein Symlink: {datei}")
        if not pfad.is_file():
            raise ValueError(f"Quelldatei fehlt: {datei}")
        if pfad.resolve().parent != fallordner.resolve():
            raise ValueError(f"Quelle liegt nicht im Fallordner: {datei}")
        werte = schluesselwerte(pfad, eindeutig=True)
        if rest not in werte:
            raise ValueError(f"Schlüssel fehlt in {datei}: {rest}")
        return werte[rest]
    pfad = repo / ERGEBNISSE / datei
    if not pfad.is_file():
        raise ValueError(f"Quelldatei fehlt: {ERGEBNISSE / datei}")
    if datei == "auswertung.txt":
        werte = schluesselwerte(pfad)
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
        try:
            return sum(int(zeilen[punkt.strip()][s.strip()]) for s in spalten.split("+"))
        except KeyError as e:
            raise ValueError(f"Spalte fehlt in {datei}: {e.args[0]}") from None
    raise ValueError(f"unbekannte Quelldatei: {datei}")


def pruefe_fallkarte(repo, karte, uebersicht):
    f = []
    name = str(karte.relative_to(repo))
    roh = karte.read_text(encoding="utf-8")
    text = ohne_kommentare(roh)
    if "<!--" in text:
        f.append(f"{name}: HTML-Kommentar nicht geschlossen")
    ordner = karte.parent.name
    m = re.match(r"pf-(\d\d)-[a-z0-9-]+$", ordner)
    if not m:
        return [f"{name}: Ordnername nicht pf-NN-<kurzname>"]
    nr = m.group(1)
    if not re.match(rf"# PF-{nr}: \S", text):
        f.append(f"{name}: Titelzeile nicht „# PF-{nr}: <Aussage>“")
    abschnitte, tabellen, gl_fehler = gliedern(text)
    f += [f"{name}: {x}" for x in gl_fehler]

    # Entscheider-Block: Markierung im Kopf, danach Text in derselben oder den folgenden >-Zeilen.
    kopf = abschnitte[0]["text"]
    marke = "> **Für Entscheider:**"
    stellen = [i for i, z in enumerate(kopf) if z.startswith(marke)]
    if not stellen:
        f.append(f"{name}: Entscheider-Block fehlt")
    else:
        i = stellen[0]
        inhalt = [kopf[i][len(marke):]]
        for z in kopf[i + 1:]:
            if not z.startswith(">"):
                break
            inhalt.append(z[1:])
        if not "".join(inhalt).strip():
            f.append(f"{name}: Entscheider-Block ohne Inhalt")

    # Feldtabelle(n): Kopf „Feld | Wert“. Doppelte Felder sind Fehler, nicht „der letzte gilt“.
    felder, gesehen = {}, set()
    for tab in tabellen:
        if [norm(c) for c in tab[0]] != ["feld", "wert"]:
            continue
        for z in tab[1:]:
            if ist_trenner(z):
                continue
            schluessel = norm(z[0])
            if schluessel in gesehen:
                f.append(f"{name}: Feld „{z[0]}“ doppelt")
                continue
            gesehen.add(schluessel)
            felder[z[0]] = z[1] if len(z) > 1 else ""
    for feld in FELDER:
        if not norm(felder.get(feld, "")):
            f.append(f"{name}: Feld „{feld}“ fehlt oder leer")
    if felder.get("Fall-ID", "").strip() not in ("", f"PF-{nr}"):
        f.append(f"{name}: Fall-ID passt nicht zum Ordner (PF-{nr})")
    intern = {norm(x): x for x in INTERN}
    for tab in tabellen:
        for z in tab:
            if norm(z[0]) in intern:
                f.append(f"{name}: internes Feld „{intern[norm(z[0])]}“ gehört nicht in die Fallkarte"
                         f" (geschrieben „{z[0]}“)")
    # Textzeilen „Feld: …“: Auszeichnung vor dem Feldnamen (Zitat >, Listenpunkt, Backticks, Fett,
    # Kursiv) in jeder Kombination entfernen, dann den Namen vor dem ersten Doppelpunkt normieren.
    for a in abschnitte:
        for z in a["text"]:
            kopf, doppelpunkt, _ = re.sub(r"^[\s>*+\-_`]+", "", z).partition(":")
            if doppelpunkt and len(kopf) <= 40 and norm(kopf) in intern:
                f.append(f"{name}: internes Feld „{intern[norm(kopf)]}“ gehört nicht in die "
                         f"Fallkarte (geschrieben „{z.strip()[:40]}“)")

    # Pflichtabschnitte: vorhanden, genau einmal, nicht leer.
    for a in ABSCHNITTE:
        treffer = [x for x in abschnitte[1:] if x["titel"] == a]
        if not treffer:
            f.append(f"{name}: Abschnitt „## {a}“ fehlt")
            continue
        if len(treffer) > 1:
            f.append(f"{name}: Abschnitt „## {a}“ doppelt")
        for x in treffer:
            if not ("".join(x["text"]).strip() or any(c.strip() for _, c in x["code"])
                    or any(c for tab in x["tabellen"] for z in tab if not ist_trenner(z) for c in z)):
                f.append(f"{name}: Abschnitt „## {a}“ ist leer")
    rot = [x for x in abschnitte[1:] if x["titel"] == "Rot-Beweis"]
    if rot and not any(s == "bash" and befehl_vorhanden(c) for x in rot for s, c in x["code"]):
        f.append(f"{name}: Rot-Beweis ohne Befehl (```bash-Block mit mindestens einer Befehlszeile)")
    if f"{ordner}/README.md" not in ohne_kommentare(uebersicht):
        f.append(f"{name}: fehlt in praxisfaelle/README.md")

    # Zahlentabellen: jede Tabelle mit einer Spalte „Quelle“. Jede Zeile muss auswertbar sein;
    # was sich nicht abgleichen laesst, ist eine Abweichung, kein stiller Sprung.
    for tab in tabellen:
        kopf_n = [norm(c) for c in tab[0]]
        if not any(c.startswith("quelle") for c in kopf_n):
            continue
        q = next(i for i, c in enumerate(kopf_n) if c.startswith("quelle"))
        if "wert" not in kopf_n:
            f.append(f"{name}: Zahlentabelle ohne Spalte „Wert“ ({' | '.join(tab[0])})")
            continue
        w = kopf_n.index("wert")
        for z in tab[1:]:
            if ist_trenner(z):
                continue
            bez = z[0] if z else "?"
            if len(z) != len(tab[0]):
                f.append(f"{name}: {bez}: Zeile hat {len(z)} statt {len(tab[0])} Zellen")
                continue
            mq = re.fullmatch(r"`([^`]+)`", z[q])
            if not mq:
                f.append(f"{name}: {bez}: Quelle nicht auswertbar („{z[q]}“, erwartet `datei: schluessel`)")
                continue
            try:
                soll = quellwert(repo, mq.group(1), karte.parent)
            except ValueError as e:
                f.append(f"{name}: {bez}: {e}")
                continue
            ist = z[w].replace(",", ".") if isinstance(soll, str) else z[w]
            if ist != str(soll):
                f.append(f"{name}: {bez}: Fallkarte {z[w]}, Quelle {soll} ({mq.group(1)})")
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
