Security
- **Guard: zwei Umgehungen geschlossen, zweite Begriffsliste geschützt:** Ein `'` in doppelten
  Anführungszeichen oder hinter einem Backslash verdeckte eine Expansion bis zum nächsten `'`;
  solche Zeilen gelten jetzt ganz als möglicherweise expandierend. Ein Pfad in einfachen
  Anführungszeichen mit Zeilenumbruch sperrt, statt ohne den Umbruch gemessen zu werden.
  `.herkunft-begriffe-infrastruktur` steht in den Vorgabemustern, in der Mustervorlage und in
  den Pfadregeln für gitleaks. Je ein Testfall und eine Mutante im Rot-Beweis belegen beide
  Sperren; der Kopfkommentar des Guards nennt den Pfad über `$CLAUDE_PROJECT_DIR`.
