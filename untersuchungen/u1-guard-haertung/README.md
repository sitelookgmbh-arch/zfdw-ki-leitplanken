# U1: Härtung eines Git-Guards im KI-Review

> **Für Entscheider:** 18 Review-Runden durch zwei KI-Prüfer fanden am Guard dieses Repos 72
> Befunde, darunter 32 als Umgehung kodierte Reviewbefunde. Die Prüfer haben statisch geprüft;
> durch Ausführung nachvollzogen sind nur die beiden Fälle der Gegenprobe (Runde A6). Nachdem der Guard von Sperrmustern auf eine Positivliste der
> Befehlsformen umgestellt war, meldeten die Prüfer in 7 weiteren Runden 15 Umgehungen, davon
> **keine** mehr aus den Klassen „Befehlsform“ und „Umgebung“; alle lagen in Expansion, Zustand,
> Messung und Fehlerbehandlung.
> Das spricht dafür, eine Erkennung nach Wortlaut durch eine Positivliste zu ersetzen. Es spricht
> **nicht** dafür, dass der Guard danach dicht ist, und nicht dafür, dass eine bestimmte Zahl von
> Review-Runden genügt.

| Feld | Wert |
|---|---|
| Stand | 13.12.2026; Fall abgeschlossen mit dem Merge `3feb81d` (12.12.2026) |
| Art | retrospektive, explorative historische Fallstudie, ein Fall; nicht vorregistriert |
| Status | `gueltig` |
| Kodierbuch | Version 2.1 ([`rohdaten/kodierbuch.md`](rohdaten/kodierbuch.md)) |
| Verfallsdatum | sobald der Guard seine Erkennungslogik grundlegend ändert (z. B. weg von der Positivliste) oder ein neuer Befund in K1∪K3 auftritt. Dann wird die Übertragbarkeit auf den aktuellen Guard neu geprüft; U1 bleibt als historischer Stand stehen. |

## Frage

**Leitfrage:** Welche Klassen von Umgehungen findet ein KI-Review an einem Guard, der Befehle nach
ihrem Wortlaut prüft, und verschwindet eine Klasse, wenn der Guard nur noch ausdrücklich gelistete
Befehlsformen misst und alles andere sperrt?

**Hypothese** (vor der Kodierung festgelegt): Nach der Positivliste (Commit `61081a3`) kommen keine
neuen Umgehungen der Klassen K1 (Befehlsform) und K3 (Umgebung/Konfiguration) mehr; die Befunde
wandern zu K4–K7.

**Nicht beantwortet:** ob der Guard heute sicher ist; wie viele Runden „genug“ sind; ob ein Prüfmodell
besser ist als ein anderes (dafür sind Prüfer und Phase vermengt, siehe Grenzen); wie sich ein neuer
Lauf der Prüfer verhielte (das wäre ein neues Experiment).

## Aufbau

**Fall:** der Werkzeug-Guard [`hooks/guard-geschuetzte-daten.sh`](../../hooks/guard-geschuetzte-daten.sh)
in zwei Pull-Requests: #25 (Git-Zielkontext, gemergt als `9e8ca17`) und #26 (`GIT_*`-Zuweisungen
überall in der Zeile, gemergt als `3feb81d`). Gewählt, weil jede Runde einen festen geprüften Head
hat, jede Antwort ein Commit ist und Rot-Beweis und Testsuite an jedem Stand laufen.

**Einheit:** ein Befund aus einem Review-Bericht (72), gruppiert in Runden (18).

**Drei Stränge:**

| Phase | PR | Runden | Prüfer | belegt | Rollen |
|---|---|---|---|---|---|
| A | #25 | A1–A6 | Claude Code 2.1.314 (A1–A5), 2.1.319 (A6) | CLI-Version aus dem Kommentarkopf; **Modell nicht belegt** | Claude prüft, Codex baut |
| B | #25 | B1–B3 | Codex CLI 0.154.0, `gpt-6-astra`, Reasoning `medium` | je Lauf im Laufprotokoll | Codex prüft, Claude baut |
| C | #26 | C0–C8 | Codex CLI 0.154.0, `gpt-6-astra`, `medium` (C0–C4) bzw. `high` (C5–C8) | je Lauf im Laufprotokoll | Codex prüft, Claude baut |

Die Projektleitung (Betreiber dieses Repos) hat die Aufträge gestellt, über Fixrunden und Merges
entschieden und die Befunde als Erstkodierer kodiert.

**Was der Prüfer durfte:** In allen 18 Runden nur lesen. Phase A: Die Ausführung von Tests und
Guard-Proben wurde im Review-Lauf verweigert (so in den Berichten). Phase B/C: Sandbox `read-only`.
Kein Befund beruht auf einem eigenen Testlauf des Prüfers; geparst, simuliert oder abgeleitet ist
alles. Die Wirkung belegen erst die Rotproben und Tests der Gegenseite und die Gegenprobe unten.

**Prüfaufträge** (zusammengefasst): Phase A ein Review des jeweiligen PR-Stands gegen die
Abnahmekriterien aus dem PR-Text. Phase B/C: Gegenprüfung des PR-Stands, Nachprüfung jeder Korrekturrunde, ab C5
Vollprüfung mit höherer Reasoning-Stufe, zuletzt eine Delta-Prüfung. Gefragt war jeweils nach
Umgehungen, Fehlalarmen und Belegen; geschätzt wurde die Schwere (hoch/mittel/niedrig).

**Kodierung:** Erstkodierer ist ein Mensch (die Projektleitung), über eine lokale Kodierseite mit
dem Originalwortlaut des Prüfers, ohne Schwere, ohne Vorbelegung. Zweitkodierer ist ein
**Sprachmodell**: ChatGPT („6 Pro“ laut Modellauswahl, höchste Denkstufe, temporärer Chat ohne
Gedächtnis und ohne eigene Anweisungen, drei Pakete zu je 24 Befunden in gemischter Reihenfolge,
fester Begleitsatz, keine Nachfragen; 13.12.2026). Abweichungen hat der Erstkodierer je Fall
begründet entschieden (`rohdaten/abgleich.csv`). Ein drittes Sprachmodell hatte Klassenvorschläge
erstellt; sie lagen auf der Kodierseite zugeklappt und wurden nicht geöffnet (unten).

**Nicht veröffentlicht** (Grund: interner Betriebsaufbau): Dateinamen und Pfade der Berichte,
Lauf-IDs, Wortlaut der Prüfaufträge, die Kodierpakete und die Zuordnung Befund → Quelle mit Zeile
und Zitat. Diese Zuordnung liegt intern als Belegdatei; ihr SHA-256 steht unten, damit sie später
nachweisbar bleibt. Öffentlich sind die Befunde, ihre Fundstellen als `Datei:Zeile@SHA` in diesem
Repo, die Kommentar-URLs der Phase A und die Modellnamen.

## Messung

| Leistung | Befehl | wiederholbar |
|---|---|---|
| (a) Rohdaten neu auswerten | `python3 messung/auswerten.py` (`--pruefen` vergleicht nur) | ja, deterministisch; Python ≥ 3.9 |
| (b1) Mutantenkurve | `messung/mutantenkurve.sh` (statisch); `--lauf` führt den Rot-Beweis je Commit aus | statisch ja; `--lauf` umgebungsabhängig |
| (b2) historische Gegenfälle | `messung/gegenfaelle.sh` mit `messung/gegenfaelle.tsv`; ein Stand zählt nur, wenn der Guard sein Soll trifft und der Befehl in der isolierten Vorrichtung erfolgreich endet und die Datei echt stagt; mindestens 3 Fälle | ja; Git, bash, jq |
| (c) LLM-Lauf wiederholen | – | **nein**, nicht Teil von U1 (historische Einzelläufe; eine Wiederholung wäre ein neues Experiment) |

Die Skripte (b1) und (b2) brauchen die historischen Commits, die nicht auf `main` liegen:
`grep -v '^#' messung/historische-commits.txt | xargs git fetch --no-tags origin`.
Werkzeuge der eigenen Messung: `messung/test_u1.py` (Rot-Beweis der Auswertung, der Übernahme der
Kodierexporte und der T3-Prüfung), `messung/kodierung_uebernehmen.py` (Export → Rohdatum, Byte für
Byte), `messung/t3_pruefen.py`. Prüfsummen aller Rohdaten und Ergebnisse: `messung/SHA256SUMS`.
Umgebung der Gegenprobe: Kopf von `ergebnisse/gegenfaelle.txt`.

## Ergebnis

Alle Zahlen stammen aus [`ergebnisse/auswertung.txt`](ergebnisse/auswertung.txt). Die meisten
rechnet `auswerten.py` aus den Rohdaten. Sieben Kennzahlen übernimmt es aus gespeicherten
Messergebnissen statt aus Rohdaten: die Mutantenkurve und ihre Rückgänge
(`ergebnisse/mutantenkurve.txt`) sowie die Gegenfälle (`ergebnisse/gegenfaelle.txt`, Summe und
vier Einzelausgänge). Die Mutantenkurve prüft die CI bei jedem Lauf neu gegen die historischen
Commits; die Gegenfälle führt sie neu aus und vergleicht die Ausgabe (ohne Kopfzeile mit dem
Werkzeugstand) mit der gespeicherten Datei.

**Material.** 18 Runden (A 6, B 3, C 9), 72 Befunde. Schwere laut Prüfer (hoch/mittel/niedrig):
A 0/13/3, B 4/1/2, C 18/21/10.

**Kodierung.** Übereinstimmung Erst- × Zweitkodierer über K1–K8: 57/72, κ = 0,74
(Krippendorffs α = 0,74); über die Hypothesenklassen K1∪K3 / K2 / K4–K7 / K8: 67/72, κ = 0,90
(α = 0,90); bei FA: 72/72, κ = 1,00. Eingeordnet nach den Schwellen für α, die die
[LLM-Guidelines (Human Validation)](https://llm-guidelines.org/guidelines/human-validation/) nach
Krippendorff (*Content Analysis*, 4. Aufl., 2018) nennen (unter 0,667 verwerfen, 0,667 bis unter
0,8 nur vorläufige Schlüsse, ab 0,8 zuverlässig): Die Klassen K1–K8 tragen mit α = 0,74 nur
**vorläufige** Schlüsse, die Hypothesenklassen mit α = 0,90 sind **zuverlässig**. α misst dabei nur,
wie einheitlich die beiden Kodierer die Befunde den Klassen zuordnen; es belegt weder, dass die
Befunde zutreffen, noch, dass die Positivliste kausal wirkt. Die Hypothese stützt sich auf die
Hypothesenklassen. Von 15 Abweichungen betreffen 5 die Hypothesenklassen; im
Abgleich übernahm der Erstkodierer 12-mal die Klasse des Zweitkodierers und behielt 3-mal die eigene.

**Endkodierung.** 32 als Umgehung kodierte Reviewbefunde, 27 Befunde ohne Umgehung (K8: Nachweis und Doku), 13 Fehlalarme.
Umgehungen nach Hypothesenklasse: K1∪K3 9, K2 7, K4–K7 16.

**Hypothese.**

| geprüfter Stand | Runden | Umgehungen | K1∪K3 | K2 | K4–K7 |
|---|---|---|---|---|---|
| ohne Positivliste | A1–A6, B1–B3, C0, C1 | 17 | 9 | 7 | 1 |
| mit Positivliste (`61081a3`) | C2–C8 | 15 | 0 | 0 | 15 |

Die Beobachtung entspricht der Hypothese: Nach der Positivliste kam keine neue Umgehung aus K1∪K3.
Die Gegenprobe prüft diese Hypothese nicht: Die beiden Befunde der Runde A6 (Option mit Wert vor
`-C`, teilweise gequoteter Optionswert) sind in der Endkodierung primär K2 (A6-C2 sekundär K1). Sie
wurden nie einzeln bearbeitet. Am damals geprüften Head
`34038d8` lässt der Guard beide durch (Exit 0), und Git stagt die geschützte Datei tatsächlich. Am
Merge `3feb81d` sperrt er beide (Exit 2), ohne dass jemand sie gezielt behoben hätte
(`ergebnisse/gegenfaelle.txt`: 6 geprüft, 0 abweichend, mit Kontrollfall). Die Gegenprobe zeigt
also an zwei Fällen der Klasse K2, dass der spätere Guard zuvor mögliche Umgehungen sperrt. Das ist eine
**explorative Beobachtung**, kein kausaler Nachweis: Zwischen den beiden Ständen wurde der Guard
nicht nur durch die Positivliste (`61081a3`) geändert, sondern auch in den Runden davor und danach,
und ein Gegenfall unmittelbar vor und nach `61081a3` fehlt. Dass gerade die Positivliste die beiden Fälle geschlossen hat, ist damit naheliegend, aber
nicht isoliert.

**Stränge.** Phase A (Claude prüft, PR #25): 16 Befunde, 6 Umgehungen, alle K2 (Ziel umgelenkt),
6 Fehlalarme. Phase B (Codex, PR #25): 7 Befunde, 4 Umgehungen, alle K1∪K3. Phase C (Codex,
PR #26): 49 Befunde, 22 Umgehungen, davon K4–K7 16. Die Unterschiede folgen mindestens ebenso dem
Gegenstand der PRs wie dem Prüfer; ein Herstellervergleich ist das nicht.

**Mutantenkurve** (Mutanten des Rot-Beweises je geprüftem Stand, Guard + Prüfwerkzeuge): von 17
im Ausgangsstand auf 48 + 5 am Merge `3feb81d`. Die Kurve ist nicht monoton: Sie fällt einmal, bei A5
(24 → 19), nach dem Rückbau einer Shell-Erkennung. Gezählt sind gebaute Fassungen, nicht unbekannte
Umgehungen.

**Vorschläge des Sprachmodells als Kodierhilfe.** Vor der Wahl gesehen: 0/72 (der Erstkodierer hat
keinen Vorschlag geöffnet). Ohne gesehenen Vorschlag stimmte die Erstkodierung in 64/72 Fällen
mit ihm überein. Die Vorschläge stehen offen in `rohdaten/vorschlaege-llm.csv`; ein Kodierer
waren sie nicht. „0/72 gesehen“ ist eine Angabe des Kodierablaufs, die die Kodierseite
protokolliert und `messung/kodierung_uebernehmen.py` auf Vollständigkeit und Widerspruchsfreiheit
prüft. Ein unabhängiger Nachweis, dass kein Vorschlag sichtbar war, ist der Export nicht.
Der Exportvertrag ist im Docstring von `messung/kodierung_uebernehmen.py` festgelegt; die
Kodierseite selbst ist nicht Teil der Veröffentlichung.

## Grenzen

- **Ein Guard, ein Repo, ein Betreiber.** Kleine Fallzahl (18 Runden, 72 Befunde), keine
  Inferenzstatistik.
- **Vermengt:** Prüfer und Phase (Claude nur in A, Codex nur in B/C); Gegenstand der PRs; ab C5
  höhere Reasoning-Stufe. Auch die 7 Runden mit Positivliste liegen alle in PR #26. Die drei
  Runden mit Positivliste und `medium` (C2–C4) zeigen dasselbe Bild wie die mit `high` (keine
  K1∪K3), sind aber wenige.
- **Kein Prüfer hat ausgeführt.** Alle Befunde sind statisch. Ob eine gemeldete Umgehung real
  war, ist nur für die Gegenfälle der Runde A6 geprüft (`gegenfall_reproduziert`), sonst `offen`.
- **Modell und Einstellungen.** Das Modell hinter Claude Code in Phase A ist nicht belegt; Seed
  und Temperatur sind in keiner Phase belegt. Beides ist eine Lücke, keine Schätzung.
- **Schwere** ist die des Prüfers; eine abweichende spätere Einstufung ist nicht erhoben
  (`schwere_final` fehlt). `fehlalarm_extraktion` ist eine Einschätzung der Extraktion (Sprachmodell,
  14 Fälle); maßgeblich ist FA in der Endkodierung (13).
- **Extraktion durch Sprachmodelle.** Die Befundzeilen und `umgehung_1satz` haben Agenten aus den
  Berichten gezogen; maschinell geprüft ist, dass jedes Belegzitat wörtlich in seiner Quellzeile
  steht und die Zählungen je Phase mit der unabhängigen Sichtung übereinstimmen.
- **Kodierbuch während der Erstkodierung geändert** (v2 → v2.1): Die Erstkodierung folgt
  überwiegend v2, die Zweitkodierung v2.1. Das erklärt 8 der 15 Abweichungen (K1↔K3, alle
  innerhalb einer Hypothesenklasse). Die Grenze K1/K2 („Optionswert verdeckt `-C`“) ist die
  verbleibende Schwachstelle des Kodierbuchs.
- **Ohne öffentliche Fundstelle:** `C5-X3` (abweichende Diff-Statistik in den Metadaten eines
  Berichts) betrifft keine Codezeile; der Bericht selbst ist nicht veröffentlicht. Der Befund ist
  deshalb über die öffentlichen Daten nicht nachprüfbar (Vermerk in `befunde.csv`).
- **Erratum B3-1:** Der Wortlaut auf der Kodierseite reichte bis zum nächsten Punkt des Berichts;
  kodiert ist nur Punkt 1 (Vermerk in `befunde.csv`).
- **Zähleinheit:** Drei Teilungen eines Sprachmodells wurden verworfen (`rohdaten/teilungen-llm.csv`).
  Die Marken „teilen“ beider Kodierer (Erstkodierer 3, Zweitkodierer 8) sind erhoben, aber nicht
  umgesetzt; jede Zahl bezieht sich auf 72 Einheiten.
- **Zweitkodierer ist ein Sprachmodell**, kein zweiter Mensch; Validierung durch den Abgleich des
  menschlichen Erstkodierers. Die Übereinstimmung kann von Wortlaut der Pakete und Modellwahl
  abhängen; geprüft ist das nicht.
- **Rolle der Forschenden:** Der Erstkodierer hat die Aufträge gestellt und über die Korrekturen
  entschieden; die Seite, die gebaut hat, schreibt diesen Bericht.
- **T3 ist eine konservative Hilfsprüfung, kein Herkunftsbeweis.** `messung/t3_pruefen.py` sucht
  Muster (auch URL-kodiert, als HTML-Entity, JSON-escaped und mit Backslash). Normalisiert wird in
  höchstens vier Stufen. Die Klasse Logpfad trifft absolute Pfade mit dem Segment `log` oder `logs`
  (auch hinter `file://`), also auch allgemeine Beispiele; relative Pfade (`var/log`, `./logs`,
  `../log`) trifft sie nicht. http(s)-Links sind ausgenommen; ein Link endet an Leerraum oder an
  einem Begrenzer wie `)`, `"` oder `>`, ein Pfad direkt dahinter wird weiter geprüft. Ein Treffer belegt keine interne Herkunft, null Treffer belegen
  nicht ihre Abwesenheit. Maßgeblich bleibt das Herkunfts-Gate mit der privaten Begriffsliste.
- **„Kein hoch/mittel“** am Ende heißt nur, dass das letzte Review nichts mehr meldete. 53
  erkannte Mutanten belegen 53 Fehlerarten, keine Abwesenheit unbekannter Umgehungen.

## Zuordnung zu den Prüfrahmen

| Rahmen | Punkt | Stand in U1 |
|---|---|---|
| [ACM SIGSOFT Empirical Standards, Case Study](https://github.com/acmsigsoft/EmpiricalStandards/blob/d6c065de272794dace6ff588de3d1ffaafdbb298/docs/standards/CaseStudy.md) | Fallwahl, Einheit, Beweiskette, Triangulation Bericht ↔ Commit ↔ Test | erfüllt für Zählungen und Gegenfälle; Beweiskette je Befund nur über Fundstelle@SHA |
| Case Study, Antipattern „Using a large language model to analyze data“ | Kodierung durch ein LLM | offen gelegt: Mensch als Erstkodierer, LLM nur als Zweitkodierer und als zugeklappte Hilfe |
| Case Study, mehrere Fälle | | nicht anwendbar (ein Fall; ein zweiter Fall ist geplant) |
| [Repository Mining](https://github.com/acmsigsoft/EmpiricalStandards/blob/d6c065de272794dace6ff588de3d1ffaafdbb298/docs/standards/RepositoryMining.md) | manuelle Annotation mit mehreren Annotierenden und Übereinstimmungsmaß; eigene Skripte getestet | teilweise: ein menschlicher und ein LLM-Annotierender; Skripte mit Rot-Beweis |
| [LLM-Guidelines](https://llm-guidelines.org/guidelines/), „Studying LLM Usage“ | Nutzung erklären, Modellversion, Traces, Grenzen | erfüllt mit Lücken: Modell in Phase A unbelegt; Interaktionsprotokolle nur zusammengefasst (T3) |
| LLM-Guidelines, LLM als Annotierender | Rolle erklären, Konfiguration, Begründung, Validierung durch Menschen, Übereinstimmung (dort bevorzugt Krippendorffs α) | teilweise: Rolle, Modellwahl, Datum und Ablauf belegt; Sampling-Parameter (Temperatur u. a.) nicht belegt; α und κ berichtet |
| LLM-Guidelines, Wiederholungen mit Verteilung | | nicht anwendbar (historische Einzelläufe) |
| LLM-Guidelines, offenes Modell als Vergleich | | nicht anwendbar (Beobachtung kommerzieller Werkzeuge), hiermit ausdrücklich vermerkt |

## Dateien

| Datei | Inhalt |
|---|---|
| `rohdaten/runden.csv` | eine Zeile je Runde: Head, Prüfer, Version, Modell, Reasoning, Auftragstyp, Zählungen, Folgestand, Positivliste, Mutanten |
| `rohdaten/befunde.csv` | eine Zeile je Befund: Schwere, Ein-Satz-Beschreibung (Extraktion), Fundstelle@SHA, Gegenmaßnahme, Gegenfall |
| `rohdaten/kodierbuch.md` | Kodierbuch v2.1 mit Versionsregel und Änderungsverlauf |
| `rohdaten/kodierung-erst.csv` | Erstkodierung, Export der Kodierseite unverändert |
| `rohdaten/kodierung-zweit-chatgpt-teil1..3.csv` | Zweitkodierung, Antworten unverändert; Reihenfolge in `kodierung-zweit-reihenfolge.json` |
| `rohdaten/abgleich.csv` | 15 Abweichungen mit Entscheidung und Begründung |
| `rohdaten/vorschlaege-llm.csv` | Klassenvorschläge des Sprachmodells (Kodierhilfe) |
| `rohdaten/teilungen-llm.csv` | verworfene Teilungen des Sprachmodells |
| `ergebnisse/auswertung.txt`, `ergebnisse/kodierung-end.csv` | erzeugt von `auswerten.py` |
| `ergebnisse/mutantenkurve.txt`, `ergebnisse/gegenfaelle.txt` | Ausgaben der Messskripte |

Interne Belegdatei (nicht im Repo), SHA-256: `7664cc38d314b03851512a95c772339e352c32769bc5ad1bfb4755711d4868e6` (72 Zeilen: Befund, Runde, Quelle, Zeile, wörtliches Zitat).
