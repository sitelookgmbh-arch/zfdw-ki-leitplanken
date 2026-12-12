#!/usr/bin/env python3
"""Vergleicht den Guard mit dem Ausgangsstand, ohne Shell-Code auszuführen."""
from collections import Counter
import json
import os
from pathlib import Path
import shlex
import subprocess
import tempfile

# VERGLEICH_ROOT: fuer Mutanten dieser Datei im Rot-Beweis (Kopie ausserhalb des Repos).
root = Path(os.environ.get('VERGLEICH_ROOT') or Path(__file__).resolve().parents[2])
new = Path(os.environ.get('GUARD', root / 'hooks/guard-geschuetzte-daten.sh')).resolve()
# N-1: Der Ausgangsstand e983bd6 kommt per git show. Im flachen Klon fehlt er; dann
# verstaendlich abbrechen statt mit einem Traceback.
if subprocess.run(['git', 'cat-file', '-e', 'e983bd6^{commit}'], cwd=root,
                  capture_output=True).returncode != 0:
    raise SystemExit('Abbruch: Der Verhaltensvergleich braucht die Git-Historie bis e983bd6. '
                     'Flacher Klon? Historie nachladen: git fetch --unshallow '
                     '(CI: actions/checkout mit fetch-depth: 0).')
with tempfile.TemporaryDirectory() as tmp:
    tmp = Path(tmp)
    old = tmp / 'alt.sh'
    old.write_bytes(subprocess.check_output(['git', 'show', 'e983bd6:hooks/guard-geschuetzte-daten.sh'], cwd=root))
    old.chmod(0o755)
    log = tmp / 'vergleich.log'
    log.touch()
    # Jeder Aufruf des Wrappers hinterlaesst zuerst eine Zeile hier, unabhaengig vom Log
    # (R-M2): Aufrufe und Logzeilen muessen gleich viele sein.
    aufrufe = tmp / 'aufrufe.log'
    aufrufe.touch()
    wrapper = tmp / 'vergleich.sh'
    wrapper.write_text('''#!/bin/bash
printf 'aufruf\\n' >> "$VERGLEICH_AUFRUFE"
input=$(/bin/cat)
printf '%s' "$input" | /bin/bash "$VERGLEICH_ALT" "$@" >/dev/null 2>&1
alt=$?
printf '%s' "$input" | /bin/bash "$VERGLEICH_NEU" "$@" >/dev/null 2>&1
neu=$?
if printf '%s' "$input" | jq -r '.tool_input.command // empty' | /usr/bin/grep -qE -- '(^|[;&|[:space:]])git[[:space:]]+(-C|--git-dir|--work-tree)([=[:space:]]|$)'; then
  art=Kontext
else
  art=Vergleich
fi
# Fixture-Zustand: was git status im cwd zeigt (sortiert, kommagetrennt).
ort=$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null)
zustand=$(git -C "$ort" status --porcelain --untracked-files=all 2>/dev/null | LC_ALL=C sort | tr '\\n' ',')
jq -cn --arg art "$art" --arg alt "$alt" --arg neu "$neu" --arg zustand "$zustand" \\
  --arg befehl "$(printf '%s' "$input" | jq -r '.tool_input.command // empty')" \\
  '[$art, $alt, $neu, $befehl, $zustand]' >> "$VERGLEICH_LOG" 2>/dev/null \\
  || printf '["%s","%s","%s","?","?"]\\n' "$art" "$alt" "$neu" >> "$VERGLEICH_LOG"  # ohne jq im PATH
# Die Verdrahtungsprobe erwartet neben dem Exitcode eine Ausgabe.
echo "BLOCKIERT Vergleich: $art" >&2
exit "$neu"
''')
    wrapper.chmod(0o755)
    env = dict(os.environ, GUARD=str(wrapper), VERGLEICH_ALT=str(old), VERGLEICH_NEU=str(new), VERGLEICH_LOG=str(log),
               VERGLEICH_AUFRUFE=str(aufrufe))
    suite = tmp / 'suite.sh'
    source = subprocess.check_output(['git', 'show', 'e983bd6:hooks/tests/test-guard.sh'], cwd=root, text=True)
    source = source.replace('VORLAGEN="$(cd "$(dirname "$0")/.." && pwd)"', 'VORLAGEN=' + shlex.quote(str(root / 'hooks')))
    suite.write_text(source)
    result = subprocess.run(['bash', str(suite)], env=env, capture_output=True, text=True)
    print(result.stdout, end='')
    if result.returncode:
        raise SystemExit(result.returncode)
    repo = tmp / 'repo'
    repo.mkdir()
    subprocess.run(['git', 'init', '-q', str(repo)], check=True)
    commands = ["grep -rn 'TODO$' --exclude-dir=.git .", "git commit -m 'Preis 5$'",
                'echo x; git add "$f"', 'cd ../b && git add .env', '(git add .env)',
                'x=$(git rev-parse HEAD)', 'pushd ../b && git add .env',
                'make -C "$X"', 'tar -C "$d" -xf x', 'grep -C 3 "$m" f',
                'git --unknown add .env', 'git -c core.worktree=../b add *.dat',
                # Fixrunde 3 (#26): add/commit nur noch ohne andere Befehle, ohne & | ||.
                'git status && git add a.md', 'git add a.md 2>&1 | tail -3',
                'git log -1 --output=.env; git add .env', 'git add a.md & git add b.md',
                'git add notes#1.md',
                # Mini-Fixrunde 4 (#26): fuehrendes = (zsh EQUALS), Abschnitt nur aus Umleitung.
                'git add =.env', 'git add a=b.md', 'git add a.md; >/dev/null',
                # Fixrunde 5 (#26): Zeichen-Positivliste fuer Pfadwoerter.
                'git add ""=.env', 'git add "a.md"', "git add 'a=b.md'", 'git add :/',
                'git commit -m',
                # Fixrunde 6 (#26): Globs nur hinter --, interaktive Modi, -F nur mit -.
                'git add *.md', 'git add -- *.md', 'git commit --interactive -m x',
                'git commit -F notiz.txt', 'git commit -t vorlage.txt -m x',
                # Fixrunde 7 (#26): Expansion nur in einfachen Quotes, Messfehler sperren.
                'git commit -m "Preis $5"', "git commit -m 'Preis $5'", 'git commit -m "$@"',
                'git add fehlt.md',
                # Fixrunde 8 (#26): keine Ausnahme mehr fuer -m "$(cat <<'EOF' … )".
                "git commit -m \"$(cat <<'EOF'\nx\nEOF\n)\"", "git commit -m \"$(cat <<'EOF'\nx\nEOF\n)\"\"$@\"",
                "git commit -F - <<'EOF'\nx \"$@\"\nEOF"]
    fehler = []
    # Vollstaendigkeit (R-M2): Jeder Aufruf hinterlaesst genau eine Logzeile mit genau diesem
    # Befehl, der Wrapper endet mit dem Exitcode des neuen Guards, und beide Guards enden mit
    # 0 oder 2 (ein Absturz waere sonst eine stille "Gleichheit").
    for protected in (False, True):
        if protected:
            (repo / '.env').touch()
        for command in commands:
            vorher = len(log.read_text().splitlines())
            lauf = subprocess.run([str(wrapper)], input=json.dumps({'cwd': str(repo), 'tool_input': {'command': command}}),
                                  text=True, env=env, capture_output=True)
            neu_zeilen = log.read_text().splitlines()[vorher:]
            if len(neu_zeilen) != 1:
                fehler.append(('Logzeilen', len(neu_zeilen), command, protected))
                continue
            row = json.loads(neu_zeilen[0])
            if row[3] != command:
                fehler.append(('Befehl im Log', row[3], command))
            if row[1] not in ('0', '2') or row[2] not in ('0', '2'):
                fehler.append(('Exitcode nicht 0/2', row[1], row[2], command))
            if str(lauf.returncode) != row[2]:
                fehler.append(('Wrapper-Exit', lauf.returncode, row[2], command))
    rows = [json.loads(line) for line in log.read_text().splitlines()]
    anzahl_aufrufe = len(aufrufe.read_text().splitlines())
    if anzahl_aufrufe != len(rows):
        fehler.append(('Aufrufe ohne Logzeile', anzahl_aufrufe, len(rows)))
    # Genau eine Rueckfallzeile ohne Befehl ist erwartet: der Suite-Fall "ohne jq blockt der
    # Guard" (PATH ohne jq, der Wrapper kann den Befehl nicht lesen). Exitcodes gelten auch dort.
    rueckfall = 0
    for row in rows:
        if len(row) != 5 or row[1] not in ('0', '2') or row[2] not in ('0', '2'):
            fehler.append(('Logzeile unvollstaendig', row))
        elif row[3] == '?':
            rueckfall += 1
    if rueckfall != 1:
        fehler.append(('Rueckfallzeilen ohne Befehl', rueckfall, 'erwartet 1'))
    erwartete_paare = Counter((c, z) for z in ('', '?? .env,') for c in commands)
    gesehene_paare = Counter((row[3], row[4]) for row in rows if row[3] in commands)
    if gesehene_paare != erwartete_paare:
        fehler.append(('Faelle fehlen oder doppelt', sorted((erwartete_paare - gesehene_paare).elements()),
                       sorted((gesehene_paare - erwartete_paare).elements())))
    compared = [row for row in rows if row[0] == 'Vergleich']
    # Gewollte Abweichungen (Befehl, Fixture-Zustand, alt, neu) -> Anzahl, mit Grund.
    # Zustand "" = sauberes Repo, "?? .env," = unverfolgte .env. Jede muss genau so oft auftreten.
    erwartet = Counter({
        # Seit #26: $ in einfachen Quotes ist woertlich; ohne git add/commit nichts zu messen.
        ("grep -rn 'TODO$' --exclude-dir=.git .", '?? .env,', '2', '0'): 1,
        # Seit #26: commit ohne -a und ohne Pfade stagt nichts.
        ("git commit -m 'Preis 5$'", '?? .env,', '2', '0'): 1,
        # Seit #26: git direkt nach "(" wird erkannt; Positivliste sperrt Subshells.
        ('(git add .env)', '', '0', '2'): 1,
        # Dasselbe mit unverfolgter .env: e983bd6 liess sie durch (Datenabfluss), jetzt Sperre.
        ('(git add .env)', '?? .env,', '0', '2'): 1,
        # Positivliste (#26 Fixrunde 2): Vorsaetze, Ketten mit anderen Programmen und
        # globale Optionen ausser -C sperren, auch ohne geschuetzte Datei.
        ('cd ../b && git add .env', '', '0', '2'): 1,
        ('pushd ../b && git add .env', '', '0', '2'): 1,
        ('echo x; git add "$f"', '', '0', '2'): 1,
        ('git --unknown add .env', '', '0', '2'): 1,
        ('git -c core.worktree=../b add *.dat', '', '0', '2'): 1,
        # Fixrunde 3 (#26, Codex F1/F2 @94ef6ed): Gemessen wird vor der ganzen Zeile.
        # Ein "lesender" Vorgaenger kann vorher schreiben (git log --output=.env).
        ('git log -1 --output=.env; git add .env', '', '0', '2'): 1,
        # Auch ein wirklich lesender Vorgaenger sperrt: keine Optionsliste je Befehl.
        ('git status && git add a.md', '', '0', '2'): 1,
        # Pipe in einer add-Zeile: Filter laufen gleichzeitig und koennen schreiben (sort -o).
        ('git add a.md 2>&1 | tail -3', '', '0', '2'): 1,
        # & ohne Ausfuehrungsreihenfolge, auch zwischen zwei add.
        ('git add a.md & git add b.md', '', '0', '2'): 1,
        # Mini-Fixrunde 4 (#26, Codex N1 @ed711bf): zsh ersetzt =name durch einen
        # Programmpfad (=.env -> ./.env mit . im PATH); gemessen wuerde ein anderer Pfad.
        ('git add =.env', '', '0', '2'): 1,
        # P28: Ein Abschnitt nur aus einer Umleitung ist kein leerer Abschnitt (zsh NULLCMD).
        ('git add a.md; >/dev/null', '', '0', '2'): 1,
        # Fixrunde 5 (#26): Zeichen-Positivliste fuer Pfadwoerter. Sperrt die Quote-
        # Verkettung (""=.env wird unter zsh zu ./.env) und bewusst auch harmlose Formen.
        ('git add ""=.env', '', '0', '2'): 1,
        # Bewusste Fehlalarme, Ausweg jeweils einfache Quotes ('a=b.md', 'notes#1.md', 'a.md'):
        ('git add a=b.md', '', '0', '2'): 1,
        ('git add notes#1.md', '', '0', '2'): 1,
        ('git add "a.md"', '', '0', '2'): 1,
        # Pathspec-Magie mit : ist nicht mehr zugelassen (bisher breit gemessen).
        ('git add :/', '', '0', '2'): 1,
        # Option ohne Wert am Zeilenende: nicht lesbar.
        ('git commit -m', '', '0', '2'): 1,
        ('git commit -m', '?? .env,', '0', '2'): 1,
        # Fixrunde 6 (#26, Codex-Vollpruefung @924d7a2):
        # H2 bewusster Fehlalarm: Glob vor -- (eine Datei -f machte daraus eine Option).
        # Ausweg git add -- *.md (weicht nicht ab).
        ('git add *.md', '', '0', '2'): 1,
        # H3: interaktiver Commit kann Unverfolgtes stagen (mit .env: bisher Exit 0).
        ('git commit --interactive -m x', '', '0', '2'): 1,
        ('git commit --interactive -m x', '?? .env,', '0', '2'): 1,
        # H4: Nachricht aus einer Datei bzw. Vorlage, Inhalt landet im Commit.
        ('git commit -F notiz.txt', '', '0', '2'): 1,
        ('git commit -F notiz.txt', '?? .env,', '0', '2'): 1,
        ('git commit -t vorlage.txt -m x', '', '0', '2'): 1,
        ('git commit -t vorlage.txt -m x', '?? .env,', '0', '2'): 1,
        # Fixrunde 7 (#26, Codex-Vollpruefung @cb8ff06):
        # N-H1: "$@" in der Nachricht wird zu mehreren Argumenten (z. B. -a).
        ('git commit -m "$@"', '', '0', '2'): 1,
        # Bewusster Fehlalarm: $ in doppelten Quotes, Ausweg -m 'Preis $5' (Zeile unten).
        ('git commit -m "Preis $5"', '', '0', '2'): 1,
        # Einfach quotiert ist $ woertlich; commit ohne -a stagt nichts (e983bd6 sperrte $ pauschal).
        ("git commit -m 'Preis $5'", '?? .env,', '2', '0'): 1,
        # N-H2 bewusster Fehlalarm: Pfad fehlt -> Trockenlauf scheitert -> Sperre (Ausweg: Pfad pruefen).
        ('git add fehlt.md', '', '0', '2'): 1,
        ("git add 'a=b.md'", '', '0', '2'): 1,
        # Fixrunde 8 (#26, Codex-Vollpruefung @d39726f):
        # R-H1: keine Ausnahme fuer -m "$(cat <<'EOF' … )"; zusammengesetzt mit "$@" wurde
        # das Wort zu -m xx -a. Bewusster Fehlalarm auch fuer die Form allein, Ausweg -F -.
        ("git commit -m \"$(cat <<'EOF'\nx\nEOF\n)\"", '', '0', '2'): 1,
        ("git commit -m \"$(cat <<'EOF'\nx\nEOF\n)\"\"$@\"", '', '0', '2'): 1,
        # Ausweg -F -: Text ueber stdin, commit ohne -a stagt nichts (e983bd6 sperrte $ pauschal).
        ("git commit -F - <<'EOF'\nx \"$@\"\nEOF", '?? .env,', '2', '0'): 1,
    })
    gesehen = Counter((row[3], row[4], row[1], row[2]) for row in compared if row[1] != row[2])
    failures = sorted((gesehen - erwartet).items()) + [('fehlt', *e) for e in sorted((erwartet - gesehen).elements())]
    print(f'{len(compared)} Exitcode-Vergleiche ohne Kontextoption, {sum(gesehen.values())} Abweichungen '
          f'({sum((gesehen & erwartet).values())} erwartet), {len(failures)} unerwartet; '
          f'{len(rows) - len(compared)} Kontextaufrufe separat geprüft.')
    print(f'Vollständigkeit: {anzahl_aufrufe} Aufrufe, {len(rows)} Logzeilen, '
          f'{len(commands) * 2} direkte Fälle je genau einmal, {len(fehler)} Fehler.')
    for (befehl, zustand, alt, neu), anzahl in sorted(gesehen.items()):
        print(f'  Abweichung {alt}->{neu} ×{anzahl} [{zustand or "sauber"}]: {befehl!r}')
    if failures or fehler:
        print(failures, fehler)
        raise SystemExit(1)
