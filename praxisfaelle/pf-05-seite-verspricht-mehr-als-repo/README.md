# PF-05: Eine Beschreibung, die mehr Schutz verspricht, als geprüft ist, fällt erst auf, wenn ein Check jede Aussage einem laufenden Test zuordnet

> **Für Entscheider:** Woran merken wir, dass unsere eigene Beschreibung mehr verspricht, als
> unsere Tests prüfen? Nicht am Lesen und nicht am grünen Build, sondern an einem Check, der jede
> Schutzaussage einem Test zuordnet und ihn ausführt. Der Fall spricht für diesen Abgleich, nicht
> dafür, dass ein Check jede überzogene Formulierung findet: Er sieht nur Aussagen in der
> festgelegten Form.

| Feld | Wert |
|---|---|
| Fall-ID | PF-05 |
| Klasse | K9 Selbstauskunft statt Messung (siehe [README](../README.md#klassen)) |
| Methode(n) | [05 Verifikation statt Behauptung](../../methode/05_Verifikation-statt-Behauptung.md) |
| These(n) | Eine Schutzaussage ohne zugeordneten, laufenden Test ist unbelegt (stützt) |
| Untersuchung | keine |
| Belegstärke | **A** reproduzierbar mit einem Befehl |
| Stand | 16.12.2026 |
| Verfallsdatum | sobald sich die Form der Schutzaussagen oder der Aufbau des Aussagen-Checks ändert |

## Lage
Eine öffentliche Beschreibung (Startseite, README) nennt, wogegen ein Werkzeug schützt. Das
Werkzeug selbst entwickelt sich in einem anderen Repo weiter, teils durch Coding-Agenten. Die
Beschreibung wird seltener angefasst als der Code.

## Fehlannahme
„Was beschrieben ist, ist auch geprüft.“ Beschreibung und Tests wurden getrennt gepflegt;
niemand hat Aussage für Aussage nachgesehen, ob ein Test sie trägt.

## Wie gefunden
Bei einem Live-Abgleich der veröffentlichten Seite mit dem aktuellen Stand des Repos: Die Seite
sagte ohne Einschränkung, dass das Werkzeug blockt, und nannte Zahlen ohne Stand.

## Wirkung
Leser hätten sich auf einen Schutz verlassen, den das Repo nicht belegt. Für eine Seite, die
selbst „Verifikation statt Behauptung“ vertritt, ist das der genaue Gegenfall.

## Gegenmittel
Werkzeug und Prüfregel (Schicht: CI-Check nach
[Methode 02](../../methode/02_Schichten-Anweisung-Hook-Skill.md)): Die Aussage wird sofort auf
das Belegte beschränkt. Danach gleicht ein Check bei jedem Lauf jede Schutzaussage mit einem Test
ab und führt ihn aus; Zahlen tragen einen Stand und werden gegen einen echten Lauf geprüft.

## Rot-Beweis
Das Skript baut ein synthetisches Mini-Repo: eine kleine Sperre für zerstörerische Befehle, eine
README mit Schutzaussagen, eine Testliste und den Aussagen-Check. Es durchläuft vier Zustände:

| Zustand | Was gilt | Erwartet |
|---|---|---|
| vorher | README verspricht drei Sperren, getestet und gesperrt sind zwei | rot |
| nachher | README auf das Geprüfte beschränkt | grün |
| Mutante A | ein Test fehlt wieder | rot |
| Mutante B | die Sperre lässt einen getesteten Befehl durch | rot |

Exit 0 nur, wenn alle vier Zustände so ausfallen.

```bash
praxisfaelle/pf-05-seite-verspricht-mehr-als-repo/nachstellen.sh
```

## Grenzen
- Der Check erkennt nur Aussagen in der festgelegten Form („- blockt: …“). Eine überzogene
  Formulierung im Fließtext findet er nicht; die liest weiter ein Mensch.
- Ein Test, der zur Aussage passt, kann selbst zu schwach sein. Das zeigt Mutante B nur für den
  Fall, dass die Sperre den getesteten Befehl gar nicht mehr sperrt.
- Das Mini-Repo ist synthetisch. Es stellt die Fehlerklasse nach, nicht das ursprüngliche Werkzeug.
