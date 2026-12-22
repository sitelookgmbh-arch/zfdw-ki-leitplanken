Added
- **Zählskript `untersuchungen/u10-agentengedaechtnis/messung/zaehlen.py`:** zählt an einem
  dauerhaften Agentengedächtnis nur Summen. Gezählt werden Begründung und belegte Herkunft
  (Datum und ein auflösbarer Anker: Sitzungstranskript, Notiz, PR mit Repo oder Commit),
  festgelegte Geltung und veraltete Fundstellen, Anlagen, Umbenennungen und Löschungen aus
  dem Git-Verlauf bis zu einem festen Commit sowie Restverweise auf gelöschte Einträge. Ein
  Leckschutz bricht ab, bevor ein Name aus dem Bestand in die Ausgabe gelangt; Aufruffehler,
  unerwartete Fehler, Abbruch und geschlossene Pipe melden nichts als einen festen Text, ohne
  Argument, Pfad und Traceback. Die Zählung zur Übertragung zwischen Kundenkontexten schreibt
  nur in eine neue lokale Datei mit Rechten 600 außerhalb jedes Git-Arbeitsbaums. Verweise
  lösen wie in Obsidian auf, nur echte Kalenderdaten zählen, und Löschungen im Merge-Commit
  zählen mit. Die Eingaberegeln sind eng: Ein Geltungsfeld ist leer oder genau ein Datum,
  sonst ist der Eintrag unlesbar, auch wenn danach eine Kommentarzeile folgt; Adressen zerlegt
  `urlsplit`, eine PR zählt nur mit dem Host `github.com` oder `www.github.com`, eine Adresse
  mit `[` vor dem ersten `/`, `?` oder `#` ist fremd; Namen der Quelle und des Verlaufs bestehen nur aus
  `A-Z a-z 0-9 . _ -`, sonst Abbruch; Vault-Namen und Verweisziele gelten in Unicode NFC; das
  Gedächtnis ist eine flache Ablage, Unterordner, nicht lesbare Ordner und Ordner-Symlinks
  brechen ab, in der Git-Quelle jeder Symlink und jedes Submodul. Der Leckschutz gilt für
  ATX-Überschriften jeder Ebene (auch eingerückt und geschlossen, Setext nicht) und für die
  Datei von Frage 5.
  Löschungen lassen sich fünf Klassen zuordnen, darunter `doppelt`. SIGINT und SIGTERM räumen die Zwischendatei auf. Dazu
  kommen ein frei erfundener Testbestand mit jeder bekannten Falle, Tests mit Rot-Beweis
  (53 Mutanten, jeder mit fachlichem Fehlschlag) und ein eigener CI-Job. Eigene Ergebnisse
  liegen noch nicht vor.
