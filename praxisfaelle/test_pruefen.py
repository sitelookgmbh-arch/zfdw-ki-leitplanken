#!/usr/bin/env python3
"""Rot-Beweis fuer praxisfaelle/pruefen.py: jede Regel schlaegt auf eine kaputte Kopie an.

Arbeitet auf einer Kopie von praxisfaelle/ und den Ergebnisdateien von U1 in einem Temp-Ordner;
das Repo bleibt unveraendert. Aufruf:  python3 praxisfaelle/test_pruefen.py
"""
import pathlib
import re
import shutil
import sys
import tempfile
import unittest

HIER = pathlib.Path(__file__).resolve().parent
REPO = HIER.parent
sys.path.insert(0, str(HIER))
import pruefen  # noqa: E402

PF01 = "praxisfaelle/pf-01-sperre-nach-wortlaut/README.md"
PF05 = "praxisfaelle/pf-05-seite-verspricht-mehr-als-repo/README.md"


class Kopie(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.repo = pathlib.Path(self.tmp.name)
        shutil.copytree(REPO / "praxisfaelle", self.repo / "praxisfaelle",
                        ignore=shutil.ignore_patterns("__pycache__"))
        shutil.copytree(REPO / pruefen.ERGEBNISSE, self.repo / pruefen.ERGEBNISSE)

    def tearDown(self):
        self.tmp.cleanup()

    def aendere(self, datei, alt, neu, anzahl=1):
        p = self.repo / datei
        text = p.read_text(encoding="utf-8")
        self.assertEqual(text.count(alt), anzahl, f"Vorbedingung: {alt!r} in {datei}")
        p.write_text(text.replace(alt, neu), encoding="utf-8")

    def fehler(self):
        return pruefen.pruefe(self.repo)

    def test_kopie_ist_gruen(self):
        self.assertEqual(self.fehler(), [])

    def test_jede_zahl_von_pf01_wird_abgeglichen(self):
        text = (self.repo / PF01).read_text(encoding="utf-8")
        zeilen = re.findall(r"^\| ([^|]+) \| (\d+) \| `[^`]+` \|$", text, re.M)
        self.assertEqual(len(zeilen), 10, "zehn Zahlen mit Quelle in PF-01")
        for bezeichnung, wert in zeilen:
            with self.subTest(zahl=bezeichnung):
                alt = f"| {bezeichnung} | {wert} |"
                self.aendere(PF01, alt, f"| {bezeichnung} | {int(wert) + 1} |")
                self.assertTrue(any(bezeichnung in f and "Quelle" in f for f in self.fehler()))
                self.aendere(PF01, f"| {bezeichnung} | {int(wert) + 1} |", alt)

    def test_quelle_aendert_sich(self):
        self.aendere(pruefen.ERGEBNISSE / "auswertung.txt", "runden = 18", "runden = 19")
        self.assertTrue(any("Review-Runden" in f for f in self.fehler()))

    def test_unbekannte_quelle(self):
        self.aendere(PF01, "`auswertung.txt: befunde`", "`auswertung.txt: gibtsnicht`")
        self.assertTrue(any("Schlüssel fehlt" in f for f in self.fehler()))

    def test_pflichtfeld_fehlt(self):
        self.aendere(PF05, "| Verfallsdatum |", "| Ablauf |")
        self.assertTrue(any("Verfallsdatum" in f for f in self.fehler()))

    def test_abschnitt_fehlt(self):
        self.aendere(PF05, "## Wie gefunden", "## Herkunft des Falls")
        self.assertTrue(any("Wie gefunden" in f for f in self.fehler()))

    def test_internes_feld(self):
        self.aendere(PF05, "| Fall-ID | PF-05 |", "| Fall-ID | PF-05 |\n| Status | abgesichert |")
        self.assertTrue(any("internes Feld" in f for f in self.fehler()))

    def test_rot_beweis_ohne_befehl(self):
        self.aendere(PF05, "```bash\npraxisfaelle/", "```text\npraxisfaelle/")
        self.assertTrue(any("ohne Befehl" in f for f in self.fehler()))

    def test_fall_id_passt_nicht(self):
        self.aendere(PF05, "| Fall-ID | PF-05 |", "| Fall-ID | PF-06 |")
        self.assertTrue(any("Fall-ID passt nicht" in f for f in self.fehler()))

    def test_fehlt_in_uebersicht(self):
        self.aendere("praxisfaelle/README.md", "(pf-05-seite-verspricht-mehr-als-repo/README.md)", "()")
        self.assertTrue(any("fehlt in praxisfaelle/README.md" in f for f in self.fehler()))

    def test_absolute_woerter(self):
        for wort in ("nie", "Immer", "sicher", "beweist", "garantiert", "konform", "zertifiziert", "erfüllt"):
            with self.subTest(wort=wort):
                self.aendere(PF05, "## Grenzen\n", f"## Grenzen\nDas ist {wort}.\n")
                self.assertTrue(any("absolutes Wort" in f for f in self.fehler()))
                self.aendere(PF05, f"## Grenzen\nDas ist {wort}.\n", "## Grenzen\n")

    def test_woerter_in_zitat_code_und_zusammensetzung_erlaubt(self):
        self.aendere(PF05, "## Grenzen\n",
                     "## Grenzen\nSie schrieben „nie“, `immer` und Sicherheitsregel, unsicher.\n")
        self.assertEqual(self.fehler(), [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
