# Sicherheitslücken melden

Dieses Repo enthält Werkzeuge, die Daten schützen sollen: den Guard
(`hooks/guard-geschuetzte-daten.sh`), den Secret-Scan (`hooks/ci-secret-scan.sh`), die git-Hooks
und Vorlagen unter `hooks/` sowie die Workflows unter `.github/workflows/`. Eine Lücke darin kann
dazu führen, dass geschützte Dateien unbemerkt in ein Repo gelangen.

## Was schon bekannt ist

Die bekannten Grenzen des Guards stehen in [hooks/README.md](hooks/README.md#grenzen). Was dort
beschrieben ist, gilt nicht als neue Lücke. Ein Weg, den Guard oder den Scan zu umgehen, der dort
nicht steht, ist eine.

## Wie melden

Bitte per Mail an **info@sitelook.gmbh**, nicht als öffentliches Issue. Hilfreich sind:

- der betroffene Teil und der Stand (Commit),
- ein Befehl oder eine Dateifolge, mit der sich der Fall nachstellen lässt,
- was erwartet war und was passiert ist.

Bitte keine echten Zugangsdaten, Kundendaten oder anderen vertraulichen Angaben mitschicken,
auch nicht in der Mail; ein Platzhalter genügt für den Nachweis. Öffentliche Issues sind für
alles andere da, aber nie für vertrauliche Angaben.

Eine Reaktionszeit sagen wir nicht zu.
