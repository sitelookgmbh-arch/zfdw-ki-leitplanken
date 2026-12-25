#!/usr/bin/env python3
"""Tests und Rot-Beweis fuer werkzeuge/nachbesserungen.py, ohne Netz.

Jeder Test baut ein kleines Git-Repo in einem Temp-Ordner, schreibt die PR-Liste als JSON und
ruft das Skript mit --prs auf. Der Rot-Beweis (Klasse RotBeweis) baut Mutanten des Skripts und
zeigt, dass die zugehoerigen Tests auf jeden Mutanten rot werden.

Aufruf:  python3 werkzeuge/tests/test_nachbesserungen.py
Umgebung: NACHBESSERUNGEN_SKRIPT=<pfad> prueft eine andere Fassung des Skripts.
"""
import csv
import json
import os
import pathlib
import re
import resource
import subprocess
import sys
import tempfile
import unittest

HIER = pathlib.Path(__file__).resolve().parent
ORIGINAL = HIER.parent / "nachbesserungen.py"
SKRIPT = pathlib.Path(os.environ.get("NACHBESSERUNGEN_SKRIPT", ORIGINAL))
TAG = 86400
T0 = 1_780_000_000  # beliebiger fester Zeitpunkt
GITHUB = ("GitHub", "noreply@github.com")
ENTWICKLUNG = ("Entwicklung", "entwicklung@example.invalid")


def iso(t):
    import datetime as dt
    return dt.datetime.fromtimestamp(t, dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


class Repo:
    """Kleines Repo mit fest gesetzten Zeiten; prs sammelt die PR-Liste wie gh sie liefert."""

    def __init__(self, ordner):
        self.pfad = pathlib.Path(ordner) / "repo"
        self.pfad.mkdir()
        self.heim = pathlib.Path(ordner) / "heim"
        self.heim.mkdir()
        self.prs = []
        self.git("init", "-q", "-b", "main")
        self.commit({"basis.txt": "basis\n"}, T0 - 10 * TAG, ENTWICKLUNG)

    def env(self, t, wer):
        e = dict(os.environ, HOME=str(self.heim), GIT_CONFIG_NOSYSTEM="1",
                 GIT_CONFIG_GLOBAL=os.devnull,
                 GIT_AUTHOR_NAME="Autor", GIT_AUTHOR_EMAIL="autor@example.invalid",
                 GIT_AUTHOR_DATE=f"@{t} +0000", GIT_COMMITTER_DATE=f"@{t} +0000",
                 GIT_COMMITTER_NAME=wer[0], GIT_COMMITTER_EMAIL=wer[1])
        return e

    def git(self, *args, t=T0, wer=ENTWICKLUNG):
        return subprocess.run(["git", "-C", str(self.pfad), *args], check=True,
                              capture_output=True, text=True, env=self.env(t, wer)).stdout.strip()

    def commit(self, dateien, t, wer=GITHUB, nachricht="aenderung"):
        for name, inhalt in dateien.items():
            (self.pfad / name).write_text(inhalt, encoding="utf-8")
        self.git("add", "-A", t=t, wer=wer)
        self.git("commit", "-q", "-m", nachricht, t=t, wer=wer)
        return self.git("rev-parse", "HEAD")

    def squash_pr(self, nummer, titel, dateien, t, branch="feature/x"):
        sha = self.commit(dateien, t, GITHUB, f"{titel} (#{nummer})")
        self.prs.append({"number": nummer, "title": titel, "headRefName": branch,
                         "mergeCommit": {"oid": sha}, "mergedAt": iso(t)})
        return sha

    def merge_pr(self, nummer, titel, schritte, t, branch="feature/y"):
        """Echter Merge-Commit: schritte = [(dateien, zeit)] auf einem Branch, dann --no-ff."""
        self.git("checkout", "-q", "-b", branch)
        for dateien, ts in schritte:
            self.commit(dateien, ts, ENTWICKLUNG)
        self.git("checkout", "-q", "main")
        self.git("merge", "-q", "--no-ff", "-m", f"Merge #{nummer}", branch, t=t, wer=GITHUB)
        sha = self.git("rev-parse", "HEAD")
        self.prs.append({"number": nummer, "title": titel, "headRefName": branch,
                         "mergeCommit": {"oid": sha}, "mergedAt": iso(t)})
        return sha

    def gitlink_pr(self, nummer, titel, ziel, t, branch="feature/z"):
        """Squash-PR, der einen Gitlink (Submodul-Eintrag) setzt: git blame scheitert daran."""
        self.git("update-index", "--add", "--cacheinfo", f"160000,{ziel},sub", t=t, wer=GITHUB)
        self.git("commit", "-q", "-m", f"{titel} (#{nummer})", t=t, wer=GITHUB)
        sha = self.git("rev-parse", "HEAD")
        self.prs.append({"number": nummer, "title": titel, "headRefName": branch,
                         "mergeCommit": {"oid": sha}, "mergedAt": iso(t)})
        return sha

    def stand(self, t):
        """Leerer Commit als Stand, damit die Stand-Zeit fest ist."""
        self.git("commit", "-q", "--allow-empty", "-m", "stand", t=t, wer=ENTWICKLUNG)

    def lauf(self, *extra, prs=None, umgebung=None, **kw):
        datei = self.pfad.parent / "prs.json"
        datei.write_text(json.dumps(self.prs if prs is None else prs), encoding="utf-8")
        env = dict(self.env(T0, ENTWICKLUNG), **(umgebung or {}))
        return subprocess.run([sys.executable, str(SKRIPT), "--repo", str(self.pfad),
                               "--prs", str(datei), *extra],
                              capture_output=True, text=True, env=env, **kw)


def werte(out):
    titel = re.search(r"Korrektur nach Titel: (\d+) von (\d+)", out)
    branch = re.search(r"Korrektur nach Titel oder Branch \S+: (\d+) von (\d+)", out)
    if not titel or not branch:
        raise AssertionError("Ausgabe ohne Zaehlzeilen:\n" + out)
    return (int(titel.group(1)), int(titel.group(2))), (int(branch.group(1)), int(branch.group(2)))


ZEILEN = "".join(f"zeile {i}\n" for i in range(1, 6))
GEAENDERT = ZEILEN.replace("zeile 3\n", "zeile 3 korrigiert\n")


class Basis(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.r = Repo(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def ok(self, *extra):
        out = self.r.lauf(*extra)
        self.assertEqual(out.returncode, 0, out.stderr)
        return werte(out.stdout)

    def abbruch(self, muster, *extra, prs=None):
        out = self.r.lauf(*extra, prs=prs)
        self.assertEqual(out.returncode, 3, out.stdout + out.stderr)
        self.assertRegex(out.stderr, muster)


class Zaehlung(Basis):
    def test_squash(self):
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.squash_pr(2, "fix: Zeile 3", {"a.txt": GEAENDERT}, T0 + 5 * TAG)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok(), ((1, 2), (1, 2)))

    def test_merge_commit_ordnet_branch_commits_zu(self):
        self.r.merge_pr(1, "Neue Funktion", [({"a.txt": ZEILEN}, T0 - TAG),
                                             ({"b.txt": "b\n"}, T0 - TAG + 60)], T0)
        self.r.squash_pr(2, "fix: Zeile 3", {"a.txt": GEAENDERT}, T0 + 5 * TAG)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok(), ((1, 2), (1, 2)))

    def test_frist_genau_erreicht(self):
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.squash_pr(2, "fix: Zeile 3", {"a.txt": GEAENDERT}, T0 + 30 * TAG)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok()[0], (1, 2))

    def test_frist_ueberschritten(self):
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.squash_pr(2, "fix: Zeile 3", {"a.txt": GEAENDERT}, T0 + 30 * TAG + 1)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok()[0], (0, 2))

    def test_frist_als_option(self):
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.squash_pr(2, "fix: Zeile 3", {"a.txt": GEAENDERT}, T0 + 20 * TAG)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok("--frist", "10")[0], (0, 2))

    def test_unvollstaendiges_fenster_fehlt_im_nenner(self):
        self.r.squash_pr(1, "Alt", {"a.txt": ZEILEN}, T0)
        self.r.squash_pr(2, "Neu", {"b.txt": ZEILEN}, T0 + 80 * TAG)
        self.r.squash_pr(3, "fix: Zeile 3", {"b.txt": GEAENDERT}, T0 + 85 * TAG)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok()[0], (0, 1))

    def test_reine_ergaenzung_zaehlt_nicht(self):
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.squash_pr(2, "fix: ergaenzen", {"a.txt": ZEILEN + "zeile 6\n"}, T0 + 5 * TAG)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok()[0], (0, 2))

    def test_branch_nur_zweite_zeile(self):
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.squash_pr(2, "Zeile 3 anpassen", {"a.txt": GEAENDERT}, T0 + 5 * TAG,
                         branch="fix/zeile-3")
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok(), ((0, 2), (1, 2)))

    def test_titel_woerter_als_option(self):
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.squash_pr(2, "Hotfix Zeile 3", {"a.txt": GEAENDERT}, T0 + 5 * TAG)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok()[0], (0, 2))
        self.assertEqual(self.ok("--titel-woerter", "hotfix")[0], (1, 2))

    def test_direkter_commit_vor_squash_ist_kein_rebase(self):
        self.r.commit({"c.txt": "direkt\n"}, T0 - 1, ENTWICKLUNG)
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok()[0], (0, 1))

    def test_zwei_laeufe_gleich(self):
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.squash_pr(2, "fix: Zeile 3", {"a.txt": GEAENDERT}, T0 + 5 * TAG)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.r.lauf().stdout, self.r.lauf().stdout)


def lies_csv(pfad):
    with open(pfad, encoding="utf-8", newline="") as d:
        return list(csv.DictReader(d))


def summen(zeilen):
    """(titel, nenner), (branch, nenner) aus der CSV, wie die Textausgabe sie zaehlt."""
    voll = [z for z in zeilen if z["frist_abgelaufen"] == "ja"]
    return ((sum(z["treffer_titel"] == "ja" for z in voll), len(voll)),
            (sum(z["treffer_titel_oder_branch"] == "ja" for z in voll), len(voll)))


class Einzeln(Basis):
    def gemischt(self):
        self.r.squash_pr(1, "Neue Funktion Alpha", {"a.txt": ZEILEN}, T0, branch="feature/alpha")
        self.r.merge_pr(2, "Zweite Funktion Beta", [({"b.txt": ZEILEN}, T0 + TAG - 60)],
                        T0 + TAG, branch="feature/beta")
        self.r.squash_pr(3, "fix: Zeile 3 in Alpha", {"a.txt": GEAENDERT}, T0 + 5 * TAG,
                         branch="feature/gamma")
        self.r.squash_pr(4, "Zeile 3 in Beta", {"b.txt": GEAENDERT}, T0 + 6 * TAG,
                         branch="fix/delta")
        self.r.squash_pr(5, "Spaet", {"c.txt": ZEILEN}, T0 + 90 * TAG, branch="feature/epsilon")
        self.r.stand(T0 + 100 * TAG)

    def csv_lauf(self, *extra):
        datei = self.r.pfad.parent / "einzeln.csv"
        out = self.r.lauf("--einzeln", str(datei), *extra)
        self.assertEqual(out.returncode, 0, out.stderr)
        return out.stdout, lies_csv(datei), datei.read_text(encoding="utf-8")

    def test_summen_gleich_textausgabe(self):
        self.gemischt()
        text, zeilen, _ = self.csv_lauf()
        self.assertEqual(summen(zeilen), werte(text))
        self.assertEqual(werte(text), ((1, 4), (2, 4)))
        self.assertEqual([z["pr"] for z in zeilen], ["1", "2", "3", "4", "5"])
        eins = zeilen[0]
        self.assertEqual((eins["ausloesende_korrekturen"], eins["geaenderte_zeilen"],
                          eins["uebernahme_utc"]), ("3", "5", iso(T0)))
        self.assertEqual((zeilen[2]["korrektur_nach_titel"], zeilen[2]["geaenderte_zeilen"]),
                         ("ja", "2"))
        self.assertEqual((zeilen[3]["korrektur_nach_titel"], zeilen[3]["korrektur_nach_branch"]),
                         ("nein", "ja"))

    def test_summen_gleich_textausgabe_mit_fenster(self):
        self.gemischt()
        text, zeilen, _ = self.csv_lauf("--von", iso(T0 + TAG), "--bis", iso(T0 + 6 * TAG))
        self.assertEqual(summen(zeilen), werte(text))
        self.assertEqual(werte(text), ((0, 3), (1, 3)))
        self.assertEqual([z["pr"] for z in zeilen], ["2", "3", "4"])

    def test_textausgabe_mit_csv_unveraendert(self):
        self.gemischt()
        ohne = self.r.lauf()
        mit, _, _ = self.csv_lauf()
        self.assertEqual(ohne.stdout, mit)

    def test_keine_titel_branches_personen(self):
        self.gemischt()
        _, _, roh = self.csv_lauf()
        for p in self.r.prs:
            self.assertNotIn(p["title"], roh)
            self.assertNotIn(p["headRefName"], roh)
        for wort in ("Alpha", "Beta", "alpha", "beta", "gamma", "delta", "epsilon", "feature",
                     "fix/", "Autor", "autor@", GITHUB[0], GITHUB[1], ENTWICKLUNG[0],
                     ENTWICKLUNG[1], "@"):
            self.assertNotIn(wort, roh)

    def test_zwei_laeufe_gleiche_csv(self):
        self.gemischt()
        self.assertEqual(self.csv_lauf()[2], self.csv_lauf()[2])


class Fenster(Basis):
    def test_korrektur_nach_bis_zaehlt(self):
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.squash_pr(2, "fix: Zeile 3", {"a.txt": GEAENDERT}, T0 + TAG + 60)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok("--bis", iso(T0 + TAG)), ((1, 1), (1, 1)))

    def test_von_begrenzt_nenner(self):
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.squash_pr(2, "fix: Zeile 3", {"a.txt": GEAENDERT}, T0 + 5 * TAG)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok("--von", iso(T0 + TAG)), ((0, 1), (0, 1)))

    def test_datum_bei_bis_meint_tagesende(self):
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.stand(T0 + 100 * TAG)
        tag = iso(T0)[:10]
        self.assertEqual(self.ok("--bis", tag)[0], (0, 1))
        self.assertEqual(self.ok("--von", tag, "--bis", tag)[0], (0, 1))


class Streng(Basis):
    def gitlink(self):
        basis = self.r.git("rev-parse", "HEAD")
        ziel = self.r.gitlink_pr(1, "Neue Funktion", basis, T0)
        self.r.gitlink_pr(2, "fix: Submodul", ziel, T0 + 2 * TAG)
        self.r.stand(T0 + 100 * TAG)

    def test_ohne_streng_hinweis(self):
        self.gitlink()
        out = self.r.lauf()
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertIn("Hinweis: git blame lief fuer 1 Datei(en) nicht", out.stdout)

    def test_streng_auch_bei_ignore_submodules(self):
        self.r.git("config", "diff.ignoreSubmodules", "all")
        self.gitlink()
        out = self.r.lauf("--streng")
        self.assertEqual(out.returncode, 3, out.stdout + out.stderr)
        self.assertIn("git blame schlug fehl", out.stderr)

    def test_streng_bricht_ab_ohne_csv(self):
        self.gitlink()
        datei = self.r.pfad.parent / "einzeln.csv"
        out = self.r.lauf("--streng", "--einzeln", str(datei))
        self.assertEqual(out.returncode, 3, out.stdout + out.stderr)
        self.assertIn("git blame schlug fehl", out.stderr)
        self.assertFalse(datei.exists())


class Abbrueche(Basis):
    def test_rebase_merge(self):
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.commit({"b.txt": "teil 1\n"}, T0 + TAG, GITHUB)  # erster Commit des Rebase
        self.r.squash_pr(2, "Zweiter Teil", {"b.txt": "teil 1\nteil 2\n"}, T0 + TAG)
        self.r.stand(T0 + 100 * TAG)
        self.abbruch("Rebase-Merge")

    def test_flacher_klon(self):
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.stand(T0 + 100 * TAG)
        flach = self.r.pfad.parent / "flach"
        subprocess.run(["git", "clone", "-q", "--depth", "1", self.r.pfad.as_uri(), str(flach)],
                       check=True, capture_output=True, env=self.r.env(T0, ENTWICKLUNG))
        self.r.pfad = flach
        self.abbruch("Flacher Klon")

    def test_abgeschnittene_liste(self):
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.squash_pr(2, "Mehr", {"b.txt": ZEILEN}, T0 + TAG)
        self.r.stand(T0 + 100 * TAG)
        self.abbruch("abgeschnitten", "--limit", "2")


class Diffformat(Basis):
    """Einstellungen und Inhalte, die das Diff-Format aendern: der Treffer muss trotzdem zaehlen."""

    def korrektur(self, name="a.txt"):
        self.r.squash_pr(1, "Neue Funktion", {name: ZEILEN}, T0)
        self.r.squash_pr(2, "fix: Zeile 3", {name: GEAENDERT}, T0 + 5 * TAG)
        self.r.stand(T0 + 100 * TAG)

    def test_diff_noprefix(self):
        self.r.git("config", "diff.noprefix", "true")
        self.korrektur()
        self.assertEqual(self.ok(), ((1, 2), (1, 2)))

    def test_diff_mnemonic_prefix(self):
        self.r.git("config", "diff.mnemonicPrefix", "true")
        self.korrektur()
        self.assertEqual(self.ok(), ((1, 2), (1, 2)))

    def test_externes_diff_programm(self):
        self.r.git("config", "diff.external", "true")
        self.korrektur()
        self.assertEqual(self.ok(), ((1, 2), (1, 2)))

    def test_textkonvertierung(self):
        self.r.commit({".gitattributes": "*.txt diff=leer\n"}, T0 - 5 * TAG, ENTWICKLUNG)
        self.r.git("config", "diff.leer.textconv", "true")
        self.korrektur()
        self.assertEqual(self.ok(), ((1, 2), (1, 2)))

    def test_blame_ohne_uebergangene_commits(self):
        self.r.commit({"a.txt": ZEILEN}, T0 - 5 * TAG, ENTWICKLUNG)
        sha = self.r.squash_pr(1, "Neue Funktion", {"a.txt": GEAENDERT}, T0)
        liste = self.r.pfad.parent / "uebergehen.txt"
        liste.write_text(sha + "\n", encoding="utf-8")
        self.r.git("config", "blame.ignoreRevsFile", str(liste))
        fix = GEAENDERT.replace("zeile 3 korrigiert\n", "zeile 3 fix\n")
        self.r.squash_pr(2, "fix: Zeile 3", {"a.txt": fix}, T0 + 5 * TAG)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok(), ((1, 2), (1, 2)))

    def test_bloecke_nicht_zusammengelegt(self):
        # Zeile 3 gehoert PR 1, die Korrektur aendert nur 2 und 4. Mit diff.interHunkContext
        # stuende Zeile 3 als Kontext im Block und zaehlte falsch als geaendert.
        self.r.commit({"a.txt": ZEILEN}, T0 - 5 * TAG, ENTWICKLUNG)
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": GEAENDERT}, T0)
        self.r.git("config", "diff.interHunkContext", "3")
        fix = GEAENDERT.replace("zeile 2\n", "zeile 2 fix\n").replace("zeile 4\n", "zeile 4 fix\n")
        self.r.squash_pr(2, "fix: Zeilen 2 und 4", {"a.txt": fix}, T0 + 5 * TAG)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok(), ((0, 2), (0, 2)))

    def test_geloeschte_kommentarzeile_ist_kein_dateikopf(self):
        # Die geloeschte Zeile `-- alt` steht im Diff als `--- alt`, danach ein Block von PR 1.
        alt = "a\n-- alt\nb\nc\nd\n"
        self.r.commit({"s.sql": alt}, T0 - 5 * TAG, ENTWICKLUNG)
        self.r.squash_pr(1, "Neue Funktion", {"s.sql": alt.replace("d\n", "d neu\n")}, T0)
        self.r.squash_pr(2, "fix: Abfrage", {"s.sql": "a\nb\nc\nd fix\n"}, T0 + 5 * TAG)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok(), ((1, 2), (1, 2)))

    def test_pfad_in_anfuehrungszeichen(self):
        self.korrektur('mit "Zeichen"\tund ä.txt')
        self.assertEqual(self.ok(), ((1, 2), (1, 2)))

    def trennzeichen(self, zeichen):
        alt = f"kopf{zeichen}--- x\n" + ZEILEN
        self.r.commit({"a.txt": alt}, T0 - 5 * TAG, ENTWICKLUNG)
        neu = alt.replace("zeile 4\n", "zeile 4 neu\n")
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": neu}, T0)
        fix = neu.replace("kopf", "kopf fix").replace("zeile 4 neu\n", "zeile 4 fix\n")
        self.r.squash_pr(2, "fix: Kopf und Zeile 4", {"a.txt": fix}, T0 + 5 * TAG)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok(), ((1, 2), (1, 2)))

    def test_diff_algorithm(self):
        # PR 1 gehoert nur die vierte alte Zeile; Myers sieht sie als geloescht, histogram nicht.
        alt = list("aacxbbaadaaa")
        self.r.commit({"a.txt": "".join(z + "\n" for z in alt)}, T0 - 5 * TAG, ENTWICKLUNG)
        alt[3] = "b"
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": "".join(z + "\n" for z in alt)}, T0)
        neu = "".join(z + "\n" for z in "bbabdbdcabdc")
        self.r.git("config", "diff.algorithm", "histogram")
        self.r.squash_pr(2, "fix: Reihenfolge", {"a.txt": neu}, T0 + 5 * TAG)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok(), ((1, 2), (1, 2)))

    def test_diff_rename_limit(self):
        # Zwei Umbenennungen mit Aenderung in Zeile 31 (nicht von PR 1). Mit renameLimit=1 kaemen
        # sie als Loeschung und Neuanlage, und Zeile 4 von PR 1 zaehlte falsch als geaendert.
        def datei(k, z4="", z31=""):
            zeilen = [f"datei {k} zeile {i}\n" for i in range(1, 41)]
            zeilen[3] = zeilen[3].replace("\n", z4 + "\n")
            zeilen[30] = zeilen[30].replace("\n", z31 + "\n")
            return "".join(zeilen)
        self.r.commit({"f1.txt": datei(1), "f2.txt": datei(2)}, T0 - 5 * TAG, ENTWICKLUNG)
        self.r.squash_pr(1, "Neue Funktion", {"f1.txt": datei(1, " neu"),
                                              "f2.txt": datei(2, " neu")}, T0)
        self.r.git("mv", "f1.txt", "g1.txt")
        self.r.git("mv", "f2.txt", "g2.txt")
        self.r.git("config", "diff.renameLimit", "1")
        self.r.squash_pr(2, "fix: umbenennen", {"g1.txt": datei(1, " neu", " fix"),
                                                "g2.txt": datei(2, " neu", " fix")}, T0 + 5 * TAG)
        self.r.stand(T0 + 100 * TAG)
        datei_csv = self.r.pfad.parent / "einzeln.csv"
        out = self.r.lauf("--einzeln", str(datei_csv))
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertEqual(werte(out.stdout), ((0, 2), (0, 2)))
        self.assertEqual(lies_csv(datei_csv)[1]["geaenderte_zeilen"], "4")

    def test_big_file_threshold(self):
        self.r.git("config", "core.bigFileThreshold", "1")
        self.korrektur()
        self.assertEqual(self.ok(), ((1, 2), (1, 2)))

    def test_nutzerweite_attribute(self):
        attribute = self.r.pfad.parent / "attribute"
        attribute.write_text("*.txt -diff\n", encoding="utf-8")
        self.r.git("config", "core.attributesFile", str(attribute))
        self.korrektur()
        self.assertEqual(self.ok(), ((1, 2), (1, 2)))

    def test_lokale_attribute_brechen_ab(self):
        self.korrektur()
        (self.r.pfad / ".git" / "info").mkdir(exist_ok=True)
        (self.r.pfad / ".git" / "info" / "attributes").write_text("*.txt -diff\n",
                                                                  encoding="utf-8")
        out = self.r.lauf()
        self.assertEqual(out.returncode, 3, out.stdout + out.stderr)
        self.assertEqual(out.stderr.count("\n"), 1, out.stderr)
        self.assertIn(".git/info/attributes", out.stderr)

    def test_lokale_attribute_nur_kommentar(self):
        self.korrektur()
        (self.r.pfad / ".git" / "info").mkdir(exist_ok=True)
        (self.r.pfad / ".git" / "info" / "attributes").write_text("# nur Kommentar\n\n",
                                                                  encoding="utf-8")
        self.assertEqual(self.ok(), ((1, 2), (1, 2)))

    def test_git_diff_opts_mit_leeren_kontextzeilen(self):
        self.r.git("config", "diff.suppressBlankEmpty", "true")
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": "a\n\nb\n\nc\n"}, T0)
        self.r.squash_pr(2, "fix: a und c", {"a.txt": "A\n\nb\n\nC\n"}, T0 + 5 * TAG)
        self.r.stand(T0 + 100 * TAG)
        out = self.r.lauf(umgebung={"GIT_DIFF_OPTS": "--unified=3"})
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertEqual(werte(out.stdout), ((1, 2), (1, 2)))

    def test_fehlender_zeilenumbruch_im_block(self):
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": "eins\nzwei"}, T0)
        self.r.squash_pr(2, "fix: zwei", {"a.txt": "eins\ngeaendert"}, T0 + 5 * TAG)
        self.r.stand(T0 + 100 * TAG)
        self.assertEqual(self.ok(), ((1, 2), (1, 2)))

    def test_u2028_im_inhalt(self):
        self.trennzeichen("\u2028")

    def test_wagenruecklauf_im_inhalt(self):
        self.trennzeichen("\r")


class Ausloeser(Basis):
    def test_mehrere_ausloeser(self):
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.squash_pr(2, "fix: Zeile 3", {"a.txt": GEAENDERT}, T0 + 2 * TAG)
        self.r.squash_pr(3, "fix: Zeile 4",
                         {"a.txt": GEAENDERT.replace("zeile 4\n", "zeile 4 fix\n")}, T0 + 4 * TAG)
        self.r.stand(T0 + 100 * TAG)
        datei = self.r.pfad.parent / "einzeln.csv"
        out = self.r.lauf("--einzeln", str(datei))
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertEqual(lies_csv(datei)[0]["ausloesende_korrekturen"], "2 3")


def begrenze_dateigroesse():
    resource.setrlimit(resource.RLIMIT_FSIZE, (16, 16))


class Schreiben(Basis):
    ALT = "vorher,unveraendert\n1,2\n"

    def setUp(self):
        super().setUp()
        self.r.squash_pr(1, "Neue Funktion", {"a.txt": ZEILEN}, T0)
        self.r.squash_pr(2, "fix: Zeile 3", {"a.txt": GEAENDERT}, T0 + 5 * TAG)
        self.r.stand(T0 + 100 * TAG)
        self.ordner = self.r.pfad.parent / "ausgabe"
        self.ordner.mkdir()
        self.datei = self.ordner / "einzeln.csv"

    def abbruch_ohne_traceback(self, out):
        self.assertEqual(out.returncode, 3, out.stdout + out.stderr)
        self.assertEqual(out.stdout, "")
        self.assertNotIn("Traceback", out.stderr)
        self.assertEqual(out.stderr.count("\n"), 1, out.stderr)
        self.assertRegex(out.stderr, r"^Abbruch: CSV nicht geschrieben")
        self.assertEqual([p.name for p in self.ordner.iterdir() if p.name != "einzeln.csv"], [])

    def test_fehlender_zielordner(self):
        out = self.r.lauf("--einzeln", str(self.ordner / "fehlt" / "einzeln.csv"))
        self.abbruch_ohne_traceback(out)
        self.assertFalse((self.ordner / "fehlt").exists())

    def test_ziel_ist_ordner(self):
        self.datei.mkdir()
        self.abbruch_ohne_traceback(self.r.lauf("--einzeln", str(self.datei)))
        self.assertTrue(self.datei.is_dir())

    def test_abbruch_beim_schreiben_laesst_alte_csv(self):
        self.datei.write_text(self.ALT, encoding="utf-8")
        out = self.r.lauf("--einzeln", str(self.datei), preexec_fn=begrenze_dateigroesse)
        self.abbruch_ohne_traceback(out)
        self.assertEqual(self.datei.read_bytes(), self.ALT.encode("utf-8"))

    def test_enge_rechte_bleiben(self):
        self.datei.write_text(self.ALT, encoding="utf-8")
        os.chmod(self.datei, 0o600)
        out = self.r.lauf("--einzeln", str(self.datei))
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertEqual(self.datei.stat().st_mode & 0o777, 0o600)
        self.assertEqual([z["pr"] for z in lies_csv(self.datei)], ["1", "2"])

    def test_symbolischer_link_bleibt(self):
        echt = self.ordner / "echt.csv"
        echt.write_text(self.ALT, encoding="utf-8")
        self.datei.symlink_to("echt.csv")
        out = self.r.lauf("--einzeln", str(self.datei))
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertTrue(self.datei.is_symlink())
        self.assertEqual([z["pr"] for z in lies_csv(echt)], ["1", "2"])

    def test_vorhandene_csv_wird_ersetzt(self):
        self.datei.write_text(self.ALT, encoding="utf-8")
        out = self.r.lauf("--einzeln", str(self.datei))
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertEqual([z["pr"] for z in lies_csv(self.datei)], ["1", "2"])
        maske = os.umask(0)
        os.umask(maske)
        self.assertEqual(self.datei.stat().st_mode & 0o777, 0o666 & ~maske)


MUTANTEN = {
    # Merge-Commit: nur der Merge-Commit selbst gehoert dem PR, die Branch-Commits nicht.
    "zuordnung": ("von.setdefault(c, p[\"number\"])", "pass",
                  "Zaehlung.test_merge_commit_ordnet_branch_commits_zu"),
    # Frist: genau erreichte Frist zaehlt nicht mehr.
    "frist_grenze": ("<= frist:", "< frist:", "Zaehlung.test_frist_genau_erreicht"),
    # Frist: Treffer nach der Frist zaehlen mit.
    "frist_offen": ("if 0 < t[b[\"number\"]] - t[n] <= frist:", "if 0 < t[b[\"number\"]] - t[n]:",
                    "Zaehlung.test_frist_ueberschritten"),
    # Nenner: unvollstaendige Fenster zaehlen mit.
    "nenner": ("if t[p[\"number\"]] + frist <= stand_zeit]", "]",
               "Zaehlung.test_unvollstaendiges_fenster_fehlt_im_nenner"),
    # Rebase-Merge wird nicht mehr erkannt.
    "rebase": ("if vor not in pr_von and", "if False and vor not in pr_von and",
               "Abbrueche.test_rebase_merge"),
    # Fenster: die PR-Liste wird vorher gekuerzt, eine Korrektur nach --bis fehlt dann.
    "fenster_vorher": ("    prs.sort(key=lambda p: (zeit(p[\"mergedAt\"]), p[\"number\"]))\n",
                       "    prs = [p for p in prs if im_fenster(zeit(p[\"mergedAt\"]))]\n"
                       "    prs.sort(key=lambda p: (zeit(p[\"mergedAt\"]), p[\"number\"]))\n",
                       "Fenster.test_korrektur_nach_bis_zaehlt"),
    # --streng ohne Wirkung.
    "streng": ("if gefunden is None and a.streng:", "if gefunden is None and False:",
               "Streng.test_streng_bricht_ab_ohne_csv"),
    # CSV: Treffer nach Titel aus der falschen Menge.
    "csv_titel": ("ja[n in treffer[\"titel\"]]", "ja[n in treffer[\"branch\"]]",
                  "Einzeln.test_summen_gleich_textausgabe"),
    # Dateikopf wieder am Praefix erkannt, auch mitten im Block.
    "kopf_alt": ("        if rest_alt or rest_neu:\n            if z.startswith",
                 "        if (rest_alt or rest_neu) and not z.startswith(\"--- \"):\n"
                 "            if z.startswith",
                 "Diffformat.test_geloeschte_kommentarzeile_ist_kein_dateikopf"),
    # Zeilen wieder mit splitlines() getrennt.
    "splitlines": ("teile = text.split(\"\\n\")", "teile = text.splitlines()",
                   "Diffformat.test_u2028_im_inhalt"),
    # Praefixe wieder aus der Einstellung.
    "praefix": ("\"--src-prefix=a/\", \"--dst-prefix=b/\",", "",
                "Diffformat.test_diff_noprefix"),
    # Nur der letzte Ausloeser bleibt.
    "ausloeser_letzter": ("ausloeser[n].add(b[\"number\"])", "ausloeser[n] = {b[\"number\"]}",
                          "Ausloeser.test_mehrere_ausloeser"),
    # CSV direkt ins Ziel geschrieben statt ueber eine temporaere Datei.
    "csv_direkt": ("        fd, tmp = tempfile.mkstemp(prefix=\".einzeln-\", suffix=\".tmp\", "
                   "dir=ziel.parent)\n",
                   "        fd = os.open(ziel, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o644)\n"
                   "        tmp = os.fspath(ziel) + \".kopie\"\n",
                   "Schreiben.test_abbruch_beim_schreiben_laesst_alte_csv"),
    # Schreibfehler nicht abgefangen: Traceback statt Exit 3.
    "csv_traceback": ("    except OSError as e:\n        raise Abbruch(f\"CSV",
                      "    except ValueError as e:\n        raise Abbruch(f\"CSV",
                      "Schreiben.test_fehlender_zielordner"),
    # Hinweis auf fehlenden Zeilenumbruch im Block nicht mehr angenommen.
    "umbruch_hinweis": ("            elif not z.startswith(\"\\\\\"):\n"
                        "                raise Abbruch(\"Diff nicht lesbar: Block",
                        "            else:\n"
                        "                raise Abbruch(\"Diff nicht lesbar: Block",
                        "Diffformat.test_fehlender_zeilenumbruch_im_block"),
}


class RotBeweis(unittest.TestCase):
    @unittest.skipIf(SKRIPT != ORIGINAL, "laeuft nur gegen das Original")
    def test_jeder_mutant_wird_rot(self):
        quelle = ORIGINAL.read_text(encoding="utf-8")
        with tempfile.TemporaryDirectory() as tmp:
            for name, (alt, neu, test) in MUTANTEN.items():
                with self.subTest(mutant=name):
                    self.assertEqual(quelle.count(alt), 1, f"{name}: Stelle nicht eindeutig")
                    mutant = pathlib.Path(tmp) / f"{name}.py"
                    mutant.write_text(quelle.replace(alt, neu), encoding="utf-8")
                    env = dict(os.environ, NACHBESSERUNGEN_SKRIPT=str(mutant))
                    gruen_orig = subprocess.run([sys.executable, __file__, test],
                                                capture_output=True, text=True)
                    rot = subprocess.run([sys.executable, __file__, test],
                                         capture_output=True, text=True, env=env)
                    self.assertEqual(gruen_orig.returncode, 0, gruen_orig.stderr)
                    self.assertNotEqual(rot.returncode, 0, f"{name}: Mutant blieb gruen")


if __name__ == "__main__":
    unittest.main(verbosity=1)
