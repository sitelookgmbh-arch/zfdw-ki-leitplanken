# Optionsabgleich: `git add` und `git commit` im Guard

Grundlage ist die Optionsliste aus `git add -h` und `git commit -h` von **git 2.50.1** (Stand
12.12.2026). Jede Option ist am Guard geprüft; „zugelassen“ heißt, der Guard liest die Form
und misst sie. Für alle zugelassenen Formen gilt zusätzlich die Expansionsregel aus
[`README.md`](README.md): `$`, Backtick, Backslash und `!` nur innerhalb einfacher
Anführungszeichen, unquotierte Globs nur hinter `--`.

Eine neuere Git-Version kann Optionen ergänzen. Unbekannte Optionen sperren (Positivliste),
eine neue Option wird also nicht still zugelassen, sondern erzeugt einen Fehlalarm, bis sie
hier geprüft und eingetragen ist.

## git add

| Option | Guard | Begründung |
|---|---|---|
| `-n`, `--dry-run` | zugelassen | stagt nichts; gemessen wie `add` (schlimmstenfalls Fehlalarm) |
| `-v`, `--verbose` | zugelassen | nur Ausgabe |
| `-f`, `--force` | zugelassen | gemessen mit `-f` (gezielt und breit) |
| `-u`, `--update` | zugelassen | gemessen mit `-u` |
| `-A`, `--all`, `--no-ignore-removal` | zugelassen | gemessen mit `-A` |
| `-N`, `--intent-to-add` | zugelassen | der Pfad kommt in den Index, gemessen wie `add` |
| `--` | zugelassen | danach nur Pfade; Globs erst hier |
| `-i`, `--interactive`, `-p`, `--patch`, `-e`, `--edit` | sperrt | interaktiv bzw. Editor, Wirkung nicht messbar |
| `--renormalize`, `--refresh`, `--ignore-errors`, `--ignore-missing`, `--sparse`, `--chmod`, `--no-all`, `--ignore-removal` | sperrt | nicht in der Positivliste (abweichende oder nicht gemessene Wirkung) |
| `--pathspec-from-file`, `--pathspec-file-nul` | sperrt | Pfade aus einer Datei, nicht sichtbar |

## git commit

| Option | Guard | Begründung |
|---|---|---|
| `-m`/`--message`, `-c`/`--reedit-message`, `-C`/`--reuse-message`, `--author`, `--date`, `--fixup`, `--squash`, `--trailer`, `--cleanup` | zugelassen | Daten oder Commit-Verweis, kein Pfad; Expansionsregel gilt ohne Ausnahme, keine unquotierten Globs. `-m "$(cat <<'EOF' … )"` sperrt (bewusster Fehlalarm, Ausweg `-F -`) |
| `-F`/`--file` | nur `-F -`/`--file=-` mit Here-Document `<<'WORT'` im selben Abschnitt | empfohlener Ersatz für die entfernte Form `-m "$(cat <<'WORT' … )"`: der Text kommt über stdin, nie als Argument (eine mehrzeilige Nachricht ganz in einfachen Anführungszeichen, `-m 'Titel⏎Text'`, ist ebenfalls zulässig); eine Datei trüge ihren Inhalt in die Nachricht; ohne Here-Document käme die Nachricht von einer unbekannten Standardeingabe |
| `-t`/`--template` | sperrt | Dateiinhalt als Nachrichtenvorlage |
| `-a`/`--all` | zugelassen | gemessen mit `-u` |
| `-i`/`--include`, `-o`/`--only`, Pfade | zugelassen | gemessen gezielt mit `-u` |
| `--interactive`, `-p`/`--patch` | sperrt | können Unverfolgtes stagen |
| `-q`, `-v`, `-s`/`--signoff`, `-z`/`--null`, `--status`/`--no-status`, `--dry-run`, `--short`, `--branch`, `--porcelain`, `--long`, `--amend`, `--no-edit`, `--reset-author`, `--allow-empty`, `--allow-empty-message`, `--no-post-rewrite`, `-u`/`--untracked-files` | zugelassen | Ausgabe, Nachricht oder Metadaten; stagen nichts zusätzlich |
| `-e`/`--edit` | zugelassen | **Grenze:** Editor mit Zustandsänderung (README, Grenzen) |
| `-S`/`--gpg-sign`, `--no-gpg-sign` | zugelassen | **Grenze:** startet `gpg.program` aus der Konfiguration |
| `--trailer` | zugelassen | **Grenze:** `trailer.<key>.cmd` aus der Konfiguration kann laufen |
| `-n`/`--no-verify`, `--verify` | zugelassen | `--no-verify` überspringt den pre-commit-Hook (Guard `--staged` und Scanner); der PreToolUse-Guard misst trotzdem |
| `--ahead-behind`, `--post-rewrite` | sperrt | nicht in der Positivliste (harmlos, Fehlalarm) |
| `--pathspec-from-file`, `--pathspec-file-nul` | sperrt | Pfade aus einer Datei |

## Optionen mit Dateiargument

`-F`/`--file`, `-t`/`--template` und `--pathspec-from-file` (bei beiden Befehlen). Zugelassen
ist davon nur `-F -`/`--file=-`, und nur zusammen mit einem Here-Document in der
zugelassenen Form; die Nachricht kommt dann aus der Befehlszeile, die der Guard selbst liest,
und erreicht git über stdin. Seit Fixrunde 8 ist das der empfohlene Ersatz für die
frühere Ausnahme `-m "$(cat <<'WORT' … )"`, die entfällt (R-H1). Daneben bleibt eine
mehrzeilige Nachricht ganz in einfachen Anführungszeichen zulässig (`-m 'Titel⏎Text'`).
