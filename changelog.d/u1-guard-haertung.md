Added
- **Untersuchung U1, Härtung eines Git-Guards im KI-Review:** retrospektive Fallstudie über
  18 Review-Runden an #25 und #26 mit 72 Befunden. Rohdaten als CSV, Kodierbuch v2.1 mit
  Versionsregel, Erst- und Zweitkodierung (Mensch und Sprachmodell) mit Abgleich, und
  `messung/auswerten.py`, das die Zahlen des Berichts aus den Rohdaten rechnet (κ und
  Krippendorffs α, eingeordnet nach Krippendorffs Schwellen); sieben Kennzahlen übernimmt es aus
  gespeicherten Messergebnissen. Dazu Mutantenkurve und historische Gegenfälle als Skripte (ein
  Gegenfall zählt nur mit belegter Wirkung in einer isolierten Vorrichtung), eine T3-Prüfung
  gegen Spuren des internen Betriebs (auch Dateinamen, Groß-/Kleinschreibung, URL-Kodierung,
  HTML-Entities, JSON-escaped und Backslash-Pfade, Umfang einschließlich `changelog.d/`; eine
  konservative Hilfsprüfung, kein Herkunftsbeweis), eine Strukturprüfung der Kodierexporte
  (eindeutige Spaltennamen, gleiche Zeilenbreite) und ein CI-Job `u1`. Vorlage für weitere Untersuchungen:
  `untersuchungen/VORLAGE.md`.
