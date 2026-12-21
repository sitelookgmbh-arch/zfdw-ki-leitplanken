Added
- **Zählskript `untersuchungen/u10-agentengedaechtnis/messung/zaehlen.py`:** zählt an einem
  dauerhaften Agentengedächtnis nur Summen. Gezählt werden Begründung und belegte Herkunft
  (Datum und ein auflösbarer Anker: Sitzungstranskript, Notiz, PR mit Repo oder Commit),
  festgelegte Geltung und veraltete Fundstellen, Anlagen, Umbenennungen und Löschungen aus
  dem Git-Verlauf bis zu einem festen Commit sowie Restverweise auf gelöschte Einträge. Ein
  Leckschutz bricht ab, bevor ein Name aus dem Bestand in die Ausgabe gelangt; unerwartete
  Fehler melden nur ihre Art, ohne Pfad und ohne Traceback. Die Zählung zur
  Übertragung zwischen Kundenkontexten schreibt nur in eine lokale Datei. Dazu kommen ein frei
  erfundener Testbestand mit jeder bekannten Falle, Tests mit Rot-Beweis (zehn Mutanten) und
  ein eigener CI-Job. Eigene Ergebnisse liegen noch nicht vor.
