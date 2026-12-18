#!/usr/bin/env python3
"""Tests der U1-Messwerkzeuge. Jeder Rot-Fall veraendert eine Kopie und muss rot werden.

Aufruf:  python3 untersuchungen/u1-guard-haertung/messung/test_u1.py
"""
import csv
import importlib.util
import io
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

HIER = pathlib.Path(__file__).resolve().parent
U1 = HIER.parent


def lade(name):
    spec = importlib.util.spec_from_file_location(name, HIER / f"{name}.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


auswerten = lade("auswerten")


def lauf(skript, *args, cwd=None):
    return subprocess.run([sys.executable, "-I", str(skript), *map(str, args)],
                          capture_output=True, text=True, cwd=cwd)


class Kopie:
    """Kopie von untersuchungen/u1-guard-haertung/ in einem Temp-Verzeichnis."""

    def __enter__(self):
        self.tmp = tempfile.mkdtemp()
        self.u1 = pathlib.Path(self.tmp) / "u1"
        shutil.copytree(U1, self.u1)
        return self.u1

    def __exit__(self, *a):
        shutil.rmtree(self.tmp)


def ersetze_feld(pfad, befund_id, feld, wert):
    with open(pfad, newline="", encoding="utf-8") as f:
        r = list(csv.DictReader(f))
        kopf = list(r[0].keys())
    for z in r:
        if z["befund_id"] == befund_id:
            z[feld] = wert
    with open(pfad, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=kopf, lineterminator="\n")
        w.writeheader()
        w.writerows(r)


class Kappa(unittest.TestCase):
    def test_gleich(self):
        self.assertEqual(auswerten.kappa(list("aabb"), list("aabb"))[2], 1.0)

    def test_bekannter_wert(self):
        # 20 Einheiten, po = 0,7, pe = 0,5 -> kappa = 0,4
        a = list("AAAAAAAAAABBBBBBBBBB")
        b = list("AAAAAAABBBBBBBBBBAAA")
        g, n, k = auswerten.kappa(a, b)
        self.assertEqual((g, n), (14, 20))
        self.assertAlmostEqual(k, 0.4)

    def test_alpha_bekannter_wert(self):
        # Von Hand aus der Definition gerechnet (nominal, keine fehlenden Werte):
        # 4 Einheiten, 1 Abweichung (b/c). n = 8, Werte a:4 b:3 c:1;
        # beobachtete Nicht-Uebereinstimmung 2, erwartete 2*(4*3 + 4*1 + 3*1) = 38.
        a, b = list("aabb"), list("aabc")
        self.assertAlmostEqual(auswerten.alpha_nominal(a, b), 1 - 7 * 2 / 38)
        self.assertEqual(auswerten.alpha_nominal(list("ab"), list("ab")), 1.0)

    def test_hypothesenklassen(self):
        self.assertEqual([auswerten.hyp(k) for k in ("K1", "K3", "K2", "K5", "K8")],
                         ["K1∪K3", "K1∪K3", "K2", "K4–K7", "K8"])


def kennzahlen():
    werte = {}
    for z in (U1 / "ergebnisse/auswertung.txt").read_text(encoding="utf-8").splitlines():
        if " = " in z and not z.startswith("#"):
            a, b = z.split(" = ", 1)
            werte[a] = b
    return werte


class Bericht(unittest.TestCase):
    """Jede Zahl im Bericht muss der Auswertung entsprechen (Zahlen nicht von Hand)."""

    def test_zahlen_im_bericht(self):
        k = kennzahlen()
        text = (U1 / "README.md").read_text(encoding="utf-8")
        text = re.sub(r"\s+", " ", re.sub(r"(?m)^> ?", "", text))
        de = lambda x: x.replace(".", ",")
        ph = {p: dict(zip(*[iter(k[f"phase_{p}"].split())] * 2)) for p in "ABC"}
        kurve = k["mutantenkurve"].split()
        erwartet = [
            f"{k['runden']} Review-Runden",
            f"fanden am Guard dieses Repos {k['befunde']} Befunde, darunter {k['umgehungen']} als Umgehung kodierte Reviewbefunde",
            f"in {len(k['runden_mit_positivliste'].split())} weiteren Runden {k['umgehungen_mit_positivliste']} Umgehungen",
            f"{k['runden']} Runden (A {k['runden_A']}, B {k['runden_B']}, C {k['runden_C']}), {k['befunde']} Befunde",
            f"A {k['schwere_pruefer_A']}, B {k['schwere_pruefer_B']}, C {k['schwere_pruefer_C']}",
            f"K1–K8: {k['uebereinstimmung_k1_k8']}, κ = {de(k['kappa_k1_k8'])} (Krippendorffs α = {de(k['alpha_k1_k8'])})",
            f"K4–K7 / K8: {k['uebereinstimmung_hypothesenklassen']}, κ = {de(k['kappa_hypothesenklassen'])} (α = {de(k['alpha_hypothesenklassen'])})",
            f"bei FA: {k['uebereinstimmung_fa']}, κ = {de(k['kappa_fa'])}",
            f"Von {k['abweichungen']} Abweichungen betreffen {k['abweichungen_hypothesenrelevant']} die Hypothesenklassen",
            f"{k['abgleich_wahl_zweit']}-mal die Klasse des Zweitkodierers und behielt {k['abgleich_wahl_erst']}-mal",
            f"{k['umgehungen']} als Umgehung kodierte Reviewbefunde, {k['k8_ohne_umgehung']} Befunde ohne Umgehung (K8: Nachweis und Doku), {k['fa_end']} Fehlalarme",
            f"K1∪K3 {k['umgehungen_K1∪K3']}, K2 {k['umgehungen_K2']}, K4–K7 {k['umgehungen_K4–K7']}",
            f"| {k['umgehungen_ohne_positivliste']} | {k['umgehungen_ohne_positivliste_K1∪K3']} | {k['umgehungen_ohne_positivliste_K2']} | {k['umgehungen_ohne_positivliste_K4–K7']} |",
            f"| {k['umgehungen_mit_positivliste']} | {k['umgehungen_mit_positivliste_K1∪K3']} | {k['umgehungen_mit_positivliste_K2']} | {k['umgehungen_mit_positivliste_K4–K7']} |",
            k["gegenfaelle"].replace("geprueft", "geprüft"),
            f"Phase A (Claude prüft, PR #25): {ph['A']['befunde']} Befunde, {ph['A']['umgehungen']} Umgehungen",
            f"{ph['A']['FA']} Fehlalarme. Phase B",
            f"Phase B (Codex, PR #25): {ph['B']['befunde']} Befunde, {ph['B']['umgehungen']} Umgehungen",
            f"Phase C (Codex, PR #26): {ph['C']['befunde']} Befunde, {ph['C']['umgehungen']} Umgehungen, davon K4–K7 {ph['C']['K4–K7']}",
            f"von {kurve[0].split(':')[1].split('+')[0]} im Ausgangsstand auf {kurve[-1].split(':')[1].replace('+', ' + ')}",
            f"Vor der Wahl gesehen: {k['vorschlag_vor_wahl_gesehen']}",
            f"in {k['erst_gleich_vorschlag_ungesehen']} Fällen",
            f"{k['fa_extraktion']} Fälle); maßgeblich ist FA in der Endkodierung ({k['fa_end']})",
        ]
        for phrase in erwartet:
            with self.subTest(phrase[:50]):
                self.assertIn(phrase, text)
        self.assertEqual(ph["A"]["umgehungen"], ph["A"]["K2"], "Bericht sagt: Phase A alle K2")
        self.assertEqual(ph["B"]["umgehungen"], ph["B"]["K1∪K3"], "Bericht sagt: Phase B alle K1∪K3")
        self.assertEqual(k["mutantenkurve_rueckgaenge"], "1", "Bericht sagt: faellt einmal")

    def test_a6_gegenprobe_widerlegt_die_hypothese_nicht(self):
        # Die A6-Faelle sind primaer K2; die Gegenprobe kann die K1∪K3-Hypothese nicht widerlegen.
        text = (U1 / "README.md").read_text(encoding="utf-8")
        text = re.sub(r"\s+", " ", re.sub(r"(?m)^> ?", "", text))
        for satz in re.split(r"(?<=[.:])\s+", text):
            if "A6" in satz or "Gegenprobe" in satz:
                self.assertNotIn("widerleg", satz, satz)
        with open(U1 / "ergebnisse" / "kodierung-end.csv", newline="", encoding="utf-8") as f:
            a6 = {z["befund_id"]: z["primaer"] for z in csv.DictReader(f) if z["befund_id"].startswith("A6-")}
        self.assertEqual(set(a6.values()), {"K2"}, a6)
        self.assertIn("primär K2", text)


class Endkodierung(unittest.TestCase):
    def test_abweichung_ohne_abgleich_bricht_ab(self):
        e = {"X": {"primaer": "K1", "sekundaer": "", "fa": "nein"}}
        z = {"X": {"primaer": "K2", "sekundaer": "", "fa": "nein"}}
        with self.assertRaises(SystemExit):
            auswerten.endkodierung(e, z, {})

    def test_sekundaer_aus_begruendung(self):
        e = {"X": {"primaer": "K4", "sekundaer": "", "fa": "nein"}}
        z = {"X": {"primaer": "K3", "sekundaer": "K4", "fa": "nein"}}
        a = {"X": {"end": "K4", "begruendung": "nach Prüfkette K4 vor K3 (K3 sekundär)."}}
        r = auswerten.endkodierung(e, z, a)[0]
        self.assertEqual((r["primaer"], r["sekundaer"], r["quelle"]), ("K4", "K3", "abgleich"))


class Pruefen(unittest.TestCase):
    def test_stand_im_repo_ist_gruen(self):
        r = lauf(HIER / "auswerten.py", "--pruefen")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_rot_wenn_kodierung_veraendert(self):
        # Eine Kennzahl verschiebt sich (teilen_erst), die Endkodierung bleibt rechenbar.
        with Kopie() as u1:
            ersetze_feld(u1 / "rohdaten/kodierung-erst.csv", "A1-C2", "zaehleinheit", "teilen")
            r = lauf(u1 / "messung/auswerten.py", "--pruefen")
            self.assertEqual(r.returncode, 1, r.stdout)
            self.assertIn("auswertung.txt", r.stdout)

    def test_abbruch_bei_neuer_abweichung_ohne_abgleich(self):
        with Kopie() as u1:
            ersetze_feld(u1 / "rohdaten/kodierung-erst.csv", "C5-H1", "primaer", "K8")
            r = lauf(u1 / "messung/auswerten.py", "--pruefen")
            self.assertEqual(r.returncode, 1)
            self.assertIn("Abweichung ohne Abgleich: C5-H1", r.stderr)

    def test_rot_wenn_rohdatum_ohne_pruefsumme(self):
        with Kopie() as u1:
            p = u1 / "rohdaten/kodierbuch.md"
            p.write_text(p.read_text(encoding="utf-8") + "\n", encoding="utf-8")
            r = lauf(u1 / "messung/auswerten.py", "--pruefen")
            self.assertEqual(r.returncode, 1, r.stdout)
            self.assertIn("SHA256SUMS", r.stdout)

    def test_rot_wenn_runden_zaehlung_abweicht(self):
        with Kopie() as u1:
            p = u1 / "rohdaten/runden.csv"
            t = p.read_text(encoding="utf-8").replace(",code_gelesen,0,3,1,", ",code_gelesen,0,4,1,", 1)
            p.write_text(t, encoding="utf-8")
            r = lauf(u1 / "messung/auswerten.py", "--pruefen")
            self.assertNotEqual(r.returncode, 0)


BEISPIELEXPORT = (
    "befund_id,runde,phase,primaer,sekundaer,fa,unklar,zaehleinheit,freitext,"
    "vorschlag_gesehen,primaer_vor_vorschlag,gefolgt,verwaist\n"
    "C0-B1,C0,C,K3,,nein,nein,,,vor_wahl,,nein,\n"
    "C5-M1,C5,C,K7,,nein,ja,teilen,\"zwischen K6 und K7, Freitext mit Komma\",nach_wahl,K6,ja,\n"
    "A1-C3,A1,A,K1,,ja,nein,,,nein,,,\n"
)


def ohne_spalte(text, spalte):
    zeilen = list(csv.reader(io.StringIO(text)))
    i = zeilen[0].index(spalte)
    aus = io.StringIO()
    csv.writer(aus, lineterminator="\n").writerows([z[:i] + z[i + 1:] for z in zeilen])
    return aus.getvalue()


class Uebernehmen(unittest.TestCase):
    def setUp(self):
        self.tmp = pathlib.Path(tempfile.mkdtemp())

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def export(self, text):
        p = self.tmp / "export.csv"
        p.write_bytes(text.encode("utf-8"))
        return p

    def test_beispielexport_byte_gleich(self):
        q = self.export(BEISPIELEXPORT)
        z = self.tmp / "ziel.csv"
        r = lauf(HIER / "kodierung_uebernehmen.py", q, z)
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertEqual(z.read_bytes(), q.read_bytes())

    def test_unvollstaendig_mit_schalter_rot(self):
        z = self.tmp / "ziel.csv"
        r = lauf(HIER / "kodierung_uebernehmen.py", self.export(BEISPIELEXPORT), z, "--vollstaendig")
        self.assertEqual(r.returncode, 1)
        self.assertFalse(z.exists())

    def test_fehlerhafte_exporte_rot(self):
        faelle = {
            "Klasse K9": BEISPIELEXPORT.replace("C0-B1,C0,C,K3", "C0-B1,C0,C,K9"),
            "doppelte ID": BEISPIELEXPORT + "A1-C3,A1,A,K1,,ja,nein,,,nein,,,\n",
            "unbekannte ID": BEISPIELEXPORT.replace("A1-C3,A1", "Z9-X9,A1"),
            "vorschlag_gesehen": BEISPIELEXPORT.replace(",vor_wahl,", ",vielleicht,"),
            "fa leer": BEISPIELEXPORT.replace("A1-C3,A1,A,K1,,ja", "A1-C3,A1,A,K1,,"),
            # N1: Sichtbarkeitsangaben sind Pflicht und muessen zusammenpassen.
            "ohne vorschlag_gesehen": ohne_spalte(BEISPIELEXPORT, "vorschlag_gesehen"),
            "ohne gefolgt": ohne_spalte(BEISPIELEXPORT, "gefolgt"),
            "nein mit Vorwahl und gefolgt": BEISPIELEXPORT.replace("A1-C3,A1,A,K1,,ja,nein,,,nein,,,",
                                                                   "A1-C3,A1,A,K1,,ja,nein,,,nein,K2,ja,"),
            "nein mit gefolgt": BEISPIELEXPORT.replace("A1-C3,A1,A,K1,,ja,nein,,,nein,,,",
                                                       "A1-C3,A1,A,K1,,ja,nein,,,nein,,nein,"),
            "vor_wahl mit Vorwahl": BEISPIELEXPORT.replace(",vor_wahl,,nein,", ",vor_wahl,K2,nein,"),
            "vor_wahl ohne gefolgt": BEISPIELEXPORT.replace(",vor_wahl,,nein,", ",vor_wahl,,,"),
            "nach_wahl ohne Vorwahl": BEISPIELEXPORT.replace(",nach_wahl,K6,ja,", ",nach_wahl,,ja,"),
            # N1 Fixrunde 2: CSV-Struktur. Doppelter Kopf liess DictReader den letzten Wert nehmen.
            # Die letzte Spalte wiederholt vorschlag_gesehen; A1-C3 hat zuerst vor_wahl, zuletzt nein.
            "Spalte doppelt": BEISPIELEXPORT.replace(",gefolgt,verwaist\n", ",gefolgt,vorschlag_gesehen\n")
                                            .replace(",vor_wahl,,nein,\n", ",vor_wahl,,nein,vor_wahl\n")
                                            .replace(",nach_wahl,K6,ja,\n", ",nach_wahl,K6,ja,nach_wahl\n")
                                            .replace(",nein,,,nein,,,\n", ",nein,,,vor_wahl,,,nein\n"),
            "Zeile abgeschnitten": BEISPIELEXPORT.replace("A1-C3,A1,A,K1,,ja,nein,,,nein,,,",
                                                          "A1-C3,A1,A,K1,,ja,nein,,,nein"),
            "Zeile mit Zusatzzellen": BEISPIELEXPORT.replace("A1-C3,A1,A,K1,,ja,nein,,,nein,,,",
                                                             "A1-C3,A1,A,K1,,ja,nein,,,nein,,,,x"),
        }
        for name, text in faelle.items():
            with self.subTest(name):
                z = self.tmp / "ziel.csv"
                r = lauf(HIER / "kodierung_uebernehmen.py", self.export(text), z)
                self.assertEqual(r.returncode, 1, r.stdout)
                self.assertFalse(z.exists())


class T3(unittest.TestCase):
    def test_stand_ohne_treffer(self):
        r = lauf(HIER / "t3_pruefen.py")
        self.assertEqual(r.returncode, 0, r.stdout)

    def test_rot_bei_internen_spuren(self):
        # Die Proben werden zur Laufzeit zusammengesetzt, damit diese Datei selbst sauber bleibt.
        proben = ["/Us" + "ers/jemand/x", "2612" + "13_AB-CD_thema.md", "a" * 32,
                  "su" + "do -n -u x", "Lib" + "rary/Logs/x"]
        for probe in proben:
            with self.subTest(probe[:12]), Kopie() as u1:
                (u1 / "rohdaten/notiz.md").write_text(f"Text {probe} Ende\n", encoding="utf-8")
                r = lauf(u1 / "messung/t3_pruefen.py", u1)
                self.assertEqual(r.returncode, 1, r.stdout)

    def test_rot_bei_varianten(self):
        # M3: Gross-/Kleinschreibung, URL-Kodierung, grosses Hex, allgemeine Logpfade.
        proben = {
            "Benutzerpfad klein": "/us" + "ers/jemand/x",
            "Benutzerpfad kodiert": "%2F" + "Users%2Fjemand%2Fx",
            "Benutzerpfad doppelt kodiert": "%252F" + "users%252Fjemand%252Fx",
            "Uebergabedatei klein": "2612" + "13_ab-cd_thema.md",
            "Lauf-ID grosses Hex": "261213-101010-lauf-x-" + "ABCDEF12",
            "Logpfad": "/var/" + "log/app.log",
            # Fixrunde 2: HTML-Entities, Windows-, JSON-escaped und Backslash-Pfade; Logpfad ohne /.
            "Benutzerpfad HTML numerisch": "&#47;Us" + "ers&#47;jemand&#47;x",
            "Benutzerpfad HTML benannt": "&sol;Us" + "ers&sol;jemand&sol;x",
            "Benutzerpfad Windows": "C:\\Us" + "ers\\jemand\\x",
            "Benutzerpfad JSON-escaped": "\\/Us" + "ers\\/jemand\\/x",
            "Rueckgabepfad Backslash": "rueck" + "gabe\\datei.txt",
            "Logpfad ohne Schraegstrich": "/var/" + "log",
        }
        for name, probe in proben.items():
            with self.subTest(name), Kopie() as u1:
                (u1 / "rohdaten/notiz.md").write_text(f"Text {probe} Ende\n", encoding="utf-8")
                r = lauf(u1 / "messung/t3_pruefen.py", u1)
                self.assertEqual(r.returncode, 1, r.stdout)

    def test_oeffentliche_links_kein_logpfad(self):
        # Logpfad ist konservativ, aber http(s)-Links (auch JSON-escaped) sind ausgenommen.
        # Zur Laufzeit zusammengesetzt, damit die Rotprobe gegen die Vorfassung nicht an dieser
        # Datei selbst rot wird (die Vorfassung traf jeden Link mit dem Segment logs).
        for probe in ("https://example.org/docs/" + "logs/setup",
                      "https:\\/\\/example.org\\/docs\\/" + "logs\\/setup"):
            with self.subTest(probe), Kopie() as u1:
                (u1 / "rohdaten/notiz.md").write_text(f"Text {probe} Ende\n", encoding="utf-8")
                r = lauf(u1 / "messung/t3_pruefen.py", u1)
                self.assertEqual(r.returncode, 0, r.stdout)

    def test_logpfad_hinter_link(self):
        # Fixrunde 3: Der Link endet an einer Linkgrenze; ein lokaler Logpfad danach bleibt sichtbar.
        log = "/var/" + "log/app.log"
        link = "https://example.org"
        proben = {
            "Markdown-Link, Code": f"[Doku]({link})`{log}`",
            "HTML-Attribut": f'<a href="{link}">{log}</a>',
            "CSV": f'"{link}","{log}"',
            "file-URL": f"[Doku]({link})file://{log}",
        }
        t3 = lade("t3_pruefen")
        for name, probe in proben.items():
            with self.subTest(name):
                self.assertEqual(t3.klassen(probe), ["Logpfad"])

    def test_relative_logpfade_nicht_erfasst(self):
        # Reichweite laut Doku: nur absolute Pfade.
        t3 = lade("t3_pruefen")
        for probe in ("var/" + "log/x", "./" + "logs/x", "../" + "log"):
            with self.subTest(probe):
                self.assertNotIn("Logpfad", t3.klassen(probe))

    def test_rot_bei_dateiname(self):
        with Kopie() as u1:
            (u1 / "rohdaten" / ("2612" + "13_AB-CD_thema.bin")).write_bytes(b"x")
            r = lauf(u1 / "messung/t3_pruefen.py", u1)
            self.assertEqual(r.returncode, 1, r.stdout)
            self.assertIn("Dateiname", r.stdout)

    def test_genannter_fehlender_pfad_ist_exit_2(self):
        # Fail-closed: Ein ausdruecklich genannter Pfad, den es nicht gibt, ist keine leere
        # Pruefung, sondern Exit 2 (so ruft der CI-Job „Praxisfaelle“ T3 mit praxisfaelle auf).
        with tempfile.TemporaryDirectory() as tmp:
            repo = pathlib.Path(tmp)
            shutil.copytree(U1, repo / "untersuchungen" / U1.name)
            skript = repo / "untersuchungen" / U1.name / "messung/t3_pruefen.py"
            r = lauf(skript, repo / "praxisfaelle")
            self.assertEqual(r.returncode, 2, r.stdout)
            self.assertIn("Pfad fehlt", r.stdout)
            (repo / "praxisfaelle").mkdir()
            self.assertEqual(lauf(skript, repo / "praxisfaelle").returncode, 0)

    def test_standardumfang_schliesst_changelog_ein(self):
        # Ohne Argumente prueft T3 untersuchungen/ und changelog.d/ der Repo-Wurzel.
        with tempfile.TemporaryDirectory() as tmp:
            repo = pathlib.Path(tmp)
            shutil.copytree(U1, repo / "untersuchungen" / U1.name)
            (repo / "changelog.d").mkdir()
            frag = repo / "changelog.d" / "fragment.md"
            frag.write_text("- sauber\n", encoding="utf-8")
            skript = repo / "untersuchungen" / U1.name / "messung/t3_pruefen.py"
            self.assertEqual(lauf(skript).returncode, 0)
            frag.write_text("- Lauf unter " + "/Us" + "ers/jemand/x\n", encoding="utf-8")
            r = lauf(skript)
            self.assertEqual(r.returncode, 1, r.stdout)
            self.assertIn("changelog.d/fragment.md:1", r.stdout)



GEGENFAELLE = HIER / "gegenfaelle.sh"
KONTROLLE = "KONTROLLE\tgit -C ../ziel add .env\tHEAD:2\n"


class Gegenfaelle(unittest.TestCase):
    """M1/M2: Ein Gegenfall zaehlt nur mit belegter Wirkung, und die Vorrichtung ist isoliert.
    Stand HEAD, damit die Tests ohne die historischen Commits laufen."""

    def setUp(self):
        self.tmp = pathlib.Path(tempfile.mkdtemp())

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def faelle(self, text):
        p = self.tmp / "faelle.tsv"
        p.write_text("id\tbefehl\tstaende\n" + text, encoding="utf-8")
        return p

    def lauf(self, *args, env=None):
        umgebung = dict(os.environ)
        umgebung.update(env or {})
        return subprocess.run(["bash", str(GEGENFAELLE), *map(str, args)], capture_output=True,
                              text=True, env=umgebung, timeout=120)

    def test_kontrolle_gruen(self):
        r = self.lauf(self.faelle(KONTROLLE), "--mindestens", "1")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("ok\tKONTROLLE\t@HEAD", r.stdout)

    def test_rot_wenn_echtes_git_add_scheitert(self):
        # Der Guard trifft sein Soll (Exit 2), aber das echte git add scheitert (Pfad fehlt):
        # ohne Wirkung kein ok.
        r = self.lauf(self.faelle("FEHLT\tgit -C ../ziel add fehlt.env\tHEAD:2\n"), "--mindestens", "1")
        self.assertNotEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("ABWEICHUNG\tFEHLT", r.stdout)

    def test_rot_wenn_befehl_scheitert_obwohl_gestagt(self):
        r = self.lauf(self.faelle("SCHEITERT\tgit -C ../ziel add .env && false\tHEAD:2\n"), "--mindestens", "1")
        self.assertNotEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_rot_wenn_falldatei_fehlt_oder_leer(self):
        for name, pfad in (("fehlt", self.tmp / "gibt-es-nicht.tsv"), ("leer", self.faelle(""))):
            with self.subTest(name):
                r = self.lauf(pfad)
                self.assertNotEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_rot_wenn_weniger_als_mindestzahl(self):
        r = self.lauf(self.faelle(KONTROLLE))  # Standard: mindestens 3
        self.assertNotEqual(r.returncode, 0, r.stdout + r.stderr)

    def _git(self, *args, cwd):
        r = subprocess.run(["git", *args], cwd=cwd, capture_output=True, text=True,
                           env=dict(os.environ, GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1"))
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_fremder_index_bleibt_unveraendert(self):
        fremd = self.tmp / "fremd"
        fremd.mkdir()
        self._git("init", "-q", cwd=fremd)
        (fremd / "a").write_text("a\n")
        self._git("add", "a", cwd=fremd)
        index = fremd / ".git" / "index"
        vorher = index.read_bytes()
        r = self.lauf(self.faelle(KONTROLLE), "--mindestens", "1", env={"GIT_INDEX_FILE": str(index)})
        self.assertEqual(index.read_bytes(), vorher, "fremder Index veraendert")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_globaler_hook_laeuft_nicht(self):
        hooks = self.tmp / "hooks"
        hooks.mkdir()
        marke = self.tmp / "hook-lief"
        for name in ("pre-commit", "commit-msg", "post-commit"):
            h = hooks / name
            h.write_text(f"#!/bin/sh\necho {name} >> '{marke}'\n")
            h.chmod(0o755)
        home = self.tmp / "home"
        home.mkdir()
        konfig = home / ".gitconfig"
        konfig.write_text(f"[core]\n\thooksPath = {hooks}\n")
        for name, env in (("HOME", {"HOME": str(home)}), ("GIT_CONFIG_GLOBAL", {"GIT_CONFIG_GLOBAL": str(konfig)})):
            with self.subTest(name):
                r = self.lauf(self.faelle(KONTROLLE), "--mindestens", "1", env=env)
                self.assertFalse(marke.exists(), marke.read_text() if marke.exists() else "")
                self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_mktemp_fehler_bricht_ohne_rm_ab(self):
        attrappe = self.tmp / "bin"
        attrappe.mkdir()
        rm_log = self.tmp / "rm-aufrufe"
        (attrappe / "mktemp").write_text("#!/bin/sh\nexit 1\n")
        (attrappe / "rm").write_text(f"#!/bin/sh\necho \"$*\" >> '{rm_log}'\nexit 0\n")
        for f in attrappe.iterdir():
            f.chmod(0o755)
        r = self.lauf(self.faelle(KONTROLLE), "--mindestens", "1",
                      env={"PATH": f"{attrappe}:{os.environ['PATH']}"})
        self.assertNotEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertFalse(rm_log.exists(), rm_log.read_text() if rm_log.exists() else "")

if __name__ == "__main__":
    unittest.main(verbosity=2)
