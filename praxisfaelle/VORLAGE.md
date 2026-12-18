# PF-&lt;NN&gt;: &lt;Titel als Aussage&gt;

<!-- Vorlage fuer eine Fallkarte. Kopieren nach praxisfaelle/pf-<NN>-<kurzname>/README.md.
     Veroeffentlicht wird nur Stufe A3: Der Fall ist aus dem Verstandenen neu geschrieben; kein
     Satz, kein Pfad und keine Zeile stammt aus dem echten Fall. Wo es eine eigene Nachstellung
     gibt, laeuft sie in einem synthetischen Mini-Repo. Statt einer eigenen Nachstellung ist ein
     Verweis auf eine Untersuchung zulaessig, die einen eigenen Rot-Beweis fuehrt (Beispiel PF-01
     auf U1); die Fallkarte nennt dann den Befehl dieser Untersuchung. Status, Herkunft und Freigabe stehen nicht hier, sondern im internen Katalog.
     Pruefung: python3 praxisfaelle/pruefen.py (Pflichtfelder, Zahlen gegen Quellen, Woerter). -->

> **Für Entscheider:** &lt;Frage, die ein Entscheider stellen sollte&gt;
> &lt;Antwort in zwei Sätzen: was der Fall zeigt, und wofür er NICHT spricht&gt;.

| Feld | Wert |
|---|---|
| Fall-ID | PF-&lt;NN&gt; |
| Klasse | K&lt;n&gt; &lt;Name&gt; (siehe [README](README.md#klassen)) |
| Methode(n) | &lt;Nummern und Links nach methode/&gt; |
| These(n) | &lt;These in einem Satz, stützt oder widerlegt&gt; |
| Untersuchung | &lt;U&lt;n&gt; oder „keine“&gt; |
| Belegstärke | **A** reproduzierbar mit einem Befehl · **B** Artefakt intern belegt · **C** Einzelbeobachtung |
| Stand | &lt;Datum&gt; |
| Verfallsdatum | &lt;Datum oder Ereignis, ab dem der Fall neu zu prüfen ist&gt; |

## Lage
Rolle des Agenten, Art der Änderung, Werkzeugtyp. Ohne Bauform des eigenen Betriebs.

## Fehlannahme
Was alle Beteiligten für wahr hielten.

## Wie gefunden
Zweites Modell, Mutante, Live-Probe, Audit oder Zufall.

## Wirkung
Was passiert wäre oder passiert ist.

## Gegenmittel
Typ (Test, Lint-Regel, Hook, Werkzeug, Prüfregel, Freigabeschritt) und Schicht nach
[Methode 02](../methode/02_Schichten-Anweisung-Hook-Skill.md).

## Rot-Beweis
Ein Befehl. Er zeigt rot vorher, grün nachher und eine Mutante, die wieder rot wird.

```bash
<befehl>
```

## Grenzen
Was der Fall nicht zeigt.
