#!/usr/bin/env python3
"""U1 auswerten: rechnet die Zahlen des Berichts aus den Rohdaten.

Sieben Kennzahlen (Mutantenkurve, ihre Rueckgaenge, Gegenfaelle) uebernimmt es aus den
gespeicherten Messergebnissen in ergebnisse/, nicht aus den Rohdaten.

Liest rohdaten/*.csv und die Ausgaben der Messskripte in ergebnisse/ und schreibt:
  ergebnisse/kodierung-end.csv   Endkodierung, erzeugt aus Erst-, Zweitkodierung und Abgleich
  ergebnisse/auswertung.txt      alle Kennzahlen als `schluessel = wert`, danach Tabellen

Aufruf (aus beliebigem Verzeichnis):
  python3 auswerten.py              schreibt beide Dateien
  python3 auswerten.py --pruefen    schreibt nichts; Exit 1, wenn eine der beiden Dateien
                                    oder messung/SHA256SUMS nicht zum Stand der Rohdaten passt
  python3 auswerten.py --pruefsummen  schreibt messung/SHA256SUMS neu

Deterministisch: keine Zufallszahlen, keine Uhrzeit, sortierte Ausgaben. Nur Standardbibliothek.
"""
import csv
import hashlib
import io
import json
import pathlib
import re
import sys
from collections import Counter

HIER = pathlib.Path(__file__).resolve().parent
U1 = HIER.parent
ROH = U1 / "rohdaten"
ERG = U1 / "ergebnisse"
KLASSEN = [f"K{i}" for i in range(1, 9)]
HYP = ["K1∪K3", "K2", "K4–K7", "K8"]


def hyp(k):
    """Hypothesenklasse: K1∪K3 (Form nicht gekannt) / K2 / K4–K7 / K8."""
    return {"K1": "K1∪K3", "K3": "K1∪K3", "K2": "K2", "K8": "K8"}.get(k, "K4–K7")


def lies(name):
    with open(ROH / name, newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def kappa(a, b):
    """Cohen's kappa fuer zwei gleich lange Listen. Gibt (Uebereinstimmungen, n, kappa)."""
    n = len(a)
    gleich = sum(x == y for x, y in zip(a, b))
    po = gleich / n
    ca, cb = Counter(a), Counter(b)
    pe = sum(ca[k] * cb[k] for k in set(a) | set(b)) / (n * n)
    k = 1.0 if pe == 1 else (po - pe) / (1 - pe)
    return gleich, n, k


def alpha_nominal(a, b):
    """Krippendorffs alpha, nominal, zwei Kodierer, keine fehlenden Werte.
    alpha = 1 - (n - 1) * D_o / D_e ueber die Koinzidenzmatrix (n = 2 * Einheiten)."""
    n = 2 * len(a)
    werte = Counter(a) + Counter(b)
    beob = sum(2 for x, y in zip(a, b) if x != y)          # o_ck + o_kc je Einheit
    erw = sum(werte[c] * werte[k] for c in werte for k in werte if c != k)
    return 1.0 if erw == 0 else 1 - (n - 1) * beob / erw


def endkodierung(erst, zweit, abgleich):
    """Regel wie im Abgleich festgelegt: Uebereinstimmung -> Klasse der Erstkodierung.
    Abweichung -> Entscheidung im Abgleich. Sekundaer: eine in der Begruendung genannte
    `Kx sekundaer` gilt; sonst die Sekundaerklasse des Kodierers, dessen Primaerklasse gewaehlt
    wurde; nie gleich der Primaerklasse. FA stammt aus der Erstkodierung (beide stimmen ueberein,
    siehe fa_kappa)."""
    aus = []
    for i in sorted(erst):
        e, z = erst[i], zweit[i]
        r = {"befund_id": i, "primaer": e["primaer"], "sekundaer": e["sekundaer"], "fa": e["fa"],
             "quelle": "uebereinstimmend" if e["primaer"] == z["primaer"] else ""}
        if i in abgleich:
            w = abgleich[i]["end"]
            sek = z["sekundaer"] if (w == z["primaer"] and w != e["primaer"]) else e["sekundaer"]
            s = re.findall(r"\b(K\d)(?:/K\d)? sekundär", abgleich[i]["begruendung"])
            if s:
                sek = s[0]
            if sek == w:
                sek = ""
            r.update(primaer=w, sekundaer=sek, quelle="abgleich")
        elif e["primaer"] != z["primaer"]:
            raise SystemExit(f"Abweichung ohne Abgleich: {i}")
        aus.append(r)
    return aus


def csv_text(zeilen, felder):
    puffer = io.StringIO()
    w = csv.DictWriter(puffer, fieldnames=felder, lineterminator="\n")
    w.writeheader()
    w.writerows(zeilen)
    return puffer.getvalue()


def rechnen():
    befunde = lies("befunde.csv")
    runden = lies("runden.csv")
    ids = sorted(b["befund_id"] for b in befunde)
    erst = {z["befund_id"]: z for z in lies("kodierung-erst.csv")}
    reihenfolge = json.loads((ROH / "kodierung-zweit-reihenfolge.json").read_text(encoding="utf-8"))
    zweit = {}
    for n in (1, 2, 3):
        teil = lies(f"kodierung-zweit-chatgpt-teil{n}.csv")
        if [z["befund_id"] for z in teil] != reihenfolge[n - 1]:
            raise SystemExit(f"Zweitkodierung Teil {n}: Reihenfolge weicht vom Paket ab")
        zweit.update({z["befund_id"]: z for z in teil})
    abgleich = {z["befund_id"]: z for z in lies("abgleich.csv")}
    vorschlag = {z["befund_id"]: z for z in lies("vorschlaege-llm.csv")}
    for name, d in (("Erstkodierung", erst), ("Zweitkodierung", zweit), ("Vorschlaege", vorschlag)):
        if sorted(d) != ids:
            raise SystemExit(f"{name}: Befund-IDs passen nicht zu befunde.csv")

    end = endkodierung(erst, zweit, abgleich)
    endd = {z["befund_id"]: z for z in end}
    phase = {b["befund_id"]: b["phase"] for b in befunde}
    runde_von = {b["befund_id"]: b["runde"] for b in befunde}
    rmeta = {r["runde"]: r for r in runden}

    k = {}  # schluessel -> wert, in Ausgabereihenfolge
    # --- Material
    k["runden"] = len(runden)
    for ph in "ABC":
        k[f"runden_{ph}"] = sum(r["phase"] == ph for r in runden)
    k["befunde"] = len(befunde)
    for ph in "ABC":
        c = Counter(b["schwere_pruefer"] for b in befunde if b["phase"] == ph)
        k[f"schwere_pruefer_{ph}"] = f"{c['hoch']}/{c['mittel']}/{c['niedrig']}"
    # runden.csv muss dieselben Zaehlungen tragen
    for r in runden:
        c = Counter(b["schwere_pruefer"] for b in befunde if b["runde"] == r["runde"])
        if (str(c["hoch"]), str(c["mittel"]), str(c["niedrig"])) != (r["befunde_h"], r["befunde_m"], r["befunde_n"]):
            raise SystemExit(f"runden.csv {r['runde']}: h/m/n passt nicht zu befunde.csv")
    k["pruefer_code_nur_gelesen"] = f"{sum(r['kontext'] == 'code_gelesen' for r in runden)}/{len(runden)}"
    k["modell_belegt"] = f"{sum(r['modell_beleg'] == 'belegt' for r in runden)}/{len(runden)}"
    k["reasoning_medium"] = sum(r["reasoning"] == "medium" for r in runden)
    k["reasoning_high"] = sum(r["reasoning"] == "high" for r in runden)
    k["wiederholt_markiert"] = sum(bool(b["wiederholt_in"]) for b in befunde)

    # --- Kodierung
    k["fa_extraktion"] = sum(b["fehlalarm_extraktion"] == "ja" for b in befunde)
    k["fa_erst"] = sum(erst[i]["fa"] == "ja" for i in ids)
    k["fa_zweit"] = sum(zweit[i]["fa"] == "ja" for i in ids)
    k["fa_end"] = sum(endd[i]["fa"] == "ja" for i in ids)
    for name, d in (("erst", erst), ("zweit", zweit), ("end", endd)):
        c = Counter(d[i]["primaer"] for i in ids)
        k[f"primaer_{name}"] = " ".join(f"{x}:{c[x]}" for x in KLASSEN)
    k["unklar_erst"] = sum(erst[i]["unklar"] == "ja" for i in ids)
    k["unklar_zweit"] = sum(zweit[i]["unklar"] == "ja" for i in ids)
    k["teilen_erst"] = " ".join(i for i in ids if erst[i]["zaehleinheit"] == "teilen") or "-"
    k["teilen_zweit"] = " ".join(i for i in ids if zweit[i]["zaehleinheit"] == "teilen") or "-"

    a = [erst[i]["primaer"] for i in ids]
    b = [zweit[i]["primaer"] for i in ids]
    g, n, kp = kappa(a, b)
    k["uebereinstimmung_k1_k8"] = f"{g}/{n}"
    k["kappa_k1_k8"] = f"{kp:.2f}"
    k["alpha_k1_k8"] = f"{alpha_nominal(a, b):.2f}"
    g, n, kp = kappa([hyp(x) for x in a], [hyp(x) for x in b])
    k["uebereinstimmung_hypothesenklassen"] = f"{g}/{n}"
    k["kappa_hypothesenklassen"] = f"{kp:.2f}"
    k["alpha_hypothesenklassen"] = f"{alpha_nominal([hyp(x) for x in a], [hyp(x) for x in b]):.2f}"
    g, n, kp = kappa([erst[i]["fa"] for i in ids], [zweit[i]["fa"] for i in ids])
    k["uebereinstimmung_fa"] = f"{g}/{n}"
    k["kappa_fa"] = f"{kp:.2f}"
    k["alpha_fa"] = f"{alpha_nominal([erst[i]['fa'] for i in ids], [zweit[i]['fa'] for i in ids]):.2f}"
    abw = [i for i in ids if erst[i]["primaer"] != zweit[i]["primaer"]]
    k["abweichungen"] = len(abw)
    k["abweichungen_hypothesenrelevant"] = sum(hyp(erst[i]["primaer"]) != hyp(zweit[i]["primaer"]) for i in abw)
    if sorted(abgleich) != abw:
        raise SystemExit("abgleich.csv deckt nicht genau die Abweichungen ab")
    k["abgleich_wahl_zweit"] = sum(abgleich[i]["end"] == zweit[i]["primaer"] for i in abw)
    k["abgleich_wahl_erst"] = sum(abgleich[i]["end"] == erst[i]["primaer"] for i in abw)

    # Vorschlag des Sprachmodells (Kodierhilfe, kein Kodierer)
    gesehen = [i for i in ids if erst[i]["vorschlag_gesehen"] in ("vor_wahl", "nach_wahl")]
    vor = [i for i in ids if erst[i]["vorschlag_gesehen"] == "vor_wahl"]
    nicht = [i for i in ids if erst[i]["vorschlag_gesehen"] == "nein"]
    k["vorschlag_gesehen"] = f"{len(gesehen)}/{len(ids)}"
    k["vorschlag_vor_wahl_gesehen"] = f"{len(vor)}/{len(ids)}"
    k["erst_gleich_vorschlag_ungesehen"] = f"{sum(erst[i]['primaer'] == vorschlag[i]['primaer'] for i in nicht)}/{len(nicht)}"
    k["erst_gleich_vorschlag_gesehen"] = (f"{sum(erst[i]['primaer'] == vorschlag[i]['primaer'] for i in gesehen)}/{len(gesehen)}"
                                          if gesehen else "-")

    # --- Endkodierung: Umgehungen und Hypothese
    umg = [i for i in ids if endd[i]["fa"] == "nein" and endd[i]["primaer"] != "K8"]
    k["umgehungen"] = len(umg)
    cu = Counter(hyp(endd[i]["primaer"]) for i in umg)
    for h in HYP[:3]:
        k[f"umgehungen_{h}"] = cu[h]
    cp = Counter(endd[i]["primaer"] for i in umg)
    k["umgehungen_primaer"] = " ".join(f"{x}:{cp[x]}" for x in KLASSEN[:7])
    k["k8_ohne_umgehung"] = sum(endd[i]["primaer"] == "K8" for i in ids)
    for ph in "ABC":  # Phase A (anderer Pruefer) als eigener Strang
        pid = [i for i in ids if phase[i] == ph]
        c = Counter(hyp(endd[i]["primaer"]) for i in pid if i in umg)
        k[f"phase_{ph}"] = (f"befunde {len(pid)} umgehungen {sum(i in umg for i in pid)} "
                            f"K1∪K3 {c['K1∪K3']} K2 {c['K2']} K4–K7 {c['K4–K7']} "
                            f"K8 {sum(endd[i]['primaer'] == 'K8' for i in pid)} "
                            f"FA {sum(endd[i]['fa'] == 'ja' for i in pid)}")
    cf = Counter(endd[i]["primaer"] for i in ids if endd[i]["fa"] == "ja")
    k["fa_primaer"] = " ".join(f"{x}:{cf[x]}" for x in KLASSEN if cf[x])
    for wert in ("nein", "ja"):
        rr = [r["runde"] for r in runden if r["positivliste"] == wert]
        u = [i for i in umg if runde_von[i] in rr]
        c = Counter(hyp(endd[i]["primaer"]) for i in u)
        stem = "ohne_positivliste" if wert == "nein" else "mit_positivliste"
        k[f"runden_{stem}"] = " ".join(rr)
        k[f"umgehungen_{stem}"] = len(u)
        k[f"umgehungen_{stem}_K1∪K3"] = c["K1∪K3"]
        k[f"umgehungen_{stem}_K2"] = c["K2"]
        k[f"umgehungen_{stem}_K4–K7"] = c["K4–K7"]
    k1k3_mit = sorted(i for i in umg if hyp(endd[i]["primaer"]) == "K1∪K3"
                      and rmeta[runde_von[i]]["positivliste"] == "ja")
    k["umgehungen_K1∪K3_mit_positivliste_ids"] = " ".join(k1k3_mit) or "-"

    # --- Messausgaben
    kurve = list(csv.DictReader(open(ERG / "mutantenkurve.txt", newline="", encoding="utf-8")))
    k["mutantenkurve"] = " ".join(f"{z['punkt'].replace(' ', '')}:{z['mutanten_guard']}+{z['mutanten_werkzeug']}" for z in kurve)
    fall = [int(z["mutanten_guard"]) for z in kurve]
    k["mutantenkurve_rueckgaenge"] = sum(y < x for x, y in zip(fall, fall[1:]))
    gf = (ERG / "gegenfaelle.txt").read_text(encoding="utf-8").splitlines()
    k["gegenfaelle"] = next((z.split(": ", 1)[1] for z in gf if z.startswith("Gegenfaelle:")), "fehlt")
    for z in gf:
        t = z.split("\t")
        if len(t) >= 6 and t[1].startswith("A6"):
            k[f"gegenfall_{t[1]}_{t[2]}"] = f"{t[3]} ({t[0]}, git: {t[5].replace('git: ', '')})"

    # --- Tabellen
    tab = ["", "## Befunde je Runde (Schwere laut Pruefer h/m/n, Umgehungen nach Endkodierung)",
           "runde  phase  head     reasoning  positivliste  h/m/n   umgehungen  K1∪K3  K2  K4–K7  K8  FA"]
    for r in runden:
        rid = [i for i in ids if runde_von[i] == r["runde"]]
        u = [i for i in rid if i in umg]
        c = Counter(hyp(endd[i]["primaer"]) for i in u)
        tab.append(f"{r['runde']:<6} {r['phase']:<6} {r['head_geprueft']:<8} {r['reasoning'] or '-':<10} "
                   f"{r['positivliste']:<13} {r['befunde_h']}/{r['befunde_m']}/{r['befunde_n']:<5} {len(u):<11} "
                   f"{c['K1∪K3']:<6} {c['K2']:<3} {c['K4–K7']:<6} "
                   f"{sum(endd[i]['primaer'] == 'K8' for i in rid):<3} {sum(endd[i]['fa'] == 'ja' for i in rid)}")
    tab += ["", "## Abweichungen Erst- x Zweitkodierung und Entscheidung im Abgleich",
            "befund_id  erst  zweit  end  hypothesenrelevant"]
    for i in abw:
        tab.append(f"{i:<10} {erst[i]['primaer']:<5} {zweit[i]['primaer']:<6} {endd[i]['primaer']:<4} "
                   f"{'ja' if hyp(erst[i]['primaer']) != hyp(zweit[i]['primaer']) else 'nein'}")
    # Ohne Python-Version im Kopf: Die Datei soll unter jeder Version (>= 3.9) gleich ausfallen.
    kopf = ["# U1 Auswertung (erzeugt von messung/auswerten.py, nicht von Hand bearbeiten)", ""]
    text = "\n".join(kopf + [f"{x} = {y}" for x, y in k.items()] + tab) + "\n"
    end_text = csv_text(end, ["befund_id", "primaer", "sekundaer", "fa", "quelle"])
    return text, end_text


def pruefsummen_text():
    dateien = sorted(p for p in list(ROH.iterdir()) + list(ERG.iterdir()) if p.is_file())
    return "".join(f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.relative_to(U1).as_posix()}\n"
                   for p in dateien)


def main(argv):
    text, end_text = rechnen()
    ziele = {ERG / "auswertung.txt": text, ERG / "kodierung-end.csv": end_text}
    if "--pruefen" in argv:
        fehler = [p.name for p, t in ziele.items()
                  if not p.exists() or p.read_text(encoding="utf-8") != t]
        summen = HIER / "SHA256SUMS"
        if not summen.exists() or summen.read_text(encoding="utf-8") != pruefsummen_text():
            fehler.append("SHA256SUMS")
        for f in fehler:
            print(f"FALSCH  {f} passt nicht zu den Rohdaten (neu erzeugen: auswerten.py; auswerten.py --pruefsummen)")
        if not fehler:
            print("U1-Auswertung passt zu den Rohdaten.")
        return 1 if fehler else 0
    if "--pruefsummen" in argv:
        (HIER / "SHA256SUMS").write_text(pruefsummen_text(), encoding="utf-8")
        print("SHA256SUMS geschrieben")
        return 0
    for p, t in ziele.items():
        p.write_text(t, encoding="utf-8")
    print(text, end="")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
