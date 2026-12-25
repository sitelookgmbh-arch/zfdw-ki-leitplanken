#!/usr/bin/env python3
"""Zaehlt, wie viele gemergte Pull Requests binnen einer Frist nachgebessert wurden. Nur lesen.

Aufruf (Python ab 3.9, nur Standardbibliothek, dazu git und gh):
  nachbesserungen.py --repo PFAD [--stand REV] [--frist 30]
                     [--titel-woerter fix,behebe,korrigiere,repariere,revert]
                     [--titel-enthaelt revert] [--branch-praefix fix/]
                     [--limit 10000] [--prs DATEI]
                     [--von ZEIT] [--bis ZEIT] [--einzeln DATEI] [--streng]

Gezaehlt wird je Pull Request A: A gilt als nachgebessert, wenn ein spaeter gemergter
Korrektur-PR B mit merge(A) < merge(B) <= merge(A) + Frist mindestens eine Zeile aendert oder
loescht, die `git blame` am Elternstand von B einem Commit von A zuschreibt.

Korrektur-PR, Hauptmass: Der Titel beginnt mit einem der Titel-Woerter (als ganzes Wort, Gross-
und Kleinschreibung egal) oder enthaelt eines der Woerter aus --titel-enthaelt. Zweite Zeile:
zusaetzlich zaehlt ein PR, dessen Branch mit --branch-praefix beginnt.

Nenner: nur PRs, deren Frist am Stand vollstaendig abgelaufen ist (merge(A) + Frist <= Zeit des
Stand-Commits). Es zaehlen nur PRs, deren Merge-Commit auf der Hauptlinie (first-parent) des
Stands liegt; ein zweiter Lauf mit demselben Stand ergibt dieselbe Ausgabe.

Commits von A: bei Squash-Merge der eine Commit auf der Hauptlinie; bei echtem Merge-Commit
dieser und alle Commits, die er gegenueber seinem ersten Elternteil mitbringt.

Abbruch statt zu kleiner Zahl (Exit 3): flacher Klon, PR-Liste moeglicherweise abgeschnitten
(so viele PRs wie --limit), Rebase-Merge erkannt. Erkennung des Rebase-Merges: Direkt vor dem
Merge-Commit eines PR liegt auf der Hauptlinie ein Commit, der zu keinem PR gehoert und denselben
Committer und dieselbe Commit-Zeit hat (bis 2 Sekunden Abstand). Das ist eine Heuristik.

Zeitfenster (--von, --bis, UTC, je einschliesslich; JJJJ-MM-TT oder JJJJ-MM-TTTHH:MM:SSZ, ein
Datum bei --bis meint das Ende des Tages): begrenzt nur den Nenner auf PRs, die im Fenster
uebernommen wurden. Zuordnung und Korrekturen laufen ueber die volle PR-Liste; eine Korrektur
nach --bis zaehlt also fuer eine Aenderung davor.

--einzeln DATEI: CSV mit einer Zeile je PR auf der Hauptlinie (bei Fenster: je PR im Fenster),
nach Nummer sortiert, ohne Titel, Branch- und Personennamen. Spalten: pr, uebernahme_utc,
frist_abgelaufen, treffer_titel, treffer_titel_oder_branch, ausloesende_korrekturen,
korrektur_nach_titel, korrektur_nach_branch, geaenderte_zeilen. Zaehlt man die Zeilen mit
frist_abgelaufen = ja, ergibt sich der Nenner; darunter die mit treffer_titel bzw.
treffer_titel_oder_branch = ja ergeben die beiden Zaehlzeilen. Geschrieben wird nur nach einer
vollstaendigen Messung.

--streng: bricht bei jedem Fehler von git blame ab (Exit 3), statt die Datei auszulassen.

Diff mit festgelegten Optionen (DIFF_FORMAT, GIT_FEST): Praefixe a/ b/, kein externes Diff, keine
Textkonvertierung, keine zusammengelegten Bloecke, Verfahren Myers, Umbenennungen ohne Grenze,
Submodule immer, Binaergrenze 512 MiB, keine nutzerweiten Attribute, GIT_DIFF_OPTS wirkt nicht.
Aktive Zeilen in .git/info/attributes brechen ab (Exit 3). Im Repo versionierte .gitattributes
wirken weiter, andere Git-Versionen koennen abweichen. Kopf und Inhalt getrennt ueber die
Blocklaengen; was nicht in dieses Schema passt, bricht ab (Exit 3). Die CSV wird ueber eine
temporaere Datei geschrieben; scheitert das, bleibt eine vorhandene Datei unveraendert (Exit 3).
Eine vorhandene Datei behaelt ihre Rechte, ein symbolischer Link bleibt.

Ausgabe: zwei Zeilen mit Anzahl und Anteil, dazu Stand, Zeitraum und Nenner.
Exit 0 = gezaehlt, 2 = Aufruffehler, 3 = Messung abgebrochen.
"""
import argparse
import csv
import datetime as dt
import io
import json
import pathlib
import re
import os
import subprocess
import sys
import tempfile
from collections import defaultdict

GH_FELDER = "number,title,headRefName,mergeCommit,mergedAt"


class Abbruch(Exception):
    pass


# Fest fuer jeden Git-Aufruf: Binaergrenze auf der Git-Vorgabe (512 MiB), keine nutzerweiten
# Attribute (core.attributesFile). GIT_DIFF_OPTS wird nicht weitergegeben.
GIT_FEST = ("-c", "core.quotepath=off", "-c", "core.bigFileThreshold=512m",
            "-c", f"core.attributesFile={os.devnull}")


def git(repo, *args, pruefen=True):
    """Bytes lesen und selbst dekodieren: kein Zeilenende-Umbau, kein Abbruch an fremder Kodierung."""
    umgebung = {k: v for k, v in os.environ.items() if k != "GIT_DIFF_OPTS"}
    out = subprocess.run(["git", "-C", repo, *GIT_FEST, *args],
                         capture_output=True, env=umgebung)
    out.stdout = out.stdout.decode("utf-8", "surrogateescape")
    out.stderr = out.stderr.decode("utf-8", "replace")
    if pruefen and out.returncode != 0:
        raise Abbruch(f"git {' '.join(args[:2])} schlug fehl: {out.stderr.strip()}")
    return out


def zeilen(text):
    """Nur an \\n trennen; splitlines() trennte auch an U+2028, Seitenvorschub und anderen."""
    teile = text.split("\n")
    if teile and teile[-1] == "":
        teile.pop()
    return teile


def zeit(s):
    return int(dt.datetime.strptime(s, "%Y-%m-%dT%H:%M:%SZ")
               .replace(tzinfo=dt.timezone.utc).timestamp())


def grenze(s, ende):
    """--von/--bis als Sekunden (UTC). Ein Datum bei --bis meint das Ende des Tages."""
    try:
        if re.fullmatch(r"\d{4}-\d{2}-\d{2}", s):
            tag = dt.datetime.strptime(s, "%Y-%m-%d").replace(tzinfo=dt.timezone.utc)
            return int(tag.timestamp()) + (86399 if ende else 0)
        return zeit(s)
    except ValueError:
        raise argparse.ArgumentTypeError(f"Zeit nicht lesbar: {s} (JJJJ-MM-TT oder "
                                         "JJJJ-MM-TTTHH:MM:SSZ)")


def iso(sekunden):
    return dt.datetime.fromtimestamp(sekunden, dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def datum(sekunden, mit_uhrzeit=False):
    t = dt.datetime.fromtimestamp(sekunden, dt.timezone.utc)
    return t.strftime("%Y-%m-%d %H:%M UTC" if mit_uhrzeit else "%Y-%m-%d")


def lade_prs(repo, datei, limit):
    if datei:
        prs = json.loads(pathlib.Path(datei).read_text(encoding="utf-8"))
    else:
        out = subprocess.run(["gh", "pr", "list", "--state", "merged", "--limit", str(limit),
                              "--json", GH_FELDER], cwd=repo, capture_output=True, text=True)
        if out.returncode != 0:
            raise Abbruch(f"gh pr list schlug fehl: {out.stderr.strip()}")
        prs = json.loads(out.stdout)
    if len(prs) >= limit:
        raise Abbruch(f"PR-Liste moeglicherweise abgeschnitten: {len(prs)} Eintraege bei "
                      f"--limit {limit}. Mit groesserem --limit wiederholen.")
    return prs


def korrektur_regeln(a):
    woerter = [w.strip() for w in a.titel_woerter.split(",") if w.strip()]
    enthaelt = [w.strip().lower() for w in a.titel_enthaelt.split(",") if w.strip()]
    anfang = re.compile(r"^\s*(?:" + "|".join(re.escape(w) for w in woerter) + r")\b", re.I) \
        if woerter else None

    def nach_titel(p):
        t = p["title"]
        return bool((anfang and anfang.match(t)) or any(w in t.lower() for w in enthaelt))

    def nach_branch(p):
        return bool(a.branch_praefix) and p.get("headRefName", "").startswith(a.branch_praefix)

    return nach_titel, nach_branch


def hauptlinie(repo, stand):
    """[(sha, eltern, commit-zeit, committer)] auf der first-parent-Linie, neueste zuerst."""
    out = git(repo, "log", "--no-show-signature", "--first-parent",
              "--format=%H%x00%P%x00%ct%x00%cn <%ce>", stand)
    linie = []
    for z in zeilen(out.stdout):
        sha, eltern, ct, wer = z.split("\x00")
        linie.append((sha, eltern.split(), int(ct), wer))
    return linie


def pruefe_rebase(linie, pr_von):
    for i, (sha, _, ct, wer) in enumerate(linie[:-1]):
        if sha not in pr_von:
            continue
        vor, _, ct_vor, wer_vor = linie[i + 1]
        if vor not in pr_von and wer_vor == wer and abs(ct - ct_vor) <= 2:
            raise Abbruch(f"Rebase-Merge erkannt: Commit {vor[:12]} vor dem Merge-Commit von "
                          f"PR #{pr_von[sha]} gehoert zu keinem PR, hat aber denselben Committer "
                          "und dieselbe Zeit. Das Skript setzt Squash- oder Merge-Commits voraus.")


def eigentuemer(repo, prs, linie):
    """{commit: PR-Nummer}: Squash-Commit bzw. Merge-Commit samt mitgebrachter Commits."""
    eltern = {sha: e for sha, e, _, _ in linie}
    von = {}
    for p in prs:
        m = p["mergeCommit"]["oid"]
        von[m] = p["number"]
        if len(eltern[m]) > 1:
            for c in git(repo, "rev-list", m, "--not", eltern[m][0]).stdout.split():
                von.setdefault(c, p["number"])
    return von


# Fest bei jedem Diff-Aufruf, gegen diese Nutzer- und Repo-Einstellungen: Praefixe a/ und b/
# (diff.noprefix, diff.mnemonicPrefix, diff.srcPrefix), kein externes Diff-Programm, keine
# Textkonvertierung, keine zusammengelegten Bloecke (diff.interHunkContext), Pfade ab der Wurzel
# (diff.relative), Submodule im Standardformat und immer beruecksichtigt (diff.submodule,
# diff.ignoreSubmodules), Verfahren Myers wie Git vorgibt (diff.algorithm), Umbenennungen ohne
# Grenze (diff.renameLimit; -l0 heisst unbegrenzt).
DIFF_FORMAT = ("--no-ext-diff", "--no-textconv", "--src-prefix=a/", "--dst-prefix=b/",
               "--no-relative", "--submodule=short", "--ignore-submodules=none",
               "--diff-algorithm=myers", "-l0", "--inter-hunk-context=0", "--no-color")
C_FOLGE = {"a": 7, "b": 8, "t": 9, "n": 10, "v": 11, "f": 12, "r": 13, '"': 34, "\\": 92}
BLOCK = re.compile(r"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@")


def diff_pfad(s):
    """Pfad aus einer Kopfzeile ---/+++. Git setzt besondere Pfade in Anfuehrungszeichen."""
    if s.endswith("\t"):  # Git haengt bei Leerzeichen im Pfad einen Tabulator an
        s = s[:-1]
    if not s.startswith('"'):
        return s
    if len(s) < 2 or not s.endswith('"'):
        raise Abbruch("Diff nicht lesbar: Pfad in Anfuehrungszeichen ohne Ende.")
    innen, roh, i = s[1:-1], bytearray(), 0
    while i < len(innen):
        c = innen[i]
        if c == '"':
            raise Abbruch("Diff nicht lesbar: Anfuehrungszeichen im Pfad.")
        if c != "\\":
            roh += c.encode("utf-8", "surrogateescape")
            i += 1
        elif innen[i + 1:i + 2] in C_FOLGE and innen[i + 1:i + 2]:
            roh.append(C_FOLGE[innen[i + 1]])
            i += 2
        elif re.fullmatch(r"[0-3][0-7][0-7]", innen[i + 1:i + 4]):
            roh.append(int(innen[i + 1:i + 4], 8))
            i += 4
        else:
            raise Abbruch("Diff nicht lesbar: unbekannte Folge im Pfad.")
    return roh.decode("utf-8", "surrogateescape")


def alte_datei(z):
    pfad = diff_pfad(z[4:])
    if pfad == "/dev/null":
        return None
    if not pfad.startswith("a/"):
        raise Abbruch("Diff nicht lesbar: Kopfzeile ohne Praefix a/.")
    return pfad[2:]


def geaenderte_alte_zeilen(repo, sha, elter):
    """{datei_am_elternstand: [(von, bis)]} fuer geaenderte oder geloeschte Zeilen.

    Inhalt und Kopf werden ueber die Blocklaengen aus der @@-Zeile getrennt: Eine geloeschte Zeile
    `-- alt` erscheint als `--- alt` und ist Inhalt. Was nicht in dieses Schema passt, bricht ab.
    """
    diff = git(repo, "diff", *DIFF_FORMAT, "-U0", "-M", elter, sha).stdout
    ergebnis, datei, kopf = defaultdict(list), None, False
    rest_alt = rest_neu = nr = 0
    for z in zeilen(diff):
        if rest_alt or rest_neu:
            if z.startswith("-") and rest_alt:
                alt = ergebnis[datei]
                if alt and alt[-1][1] == nr - 1:
                    alt[-1] = (alt[-1][0], nr)
                else:
                    alt.append((nr, nr))
                nr, rest_alt = nr + 1, rest_alt - 1
            elif z.startswith("+") and rest_neu:
                rest_neu -= 1
            elif (z.startswith(" ") or z == "") and rest_alt and rest_neu:
                # Kontext; leer statt " " bei diff.suppressBlankEmpty
                nr, rest_alt, rest_neu = nr + 1, rest_alt - 1, rest_neu - 1
            elif not z.startswith("\\"):
                raise Abbruch("Diff nicht lesbar: Block kuerzer als angegeben.")
            continue
        m = BLOCK.match(z)
        if z.startswith("diff --git "):
            datei, kopf = None, True
        elif kopf and z.startswith("--- "):
            datei = alte_datei(z)
        elif m:
            rest_alt = int(m.group(2) if m.group(2) is not None else 1)
            rest_neu = int(m.group(4) if m.group(4) is not None else 1)
            nr, kopf = int(m.group(1)), False
            if rest_alt and datei is None:
                raise Abbruch("Diff nicht lesbar: geloeschte Zeilen ohne alte Datei.")
        elif not (kopf or z.startswith("\\")):
            raise Abbruch("Diff nicht lesbar: unerwartete Zeile ausserhalb eines Blocks.")
    if rest_alt or rest_neu:
        raise Abbruch("Diff nicht lesbar: letzter Block unvollstaendig.")
    return {d: b for d, b in ergebnis.items() if b}


def blame_commits(repo, elter, datei, bereiche):
    # Ohne Textkonvertierung und ohne Liste uebergangener Commits (blame.ignoreRevsFile): Die
    # Zuordnung haengt sonst von Nutzer- oder Repo-Einstellungen ab.
    args = ["blame", "--porcelain", "--no-textconv", "--ignore-revs-file="]
    for beginn, ende in bereiche:
        args += ["-L", f"{beginn},{ende}"]
    out = git(repo, *args, elter, "--", datei, pruefen=False)
    if out.returncode != 0:
        return None
    return {z.split()[0] for z in zeilen(out.stdout) if re.match(r"^[0-9a-f]{40} \d+ \d+", z)}


def geaenderte_zeilen(repo, sha, elter):
    """Hinzugefuegte plus geloeschte Zeilen gegenueber dem ersten Elternteil (binaer: 0)."""
    summe = 0
    for z in zeilen(git(repo, "diff", *DIFF_FORMAT, "--numstat", "-M", elter, sha).stdout):
        m = re.match(r"^(\d+|-)\t(\d+|-)\t", z)
        if not m:
            raise Abbruch("Diff nicht lesbar: unerwartete Zeile in --numstat.")
        if m.group(1) != "-" and m.group(2) != "-":
            summe += int(m.group(1)) + int(m.group(2))
    return summe


def pruefe_lokale_attribute(repo):
    """.git/info/attributes laesst sich per Aufruf nicht abschalten: bei aktiven Zeilen abbrechen."""
    pfad = pathlib.Path(repo) / git(repo, "rev-parse", "--git-path", "info/attributes").stdout.strip()
    try:
        inhalt = pfad.read_bytes().decode("utf-8", "surrogateescape")
    except FileNotFoundError:
        return
    except OSError as e:
        raise Abbruch(f"Lokale Attribute nicht lesbar ({e.strerror or type(e).__name__}).")
    if any(z.strip() and not z.lstrip().startswith("#") for z in inhalt.split("\n")):
        raise Abbruch("Lokale Attribute in .git/info/attributes aendern die Diff-Auswertung; "
                      "Datei leeren oder Messung in einem frischen Klon wiederholen.")


def zaehle(a):
    repo = str(pathlib.Path(a.repo).expanduser())
    if git(repo, "rev-parse", "--is-shallow-repository").stdout.strip() == "true":
        raise Abbruch("Flacher Klon: git blame saehe nicht die ganze Geschichte. "
                      "Vollstaendig klonen oder `git fetch --unshallow`.")
    pruefe_lokale_attribute(repo)
    stand = git(repo, "rev-parse", "--verify", a.stand + "^{commit}").stdout.strip()
    stand_zeit = int(git(repo, "show", "--no-show-signature", "-s", "--format=%ct", stand).stdout)
    linie = hauptlinie(repo, stand)
    auf_linie = {sha for sha, _, _, _ in linie}

    prs = [p for p in lade_prs(repo, a.prs, a.limit)
           if p.get("mergeCommit") and p["mergeCommit"]["oid"] in auf_linie]
    if not prs:
        raise Abbruch("Kein gemergter PR auf der Hauptlinie des Stands.")
    def im_fenster(t_pr):
        return (a.von is None or t_pr >= a.von) and (a.bis is None or t_pr <= a.bis)

    prs.sort(key=lambda p: (zeit(p["mergedAt"]), p["number"]))
    pr_von = {p["mergeCommit"]["oid"]: p["number"] for p in prs}
    pruefe_rebase(linie, pr_von)
    von = eigentuemer(repo, prs, linie)
    eltern = {sha: e for sha, e, _, _ in linie}
    t = {p["number"]: zeit(p["mergedAt"]) for p in prs}

    nach_titel, nach_branch = korrektur_regeln(a)
    frist = a.frist * 86400
    treffer = {"titel": set(), "branch": set()}
    ausloeser = defaultdict(set)
    blame_fehler = 0
    for b in prs:
        ist_titel, ist_branch = nach_titel(b), nach_branch(b)
        if not (ist_titel or ist_branch):
            continue
        sha_b = b["mergeCommit"]["oid"]
        if not eltern[sha_b]:
            continue
        elter = eltern[sha_b][0]
        quellen = set()
        for datei, bereiche in sorted(geaenderte_alte_zeilen(repo, sha_b, elter).items()):
            gefunden = blame_commits(repo, elter, datei, bereiche)
            if gefunden is None and a.streng:
                raise Abbruch(f"git blame schlug fehl (PR #{b['number']}, --streng).")
            if gefunden is None:
                blame_fehler += 1
            else:
                quellen |= gefunden
        for n in {von[c] for c in quellen if c in von}:
            if 0 < t[b["number"]] - t[n] <= frist:
                if ist_titel:
                    treffer["titel"].add(n)
                treffer["branch"].add(n)
                ausloeser[n].add(b["number"])

    voll = [p["number"] for p in prs if t[p["number"]] + frist <= stand_zeit]
    fenster = [p for p in prs if im_fenster(t[p["number"]])]
    if a.von is not None or a.bis is not None:
        voll = [n for n in voll if im_fenster(t[n])]
    einzeln = None
    if a.einzeln:
        ja = {True: "ja", False: "nein"}
        einzeln = []
        for p in sorted(fenster, key=lambda p: p["number"]):
            n, sha = p["number"], p["mergeCommit"]["oid"]
            einzeln.append([n, iso(t[n]), ja[t[n] + frist <= stand_zeit],
                            ja[n in treffer["titel"]], ja[n in treffer["branch"]],
                            " ".join(str(k) for k in sorted(ausloeser[n])),
                            ja[nach_titel(p)], ja[nach_branch(p)],
                            geaenderte_zeilen(repo, sha, eltern[sha][0]) if eltern[sha] else 0])
    return {
        "stand": stand, "stand_zeit": stand_zeit, "frist": a.frist,
        "prs": len(prs), "von": t[prs[0]["number"]], "bis": t[prs[-1]["number"]],
        "voll": len(voll),
        "titel": len(treffer["titel"] & set(voll)),
        "branch": len(treffer["branch"] & set(voll)),
        "blame_fehler": blame_fehler,
        "fenster": (a.von, a.bis, len(fenster)) if a.von is not None or a.bis is not None else None,
        "einzeln": einzeln,
    }


SPALTEN = ["pr", "uebernahme_utc", "frist_abgelaufen", "treffer_titel",
           "treffer_titel_oder_branch", "ausloesende_korrekturen", "korrektur_nach_titel",
           "korrektur_nach_branch", "geaenderte_zeilen"]


def schreibe_einzeln(datei, reihen):
    """Erst in eine temporaere Datei im Zielordner, dann ersetzen: Scheitert das Schreiben, bleibt
    eine vorhandene CSV unveraendert. Die Meldung nennt den Grund, nicht den Pfad."""
    puffer = io.StringIO()
    w = csv.writer(puffer, lineterminator="\n")
    w.writerow(SPALTEN)
    w.writerows(reihen)
    # Ein symbolischer Link bleibt: ersetzt wird die Datei, auf die er zeigt.
    ziel = pathlib.Path(os.path.realpath(datei))
    tmp = None
    try:
        fd, tmp = tempfile.mkstemp(prefix=".einzeln-", suffix=".tmp", dir=ziel.parent)
        try:
            rechte = ziel.stat().st_mode & 0o7777  # vorhandene Datei behaelt ihre Rechte
        except FileNotFoundError:
            maske = os.umask(0)
            os.umask(maske)
            rechte = 0o666 & ~maske
        os.fchmod(fd, rechte)
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as d:
            d.write(puffer.getvalue())
        os.replace(tmp, ziel)
        tmp = None
    except OSError as e:
        raise Abbruch(f"CSV nicht geschrieben ({e.strerror or type(e).__name__}); "
                      "eine vorhandene Datei ist unveraendert.")
    finally:
        if tmp is not None:
            try:
                os.unlink(tmp)
            except OSError:
                pass


def anteil(z, n):
    return f"{100 * z / n:.1f}".replace(".", ",") + " %" if n else "–"


def ausgabe(e, branch_praefix):
    zeilen = [
        f"Nachbesserungen binnen {e['frist']} Tagen",
        f"Stand: {e['stand']} ({datum(e['stand_zeit'], True)})",
        f"Gemergte PRs auf der Hauptlinie: {e['prs']} ({datum(e['von'])} bis {datum(e['bis'])})",
    ]
    if e["fenster"]:
        von, bis, anzahl = e["fenster"]
        zeilen.append(f"Zeitfenster der Uebernahme: {datum(von, True) if von is not None else 'offen'}"
                      f" bis {datum(bis, True) if bis is not None else 'offen'} ({anzahl} PRs)")
    zeilen += [
        f"Davon mit abgelaufener Frist (Nenner): {e['voll']}",
        f"Korrektur nach Titel: {e['titel']} von {e['voll']} ({anteil(e['titel'], e['voll'])})",
        f"Korrektur nach Titel oder Branch {branch_praefix}: {e['branch']} von {e['voll']} "
        f"({anteil(e['branch'], e['voll'])})",
    ]
    if e["blame_fehler"]:
        zeilen.append(f"Hinweis: git blame lief fuer {e['blame_fehler']} Datei(en) nicht; "
                      "deren Zeilen sind nicht gezaehlt.")
    return "\n".join(zeilen)


def main(argv=None):
    ap = argparse.ArgumentParser(description=(__doc__ or "").split("\n")[0])
    ap.add_argument("--repo", required=True, help="lokaler, vollstaendiger Klon")
    ap.add_argument("--stand", default="HEAD", help="Commit, bis zu dem gezaehlt wird")
    ap.add_argument("--frist", type=int, default=30, help="Frist in Tagen (Standard 30)")
    ap.add_argument("--titel-woerter", default="fix,behebe,korrigiere,repariere,revert")
    ap.add_argument("--titel-enthaelt", default="revert")
    ap.add_argument("--branch-praefix", default="fix/")
    ap.add_argument("--limit", type=int, default=10000, help="hoechstens so viele PRs holen")
    ap.add_argument("--prs", help="JSON-Datei mit den Feldern von `gh pr list --json "
                    + GH_FELDER + "` statt der Abfrage bei GitHub")
    ap.add_argument("--von", type=lambda s: grenze(s, False),
                    help="Uebernahme ab (UTC, einschliesslich); begrenzt nur den Nenner")
    ap.add_argument("--bis", type=lambda s: grenze(s, True),
                    help="Uebernahme bis (UTC, einschliesslich); begrenzt nur den Nenner")
    ap.add_argument("--einzeln", help="CSV mit einer Zeile je PR schreiben")
    ap.add_argument("--streng", action="store_true", help="bei jedem blame-Fehler abbrechen")
    a = ap.parse_args(argv)
    if a.frist < 1 or a.limit < 1:
        ap.error("--frist und --limit muessen positiv sein")
    if a.von is not None and a.bis is not None and a.von > a.bis:
        ap.error("--von liegt nach --bis")
    try:
        e = zaehle(a)
        if a.einzeln:
            schreibe_einzeln(a.einzeln, e["einzeln"])
        print(ausgabe(e, a.branch_praefix))
    except Abbruch as e:
        print(f"Abbruch: {e}", file=sys.stderr)
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(main())
