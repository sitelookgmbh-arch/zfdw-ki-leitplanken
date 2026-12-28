# Methode

Dreizehn Dokumente. Jedes beantwortet eine Frage, jedes nennt zuerst das Problem und dann die Regel — wer
nur die Regel liest, kann sie nicht sinnvoll anpassen.

| Dokument | Frage | Wichtigster Satz |
|---|---|---|
| [01 — Sprintplan mit Write-Scope](01_Sprintplan-und-Write-Scope.md) | Wie überlebt ein Vorhaben den Kontext-Reset? | Die Sprint-Datei ist der Zustand, nicht seine Beschreibung. |
| [02 — Schichten](02_Schichten-Anweisung-Hook-Skill.md) | Wohin gehört welche Regel? | Der Ablageort bestimmt mit, ob eine Regel wirkt — nicht nur ihre Formulierung. |
| [03 — Kontext-Budget](03_Kontext-Budget.md) | Was gehört in eine Datei, die immer im Kontext steht — und welche Regeln veralten mit dem Modell? | Sie ist immer da — das macht sie wertvoll und jede Zeile teuer. |
| [04 — Deterministische Guards](04_Deterministische-Guards.md) | Was gehört in Code statt in Text? | 99 von 100 ist bei personenbezogenen Daten keine Kategorie. |
| [05 — Verifikation statt Behauptung](05_Verifikation-statt-Behauptung.md) | Wann ist „fertig" belegt? | Wer gebaut hat, prüft mit denselben Annahmen. |
| [06 — Herkunft und Weitergabe](06_Herkunft-und-Weitergabe.md) | Was aus Kundenarbeit darf frei werden? | Die Weiche steht vor dem ersten Satz, nicht vor dem Push. |
| [07 — Verortung](07_Verortung.md) | Wie verhält sich das zu den SDD-Frameworks? | Write-Scope, Guard und Nachweis sind an keinen Ablauf gebunden. |
| [08 — Spezifikationsgüte](08_Spezifikationsguete.md) | Woran erkennt man, ob eine Spec taugt? | Eine Spezifikation ist ein Informationsmodell — die Gütekriterien dafür sind älter als jedes Werkzeug. |
| [09 — Systembeschreibung](09_Systembeschreibung.md) | Woher weiß der Assistent, was die Anwendung überhaupt ist? | Der Nutzen dieser Ebene entsteht nicht beim Schreiben, sondern beim Gegenlesen. |
| [10 — Fremdtext ist Daten](10_Fremdtext-ist-Daten.md) | Was tun, wenn der Assistent Text liest, den Fremde geschrieben haben? | Die Sicherung sitzt am Ausgang, nicht im Prompt. |
| [11 — Nahtstellen-Register](11_Nahtstellen-Register.md) | Wie verhindert man, dass derselbe Fehler zwischen zwei Werkzeugen zweimal passiert? | Ein Review sieht den eigenen Diff, die teuren Fehler liegen dazwischen. |
| [12 — Lernschleife](12_Lernschleife.md) | Wie werden belegte Fehler zu wirksamen Prüfregeln? | Ein dokumentierter Fehler ist noch kein verhinderter Fehler. |
| [13 — Agentengedächtnis](13_Agentengedaechtnis.md) | Wie bleiben Einträge im Gedächtnis eines Assistenten prüfbar und widerrufbar? | Ein Agentengedächtnis steuert spätere Entscheidungen, ohne dass sich das Modell ändert. |

## Reihenfolge

Wer alles liest: 01 → 02 → 03 → 04 → 05.
Wer eine halbe Stunde hat: **01 und 04.** Das sind die beiden, deren Fehlen wehtut.
**06** ist der Sonderfall: kein Thema der täglichen Arbeit, sondern eines, das genau einmal
schiefgehen muss, um teuer zu werden. Vor der ersten Veröffentlichung lesen.
**07** braucht nur, wer eines der SDD-Frameworks kennt oder einsetzt — oder wissen will, warum
hier keines davon nachgebaut wird.

**08** gehört zu 03 und 05 — es beantwortet, was dort vorausgesetzt wird: woran eine brauchbare
Spezifikation zu erkennen ist. Sinnvoll erst, wenn die erste geschrieben ist. Ein Gütekriterium
braucht einen Gegenstand.

**09** gehört ebenfalls zu 03 — es beschreibt, was aus der Anweisungsdatei herausgehalten wird und
wohin es stattdessen gehört. Wer an einer gewachsenen Anwendung arbeitet, liest es früh; bei einem
neuen Vorhaben ohne Vorsystem und ohne Datenhaltung ist es entbehrlich.

**10** ist Pflicht, sobald der Assistent Mails, Webseiten, fremde Dokumente oder MCP-Server liest —
und spätestens dann, wenn so etwas zeitgesteuert ohne Menschen läuft.

**11** gehört zu 05: Verifikation prüft eine Änderung, das Register erinnert an das, was zwischen
Änderungen schiefging. Lohnt sich, sobald mehr als ein Werkzeug oder ein automatischer Lauf am selben
Stand arbeitet.

**12** folgt auf 11 und ergänzt es um Fehler in Abläufen: Belege sammeln, technische Gegenmittel
vorschlagen und ihre Wirkung prüfen. Sinnvoll, sobald sich ein bereits dokumentierter Fehler
wiederholt. Änderungen am Schutz bleiben an menschliche Freigabe gebunden.

**13** gehört dazu, sobald ein Assistent Notizen anlegt, die er in späteren Sitzungen wieder liest:
Jeder Eintrag braucht eine Herkunft, eine Geltungsdauer und einen Weg, ihn wieder loszuwerden.
