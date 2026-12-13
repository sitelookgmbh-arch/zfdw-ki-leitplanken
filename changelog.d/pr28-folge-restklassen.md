Security
- **Regel-IDs nur mit Präfix `geschuetzter-pfad-`:** Eine Standard-ID mit `path` (etwa `gitlab-pat`) entwertete die Standardregel unbemerkt. Beide TOML-Parser (CI und pre-commit) und die Textsperre lehnen sie jetzt ab.
- **Textsperre als Positivliste:** Ohne Python mit `tomllib` prüft der pre-commit `.gitleaks.toml` zeilenweise gegen dieselbe Positivliste wie der Parser: Pflicht `[extend] useDefault = true`, Pflicht-ID mit Präfix, nur `title`, `id`, `description`, `path`. Eine eigene Regel mit `regex` ohne `[extend]` kommt nicht mehr durch.
- **Rot-Beweis Scanner:** Die Mutante der CI-Positivliste war ungültiges awk und lieferte eine leere Datei, die als erkannt zählte. Sie ist repariert, und der Treiber wertet jetzt jede Mutation als blind, wenn awk mit Fehler endet oder die Ausgabe leer ist. Neue Mutanten für ID-Präfix und Textsperre.
  Grenze bleibt: Inhalte ohne bekanntes Muster in gewöhnlichen Dateien erkennt keine Schicht.
