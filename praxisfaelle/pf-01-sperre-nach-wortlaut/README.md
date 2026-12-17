# PF-01: Eine Sperre nach Wortlaut wird über gleichwertige Schreibweisen umgangen; erst eine Positivliste der Befehlsformen schloss diese Klassen

> **Für Entscheider:** Hält eine Sperre, die gefährliche Befehle an ihrem Wortlaut erkennt?
> In unserem Fall nicht: Ein KI-Review fand Runde um Runde neue Schreibweisen, bis die Sperre nur
> noch ausdrücklich gelistete Befehlsformen zuließ; danach kamen aus den Klassen „Befehlsform“ und
> „Umgebung“ keine Umgehungen mehr. Das spricht für Positivlisten, nicht dafür, dass die Sperre
> danach dicht ist oder dass eine bestimmte Zahl von Review-Runden genügt.

| Feld | Wert |
|---|---|
| Fall-ID | PF-01 |
| Klasse | K1 Form statt Wirkung (siehe [README](../README.md#klassen)) |
| Methode(n) | [04 Deterministische Guards](../../methode/04_Deterministische-Guards.md), [05 Verifikation statt Behauptung](../../methode/05_Verifikation-statt-Behauptung.md) |
| These(n) | Sperren, die nach Wortlaut prüfen, werden umgangen; eine Positivliste mit Wirkungsprüfung schließt ganze Klassen (stützt) |
| Untersuchung | [U1](../../untersuchungen/u1-guard-haertung/README.md), dieser Fall ist ihr Gegenstand |
| Belegstärke | **A** reproduzierbar mit einem Befehl |
| Stand | 16.12.2026; Zahlen aus den Ergebnisdateien von U1 |
| Verfallsdatum | wie U1: sobald der Guard seine Erkennungslogik grundlegend ändert oder ein neuer Befund in den Klassen „Befehlsform“ oder „Umgebung“ auftritt |

Diese Fallkarte ist die Kurzfassung für Entscheider. Den Nachweis führt U1 mit Rohdaten,
Kodierbuch und Messskripten; eine zweite Nachstellung gibt es bewusst nicht, damit keine zweite
Fassung entsteht, die von U1 abweicht.

## Zahlen

Jede Zahl stammt aus den Ergebnisdateien von U1; `python3 praxisfaelle/pruefen.py` gleicht die
Tabelle mit ihnen ab.

| Zahl | Wert | Quelle |
|---|---|---|
| Review-Runden | 18 | `auswertung.txt: runden` |
| Befunde | 72 | `auswertung.txt: befunde` |
| davon als Umgehung kodiert | 32 | `auswertung.txt: umgehungen` |
| Runden vor der Positivliste | 11 | `auswertung.txt: anzahl(runden_ohne_positivliste)` |
| Umgehungen vor der Positivliste | 17 | `auswertung.txt: umgehungen_ohne_positivliste` |
| Runden mit Positivliste | 7 | `auswertung.txt: anzahl(runden_mit_positivliste)` |
| Umgehungen mit Positivliste | 15 | `auswertung.txt: umgehungen_mit_positivliste` |
| davon in den Klassen „Befehlsform“ und „Umgebung“ | 0 | `auswertung.txt: umgehungen_mit_positivliste_K1∪K3` |
| Mutanten im Rot-Beweis zu Beginn | 17 | `mutantenkurve.txt: Basis: mutanten_guard` |
| Mutanten im Rot-Beweis am Ende (Guard und Prüfwerkzeuge) | 53 | `mutantenkurve.txt: Merge #26: mutanten_guard+mutanten_werkzeug` |

## Lage
Ein Coding-Agent arbeitet in einem Repo mit geschützten Dateien. Ein Hook vor jedem
Shell-Befehl soll verhindern, dass der Agent diese Dateien in Git aufnimmt. Die erste Fassung der
Sperre erkannte die gefährlichen Befehle an ihrem Wortlaut.

## Fehlannahme
„Die Sperre kennt die gefährlichen Befehle, also hält sie.“ Git und die Shell kennen für dieselbe
Wirkung viele Schreibweisen: andere Optionen, Umgebungsvariablen, Pfadangaben, Aliase.

## Wie gefunden
Zwei KI-Prüfer haben die Sperre in vielen Runden statisch geprüft und Runde um Runde neue
Umgehungen gemeldet. Aus den Umgehungen wurden Testfälle und Mutanten für den Rot-Beweis; die
Zahl der Mutanten wuchs mit (siehe [Zahlen](#zahlen)).

## Wirkung
Solange die Sperre nach Wortlaut prüfte, schloss jede Fixrunde einzelne Schreibweisen, nicht die
Klasse. Geschützte Dateien hätten über eine noch nicht gelistete Schreibweise ins Repo gelangen
können.

## Gegenmittel
Hook (Schicht: deterministischer Code nach [Methode 02](../../methode/02_Schichten-Anweisung-Hook-Skill.md)):
Die Sperre lässt nur ausdrücklich gelistete Befehlsformen zu und sperrt alles andere. Dazu ein
Rot-Beweis, der jede bekannte Umgehung als Mutante führt. Code und Grenzen:
[`hooks/guard-geschuetzte-daten.sh`](../../hooks/guard-geschuetzte-daten.sh),
[`hooks/README.md`](../../hooks/README.md#grenzen).

## Rot-Beweis
Das Skript baut absichtlich kaputte Fassungen der Sperre und der Prüfwerkzeuge (Mutanten), jede
der Rückfall auf einen Fehler, den die Sperre hatte oder haben könnte. Die Testsuite ist gegen die
unveränderte Sperre grün und muss jede Mutante rot machen; bleibt sie bei einer grün, fehlt ein
Testfall.

```bash
hooks/tests/rot-beweis.sh
```

Die Zahlen von U1 rechnet nach:

```bash
python3 untersuchungen/u1-guard-haertung/messung/auswerten.py --pruefen
```

## Grenzen
- Ein Fall, ein Guard, zwei Prüfmodelle; die Prüfer haben statisch geprüft. Durch Ausführung
  nachvollzogen sind nur die Fälle der Gegenprobe in U1.
- Nach der Positivliste kamen weiter Umgehungen, nur in anderen Klassen (Expansion, Zustand,
  Messung, Fehlerbehandlung). Die Sperre ist eine Schicht, keine Sicherung.
- Wie viele Runden genug sind, zeigt der Fall nicht.
- `hooks/tests/rot-beweis.sh` braucht die Git-Historie bis `e983bd6`. Reproduzierbar ist der
  Rot-Beweis nur in einem vollständigen Klon, nicht in einem flachen Klon oder einer Archivkopie.
