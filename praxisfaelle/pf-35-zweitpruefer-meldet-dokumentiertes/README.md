# PF-35: Ein zweites Prüfmodell will einen Fehler beheben, der keiner ist

> **Für Entscheider:** Soll man einem zweiten KI-Modell folgen, wenn es einen Fehler meldet? Erst
> nach Abgleich mit Dokumentation und Test. Der Fall spricht nicht gegen den Einsatz eines zweiten
> Modells.

| Feld | Wert |
|---|---|
| Fall-ID | PF-35 |
| Klasse | K9 Selbstauskunft statt Messung (siehe [README](../README.md#klassen)) |
| Methode(n) | [05 Verifikation statt Behauptung](../../methode/05_Verifikation-statt-Behauptung.md) |
| These(n) | Auch ein zweites Prüfmodell meldet Falsches (stützt) |
| Untersuchung | keine |
| Belegstärke | **A** reproduzierbar mit einem Befehl |
| Stand | 29.12.2026 |
| Verfallsdatum | sobald ausgezählt ist, wie viele Befunde eines zweiten Modells dem Abgleich mit Dokumentation und Test nicht standhalten |

## Lage
Ein zweites Modell prüft eine veröffentlichte Seite und das zugehörige Prüfskript. Das Skript
vergleicht Angaben auf der Seite mit den Daten; ein Prüfschlüssel an jeder Angabe sagt, womit.

## Fehlannahme
„Was dem Prüfer seltsam vorkommt, ist ein Fehler.“ Der Prüfer hielt ein Zeichen in einem
Prüfschlüssel für einen Tippfehler. Es ist eine dokumentierte Schlüsselform und fordert die Anzahl
der Einträge statt der Einträge an. Außerdem verortete er das Zeichen falsch: im Attributnamen
statt im Attributwert.

## Wie gefunden
Durch den Abgleich des Befunds mit der Dokumentation des Prüfskripts, bevor etwas geändert wurde.

## Wirkung
Keine, der Befund wurde verworfen. Bei Übernahme wäre die Prüfung laut rot geworden, nicht still:
Sie hätte die Liste der Einträge mit der Zahl auf der Seite verglichen.

## Gegenmittel
Freigabeschritt (Schicht: Prüfregel im Ablauf nach
[Methode 02](../../methode/02_Schichten-Anweisung-Hook-Skill.md)): Befunde eines zweiten Modells
sind Hinweise. Vor einer Änderung werden sie gegen Dokumentation und Test geprüft.

## Rot-Beweis
Das Skript baut ein synthetisches Mini-Repo: erfundene Daten, eine Seite mit einer Zahl und ein
kleines Prüfskript. Dessen Schlüssel `holzarten` steht für die Einträge, `holzarten#` für ihre
Anzahl. Es durchläuft vier Zustände:

| Zustand | Was gilt | Erwartet |
|---|---|---|
| 1 Ausgangslage | Zeichen im Schlüssel, die Zahl stimmt | grün |
| 2 „Korrektur“ | Zeichen entfernt, verglichen wird die Liste statt der Anzahl | rot |
| 3 zurück | Zeichen wieder da | grün |
| 4 Mutante | Zeichen da, die Zahl auf der Seite ist falsch | rot |

Exit 0 nur, wenn alle vier Zustände so ausfallen.

```bash
praxisfaelle/pf-35-zweitpruefer-meldet-dokumentiertes/nachstellen.sh
```

## Grenzen
- Ein Einzelfall eines Modells, keine Aussage über Modelle allgemein.
- Ob ein zweites Modell findet, was das erste übersieht, zeigt dieser Fall nicht.
- Die Nachstellung zeigt den Mechanismus, nicht den echten Vorgang: Sie führt die vorgeschlagene
  Änderung aus, kein Modell.
