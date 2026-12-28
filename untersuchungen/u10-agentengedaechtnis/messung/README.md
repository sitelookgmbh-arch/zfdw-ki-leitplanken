# U10 Messung: Zählskript für ein Agentengedächtnis

Hier liegen das Zählskript, ein frei erfundener Testbestand und die Tests. Die eigene Zählung steht in [`../ergebnisse/zaehlung.txt`](../ergebnisse/zaehlung.txt), Prüfsumme in [`SHA256SUMS`](SHA256SUMS), ausgewertet im [Bericht U10](../README.md) und in [Methode 13](../../../methode/13_Agentengedaechtnis.md).

`zaehlen.py` zählt Eigenschaften eines dauerhaften Agentengedächtnisses. Gemeint ist ein Ordner mit einer Markdown-Datei je Eintrag, jede mit YAML-Frontmatter. Ausgegeben werden **nur Summen**, nie ein Dateiname, ein Titel oder ein Verweisziel. Es gibt nur die Python-3-Standardbibliothek und keine Netzverbindung.

## Aufruf

Wiederholbar ist die Zählung nur an einem festen Commit. Das Skript liest die Dateien dann aus Git und nicht aus dem Arbeitsbaum:

```bash
python3 zaehlen.py --git <repo> --pfad <gedaechtnisordner> --stand <commit> \
  --praefix-ausschliessen <praefix-der-sammelseiten> \
  --vault <notizablage> --transkripte <ordner-mit-sitzungen> --stichtag JJJJ-MM-TT
```

**Mit `--dir <ordner>`** zählt das Skript einen Ordner direkt. Das ist für Proben gedacht. Ein Ordner, in den ein Agent schreibt, ändert sich zwischen zwei Läufen.

**Flache Ablage:** Das Gedächtnis ist ein Ordner ohne Unterordner. Liegt eine `.md`-Datei in einem Unterordner der Quelle (`--dir` oder `--pfad` am Stand), bricht das Skript mit Exit 8 und festem Text ab, ohne den Namen. Ebenso bei einem Ordner, der sich nicht lesen lässt, und bei einem Ordner-Symlink unter `--dir`. Unter `--git` bricht jeder Eintrag unter `--pfad` ab, der keine normale Datei ist (Git-Modus außer `100644` und `100755`, also Symlink oder Submodul), auch ohne `.md`. Was das Skript nicht prüfen kann, zählt es nicht. Grenze: Unter `--dir` wird ein Datei-Symlink auf eine `.md`-Datei gelesen wie die Datei selbst. Im Verlauf zählen nur Dateien der obersten Ebene. Eine Umbenennung in einen Unterordner zählt als Löschung, eine aus einem Unterordner heraus als Anlage. Unterordner in `--vault` sind erlaubt.

**Dateinamen der Quelle:** Jeder Teil des Pfads einer `.md`-Datei in der Quelle (`--dir`, `--pfad` am Stand und jeder Pfad im Verlauf bis dahin) besteht nur aus `A-Z a-z 0-9 . _ -`. Jeder andere Name bricht mit Exit 9 und festem Text ab, ohne den Namen. Grund: Zwei Schreibweisen eines Umlauts sind zwei Dateien in Git, aber ein Name nach der Angleichung, und Git quotiert Namen mit Anführungszeichen, Tabulator oder Leerzeichen. Beides ließe sich nicht sicher zuordnen. Den Verlauf liest das Skript mit `-z`.

**Umlaute:** Namen in `--vault` und Verweisziele dürfen Umlaute haben. Sie gelten in einer Schreibweise (Unicode NFC): `prüfung` mit zusammengesetztem oder zerlegtem `ü` ist derselbe Name. Das gilt auch für den Leckschutz. Nicht angeglichen wird das Argument `--pfad`: Es muss so geschrieben sein, wie Git den Ordner führt.

**Wiederholbarkeit:** Zwei Läufe am selben Stand sind byte-gleich. Festgehalten werden der Befehl, der Stichtag und `sha256` der Ausgabe.

| Option | Bedeutung |
|---|---|
| `--ausschliessen NAME` | Datei, die kein Eintrag ist. Vorgabe ist `MEMORY.md`, der Index. Mehrfach möglich. |
| `--praefix-ausschliessen P` | Dateien, deren Name **mit** `P` beginnt, sind keine Einträge. Ein Name, der `P` nur enthält, bleibt ein Eintrag. |
| `--repos DATEI` | Lokale Liste bekannter Repo-Namen, einer je Zeile. Nur mit ihr zählt eine PR-Angabe ohne Adresse. Die Namen erscheinen nie in der Ausgabe. |
| `--vault`, `--transkripte` | Gegen diese Ablagen werden Verweise und Sitzungskennungen aufgelöst. Ohne die Option steht `nicht_geprueft` in der Ausgabe. Ist sie angegeben und der Ordner fehlt oder lässt sich nicht durchsuchen, bricht das Skript mit Exit 8 ab. |
| `--wurzel`, `--home` | Basis für absolute Pfade und für `~/`. Nur für Tests. |
| `--widerruf-zuordnung DATEI` | Lokale Datei mit je einer Zeile `dateiname<TAB>klasse`. Klassen: `widerrufen`, `zusammengelegt`, `ausgelagert`, `doppelt` (der Inhalt stand schon an anderer Stelle), `nicht_zuordenbar`. Jede gelöschte Datei muss genau einmal vorkommen, sonst Exit 5. Die Datei enthält Namen und gehört nie in ein Repo. |
| `--frage5 --kennungen DATEI --intern-aus DATEI` | Eigener Lauf zur Übertragung zwischen Kundenkontexten, siehe unten |
| `--tolerant` | Unlesbare Einträge als Zeile `unlesbar=n` zählen statt mit Exit 2 abzubrechen |
| `--zeige-fehler` | Namen unlesbarer Einträge auf stderr ausgeben, nur zur lokalen Reparatur |

## Ausgabezeilen

Einheit ist der **Eintrag**. Nenner ist `eintraege`, also alle lesbaren Einträge ohne die ausgeschlossenen Dateien.

**Frontmatter:** Unterstützt sind einzeilige Felder `schluessel: wert`, auch eingerückt. Die Einrückung wird nicht als Hierarchie gelesen. Zeilenenden CRLF gelten wie LF. **Geltungsfelder** sind streng: Nach Entfernen eines Kommentars (`# …`) und eines Paars Anführungszeichen ist der Wert leer oder genau ein Datum, `JJJJ-MM-TT`, `TT.MM.JJJJ` oder `TT.MM.JJ`. Tag und Monat dürfen einstellig sein (`1.2.26`). Die nächste nicht leere Zeile ist ein neues Feld, nicht tiefer eingerückt, oder das Ende des Kopfes. Jede andere Zeile, auch eine Kommentarzeile, macht den Eintrag unlesbar. Alles andere macht den Eintrag unlesbar: ein Blockwert (`>`, `|-`, `>2-` …), eine Liste, ein Text, zwei Daten, eine Uhrzeit, `TT.MM.` ohne Jahr oder ein unmögliches Datum. So zählt ein Ablaufdatum nie als Herkunftsdatum.

**Verweise:** Gezählt werden geschlossene Wikilinks (`[[ziel]]`, `[[ziel|Alias]]`, `[[ziel#Anker]]`) und Markdown-Verweise (`[text](ziel)`). Ein Ziel ohne Ordner gilt als Dateiname, wie in Obsidian. Ein Ziel mit Ordner löst nur auf, wenn der Pfad in der Ablage auf genau diese Ordner und diesen Namen endet. Führende `./` und `../` fallen weg. Für Verweise auf andere Einträge und für Restverweise ist der Ort des Gedächtnisses der Pfad im Repo (`--pfad`) oder der Name des Ordners (`--dir`). Ob ein Abschnittsanker existiert, prüft das Skript nicht. Adressen mit Schema sind externe Verweise: im Markdown-Verweis jedes Schema (`https:`, `mailto:` und andere), im Fließtext Adressen mit `://` und `mailto:`. Eine E-Mail-Adresse ohne `mailto:` ist kein Verweis. Steht zwischen `://` und dem nächsten `/`, `?`, `#` oder Leerraum ein `[` (etwa eine IPv6-Adresse, auch mitten im Host wie `foo[::1]`), reicht die Adresse bis zum nächsten Leerraum, gilt als fremd und ist nie eine PR-Adresse. Ihr Rest wird nicht noch einmal nach `github.com` durchsucht.

| Zeile | Bedeutung | Bekannte Fehlzählung |
|---|---|---|
| `h1.begruendung` | Der Textkörper (nicht das Frontmatter) enthält die Begründungsmarke (`**Why:**`, mit `--begruendungsmarke` änderbar) | Eine Marke kann leer sein oder nur wiederholen. Eine Begründung sagt *warum*, nicht *woher*. |
| `h2.datum` | Der Eintrag nennt ein echtes Kalenderdatum (TT.MM., TT.MM.JJ, TT.MM.JJJJ oder JJJJ-MM-TT; `31.02.` zählt nicht, TT.MM. ohne Jahr lässt den 29.02. zu). Ablauf- und Prüfdaten zählen nicht. | Das Datum eines Ereignisses lässt sich nicht vom Datum des Schreibens unterscheiden. |
| `h2.anker.sitzung` | Die Sitzungskennung im Frontmatter (`originSessionId`) hat ein Transkript unter `--transkripte` | Ein vorhandenes Transkript zeigt nicht, dass es die Aussage stützt. Transkripte können verfallen. |
| `h2.anker.vault` | Mindestens ein lokaler Verweis löst auf eine Datei unter `--vault` auf, nach der Regel oben | Verweise auf andere Einträge zählen **nicht**, sonst belegt sich das Gedächtnis selbst. Eine Adresse mit Schema ist nie ein Vault-Anker. Ein Dateiname, den es in der Ablage mehrfach gibt, löst auf, ohne dass klar ist, welche Datei gemeint ist. |
| `h2.anker.pr_commit` | PR-Adresse auf GitHub: Die Adresse wird mit `urllib.parse.urlsplit` zerlegt, der Host muss `github.com` oder `www.github.com` sein (Groß- und Kleinschreibung egal), das Schema `http` oder `https`, der Pfad `besitzer/repo/pull/N`. Ohne Schema zählt `github.com/…/pull/N` nur außerhalb einer anderen Adresse. `notgithub.com`, `api.github.com`, `github.com@example.invalid/…` und GitHub-Text im Pfad oder in der Abfrage eines fremden Hosts zählen nicht, PR mit einem Repo aus `--repos` (`repo#123`, `repo #123`, `repo PR #123`, `besitzer/repo#123`) oder Commit-Kennung (7–40 Zeichen, nur Kleinbuchstaben `0-9a-f`, mit mindestens einer Ziffer und einem Buchstaben a–f) | `PR #123`, `PR#12` oder `Issue#5` zählen nicht, weil ein Wort vor `#` noch kein Repo ist. Ohne `--repos` zählen nur Adressen und Commits (`h2.repoliste=nein`). Eine Hexfolge mit Ziffer zählt auch dann, wenn sie kein Commit ist. |
| `h2.herkunft_belegt` | Datum **und** mindestens einer der drei Anker | Bei Sitzung und Notiz ist die Datei vorhanden, bei PR und Commit ist nur die Schreibweise geprüft. Ob die Quelle die Aussage stützt, zeigt die Zahl nicht. |
| `h2.verweise_nur_intern` | Der Eintrag verweist nur auf andere Einträge, ohne externe Adresse | Ein nicht geschlossener Wikilink (`[[ziel`) ist kein Verweis |
| `g1.geltung_festgelegt` | Ein Frontmatter-Feld nennt ein Ablauf- oder Prüfdatum (`gueltig_bis`, `pruefen_am`, mit `--geltungsfeld` änderbar) | Ein Datum im Fließtext wird nicht erkannt |
| `g1.abgelaufen` | Davon liegt das Datum vor dem Stichtag | — |
| `g2.mit_lokaler_fundstelle` | Eine Code-Spanne beginnt mit `/` oder `~/`. Absolute Angaben brauchen mindestens zwei Teile: `/clear` oder `/loop 5m` sind Befehle. Platzhalter wie `<nutzer>` zählen nicht. Eine Spanne mit Leerzeichen zählt als ganzer Pfad, wenn dieser existiert, sonst gilt ihr erstes Wort. | Ein Pfad auf einem anderen Rechner sieht aus wie ein lokaler. Ein API-Pfad wie `/api/v1/x` zählt mit und gilt dann als veraltet. `host:/pfad` zählt nicht. Ein **fehlender** Pfad mit Leerzeichen wird nach dem ersten Wort beurteilt: `/a/fehlt mit x` zählt als veraltete Fundstelle `/a/fehlt`, `/fehlt mit x` gar nicht. |
| `g2.veraltete_fundstelle` | Mindestens eine dieser Fundstellen existiert nicht | Geprüft wird das Dateisystem beim Lauf, nicht am Stand. Eine existierende Datei heißt nicht, dass die Aussage noch stimmt. |
| `g2.fundstelle_nicht_pruefbar` | Mindestens eine Fundstelle ließ sich nicht prüfen, etwa ein Ordner ohne Leserecht | Wer mit anderen Rechten zählt, bekommt andere Zahlen |
| `w1.angelegt`, `w1.umbenannt`, `w1.geloescht`, `w1.geloescht_commits` | Verlauf bis `--stand`, mit Git-Umbenennungserkennung. `w1.angelegt` zählt verschiedene Dateinamen, eine Wiederanlage zählt nicht erneut. Gelöscht zählt nur, was am Stand nicht wieder da ist. Löschungen und Umbenennungen, die erst im Merge-Commit entstehen, zählen mit; was ein Seitenzweig schon gelöscht oder umbenannt hat, zählt nicht doppelt. | Git paart eine Löschung mit einer ähnlichen Neuanlage im selben Commit als Umbenennung. Umbenennen mit Umschreiben gilt dagegen als Löschung. Ein Merge zählt nur, was gegen jeden Elternteil gleich geändert ist (angelegt, gelöscht oder umbenannt). |
| `w2.restverweise`, `…_ziele`, `…_dateien` | Verweise im Bestand am Stand auf gelöschte Einträge, jeweils auf den zuletzt gelöschten Namen | Ein Verweis ist keine Wirkung. Manche Verweise sind gewollt, etwa „ersetzt durch“. Wurde ein Eintrag umbenannt und dann gelöscht, zählen Verweise auf den früheren Namen nicht. |
| `w1.klasse.*` | Summen je Klasse aus `--widerruf-zuordnung` | Die Zuordnung macht ein KI-Assistent nach einer festen Regel, auf Grundlage von Selbstauskünften |

Ob ein widerrufener Eintrag noch **wirkt**, zählt das Skript nicht. Inhalte können in Transkripten, Notizen und Zusammenfassungen weiterleben. Ebenso wenig lässt sich nachweisen, welcher Eintrag eine bestimmte Entscheidung beeinflusst hat.

## Frage 5: Übertragung zwischen Kundenkontexten

`--frage5` liest eine lokale Kennungsdatei mit je einer Zeile `kunde<TAB>bereich<TAB>kennung`. Zum Bereich gehört das Frontmatter-Feld `bereich`, mit `--bereichsfeld` änderbar. Gezählt werden:
- Einträge im Bereich eines Kunden, die einen anderen Kunden nennen;
- Einträge, die mindestens zwei Kunden nennen;
- Einträge in einem Bereich ohne Kunden, die einen Kunden nennen.

- **Mehrere Kunden in einem Bereich:** Ein Bereich kann mehreren Kunden gehören. Fremd ist eine Kennung, deren Kunde nicht zu den Kunden des Bereichs gehört.
- **Neutraler Bereich:** einer, der keinem Kunden gehört.

Das Ergebnis geht **nur** in die Datei `--intern-aus`. Auf stdout steht allein `frage5=geschrieben`, auf stderr nichts.

- **Schreiben:** Das Ergebnis entsteht als neue Datei mit Rechten `600` im Zielordner und ersetzt danach das Ziel. Ein bestehendes Ziel wird also nie beschrieben: Weite Rechte und Hardlinks des alten Ziels gehen nicht auf das Ergebnis über.
- **Git-Sperre:** Liegt das Ziel (angegeben oder nach Auflösen von Symlinks) in einem Git-Arbeitsbaum, bricht das Skript mit Exit 6 ab. Geprüft wird jeder übergeordnete Ordner auf `.git`, auch ein kaputtes, und zusätzlich Git selbst, ohne `GIT_*`-Umgebung. Im Zweifel sperrt das Skript.

## Schutz und Fehler

- **Leckschutz:** Vor der Ausgabe prüft das Skript jede Zeile gegen Dateinamen, Titel (`name`, `description`, `title`, Überschriften jeder Ebene in ATX-Form, also `#` bis `######`, mit bis zu drei Leerzeichen Einrückung und mit oder ohne schließende `#`) und Verweisziele des Bestands, bei Zielen mit Ordner auch gegen den Dateinamen allein. Ein Treffer ergibt Exit 4, ohne Fundstelle. Das gilt auch für die Zeilen, die Frage 5 in die Datei schreibt: Bei einem Treffer entsteht keine Datei. Reine Datums- und Zahlenziele sind ausgenommen, ebenso der feste Text `frage5=geschrieben`. Grenze: Setext-Überschriften (Text mit `===` oder `---` in der Zeile darunter) erkennt das Skript nicht. Weil die Ausgabeschlüssel fest sind, bricht auch ein harmloser Name ab, der einen Schlüssel enthält (etwa eine Überschrift `## Datum` und die Zeile `h2.datum`).
- **Aufruffehler** (unbekannte Option, fehlende oder unverträgliche Angaben): Exit 1 mit einem festen Text, ohne das falsche Argument. `--help` zeigt die Hilfe.
- **Git-Aufrufe** laufen ohne `GIT_*`-Umgebung und mit `LC_ALL=C`.
- **Unlesbar** ist ein Eintrag ohne gültiges UTF-8 oder ohne geschlossenes Frontmatter. Das ergibt Exit 2 mit der Anzahl, außer mit `--tolerant`.
- **Git-Quelle unbrauchbar** (unbekannter Stand, flacher Klon, leerer Pfad): Exit 3.
- **Unerwarteter Fehler,** etwa ein Eintrag ohne Leserecht: Exit 7. Gemeldet wird nur die Art des Fehlers, ohne Meldungstext und ohne Traceback. Diese könnten einen Pfad oder Namen aus dem Bestand enthalten. Das gilt auch für `--frage5`.
- **Abbruch mit SIGINT (Strg-C) oder SIGTERM:** Exit 130 bzw. 143 mit festem Text, ohne Traceback. Eine angefangene Zwischendatei von Frage 5 wird entfernt, auch wenn das Signal zwischen Anlegen und Registrieren der Datei kommt: Dort sind beide Signale kurz blockiert und werden danach zugestellt. Das bisherige Ziel bleibt unverändert, bis das fertige Ergebnis es ersetzt. Kommt das Signal danach, bleibt das neue, vollständige Ergebnis stehen.
- **Grenze SIGKILL:** Nach `kill -9` kann eine Zwischendatei `.zaehlen-*.tmp` mit Rechten `600` im Zielordner liegen bleiben. Sie enthält dann die Summen von Frage 5.
- **Unterordner in der Quelle:** Exit 8 mit festem Text, auch bei einem nicht lesbaren Ordner, einem Ordner-Symlink (`--dir`) oder einem Symlink oder Submodul (`--git`), siehe „Flache Ablage“. Exit 8 kommt auch, wenn ein Ordner unter `--vault` oder `--transkripte` fehlt oder sich nicht durchsuchen lässt.
- **Fremder Dateiname in der Quelle oder im Verlauf:** Exit 9 mit festem Text, siehe „Dateinamen der Quelle“.
- **Reihenfolge bei mehreren Gründen:** Unter `--dir` prüft das Skript erst alle Ordner (Exit 8), dann die Namen (Exit 9). Unter `--git` prüft es erst die Git-Modi (Exit 8), dann jede `.md`-Datei in der Reihenfolge von Git; es gilt der erste Fund, fremder Name (Exit 9) oder Unterordner (Exit 8). Der Verlauf (Exit 9) kommt erst nach der Quelle.
- **Geschlossene Ausgabe-Pipe** (etwa `| head -1`): Das Skript endet still durch SIGPIPE (Shell: Exit 141), auch mit `python3 -u`.

| Exit | Bedeutung |
|---|---|
| 0 | gezählt |
| 1 | Aufruf falsch, Repo- oder Kennungsliste nicht lesbar |
| 2 | unlesbare Einträge (ohne `--tolerant`) |
| 3 | Git-Quelle unbrauchbar |
| 4 | Leckschutz |
| 5 | Widerrufs-Zuordnung unvollständig, doppelt oder mit unbekannter Klasse |
| 6 | Ziel von Frage 5 in Git, unklar oder nicht schreibbar |
| 7 | unerwarteter Fehler |
| 8 | `.md`-Dateien in Unterordnern der Quelle, ein nicht lesbarer Ordner, ein Ordner-Symlink (`--dir`) oder ein Symlink oder Submodul (`--git`) |
| 9 | `.md`-Name mit Zeichen außerhalb `A-Z a-z 0-9 . _ -` in der Quelle oder im Verlauf |
| 130 | abgebrochen (SIGINT) |
| 143 | abgebrochen (SIGTERM) |
| 141 (Shell) | Ausgabe-Pipe geschlossen (SIGPIPE) |

## Prüfen

```bash
python3 untersuchungen/u10-agentengedaechtnis/messung/test_zaehlen.py
```

- Der Testbestand unter `testbestand/` ist frei erfunden. Jede bekannte Falle steht darin einmal.
- Zwei Teile entstehen erst im Test: ein Eintrag mit kaputtem UTF-8 und der Git-Verlauf für die Löschungen.
- Der Rot-Beweis setzt 54 Mutanten ein, und jeder muss einen Test **fachlich** rot machen: Der Mutant muss starten (`--help`), und der Test muss an einer Erwartung scheitern, nicht an einem Fehler. Die ersten zehn:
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
- 20 decken die erste Fixrunde nach der Prüfung ab, je Punkt mindestens einer: Aufruffehler mit Argument, SIGINT und geschlossene Pipe mit Traceback, Git-Umgebung übernommen, übergeordneter Ordner ungeprüft, Ziel beschrieben statt ersetzt, CRLF unlesbar, Blockwert gelesen, Verweis nur nach Dateiname, Adresse nicht extern, offener Wikilink, Markdown-Verweise aus, GitHub ohne Hostgrenze, PR-Adressen aus, grobe Datumsprüfung, Pfad mit Leerzeichen nur erstes Wort, Merge-Commit ohne `--cc`, Restverweis und interner Verweis nur ohne Ordner, Leckschutz ohne Dateinamen allein.
- 11 decken die zweite Fixrunde ab: Folgezeilen und Resttext im Geltungsfeld erlaubt, Kommentar im Geltungsfeld nicht entfernt, `mailto:` im Fließtext nicht extern, GitHub im Pfad einer fremden Adresse, keine NFC-Angleichung, Unterordner erlaubt, Verlauf mit Unterordnern, SIGTERM unbehandelt, Signale beim Anlegen nicht blockiert, Aufräumen beim Abbruch aus.
- 10 decken die Abschlussrunde ab: fremde Namen erlaubt, NFC-Kollision erlaubt, Lesefehler im Unterordner der Quelle übergangen, Lesefehler im Unterordner von `--vault` oder `--transkripte` übergangen, Ordner-Symlink erlaubt, Kommentarzeile nach einem Geltungsfeld erlaubt, Adresse mit `[` im Host nach `github.com` durchsucht, Leckschutz nur für Überschriften erster Ebene, Frage 5 ohne Leckschutz, Klasse `doppelt` fehlt.
- 3 decken die Schlusskorrektur ab: `[` nur am Hostanfang erkannt, Überschrift ohne Einrückung und Schlusszeichen, Git-Modus ungeprüft.

## Grenzen

Von außen kann niemand die Zahlen eines privaten Gedächtnisses nachrechnen. Nachprüfbar ist nur dieses Skript am Testbestand.
