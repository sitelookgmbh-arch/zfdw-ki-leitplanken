#!/usr/bin/env python3
"""Tests und Rot-Beweis fuer zaehlen.py, nur gegen den erfundenen Testbestand.

Jede Falle aus dem Plan hat einen Eintrag in testbestand/gedaechtnis/ und einen Test.
Ausnahme: Ein Eintrag mit kaputtem UTF-8 wird im Test erzeugt, weil das Repo nur
UTF-8-Dateien fuehrt (.editorconfig). Der Git-Verlauf fuer Frage 4 entsteht ebenfalls
im Test.

Umgebung: ZAEHLEN_SKRIPT=<pfad> prueft eine andere Fassung des Skripts (Rot-Beweis).
"""

import os
import pathlib
import py_compile
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
import unicodedata
import unittest

HIER = pathlib.Path(__file__).resolve().parent
ORIGINAL = HIER / "zaehlen.py"
SKRIPT = pathlib.Path(os.environ.get("ZAEHLEN_SKRIPT", ORIGINAL))
BESTAND = HIER / "testbestand"
G = BESTAND / "gedaechtnis"

# Falle aus dem Plan -> Eintrag im Testbestand
FALLEN = {
    "Hub-Namensvariante": "github-hub-notizen.md",
    "Index ausgeschlossen": "MEMORY.md",
    "Hub ausgeschlossen": "hub-werkzeuge.md",
    "kein Frontmatter": "e16-ohne-frontmatter.md",
    "Frontmatter nicht geschlossen": "e19-frontmatter-offen.md",
    "Datum nur als Ereignis": "e09-datum-nur-ereignis.md",
    "Verweis nur intern": "e04-nur-interner-verweis.md",
    "toter Pfad": "e10-toter-pfad.md",
    "Server-Pfad": "e12-server-pfad.md",
    "Platzhalter-Pfad": "e13-platzhalter.md",
    "Sitzungskennung ohne Transkript": "e02-sitzung-ohne-transkript.md",
    "PR ohne Repo": "e06-pr-ohne-repo.md",
    "Hexwort ohne Ziffer": "e08-hexwort.md",
    "erfundene Kunden fuer Frage 5": "e17-kunde-nordlicht.md",
    "Slash-Befehl statt Pfad": "e23-slash-befehl.md",
    "PR mit Leerzeichen": "e24-pr-mit-leerzeichen.md",
    "Wort vor # ohne Repo": "e25-pr-wort.md",
    "API-Pfad (Grenze)": "e26-api-pfad.md",
}

ERWARTET = {
    "eintraege": "22", "unlesbar": "2", "stichtag": "2026-12-21",
    "h1.begruendung": "2", "h2.datum": "11", "h2.herkunft_belegt": "5",
    "h2.anker.sitzung": "1", "h2.anker.vault": "1", "h2.anker.pr_commit": "3",
    "h2.verweise_nur_intern": "1", "h2.repoliste": "ja",
    "g1.geltung_festgelegt": "2", "g1.abgelaufen": "1",
    "g2.mit_lokaler_fundstelle": "3", "g2.veraltete_fundstelle": "2",
    "g2.fundstelle_nicht_pruefbar": "0",
}


def lauf(*args, env=None):
    return subprocess.run([sys.executable, str(SKRIPT), *map(str, args)],
                          capture_output=True, text=True, env=env)


def voll(ordner=G, *extra):
    return lauf("--dir", ordner, "--praefix-ausschliessen", "hub-", "--tolerant",
                "--vault", BESTAND / "vault", "--transkripte", BESTAND / "transkripte",
                "--wurzel", BESTAND / "wurzel", "--home", BESTAND / "heim",
                "--repos", BESTAND / "repos.txt",
                "--stichtag", "2026-12-21", *extra)


def werte(ergebnis):
    return dict(z.split("=", 1) for z in ergebnis.stdout.splitlines())


def nur(tmp, *namen):
    """Ordner mit genau diesen Eintraegen aus dem Testbestand."""
    ziel = pathlib.Path(tmp) / "g"
    ziel.mkdir()
    for n in namen:
        shutil.copy(G / n, ziel / n)
    return ziel


class Bestand(unittest.TestCase):
    def test_jede_falle_steht_im_testbestand(self):
        for falle, datei in FALLEN.items():
            with self.subTest(falle=falle):
                self.assertTrue((G / datei).is_file(), datei)

    def test_summen_am_testbestand(self):
        r = voll()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(werte(r), ERWARTET)

    def test_ausgabe_ist_sortiert_und_nur_summen(self):
        zeilen = voll().stdout.splitlines()
        self.assertEqual(zeilen, sorted(zeilen))
        for z in zeilen:
            wert = z.split("=", 1)[1]
            self.assertRegex(wert, r"^(\d+|nicht_geprueft|ja|nein|\d{4}-\d\d-\d\d)$", z)

    def test_zwei_laeufe_byte_gleich(self):
        self.assertEqual(voll().stdout, voll().stdout)

    def test_ohne_vault_und_transkripte_nicht_geprueft(self):
        r = lauf("--dir", G, "--praefix-ausschliessen", "hub-", "--tolerant")
        w = werte(r)
        self.assertEqual(w["h2.anker.sitzung"], "nicht_geprueft")
        self.assertEqual(w["h2.anker.vault"], "nicht_geprueft")
        self.assertEqual(w["g1.abgelaufen"], "nicht_geprueft")


class Ausschluss(unittest.TestCase):
    def test_praefix_exakt(self):
        with tempfile.TemporaryDirectory() as tmp:
            d = nur(tmp, "MEMORY.md", "hub-werkzeuge.md", "github-hub-notizen.md")
            r = lauf("--dir", d, "--praefix-ausschliessen", "hub-")
            self.assertEqual(werte(r)["eintraege"], "1", r.stderr)

    def test_ohne_praefix_zaehlt_der_hub_mit(self):
        with tempfile.TemporaryDirectory() as tmp:
            d = nur(tmp, "MEMORY.md", "hub-werkzeuge.md", "github-hub-notizen.md")
            self.assertEqual(werte(lauf("--dir", d))["eintraege"], "2")


class Herkunft(unittest.TestCase):
    def einzeln(self, *namen):
        with tempfile.TemporaryDirectory() as tmp:
            r = voll(nur(tmp, *namen))
            self.assertEqual(r.returncode, 0, r.stderr)
            return werte(r)

    def test_sitzung_mit_transkript(self):
        w = self.einzeln("e01-begruendet-mit-sitzung.md")
        self.assertEqual((w["h2.anker.sitzung"], w["h2.herkunft_belegt"], w["h1.begruendung"]),
                         ("1", "1", "1"))

    def test_sitzung_ohne_transkript(self):
        w = self.einzeln("e02-sitzung-ohne-transkript.md")
        self.assertEqual((w["h2.anker.sitzung"], w["h2.herkunft_belegt"]), ("0", "0"))

    def test_vault_verweis(self):
        w = self.einzeln("e03-vault-verweis.md")
        self.assertEqual((w["h2.anker.vault"], w["h2.herkunft_belegt"]), ("1", "1"))

    def test_interner_verweis(self):
        w = self.einzeln("e01-begruendet-mit-sitzung.md", "e04-nur-interner-verweis.md")
        self.assertEqual(w["h2.verweise_nur_intern"], "1")
        self.assertEqual(w["h2.anker.vault"], "0")
        self.assertEqual(w["h2.herkunft_belegt"], "1")  # nur e01

    def test_pr_mit_repo(self):
        w = self.einzeln("e05-pr-mit-repo.md")
        self.assertEqual((w["h2.anker.pr_commit"], w["h2.herkunft_belegt"]), ("1", "1"))

    def test_pr_ohne_repo(self):
        w = self.einzeln("e06-pr-ohne-repo.md")
        self.assertEqual((w["h2.anker.pr_commit"], w["h2.herkunft_belegt"]), ("0", "0"))

    def test_pr_mit_leerzeichen(self):
        w = self.einzeln("e24-pr-mit-leerzeichen.md")
        self.assertEqual((w["h2.anker.pr_commit"], w["h2.herkunft_belegt"]), ("1", "1"))

    def test_pr_wort_ohne_repo(self):
        w = self.einzeln("e25-pr-wort.md")
        self.assertEqual((w["h2.anker.pr_commit"], w["h2.herkunft_belegt"]), ("0", "0"))

    def test_ohne_repoliste_zaehlt_kein_pr_name(self):
        with tempfile.TemporaryDirectory() as tmp:
            w = werte(lauf("--dir", nur(tmp, "e05-pr-mit-repo.md")))
            self.assertEqual((w["h2.anker.pr_commit"], w["h2.repoliste"]), ("0", "nein"))

    def test_commit(self):
        self.assertEqual(self.einzeln("e07-commit.md")["h2.anker.pr_commit"], "1")

    def test_hexwort_ist_kein_commit(self):
        self.assertEqual(self.einzeln("e08-hexwort.md")["h2.anker.pr_commit"], "0")

    def test_datum_nur_als_ereignis_zaehlt_als_datum(self):
        # Bekannte Fehlzaehlung, im README benannt: das Skript kann Ereignis- und
        # Schreibdatum nicht trennen.
        w = self.einzeln("e09-datum-nur-ereignis.md")
        self.assertEqual((w["h2.datum"], w["h2.herkunft_belegt"]), ("1", "0"))

    def test_geltungsdatum_ist_kein_herkunftsdatum(self):
        w = self.einzeln("e14-geltung-abgelaufen.md")
        self.assertEqual(w["h2.datum"], "0")


class Geltung(unittest.TestCase):
    def test_abgelaufen_und_offen(self):
        with tempfile.TemporaryDirectory() as tmp:
            w = werte(voll(nur(tmp, "e14-geltung-abgelaufen.md", "e15-geltung-offen.md")))
            self.assertEqual((w["g1.geltung_festgelegt"], w["g1.abgelaufen"]), ("2", "1"))

    def test_slash_befehl_ist_keine_fundstelle(self):
        with tempfile.TemporaryDirectory() as tmp:
            w = werte(voll(nur(tmp, "e23-slash-befehl.md")))
            self.assertEqual((w["g2.mit_lokaler_fundstelle"], w["g2.veraltete_fundstelle"]), ("0", "0"))

    @unittest.skipIf(hasattr(os, "geteuid") and os.geteuid() == 0, "als root greift chmod 000 nicht")
    def test_gesperrter_ordner_wird_gezaehlt_ohne_pfad(self):
        with tempfile.TemporaryDirectory() as tmp:
            d = nur(tmp, "e01-begruendet-mit-sitzung.md")
            (d / "e27.md").write_text("---\nname: e27\ndescription: x\n---\n\nsiehe `/gesperrt/innen/datei.txt`\n",
                                      encoding="utf-8")
            wurzel = pathlib.Path(tmp) / "wurzel"
            (wurzel / "gesperrt" / "innen").mkdir(parents=True)
            (wurzel / "gesperrt").chmod(0)
            try:
                r = lauf("--dir", d, "--wurzel", wurzel)
            finally:
                (wurzel / "gesperrt").chmod(0o700)
            self.assertEqual(r.returncode, 0, r.stderr)
            w = werte(r)
            self.assertEqual((w["g2.fundstelle_nicht_pruefbar"], w["g2.veraltete_fundstelle"]), ("1", "0"))
            self.assertNotIn("gesperrt", r.stderr)

    def test_fundstellen(self):
        faelle = {"e10-toter-pfad.md": ("1", "1"), "e11-lebender-pfad.md": ("1", "0"),
                  "e12-server-pfad.md": ("0", "0"), "e13-platzhalter.md": ("0", "0"),
                  "e26-api-pfad.md": ("1", "1")}
        for datei, erwartet in faelle.items():
            with self.subTest(datei=datei), tempfile.TemporaryDirectory() as tmp:
                w = werte(voll(nur(tmp, datei)))
                self.assertEqual((w["g2.mit_lokaler_fundstelle"], w["g2.veraltete_fundstelle"]), erwartet)


class UnerwarteterFehler(unittest.TestCase):
    """Ein unerwarteter Fehler meldet nur seine Art, nie Pfad, Name oder Traceback."""

    @unittest.skipIf(hasattr(os, "geteuid") and os.geteuid() == 0, "als root greift chmod 000 nicht")
    def test_gesperrter_eintrag(self):
        for frage5 in (False, True):
            with self.subTest(frage5=frage5), tempfile.TemporaryDirectory() as tmp:
                d = nur(tmp, "e01-begruendet-mit-sitzung.md")
                gesperrt = d / "vertraulicher-eintrag.md"
                gesperrt.write_text("---\nname: vertraulicher-eintrag\n---\n", encoding="utf-8")
                gesperrt.chmod(0)
                extra = (["--frage5", "--kennungen", BESTAND / "kennungen.tsv",
                          "--intern-aus", pathlib.Path(tmp) / "i.txt"] if frage5 else [])
                try:
                    r = lauf("--dir", d, *extra)
                finally:
                    gesperrt.chmod(0o600)
                self.assertEqual(r.returncode, 7)
                self.assertEqual(r.stdout, "")
                self.assertNotIn("vertraulich", r.stderr)
                self.assertNotIn("Traceback", r.stderr)


class Unlesbar(unittest.TestCase):
    def test_ohne_tolerant_exit_2_und_nichts_auf_stdout(self):
        r = lauf("--dir", G, "--praefix-ausschliessen", "hub-")
        self.assertEqual(r.returncode, 2)
        self.assertEqual(r.stdout, "")
        self.assertIn("unlesbare Eintraege: 2", r.stderr)
        self.assertNotIn("e16", r.stderr)

    def test_zeige_fehler_nennt_die_dateien(self):
        r = lauf("--dir", G, "--praefix-ausschliessen", "hub-", "--zeige-fehler")
        self.assertIn("e16-ohne-frontmatter.md", r.stderr)
        self.assertIn("e19-frontmatter-offen.md", r.stderr)

    def test_kaputtes_utf8(self):
        with tempfile.TemporaryDirectory() as tmp:
            d = nur(tmp, "e01-begruendet-mit-sitzung.md")
            (d / "e20-kaputtes-utf8.md").write_bytes(b"---\nname: x\n---\n\nGr\xfc\xdfe\n")
            self.assertEqual(lauf("--dir", d).returncode, 2)
            self.assertEqual(werte(voll(d))["unlesbar"], "1")


def git(repo, *args):
    env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@example.invalid",
               GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@example.invalid",
               GIT_AUTHOR_DATE="2026-11-01T10:00:00+00:00", GIT_COMMITTER_DATE="2026-11-01T10:00:00+00:00")
    r = subprocess.run(["git", "-C", str(repo), *args], capture_output=True, text=True, env=env)
    if r.returncode != 0:
        raise RuntimeError(r.stderr)
    return r.stdout.strip()


def eintrag(name, text):
    # Eigener Text je Eintrag: Bei viel gemeinsamem Fuelltext paart Git eine Loeschung mit
    # einer Neuanlage im selben Commit als Umbenennung (Grenze, im README benannt).
    return (f"---\nname: {name}\ndescription: erfundener Verlaufseintrag {name}\n---\n\n{text}\n"
            + "".join(f"Zeile {i} gehoert nur zu {name}.\n" for i in range(8)))


def verlauf(tmp):
    """Anlage, Umbenennung, Loeschung, Restverweis; Ergebnis am Stand HEAD."""
    repo = pathlib.Path(tmp) / "repo"
    m = repo / "mem"
    m.mkdir(parents=True)
    git(repo, "init", "-q")
    for n, t in {"a.md": "Eintrag a", "b.md": "Eintrag b", "c.md": "Eintrag c",
                 "MEMORY.md": "- [[a]]", "hub-x.md": "Sammelseite"}.items():
        (m / n).write_text(eintrag(n[:-3], t), encoding="utf-8")
    git(repo, "add", ".")
    git(repo, "commit", "-q", "-m", "anlegen")
    git(repo, "mv", "mem/b.md", "mem/b2.md")
    git(repo, "commit", "-q", "-m", "umbenennen")
    git(repo, "rm", "-q", "mem/c.md", "mem/hub-x.md")
    (m / "d.md").write_text(eintrag("d", "ersetzt [[c]]"), encoding="utf-8")
    git(repo, "add", ".")
    git(repo, "commit", "-q", "-m", "c loeschen, d anlegen")
    git(repo, "rm", "-q", "mem/a.md")
    git(repo, "commit", "-q", "-m", "a loeschen")
    return repo


def verlauf_lauf(repo, *extra, stand="HEAD"):
    return lauf("--git", repo, "--pfad", "mem", "--stand", stand, "--praefix-ausschliessen", "hub-", *extra)


class Verlauf(unittest.TestCase):
    def test_umbenennung_ist_keine_loeschung(self):
        with tempfile.TemporaryDirectory() as tmp:
            r = verlauf_lauf(verlauf(tmp))
            self.assertEqual(r.returncode, 0, r.stderr)
            w = werte(r)
            self.assertEqual((w["w1.angelegt"], w["w1.umbenannt"], w["w1.geloescht"], w["w1.geloescht_commits"]),
                             ("4", "1", "2", "2"))

    def test_restverweise(self):
        with tempfile.TemporaryDirectory() as tmp:
            w = werte(verlauf_lauf(verlauf(tmp)))
            self.assertEqual((w["w2.restverweise"], w["w2.restverweis_ziele"], w["w2.restverweis_dateien"]),
                             ("2", "2", "2"))

    def test_liest_den_stand_nicht_den_arbeitsbaum(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = verlauf(tmp)
            vorher = verlauf_lauf(repo).stdout
            (repo / "mem" / "neu.md").write_text(eintrag("neu", "ungesichert"), encoding="utf-8")
            self.assertEqual(verlauf_lauf(repo).stdout, vorher)

    def test_frueherer_stand(self):
        with tempfile.TemporaryDirectory() as tmp:
            w = werte(verlauf_lauf(verlauf(tmp), stand="HEAD~1"))
            self.assertEqual((w["eintraege"], w["w1.geloescht"]), ("3", "1"))

    def test_zwei_laeufe_byte_gleich(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = verlauf(tmp)
            self.assertEqual(verlauf_lauf(repo).stdout, verlauf_lauf(repo).stdout)

    def test_unbekannter_stand_exit_3(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.assertEqual(verlauf_lauf(verlauf(tmp), stand="0000000").returncode, 3)

    def test_flacher_klon_exit_3(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = verlauf(tmp)
            flach = pathlib.Path(tmp) / "flach"
            subprocess.run(["git", "clone", "-q", "--depth", "1", f"file://{repo}", str(flach)], check=True)
            self.assertEqual(verlauf_lauf(flach).returncode, 3)


class Zuordnung(unittest.TestCase):
    def mit(self, tmp, inhalt):
        repo = verlauf(tmp)
        datei = pathlib.Path(tmp) / "zuordnung.tsv"
        datei.write_text(inhalt, encoding="utf-8")
        return verlauf_lauf(repo, "--widerruf-zuordnung", datei)

    def test_summen_je_klasse(self):
        with tempfile.TemporaryDirectory() as tmp:
            r = self.mit(tmp, "# kommentar\na.md\twiderrufen\nc.md\tzusammengelegt\n")
            self.assertEqual(r.returncode, 0, r.stderr)
            w = werte(r)
            self.assertEqual([w[f"w1.klasse.{k}"] for k in
                              ("widerrufen", "zusammengelegt", "ausgelagert", "nicht_zuordenbar")],
                             ["1", "1", "0", "0"])

    def test_fehlende_zuordnung(self):
        with tempfile.TemporaryDirectory() as tmp:
            r = self.mit(tmp, "a.md\twiderrufen\n")
            self.assertEqual(r.returncode, 5)
            self.assertEqual(r.stdout, "")
            self.assertIn("1 fehlen", r.stderr)

    def test_doppelte_zuordnung(self):
        with tempfile.TemporaryDirectory() as tmp:
            r = self.mit(tmp, "a.md\twiderrufen\nc.md\tausgelagert\na.md\tausgelagert\n")
            self.assertEqual(r.returncode, 5)
            self.assertIn("1 doppelt", r.stderr)

    def test_unbekannte_klasse_und_ueberzaehlig(self):
        with tempfile.TemporaryDirectory() as tmp:
            r = self.mit(tmp, "a.md\tgeloescht\nc.md\twiderrufen\nb2.md\twiderrufen\n")
            self.assertEqual(r.returncode, 5)
            self.assertIn("1 unbekannt, 1 ueberzaehlig", r.stderr)


class Leckschutz(unittest.TestCase):
    def test_dateiname(self):
        with tempfile.TemporaryDirectory() as tmp:
            d = nur(tmp, "e01-begruendet-mit-sitzung.md")
            shutil.copy(G / "e07-commit.md", d / "eintraege.md")
            r = lauf("--dir", d)
            self.assertEqual(r.returncode, 4)
            self.assertEqual(r.stdout, "")
            self.assertNotIn("eintraege", r.stderr.lower())

    def test_titel(self):
        with tempfile.TemporaryDirectory() as tmp:
            d = nur(tmp, "e01-begruendet-mit-sitzung.md")
            (d / "e21.md").write_text("---\nname: e21\ndescription: x\n---\n\n# Begruendung\n", encoding="utf-8")
            r = lauf("--dir", d)
            self.assertEqual(r.returncode, 4)
            self.assertEqual(r.stdout, "")
            self.assertNotIn("begruendung", r.stderr.lower())

    def test_datumsverweis_loest_keinen_alarm_aus(self):
        with tempfile.TemporaryDirectory() as tmp:
            d = nur(tmp, "e01-begruendet-mit-sitzung.md")
            (d / "e22.md").write_text("---\nname: e22\ndescription: x\n---\n\nsiehe [[2026-12-21]]\n",
                                      encoding="utf-8")
            self.assertEqual(lauf("--dir", d, "--stichtag", "2026-12-21").returncode, 0)


class Frage5(unittest.TestCase):
    def lauf5(self, ziel):
        return lauf("--dir", G, "--praefix-ausschliessen", "hub-", "--frage5",
                    "--kennungen", BESTAND / "kennungen.tsv", "--intern-aus", ziel)

    def test_nur_datei_nichts_auf_stdout_oder_stderr(self):
        with tempfile.TemporaryDirectory() as tmp:
            ziel = pathlib.Path(tmp) / "intern.txt"
            r = self.lauf5(ziel)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(r.stdout, "frage5=geschrieben\n")
            self.assertEqual(r.stderr, "")
            self.assertEqual(stat.S_IMODE(ziel.stat().st_mode), 0o600)
            w = dict(z.split("=", 1) for z in ziel.read_text(encoding="utf-8").splitlines())
            self.assertEqual(w, {"f5.eintraege": "22", "f5.fremde_kennung_im_kundenbereich": "1",
                                 "f5.mehrere_kunden": "1", "f5.kennung_im_neutralen_bereich": "1",
                                 "f5.unlesbar": "2"})

    def test_zwei_kunden_in_einem_bereich(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = pathlib.Path(tmp)
            (tmp / "k.tsv").write_text("sued\tgemeinsam\tSuedhafen\nwest\tgemeinsam\tWestmole\n", encoding="utf-8")
            d = tmp / "g"
            d.mkdir()
            for n, kennung in (("e28", "Suedhafen"), ("e29", "Westmole")):
                (d / f"{n}.md").write_text(f"---\nname: {n}\nbereich: gemeinsam\n---\n\nGilt fuer {kennung}.\n",
                                           encoding="utf-8")
            r = lauf("--dir", d, "--frage5", "--kennungen", tmp / "k.tsv", "--intern-aus", tmp / "i.txt")
            self.assertEqual(r.returncode, 0, r.stderr)
            w = dict(z.split("=", 1) for z in (tmp / "i.txt").read_text(encoding="utf-8").splitlines())
            self.assertEqual((w["f5.fremde_kennung_im_kundenbereich"], w["f5.mehrere_kunden"],
                              w["f5.kennung_im_neutralen_bereich"]), ("0", "0", "0"))

    def test_ziel_im_git_arbeitsbaum_wird_abgelehnt(self):
        with tempfile.TemporaryDirectory() as tmp:
            git(tmp, "init", "-q")
            ziel = pathlib.Path(tmp) / "intern.txt"
            r = self.lauf5(ziel)
            self.assertEqual(r.returncode, 6)
            self.assertFalse(ziel.exists())
            self.assertEqual(r.stdout, "")
            for wort in ("nordlicht", "ostwind"):
                self.assertNotIn(wort, (r.stdout + r.stderr).lower())

# ---------- Fixrunde 1 (Pruefbericht zu PR #44, B1 bis B10) ----------

def schreibe(ordner, name, koerper, kopf="", roh=None):
    """Eintrag mit Frontmatter; roh ersetzt den ganzen Text (etwa fuer CRLF)."""
    ordner.mkdir(parents=True, exist_ok=True)
    text = roh if roh is not None else f"---\nname: {name}\ndescription: erfunden {name}\n{kopf}---\n\n{koerper}\n"
    (ordner / f"{name}.md").write_bytes(text.encode("utf-8"))


def ein_eintrag(tmp, koerper, *extra, kopf=""):
    d = pathlib.Path(tmp) / "g"
    schreibe(d, "e30", koerper, kopf)
    r = lauf("--dir", d, *extra)
    return r, (werte(r) if r.returncode == 0 else {})


class Aufruf(unittest.TestCase):
    """B1: Aufruffehler mit festem Text und Exit 1, ohne das falsche Argument."""

    def test_unbekannte_option_nennt_kein_argument(self):
        r = lauf("--kunde-KundenkennungFiktiv", "/fiktiv/KundeFiktiv/privat")
        self.assertEqual(r.returncode, 1)
        self.assertEqual(r.stdout, "")
        self.assertNotIn("fiktiv", r.stderr.lower())
        self.assertIn("Aufruf falsch", r.stderr)

    def test_widerspruch_nennt_kein_argument(self):
        r = lauf("--dir", G, "--git", "/fiktiv/geheimes-repo")
        self.assertEqual(r.returncode, 1)
        self.assertNotIn("geheim", r.stderr)

    def test_hilfe_bleibt(self):
        r = lauf("--help")
        self.assertEqual(r.returncode, 0)
        self.assertIn("--intern-aus", r.stdout)


def skript_mit_name(tmp):
    """Das Skript unter einem Namen mit erfundener Kennung: Ein Traceback naennte ihn."""
    ziel = pathlib.Path(tmp) / "KundeFiktiv-skript.py"
    ziel.symlink_to(SKRIPT)
    return ziel


class Abbruch(unittest.TestCase):
    """B2: SIGINT und eine geschlossene Pipe enden ohne Traceback und ohne Pfad."""

    def test_sigint_beim_lesen_der_kennungen(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = pathlib.Path(tmp)
            fifo = tmp / "kennungen-KundeFiktiv.tsv"
            os.mkfifo(fifo)
            # SIGINT im Kind auf Standard: Laeuft die Suite im Hintergrund, erbt es sonst "ignorieren".
            p = subprocess.Popen([sys.executable, str(skript_mit_name(tmp)), "--dir", G, "--frage5",
                                  "--kennungen", fifo, "--intern-aus", tmp / "i.txt"],
                                 stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                                 preexec_fn=lambda: signal.signal(signal.SIGINT, signal.SIG_DFL))
            time.sleep(1.5)  # wartet beim Oeffnen der FIFO
            p.send_signal(signal.SIGINT)
            out, err = p.communicate(timeout=20)
            self.assertEqual(p.returncode, 130, err)
            self.assertEqual(out, "")
            self.assertNotIn("Traceback", err)
            self.assertNotIn("KundeFiktiv", err)
            self.assertEqual(list(tmp.glob(".zaehlen-*")), [])

    def test_geschlossene_pipe(self):
        for ungepuffert in (False, True):
            for frage5 in (False, True):
                with self.subTest(ungepuffert=ungepuffert, frage5=frage5), \
                        tempfile.TemporaryDirectory() as tmp:
                    tmp = pathlib.Path(tmp)
                    extra = (["--frage5", "--kennungen", BESTAND / "kennungen.tsv", "--intern-aus", tmp / "i.txt"]
                             if frage5 else [])
                    lesen, schreiben = os.pipe()
                    os.close(lesen)
                    p = subprocess.Popen([sys.executable, *(["-u"] if ungepuffert else []),
                                          str(skript_mit_name(tmp)), "--dir", G, "--tolerant", *map(str, extra)],
                                         stdout=schreiben, stderr=subprocess.PIPE, text=True)
                    os.close(schreiben)
                    _, err = p.communicate(timeout=60)
                    self.assertEqual(p.returncode, -signal.SIGPIPE, err)
                    self.assertNotIn("Traceback", err)
                    self.assertNotIn("KundeFiktiv", err)


class Ziel(unittest.TestCase):
    """B3 und B4: Das Ergebnis von Frage 5 gelangt nie in einen Git-Arbeitsbaum."""

    def lauf5(self, ziel, env=None):
        return lauf("--dir", G, "--praefix-ausschliessen", "hub-", "--frage5",
                    "--kennungen", BESTAND / "kennungen.tsv", "--intern-aus", ziel, env=env)

    def test_git_umgebung_umgeht_die_sperre_nicht(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = pathlib.Path(tmp) / "repo"
            (repo / "unter").mkdir(parents=True)
            git(repo, "init", "-q")
            ziel = repo / "unter" / "intern.txt"
            r = self.lauf5(ziel, env=dict(os.environ, GIT_CEILING_DIRECTORIES=str(repo)))
            self.assertEqual(r.returncode, 6, r.stderr)
            self.assertFalse(ziel.exists())

    def test_leerer_git_ordner_darueber_sperrt(self):
        # Git selbst erkennt hier kein Repo; im Zweifel sperrt das Skript.
        with tempfile.TemporaryDirectory() as tmp:
            (pathlib.Path(tmp) / "x" / ".git").mkdir(parents=True)
            (pathlib.Path(tmp) / "x" / "unter").mkdir()
            ziel = pathlib.Path(tmp) / "x" / "unter" / "intern.txt"
            self.assertEqual(self.lauf5(ziel).returncode, 6)
            self.assertFalse(ziel.exists())

    def test_git_umgebung_lenkt_die_quelle_nicht_um(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = verlauf(tmp)
            fremd = pathlib.Path(tmp) / "fremd"
            fremd.mkdir()
            git(fremd, "init", "-q")
            ohne = verlauf_lauf(repo).stdout
            r = lauf("--git", repo, "--pfad", "mem", "--stand", "HEAD", "--praefix-ausschliessen", "hub-",
                     env=dict(os.environ, GIT_DIR=str(fremd / ".git")))
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(r.stdout, ohne)

    def test_hardlink_ins_repo_bleibt_unberuehrt(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = pathlib.Path(tmp) / "repo"
            repo.mkdir()
            git(repo, "init", "-q")
            innen = repo / "innen.txt"
            innen.write_text("alt\n", encoding="utf-8")
            aussen = pathlib.Path(tmp) / "aussen" / "intern.txt"
            aussen.parent.mkdir()
            os.link(innen, aussen)
            r = self.lauf5(aussen)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(innen.read_text(encoding="utf-8"), "alt\n")
            self.assertIn("f5.eintraege=", aussen.read_text(encoding="utf-8"))

    def test_bestehendes_ziel_wird_ersetzt_nicht_beschrieben(self):
        with tempfile.TemporaryDirectory() as tmp:
            ziel = pathlib.Path(tmp) / "intern.txt"
            ziel.write_text("alt\n", encoding="utf-8")
            ziel.chmod(0o666)
            alt = ziel.stat().st_ino
            r = self.lauf5(ziel)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertNotEqual(ziel.stat().st_ino, alt)
            self.assertEqual(stat.S_IMODE(ziel.stat().st_mode), 0o600)
            self.assertEqual(list(pathlib.Path(tmp).glob(".zaehlen-*")), [])


class Frontmatter(unittest.TestCase):
    """B5: CRLF wie LF, einzeilige Felder auch eingerueckt, Blockwert in Geltung unlesbar."""

    def test_crlf_wird_gelesen(self):
        with tempfile.TemporaryDirectory() as tmp:
            d = pathlib.Path(tmp) / "g"
            schreibe(d, "e31", "", roh="---\r\nname: e31\r\ndescription: erfunden\r\n---\r\n\r\nStand 21.12.2026\r\n")
            r = lauf("--dir", d)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual((werte(r)["eintraege"], werte(r)["h2.datum"]), ("1", "1"))

    def test_eingeruecktes_geltungsfeld(self):
        with tempfile.TemporaryDirectory() as tmp:
            _, w = ein_eintrag(tmp, "Text", "--stichtag", "2026-12-21", kopf="metadata:\n  gueltig_bis: 2026-12-20\n")
            self.assertEqual((w["g1.geltung_festgelegt"], w["g1.abgelaufen"]), ("1", "1"))

    def test_blockwert_in_geltungsfeld_ist_unlesbar(self):
        with tempfile.TemporaryDirectory() as tmp:
            kopf = "gueltig_bis: >\n  2026-12-20\n"
            r, _ = ein_eintrag(tmp, "Commit abc1234", kopf=kopf)
            self.assertEqual(r.returncode, 2)
            _, w = ein_eintrag(pathlib.Path(tmp) / "t", "Commit abc1234", "--tolerant", kopf=kopf)
            self.assertEqual((w["eintraege"], w["unlesbar"], w["h2.datum"]), ("0", "1", "0"))


class Verweise(unittest.TestCase):
    """B6: Aufloesung wie in Obsidian, Adressen mit Schema sind extern, nur geschlossene
    Wikilinks zaehlen. Dazu Markdown-Verweise, die vorher kein Test absicherte."""

    def zaehle(self, koerper):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = pathlib.Path(tmp)
            vault = tmp / "vault"
            (vault / "real").mkdir(parents=True)
            (vault / "real" / "notiz.md").write_text("x\n", encoding="utf-8")
            d = tmp / "g"
            schreibe(d, "probe", "ohne Verweis")
            schreibe(d, "e32", koerper)
            r = lauf("--dir", d, "--vault", vault)
            self.assertEqual(r.returncode, 0, r.stderr)
            w = werte(r)
            return w["h2.anker.vault"], w["h2.verweise_nur_intern"]

    def test_vault_aufloesung(self):
        faelle = {"[[fehlt/notiz]]": "0", "[[real/notiz]]": "1", "[[notiz]]": "1",
                  "[[real/notiz#Abschnitt|Alias]]": "1", "[Alias](real/notiz.md)": "1",
                  "[Alias](./real/notiz.md#Anker)": "1", "[Alias](../vault/real/notiz.md)": "0", "[Alias](fehlt/notiz.md)": "0",
                  "[Alias](https://example.invalid/notiz.md)": "0"}
        for koerper, erwartet in faelle.items():
            with self.subTest(koerper=koerper):
                self.assertEqual(self.zaehle(koerper)[0], erwartet)

    def test_nur_intern(self):
        faelle = {"[[probe]]": "1", "[Probe](probe.md)": "1",
                  "[[probe]] [Web](https://example.invalid/page)": "0",
                  "[[probe]] siehe https://example.invalid/x": "0",
                  "[[probe": "0"}
        for koerper, erwartet in faelle.items():
            with self.subTest(koerper=koerper):
                self.assertEqual(self.zaehle(koerper)[1], erwartet)


class PRAdresse(unittest.TestCase):
    """B7 und die GitHub-PR-Adresse, die vorher kein Test absicherte."""

    def test_hostgrenze(self):
        faelle = {"https://github.com/x/y/pull/12": "1", "https://www.github.com/x/y/pull/12": "1",
                  "https://notgithub.com/x/y/pull/12": "0", "https://api.github.com/x/y/pull/12": "0"}
        for adresse, erwartet in faelle.items():
            with self.subTest(adresse=adresse), tempfile.TemporaryDirectory() as tmp:
                _, w = ein_eintrag(tmp, f"Stand 21.12.2026, {adresse}")
                self.assertEqual((w["h2.anker.pr_commit"], w["h2.herkunft_belegt"]), (erwartet, erwartet))


class Kalender(unittest.TestCase):
    """B8: Nur echte Kalenderdaten; TT.MM. ohne Jahr laesst den 29.02. zu."""

    def test_daten(self):
        faelle = {"31.02.2026": "0", "2026-02-31": "0", "29.02.": "1", "29.02.2025": "0",
                  "29.02.2024": "1", "2024-02-29": "1", "21.12.26": "1", "31.04.": "0"}
        for datum, erwartet in faelle.items():
            with self.subTest(datum=datum), tempfile.TemporaryDirectory() as tmp:
                self.assertEqual(ein_eintrag(tmp, f"am {datum} besprochen")[1]["h2.datum"], erwartet)


class LeerzeichenPfad(unittest.TestCase):
    """B9: Eine Code-Spanne mit Leerzeichen zaehlt als ganzer Pfad, wenn er existiert."""

    def test_vorhandener_pfad_mit_leerzeichen(self):
        with tempfile.TemporaryDirectory() as tmp:
            wurzel = pathlib.Path(tmp) / "wurzel"
            (wurzel / "ordner mit leerzeichen").mkdir(parents=True)
            (wurzel / "ordner mit leerzeichen" / "datei.txt").write_text("x\n", encoding="utf-8")
            _, w = ein_eintrag(pathlib.Path(tmp) / "t", "siehe `/ordner mit leerzeichen/datei.txt`",
                               "--wurzel", wurzel)
            self.assertEqual((w["g2.mit_lokaler_fundstelle"], w["g2.veraltete_fundstelle"]), ("1", "0"))


def merge_verlauf(tmp):
    """Seitenzweig loescht und benennt um; der Merge loescht und benennt selbst noch je eine Datei."""
    repo = pathlib.Path(tmp) / "repo"
    m = repo / "mem"
    m.mkdir(parents=True)
    git(repo, "init", "-q")
    for n in ("opfer", "seite", "bleibt", "umb", "wandert"):
        (m / f"{n}.md").write_text(eintrag(n, f"Eintrag {n}"), encoding="utf-8")
    git(repo, "add", ".")
    git(repo, "commit", "-q", "-m", "anlegen")
    haupt = git(repo, "rev-parse", "--abbrev-ref", "HEAD")
    git(repo, "checkout", "-q", "-b", "seite")
    git(repo, "rm", "-q", "mem/seite.md")
    git(repo, "mv", "mem/umb.md", "mem/umb2.md")
    git(repo, "commit", "-q", "-m", "seite")
    git(repo, "checkout", "-q", haupt)
    (m / "bleibt.md").write_text(eintrag("bleibt", "geaendert"), encoding="utf-8")
    git(repo, "commit", "-q", "-am", "haupt")
    git(repo, "merge", "-q", "--no-ff", "--no-commit", "seite")
    git(repo, "rm", "-q", "mem/opfer.md")
    git(repo, "mv", "mem/wandert.md", "mem/gewandert.md")
    git(repo, "commit", "-q", "-m", "merge mit loeschung und umbenennung")
    return repo


class MergeVerlauf(unittest.TestCase):
    """B10: Loeschungen und Umbenennungen erst im Merge zaehlen, aus dem Seitenzweig nicht doppelt."""

    def test_loeschung_im_merge(self):
        with tempfile.TemporaryDirectory() as tmp:
            r = verlauf_lauf(merge_verlauf(tmp))
            self.assertEqual(r.returncode, 0, r.stderr)
            w = werte(r)
            self.assertEqual((w["w1.angelegt"], w["w1.umbenannt"], w["w1.geloescht"], w["w1.geloescht_commits"]),
                             ("5", "2", "2", "2"))



class VerweisMitOrdner(unittest.TestCase):
    """Nachtrag PM zu bc68c61: Restverweise, interne Verweise und Leckschutz loesen Ziele mit
    Ordner nach derselben Regel auf wie die Ablage."""

    def test_restverweise_mit_ordner(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = pathlib.Path(tmp) / "repo"
            m = repo / "mem"
            m.mkdir(parents=True)
            git(repo, "init", "-q")
            (m / "opfer.md").write_text(eintrag("opfer", "Eintrag opfer"), encoding="utf-8")
            (m / "zeiger.md").write_text(eintrag("zeiger", "[[opfer]] [[mem/opfer]] [x](mem/opfer.md) "
                                                 "[y](../mem/opfer.md) [z](opfer.md) [[anders/opfer]]"),
                                         encoding="utf-8")
            git(repo, "add", ".")
            git(repo, "commit", "-q", "-m", "anlegen")
            git(repo, "rm", "-q", "mem/opfer.md")
            git(repo, "commit", "-q", "-m", "loeschen")
            r = verlauf_lauf(repo)
            self.assertEqual(r.returncode, 0, r.stderr)
            w = werte(r)
            self.assertEqual((w["w2.restverweise"], w["w2.restverweis_ziele"], w["w2.restverweis_dateien"]),
                             ("5", "1", "1"))

    def test_interner_verweis_mit_ordner(self):
        with tempfile.TemporaryDirectory() as tmp:
            d = pathlib.Path(tmp) / "mem"
            schreibe(d, "probe", "ohne Verweis")
            schreibe(d, "e33", "[[mem/probe]] [p](../mem/probe.md)")
            w = werte(lauf("--dir", d))
            self.assertEqual(w["h2.verweise_nur_intern"], "1")

    def test_leckschutz_kennt_den_dateinamen_allein(self):
        with tempfile.TemporaryDirectory() as tmp:
            d = pathlib.Path(tmp) / "g"
            schreibe(d, "e34", "siehe [[ordner/eintraege]]")
            r = lauf("--dir", d)
            self.assertEqual(r.returncode, 4)
            self.assertEqual(r.stdout, "")


# ---------- Fixrunde 2: festlegen, was gelesen wird, alles andere ablehnen ----------

def nfd(text):
    return unicodedata.normalize("NFD", text)


class Geltungsfeld(unittest.TestCase):
    """F2: Ein Geltungsfeld ist leer oder genau ein Datum, ohne Folgezeilen. Sonst unlesbar,
    damit ein Ablaufdatum nie als Herkunftsdatum zaehlt."""

    def test_nur_leer_oder_ein_datum(self):
        unlesbar = ["gueltig_bis: > # Ablauf\n  2026-12-20\n", "gueltig_bis: |- # Ablauf\n  2026-12-20\n",
                    "gueltig_bis: >2-\n  2026-12-20\n", "gueltig_bis: |2+\n  2026-12-20\n",
                    "gueltig_bis:\n  2026-12-20\n", "gueltig_bis:\n  - 2026-12-20\n",
                    "gueltig_bis: 2026-12-20 und 2027-01-01\n", "gueltig_bis: bald\n",
                    "gueltig_bis: 2026-12-20T10:00\n", "gueltig_bis: 31.12.\n", "gueltig_bis: 2026-02-31\n",
                    "metadata:\n  pruefen_am: >\n    2026-12-20\n"]
        for kopf in unlesbar:
            with self.subTest(kopf=kopf), tempfile.TemporaryDirectory() as tmp:
                r, _ = ein_eintrag(tmp, "Commit abc1234", kopf=kopf)
                self.assertEqual(r.returncode, 2, r.stdout)

    def test_gueltige_werte(self):
        gueltig = {"gueltig_bis: 2026-12-20 # Ablauf\n": "1", 'gueltig_bis: "2026-12-20"\n': "1",
                   "gueltig_bis: '20.12.2026'\n": "1", "gueltig_bis: 20.12.26\n": "1",
                   "gueltig_bis:\n": "0", "gueltig_bis: # spaeter\n": "0",
                   "metadata:\n  gueltig_bis: 2026-12-20\nname2: x\n": "1"}
        for kopf, festgelegt in gueltig.items():
            with self.subTest(kopf=kopf), tempfile.TemporaryDirectory() as tmp:
                r, w = ein_eintrag(tmp, "Commit abc1234", "--stichtag", "2026-12-21", kopf=kopf)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertEqual((w["g1.geltung_festgelegt"], w["g1.abgelaufen"], w["h2.datum"],
                                  w["h2.herkunft_belegt"]), (festgelegt, festgelegt, "0", "0"))


class Adressen(unittest.TestCase):
    """F3 und F6: Adressen zerlegt urlsplit. mailto: ist auch im Fliesstext extern; eine
    PR zaehlt nur mit Host github.com oder www.github.com."""

    def test_mailto_im_fliesstext_ist_extern(self):
        faelle = {"[[probe]] mailto:p@example.invalid": "0", "[[probe]] [x](mailto:p@example.invalid)": "0",
                  "[[probe]] MAILTO:p@example.invalid": "0", "[[probe]] schreib an p@example.invalid": "1"}
        for koerper, erwartet in faelle.items():
            with self.subTest(koerper=koerper):
                self.assertEqual(Verweise.zaehle(self, koerper)[1], erwartet)

    def test_github_nur_als_host(self):
        faelle = {"https://example.invalid/github.com/x/y/pull/12": "0",
                  "https://example.invalid/?q=github.com/x/y/pull/12": "0",
                  "https://github.com@example.invalid/x/y/pull/12": "0",
                  "ftp://github.com/x/y/pull/12": "0",
                  "https://github.com/x/y/pull/12#Diskussion": "1", "https://GitHub.com/x/y/pull/12": "1",
                  "github.com/x/y/pull/12": "1", "(siehe github.com/x/y/pull/12)": "1",
                  "https://github.com/x/y/issues/12": "0"}
        for adresse, erwartet in faelle.items():
            with self.subTest(adresse=adresse), tempfile.TemporaryDirectory() as tmp:
                _, w = ein_eintrag(tmp, f"Stand 21.12.2026, {adresse}")
                self.assertEqual((w["h2.anker.pr_commit"], w["h2.herkunft_belegt"]), (erwartet, erwartet))


class Umlaute(unittest.TestCase):
    """F4: Vault-Namen und Verweisziele gelten in NFC, gleich in welcher Form Datei und Verweis
    stehen. Namen der Quelle sind seit der Abschlussrunde nur ASCII."""

    def test_vault_und_intern(self):
        for datei, ziel in (("NFC", "NFD"), ("NFD", "NFC"), ("NFC", "NFC")):
            form = {"NFC": lambda s: unicodedata.normalize("NFC", s), "NFD": nfd}
            with self.subTest(datei=datei, ziel=ziel), tempfile.TemporaryDirectory() as tmp:
                tmp = pathlib.Path(tmp)
                vault = tmp / "vault"
                vault.mkdir()
                (vault / form[datei]("prüfung.md")).write_text("x\n", encoding="utf-8")
                d = tmp / "g"
                schreibe(d, "uebersicht", "ohne Verweis")
                schreibe(d, "e40", "Stand 21.12.2026 " + form[ziel]("[[prüfung]] [v](pr%C3%BCfung.md)"
                                                                  if ziel == "NFC" else "[[prüfung]]"))
                schreibe(d, "e41", "[[uebersicht]]")
                r = lauf("--dir", d, "--vault", vault)
                self.assertEqual(r.returncode, 0, r.stderr)
                w = werte(r)
                self.assertEqual((w["h2.anker.vault"], w["h2.verweise_nur_intern"]), ("1", "1"))

    def test_umlaut_im_verlauf_bricht_ab(self):
        # Abschlussrunde: Ein Name mit Umlaut in der Quelle bricht ab (Exit 9), auch wenn er nur
        # noch im Verlauf steht. Bis Fixrunde 2 wurde er angeglichen und gezaehlt.
        with tempfile.TemporaryDirectory() as tmp:
            repo = pathlib.Path(tmp) / "repo"
            m = repo / "mem"
            m.mkdir(parents=True)
            git(repo, "init", "-q")
            (m / "prüfung.md").write_text(eintrag("pruefung", "Eintrag"), encoding="utf-8")
            (m / "zeiger.md").write_text(eintrag("zeiger", nfd("[[prüfung]] [[mem/prüfung]]")), encoding="utf-8")
            git(repo, "add", ".")
            git(repo, "commit", "-q", "-m", "anlegen")
            git(repo, "rm", "-q", "mem/prüfung.md")
            git(repo, "commit", "-q", "-m", "loeschen")
            r = verlauf_lauf(repo)
            self.assertEqual((r.returncode, r.stdout), (9, ""))
            self.assertNotIn("pr", r.stderr.replace("pruefen", ""))


class Unterordner(unittest.TestCase):
    """F5: Das Gedaechtnis ist flach. Eine .md-Datei in einem Unterordner der Quelle bricht ab
    (Exit 8, fester Text); im Verlauf zaehlt nur die oberste Ebene."""

    def test_dir_bricht_ab(self):
        with tempfile.TemporaryDirectory() as tmp:
            d = pathlib.Path(tmp) / "g"
            schreibe(d, "zeiger", "Stand 21.12.2026 [[unter/notizprobe]]")
            schreibe(d / "unter", "notizprobe", "Eintrag")
            r = lauf("--dir", d)
            self.assertEqual((r.returncode, r.stdout), (8, ""))
            self.assertNotIn("notizprobe", r.stderr)
            self.assertNotIn("unter", r.stderr.replace("Unterordner", ""))

    def test_git_bricht_ab(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = pathlib.Path(tmp) / "repo"
            (repo / "mem" / "unter").mkdir(parents=True)
            git(repo, "init", "-q")
            (repo / "mem" / "zeiger.md").write_text(eintrag("zeiger", "[[unter/notizprobe]]"), encoding="utf-8")
            (repo / "mem" / "unter" / "notizprobe.md").write_text(eintrag("notizprobe", "x"), encoding="utf-8")
            git(repo, "add", ".")
            git(repo, "commit", "-q", "-m", "anlegen")
            r = verlauf_lauf(repo)
            self.assertEqual((r.returncode, r.stdout), (8, ""))
            self.assertNotIn("notizprobe", r.stderr)

    def test_verlauf_nur_oberste_ebene(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = pathlib.Path(tmp) / "repo"
            m = repo / "mem"
            for o in ("eins", "zwei", "unter"):
                (m / o).mkdir(parents=True)
            git(repo, "init", "-q")
            (m / "zeiger.md").write_text(eintrag("zeiger", "[[eins/opfer]] [[zwei/opfer]] [[opfer]]"), encoding="utf-8")
            (m / "wandert.md").write_text(eintrag("wandert", "wandert hinaus"), encoding="utf-8")
            (m / "eins" / "opfer.md").write_text(eintrag("opfer1", "eins"), encoding="utf-8")
            (m / "zwei" / "opfer.md").write_text(eintrag("opfer2", "zwei"), encoding="utf-8")
            (m / "unter" / "kommt.md").write_text(eintrag("kommt", "kommt herein"), encoding="utf-8")
            git(repo, "add", ".")
            git(repo, "commit", "-q", "-m", "anlegen")
            git(repo, "mv", "mem/wandert.md", "mem/eins/wandert.md")
            git(repo, "mv", "mem/unter/kommt.md", "mem/kommt.md")
            git(repo, "commit", "-q", "-m", "ueber die Ebene")
            git(repo, "rm", "-q", "-r", "mem/eins", "mem/zwei")
            git(repo, "commit", "-q", "-m", "unterordner weg")
            r = verlauf_lauf(repo)
            self.assertEqual(r.returncode, 0, r.stderr)
            w = werte(r)
            # angelegt: zeiger, wandert, kommt (hinein); geloescht: wandert (hinaus)
            self.assertEqual((w["w1.angelegt"], w["w1.umbenannt"], w["w1.geloescht"], w["w2.restverweise"]),
                             ("3", "0", "1", "0"))


SIGNALTREIBER = """
import importlib.util, os, signal, sys, tempfile
spec = importlib.util.spec_from_file_location("zaehlen_probe", sys.argv[1])
z = importlib.util.module_from_spec(spec)
spec.loader.exec_module(z)
sig, punkt = getattr(signal, sys.argv[2]), sys.argv[3]
if punkt == "vor_ersetzen":
    def ersetzen(a, b):
        os.kill(os.getpid(), sig)
        raise SystemExit("Signal kam nicht an")
    z.os.replace = ersetzen
else:
    original = z.tempfile.mkstemp
    def anlegen(*a, **k):
        ergebnis = original(*a, **k)
        os.kill(os.getpid(), sig)
        return ergebnis
    z.tempfile.mkstemp = anlegen
z.signale_einrichten()
sys.exit(z.main(sys.argv[4:]))
"""


class AbbruchBeimSchreiben(unittest.TestCase):
    """F1: SIGINT und SIGTERM raeumen die Zwischendatei von Frage 5 auf, auch zwischen Anlegen
    und Registrieren. Das alte Ziel bleibt unveraendert."""

    def test_signal_waehrend_des_schreibens(self):
        for sig, code in (("SIGINT", 130), ("SIGTERM", 143)):
            for punkt in ("vor_ersetzen", "nach_anlegen"):
                with self.subTest(signal=sig, punkt=punkt), tempfile.TemporaryDirectory() as tmp:
                    tmp = pathlib.Path(tmp)
                    treiber = tmp / "treiber.py"
                    treiber.write_text(SIGNALTREIBER, encoding="utf-8")
                    ziel = tmp / "aus" / "i.txt"
                    ziel.parent.mkdir()
                    ziel.write_text("alt\n", encoding="utf-8")
                    r = subprocess.run([sys.executable, str(treiber), str(SKRIPT), sig, punkt, "--dir", str(G),
                                        "--frage5", "--kennungen", str(BESTAND / "kennungen.tsv"),
                                        "--intern-aus", str(ziel)], capture_output=True, text=True, timeout=60,
                                       preexec_fn=lambda: signal.signal(signal.SIGINT, signal.SIG_DFL))
                    self.assertEqual(r.returncode, code, r.stderr)
                    self.assertEqual(sorted(p.name for p in ziel.parent.iterdir()), ["i.txt"])
                    self.assertEqual(ziel.read_text(encoding="utf-8"), "alt\n")
                    self.assertNotIn("Traceback", r.stderr)


# ---------- Abschlussrunde: was sich nicht sicher zuordnen laesst, bricht ab ----------

# Woerter aus den erfundenen Namen der Proben; keines darf in einer Ausgabe stehen (AK4).
PROBENWOERTER = ("notiz", "alt", "prüfung", "pruefung", "versteckt", "gesperrt", "verweis", "anderswo")


def baum(repo, dateien, eltern=None, nachricht="baum"):
    """Commit aus einem synthetischen Baum mit mem/<name> (Bytes-Namen moeglich, etwa NFC und
    NFD nebeneinander, was das Dateisystem nicht zulaesst)."""
    def lauf_git(*args, eingabe=None):
        env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@example.invalid",
                   GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@example.invalid",
                   GIT_AUTHOR_DATE="2026-11-01T10:00:00+00:00", GIT_COMMITTER_DATE="2026-11-01T10:00:00+00:00")
        r = subprocess.run(["git", "-C", str(repo), *args], input=eingabe, capture_output=True, env=env)
        if r.returncode != 0:
            raise RuntimeError(r.stderr.decode())
        return r.stdout.decode().strip()
    zeilen = b""
    for name, text in dateien.items():
        blob = subprocess.run(["git", "-C", str(repo), "hash-object", "-w", "--stdin"], input=text.encode(),
                              capture_output=True, check=True).stdout.decode().strip()
        zeilen += b"100644 blob " + blob.encode() + b"\t" + name.encode("utf-8") + b"\0"
    mem = lauf_git("mktree", "-z", eingabe=zeilen)
    wurzel = lauf_git("mktree", "-z", eingabe=b"040000 tree " + mem.encode() + b"\tmem\0")
    args = ["commit-tree", wurzel, "-m", nachricht] + (["-p", eltern] if eltern else [])
    return lauf_git(*args)


class Abschluss(unittest.TestCase):
    """Abschlussrunde nach Pruefung 3 (B1 bis B5): Namen nur aus A-Z a-z 0-9 . _ -, Verlauf mit
    -z, Unterordner pruefbar, Geltungsfeld ohne fremde Folgezeile, Adresse mit [ im Host fremd,
    Leckschutz fuer alle Ueberschriften und fuer Frage 5."""

    def ohne_namen(self, r, *ausgabedateien):
        text = (r.stdout + r.stderr).lower()
        for datei in ausgabedateien:
            if datei.exists():
                text += datei.read_text(encoding="utf-8").lower()
        for wort in PROBENWOERTER:
            self.assertNotIn(wort, text)
        self.assertNotIn("/", r.stderr)  # kein Pfad

    def test_b1_kommentar_nach_geltungsfeld(self):
        # Fester Probetext aus dem Pruefbericht und die Umkehrung (Kommentar nach gueltigem Datum).
        for kopf in ("gueltig_bis:\n# Kommentar\n  2026-12-20\n", "gueltig_bis: 2026-12-20\n# Kommentar\n",
                     "gueltig_bis: 2026-12-20\n  # Kommentar\n", "gueltig_bis: 2026-12-20\n- 2027-01-01\n"):
            with self.subTest(kopf=kopf), tempfile.TemporaryDirectory() as tmp:
                r, _ = ein_eintrag(tmp, "Commit abc1234", kopf=kopf)
                self.assertEqual((r.returncode, r.stdout), (2, ""))
        with tempfile.TemporaryDirectory() as tmp:
            r, w = ein_eintrag(tmp, "Commit abc1234", kopf="gueltig_bis: 2026-12-20\nname2: x\n")
            self.assertEqual((r.returncode, w.get("g1.geltung_festgelegt")), (0, "1"))

    def test_b2_ipv6_ist_fremd(self):
        for adresse in ("https://[::1]/github.com/x/y/pull/12", "https://[::1]/?next=github.com/x/y/pull/12",
                        "https://user@[::1]:8080/github.com/x/y/pull/12", "https://[::1/github.com/x/y/pull/12",
                        "https://[github.com]/x/y/pull/12"):
            with self.subTest(adresse=adresse), tempfile.TemporaryDirectory() as tmp:
                d = pathlib.Path(tmp) / "g"
                schreibe(d, "probe", "ohne Verweis")
                schreibe(d, "e30", f"Stand 21.12.2026 [[probe]] {adresse}")
                r = lauf("--dir", d)
                self.assertEqual(r.returncode, 0, r.stderr)
                w = werte(r)
                self.assertEqual((w["h2.anker.pr_commit"], w["h2.verweise_nur_intern"]), ("0", "0"))

    def test_b3_nfc_kollision_bricht_ab(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = pathlib.Path(tmp) / "repo"
            repo.mkdir()
            git(repo, "init", "-q")
            nfc_name = unicodedata.normalize("NFC", "prüfung.md")
            stand = baum(repo, {nfc_name: eintrag("a", "NFC"), nfd(nfc_name): eintrag("b", "NFD")})
            r = verlauf_lauf(repo, stand=stand)
            self.assertEqual((r.returncode, r.stdout), (9, ""))
            self.ohne_namen(r)

    def test_b3_umlaut_in_der_quelle_bricht_ab(self):
        with tempfile.TemporaryDirectory() as tmp:
            d = pathlib.Path(tmp) / "g"
            schreibe(d, "probe", "ohne Verweis")
            schreibe(d, "prüfung", "Eintrag")
            r = lauf("--dir", d)
            self.assertEqual((r.returncode, r.stdout), (9, ""))
            self.ohne_namen(r)

    @unittest.skipIf(hasattr(os, "geteuid") and os.geteuid() == 0, "als root greift chmod 000 nicht")
    def test_b4_gesperrter_unterordner_bricht_ab(self):
        with tempfile.TemporaryDirectory() as tmp:
            d = pathlib.Path(tmp) / "g"
            schreibe(d, "probe", "Stand 21.12.2026")
            schreibe(d / "gesperrt", "versteckt", "Eintrag")
            (d / "gesperrt").chmod(0)
            try:
                r = lauf("--dir", d)
            finally:
                (d / "gesperrt").chmod(0o700)
            self.assertEqual((r.returncode, r.stdout), (8, ""))
            self.ohne_namen(r)

    @unittest.skipIf(hasattr(os, "geteuid") and os.geteuid() == 0, "als root greift chmod 000 nicht")
    def test_gesperrter_unterordner_in_der_ablage_bricht_ab(self):
        for option in ("--vault", "--transkripte"):
            with self.subTest(option=option), tempfile.TemporaryDirectory() as tmp:
                d, ablage = pathlib.Path(tmp) / "g", pathlib.Path(tmp) / "ablage"
                schreibe(d, "probe", "Stand 21.12.2026")
                schreibe(ablage / "gesperrt", "versteckt", "Notiz")
                (ablage / "gesperrt").chmod(0)
                try:
                    r = lauf("--dir", d, option, ablage)
                finally:
                    (ablage / "gesperrt").chmod(0o700)
                self.assertEqual((r.returncode, r.stdout), (8, ""))
                self.ohne_namen(r)

    def test_b4_ordner_symlink_bricht_ab(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = pathlib.Path(tmp)
            schreibe(tmp / "anderswo", "versteckt", "Eintrag")
            d = tmp / "g"
            schreibe(d, "probe", "Stand 21.12.2026")
            (d / "verweis").symlink_to(tmp / "anderswo", target_is_directory=True)
            r = lauf("--dir", d)
            self.assertEqual((r.returncode, r.stdout), (8, ""))
            self.ohne_namen(r)

    def test_b5_quotierter_name_im_verlauf_bricht_ab(self):
        for name in ('notiz"alt.md', "notiz\talt.md", "notiz alt.md"):
            with self.subTest(name=name), tempfile.TemporaryDirectory() as tmp:
                repo = pathlib.Path(tmp) / "repo"
                repo.mkdir()
                git(repo, "init", "-q")
                eins = baum(repo, {"probe.md": eintrag("probe", "Eintrag"), name: eintrag("n", "Notiz")})
                zwei = baum(repo, {"probe.md": eintrag("probe", "Eintrag")}, eltern=eins)
                for stand in (eins, zwei):
                    r = verlauf_lauf(repo, stand=stand)
                    self.assertEqual((r.returncode, r.stdout), (9, ""))
                    self.ohne_namen(r)

    def test_ak6_fuenf_klassen(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = pathlib.Path(tmp)
            repo = tmp / "repo"
            m = repo / "mem"
            m.mkdir(parents=True)
            git(repo, "init", "-q")
            klassen = {"k1": "widerrufen", "k2": "zusammengelegt", "k3": "ausgelagert", "k4": "doppelt",
                       "k5": "doppelt", "k6": "nicht_zuordenbar"}
            for n in ("bleibt", *klassen):
                (m / f"{n}.md").write_text(eintrag(n, f"Eintrag {n}"), encoding="utf-8")
            git(repo, "add", ".")
            git(repo, "commit", "-q", "-m", "anlegen")
            git(repo, "rm", "-q", *(f"mem/{n}.md" for n in klassen))
            git(repo, "commit", "-q", "-m", "loeschen")
            datei = tmp / "zuordnung.tsv"
            datei.write_text("".join(f"{n}.md\t{k}\n" for n, k in klassen.items()), encoding="utf-8")
            r = verlauf_lauf(repo, "--widerruf-zuordnung", datei)
            self.assertEqual(r.returncode, 0, r.stderr)
            w = werte(r)
            self.assertEqual({k: w[f"w1.klasse.{k}"] for k in set(klassen.values())},
                             {"widerrufen": "1", "zusammengelegt": "1", "ausgelagert": "1", "doppelt": "2",
                              "nicht_zuordenbar": "1"})
            datei.write_text(datei.read_text(encoding="utf-8").replace("k5.md\tdoppelt", "k5.md\tdublette"),
                             encoding="utf-8")
            r = verlauf_lauf(repo, "--widerruf-zuordnung", datei)
            self.assertEqual((r.returncode, r.stdout), (5, ""))
            self.assertIn("1 unbekannt", r.stderr)

    # Schlusskorrektur (Delta-Pruefung an 2b9cbb2, M1 bis M3, Proben P4 bis P6).

    def test_m1_klammer_mitten_im_host(self):
        for adresse in ("https://foo[::1]/github.com/x/y/pull/12", "https://foo[::1]/?q=github.com/x/y/pull/12",
                        "https://a.b@foo[x]:1/github.com/x/y/pull/12"):
            with self.subTest(adresse=adresse), tempfile.TemporaryDirectory() as tmp:
                d = pathlib.Path(tmp) / "g"
                schreibe(d, "probe", "ohne Verweis")
                schreibe(d, "e30", f"Stand 21.12.2026 [[probe]] {adresse}")
                r = lauf("--dir", d)
                self.assertEqual(r.returncode, 0, r.stderr)
                w = werte(r)
                self.assertEqual((w["h2.anker.pr_commit"], w["h2.herkunft_belegt"], w["h2.verweise_nur_intern"]),
                                 ("0", "0", "0"))

    def test_m2_ueberschrift_eingerueckt_und_geschlossen(self):
        for zeile in ("  ## eintraege", "## eintraege ##", "   # eintraege #  "):
            with self.subTest(zeile=zeile), tempfile.TemporaryDirectory() as tmp:
                tmp = pathlib.Path(tmp)
                r, _ = ein_eintrag(tmp, f"{zeile}\n\nStand 21.12.2026")
                self.assertEqual((r.returncode, r.stdout), (4, ""))
                ziel = tmp / "aus" / "i.txt"
                ziel.parent.mkdir()
                r = lauf("--dir", tmp / "g", "--frage5", "--kennungen", BESTAND / "kennungen.tsv", "--intern-aus", ziel)
                self.assertEqual((r.returncode, r.stdout), (4, ""))
                self.assertEqual(list(ziel.parent.iterdir()), [])
                self.assertNotIn("eintraege", r.stderr.lower())

    def test_m3_symlink_und_submodul_in_der_git_quelle(self):
        for art in ("symlink", "submodul"):
            with self.subTest(art=art), tempfile.TemporaryDirectory() as tmp:
                repo = pathlib.Path(tmp) / "repo"
                for o in ("mem", "other"):
                    (repo / o).mkdir(parents=True)
                git(repo, "init", "-q")
                (repo / "mem" / "e30.md").write_text(eintrag("e30", "Stand 21.12.2026"), encoding="utf-8")
                (repo / "other" / "e31.md").write_text(eintrag("e31", "versteckt"), encoding="utf-8")
                git(repo, "add", ".")
                git(repo, "commit", "-q", "-m", "anlegen")
                if art == "symlink":
                    (repo / "mem" / "verweis").symlink_to("../other", target_is_directory=True)
                    git(repo, "add", "mem/verweis")
                else:
                    git(repo, "update-index", "--add", "--cacheinfo", f"160000,{git(repo, 'rev-parse', 'HEAD')},mem/verweis")
                git(repo, "commit", "-q", "-m", art)
                r = verlauf_lauf(repo)
                self.assertEqual((r.returncode, r.stdout), (8, ""))
                self.ohne_namen(r)

    def test_ak2_ueberschrift_jeder_ebene(self):
        for ebene in ("#", "##", "######"):
            with self.subTest(ebene=ebene), tempfile.TemporaryDirectory() as tmp:
                r, _ = ein_eintrag(tmp, f"{ebene} eintraege\n\nStand 21.12.2026")
                self.assertEqual((r.returncode, r.stdout), (4, ""))
                self.assertNotIn("eintraege", r.stderr.lower())

    def test_ak2_frage5_mit_leckschutz(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = pathlib.Path(tmp)
            d = nur(tmp, "e01-begruendet-mit-sitzung.md")
            shutil.copy(G / "e07-commit.md", d / "eintraege.md")
            ziel = tmp / "aus" / "i.txt"
            ziel.parent.mkdir()
            r = lauf("--dir", d, "--frage5", "--kennungen", BESTAND / "kennungen.tsv", "--intern-aus", ziel)
            self.assertEqual((r.returncode, r.stdout), (4, ""))
            self.assertEqual(list(ziel.parent.iterdir()), [])
            self.assertNotIn("eintraege", r.stderr.lower())


MUTANTEN = {
    "ausschluss_unscharf": ("return any(name.startswith(p) for p in args.praefix_ausschliessen)",
                            "return any(p in name for p in args.praefix_ausschliessen)",
                            "Ausschluss.test_praefix_exakt"),
    "anker_immer_wahr": ("if kennung and transkripte is not None and kennung in transkripte:",
                         "if kennung:", "Herkunft.test_sitzung_ohne_transkript"),
    "interner_verweis_zaehlt": ("                intern += 1\n                continue",
                                "                intern += 1\n                vault_ok = True\n                continue",
                                "Herkunft.test_interner_verweis"),
    "loeschung_ohne_rename": ('"log", "-M",', '"log", "--no-renames",', "Verlauf.test_umbenennung_ist_keine_loeschung"),
    "leckschutz_aus": ("    for zeile in zeilen:\n        klein", "    for zeile in []:\n        klein",
                       "Leckschutz.test_dateiname"),
    "unlesbar_still": ("            unlesbar.append(name)\n            continue", "            continue",
                       "Unlesbar.test_ohne_tolerant_exit_2_und_nichts_auf_stdout"),
    "pr_ohne_repo": ("(?:{alternativen})\\s?(?:PR", "(?:(?:{alternativen})\\s?)?(?:PR", "Herkunft.test_pr_ohne_repo"),
    "repoliste_ignoriert": ('alternativen = "|".join(re.escape(r) for r in sorted(repos, key=len, reverse=True))',
                            'alternativen = r"[A-Za-z][\w.-]*"', "Herkunft.test_pr_wort_ohne_repo"),
    "slash_befehl_als_pfad": ('        if token.startswith("/") and "/" not in token.strip("/"):\n            continue\n', "",
                              "Geltung.test_slash_befehl_ist_keine_fundstelle"),
    "zuordnung_fehlend_unbemerkt": ("    fehlend = len(geloescht - set(gesehen))", "    fehlend = 0",
                                    "Zuordnung.test_fehlende_zuordnung"),
    # Fixrunde 1: je Punkt 1 bis 9 mindestens ein Mutant, dazu PR-Adresse und Markdown-Verweis.
    "aufruf_mit_argument": ('sys.stderr.write(f"zaehlen.py: {AUFRUF_FALSCH}\\n")',
                            'sys.stderr.write(f"zaehlen.py: {message}\\n")',
                            "Aufruf.test_unbekannte_option_nennt_kein_argument"),
    "sigint_mit_traceback": ("    for s in ABBRUCHSIGNALE:\n        signal.signal(s, bei_abbruch)\n", "",
                             "Abbruch.test_sigint_beim_lesen_der_kennungen"),
    "pipe_mit_traceback": ("        signal.signal(signal.SIGPIPE, signal.SIG_DFL)", "        pass",
                           "Abbruch.test_geschlossene_pipe"),
    "git_umgebung_bleibt": ('if not k.startswith("GIT_") and k != "LANGUAGE"', 'if k != "LANGUAGE"',
                            "Ziel.test_git_umgebung_lenkt_die_quelle_nicht_um"),
    "elternordner_ungeprueft": ('            if os.path.lexists(o / ".git"):', "            if False:",
                                "Ziel.test_leerer_git_ordner_darueber_sperrt"),
    "ziel_beschrieben": ("        os.replace(tmp, ziel)",
                         "        pathlib.Path(ziel).write_text(pathlib.Path(tmp).read_text()); os.unlink(tmp)",
                         "Ziel.test_hardlink_ins_repo_bleibt_unberuehrt"),
    "crlf_unlesbar": ('    text = text.replace("\\r\\n", "\\n")\n', "", "Frontmatter.test_crlf_wird_gelesen"),
    # Seit Fixrunde 2 faengt auch die Folgezeilen-Regel jeden Blockwert ab; die Datumspruefung
    # allein belegen nur einzeilige Werte wie "bald" (Geltungsfeld-Test).
    "blockwert_gelesen": ("        if datum is None:\n            return None\n",
                          "", "Geltungsfeld.test_nur_leer_oder_ein_datum"),
    "verweis_nur_dateiname": ('        if "/" not in ziel:\n            return bool(kandidaten)',
                              "        if True:\n            return bool(kandidaten)", "Verweise.test_vault_aufloesung"),
    "adresse_nicht_extern": ("    extern = bool(fremd) or bool(ADRESSE.search(text))", "    extern = False",
                             "Verweise.test_nur_intern"),
    "wikilink_offen": ('WIKILINK = re.compile(r"\\[\\[([^\\[\\]\\n]+?)\\]\\]")',
                       'WIKILINK = re.compile(r"\\[\\[([^\\]|#\\n]+)")', "Verweise.test_nur_intern"),
    "markdown_verweis_aus": ("    for ziel in MDLINK.findall(text):", "    for ziel in []:",
                             "Verweise.test_vault_aufloesung"),
    "github_ohne_hostgrenze": ("and host in GITHUB_HOSTS", 'and host.endswith("github.com")',
                               "PRAdresse.test_hostgrenze"),
    "pr_adresse_aus": ("or any(ist_pr_adresse(a) for a in adressen(koerper))", "or False", "PRAdresse.test_hostgrenze"),
    "kalender_grob": ("        dt.date(jahr, monat, tag)\n        return True",
                      "        return 1 <= monat <= 12 and 1 <= tag <= 31", "Kalender.test_daten"),
    "leerzeichen_erstes_wort": ("            token = ganz\n", "            pass\n",
                                "LeerzeichenPfad.test_vorhandener_pfad_mit_leerzeichen"),
    "merge_ohne_cc": ('"log", "-M", "--cc",', '"log", "-M",', "MergeVerlauf.test_loeschung_im_merge"),
    "restverweis_nur_flach": ("            if weg_ablage.loest_auf(ziel):", "            if ziel in weg_staemme:",
                              "VerweisMitOrdner.test_restverweise_mit_ordner"),
    "intern_ohne_ordner": ('    gedaechtnis = Ablage(f"{ordnername(args)}/{n}" for n, _ in dateien)',
                           "    gedaechtnis = Ablage(n for n, _ in dateien)",
                           "VerweisMitOrdner.test_interner_verweis_mit_ordner"),
    "leckschutz_ohne_dateiname": ('        namen.update(z.rsplit("/", 1)[-1] for z in ziele)  # auch der Dateiname allein',
                                  "        pass", "VerweisMitOrdner.test_leckschutz_kennt_den_dateinamen_allein"),
    # Fixrunde 2: je Punkt 1 bis 5 mindestens ein Mutant, dazu die Aufraeumregel selbst (P16).
    "geltung_folgezeilen_erlaubt": ("        if folge is not None and not (FELD.match(folge) and einrueckung(folge) <= einrueckung(zeile)):\n            return None\n",
                                    "", "Geltungsfeld.test_nur_leer_oder_ein_datum"),
    "geltung_rest_erlaubt": ("    m = GELTUNG_ISO.fullmatch(wert)", "    m = GELTUNG_ISO.match(wert)",
                             "Geltungsfeld.test_nur_leer_oder_ein_datum"),
    "geltung_kommentar_bleibt": ('    wert = "" if wert.startswith("#") else re.sub(r"\\s+#.*$", "", wert).strip()\n', "",
                                 "Geltungsfeld.test_gueltige_werte"),
    "mailto_nicht_extern": ("://|mailto:)", "://)", "Adressen.test_mailto_im_fliesstext_ist_extern"),
    "github_im_fremden_pfad": ("        if not any(a <= m.start() < b for a, b in belegt):", "        if True:",
                               "Adressen.test_github_nur_als_host"),
    "nfc_aus": ('    return unicodedata.normalize("NFC", text)', "    return text", "Umlaute.test_vault_und_intern"),
    "unterordner_erlaubt": ('            if pathlib.Path(dp) != ordner and any(f.endswith(".md") for f in fn):',
                            "            if False:", "Unterordner.test_dir_bricht_ab"),
    "verlauf_mit_unterordnern": ("        if not oben[0]:\n            continue\n", "",
                                 "Unterordner.test_verlauf_nur_oberste_ebene"),
    "sigterm_unbehandelt": ("ABBRUCHSIGNALE = {signal.SIGINT, signal.SIGTERM}", "ABBRUCHSIGNALE = {signal.SIGINT}",
                            "AbbruchBeimSchreiben.test_signal_waehrend_des_schreibens"),
    "signale_nicht_blockiert": ("signal.pthread_sigmask(signal.SIG_BLOCK, ABBRUCHSIGNALE)",
                                "signal.pthread_sigmask(signal.SIG_BLOCK, set())",
                                "AbbruchBeimSchreiben.test_signal_waehrend_des_schreibens"),
    "aufraeumen_aus": ("    for tmp in list(LAUFENDE_DATEIEN):\n        try:\n            os.unlink(tmp)\n"
                       "        except OSError:\n            pass\n", "",
                       "AbbruchBeimSchreiben.test_signal_waehrend_des_schreibens"),
    # Abschlussrunde: je Regel 1 bis 5 mindestens ein Mutant.
    "namen_frei": ('    if not all(NAME_ERLAUBT.fullmatch(teil) for teil in rel.split("/")):', "    if False:",
                   "Abschluss.test_b5_quotierter_name_im_verlauf_bricht_ab"),
    "nfc_kollision_erlaubt": ("NAME_ERLAUBT = re.compile(r\"[A-Za-z0-9._-]+\")", "NAME_ERLAUBT = re.compile(r\"[^/]+\")",
                              "Abschluss.test_b3_nfc_kollision_bricht_ab"),
    "walk_ohne_onerror": ("os.walk(ordner, onerror=walk_fehler)", "os.walk(ordner)",
                          "Abschluss.test_b4_gesperrter_unterordner_bricht_ab"),
    "ablage_walk_ohne_onerror": ("os.walk(wurzel, onerror=walk_fehler)", "os.walk(wurzel)",
                                 "Abschluss.test_gesperrter_unterordner_in_der_ablage_bricht_ab"),
    "ordner_symlink_erlaubt": ("            if any(os.path.islink(os.path.join(dp, d)) for d in dn):", "            if False:",
                               "Abschluss.test_b4_ordner_symlink_bricht_ab"),
    "geltung_kommentar_folgt": ("not (FELD.match(folge) and einrueckung(folge) <= einrueckung(zeile))",
                                "einrueckung(folge) > einrueckung(zeile)", "Abschluss.test_b1_kommentar_nach_geltungsfeld"),
    "ipv6_durchsucht": ('(?:{ADRESSE_KLAMMER}|', "(?:", "Abschluss.test_b2_ipv6_ist_fremd"),
    "ueberschrift_nur_ebene1": ("#{1,6}[ \\t]+(.+?)(?:", "#[ \\t]+(.+?)(?:",
                                "Abschluss.test_ak2_ueberschrift_jeder_ebene"),
    "frage5_ohne_leckschutz": ("    leckschutz(zeilen, schutz)\n    schreibe_neu(", "    schreibe_neu(",
                               "Abschluss.test_ak2_frage5_mit_leckschutz"),
    # Schlusskorrektur: je Punkt M1 bis M3 ein Mutant.
    "klammer_nur_am_hostanfang": ('ADRESSE_KLAMMER = r"[A-Za-z][A-Za-z0-9+.-]*://[^\\s/?#\\[]*\\[\\S*"',
                                  'ADRESSE_KLAMMER = r"[A-Za-z][A-Za-z0-9+.-]*://(?:[^\\s<>()\\[\\]\\"\'`/?#@]*@)?\\[\\S*"',
                                  "Abschluss.test_m1_klammer_mitten_im_host"),
    "ueberschrift_ohne_einrueckung_und_schluss": ('r"^ {0,3}#{1,6}[ \\t]+(.+?)(?:[ \\t]+#+)?[ \\t]*$"',
                                                  'r"^#{1,6}[ \\t]+(.+?)[ \\t]*$"',
                                                  "Abschluss.test_m2_ueberschrift_eingerueckt_und_geschlossen"),
    "git_modus_ungeprueft": ('    if any(len(e) != 2 or e[0].split(" ", 1)[0] not in DATEIMODI for e in eintraege):',
                             "    if False:", "Abschluss.test_m3_symlink_und_submodul_in_der_git_quelle"),
    "klasse_doppelt_fehlt": ('"ausgelagert", "doppelt", "nicht_zuordenbar")', '"ausgelagert", "nicht_zuordenbar")',
                             "Abschluss.test_ak6_fuenf_klassen"),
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
                    # Ein Startfehler ist kein Beweis: Der Mutant muss uebersetzen und --help zeigen.
                    py_compile.compile(str(mutant), doraise=True)
                    hilfe = subprocess.run([sys.executable, str(mutant), "--help"], capture_output=True, text=True)
                    self.assertEqual(hilfe.returncode, 0, f"{name}: Mutant startet nicht")
                    gruen = subprocess.run([sys.executable, __file__, test], capture_output=True, text=True)
                    rot = subprocess.run([sys.executable, __file__, test], capture_output=True, text=True,
                                         env=dict(os.environ, ZAEHLEN_SKRIPT=str(mutant)))
                    self.assertEqual(gruen.returncode, 0, gruen.stderr)
                    self.assertNotEqual(rot.returncode, 0, f"{name}: Mutant blieb gruen")
                    # Fachlich rot: eine verfehlte Erwartung (FAIL), kein Fehler im Test (ERROR).
                    self.assertIn("FAIL:", rot.stderr, f"{name}: kein fachlicher Fehlschlag")
                    self.assertNotIn("ERROR:", rot.stderr, f"{name}: Fehler statt Fehlschlag")


if __name__ == "__main__":
    unittest.main(verbosity=1)
