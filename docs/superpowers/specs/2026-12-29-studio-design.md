# Studio: le parole originali accanto al testo

Stato: chiesto il 29 dicembre 2026. L'utente ha visto un bozzetto e ha scelto lo scopo («capire le parole originali»), poi ha chiesto di fare tutto.

Le voci segnate **(scelta mia)** non sono state decise dall'utente: si possono cambiare.

## Perché

Capire che cosa dice un versetto nella lingua in cui è stato scritto, senza conoscere il greco o l'ebraico e senza lasciare la pagina.

## Obiettivi

- Tenendo premuto un versetto, «Studia» compare accanto a «Segna qui» e divide lo schermo: metà Bibbia, metà studio.
- Il versetto resta evidenziato anche cambiando versione, e per 4 secondi dopo la chiusura con «Fine».
- Si tocca un versetto e se ne vedono le parole: scrittura originale, pronuncia, significato in italiano.
- Si tocca una parola e si leggono i suoi significati, la sua forma e gli altri versetti in cui compare; da lì ci si va.
- Vale per l'Antico e per il Nuovo Testamento, senza internet.

## Fuori

Commentari, note di studio, collegamento fra la singola parola italiana e quella originale, ricerca per parola **(scelta mia)**.

## Le strade considerate

1. **Dati liberi dentro l'app, significati scritti in italiano.** Funziona senza internet; l'app cresce di 13 MB. È quella scelta **(scelta mia)**.
2. **Gli stessi dati con i significati in inglese.** Nessuna traduzione da controllare, ma chi legge in italiano si ferma.
3. **Un servizio in rete.** App leggera, ma smette di funzionare senza internet e i testi restano di altri.

## Come funziona

- Sullo schermo largo la Bibbia sta a sinistra e lo studio a destra; su quello alto, sopra e sotto **(scelta mia)**.
- Penna e studio non stanno aperti insieme **(scelta mia)**.
- Il pannello entra subito. La pagina si stringe quando la sua metà è impaginata: nei Salmi, la prima volta, dopo qualche secondo.
- I dati seguono i numeri della Riveduta; per le altre versioni si passa da `Numbering`.
- Un versetto senza parole nei testi usati, o un libro aggiunto, lo dice con un messaggio.

## Fonti

MACULA Greek (Biblica) per il greco; TAHOT e TBESH (Tyndale House, STEPBible.org) per l'ebraico. Tutte CC BY 4.0, citate nell'app e in `CREDITS.md`. `tools/studio.py` costruisce `Resources/Study`; i significati stanno in `tools/studio.tsv`.

## Limiti

- I significati sono scritti con l'aiuto dell'AI e nessun esperto li ha controllati. Circa 170 erano incerti già in partenza.
- Sono in forma da dizionario: «confidare», non «confido».
