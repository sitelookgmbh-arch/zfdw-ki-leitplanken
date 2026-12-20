---
sprint: 04
slug: raumbuchung-ueberschneidung
plan: docs/plan/PLAN.md
status: abgeschlossen
schutzbedarf: normal
umgebung: test
verantwortlich: Entwicklung
freigabe: Fachverantwortung Seminarbetrieb
---

# Sprint 04 — Raumbuchung: Überschneidungen abweisen

> **Frei erfundenes Beispiel.** Firma, Anwendung, Rollen, Buchungen, Termine, Zahlen und
> Testausgaben sind ausgedacht. Personen erscheinen nur als Rollen. Das Beispiel zeigt, wie eine
> ausgefüllte Datei nach [`vorlagen/sprint-NN.md`](../vorlagen/sprint-NN.md) am Ende eines
> Abschnitts aussieht.

**Übersicht für Entscheider.** *Geplant:* Die Raumbuchung eines Seminaranbieters weist Buchungen
ab, die sich mit einer bestehenden im selben Raum überschneiden. *Geliefert:* Abweisung beim
Anlegen und beim Verschieben, mit Nennung der kollidierenden Buchung; drei von vier Kriterien
sind belegt, eines davon erst nach einer Korrektur. *Offen:* Zwei Anfragen im selben Moment
sind nicht geprüft, weil die Testumgebung das nicht nachstellen kann; das folgt in Sprint 05.
*Bewusst ausgelassen:* ein Lasttest mit Bestandsgröße, Restrisiko niedrig, abgenommen von der
Fachverantwortung. *Freigegeben:* vor Beginn von der Fachverantwortung Seminarbetrieb, das
offene Kriterium von der technischen Leitung als Risiko abgenommen.

## 1. Auftrag

Nach diesem Abschnitt weist die Raumbuchung eine neue oder verschobene Buchung ab, wenn sie
sich zeitlich mit einer bestehenden Buchung desselben Raums überschneidet, und nennt der
buchenden Person den belegten Zeitraum. Bisher fiel eine Doppelbuchung erst am Seminartag auf.

## 2. Schnitt

**Enthalten**
- Prüfung auf Überschneidung beim Anlegen und beim Verschieben einer Buchung
- Fehlermeldung mit Raum und Zeitraum der kollidierenden Buchung
- Tests mit synthetischen Buchungen

**Ausdrücklich nicht enthalten**
- Bereinigung bereits bestehender Doppelbuchungen im Bestand: braucht eine Fachentscheidung je Fall, eigener Abschnitt
- Serienbuchungen (wöchentlich wiederkehrende Termine)
- Benachrichtigung per E-Mail an die Person, deren Buchung kollidiert
- Änderungen an der Rechteverwaltung

## 3. Schutzbedarf und Datenklassen

| Klasse | Was | Regel |
|---|---|---|
| **A** — reale Sach- und Geschäftsdaten | Buchungsbestand des Seminarbetriebs | nicht angefasst |
| **B** — reale Personendaten | Namen der buchenden Personen | nicht angefasst |
| **C** — synthetische Daten | erfundene Räume R1 bis R3 und erfundene Zeiträume in `tests/fixtures/` | versioniert |

- [x] Dieser Abschnitt berührt **keine** Daten der Klassen A oder B.
- [ ] Er berührt Klasse A oder B: nicht zutreffend, siehe oben.

## 4. Write-Scope — wer schreibt was

| Pfad / Muster | Schreiber | Schutzbedarf | Guard |
|---|---|---|---|
| `src/buchung/ueberschneidung.py` (neu) | Assistent | normal | — |
| `src/buchung/dienst.py` | Assistent | normal | — |
| `src/web/fehlermeldungen.py` | Assistent | normal | — |
| `tests/buchung/test_ueberschneidung.py` (neu) | Assistent | normal | — |
| `tests/fixtures/buchungen_synthetisch.json` (neu) | Assistent | normal | pre-commit: Daten-Guard, nur synthetische Daten |
| `docs/decisions/2026-11-10-angrenzende-buchungen.md` (neu) | Entwicklung | normal | — |
| `docs/plan/sprint-04-raumbuchung-ueberschneidung.md` | Entwicklung | normal | — |

`src/web/fehlermeldungen.py` stand zu Beginn nicht in der Liste. Der Assistent hielt am 10.11.
an und meldete `außerhalb des Write-Scope`; die Entwicklung hat die Zeile nachgetragen.

## 5. Zugänge und Geheimnisse

| Gebraucht wird | Wer erteilt | Wie lange |
|---|---|---|
| — | — | — |

- [x] Es werden **keine** zusätzlichen Zugänge gebraucht.

## 6. Änderungsklasse und Freigabe

Diese Änderung ist: **Normal**. Freigegeben durch **Fachverantwortung Seminarbetrieb** am **09.11.2026**, vor Beginn.

## 7. Nachweise

| # | Kriterium | Beleg | Liegt wo |
|---|---|---|---|
| 1 | Gegeben Raum R2 ist am 16.11. von 09:00 bis 12:00 gebucht, wenn eine Buchung für R2 von 11:00 bis 13:00 angelegt wird, dann wird sie abgewiesen, die Meldung nennt 09:00–12:00, und im Bestand steht weiter eine Buchung. | Testausgabe `test_anlegen_ueberschneidung` bestanden | `docs/plan/sprint-04/belege/pytest-2026-11-12.txt` |
| 2 | Gegeben Raum R2 ist am 16.11. von 09:00 bis 12:00 gebucht, wenn eine Buchung für R2 von 12:00 bis 14:00 angelegt wird, dann wird sie angenommen. | **Erst nach Korrektur belegt.** Erster Lauf am 11.11. rot: Der Vergleich nutzte `<=` und wertete das gemeinsame Ende als Überschneidung. Nach Korrektur Lauf am 12.11. bestanden. | `docs/plan/sprint-04/belege/pytest-2026-11-11-rot.txt`, `pytest-2026-11-12.txt` |
| 3 | Gegeben R2 hat Buchungen von 09:00 bis 12:00 und von 13:00 bis 15:00, wenn die zweite auf 11:00 bis 13:00 verschoben wird, dann wird das abgewiesen, und die zweite Buchung bleibt bei 13:00 bis 15:00. | Testausgabe `test_verschieben_ueberschneidung` bestanden | `docs/plan/sprint-04/belege/pytest-2026-11-12.txt` |
| 4 | Gegeben R3 ist am 16.11. frei, wenn zwei Personen im selben Moment überlappende Buchungen für R3 anlegen, dann wird höchstens eine angenommen. | **Offen.** Die Testumgebung arbeitet mit einer Datenbank ohne gleichzeitige Schreibzugriffe; der Fall lässt sich dort nicht nachstellen. Risikoabnahme siehe Abschnitt 9. | — |

## 8. Verifikation

```
pytest tests/buchung -q
# 11.11.: 1 failed, 13 passed   (Kriterium 2 rot)
# 12.11.: 14 passed
```

- Testumgebung, Testfrage „stimmt die Fachlogik“: die Testzeilen oben, dazu ein Durchgang im
  Browser auf dem Auslieferungsstand der Testumgebung (kein Entwicklungsserver). Geprüft wurde
  die sichtbare Meldung und danach die Buchungsliste von R2, nicht nur der Statuscode der Antwort.
- Integrationsumgebung, Testfrage „hält die Prüfung bei gleichzeitigen Anfragen“: offen,
  Kriterium 4, geplant für Sprint 05.

## 9. Abweichungen und Risikoabnahme

| Datum | Ausgelassen | Begründung | Restrisiko | Abgenommen von |
|---|---|---|---|---|
| 12.11.2026 | Lasttest der Prüfung mit einem Bestand in Originalgröße | Der Bestand liegt nur als Klasse A vor; ein synthetischer Bestand in passender Größe fehlt. Die Prüfung fragt je Raum und Tag ab, nicht den ganzen Bestand. | niedrig | Fachverantwortung Seminarbetrieb |
| 12.11.2026 | Prüfung gleichzeitiger Anfragen (Kriterium 4) in diesem Abschnitt | In der Testumgebung nicht nachstellbar, siehe Abschnitt 7. Bis Sprint 05 kann bei zwei Anfragen im selben Moment eine Doppelbuchung entstehen, wie bisher auch. | mittel | Technische Leitung |

## 10. Auditspur — was liegen bleibt

- [x] Entscheidung von Tragweite → `docs/decisions/2026-11-10-angrenzende-buchungen.md`
- [ ] Störung, Fehlschlag, Rückbau: nicht zutreffend, im Abschnitt trat keine Störung auf.
- [ ] Protokollierung angefasst: nicht zutreffend, die Protokollierung blieb unverändert.
- [x] Diese Sprint-Datei bleibt unverändert liegen.

## 11. Versions-Relevanz

`minor` — neues, für Nutzer sichtbares Verhalten: Überschneidende Buchungen werden abgewiesen.

**Changelog-Notiz:** Die Raumbuchung weist neue oder verschobene Buchungen ab, die sich mit einer
bestehenden Buchung desselben Raums überschneiden, und nennt den belegten Zeitraum. Angrenzende
Buchungen (Ende der einen gleich Beginn der anderen) bleiben möglich.

## 12. Ergebnis

Kriterien 1 und 3 belegt, Kriterium 2 nach einer Korrektur am Vergleichsoperator belegt,
Kriterium 4 offen, weil die Testumgebung gleichzeitige Schreibzugriffe nicht abbildet. Der
Write-Scope wurde einmal erweitert (Abschnitt 4). Folgepunkte: Kriterium 4 in Sprint 05 in der
Integrationsumgebung; Bereinigung des Altbestands als eigener Abschnitt, Fachentscheidung offen.

**Implementierungsnotizen:**

- **Verworfen:** eine Sperre direkt in der Datenbank. Die Datenbank der Testumgebung kennt sie nicht, das Verhalten wäre je Umgebung verschieden.
- **Annahme ohne Beleg:** Der Altbestand speichert Zeiten in derselben Zeitzone wie neue Buchungen. Nicht nachgesehen, weil der Bestand Klasse A ist.
- **Bewusst weggelassen:** die Bereinigung bestehender Doppelbuchungen, siehe Schnitt.

## 13. Menschliche Entscheidungen

**Angrenzende Buchungen** (Ende der einen gleich Beginn der anderen)
- Optionen: erlauben · nur mit Puffer von 15 Minuten · verbieten
- Abwägung: Ein Puffer gibt Zeit zum Raumwechsel, nimmt aber Kapazität; im Bestand liegen Seminare häufig direkt hintereinander.
- Empfehlung: erlauben, einen Puffer später als Einstellung je Raum prüfen.
- Entscheidung: erlauben, ohne Puffer. Fachverantwortung Seminarbetrieb, 10.11.2026.

**Risiko gleichzeitiger Anfragen bis Sprint 05**
- Optionen: Abschnitt offen halten, bis die Integrationsumgebung bereitsteht · mit offenem Kriterium abschließen und das Risiko abnehmen
- Abwägung: Das Risiko bestand schon vor diesem Abschnitt; die Kriterien 1 bis 3 sind unabhängig davon belegt.
- Empfehlung: abschließen, Kriterium 4 als ersten Punkt in Sprint 05.
- Entscheidung: abschließen, Risiko abgenommen. Technische Leitung, 12.11.2026.
