# Untersuchungen

Die Methoden in `methode/` sagen, was wirken soll. Die Untersuchungen hier messen, ob es wirkt:
mit Rohdaten, einem Skript je Zahl und benannten Grenzen. Aufbau jeder Untersuchung:
[VORLAGE.md](VORLAGE.md).

| | Frage | Stand |
|---|---|---|
| [U1](u1-guard-haertung/README.md) | Welche Klassen von Umgehungen findet ein KI-Review an einem Guard, der Befehle nach Wortlaut prüft, und schließt eine Positivliste der Befehlsformen eine ganze Klasse? | gültig, Stand 13.12.2026 |
| U2 | Was sperren die Sandbox-Voreinstellungen von Coding-Agenten tatsächlich? | geplant |
| U3 | Altern Korrekturregeln für Assistenten beim Modellwechsel? | geplant |
| U4 | Wie zuverlässig behandeln Agenten Fremdtext als Daten (Methode 10)? | geplant |
| U5 | Was findet ein zweites Modell im Review, das das erste übersieht? | geplant |
| U6 | Welche Anforderungen aus Normen und Regelwerken unterstützen die Methoden technisch, mit welchem Testfall belegt? | geplant |

Jede Untersuchung trägt ein Statusfeld (`gueltig`, `update-ausstehend`, `verfallen`) und ein
Verfallsdatum. Eine verfallene Untersuchung bleibt als historischer Stand stehen.

## Prüfen

```bash
python3 untersuchungen/u1-guard-haertung/messung/auswerten.py --pruefen   # Zahlen passen zu den Rohdaten
python3 untersuchungen/u1-guard-haertung/messung/test_u1.py              # Rot-Beweis der Werkzeuge
python3 untersuchungen/u1-guard-haertung/messung/t3_pruefen.py           # keine Spuren des internen Betriebs
```
