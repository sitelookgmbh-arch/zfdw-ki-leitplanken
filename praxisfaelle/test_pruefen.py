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
PF25 = "praxisfaelle/pf-25-muster-messen-nicht-das-verhalten/README.md"
PF25_ZAHLEN = "praxisfaelle/pf-25-muster-messen-nicht-das-verhalten/zahlen.txt"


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

    def ersetze_re(self, datei, muster, neu):
        p = self.repo / datei
        text, n = re.subn(muster, neu, p.read_text(encoding="utf-8"), count=1, flags=re.S | re.M)
        self.assertEqual(n, 1, f"Vorbedingung: /{muster}/ in {datei}")
        p.write_text(text, encoding="utf-8")

    def fehler(self):
        return pruefen.pruefe(self.repo)

    def meldet(self, *teile):
        f = self.fehler()
        self.assertTrue(any(all(t in x for t in teile) for x in f), f"erwartet {teile}, gemeldet {f}")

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

    # --- Codex-Befunde zu #36 (Fixrunde 2): jede Luecke ein eigener Rot-Test ---

    # F3: unvollstaendige Pflichtbestandteile
    def test_entscheider_ohne_inhalt(self):
        self.ersetze_re(PF05, r"^> \*\*Für Entscheider:\*\*.*?\n(?=\n)", "> **Für Entscheider:**\n")
        self.meldet("Entscheider-Block ohne Inhalt")

    def test_abschnitt_ohne_text(self):
        self.ersetze_re(PF05, r"^## Lage\n.*?\n(?=\n## Fehlannahme)", "## Lage\n")
        self.meldet("„## Lage“ ist leer")

    def test_rot_beweis_leerer_bash_block(self):
        self.ersetze_re(PF05, r"```bash\n.*?\n```", "```bash\n```")
        self.meldet("Rot-Beweis ohne Befehl")

    def test_rot_beweis_nur_kommentar(self):
        self.ersetze_re(PF05, r"```bash\n.*?\n```", "```bash\n# kommt noch\n```")
        self.meldet("Rot-Beweis ohne Befehl")

    def test_pflichtfeld_nur_im_html_kommentar(self):
        self.aendere(PF05, "| Stand | 16.12.2026 |\n", "<!--\n| Stand | 16.12.2026 |\n-->\n")
        self.meldet("Stand", "fehlt oder leer")

    def test_pflichtfeld_wert_nur_html_kommentar(self):
        self.aendere(PF05, "| Stand | 16.12.2026 |", "| Stand | <!-- 16.12.2026 --> |")
        self.meldet("Stand", "fehlt oder leer")

    def test_html_kommentar_nicht_geschlossen(self):
        self.aendere(PF05, "## Grenzen\n", "## Grenzen\n<!-- offen\n")
        self.meldet("HTML-Kommentar nicht geschlossen")

    def test_doppeltes_feld_leer_dann_gefuellt(self):
        self.aendere(PF05, "| Stand | 16.12.2026 |", "| Stand |  |\n| Stand | 16.12.2026 |")
        self.meldet("Stand", "doppelt")

    def test_doppeltes_feld_gefuellt_dann_leer(self):
        self.aendere(PF05, "| Stand | 16.12.2026 |", "| Stand | 16.12.2026 |\n| Stand | 17.12.2026 |")
        self.meldet("Stand", "doppelt")

    # F4: interne Felder in jeder Schreibweise
    def test_internes_feld_schreibweisen(self):
        for zeile in ("| status | offen |", "| HERKUNFT | intern |", "| freigabe | ja |",
                      "| **Status** | offen |", "| Status:  | offen |", "| _Herkunft_ | intern |"):
            with self.subTest(zeile=zeile):
                self.aendere(PF05, "| Fall-ID | PF-05 |", f"| Fall-ID | PF-05 |\n{zeile}")
                self.meldet("internes Feld")
                self.aendere(PF05, f"| Fall-ID | PF-05 |\n{zeile}", "| Fall-ID | PF-05 |")

    def test_internes_feld_als_textzeile(self):
        self.aendere(PF05, "## Grenzen\n", "## Grenzen\n**Status:** abgesichert\n")
        self.meldet("internes Feld")

    def test_internes_feld_textzeile_mit_auszeichnung(self):
        # Codex-Delta F4-Rest (#36): Backticks, Zitat-Präfix und Kombinationen vor dem Feldnamen.
        for zeile in ("`Status`: offen", "> **Status:** offen", "> - _**`Herkunft`**_: intern",
                      "* `Freigabe` : ja", ">`status`:offen"):
            with self.subTest(zeile=zeile):
                self.aendere(PF05, "## Grenzen\n", f"## Grenzen\n{zeile}\n")
                self.meldet("internes Feld")
                self.aendere(PF05, f"## Grenzen\n{zeile}\n", "## Grenzen\n")

    def test_abschnitt_nur_mit_tabelle_ist_nicht_leer(self):
        # Codex-Delta N1 (#36): Eine Tabelle ist Inhalt des Abschnitts, in dem sie steht.
        self.ersetze_re(PF05, r"^## Lage\n.*?\n(?=\n## Fehlannahme)",
                        "## Lage\n| Rolle | Änderung |\n|---|---|\n| Coding-Agent | Beschreibung |")
        self.assertEqual(self.fehler(), [])

    def test_abschnitt_nur_mit_leerer_tabelle_ist_leer(self):
        self.ersetze_re(PF05, r"^## Lage\n.*?\n(?=\n## Fehlannahme)", "## Lage\n|  |  |\n|---|---|")
        self.meldet("„## Lage“ ist leer")

    # F5: Zahlenabgleich darf nicht still entfallen
    def test_quelle_ohne_backticks(self):
        self.aendere(PF01, "| Review-Runden | 18 | `auswertung.txt: runden` |",
                     "| Review-Runden | 999 | auswertung.txt: runden |")
        self.meldet("Review-Runden", "Quelle nicht auswertbar")

    def test_tabellenkopf_kleingeschrieben(self):
        self.aendere(PF01, "| Zahl | Wert | Quelle |", "| Zahl | Wert | quelle |")
        self.aendere(PF01, "| Review-Runden | 18 |", "| Review-Runden | 999 |")
        self.meldet("Review-Runden", "Fallkarte 999")

    def test_tabellenkopf_hervorgehoben(self):
        self.aendere(PF01, "| Zahl | Wert | Quelle |", "| **Zahl** | **Wert** | **Quelle** |")
        self.aendere(PF01, "| Review-Runden | 18 |", "| Review-Runden | 999 |")
        self.meldet("Review-Runden", "Fallkarte 999")

    def test_leere_quelle_setzt_abgleich_nicht_aus(self):
        self.aendere(PF01, "| Review-Runden | 18 | `auswertung.txt: runden` |", "| Review-Runden | 18 |  |")
        self.aendere(PF01, "| Befunde | 72 |", "| Befunde | 999 |")
        self.meldet("Review-Runden", "Quelle nicht auswertbar")
        self.meldet("Befunde", "Fallkarte 999")

    def test_zeile_mit_falscher_zellzahl(self):
        self.aendere(PF01, "| Befunde | 72 | `auswertung.txt: befunde` |", "| Befunde | 999 |")
        self.meldet("Befunde", "Zellen")

    def test_zahlentabelle_ohne_wertspalte(self):
        self.aendere(PF01, "| Zahl | Wert | Quelle |", "| Zahl | Betrag | Quelle |")
        self.meldet("ohne Spalte „Wert“")


    # Quellen im Fallordner (`./<name>.txt: schluessel`), Beispiel PF-25.
    def test_jede_zahl_von_pf25_wird_abgeglichen(self):
        text = (self.repo / PF25).read_text(encoding="utf-8")
        zeilen = re.findall(r"^\| ([^|]+) \| ([\d,]+) \| `\./zahlen\.txt: [^`]+` \|$", text, re.M)
        self.assertGreaterEqual(len(zeilen), 30, "Zahlen mit Quelle im Fallordner in PF-25")
        for bezeichnung, wert in zeilen:
            with self.subTest(zahl=bezeichnung):
                alt = f"| {bezeichnung} | {wert} |"
                neu = f"| {bezeichnung} | {wert}1 |"
                self.aendere(PF25, alt, neu, anzahl=text.count(alt))
                self.assertTrue(any(bezeichnung in f and "Quelle" in f for f in self.fehler()))
                self.aendere(PF25, neu, alt, anzahl=text.count(alt))

    def test_fallquelle_aendert_sich(self):
        self.aendere(PF25_ZAHLEN, "kappa_muster_verhalten = 0.13", "kappa_muster_verhalten = 0.31")
        self.meldet("κ Musterurteil", "Fallkarte 0,13", "Quelle 0.31")

    def test_fallquelle_schluessel_fehlt(self):
        self.aendere(PF25, "`./zahlen.txt: antworten`", "`./zahlen.txt: gibtsnicht`")
        self.meldet("Antworten im Lauf", "Schlüssel fehlt")

    def test_fallquelle_datei_fehlt(self):
        self.aendere(PF25, "`./zahlen.txt: antworten`", "`./fehlt.txt: antworten`")
        self.meldet("Antworten im Lauf", "Quelldatei fehlt")

    def test_fallquelle_nur_im_eigenen_ordner(self):
        for angabe in ("./../zahlen.txt", "./unter/zahlen.txt", "./Zahlen.TXT", "./zahlen.json"):
            with self.subTest(angabe=angabe):
                self.aendere(PF25, "`./zahlen.txt: antworten`", f"`{angabe}: antworten`")
                self.meldet("Antworten im Lauf", "nicht zulässig")
                self.aendere(PF25, f"`{angabe}: antworten`", "`./zahlen.txt: antworten`")

    def test_fallquelle_dezimalkomma_genau(self):
        self.aendere(PF25, "| κ Musterurteil zu Verhaltensurteil | 0,13 |",
                     "| κ Musterurteil zu Verhaltensurteil | 0,130 |")
        self.meldet("κ Musterurteil", "Fallkarte 0,130")

    # Codex-Probe P06: Symlink im Fallordner auf eine Datei ausserhalb (gleicher Inhalt).
    def test_fallquelle_symlink_nach_aussen_abgelehnt(self):
        quelle = self.repo / PF25_ZAHLEN
        draussen = self.repo / "draussen.txt"
        draussen.write_text(quelle.read_text(encoding="utf-8"), encoding="utf-8")
        quelle.unlink()
        quelle.symlink_to(draussen)
        self.meldet("Antworten im Lauf", "Symlink")

    def test_fallquelle_symlink_im_ordner_abgelehnt(self):
        quelle = self.repo / PF25_ZAHLEN
        echt = quelle.with_name("echt.txt")
        quelle.rename(echt)
        quelle.symlink_to(echt.name)
        self.meldet("Antworten im Lauf", "Symlink")

    # Codex-Proben P13 und P26 sowie gleicher Wert: doppelter Schluessel ist ein Fehler.
    def test_fallquelle_doppelter_schluessel_widerspruch_zuerst(self):
        self.aendere(PF25_ZAHLEN, "antworten = 180\n", "antworten = 999\nantworten = 180\n")
        self.meldet("Schlüssel doppelt", "antworten")

    def test_fallquelle_doppelter_schluessel_widerspruch_danach(self):
        self.aendere(PF25_ZAHLEN, "antworten = 180\n", "antworten = 180\nantworten = 999\n")
        self.meldet("Schlüssel doppelt", "antworten")

    def test_fallquelle_doppelter_schluessel_gleicher_wert(self):
        self.aendere(PF25_ZAHLEN, "antworten = 180\n", "antworten = 180\nantworten = 180\n")
        self.meldet("Schlüssel doppelt", "antworten")

    def test_u1_quelle_doppelter_schluessel_unveraendert(self):
        # U1-Quellen behalten ihr Verhalten (der letzte Wert gewinnt); dieser PR aendert U1 nicht.
        self.aendere(pruefen.ERGEBNISSE / "auswertung.txt", "runden = 18\n", "runden = 99\nrunden = 18\n")
        self.assertEqual(self.fehler(), [])

if __name__ == "__main__":
    unittest.main(verbosity=2)
