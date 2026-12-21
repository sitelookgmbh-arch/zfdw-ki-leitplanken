# U10 Messung: Zählskript für ein Agentengedächtnis

**Stand: Werkzeug ohne Ergebnis.** Hier liegen das Zählskript, ein frei erfundener Testbestand und die Tests. Eigene Zahlen, Bericht und Methodenseite folgen getrennt.

`zaehlen.py` zählt Eigenschaften eines dauerhaften Agentengedächtnisses. Gemeint ist ein Ordner mit einer Markdown-Datei je Eintrag, jede mit YAML-Frontmatter. Ausgegeben werden **nur Summen**, nie ein Dateiname, ein Titel oder ein Verweisziel. Es gibt nur die Python-3-Standardbibliothek und keine Netzverbindung.

## Aufruf

Wiederholbar ist die Zählung nur an einem festen Commit. Das Skript liest die Dateien dann aus Git und nicht aus dem Arbeitsbaum:

```bash
python3 zaehlen.py --git <repo> --pfad <gedaechtnisordner> --stand <commit> \
  --praefix-ausschliessen <praefix-der-sammelseiten> \
  --vault <notizablage> --transkripte <ordner-mit-sitzungen> --stichtag JJJJ-MM-TT
```

**Mit `--dir <ordner>`** zählt das Skript einen Ordner direkt. Das ist für Proben gedacht. Ein Ordner, in den ein Agent schreibt, ändert sich zwischen zwei Läufen.

**Wiederholbarkeit:** Zwei Läufe am selben Stand sind byte-gleich. Festgehalten werden der Befehl, der Stichtag und `sha256` der Ausgabe.

| Option | Bedeutung |
|---|---|
| `--ausschliessen NAME` | Datei, die kein Eintrag ist. Vorgabe ist `MEMORY.md`, der Index. Mehrfach möglich. |
| `--praefix-ausschliessen P` | Dateien, deren Name **mit** `P` beginnt, sind keine Einträge. Ein Name, der `P` nur enthält, bleibt ein Eintrag. |
| `--repos DATEI` | Lokale Liste bekannter Repo-Namen, einer je Zeile. Nur mit ihr zählt eine PR-Angabe ohne Adresse. Die Namen erscheinen nie in der Ausgabe. |
| `--vault`, `--transkripte` | Gegen diese Ablagen werden Verweise und Sitzungskennungen aufgelöst. Fehlen sie, steht `nicht_geprueft` in der Ausgabe. |
| `--wurzel`, `--home` | Basis für absolute Pfade und für `~/`. Nur für Tests. |
| `--widerruf-zuordnung DATEI` | Lokale Datei mit je einer Zeile `dateiname<TAB>klasse`. Klassen: `widerrufen`, `zusammengelegt`, `ausgelagert`, `nicht_zuordenbar`. Jede gelöschte Datei muss genau einmal vorkommen, sonst Exit 5. Die Datei enthält Namen und gehört nie in ein Repo. |
| `--frage5 --kennungen DATEI --intern-aus DATEI` | Eigener Lauf zur Übertragung zwischen Kundenkontexten, siehe unten |
| `--tolerant` | Unlesbare Einträge als Zeile `unlesbar=n` zählen statt mit Exit 2 abzubrechen |
| `--zeige-fehler` | Namen unlesbarer Einträge auf stderr ausgeben, nur zur lokalen Reparatur |

## Ausgabezeilen

Einheit ist der **Eintrag**. Nenner ist `eintraege`, also alle lesbaren Einträge ohne die ausgeschlossenen Dateien.

| Zeile | Bedeutung | Bekannte Fehlzählung |
|---|---|---|
| `h1.begruendung` | Der Text enthält die Begründungsmarke (`**Why:**`, mit `--begruendungsmarke` änderbar) | Eine Marke kann leer sein oder nur wiederholen. Eine Begründung sagt *warum*, nicht *woher*. |
| `h2.datum` | Der Eintrag nennt ein Datum (TT.MM., TT.MM.JJJJ oder JJJJ-MM-TT). Ablauf- und Prüfdaten zählen nicht. | Das Datum eines Ereignisses lässt sich nicht vom Datum des Schreibens unterscheiden. |
| `h2.anker.sitzung` | Die Sitzungskennung im Frontmatter (`originSessionId`) hat ein Transkript unter `--transkripte` | Ein vorhandenes Transkript zeigt nicht, dass es die Aussage stützt. Transkripte können verfallen. |
| `h2.anker.vault` | Mindestens ein Verweis löst auf eine Datei unter `--vault` auf | Verweise auf andere Einträge zählen **nicht**, sonst belegt sich das Gedächtnis selbst |
| `h2.anker.pr_commit` | PR-Adresse auf GitHub, PR mit einem Repo aus `--repos` (`repo#123`, `repo #123`, `repo PR #123`, `besitzer/repo#123`) oder Commit-Kennung (7–40 Hexzeichen mit Ziffer) | `PR #123`, `PR#12` oder `Issue#5` zählen nicht, weil ein Wort vor `#` noch kein Repo ist. Ohne `--repos` zählen nur Adressen und Commits (`h2.repoliste=nein`). Eine Hexfolge mit Ziffer zählt auch dann, wenn sie kein Commit ist. |
| `h2.herkunft_belegt` | Datum **und** mindestens einer der drei Anker | Belegt, dass ein Anker existiert, nicht dass er die Aussage stützt |
| `h2.verweise_nur_intern` | Der Eintrag verweist nur auf andere Einträge | — |
| `g1.geltung_festgelegt` | Ein Frontmatter-Feld nennt ein Ablauf- oder Prüfdatum (`gueltig_bis`, `pruefen_am`, mit `--geltungsfeld` änderbar) | Ein Datum im Fließtext wird nicht erkannt |
| `g1.abgelaufen` | Davon liegt das Datum vor dem Stichtag | — |
| `g2.mit_lokaler_fundstelle` | Eine Code-Spanne beginnt mit `/` oder `~/`. Absolute Angaben brauchen mindestens zwei Teile: `/clear` oder `/loop 5m` sind Befehle. Platzhalter wie `<nutzer>` zählen nicht. | Ein Pfad auf einem anderen Rechner sieht aus wie ein lokaler. Ein API-Pfad wie `/api/v1/x` zählt mit und gilt dann als veraltet. `host:/pfad` zählt nicht. |
| `g2.veraltete_fundstelle` | Mindestens eine dieser Fundstellen existiert nicht | Geprüft wird das Dateisystem beim Lauf, nicht am Stand. Eine existierende Datei heißt nicht, dass die Aussage noch stimmt. |
| `g2.fundstelle_nicht_pruefbar` | Mindestens eine Fundstelle ließ sich nicht prüfen, etwa ein Ordner ohne Leserecht | Wer mit anderen Rechten zählt, bekommt andere Zahlen |
| `w1.angelegt`, `w1.umbenannt`, `w1.geloescht`, `w1.geloescht_commits` | Verlauf bis `--stand`, mit Git-Umbenennungserkennung. Gelöscht zählt nur, was am Stand nicht wieder da ist. | Git paart eine Löschung mit einer ähnlichen Neuanlage im selben Commit als Umbenennung. Umbenennen mit Umschreiben gilt dagegen als Löschung. |
| `w2.restverweise`, `…_ziele`, `…_dateien` | Verweise im Bestand am Stand auf gelöschte Einträge | Ein Verweis ist keine Wirkung. Manche Verweise sind gewollt, etwa „ersetzt durch“. |
| `w1.klasse.*` | Summen je Klasse aus `--widerruf-zuordnung` | Die Zuordnung ist Handarbeit auf Grundlage von Selbstauskünften |

Ob ein widerrufener Eintrag noch **wirkt**, zählt das Skript nicht. Inhalte können in Transkripten, Notizen und Zusammenfassungen weiterleben. Ebenso wenig lässt sich nachweisen, welcher Eintrag eine bestimmte Entscheidung beeinflusst hat.

## Frage 5: Übertragung zwischen Kundenkontexten

`--frage5` liest eine lokale Kennungsdatei mit je einer Zeile `kunde<TAB>bereich<TAB>kennung`. Zum Bereich gehört das Frontmatter-Feld `bereich`, mit `--bereichsfeld` änderbar. Gezählt werden:
- Einträge im Bereich eines Kunden, die einen anderen Kunden nennen;
- Einträge, die mindestens zwei Kunden nennen;
- Einträge in einem Bereich ohne Kunden, die einen Kunden nennen.

- **Mehrere Kunden in einem Bereich:** Ein Bereich kann mehreren Kunden gehören. Fremd ist eine Kennung, deren Kunde nicht zu den Kunden des Bereichs gehört.
- **Neutraler Bereich:** einer, der keinem Kunden gehört.

Das Ergebnis geht **nur** in die Datei `--intern-aus`, mit Rechten `600`. Auf stdout steht allein `frage5=geschrieben`, auf stderr nichts. Liegt das Ziel in einem Git-Arbeitsbaum, bricht das Skript mit Exit 6 ab.

## Schutz und Fehler

- **Leckschutz:** Vor der Ausgabe prüft das Skript jede Zeile gegen Dateinamen, Titel (`name`, `description`, `title`, Überschriften) und Verweisziele des Bestands. Ein Treffer ergibt Exit 4, ohne Fundstelle. Reine Datums- und Zahlenziele sind ausgenommen.
- **Unlesbar** ist ein Eintrag ohne gültiges UTF-8 oder ohne geschlossenes Frontmatter. Das ergibt Exit 2 mit der Anzahl, außer mit `--tolerant`.
- **Git-Quelle unbrauchbar** (unbekannter Stand, flacher Klon, leerer Pfad): Exit 3.
- **Unerwarteter Fehler,** etwa ein Eintrag ohne Leserecht: Exit 7. Gemeldet wird nur die Art des Fehlers, ohne Meldungstext und ohne Traceback. Diese könnten einen Pfad oder Namen aus dem Bestand enthalten. Das gilt auch für `--frage5`.

## Prüfen

```bash
python3 untersuchungen/u10-agentengedaechtnis/messung/test_zaehlen.py
```

- Der Testbestand unter `testbestand/` ist frei erfunden. Jede bekannte Falle steht darin einmal.
- Zwei Teile entstehen erst im Test: ein Eintrag mit kaputtem UTF-8 und der Git-Verlauf für die Löschungen.
- Der Rot-Beweis setzt zehn Mutanten ein, und jeder muss einen Test rot machen:
  - unscharfer Ausschluss,
  - Anker immer gültig,
  - interner Verweis als Herkunft,
  - Löschung ohne Umbenennungserkennung,
  - Leckschutz aus,
  - Unlesbares still übersprungen,
  - PR ohne Repo,
  - Repo-Liste ignoriert,
  - Slash-Befehl als Pfad,
  - fehlende Zuordnung unbemerkt.

## Grenzen

Von außen kann niemand die Zahlen eines privaten Gedächtnisses nachrechnen. Nachprüfbar ist nur dieses Skript am Testbestand.
