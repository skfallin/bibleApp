# Segnalibro e note: piano

**Goal:** un cartoncino infilato nel libro elenca i passi segnati, ognuno con il suo segno e una nota. Da lì si torna al passo e si salva la pagina intera.

**Architecture:** una nota è un campo del segno; una pagina salvata è un segno di forma `page`, mai dipinto. `Reader.visible` dice quali versetti si vedono. L'anteprima di un passo usa lo stesso impaginatore del libro, quindi le parole hanno gli stessi indici e il segno è quello vero.

**Tech Stack:** Swift 6, SwiftUI, TextKit 1, JSON su disco.

**Spec:** `docs/superpowers/specs/2026-12-26-bible-app-design.md`, sezione «Segnalibro».

**Esecuzione:** nel thread principale, ramo `segnalibro`.

## Global Constraints

- Il segnalibro è il primo pulsante della colonna. Sta sopra la pagina destra; da chiuso copre la pagina.
- Toccando un passo si torna lì. Si resta nella versione aperta se ha il passo, altrimenti si apre quella del segno.
- La pagina intera si salva come intervallo di versetti.
- «Riduci movimento»: dissolvenza. Pulsanti nominati per VoiceOver.
- Tutto resta sul dispositivo; i segni già salvati si leggono ancora.

## Review Focus

- «Annulla» dopo aver scritto una nota: la nota resta.
- Un segno che ne assorbe un altro ne eredita la nota.
- App chiusa mentre si scrive: la bozza è salvata.
- Tastiera aperta: il libro non si reimpagina e il campo resta visibile.
- La gomma non cancella le pagine salvate.

## Task

1. **Segni** (`Mark.swift`, `MarkDrawing.swift`, `Recognition.swift`). `Mark.note`, `Shape.page`, `Marks.write(_:on:)`. Prove: file vecchio, annulla, unione, gomma.
2. **Posizione** (`BookText.swift`, `Reader.swift`, `BookView.swift`). `BookText.offset(of:book:version:)`, `Reader.visible`, `Reader.open(_:)`. Prove: ogni parola torna al suo carattere; altra versione; libro mancante; versetti visibili.
3. **Anteprima** (`Passage.swift`). Prova: il segno cade nel ritaglio anche in fondo a un versetto lungo.
4. **Cartoncino** (`BookmarkPanel.swift`, `App.swift`). Schermate aperto, chiuso, vuoto, con tastiera.
