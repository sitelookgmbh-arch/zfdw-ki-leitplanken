Added
- **Praxisfall PF-25 (Klasse K3, Belegstärke C):** Eine Bewertung über Textmuster schrieb einer
  Arbeitsregel für ein Sprachmodell eine Wirkung zu, die eine verblindete Handkodierung derselben
  Antworten nicht zeigt. Die Fallkarte nennt nur aggregierte Zahlen aus `zahlen.txt` im
  Fallordner. Sie trifft ausdrücklich keine Aussage darüber, ob die Regel wirkt. Ein
  synthetisches Mini-Beispiel mit vier erfundenen Antworten stellt den Mechanismus nach:
  vorher rot, nachher grün, zwei Mutanten rot.
- **Fallkarten-Prüfung:** `praxisfaelle/pruefen.py` gleicht Zahlen auch gegen eine Datei
  `./<name>.txt` im Ordner der Fallkarte ab. Erlaubt ist nur eine Datei, die physisch direkt im
  Fallordner liegt; ein Symlink wird abgelehnt, ebenso ein doppelter Schlüssel. Der Wert wird
  genau verglichen, ein Dezimalkomma gilt dabei als Punkt. Tests in `test_pruefen.py` prüfen das,
  mit Rot-Beweis. Die Nachstellung von PF-25 läuft im CI-Job „Praxisfälle“ unter Linux.
