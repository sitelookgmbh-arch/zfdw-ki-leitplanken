Changed
- **Anweisungsdatei herstellerneutral:** Die Vorlage heißt jetzt `vorlagen/AGENTS.md` (Codex und
  die meisten Assistenten lesen sie direkt). `vorlagen/CLAUDE.md` ist eine Brücke: Sie importiert
  `@AGENTS.md`, weil Claude Code `AGENTS.md` nicht liest, sobald eine `CLAUDE.md` daneben liegt
  (https://code.claude.com/docs/en/memory). Inhalt steht nur einmal.
- **Grenze des Werkzeug-Guards als Klasse:** Was schon unverändert im Index liegt, lässt er bei
  jedem Befehl durch (nicht nur beim schlichten `git commit -m`), auch bei `-a`, Pfaden oder
  erneutem `git add`; das fängt der pre-commit-Hook. `README.md` und `hooks/README.md` sagen das.
- **Rot-Beweis Scanner:** Eine Shell-Mutante mit Syntaxfehler zählt als Fehler der Mutante
  (blind), nicht mehr als erkannt; geprüft mit `bash -n` vor dem Suite-Aufruf.
