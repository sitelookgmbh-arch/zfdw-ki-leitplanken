Changed
- **Methode 04, Indexgrenze als Klasse:** Die Schichtentabelle nennt als Lücke des Werkzeug-Guards
  jetzt alle geschützten Dateien, die schon unverändert im Index liegen, bei jedem Befehl (`git commit`
  mit oder ohne `-a` und Pfade, erneutes `git add`), wie `hooks/README.md`. Vorher stand dort nur
  „schon gestagte Dateien bei `git commit -m`“.
