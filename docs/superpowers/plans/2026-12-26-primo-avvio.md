# Primo avvio, avatar, obiettivo, serie, promemoria: piano

**Goal:** chi apre l'app la prima volta sfoglia sei pagine, sceglie nome, avatar e ritmo di lettura, e arriva al libro. Da lì l'app conta gli appuntamenti rispettati e ricorda i prossimi.

**Architecture:** la serie si ricalcola ogni volta da due cose salvate: i secondi letti per giorno e la storia degli obiettivi. Le regole sono funzioni pure. Le pagine del primo avvio sono SwiftUI vive quando sono ferme; durante il giro diventano immagini piegate dallo stesso motore del libro.

**Tech Stack:** Swift 6, SwiftUI, Metal, UserNotifications, WebKit per l'avatar animato.

**Spec:** `docs/superpowers/specs/2026-12-26-bible-app-design.md`, sezioni «Primo avvio» e «Obiettivo, serie e promemoria».

**Esecuzione:** nel thread principale, ramo `primo-avvio`.

## Global Constraints

- Tutto resta sul dispositivo. Nessun passo è obbligatorio e si può tornare indietro.
- La serie conta appuntamenti, non giorni di fila. Il tempo conta solo con il libro in primo piano e nessun pannello aperto.
- La serie sta accanto all'avatar, nell'indice, mai sopra le pagine.
- Il permesso per le notifiche si chiede solo dopo che si è scelto di averle. Senza permesso il resto funziona uguale.
- Riduci movimento: dissolvenza al posto del giro, avatar fermo.
- Licenza MIT di Winkfold leggibile nell'app.

## Regole della serie

- Un appuntamento copre i giorni dopo il precedente fino al suo. È rispettato se in uno di quei giorni si raggiungono i minuti scelti. Leggere in anticipo vale.
- I giorni sono quelli del calendario del posto in cui si legge, salvati come numero: fuso e ora legale non li spostano dopo.
- Una lettura cominciata prima di mezzanotte vale tutta per il giorno in cui è cominciata.
- Cambiare obiettivo non cancella la serie e non rimanda l'appuntamento già fissato; può però avvicinarlo. Più cambi nello stesso giorno valgono come uno solo.
- Livelli: «comincio adesso» 5 minuti ogni 3 giorni; «leggo ogni tanto» 10 ogni 2; «leggo spesso» 20 ogni giorno. Ora proposta 21:00.

## Review Focus

- Dati illeggibili: si mettono da parte, non si sovrascrivono.
- Permesso negato o tolto dopo: il profilo lo dice e porta alle Impostazioni.
- Apertura o chiusura del telefono durante un giro: la pagina si posa, il passo resta quello giusto.
- Testo molto grande: ogni passo scorre e il pulsante per andare avanti si raggiunge.
- App non aperta per mesi: la serie riparte da zero senza errori.

## Task

1. **Serie** (`Sources/Habit.swift`, `Tests/HabitTests.swift`). `Goal`, `Day.of(_:in:)`, `Habit { streak(on:), next(on:), isKept(on:), change(to:on:), add(_:on:) }`. Prove: pause, anticipo, mancato, cambio di obiettivo, ora legale, fuso.
2. **Profilo** (`Sources/Profile.swift`). Nome, avatar, primo avvio finito, abitudine; salvataggio e rilettura; file rotto messo da parte.
3. **Promemoria** (`Sources/Reminders.swift`). `Reminders.dates(habit:now:calendar:)` pura; pianificazione a ogni cambio. Prova: già letto, ora passata, intervallo.
4. **Avatar** (`Resources/Avatars`, `Sources/Avatar.swift`). 24 disegni, fermi e animati, con licenza.
5. **Motore del giro condiviso** (`Sources/FoldRenderer.swift`, tolto da `BookView`).
6. **Pagine del primo avvio** (`Sources/FirstRun.swift`, `Sources/FlipBook.swift`). L'ultima si gira sul libro vero.
7. **Profilo nell'indice** (`Sources/ProfilePanel.swift`, `Sources/IndexPanel.swift`, `Sources/App.swift`) e conteggio del tempo.
8. Prove, schermate aperto, chiuso e testo grande, `frontend-review`, installazione sul Duo.
