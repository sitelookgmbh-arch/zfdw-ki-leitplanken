Added
- **Praxisfälle:** neuer Ordner `praxisfaelle/` mit Vorlage für Fallkarten, Übersicht und
  Klassen K1–K10. PF-01 (Sperre nach Wortlaut) verweist auf U1; ein Abgleich prüft jede Zahl
  der Fallkarte gegen die Ergebnisdateien von U1. PF-05 (Beschreibung verspricht mehr, als
  geprüft ist) wird in einem synthetischen Mini-Repo nachgestellt: vorher rot, nachher grün,
  zwei Mutanten rot. `praxisfaelle/pruefen.py` prüft Pflichtfelder, Zahlen und absolute Wörter,
  mit Rot-Beweis; ein eigener CI-Job führt alles aus, dazu die T3-Prüfung über `praxisfaelle/`.
- **Herkunfts-Gate:** zweite lokale Begriffsliste `.herkunft-begriffe-infrastruktur` für Namen
  des eigenen Betriebs, mit öffentlicher Vorlage, die nur Klassen und erfundene Beispiele nennt.
  Liegt sie vor, wird sie mitgeprüft; für `praxisfaelle/` ist sie Pflicht (sonst Exit 2).
- **T3-Prüfung:** Test, dass ein ausdrücklich genannter, aber fehlender Pfad weiter mit Exit 2
  endet; der Standardumfang bleibt `untersuchungen/` und `changelog.d/`.

Fixed
- **Herkunfts-Gate:** Ein letzter Begriff ohne abschließenden Zeilenumbruch in der
  Begriffsdatei wurde nicht geprüft; jetzt schon (Testfall in `test-herkunft.sh`).
