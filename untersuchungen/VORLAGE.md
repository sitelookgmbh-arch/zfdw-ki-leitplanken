# U&lt;n&gt;: &lt;Titel&gt;

<!-- Vorlage fuer eine Untersuchung. Kopieren nach untersuchungen/u<n>-<kurzname>/README.md.
     Jede Zahl im Bericht kommt aus ergebnisse/, nicht von Hand. -->

> **Für Entscheider:** &lt;Satz 1: was herausgefunden wurde, mit Größenordnung&gt;.
> &lt;Satz 2: was das für den Einsatz bedeutet, und wofür es NICHT spricht&gt;.

| Feld | Wert |
|---|---|
| Stand | &lt;Datum&gt; |
| Art | &lt;z. B. retrospektive, explorative historische Fallstudie&gt;, nicht vorregistriert |
| Status | `gueltig` \| `update-ausstehend` \| `verfallen` |
| Kodierbuch | Version &lt;x.y&gt; (`rohdaten/kodierbuch.md`), falls kodiert wird |
| Verfallsdatum | &lt;Datum oder Ereignis, ab dem neu zu messen ist&gt; |

## Frage
Leitfrage, ggf. Unterfragen. Was die Studie ausdrücklich nicht beantwortet.

## Aufbau
- Fall und Begründung der Wahl; Einheit der Analyse (z. B. Befund, Runde)
- Werkzeuge mit genauer Version und Datum: Prüfmodell(e), CLI, Reasoning-Stufe, Git, Shells,
  Betriebssystem; was nicht belegt ist, steht als Lücke da
- Konfiguration und Aufträge des Prüfers: Zusammenfassung; was der Prüfer sehen und ausführen durfte
- Rollen: wer hat geprüft, gebaut, entschieden, kodiert
- Datenquellen und was aus ihnen nicht veröffentlicht wird (mit Grund)

## Messung
- ein Befehl je Messung
- Rohdaten mit SHA-256 (`messung/SHA256SUMS`)
- getrennt: (a) Rohdaten neu auswerten (b) deterministische Tests neu ausführen
  (c) LLM-Lauf wiederholen (falls ja: neues Experiment, eigener Abschnitt)

## Ergebnis
- Zahlen kommen aus der Messung, nicht von Hand
- Beweiskette: Beobachtung → Beleg (Commit, Datei:Zeile, Test) → Befund
- Gegenprobe: was das Ergebnis widerlegt hätte, und ob es geprüft wurde

## Grenzen
Interne, Konstrukt- und externe Validität; Nichtdeterminismus; nicht Geprüftes ausdrücklich als
„nicht geprüft“; Rolle der Forschenden.

## Zuordnung zu den Prüfrahmen
Tabelle: Punkt → erfüllt / teilweise / nicht anwendbar (Grund).
