# Giro pagina: piano

**Goal:** sfogliare il Vangelo di Giovanni sul Duo con un foglio che segue il dito.

**Architecture:** `FoldGeometry` calcola la piega (solo matematica). `PageTurn` tiene lo stato del gesto e della molla. `BookLayout` impagina con TextKit 1 e disegna le pagine. `BookView` riceve i tocchi e fa disegnare tutto a uno shader Metal.

**Tech Stack:** Swift, UIKit, Metal, TextKit 1, XcodeGen. Nessuna dipendenza esterna.

**Spec:** `docs/superpowers/specs/2026-12-26-bible-app-design.md`

**Esecuzione:** nel thread principale, senza sottoagenti.

## Global Constraints

- iOS 27.2 o successivo, team `SM6JP8GCW9`, bundle `com.skfallin.bibbia`.
- Funziona senza internet. Nessun dato lascia il telefono.
- La disposizione dipende dallo spazio, non dalla cerniera.
- Con "Riduci movimento" attivo: dissolvenza.

## Review Focus

- Dito che tira oltre il limite del foglio: la carta non si stacca dalla piega centrale.
- Foglio ripreso mentre sta cadendo: riparte da dove si trova.
- Prima e ultima pagina: il foglio resiste e torna indietro.
- Cambio di dimensione dello schermo: si resta sullo stesso versetto.
- Indicazioni "(H26-34)": si tolgono solo quelle, le parentesi vere restano.

## Task 1: testo e impaginazione

**Files:** `Sources/BookText.swift`, `Sources/BookLayout.swift`, `Resources/riv-43.json`, `Tests/BookTextTests.swift`

**Produces:**
- `BookText.clean(_ verse: String) -> String`
- `BookText.load(name: String, resource: String) throws -> NSAttributedString`
- `BookLayout(text:metrics:)`, `.pageCount`, `.page(containing: Int) -> Int`, `.firstCharacter(of: Int) -> Int`, `.draw(page:in:)`

- [ ] Test: `clean("(H26-34) Esse furon")` dà `"Esse furon"`; `clean("(così disse)")` resta uguale.
- [ ] Test: le pagine coprono tutto il testo, senza buchi né ripetizioni.
- [ ] Test: `page(containing: firstCharacter(of: n)) == n` per ogni pagina.
- [ ] Implementazione, test verdi, commit.

## Task 2: geometria della piega

**Files:** `Sources/FoldGeometry.swift`, `Tests/FoldGeometryTests.swift`

**Produces:** `Fold(normal:tangent:radius:)`, `Fold.make(edge:finger:height:maxRadius:) -> Fold?`, `Fold.clamp(finger:edge:height:) -> SIMD2<Float>`

- [ ] Test: il bordo del foglio, avvolto sulla piega, finisce esattamente sotto il dito.
- [ ] Test: per molte posizioni del dito, anche fuori schermo, i due estremi della piega centrale restano fermi.
- [ ] Test: a giro completato il raggio è zero.
- [ ] Implementazione, test verdi, commit.

## Task 3: gesto e molla

**Files:** `Sources/PageTurn.swift`, `Tests/PageTurnTests.swift`

**Produces:** `PageTurn(direction:single:width:touch:blocked:)`, `.drag(to:)`, `.release(velocity:)`, `.step(_ dt:) -> Outcome?`, `.regrab(at:)`

- [ ] Test: rilascio oltre metà completa; rilascio vicino all'inizio torna indietro; un colpo veloce vince sulla posizione.
- [ ] Test: `regrab` non fa saltare il foglio.
- [ ] Test: a inizio e fine libro il giro torna sempre indietro.
- [ ] Implementazione, test verdi, commit.

## Task 4: disegno e prova sul Duo

**Files:** `Sources/Shaders.metal`, `Sources/BookView.swift`, `Sources/App.swift`, `project.yml`

- [ ] Shader: fronte, retro, pagina sotto, curvatura, ombre, piega centrale.
- [ ] Aperto: due pagine. Stretto o verticale: una.
- [ ] VoiceOver legge le pagine e le gira.
- [ ] Prova al simulatore: aperto, chiuso, foglio a metà, inizio e fine libro.
- [ ] Installazione sul Duo fisico.
