# Praxisfälle

Die Methoden in `methode/` sagen, was wirken soll; die Untersuchungen in `untersuchungen/`
messen es. Praxisfälle zeigen einzelne Fehler aus der Arbeit mit Coding-Agenten: welche Annahme
falsch war, wie der Fehler gefunden wurde und welches Gegenmittel ihn abfängt. Aufbau jeder
Fallkarte: [VORLAGE.md](VORLAGE.md).

Unsere Fälle zeigen Methode und Werkzeug offen und verbergen, wie unser Betrieb gebaut ist.
Veröffentlicht wird nur, was abgesichert und nachgestellt ist (Stufe A3): Jeder Fall ist aus dem
Verstandenen neu geschrieben und, wo es eine eigene Nachstellung gibt, in einem synthetischen
Mini-Repo neu erzeugt. Ein Befehl reproduziert den Rot-Beweis.

| Fall | Aussage | Klasse | Methode | Untersuchung | Befehl |
|---|---|---|---|---|---|
| [PF-01](pf-01-sperre-nach-wortlaut/README.md) | Eine Sperre, die Befehle nach Wortlaut prüft, wird über gleichwertige Schreibweisen umgangen; erst eine Positivliste der Befehlsformen schloss diese Klassen. | K1 | 04, 05 | U1 | `hooks/tests/rot-beweis.sh` |
| [PF-05](pf-05-seite-verspricht-mehr-als-repo/README.md) | Eine Beschreibung, die mehr Schutz verspricht, als geprüft ist, fällt erst auf, wenn ein Check jede Aussage einem laufenden Test zuordnet. | K9 | 05 | – | `praxisfaelle/pf-05-seite-verspricht-mehr-als-repo/nachstellen.sh` |
| [PF-25](pf-25-muster-messen-nicht-das-verhalten/README.md) | Eine Bewertung über Textmuster schrieb einer Arbeitsregel eine Wirkung zu, die eine verblindete Handkodierung derselben Antworten nicht zeigt; ein Messinstrument gehört vor jeder Wirkungsaussage an handkodierten Antworten geprüft. | K3 | 05 | – | `praxisfaelle/pf-25-muster-messen-nicht-das-verhalten/nachstellen.sh` |
| [PF-29](pf-29-pruefung-ohne-sollzahl/README.md) | Eine Prüfung, die nur Treffer zählt, meldet bei leerer Eingabe „in Ordnung“; erst der Vergleich mit einer vorher bekannten Sollzahl zeigt, ob sie etwas geprüft hat. | K2 | 05 | – | `praxisfaelle/pf-29-pruefung-ohne-sollzahl/nachstellen.sh` |
| [PF-35](pf-35-zweitpruefer-meldet-dokumentiertes/README.md) | Ein zweites Prüfmodell wollte einen Fehler beheben, der keiner war; sein Befund ist ein Hinweis und gehört vor einer Änderung gegen Dokumentation und Test geprüft. | K9 | 05 | – | `praxisfaelle/pf-35-zweitpruefer-meldet-dokumentiertes/nachstellen.sh` |

Die Auswahl ist nicht repräsentativ: Gefunden wurde, was unsere Prüfkette sucht. Die Fälle sind
Beispiele, keine Statistik.

## Klassen

Geordnet entlang einer Agentenänderung: Grenze, Wirkung, Nachweis, Stand, Ablauf. Jede Klasse ist
als Fehlannahme formuliert, damit sie eine prüfbare Frage trägt.

| Klasse | Fehlannahme | Methode |
|---|---|---|
| K1 Form statt Wirkung | „Die Sperre prüft den Wortlaut, also hält sie.“ | 04 |
| K2 Stiller Erfolg | „Grün gemeldet heißt gelungen.“ | 05 |
| K3 Nachweis ohne Wirkung | „Es gibt einen Test, also ist es abgesichert.“ | 05 |
| K4 Stand-Abweichung | „Geprüft, gemergt und laufend ist derselbe Stand.“ | 05, 11 |
| K5 Abfluss | „Das Geheimnis bleibt im Prozess.“ | 06, 04 |
| K6 Wirkung außerhalb des Auftrags | „Der Agent ändert nur, was er soll.“ | 01 |
| K7 Koordination | „Ein Auftrag läuft für sich.“ | 11, 12 |
| K8 Prüfkette ohne Ende | „Noch eine Runde macht es dichter.“ | 05, 12 |
| K9 Selbstauskunft statt Messung | „Was beschrieben ist, ist auch geprüft.“ | 05, 03 |
| K10 Fremdtext als Anweisung | „Gelesener Text bleibt Daten.“ | 10 |

## Prüfen

```bash
python3 praxisfaelle/pruefen.py                                      # Pflichtfelder, Zahlen, Wörter
python3 praxisfaelle/test_pruefen.py                                 # Rot-Beweis der Prüfung
praxisfaelle/pf-05-seite-verspricht-mehr-als-repo/nachstellen.sh     # PF-05: rot, grün, Mutanten
praxisfaelle/pf-25-muster-messen-nicht-das-verhalten/nachstellen.sh  # PF-25: rot, grün, Mutanten
praxisfaelle/pf-29-pruefung-ohne-sollzahl/nachstellen.sh             # PF-29: falsches Grün, rot, grün, Mutante
praxisfaelle/pf-35-zweitpruefer-meldet-dokumentiertes/nachstellen.sh # PF-35: grün, rot, grün, Mutante
hooks/tests/rot-beweis.sh                                            # PF-01: Rot-Beweis des Guards (U1)
werkzeuge/herkunft-check.sh praxisfaelle                             # lokal, mit beiden Begriffslisten
```

Vor jeder Veröffentlichung läuft das Herkunfts-Gate mit beiden lokalen Begriffslisten:
`.herkunft-begriffe` (Kunden, Personen, Systeme) und `.herkunft-begriffe-infrastruktur` (Namen des
eigenen Betriebs; Vorlage `werkzeuge/herkunft-begriffe-infrastruktur.vorlage`). Für
`praxisfaelle/` ist die zweite Liste Pflicht. Ein leerer Lauf ist die untere Schranke, keine
Abnahme; die Fallkarten liest vor dem Merge ein Mensch.
