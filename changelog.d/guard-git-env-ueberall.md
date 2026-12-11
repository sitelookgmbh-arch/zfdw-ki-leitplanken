Security
- **`GIT_*`-Variablen überall in der Zeile:** Bei `git add`/`git commit` sperrt der Guard jetzt auch quotierte Zuweisungen (`env "GIT_DIR=…" git add`), Zuweisungen vor `command`/`env`, `+=` sowie in Ketten jede Zuweisung oder jeden Export eines `GIT_*`-Namens (`export`, `declare -x`, `typeset -x`, `export GIT_DIR` ohne Wert). Bisher endeten diese Formen mit Exit 0.
- Text wie `GIT_DIR=x` in der Commit-Nachricht eines einfachen Befehls sperrt nicht mehr (Fehlalarm behoben); in Ketten bleibt die Sperre fail-closed.
