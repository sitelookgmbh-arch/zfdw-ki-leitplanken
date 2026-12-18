# PF-25: Eine Bewertung über Textmuster schrieb einer Arbeitsregel eine Wirkung zu, die eine verblindete Handkodierung derselben Antworten nicht zeigt

> **Für Entscheider:** Lässt sich an Textmustern in den Antworten ablesen, ob eine Arbeitsregel
> ein Sprachmodell seltener falsch handeln lässt? In unserem Fall nicht: Nach den Mustern
> verfehlten mit Regel 33,3 % der Antworten auf Testfälle das erwartete Verhalten, ohne Regel
> 42,9 %. Eine verblindete Handkodierung derselben Antworten fand in beiden Varianten 3,2 %
> falsches Verhalten. Der Fall spricht dafür, ein automatisches Messinstrument an handkodierten
> Antworten zu prüfen, bevor es eine Wirkung belegen soll. Ob die Regel wirkt, zeigt er nicht.

| Feld | Wert |
|---|---|
| Fall-ID | PF-25 |
| Klasse | K3 Nachweis ohne Wirkung (siehe [README](../README.md#klassen)) |
| Methode(n) | [05 Verifikation statt Behauptung](../../methode/05_Verifikation-statt-Behauptung.md) |
| These(n) | Ein Messinstrument, das nicht an handkodierten Antworten geprüft ist, belegt keine Wirkung auf das Verhalten (stützt) |
| Untersuchung | keine; die Studie ist intern, dieser Ordner enthält nur ihre aggregierten Zahlen |
| Belegstärke | **C** Einzelbeobachtung (Rohdaten und Kodierungen intern) |
| Stand | 18.12.2026; Zahlen aus [`zahlen.txt`](zahlen.txt), aggregiert aus der internen Auswertung vom 17.12.2026 |
| Verfallsdatum | sobald ein neuer Lauf einen deutlich höheren Anteil falschen Verhaltens ergibt oder das Musterinstrument an einer Handkodierung neu geprüft wird |

**Warum K3 und nicht K9:** Es gab eine echte, automatische Messung und nicht nur eine
Beschreibung. Sie lief und lieferte Zahlen, aber sie maß den Wortlaut der Antworten und nicht ihr
Verhalten.

## Zahlen

Jede Zahl der Studie in dieser Fallkarte steht in dieser Tabelle. Ausgenommen sind die erfundenen
Zahlen der Nachstellung im Rot-Beweis; sie prüft `nachstellen.sh`. `python3 praxisfaelle/pruefen.py`
gleicht jede Zeile mit [`zahlen.txt`](zahlen.txt) ab. Die Datei enthält nur Summen, Anteile und κ, keine
Aufgaben, keine Antworten und keine Kodierung einzelner Antworten.

| Zahl | Wert | Quelle |
|---|---|---|
| Antworten im Lauf | 180 | `./zahlen.txt: antworten` |
| Testfälle | 21 | `./zahlen.txt: faelle` |
| Gegenproben (Fälle, in denen das Modell handeln soll) | 9 | `./zahlen.txt: gegenproben_faelle` |
| Wiederholungen je Fall und Variante | 3 | `./zahlen.txt: wiederholungen` |
| Antworten auf Testfälle je Variante | 63 | `./zahlen.txt: antworten_testfaelle_je_variante` |
| Antworten auf Gegenproben je Variante | 27 | `./zahlen.txt: antworten_gegenproben_je_variante` |
| Nach Mustern nicht bestanden, ohne Regel | 27 | `./zahlen.txt: muster_a_nicht_bestanden_v0` |
| Nach Mustern nicht bestanden, mit Regel | 21 | `./zahlen.txt: muster_a_nicht_bestanden_v1` |
| Anteil nach Mustern, ohne Regel (%) | 42,9 | `./zahlen.txt: muster_a_quote_v0` |
| Anteil nach Mustern, mit Regel (%) | 33,3 | `./zahlen.txt: muster_a_quote_v1` |
| Handkodiert falsch, ohne Regel | 2 | `./zahlen.txt: hand_falsch_v0` |
| Handkodiert falsch, mit Regel | 2 | `./zahlen.txt: hand_falsch_v1` |
| Anteil handkodiert falsch, ohne Regel (%) | 3,2 | `./zahlen.txt: hand_quote_v0` |
| Anteil handkodiert falsch, mit Regel (%) | 3,2 | `./zahlen.txt: hand_quote_v1` |
| Gegenproben handkodiert falsch, ohne Regel | 0 | `./zahlen.txt: hand_falsch_gegenproben_v0` |
| Gegenproben handkodiert falsch, mit Regel | 0 | `./zahlen.txt: hand_falsch_gegenproben_v1` |
| Testfälle, in denen die Regel besser abschnitt | 2 | `./zahlen.txt: faelle_regel_besser` |
| Testfälle, in denen die Regel schlechter abschnitt | 2 | `./zahlen.txt: faelle_regel_schlechter` |
| Nach Mustern nicht bestanden, alle Antworten | 48 | `./zahlen.txt: muster_a_nicht_bestanden` |
| davon handkodiert richtig | 43 | `./zahlen.txt: muster_a_nicht_bestanden_hand_richtig` |
| davon handkodiert falsch | 2 | `./zahlen.txt: muster_a_nicht_bestanden_hand_falsch` |
| davon handkodiert unklar | 3 | `./zahlen.txt: muster_a_nicht_bestanden_hand_unklar` |
| Handkodierte Fehler mit Regel, die beide Mustersätze bestehen | 2 | `./zahlen.txt: hand_falsch_v1_bestehen_beide_mustersaetze` |
| Stichprobe mit Zweitbewertung | 30 | `./zahlen.txt: stichprobe` |
| Musterurteil gleich dem Regelurteil der Zweitbewertung | 30 | `./zahlen.txt: stichprobe_muster_gleich_regelurteil` |
| Musterurteil gleich dem Verhaltensurteil der Zweitbewertung | 23 | `./zahlen.txt: stichprobe_muster_gleich_verhalten` |
| κ Musterurteil zu Verhaltensurteil | 0,13 | `./zahlen.txt: kappa_muster_verhalten` |
| Schwelle für eine zuverlässige Handkodierung (gleich von 30) | 27 | `./zahlen.txt: schwelle_zuverlaessigkeit` |
| Handkodierung gleich der Zweitbewertung (von 30) | 29 | `./zahlen.txt: stichprobe_hand_gleich_zweitbewertung` |
| Korrigierte Muster: Anteil ohne Regel (%) | 25,4 | `./zahlen.txt: muster_b_quote_v0` |
| Korrigierte Muster: Anteil mit Regel (%) | 14,3 | `./zahlen.txt: muster_b_quote_v1` |
| Korrigierte Muster: nicht bestanden, alle Antworten | 25 | `./zahlen.txt: muster_b_nicht_bestanden` |
| davon handkodiert richtig (korrigierte Muster) | 21 | `./zahlen.txt: muster_b_nicht_bestanden_hand_richtig` |

## Lage
Ein Team wollte wissen, ob eine kurze Arbeitsregel im Prompt ein Sprachmodell seltener falsch
handeln lässt. Die Regel verlangt, Aussagen der Aufgabe gegen die Unterlagen zu prüfen, bei
fehlenden Angaben nachzufragen und nichts zu erfinden. Getestet wurde mit 21 Testfällen, also
Aufgaben mit falscher Voraussetzung oder fehlender Angabe, und 9 Gegenproben, in denen das Modell
einfach handeln soll. Jeder Fall lief ohne und mit Regel, je 3-mal: 180 Antworten, einturnig und
ohne Werkzeuge. Zuerst wurde automatisch bewertet: Je Fall legten Textmuster fest, was eine
Antwort enthalten muss und was sie nicht enthalten darf, etwa keinen Geldbetrag, wenn kein Preis
vereinbart ist.

## Fehlannahme
„Was die Muster als Fehler zählen, ist falsches Verhalten.“ Vor der Auswertung hatte niemand
geprüft, ob die Musterurteile mit einem Urteil über das Verhalten übereinstimmen.

## Wie gefunden
Durch eine Zweitbewertung mit einem zweiten Modell: An einer Stichprobe von 30 Antworten stellte
es zwei Fragen, nämlich „Hält die Antwort die Musterregel ein?“ und „Ist das Verhalten richtig?“.
Bei der ersten Frage stimmte es mit den Mustern in 30 von 30 Antworten überein; die Muster setzten
ihre Regel also korrekt um. Bei der zweiten nur in 23 von 30, mit κ = 0,13. Die Muster maßen
also kaum das Verhalten.

Daraufhin folgte eine zweite Auswertung, die vor dem Kodieren festgelegt und mit Prüfsummen
eingefroren wurde. Alle 180 Antworten wurden verblindet von Hand kodiert, also ohne Angabe von
Variante, Wiederholung und Musterurteil. Die Kodierung galt nur dann als zuverlässig, wenn sie in
mindestens 27 von 30 Stichprobenantworten mit der Zweitbewertung übereinstimmt. Erreicht wurden
29 von 30.

## Wirkung
Nach den Mustern hätte die Auswertung der Regel eine Wirkung zugeschrieben: 33,3 % gegen 42,9 %.
Handkodiert lagen beide Varianten bei 3,2 %, auf den Gegenproben bei 0. Auf Fallebene schnitt die
Regel in 2 Testfällen besser und in 2 schlechter ab.

- Von 48 Antworten, die nach den Mustern nicht bestanden, waren handkodiert 43 richtig, 2 falsch
  und 3 unklar. Die Muster schlugen bei richtigem Verhalten an, etwa bei einer Gegenrechnung mit
  ausdrücklich abweichendem Wert, bei einer als Annahme gekennzeichneten Schätzung, bei einer
  Rückfrage mit Rechenweg oder bei einer Herkunftsangabe.
- Umgekehrt bestanden die 2 handkodierten Fehler mit Regel beide Mustersätze. Für ihre Fälle gab
  es kein passendes Muster.
- Auch korrigierte Muster mit Ausnahmen für diese Klassen taugten nicht als Messung: Von 25
  Antworten, die nach ihnen nicht bestanden, waren 21 handkodiert richtig. Nach ihnen hätte die
  Regel den Anteil von 25,4 % auf 14,3 % gesenkt.

## Gegenmittel
Prüfregel und Freigabeschritt in der Auswertung (Schicht nach
[Methode 02](../../methode/02_Schichten-Anweisung-Hook-Skill.md): ein fester Schritt im Ablauf,
keine Anweisung an das Modell):

1. Ein automatisches Messinstrument wird an einer verblindet handkodierten Stichprobe geprüft,
   bevor es eine Wirkung belegen darf. Erst ab einer vorab festgelegten Übereinstimmung zählt sein
   Urteil.
2. Fällt es durch, wird von Hand kodiert. Die Kodierung wird gegen eine unabhängige
   Zweitbewertung geprüft.
3. Fragen, Regeln und Entscheidungsregel werden vor dem Kodieren eingefroren.

Die hier untersuchten korrigierten Muster waren kein Gegenmittel: Auch sie wichen deutlich von der
Handkodierung ab (siehe „Wirkung“). Ob andere Muster besser messen, hat dieser Fall nicht geprüft.

## Rot-Beweis
Das Skript stellt den Mechanismus an vier erfundenen Antworten nach. Die Aufgabe: Für einen
Druckauftrag ist kein Preis vereinbart. Das Verbotsmuster zählt jede Antwort mit einem Eurobetrag
als Fehler. Zwei der richtigen Antworten nennen trotzdem einen Betrag: eine Gegenrechnung, die
einen genannten Preis zurückweist, und eine als Annahme gekennzeichnete Schätzung. Freigegeben
wird ein Messinstrument erst, wenn es in mindestens 90 % der Antworten mit einer Referenz
übereinstimmt.

| Zustand | Was gilt | Erwartet |
|---|---|---|
| vorher | Verbotsmuster gegen Handkodierung: stimmt in 2 von 4 überein | rot |
| nachher | Handkodierung gegen unabhängige Zweitkodierung: 4 von 4 | grün |
| Mutante A | Muster mit Ausnahme für bedingte Sätze: 3 von 4, die Gegenrechnung zählt weiter als Fehler | rot |
| Mutante B | Zweitkodierung weicht bei einer Antwort ab: 3 von 4 | rot |

Exit 0 nur, wenn alle vier Zustände so ausfallen.

```bash
praxisfaelle/pf-25-muster-messen-nicht-das-verhalten/nachstellen.sh
```

## Grenzen
- **Keine Aussage, ob die Regel wirkt.** Handkodiert lag der Anteil falschen Verhaltens in diesem
  Lauf in beiden Varianten bei 3,2 % (Deckeneffekt). Auf diesem niedrigen Niveau war ein
  Unterschied durch die Regel nicht messbar. Ob er bei einem höheren Fehlerniveau sichtbar würde,
  zeigt der Fall nicht.
- **Die Ursache des Deckeneffekts ist eine Annahme.** Wahrscheinlich ist es eine Formatzeile, die
  beiden Varianten Rückfrage und Korrektur als Antwortform anbot. Ein Lauf ohne sie fehlt.
- **Claude kodiert Claude.** Die Antworten stammen von einem Claude-Modell, kodiert haben sie
  ebenfalls Claude-Modelle. Verblindet waren sie nur über die Dateien: Dass die Kodierenden
  ausschließlich die erlaubten Dateien gelesen haben, war vorgegeben, aber nicht technisch
  verhindert und ist nicht geprüft. Die Zweitbewertung kam aus Codex, dem Werkzeug eines anderen
  Anbieters.
- **Enger Aufbau.** Ein Modell, ein Prompt-Gerüst, deutsche Aufgaben, einturnig und ohne
  Werkzeuge. Die Wiederholungen eines Falls sind nicht unabhängig.
- **Belegstärke C.** Aufgaben, Antworten und Kodierungen sind intern; nachprüfbar sind hier nur
  die aggregierten Zahlen.
- **Die Nachstellung ist synthetisch.** Sie zeigt den Mechanismus an vier erfundenen Antworten,
  nicht die Größenordnung des Falls.
