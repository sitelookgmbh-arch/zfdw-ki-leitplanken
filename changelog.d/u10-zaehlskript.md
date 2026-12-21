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
  sonst ist der Eintrag unlesbar; Adressen zerlegt `urlsplit`, eine PR zählt nur mit dem Host
  `github.com`; Namen und Verweisziele gelten in Unicode NFC; das Gedächtnis ist eine flache
  Ablage, Unterordner brechen ab. SIGINT und SIGTERM räumen die Zwischendatei auf. Dazu
  kommen ein frei erfundener Testbestand mit jeder bekannten Falle, Tests mit Rot-Beweis
  (41 Mutanten, jeder mit fachlichem Fehlschlag) und ein eigener CI-Job. Eigene Ergebnisse
  liegen noch nicht vor.
