# U10: Fünf Fragen an ein Agentengedächtnis

> **Für Entscheider:** In einem Agentengedächtnis mit 207 auswertbaren Einträgen nennt kein einziger
> ein Ablauf- oder Prüfdatum. 84 von 207 Einträgen haben eine belegte Herkunft. Von 90 gelöschten
> Einträgen wurden 2 tatsächlich widerrufen. Die übrigen wurden ausgelagert, zusammengelegt oder als
> doppelt entfernt, 2 lassen sich nicht zuordnen.
> Das spricht dafür, Einträgen eine Geltungsdauer zu geben und beim Löschen nach Restverweisen zu
> suchen ([Methode 13](../../methode/13_Agentengedaechtnis.md)). Es spricht **nicht** dafür, dass
> diese Werte für Agentengedächtnisse typisch sind. Es ist ein einziger Fall ohne Vergleich.

| Feld | Wert |
|---|---|
| Stand | 22.12.2026; Gedächtnis-Stand 20.12.2026, Stichtag der Zählung 22.12.2026 |
| Art | retrospektive Einzelfallstudie am eigenen Gedächtnis, nicht vorregistriert |
| Status | `gueltig` |
| Kodierbuch | nur für die Löschgründe, siehe „Aufbau“; die übrigen Größen zählt das Skript ohne Kodierung |
| Verfallsdatum | sobald das Gedächtnis ein Feld für Ablauf- oder Prüfdatum einführt oder seinen Aufbau grundlegend ändert. U10 bleibt dann als historischer Stand stehen. |

## Frage

**Leitfrage:** Hält ein Agentengedächtnis, das im Betrieb gewachsen ist, die fünf Prüffragen aus
Methode 13 ein?

1. Wer darf Einträge anlegen und ändern?
2. Ist die Herkunft je Eintrag dokumentiert?
3. Wie lange gilt ein Eintrag, und wann wird er erneut geprüft?
4. Wird widerrufen, indem geändert oder gelöscht wird, und bleiben Verweise auf Gelöschtes stehen?
5. Werden Einträge zwischen Kundenkontexten übertragen?

Nicht beantwortet wird, ob ein Eintrag richtig ist, ob ein gelöschter Eintrag noch nachwirkt und
welcher Eintrag eine bestimmte Entscheidung beeinflusst hat.

## Aufbau

- **Fall:** das dauerhafte Gedächtnis eines Coding-Assistenten aus einem Betrieb, eine Markdown-Datei
  je Eintrag mit YAML-Kopf, versioniert in einem Git-Repository. Gewählt, weil es das einzige
  Gedächtnis ist, dessen vollständiger Verlauf uns vorliegt.
- **Einheit:** der Eintrag. Ausgenommen sind der Index und Sammelseiten (`--ausschliessen`,
  `--praefix-ausschliessen`). Ein Eintrag ohne Kopfdaten ist nicht auswertbar und steht als
  `unlesbar` gesondert in der Ausgabe.
- **Werkzeug:** [`messung/zaehlen.py`](messung/README.md) am Commit `aa74478` dieses Repos, Python
  3.9.6, Git 2.50.1, macOS 27.2.1. Das Skript gibt nur Summen aus, ein Leckschutz bricht ab, bevor
  ein Name aus dem Bestand in die Ausgabe gelangt.
- **Gezählt** wird an einem festen Commit des Gedächtnis-Repos, nicht am lebenden Ordner, weil eine
  automatische Sicherung den Ordner laufend ändert. Ob eine genannte lokale Datei existiert, prüft
  das Skript am Tag der Zählung.
- **Löschgründe (Kodierung):** Jede gelöschte Datei ist einer von fünf Klassen zugeordnet:
  `ausgelagert` (in ein getrenntes Archiv verschoben, das nicht mehr mitgelesen wird), `doppelt`
  (der Inhalt stand schon woanders), `zusammengelegt`, `widerrufen` (veraltet) und
  `nicht_zuordenbar`. Grundlage sind eigene Unterlagen: eine Aufräumliste mit einer Entscheidung je
  Eintrag und der Namensabgleich mit dem Archiv. Wurde eine Datei in der Aufräumliste anders
  eingestuft, als sie später gelöscht wurde, entscheidet der Commit, der sie gelöscht hat.
- **Rollen:** Gezählt und kodiert hat ein KI-Assistent. Ein Mensch hat Fragen, Messgrößen und Text
  freigegeben und die Liste der Kennungen für Frage 5 bestätigt.
- **Nicht veröffentlicht** werden das Gedächtnis selbst, die Kennung des gezählten Commits, die
  Zuordnungsdatei der Löschgründe, die Liste der Repo-Namen, die Kennungsliste und das Ergebnis zu
  Frage 5. Grund: Sie enthalten Namen, Inhalte oder Kundenbezüge.

## Messung

| Leistung | Befehl | wiederholbar |
|---|---|---|
| (a) eigene Zahlen | `python3 messung/zaehlen.py --git <repo> --pfad=<gedaechtnisordner> --stand <commit> --praefix-ausschliessen <praefix> --vault <notizablage> --transkripte <sitzungen> --repos <liste> --widerruf-zuordnung <datei> --tolerant --stichtag 2026-12-22 > ergebnisse/zaehlung.txt` | nur mit dem privaten Gedächtnis; zwei Läufe am selben Stand waren byte-gleich |
| (b) Skript prüfen | `python3 messung/test_zaehlen.py` am erfundenen Testbestand, mit Rot-Beweis | ja, für alle |
| (c) LLM-Lauf wiederholen | – | nicht Teil von U10; die Kodierung der Löschgründe ist eine einmalige Zuordnung |

`--pfad=` mit Gleichheitszeichen ist nötig, wenn der Ordnername mit `-` beginnt. Prüfsumme der
Ausgabe: `messung/SHA256SUMS`.

## Ergebnis

Alle Zahlen stehen in [`ergebnisse/zaehlung.txt`](ergebnisse/zaehlung.txt) oder sind daraus
gebildet. Der Bestand hat 208 Einträge (`eintraege` + `unlesbar`); Nenner der Fragen 2 und 3 ist
`eintraege` = 207.

**Frage 1, wer schreibt:** nicht gezählt, nur beschrieben. Einträge legt der Assistent an und ändert
sie, jede Änderung steht durch die automatische Sicherung im Git-Verlauf. Daraus stammen die Zahlen
zu Frage 4.

**Frage 2, Herkunft:**

| Größe | Zeile | Ergebnis |
|---|---|---|
| Begründung vorhanden | `h1.begruendung` | 117 von 207 |
| nennt ein Datum | `h2.datum` | 189 von 207 |
| Anker Sitzungstranskript vorhanden | `h2.anker.sitzung` | 57 von 207 |
| Anker Notiz in der Ablage | `h2.anker.vault` | 31 von 207 |
| Anker PR mit Repo oder Commit | `h2.anker.pr_commit` | 35 von 207 |
| **Herkunft belegt** (Datum und mindestens ein Anker) | `h2.herkunft_belegt` | **84 von 207** |
| verweist nur auf andere Einträge | `h2.verweise_nur_intern` | 128 von 207 |

Die Repo-Liste war gesetzt (`h2.repoliste=ja`). Kurzformen wie „Kürzel #12“, deren Kürzel nicht in
der Liste steht, zählen nicht als PR-Anker.

**Frage 3, Geltung:**

| Größe | Zeile | Ergebnis |
|---|---|---|
| **Ablauf- oder Prüfdatum festgelegt** | `g1.geltung_festgelegt` | **0 von 207** |
| davon abgelaufen | `g1.abgelaufen` | 0 |
| nennt eine lokale Datei | `g2.mit_lokaler_fundstelle` | 71 von 207 |
| **davon existiert eine am Tag der Zählung nicht** | `g2.veraltete_fundstelle` | **15 von 71** |
| Fundstelle nicht prüfbar | `g2.fundstelle_nicht_pruefbar` | 0 von 71 |

**Frage 4, Widerruf:**

| Größe | Zeile | Ergebnis |
|---|---|---|
| angelegt / davon gelöscht | `w1.angelegt`, `w1.geloescht` | 298 / 90 |
| Commits mit Löschungen | `w1.geloescht_commits` | 5 |
| umbenannt | `w1.umbenannt` | 0 |
| **Verweise auf gelöschte Einträge im Bestand** | `w2.restverweise` | **25**, in 21 Einträgen (`w2.restverweis_dateien`), auf 14 der 90 gelöschten (`w2.restverweis_ziele`) |

| Löschgrund | Zeile | von 90 |
|---|---|---|
| in ein getrenntes Archiv verschoben | `w1.klasse.ausgelagert` | 46 |
| Inhalt stand schon woanders | `w1.klasse.doppelt` | 21 |
| mit einem anderen Eintrag zusammengelegt | `w1.klasse.zusammengelegt` | 19 |
| veraltet, also tatsächlich widerrufen | `w1.klasse.widerrufen` | 2 |
| nicht zuordenbar | `w1.klasse.nicht_zuordenbar` | 2 |

**Frage 5, Übertragung zwischen Kundenkontexten:** nur das Verfahren. Eine lokale Kennungsliste
ordnet Kunden ihre Kennungen und Bereiche zu. Das Skript zählt mit `--frage5` drei Summen: Einträge
im Bereich eines Kunden, die einen anderen Kunden nennen; Einträge, die mindestens zwei Kunden
nennen; Einträge in einem Bereich ohne Kunden, die einen Kunden nennen. Das Ergebnis geht nur in
eine lokale Datei mit Rechten 600 außerhalb jedes Git-Arbeitsbaums. Wir veröffentlichen es nicht.

**Gegenprobe:** Widerlegt wäre „keine Geltung festgelegt“, wenn das Gedächtnis ein Ablauf- oder
Prüfdatum unter anderem Feldnamen führte. Das Skript erkennt nur die Felder `gueltig_bis` und
`pruefen_am` und kein Datum im Fließtext. Geprüft ist das am Testbestand, nicht durch Lesen aller
Einträge. Dass die Ausgabe keinen Namen enthält, belegt der Leckschutz (Exit 0, sonst Exit 4).

## Grenzen

- **Ein Fall, kein Vergleich.** Ob die Zahlen gut oder schlecht sind, sagt diese Untersuchung nicht.
- **Konstrukt:** Eine belegte Herkunft heißt, dass ein Anker existiert, nicht dass er die Aussage
  trägt. Eine Hexfolge mit Ziffer zählt als Commit, auch wenn sie keiner ist. Ein Verweis auf einen
  gelöschten Eintrag ist keine Wirkung; manche sind gewollt, etwa „ersetzt durch“.
- **Zeitbezug:** Die Fundstellen sind am Stichtag geprüft, nicht am Gedächtnis-Stand. Transkripte
  können verfallen, dann sinkt `h2.anker.sitzung` ohne Änderung am Gedächtnis.
- **Kodierung:** Die Löschgründe stammen aus eigenen Unterlagen und sind Selbstauskünfte des
  schreibenden Assistenten. Ein einziger Kodierer, ein KI-Assistent, ohne Übereinstimmungsmaß.
- **Nicht gemessen:** ob ein gelöschter Eintrag noch nachwirkt, ob ein Eintrag stimmt, wie oft ein
  Eintrag tatsächlich nachgeprüft wird.
- **Nachrechnen:** Von außen kann niemand die Zahlen nachrechnen, weil das Gedächtnis privat ist.
  Nachprüfbar ist nur das Skript am erfundenen Testbestand.
- **Rolle der Forschenden:** Wir zählen unser eigenes Gedächtnis und haben die Methode, die es
  bewertet, selbst geschrieben.

## Quellen

- Brobbey 2026: „Persistent Agent Memory under the EU AI Act and NIS2: Misalignment, Emergent
  Behaviour and Regulatory Fit“, European Journal of Risk Regulation, online 12.10.2026,
  [doi 10.1017/err.2026.10159](https://doi.org/10.1017/err.2026.10159). Rechtswissenschaftliche
  Einordnung, keine Messung. Geprüft: Abstract und Tabelle 1; Abschnitte V bis IX nicht im Wortlaut.
- Chen u. a. 2026: „Insecure Coding Preferences in Long-Term Memory“, ISSTA 2026,
  [doi 10.1145/3832170](https://doi.org/10.1145/3832170); gelesen in der arXiv-Fassung 2607.17619v1.
  20 von 20 Kombinationen und 2,7 bis 50,3 Prozentpunkte aus Tabelle 1, Widerspruch und Widerruf aus
  S. 14, Tabelle 4 und Abbildung 13. Grenze: Chat-Assistenten, keine Coding-Agenten und kein Claude.

## Zuordnung zu den Prüfrahmen

| Rahmen | Punkt | Stand in U10 |
|---|---|---|
| [ACM SIGSOFT Empirical Standards, Case Study](https://github.com/acmsigsoft/EmpiricalStandards/blob/d6c065de272794dace6ff588de3d1ffaafdbb298/docs/standards/CaseStudy.md) | Fallwahl, Einheit, Beweiskette | erfüllt für die Zählungen: Zeile in `zaehlung.txt` → Prüfsumme → Skript mit Tests; die Rohdaten sind privat |
| Case Study, Antipattern „Using a large language model to analyze data“ | Kodierung durch ein LLM | offen gelegt: Die Löschgründe hat ein KI-Assistent anhand eigener Unterlagen zugeordnet, ohne zweiten Kodierer |
| Case Study, mehrere Fälle | | nicht anwendbar (ein Fall) |
| [Repository Mining](https://github.com/acmsigsoft/EmpiricalStandards/blob/d6c065de272794dace6ff588de3d1ffaafdbb298/docs/standards/RepositoryMining.md) | eigene Skripte getestet; Datenstand fest | erfüllt: Rot-Beweis am Testbestand, fester Commit, zwei byte-gleiche Läufe; Daten nicht veröffentlicht |
| [LLM-Guidelines](https://llm-guidelines.org/guidelines/), LLM als Annotierender | Rolle, Validierung durch Menschen, Übereinstimmung | teilweise: Rolle offen gelegt; keine Validierung je Eintrag, kein Übereinstimmungsmaß |

## Dateien

| Datei | Inhalt |
|---|---|
| `ergebnisse/zaehlung.txt` | Ausgabe des Zählskripts, nur Summen |
| `messung/SHA256SUMS` | Prüfsumme der Ausgabe |
| `messung/zaehlen.py`, `messung/test_zaehlen.py`, `messung/testbestand/` | Skript, Tests mit Rot-Beweis, erfundener Testbestand ([Beschreibung](messung/README.md)) |
