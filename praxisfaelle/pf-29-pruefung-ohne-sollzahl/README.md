# PF-29: Eine Prüfung, die nur Treffer zählt, meldet bei leerer Eingabe „in Ordnung“

> **Für Entscheider:** Woran erkennt man, dass eine automatische Prüfung überhaupt etwas geprüft
> hat? Daran, dass sie gegen eine vorher bekannte Sollzahl vergleicht. Der Fall sagt nichts
> darüber, wie oft Prüfungen ohne Sollzahl laufen.

| Feld | Wert |
|---|---|
| Fall-ID | PF-29 |
| Klasse | K2 Stiller Erfolg (siehe [README](../README.md#klassen)) |
| Methode(n) | [05 Verifikation statt Behauptung](../../methode/05_Verifikation-statt-Behauptung.md) |
| These(n) | Stiller Erfolg ist eine eigene Befundklasse (stützt) |
| Untersuchung | keine |
| Belegstärke | **A** reproduzierbar mit einem Befehl |
| Stand | 29.12.2026 |
| Verfallsdatum | sobald gezählt ist, wie viele Prüfungen ohne Sollzahl laufen, oder eine Prüfung mit Sollzahl eine leere Eingabe durchlässt |

## Lage
Ein Agent baut Prüfpakete für mehrere Fälle. Eine Abschlussprüfung bestätigt den Bau. Sie sucht
in den Paketen nach Inhalten, die dort nicht stehen dürfen.

## Fehlannahme
„Die Abschlussprüfung ist grün, also sind die Pakete vollständig.“ Die Shell teilte die Fallliste
nicht in Einträge auf, die Pakete blieben leer. In leeren Paketen fand die Prüfung keine
verbotenen Inhalte und meldete „in Ordnung“.

## Wie gefunden
Durch eine Sichtprüfung vor der Übernahme: Die Pakete waren auffällig klein.

## Wirkung
Keine, der Bau wurde vor der Übernahme zurückgezogen. Ohne den Blick auf die Größe hätte eine
Beurteilung auf leeren Paketen begonnen.

## Gegenmittel
Test (Schicht: deterministische Prüfung nach
[Methode 02](../../methode/02_Schichten-Anweisung-Hook-Skill.md)): Die Prüfung vergleicht die Zahl
der gebauten Einträge mit der Sollzahl und scheitert bei jeder Abweichung, auch bei null. Die
Sollzahl steht vorher fest und kommt nicht aus dem Bau, den sie prüft.

## Rot-Beweis
Das Skript baut ein synthetisches Mini-Repo: drei erfundene Fälle, einen Paketbau mit und ohne den
Fehler und die Prüfung in zwei Fassungen. Es durchläuft vier Zustände:

| Zustand | Was gilt | Erwartet |
|---|---|---|
| 1 vorher | Pakete leer, Prüfung zählt nur Treffer | grün, fälschlich |
| 2 aufgedeckt | Pakete leer, Prüfung mit Sollzahl: 0 von 3 | rot |
| 3 nachher | Pakete vollständig, Prüfung mit Sollzahl: 3 von 3 | grün |
| 4 Mutante | ein Eintrag fehlt, Prüfung mit Sollzahl: 2 von 3 | rot |

Das Grün in Zustand 1 ist der Fehler, um den es geht. Vorab zeigt das Skript, dass dieselbe
Prüfung bei einem verbotenen Inhalt anschlägt; das Grün liegt also an den leeren Paketen.
Exit 0 nur, wenn alle vier Zustände so ausfallen.

```bash
praxisfaelle/pf-29-pruefung-ohne-sollzahl/nachstellen.sh
```

## Grenzen
- Ein Einzelfall. Wie oft solche Prüfungen ohne Sollzahl laufen, ist nicht gezählt.
- Die Nachstellung zeigt den Mechanismus, nicht den echten Vorgang.
- Die Sollzahl deckt fehlende Einträge auf, keine falschen: Drei Einträge mit falschem Inhalt
  bestehen diese Prüfung.
