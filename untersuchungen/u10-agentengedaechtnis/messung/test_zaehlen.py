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
import shutil
import stat
import subprocess
import sys
import tempfile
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
                    gruen = subprocess.run([sys.executable, __file__, test], capture_output=True, text=True)
                    rot = subprocess.run([sys.executable, __file__, test], capture_output=True, text=True,
                                         env=dict(os.environ, ZAEHLEN_SKRIPT=str(mutant)))
                    self.assertEqual(gruen.returncode, 0, gruen.stderr)
                    self.assertNotEqual(rot.returncode, 0, f"{name}: Mutant blieb gruen")


if __name__ == "__main__":
    unittest.main(verbosity=1)
