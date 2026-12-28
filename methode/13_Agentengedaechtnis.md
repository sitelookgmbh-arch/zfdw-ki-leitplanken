# 13 — Agentengedächtnis: Einträge sind Behauptungen mit Verfallsdatum

> **Kurz:** Ein Agentengedächtnis steuert spätere Entscheidungen, ohne dass sich das Modell ändert. Deshalb braucht jeder Eintrag eine Herkunft, eine Geltungsdauer und einen Weg, ihn wieder loszuwerden.

## Das Problem

Viele Assistenten legen Notizen an, die sie in späteren Sitzungen wieder lesen. Das spart Wiederholungen. Es heißt aber auch: Ein falscher oder veralteter Eintrag kann spätere Entscheidungen beeinflussen; am Ergebnis allein ist das oft schwer zu erkennen.

Ein Aufsatz im European Journal of Risk Regulation behandelt das Gedächtnis deshalb als Teil des Systems und beschreibt typische Fehlerbilder, darunter vergiftete Einträge, veraltetes Wissen, wirkungslosen Widerruf und verlorene Herkunft ([Brobbey 2026](https://doi.org/10.1017/err.2026.10159)). Das ist eine rechtswissenschaftliche Einordnung, keine Messung.

## Die Regel

**1. Festlegen, wer schreiben darf.** Text aus Mails, Webseiten und fremden Dokumenten wird nicht ungeprüft zum Eintrag. Jede Änderung ist im Verlauf nachvollziehbar.

**2. Die Herkunft je Eintrag festhalten.** Ein Eintrag nennt ein Datum und eine Fundstelle außerhalb des Gedächtnisses, etwa eine Notiz, eine Änderung im Repo oder eine Sitzung. Ein Verweis auf einen anderen Eintrag zählt nicht, sonst belegt sich das Gedächtnis selbst.

**3. Geltung und Nachprüfung festlegen.** Ein Eintrag trägt ein Ablauf- oder Prüfdatum. Wer ihn verwendet, prüft vorher, ob die genannte Datei oder Einstellung noch existiert.

**4. Widerrufen heißt ändern oder löschen.** Ein Gegeneintrag reicht nicht, weil der alte Eintrag daneben stehen bleiben kann. Nach dem Löschen wird gesucht, wo der Inhalt noch steht oder worauf noch verwiesen wird. Welcher Eintrag eine bestimmte Entscheidung beeinflusst hat, lässt sich damit nicht nachweisen.

**5. Grenzen zwischen Kunden und Aufgaben ziehen.** Vor dem Eintrag steht die Frage, in welchen anderen Zusammenhängen er mitgelesen wird. Kundenwissen gehört nicht in ein Gedächtnis, das für alle Arbeiten gilt.

## Was die Forschung dazu zeigt

Chen u. a. ([ISSTA 2026](https://doi.org/10.1145/3832170)) haben Chat-Assistenten einen unsicheren Eintrag ins Gedächtnis gelegt. Der Anteil verwundbaren Codes stieg in allen 20 Kombinationen des Versuchs, um 2,7 bis 50,3 Prozentpunkte. Ein neuer, abweichender Eintrag ersetzte den alten nicht, und der alte wirkte weiter. Nur ein ausdrücklicher Widerspruch half; bei einem der zwei geprüften Assistenten blieb der alte Eintrag trotzdem gespeichert. Grenze: Geprüft wurden Chat-Assistenten, keine Coding-Agenten und kein Claude.

## Unser eigenes Gedächtnis, nachgezählt

Wir haben die fünf Fragen an unser eigenes Agentengedächtnis gestellt ([Untersuchung U10](../untersuchungen/u10-agentengedaechtnis/README.md)). Stand: 20. Dezember 2026, 208 Einträge. Einer davon hat keine Kopfdaten und lässt sich nicht auswerten, die Anteile beziehen sich auf 207.

| Frage | Ergebnis |
|---|---|
| Begründungsmarke im Text erkannt | 117 von 207 |
| Herkunftshinweis erkannt: Datum und möglicher Verweis auf eine Quelle außerhalb des Gedächtnisses | **84 von 207** |
| Ablauf- oder Prüfdatum in den Feldern `gueltig_bis` oder `pruefen_am` | **0 von 207** |
| Nennt einen Dateipfad, der am Tag der Zählung auf unserem Rechner nicht existierte | **15 von 71** Einträgen mit solchen Angaben |
| Einträge je angelegt / davon gelöscht | 298 / 90 |

**Der wunde Punkt ist die Geltung:** Kein Eintrag trägt in einem dieser beiden Felder ein Datum. Andere Feldnamen und Fristen im Fließtext haben wir nicht gezählt.

**Gelöscht heißt selten widerrufen.** Die 90 Löschungen verteilen sich so:

| Grund | Anzahl |
|---|---|
| In ein getrenntes Archiv verschoben, das nicht mehr mitgelesen wird | 46 |
| Inhalt stand schon woanders | 21 |
| Mit einem anderen Eintrag zusammengelegt | 19 |
| Als veraltet gelöscht (von uns als Widerruf gezählt) | 2 |
| Nicht zuordenbar | 2 |

Verweise auf gelöschte Einträge, die heute noch im Gedächtnis stehen: **25**

Zur fünften Frage, der Trennung zwischen Kunden, veröffentlichen wir das Verfahren, aber nicht das Ergebnis.

## Grenzen

- Es ist ein einziges Gedächtnis aus einem Betrieb. Ein Vergleich fehlt, deshalb sagen die Zahlen nicht, ob sie gut oder schlecht sind.
- Ein erkannter Herkunftshinweis macht einen Eintrag nicht richtig. Bei Sitzungen und Notizen prüft das Skript, ob die Datei vorhanden ist, bei PRs und Commits nur die Schreibweise. Ob die Quelle die Aussage trägt, ist im Einzelfall zu prüfen.
- Die Gründe der Löschungen stammen aus unseren eigenen Unterlagen: 42 aus einer Aufräumliste, 46 aus dem Abgleich mit dem Archiv. Eingeordnet hat sie ein KI-Assistent.
- Ob ein gelöschter Eintrag noch nachwirkt, haben wir nicht gemessen.
- Die Zahlen kann von außen niemand nachrechnen, weil das Gedächtnis privat ist. Prüfbar ist das [Zählskript](../untersuchungen/u10-agentengedaechtnis/messung/README.md) an einem erfundenen Testbestand.

## Prüfen

- [ ] Ist festgelegt, wer Einträge anlegen und ändern darf?
- [ ] Nennt jeder Eintrag ein Datum und eine Fundstelle außerhalb des Gedächtnisses?
- [ ] Trägt jeder Eintrag ein Ablauf- oder Prüfdatum?
- [ ] Wird beim Widerruf geändert oder gelöscht, und werden Restverweise gesucht?
- [ ] Ist geklärt, welche Einträge in welchen Zusammenhängen mitgelesen werden?
