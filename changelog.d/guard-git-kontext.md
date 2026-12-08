Security
- **Git-Zielkontext:** Der Guard misst wiederholte `-C` sowie `--git-dir`/`--work-tree` im tatsächlichen Zielarbeitsbaum und verwendet dessen Schutzmuster. Physische Pfadauflösung berücksichtigt Symlinks und `..`; nicht auflösbare Kontexte blockieren mit Exit 2.
- Shell-Ausdrücke und `cd`-/`pushd`-Ketten werden weiterhin im Repo aus `cwd` gemessen.
- Die Kontextprüfung unterscheidet globale Optionswerte vom Git-Unterbefehl und sperrt gleichnamige Optionen anderer Programme nicht.
- Git mit Pfadpräfix (`/usr/bin/git`, `./git`) und nach `command`, `exec` oder `env` wird als Git-Aufruf erkannt und im Zielkontext gemessen; bisher endeten diese Aufrufe ohne Prüfung mit Exit 0.
- Ein Git-Pfad in Anführungszeichen (`"/usr/bin/git"`, `'./git'`) wird erkannt; Zuweisungen an `GIT_*` vor einem Git-Aufruf (mit oder ohne `env`) sperren mit Exit 2, statt im falschen Repo zu messen.
