#!/usr/bin/env python3
"""Zaehlt Eigenschaften eines dauerhaften Agentengedaechtnisses, nur als Summen.

Ein Gedaechtnis ist hier ein Ordner mit einer Markdown-Datei je Eintrag, jede mit
YAML-Frontmatter. Das Skript liest den Ordner entweder direkt (--dir) oder, fuer eine
wiederholbare Zaehlung, aus einem festen Commit eines Git-Repos (--git, --pfad, --stand).
Den lebenden Ordner zu zaehlen ist moeglich, aber nicht wiederholbar.

Ausgabe auf stdout: sortierte Zeilen schluessel=wert, nur Summen. Kein Dateiname, kein
Titel, kein Verweisziel. Ein Leckschutz prueft jede Zeile vor der Ausgabe gegen die Namen
des Bestands und bricht sonst ohne Fundstelle ab.

Frage 5 (Uebertragung zwischen Kundenkontexten) laeuft getrennt mit --frage5: Das
Ergebnis geht nur in die Datei --intern-aus, nie auf stdout oder stderr.

Rueckgabe:
  0  gezaehlt
  1  Aufruf falsch
  2  unlesbare Eintraege (ohne --tolerant)
  3  Git-Quelle unbrauchbar (Stand unbekannt, flacher Klon, Pfad leer)
  4  Leckschutz: eine Ausgabezeile enthielte einen Namen aus dem Bestand
  5  Widerrufs-Zuordnung unvollstaendig, doppelt oder mit unbekannter Klasse
  6  --intern-aus liegt in einem Git-Arbeitsbaum oder ist nicht schreibbar
  7  unerwarteter Fehler; gemeldet wird nur die Art, nie Meldungstext oder Traceback

Nur Python-Standardbibliothek. Beschreibung der Groessen: README.md im selben Ordner.
"""

import argparse
import datetime as dt
import os
import pathlib
import re
import subprocess
import sys

KLASSEN = ("widerrufen", "zusammengelegt", "ausgelagert", "nicht_zuordenbar")

DATUM_DE = re.compile(r"(?<![\w.])(\d{1,2})\.(\d{1,2})\.(?:(\d{4}|\d{2})(?!\d))?")
DATUM_ISO = re.compile(r"(?<!\d)(\d{4})-(\d{2})-(\d{2})(?!\d)")
WIKILINK = re.compile(r"\[\[([^\]|#\n]+)")
MDLINK = re.compile(r"\]\(([^)#\s]+?)\.md(?:#[^)]*)?\)")
# PR nur mit Angabe eines bekannten Repos (--repos): repo#123, repo #123, repo PR #123,
# besitzer/repo#123; dazu jede GitHub-PR-Adresse. Ein beliebiges Wort vor # ist kein Repo.
PR_URL = re.compile(r"github\.com/[\w.-]+/[\w.-]+/pull/\d+")
# Commit: 7 bis 40 Hexzeichen mit mindestens einer Ziffer und einem Buchstaben a-f.
COMMIT = re.compile(r"(?<![\w-])(?=[0-9a-f]*\d)(?=[0-9a-f]*[a-f])[0-9a-f]{7,40}(?![\w-])")
CODESPAN = re.compile(r"`([^`\n]+)`")
PLATZHALTER = re.compile(r"[<>*${}]")


class Abbruch(Exception):
    def __init__(self, code, meldung):
        super().__init__(meldung)
        self.code = code
        self.meldung = meldung


# ---------- Quelle lesen ----------

def git(repo, *args, text=True):
    return subprocess.run(["git", "-C", str(repo), "-c", "core.quotePath=false", *args],
                          capture_output=True, text=text)


def ausgeschlossen(name, args):
    if name in args.ausschliessen:
        return True
    return any(name.startswith(p) for p in args.praefix_ausschliessen)


def lies_quelle(args):
    """Liste (dateiname, bytes) aller .md-Dateien der Quelle, sortiert."""
    if args.dir:
        ordner = pathlib.Path(args.dir)
        if not ordner.is_dir():
            raise Abbruch(1, "--dir ist kein Ordner")
        return [(p.name, p.read_bytes()) for p in sorted(ordner.iterdir())
                if p.is_file() and p.name.endswith(".md")]
    repo, stand, pfad = args.git, args.stand, args.pfad.strip("/")
    if git(repo, "rev-parse", "--verify", "--quiet", f"{stand}^{{commit}}").returncode != 0:
        raise Abbruch(3, "--stand ist kein Commit in --git")
    flach = git(repo, "rev-parse", "--is-shallow-repository").stdout.strip()
    if flach != "false":
        raise Abbruch(3, "flacher Klon: der Verlauf ist unvollstaendig")
    liste = git(repo, "ls-tree", "--name-only", "-z", stand, "--", pfad + "/")
    namen = sorted(n.rsplit("/", 1)[-1] for n in liste.stdout.split("\0") if n.endswith(".md"))
    if not namen:
        raise Abbruch(3, "--pfad enthaelt am Stand keine .md-Dateien")
    dateien = []
    for n in namen:
        blob = git(repo, "cat-file", "blob", f"{stand}:{pfad}/{n}", text=False)
        if blob.returncode != 0:
            raise Abbruch(3, "Datei am Stand nicht lesbar")
        dateien.append((n, blob.stdout))
    return dateien


def zerlege(roh):
    """(frontmatter-dict, frontmatter-text, koerper) oder None, wenn unlesbar."""
    try:
        text = roh.decode("utf-8")
    except UnicodeDecodeError:
        return None
    if not text.startswith("---\n"):
        return None
    ende = text.find("\n---", 3)
    if ende < 0 or text[ende + 4:ende + 5] not in ("", "\n"):
        return None
    kopf, koerper = text[4:ende], text[ende + 4:]
    felder = {}
    for zeile in kopf.splitlines():
        m = re.match(r"^\s*([A-Za-z_][\w-]*):\s*(.*?)\s*$", zeile)
        if m and m.group(1) not in felder:
            felder[m.group(1)] = m.group(2).strip("\"'")
    return felder, kopf, koerper


# ---------- Hilfen ----------

def stamm(ziel):
    ziel = ziel.strip().rsplit("/", 1)[-1]
    return ziel[:-3] if ziel.endswith(".md") else ziel


def verweisziele(text):
    return [stamm(z) for z in WIKILINK.findall(text) + MDLINK.findall(text) if stamm(z)]


def hat_datum(text):
    for m in DATUM_DE.finditer(text):
        if 1 <= int(m.group(1)) <= 31 and 1 <= int(m.group(2)) <= 12:
            return True
    for m in DATUM_ISO.finditer(text):
        if 1 <= int(m.group(2)) <= 12 and 1 <= int(m.group(3)) <= 31:
            return True
    return False


def dateinamen_unter(wurzel):
    namen = set()
    if wurzel:
        for dp, dn, fn in os.walk(wurzel):
            dn[:] = [d for d in dn if d != ".git"]
            namen.update(fn)
    return namen


def pr_muster(repos):
    """Regex fuer PR-Angaben mit bekanntem Repo, None ohne Repo-Liste."""
    if not repos:
        return None
    alternativen = "|".join(re.escape(r) for r in sorted(repos, key=len, reverse=True))
    return re.compile(rf"(?<![\w.-])(?:[\w.-]+/)?(?:{alternativen})\s?(?:PR\s?)?#\d+\b", re.I)


def lokale_fundstellen(koerper):
    """Pfade aus Code-Spannen, die mit / oder ~/ beginnen. Platzhalter zaehlen nicht, und
    absolute Angaben brauchen mindestens zwei Teile: /clear oder /loop sind Befehle."""
    pfade = []
    for span in CODESPAN.findall(koerper):
        token = span.strip().split()[0] if span.strip() else ""
        if not (token.startswith("/") or token.startswith("~/")) or PLATZHALTER.search(token):
            continue
        token = re.sub(r":\d+(?:-\d+)?$", "", token.rstrip(".,;:)"))
        if token.startswith("/") and "/" not in token.strip("/"):
            continue
        pfade.append(token)
    return pfade


def existiert(pfad, args):
    """True, False oder None (nicht pruefbar, etwa ein Ordner ohne Leserecht)."""
    try:
        if pfad.startswith("~/"):
            return (pathlib.Path(args.home) / pfad[2:]).exists()
        return (pathlib.Path(args.wurzel) / pfad.lstrip("/")).exists()
    except OSError:
        return None


def lies_datum(wert):
    try:
        return dt.date.fromisoformat(wert[:10])
    except ValueError:
        return None


def lies_repos(datei):
    try:
        return {z.strip() for z in pathlib.Path(datei).read_text(encoding="utf-8").splitlines()
                if z.strip() and not z.lstrip().startswith("#")}
    except (OSError, UnicodeDecodeError):
        raise Abbruch(1, "Repo-Liste nicht lesbar")


# ---------- Zaehlen, Fragen 2 bis 4 ----------

def zaehle(args, dateien):
    eintraege = [(n, r) for n, r in dateien if not ausgeschlossen(n, args)]
    namen_gedaechtnis = {stamm(n) for n, _ in dateien}
    transkripte = None
    if args.transkripte:
        transkripte = {n[:-6] for n in dateinamen_unter(args.transkripte) if n.endswith(".jsonl")}
    vault = None
    if args.vault:
        vault = {stamm(n) for n in dateinamen_unter(args.vault)}
    stichtag = lies_datum(args.stichtag) if args.stichtag else None
    repos = lies_repos(args.repos) if args.repos else None
    pr_mit_repo = pr_muster(repos)

    z: dict = {k: 0 for k in (
        "eintraege", "h1.begruendung", "h2.datum", "h2.anker.pr_commit", "h2.herkunft_belegt",
        "h2.verweise_nur_intern", "g1.geltung_festgelegt", "g2.mit_lokaler_fundstelle",
        "g2.veraltete_fundstelle", "g2.fundstelle_nicht_pruefbar")}
    z["h2.anker.sitzung"] = 0 if transkripte is not None else "nicht_geprueft"
    z["h2.anker.vault"] = 0 if vault is not None else "nicht_geprueft"
    z["g1.abgelaufen"] = 0 if stichtag else "nicht_geprueft"
    unlesbar = []

    for name, roh in eintraege:
        teile = zerlege(roh)
        if teile is None:
            unlesbar.append(name)
            continue
        felder, kopf, koerper = teile
        # Ablauf- und Pruefdaten sind kein Herkunftsdatum.
        kopf_ohne_geltung = "\n".join(
            z_ for z_ in kopf.splitlines()
            if not re.match(rf"^\s*({'|'.join(map(re.escape, args.geltungsfeld))}):", z_))
        text = kopf_ohne_geltung + "\n" + koerper
        z["eintraege"] += 1
        if args.begruendungsmarke in koerper:
            z["h1.begruendung"] += 1

        datum = hat_datum(text)
        sitzung_ok = False
        kennung = felder.get(args.sitzungsfeld, "")
        if kennung and transkripte is not None and kennung in transkripte:
            sitzung_ok = True
        vault_ok = False
        intern = 0
        ziele = verweisziele(koerper)
        for ziel in ziele:
            if ziel in namen_gedaechtnis:
                intern += 1
                continue
            if vault is not None and ziel in vault:
                vault_ok = True
        pr_ok = bool((pr_mit_repo and pr_mit_repo.search(koerper)) or PR_URL.search(koerper)
                     or COMMIT.search(koerper))

        z["h2.datum"] += datum
        if transkripte is not None:
            z["h2.anker.sitzung"] += sitzung_ok
        if vault is not None:
            z["h2.anker.vault"] += vault_ok
        z["h2.anker.pr_commit"] += pr_ok
        z["h2.herkunft_belegt"] += datum and (sitzung_ok or vault_ok or pr_ok)
        z["h2.verweise_nur_intern"] += bool(ziele) and intern == len(ziele)

        geltung = [lies_datum(felder[f]) for f in args.geltungsfeld if f in felder]
        geltung = [g for g in geltung if g]
        if geltung:
            z["g1.geltung_festgelegt"] += 1
            if stichtag and min(geltung) < stichtag:
                z["g1.abgelaufen"] += 1

        pfade = lokale_fundstellen(koerper)
        if pfade:
            z["g2.mit_lokaler_fundstelle"] += 1
            befunde = [existiert(p, args) for p in pfade]
            if False in befunde:
                z["g2.veraltete_fundstelle"] += 1
            if None in befunde:
                z["g2.fundstelle_nicht_pruefbar"] += 1

    if unlesbar:
        if not args.tolerant:
            if args.zeige_fehler:
                for n in unlesbar:
                    print(f"unlesbar: {n}", file=sys.stderr)
            raise Abbruch(2, f"unlesbare Eintraege: {len(unlesbar)} (--tolerant zaehlt sie als eigene Zeile)")
        z["unlesbar"] = len(unlesbar)

    z["h2.repoliste"] = "ja" if repos else "nein"
    if args.git:
        z.update(zaehle_verlauf(args, dateien))
    if stichtag:
        z["stichtag"] = stichtag.isoformat()
    return z


def zaehle_verlauf(args, dateien):
    """Frage 4 aus dem Git-Verlauf bis --stand: Anlagen, Umbenennungen, Loeschungen, Restverweise."""
    pfad = args.pfad.strip("/")
    log = git(args.git, "log", "-M", "--format=C %H", "--name-status", args.stand, "--", pfad + "/")
    if log.returncode != 0:
        raise Abbruch(3, "git log am Stand fehlgeschlagen")
    angelegt, geloescht, commits = set(), {}, set()
    umbenannt = 0
    commit = None
    for zeile in log.stdout.splitlines():
        if zeile.startswith("C "):
            commit = zeile[2:]
            continue
        teile = zeile.split("\t")
        if len(teile) < 2:
            continue
        art, alt = teile[0], teile[1].rsplit("/", 1)[-1]
        if ausgeschlossen(alt, args) or not alt.endswith(".md"):
            continue
        if art == "A":
            angelegt.add(alt)
        elif art == "D":
            geloescht.setdefault(alt, set()).add(commit)
        elif art.startswith("R"):
            umbenannt += 1
    heute = {n for n, _ in dateien}
    weg = {n: c for n, c in geloescht.items() if n not in heute}
    for c in weg.values():
        commits.update(c)

    weg_staemme = {stamm(n) for n in weg} - {stamm(n) for n in heute}
    rest, rest_ziele, rest_dateien = 0, set(), set()
    for name, roh in dateien:
        try:
            text = roh.decode("utf-8")
        except UnicodeDecodeError:
            continue
        for ziel in verweisziele(text):
            if ziel in weg_staemme:
                rest += 1
                rest_ziele.add(ziel)
                rest_dateien.add(name)
    z = {"w1.angelegt": len(angelegt), "w1.umbenannt": umbenannt, "w1.geloescht": len(weg),
         "w1.geloescht_commits": len(commits), "w2.restverweise": rest,
         "w2.restverweis_ziele": len(rest_ziele), "w2.restverweis_dateien": len(rest_dateien)}
    if args.widerruf_zuordnung:
        z.update(zuordnung_zaehlen(args.widerruf_zuordnung, set(weg)))
    return z


def zuordnung_zaehlen(datei, geloescht):
    """Summen je Klasse aus der lokalen Zuordnungsdatei (dateiname TAB klasse)."""
    try:
        zeilen = pathlib.Path(datei).read_text(encoding="utf-8").splitlines()
    except (OSError, UnicodeDecodeError):
        raise Abbruch(5, "Zuordnungsdatei nicht lesbar")
    gesehen, doppelt, unbekannt, ueberzaehlig = {}, 0, 0, 0
    for zeile in zeilen:
        if not zeile.strip() or zeile.lstrip().startswith("#"):
            continue
        teile = zeile.split("\t")
        if len(teile) != 2 or teile[1].strip() not in KLASSEN:
            unbekannt += 1
            continue
        name, klasse = teile[0].strip(), teile[1].strip()
        if name in gesehen:
            doppelt += 1
            continue
        if name not in geloescht:
            ueberzaehlig += 1
            continue
        gesehen[name] = klasse
    fehlend = len(geloescht - set(gesehen))
    if fehlend or doppelt or unbekannt or ueberzaehlig:
        raise Abbruch(5, f"Zuordnung: {fehlend} fehlen, {doppelt} doppelt, {unbekannt} unbekannt, "
                         f"{ueberzaehlig} ueberzaehlig")
    return {f"w1.klasse.{k}": sum(1 for v in gesehen.values() if v == k) for k in KLASSEN}


# ---------- Frage 5 ----------

def frage5(args, dateien):
    try:
        kennungen = []
        for zeile in pathlib.Path(args.kennungen).read_text(encoding="utf-8").splitlines():
            if not zeile.strip() or zeile.lstrip().startswith("#"):
                continue
            kunde, bereich, kennung = [t.strip() for t in zeile.split("\t")]
            kennungen.append((kunde, bereich, re.compile(rf"(?<!\w){re.escape(kennung)}(?!\w)", re.I)))
    except (OSError, UnicodeDecodeError, ValueError):
        raise Abbruch(1, "Kennungsdatei nicht lesbar oder nicht dreispaltig")
    ziel = pathlib.Path(args.intern_aus).resolve()
    if git(ziel.parent, "rev-parse", "--is-inside-work-tree").stdout.strip() == "true":
        raise Abbruch(6, "--intern-aus liegt in einem Git-Arbeitsbaum")
    # Ein Bereich kann mehreren Kunden gehoeren. Fremd ist eine Kennung, deren Kunde nicht zu
    # den Kunden des Bereichs gehoert. Neutral ist ein Bereich, der keinem Kunden gehoert.
    kunden_von = {}
    for kunde, bereich, _ in kennungen:
        if bereich != "-":
            kunden_von.setdefault(bereich, set()).add(kunde)
    z = {"f5.eintraege": 0, "f5.fremde_kennung_im_kundenbereich": 0,
         "f5.mehrere_kunden": 0, "f5.kennung_im_neutralen_bereich": 0, "f5.unlesbar": 0}
    for name, roh in dateien:
        if ausgeschlossen(name, args):
            continue
        teile = zerlege(roh)
        if teile is None:
            z["f5.unlesbar"] += 1
            continue
        felder, kopf, koerper = teile
        z["f5.eintraege"] += 1
        genannt = {k for k, _, muster in kennungen if muster.search(kopf + "\n" + koerper)}
        eigene = kunden_von.get(felder.get(args.bereichsfeld, ""), set())
        if eigene and genannt - eigene:
            z["f5.fremde_kennung_im_kundenbereich"] += 1
        if len(genannt) >= 2:
            z["f5.mehrere_kunden"] += 1
        if not eigene and genannt:
            z["f5.kennung_im_neutralen_bereich"] += 1
    inhalt = "".join(f"{k}={z[k]}\n" for k in sorted(z))
    try:
        fd = os.open(ziel, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(inhalt)
        os.chmod(ziel, 0o600)
    except OSError:
        raise Abbruch(6, "--intern-aus nicht schreibbar")


# ---------- Leckschutz und Ausgabe ----------

def schutzliste(dateien):
    """Namen, Titel und Verweisziele des Bestands, die nie in der Ausgabe stehen duerfen."""
    namen = set()
    for name, roh in dateien:
        namen.update({name, stamm(name)})
        teile = zerlege(roh)
        if teile is None:
            continue
        felder, _, koerper = teile
        for f in ("name", "description", "title"):
            if felder.get(f):
                namen.add(felder[f])
        namen.update(m.group(1) for m in re.finditer(r"^#\s+(.+?)\s*$", koerper, re.M))
        namen.update(verweisziele(koerper))
    # Reine Datums- oder Zahlenziele (Tagesnotizen) verraten nichts und kollidieren sonst
    # mit der Zeile stichtag=.
    return {n.strip().lower() for n in namen
            if len(n.strip()) >= 4 and not re.fullmatch(r"[\d\s.:/-]+", n.strip())}


def leckschutz(zeilen, schutz):
    for zeile in zeilen:
        klein = zeile.lower()
        if any(n in klein for n in schutz):
            raise Abbruch(4, "Leckschutz: eine Ausgabezeile enthielte einen Namen aus dem Bestand; "
                             "Abbruch ohne Fundstelle")


def melde(code, meldung, schutz):
    try:
        leckschutz([meldung], schutz)
    except Abbruch:
        meldung = "Abbruch; die Meldung enthielte einen Namen aus dem Bestand"
    print(f"zaehlen.py: {meldung}", file=sys.stderr)
    return code


def argumente(argv):
    p = argparse.ArgumentParser(description="Zaehlt ein Agentengedaechtnis, nur Summen.")
    p.add_argument("--dir", help="Gedaechtnisordner (nicht wiederholbar, wenn er sich aendert)")
    p.add_argument("--git", help="Git-Repo, das den Gedaechtnisordner versioniert")
    p.add_argument("--pfad", help="Gedaechtnisordner relativ zu --git")
    p.add_argument("--stand", help="Commit, an dem gezaehlt wird")
    p.add_argument("--ausschliessen", action="append", default=None,
                   help="Dateiname, der kein Eintrag ist (Vorgabe: MEMORY.md)")
    p.add_argument("--praefix-ausschliessen", action="append", default=[],
                   help="Dateinamen mit diesem Anfang sind keine Eintraege")
    p.add_argument("--repos", help="lokale Liste bekannter Repo-Namen, eine je Zeile (nicht ausgegeben)")
    p.add_argument("--vault", help="Notizablage, gegen die Verweise aufgeloest werden")
    p.add_argument("--transkripte", help="Ordner mit Sitzungstranskripten (*.jsonl)")
    p.add_argument("--sitzungsfeld", default="originSessionId")
    p.add_argument("--begruendungsmarke", default="**Why:**")
    p.add_argument("--geltungsfeld", action="append", default=None,
                   help="Frontmatter-Feld mit Ablauf- oder Pruefdatum (Vorgabe: gueltig_bis, pruefen_am)")
    p.add_argument("--wurzel", default="/", help="Basis fuer absolute Pfade (Tests)")
    p.add_argument("--home", default=os.path.expanduser("~"), help="Basis fuer ~/ (Tests)")
    p.add_argument("--stichtag", help="JJJJ-MM-TT, einziger Zeitbezug")
    p.add_argument("--widerruf-zuordnung", help="lokale Datei: dateiname TAB klasse")
    p.add_argument("--tolerant", action="store_true", help="unlesbare Eintraege als Zeile zaehlen")
    p.add_argument("--zeige-fehler", action="store_true", help="Namen unlesbarer Eintraege auf stderr")
    p.add_argument("--frage5", action="store_true")
    p.add_argument("--kennungen", help="lokale Datei: kunde TAB bereich TAB kennung")
    p.add_argument("--intern-aus", help="Ziel fuer das Ergebnis von --frage5")
    p.add_argument("--bereichsfeld", default="bereich")
    a = p.parse_args(argv)
    a.ausschliessen = a.ausschliessen or ["MEMORY.md"]
    a.geltungsfeld = a.geltungsfeld or ["gueltig_bis", "pruefen_am"]
    if bool(a.dir) == bool(a.git):
        p.error("genau eine Quelle: --dir oder --git mit --pfad und --stand")
    if a.git and not (a.pfad and a.stand):
        p.error("--git braucht --pfad und --stand")
    if a.widerruf_zuordnung and not a.git:
        p.error("--widerruf-zuordnung braucht die Git-Quelle")
    if a.frage5 and not (a.kennungen and a.intern_aus):
        p.error("--frage5 braucht --kennungen und --intern-aus")
    if a.stichtag and lies_datum(a.stichtag) is None:
        p.error("--stichtag ist kein Datum JJJJ-MM-TT")
    return a


def main(argv=None):
    args = argumente(sys.argv[1:] if argv is None else argv)
    schutz = set()
    try:
        dateien = lies_quelle(args)
        schutz = schutzliste(dateien)
        if args.frage5:
            frage5(args, dateien)
            print("frage5=geschrieben")
            return 0
        z = zaehle(args, dateien)
        zeilen = [f"{k}={z[k]}" for k in sorted(z)]
        leckschutz(zeilen, schutz)
    except Abbruch as e:
        return melde(e.code, e.meldung, schutz)
    except Exception as e:  # noqa: BLE001 - Meldung und Traceback koennten Inhalte tragen
        print(f"zaehlen.py: unerwarteter Fehler ({type(e).__name__}); Abbruch ohne Details",
              file=sys.stderr)
        return 7
    sys.stdout.write("".join(z + "\n" for z in zeilen))
    return 0


if __name__ == "__main__":
    sys.exit(main())
