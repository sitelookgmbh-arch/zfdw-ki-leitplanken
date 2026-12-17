Added
- **Praxisfälle:** neuer Ordner `praxisfaelle/` mit Vorlage für Fallkarten, Übersicht und
  Klassen K1–K10. PF-01 (Sperre nach Wortlaut) verweist auf U1; ein Abgleich prüft jede Zahl
  der Fallkarte gegen die Ergebnisdateien von U1. PF-05 (Beschreibung verspricht mehr, als
  geprüft ist) wird in einem synthetischen Mini-Repo nachgestellt: vorher rot, nachher grün,
  zwei Mutanten rot. `praxisfaelle/pruefen.py` prüft Pflichtfelder, Zahlen und absolute Wörter,
  mit Rot-Beweis; ein eigener CI-Job führt alles aus, dazu die T3-Prüfung über `praxisfaelle/`.
  Der Prüfer wertet HTML-Kommentare nicht als Inhalt, lehnt leere Abschnitte, leere oder reine
  Kommentar-Befehlsblöcke, doppelte Felder und interne Felder in jeder Schreibweise ab und
  meldet jede Zahlenzeile, deren Quelle sich nicht auswerten lässt. Interne Felder erkennt er
  auch hinter Zitat-, Listen- und Code-Auszeichnung; eine Tabelle zählt als Inhalt ihres
  Abschnitts. Die Vorlage lässt statt einer eigenen Nachstellung den Verweis auf eine
  Untersuchung mit eigenem Rot-Beweis zu.
- **Herkunfts-Gate:** zweite lokale Begriffsliste `.herkunft-begriffe-infrastruktur` für Namen
  des eigenen Betriebs, mit öffentlicher Vorlage, die nur Klassen und erfundene Beispiele nennt.
  Liegt sie vor, wird sie mitgeprüft; für `praxisfaelle/` ist sie Pflicht (sonst Exit 2), auch
  über Symlinks und beim Aufruf aus dem Fallordner. Ausgenommen sind nur die Listen, die beiden
  Vorlagen und das Gate selbst; gleichnamige Dateien an anderer Stelle werden geprüft.
- **T3-Prüfung:** Test, dass ein ausdrücklich genannter, aber fehlender Pfad weiter mit Exit 2
  endet; der Standardumfang bleibt `untersuchungen/` und `changelog.d/`.

Fixed
- **Herkunfts-Gate:** Ein letzter Begriff ohne abschließenden Zeilenumbruch in der
  Begriffsdatei wurde nicht geprüft; jetzt schon (Testfall in `test-herkunft.sh`).
