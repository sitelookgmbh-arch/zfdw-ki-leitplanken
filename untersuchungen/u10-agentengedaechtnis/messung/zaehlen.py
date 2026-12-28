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
  6  --intern-aus liegt in einem Git-Arbeitsbaum, das ist nicht sicher auszuschliessen,
     oder das Ziel ist nicht schreibbar
  7  unerwarteter Fehler; gemeldet wird nur die Art, nie Meldungstext oder Traceback
  8  die Quelle hat .md-Dateien in Unterordnern; das Gedaechtnis ist eine flache Ablage
130  abgebrochen (SIGINT), ohne Traceback
143  abgebrochen (SIGTERM), ohne Traceback
Eine geschlossene Ausgabe-Pipe beendet das Skript still ueber SIGPIPE (Shell: 141).

Nur Python-Standardbibliothek. Beschreibung der Groessen: README.md im selben Ordner.
"""

import argparse
import datetime as dt
import os
import pathlib
import re
import signal
import subprocess
import sys
import tempfile
import unicodedata
import urllib.parse

# Loeschgruende; doppelt = der Inhalt stand schon an anderer Stelle (Textfreigabe Methode 13).
KLASSEN = ("widerrufen", "zusammengelegt", "ausgelagert", "doppelt", "nicht_zuordenbar")

DATUM_DE = re.compile(r"(?<![\w.])(\d{1,2})\.(\d{1,2})\.(?:(\d{4}|\d{2})(?!\d))?")
DATUM_ISO = re.compile(r"(?<!\d)(\d{4})-(\d{2})-(\d{2})(?!\d)")
# Wikilink nur geschlossen: [[ziel]], [[ziel|alias]], [[ziel#anker]].
WIKILINK = re.compile(r"\[\[([^\[\]\n]+?)\]\]")
# Markdown-Verweis: [text](ziel), jedes Ziel; Adressen mit Schema sind extern.
MDLINK = re.compile(r"\]\(([^)\s]+)\)")
SCHEMA = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*:")
# Adressen im Text: mit Schema und //, dazu mailto: ohne //. GitHub-Adressen ohne Schema
# (github.com/...) zaehlen fuer PR-Angaben, aber nur ausserhalb einer anderen Adresse.
# Steht zwischen :// und dem naechsten /, ?, # oder Leerraum ein [ (etwa IPv6, auch mitten
# im Host), reicht die Adresse bis zum naechsten Leerraum und ist fremd.
ADRESSE_KLAMMER = r"[A-Za-z][A-Za-z0-9+.-]*://[^\s/?#\[]*\[\S*"
ADRESSE = re.compile(rf"(?<![\w.+-])(?:{ADRESSE_KLAMMER}|(?:[A-Za-z][A-Za-z0-9+.-]*://|mailto:)"
                     r"[^\s<>()\[\]\"'`]+)", re.I)
GITHUB_OHNE_SCHEMA = re.compile(r"(?<![\w.-])(?:www\.)?github\.com/[^\s<>()\[\]\"'`]+", re.I)
GITHUB_HOSTS = ("github.com", "www.github.com")
PR_PFAD = re.compile(r"/[\w.-]+/[\w.-]+/pull/\d+(?:/.*)?")
# PR nur mit Angabe eines bekannten Repos (--repos): repo#123, repo #123, repo PR #123,
# besitzer/repo#123; dazu jede GitHub-PR-Adresse. Ein beliebiges Wort vor # ist kein Repo.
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

def git_umgebung():
    """Umgebung ohne GIT_*: GIT_DIR, GIT_CEILING_DIRECTORIES und andere lenken Git sonst um.
    LC_ALL=C haelt die Meldungen englisch, damit in_git_baum() sie lesen kann."""
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_") and k != "LANGUAGE"}
    env["LC_ALL"] = "C"
    return env


def git(repo, *args, text=True):
    return subprocess.run(["git", "-C", str(repo), "-c", "core.quotePath=false", *args],
                          capture_output=True, text=text, env=git_umgebung())


def ausgeschlossen(name, args):
    if name in args.ausschliessen:
        return True
    return any(name.startswith(p) for p in args.praefix_ausschliessen)


def nfc(text):
    """Eine Schreibweise fuer Umlaute: Dateisysteme und Editoren liefern NFC oder NFD."""
    return unicodedata.normalize("NFC", text)


UNTERORDNER = ("die Quelle hat .md-Dateien in Unterordnern; das Gedaechtnis ist eine flache "
               "Ablage (siehe README)")
UNPRUEFBAR = ("die Quelle hat einen Eintrag, der sich nicht pruefen laesst (Lesefehler, "
              "Symlink oder Submodul); Abbruch ohne Namen")
NAME_FREMD = ("die Quelle hat einen .md-Namen mit Zeichen ausserhalb A-Z a-z 0-9 . _ - "
              "(auch im Verlauf); Abbruch ohne Namen")
# Erlaubte Namen in der Quelle: Mehr laesst sich nicht sicher zuordnen (NFC-Kollisionen,
# von Git quotierte Namen).
NAME_ERLAUBT = re.compile(r"[A-Za-z0-9._-]+")


def pruefe_name(rel):
    """rel: Pfad einer .md-Datei relativ zur Quelle. Jeder Teil muss erlaubt sein."""
    if not all(NAME_ERLAUBT.fullmatch(teil) for teil in rel.split("/")):
        raise Abbruch(9, NAME_FREMD)


# Git-Modi normaler Dateien; alles andere (Symlink, Submodul) ist in der Quelle nicht pruefbar.
DATEIMODI = ("100644", "100755")


def walk_fehler(fehler):
    raise Abbruch(8, UNPRUEFBAR)


def lies_quelle(args):
    """Liste (dateiname in NFC, bytes) aller .md-Dateien der Quelle, sortiert. Geoeffnet wird
    der Originalpfad. Eine .md-Datei in einem Unterordner, ein nicht lesbarer Ordner oder ein
    Ordner-Symlink bricht ab (Exit 8), ein .md-Name ausserhalb A-Z a-z 0-9 . _ - ebenso (Exit 9)."""
    if args.dir:
        ordner = pathlib.Path(args.dir)
        if not ordner.is_dir():
            raise Abbruch(1, "--dir ist kein Ordner")
        for dp, dn, fn in os.walk(ordner, onerror=walk_fehler):
            dn[:] = [d for d in dn if d != ".git"]
            if any(os.path.islink(os.path.join(dp, d)) for d in dn):
                raise Abbruch(8, UNPRUEFBAR)
            if pathlib.Path(dp) != ordner and any(f.endswith(".md") for f in fn):
                raise Abbruch(8, UNTERORDNER)
        md = [p for p in ordner.iterdir() if p.is_file() and p.name.endswith(".md")]
        for p in md:
            pruefe_name(p.name)
        return sorted((nfc(p.name), p.read_bytes()) for p in md)
    repo, stand, pfad = args.git, args.stand, args.pfad.strip("/")
    if git(repo, "rev-parse", "--verify", "--quiet", f"{stand}^{{commit}}").returncode != 0:
        raise Abbruch(3, "--stand ist kein Commit in --git")
    flach = git(repo, "rev-parse", "--is-shallow-repository").stdout.strip()
    if flach != "false":
        raise Abbruch(3, "flacher Klon: der Verlauf ist unvollstaendig")
    liste = git(repo, "ls-tree", "-r", "-z", stand, "--", pfad + "/", text=False)
    # Eintrag: "<modus> <typ> <objekt>\t<pfad>". Nur normale Dateien sind pruefbar; ein Symlink
    # (120000) oder Submodul (160000) unter --pfad bricht ab, auch ohne .md.
    eintraege = [e.split("\t", 1) for e in liste.stdout.decode("utf-8", "replace").split("\0") if e]
    if any(len(e) != 2 or e[0].split(" ", 1)[0] not in DATEIMODI for e in eintraege):
        raise Abbruch(8, UNPRUEFBAR)
    namen = []
    # Bytes, die kein UTF-8 sind, werden zu U+FFFD und damit zu einem fremden Namen.
    for _, n in eintraege:
        if not n.endswith(".md"):
            continue
        pruefe_name(n[len(pfad) + 1:])
        if "/" in n[len(pfad) + 1:]:
            raise Abbruch(8, UNTERORDNER)
        namen.append(n[len(pfad) + 1:])
    if not namen:
        raise Abbruch(3, "--pfad enthaelt am Stand keine .md-Dateien")
    dateien = []
    for n in sorted(namen):
        blob = git(repo, "cat-file", "blob", f"{stand}:{pfad}/{n}", text=False)
        if blob.returncode != 0:
            raise Abbruch(3, "Datei am Stand nicht lesbar")
        dateien.append((nfc(n), blob.stdout))
    return sorted(dateien)


def zerlege(roh):
    """(frontmatter-dict, frontmatter-text, koerper) oder None, wenn unlesbar."""
    try:
        text = roh.decode("utf-8")
    except UnicodeDecodeError:
        return None
    text = text.replace("\r\n", "\n")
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


def ohne_md(ziel):
    return ziel[:-3] if ziel.endswith(".md") else ziel


def adressen(text):
    """Alle Adressen im Text als urlsplit-Ergebnis: mit Schema (auch mailto:) und GitHub ohne
    Schema, dieses nur ausserhalb einer anderen Adresse (etwa nicht in deren Pfad oder Abfrage)."""
    funde, belegt = [], []
    for m in ADRESSE.finditer(text):
        funde.append(m.group().rstrip(".,;:!?"))
        belegt.append(m.span())
    for m in GITHUB_OHNE_SCHEMA.finditer(text):
        if not any(a <= m.start() < b for a, b in belegt):
            funde.append("https://" + m.group().rstrip(".,;:!?"))
    ergebnis = []
    for f in funde:
        try:
            ergebnis.append(urllib.parse.urlsplit(f))
        except ValueError:
            continue
    return ergebnis


def ist_pr_adresse(adresse):
    """GitHub-PR: Host github.com oder www.github.com und Pfad besitzer/repo/pull/N. Eine
    Adresse mit [ im Host ist nie eine PR-Adresse."""
    if "[" in adresse.netloc:
        return False
    try:
        host = (adresse.hostname or "").lower()
    except ValueError:
        return False
    return (adresse.scheme.lower() in ("http", "https") and host in GITHUB_HOSTS
            and bool(PR_PFAD.fullmatch(adresse.path)))


def verweise(text):
    """(lokale Ziele, extern): lokale Ziele ohne Alias, Anker und .md, mit Ordner, wenn
    angegeben, in NFC; extern ist wahr, sobald eine Adresse mit Schema vorkommt."""
    lokal, fremd = [], []
    roh = [w.split("|", 1)[0].split("#", 1)[0] for w in WIKILINK.findall(text)]
    for ziel in MDLINK.findall(text):
        if SCHEMA.match(ziel):
            fremd.append(ziel)
            continue
        roh.append(urllib.parse.unquote(ziel.split("#", 1)[0]))
    # Extern: ein Markdown-Ziel mit Schema oder eine Adresse mit Schema im Text (ADRESSE,
    # auch mailto:). GitHub ohne Schema macht einen Eintrag nicht extern.
    extern = bool(fremd) or bool(ADRESSE.search(text))
    for ziel in roh:
        ziel = nfc(ziel.strip())
        while ziel.startswith("./") or ziel.startswith("../"):
            ziel = ziel.split("/", 1)[1]
        ziel = ohne_md(ziel.strip("/"))
        if ziel:
            lokal.append(ziel)
    return lokal, extern


def verweisziele(text):
    return verweise(text)[0]


class Ablage:
    """Dateien einer Ablage fuer die Aufloesung von Verweisen wie in Obsidian: Ohne Ordner
    gilt der Dateiname, mit Ordner muss das Ende des Pfads passen."""

    def __init__(self, pfade):
        self.nach_name = {}
        for p in pfade:
            p = ohne_md(nfc(p))
            self.nach_name.setdefault(p.rsplit("/", 1)[-1], set()).add(p)

    def loest_auf(self, ziel):
        ziel = nfc(ziel)
        kandidaten = self.nach_name.get(ziel.rsplit("/", 1)[-1], set())
        if "/" not in ziel:
            return bool(kandidaten)
        return any(k == ziel or k.endswith("/" + ziel) for k in kandidaten)


def echtes_datum(jahr, monat, tag):
    try:
        dt.date(jahr, monat, tag)
        return True
    except ValueError:
        return False


def hat_datum(text):
    """Nur echte Kalenderdaten. TT.MM. ohne Jahr laesst den 29.02. zu."""
    for m in DATUM_DE.finditer(text):
        jahr = m.group(3)
        jahr = 2000 if jahr is None else int(jahr) + (2000 if len(jahr) == 2 else 0)
        if echtes_datum(jahr, int(m.group(2)), int(m.group(1))):
            return True
    for m in DATUM_ISO.finditer(text):
        if echtes_datum(int(m.group(1)), int(m.group(2)), int(m.group(3))):
            return True
    return False


def dateinamen_unter(wurzel):
    return {p.rsplit("/", 1)[-1] for p in pfade_unter(wurzel)}


def pfade_unter(wurzel):
    """Relative Pfade (mit /) aller Dateien unter wurzel, ohne .git."""
    pfade = set()
    if wurzel:
        for dp, dn, fn in os.walk(wurzel, onerror=walk_fehler):
            dn[:] = [d for d in dn if d != ".git"]
            rel = os.path.relpath(dp, wurzel)
            for f in fn:
                pfade.add(f if rel == "." else f"{rel.replace(os.sep, '/')}/{f}")
    return pfade


def pr_muster(repos):
    """Regex fuer PR-Angaben mit bekanntem Repo, None ohne Repo-Liste."""
    if not repos:
        return None
    alternativen = "|".join(re.escape(r) for r in sorted(repos, key=len, reverse=True))
    return re.compile(rf"(?<![\w.-])(?:[\w.-]+/)?(?:{alternativen})\s?(?:PR\s?)?#\d+\b", re.I)


def lokale_fundstellen(koerper, args):
    """Pfade aus Code-Spannen, die mit / oder ~/ beginnen. Platzhalter zaehlen nicht, und
    absolute Angaben brauchen mindestens zwei Teile: /clear oder /loop sind Befehle. Eine
    Spanne mit Leerzeichen zaehlt als ganzer Pfad, wenn dieser existiert, sonst gilt das
    erste Wort."""
    pfade = []
    for span in CODESPAN.findall(koerper):
        ganz = span.strip()
        token = ganz.split()[0] if ganz else ""
        if (ganz != token and (ganz.startswith("/") or ganz.startswith("~/"))
                and not PLATZHALTER.search(ganz) and existiert(ganz, args) is True):
            token = ganz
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


GELTUNG_ISO = re.compile(r"(\d{4})-(\d{2})-(\d{2})")
GELTUNG_DE = re.compile(r"(\d{1,2})\.(\d{1,2})\.(\d{4}|\d{2})")


def geltungsdatum(wert):
    """Wert eines Geltungsfelds: "" (leer), ein Datum oder None (unlesbar). Gelesen wird nach
    Entfernen von Kommentar und einem Paar Anfuehrungszeichen genau ein Datum, JJJJ-MM-TT,
    TT.MM.JJJJ oder TT.MM.JJ. Alles andere ist unlesbar, auch ein Blockwert (> oder |)."""
    wert = wert.strip()
    wert = "" if wert.startswith("#") else re.sub(r"\s+#.*$", "", wert).strip()
    if len(wert) >= 2 and wert[0] == wert[-1] and wert[0] in "\"'":
        wert = wert[1:-1].strip()
    if not wert:
        return ""
    m = GELTUNG_ISO.fullmatch(wert)
    if m:
        j, mo, t = int(m.group(1)), int(m.group(2)), int(m.group(3))
    else:
        m = GELTUNG_DE.fullmatch(wert)
        if not m:
            return None
        t, mo, j = int(m.group(1)), int(m.group(2)), m.group(3)
        j = int(j) + (2000 if len(j) == 2 else 0)
    return dt.date(j, mo, t) if echtes_datum(j, mo, t) else None


def einrueckung(zeile):
    return len(zeile) - len(zeile.lstrip(" \t"))


FELD = re.compile(r"^\s*[A-Za-z_][\w-]*:(?:\s|$)")


def lies_eintrag(roh, args):
    """Wie zerlege(), aber jedes Geltungsfeld muss leer oder genau ein Datum sein. Die naechste
    nicht leere Zeile ist ein neues Feld, nicht tiefer eingerueckt, oder das Ende des Kopfes;
    alles andere (Folgezeile, Liste, Kommentarzeile) macht den Eintrag unlesbar.
    Das Feld traegt danach das Datum als JJJJ-MM-TT oder "" (leer)."""
    teile = zerlege(roh)
    if teile is None:
        return None
    felder, kopf, koerper = teile
    schluessel = re.compile(rf"^\s*({'|'.join(map(re.escape, args.geltungsfeld))}):(.*)$")
    zeilen = kopf.splitlines()
    gelesen = {}
    for i, zeile in enumerate(zeilen):
        m = schluessel.match(zeile)
        if not m:
            continue
        datum = geltungsdatum(m.group(2))
        if datum is None:
            return None
        folge = next((z for z in zeilen[i + 1:] if z.strip()), None)
        if folge is not None and not (FELD.match(folge) and einrueckung(folge) <= einrueckung(zeile)):
            return None
        gelesen.setdefault(m.group(1), datum.isoformat() if datum else "")
    felder.update(gelesen)
    return felder, kopf, koerper


def ordnername(args):
    """Ort des Gedaechtnisses fuer Verweise mit Ordner: der Pfad im Repo oder der Ordner selbst."""
    return args.pfad.strip("/") if args.git else pathlib.Path(args.dir).resolve().name


# ---------- Zaehlen, Fragen 2 bis 4 ----------

def zaehle(args, dateien):
    eintraege = [(n, r) for n, r in dateien if not ausgeschlossen(n, args)]
    gedaechtnis = Ablage(f"{ordnername(args)}/{n}" for n, _ in dateien)
    transkripte = None
    if args.transkripte:
        transkripte = {n[:-6] for n in dateinamen_unter(args.transkripte) if n.endswith(".jsonl")}
    vault = None
    if args.vault:
        vault = Ablage(pfade_unter(args.vault))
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
        teile = lies_eintrag(roh, args)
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
        ziele, extern = verweise(koerper)
        for ziel in ziele:
            if gedaechtnis.loest_auf(ziel):
                intern += 1
                continue
            if vault is not None and vault.loest_auf(ziel):
                vault_ok = True
        pr_ok = bool((pr_mit_repo and pr_mit_repo.search(koerper))
                     or any(ist_pr_adresse(a) for a in adressen(koerper)) or COMMIT.search(koerper))

        z["h2.datum"] += datum
        if transkripte is not None:
            z["h2.anker.sitzung"] += sitzung_ok
        if vault is not None:
            z["h2.anker.vault"] += vault_ok
        z["h2.anker.pr_commit"] += pr_ok
        z["h2.herkunft_belegt"] += datum and (sitzung_ok or vault_ok or pr_ok)
        z["h2.verweise_nur_intern"] += bool(ziele) and intern == len(ziele) and not extern

        geltung = [lies_datum(felder[f]) for f in args.geltungsfeld if f in felder]
        geltung = [g for g in geltung if g]
        if geltung:
            z["g1.geltung_festgelegt"] += 1
            if stichtag and min(geltung) < stichtag:
                z["g1.abgelaufen"] += 1

        pfade = lokale_fundstellen(koerper, args)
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


def oberste_ebene(pfad_im_repo, pfad):
    """Liegt die Datei direkt im Gedaechtnisordner, nicht in einem Unterordner?"""
    return (pfad_im_repo.startswith(pfad + "/")
            and "/" not in pfad_im_repo[len(pfad) + 1:])


def zaehle_verlauf(args, dateien):
    """Frage 4 aus dem Git-Verlauf bis --stand: Anlagen, Umbenennungen, Loeschungen, Restverweise."""
    pfad = args.pfad.strip("/")
    # --cc: Bei einem Merge erscheinen nur Aenderungen, die erst im Merge entstehen (Status je
    # Elternteil, etwa DD). Was aus einem Seitenzweig kommt, steht schon bei dessen Commit.
    # -z: Git quotiert keine Namen. Jeder Wert endet mit NUL: Kopf "C <hash>", dann je Aenderung
    # Status und ein Pfad, bei R/C ausserhalb eines Merges zwei Pfade.
    log = git(args.git, "log", "-M", "--cc", "-z", "--format=C %H", "--name-status", args.stand, "--",
              pfad + "/", text=False)
    if log.returncode != 0:
        raise Abbruch(3, "git log am Stand fehlgeschlagen")
    angelegt, geloescht, commits = set(), {}, set()
    umbenannt = 0
    commit = None
    werte_ = log.stdout.decode("utf-8", "replace").split("\0")
    i = 0
    while i < len(werte_):
        art = werte_[i].lstrip("\n")
        i += 1
        if not art:
            continue
        if art.startswith("C "):
            commit = art[2:]
            continue
        merge = len(art) > 1 and not art[1:].isdigit()
        anzahl = 2 if art[0] in "RC" and not merge else 1
        teile = [art, *werte_[i:i + anzahl]]
        i += anzahl
        for p in teile[1:]:
            if p.startswith(pfad + "/") and p.endswith(".md"):
                pruefe_name(p[len(pfad) + 1:])
        if merge:
            # Merge: zaehlt nur, wenn die Aenderung gegen jeden Elternteil gleich ist.
            art = art[0] if len(set(art)) == 1 and art[0] in "ADR" else ""
        # Nur die oberste Ebene ist Gedaechtnis. Eine Umbenennung ueber die Ebene hinweg
        # zaehlt als Anlage (hinein) oder Loeschung (heraus).
        oben = [oberste_ebene(p, pfad) for p in teile[1:3]]
        if art.startswith("R") and len(oben) == 2 and oben[0] != oben[1]:
            art = "A" if oben[1] else "D"
            teile = teile[:2] if oben[0] else teile[2:3] * 2
            oben = [True]
        if not oben[0]:
            continue
        alt = nfc(teile[1].rsplit("/", 1)[-1])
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
    # Gleiche Aufloesung wie bei Verweisen: ohne Ordner der Dateiname, mit Ordner das Pfadende.
    # Restverweise gelten nur dem zuletzt geloeschten Namen; fruehere Namen einer Datei, die
    # umbenannt und dann geloescht wurde, sind eine genannte Grenze.
    weg_ablage = Ablage(f"{pfad}/{s}" for s in weg_staemme)
    rest, rest_ziele, rest_dateien = 0, set(), set()
    for name, roh in dateien:
        try:
            text = roh.decode("utf-8")
        except UnicodeDecodeError:
            continue
        for ziel in verweisziele(text):
            if weg_ablage.loest_auf(ziel):
                rest += 1
                rest_ziele.add(ziel.rsplit("/", 1)[-1])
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
        name, klasse = nfc(teile[0].strip()), teile[1].strip()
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

def frage5(args, dateien, schutz):
    try:
        kennungen = []
        for zeile in pathlib.Path(args.kennungen).read_text(encoding="utf-8").splitlines():
            if not zeile.strip() or zeile.lstrip().startswith("#"):
                continue
            kunde, bereich, kennung = [t.strip() for t in zeile.split("\t")]
            kennungen.append((kunde, bereich, re.compile(rf"(?<!\w){re.escape(kennung)}(?!\w)", re.I)))
    except (OSError, UnicodeDecodeError, ValueError):
        raise Abbruch(1, "Kennungsdatei nicht lesbar oder nicht dreispaltig")
    ziel = pruefe_ziel(args.intern_aus)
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
        teile = lies_eintrag(roh, args)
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
    zeilen = [f"{k}={z[k]}" for k in sorted(z)]
    leckschutz(zeilen, schutz)
    schreibe_neu(ziel, "".join(z_ + "\n" for z_ in zeilen))


def in_git_baum(ordner):
    """Wahr, wenn ordner in einem Git-Arbeitsbaum liegt oder das nicht sicher auszuschliessen
    ist: ein .git in einem uebergeordneten Ordner (auch kaputt) oder Git sagt es."""
    try:
        for o in (ordner, *ordner.parents):
            if os.path.lexists(o / ".git"):
                return True
    except OSError:
        return True
    r = git(ordner, "rev-parse", "--is-inside-work-tree")
    if r.returncode == 0:
        return True  # im Arbeitsbaum ("true") oder im Git-Ordner selbst ("false")
    # Nur die eindeutige Antwort "kein Repo" gilt als draussen, jede andere Stoerung sperrt.
    return "not a git repository" not in r.stderr


def pruefe_ziel(angabe):
    """Ziel fuer Frage 5: weder der angegebene noch der aufgeloeste Ort liegt in Git."""
    angegeben = pathlib.Path(os.path.abspath(angabe))
    ziel = angegeben.resolve()
    if not ziel.parent.is_dir():
        raise Abbruch(6, "--intern-aus nicht schreibbar")
    if in_git_baum(angegeben.parent) or in_git_baum(ziel.parent):
        raise Abbruch(6, "--intern-aus liegt in einem Git-Arbeitsbaum")
    return ziel


def schreibe_neu(ziel, inhalt):
    """Schreibt in eine neue Datei mit Rechten 600 im Zielordner und ersetzt dann das Ziel.
    So erbt das Ergebnis weder weite Rechte noch einen Hardlink des alten Ziels."""
    tmp = None
    try:
        # Zwischen Anlegen und Registrieren darf kein Abbruch kommen: Signale kurz blockieren.
        # Ein Signal in dieser Zeit wird danach zugestellt und findet die Datei registriert.
        alt = signal.pthread_sigmask(signal.SIG_BLOCK, ABBRUCHSIGNALE)
        try:
            fd, tmp = tempfile.mkstemp(dir=ziel.parent, prefix=".zaehlen-", suffix=".tmp")
            LAUFENDE_DATEIEN.add(tmp)
        finally:
            signal.pthread_sigmask(signal.SIG_SETMASK, alt)
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(inhalt)
        os.replace(tmp, ziel)
        LAUFENDE_DATEIEN.discard(tmp)
    except OSError:
        if tmp:
            try:
                os.unlink(tmp)
            except OSError:
                pass
            LAUFENDE_DATEIEN.discard(tmp)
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
        namen.update(m.group(1) for m in re.finditer(r"^ {0,3}#{1,6}[ \t]+(.+?)(?:[ \t]+#+)?[ \t]*$", koerper, re.M))
        ziele = verweisziele(koerper)
        namen.update(ziele)
        namen.update(z.rsplit("/", 1)[-1] for z in ziele)  # auch der Dateiname allein
    # Reine Datums- oder Zahlenziele (Tagesnotizen) verraten nichts und kollidieren sonst
    # mit der Zeile stichtag=.
    return {nfc(n.strip()).lower() for n in namen
            if len(n.strip()) >= 4 and not re.fullmatch(r"[\d\s.:/-]+", n.strip())}


def leckschutz(zeilen, schutz):
    for zeile in zeilen:
        klein = nfc(zeile).lower()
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


AUFRUF_FALSCH = "Aufruf falsch (Option fehlt, ist unbekannt oder passt nicht); siehe --help"


class Aufrufpruefung(argparse.ArgumentParser):
    """Meldet Aufruffehler mit festem Text und Exit 1: Die Meldung von argparse nennt das
    falsche Argument, und das kann eine Kennung oder ein Pfad sein."""

    def error(self, message):
        sys.stderr.write(f"zaehlen.py: {AUFRUF_FALSCH}\n")
        sys.exit(1)


def argumente(argv):
    p = Aufrufpruefung(description="Zaehlt ein Agentengedaechtnis, nur Summen.", allow_abbrev=False)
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
    a.ausschliessen = [nfc(n) for n in (a.ausschliessen or ["MEMORY.md"])]
    a.praefix_ausschliessen = [nfc(n) for n in a.praefix_ausschliessen]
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


# Zwischendateien von Frage 5, die ein Abbruch entfernt.
LAUFENDE_DATEIEN = set()
ABBRUCHSIGNALE = {signal.SIGINT, signal.SIGTERM}


def bei_abbruch(signum, frame):
    """SIGINT und SIGTERM: Zwischendateien entfernen, fester Text, Exit 128 + Signal."""
    for tmp in list(LAUFENDE_DATEIEN):
        try:
            os.unlink(tmp)
        except OSError:
            pass
    os.write(2, b"zaehlen.py: abgebrochen\n")
    os._exit(128 + signum)


def signale_einrichten():
    """SIGINT und SIGTERM enden mit festem Text statt Traceback und raeumen auf. Eine
    geschlossene Ausgabe-Pipe beendet das Skript ueber SIGPIPE, statt dass Python einen
    BrokenPipeError mit Pfad meldet. SIGKILL laesst sich nicht abfangen (README)."""
    for s in ABBRUCHSIGNALE:
        signal.signal(s, bei_abbruch)
    if hasattr(signal, "SIGPIPE"):
        signal.signal(signal.SIGPIPE, signal.SIG_DFL)


def main(argv=None):
    args = argumente(sys.argv[1:] if argv is None else argv)
    schutz = set()
    try:
        dateien = lies_quelle(args)
        schutz = schutzliste(dateien)
        if args.frage5:
            frage5(args, dateien, schutz)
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
    signale_einrichten()
    sys.exit(main())
