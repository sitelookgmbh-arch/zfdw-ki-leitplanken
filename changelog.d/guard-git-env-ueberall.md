Security
- **`GIT_*`-Variablen überall in der Zeile:** Bei `git add`/`git commit` sperrt der Guard jetzt auch:
  - quotierte und zusammengesetzte Zuweisungen (`env "GIT_DIR=…" git add`, `export "GIT_DI""R=…"`);
  - Zuweisungen vor `command`/`env`/`sudo`, auch nach einem Optionswert `git` (`env -u git …`), sowie `+=` und `env -S`;
  - in Ketten jede Zuweisung oder jeden Export eines `GIT_*`-Namens (`export`, `declare -x`, `typeset -x`, `export GIT_DIR` ohne Wert).
  - Bisher endeten diese Formen mit Exit 0.
- **Vorfilter:** Er erkennt Git auch direkt nach `(`, `{`, `!` und einem Backtick, über Zeilenfortsetzungen hinweg und als `g"i"t`.
- **Weniger Fehlalarme:** Ein `$` in einfachen Anführungszeichen gilt nicht mehr als Substitution. `GIT_DIR=x` in der Commit-Nachricht eines **einfachen** Befehls sperrt nicht mehr.
- **Verbleibende Fehlalarme** (Ketten, Kommentare, `-F`-Dateinamen) und Grenzen (frühere Exporte, `eval`, `source`, `bash -c`, `xargs`, Here-Strings) stehen in `hooks/README.md`.
