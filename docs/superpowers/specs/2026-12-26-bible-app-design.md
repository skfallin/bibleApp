# App Bibbia per iPhone Duo: progetto

Stato: approvato il 26 dicembre 2026, con le modifiche dell'utente su penna, primo avvio e serie di letture.

Le voci segnate **(scelta mia)** non sono state decise dall'utente: si possono cambiare.

## Perché

Leggere la Bibbia sul telefono con la sensazione di avere in mano un libro vero. Il riferimento è TypeDraw su iPhone Duo: due pagine, una piega al centro, fogli che si girano seguendo il dito. L'app deve anche aiutare a leggere con costanza.

## Obiettivi

- Il giro pagina deve sembrare vero. È la parte che decide se l'app è riuscita.
- Testo bello e comodo da leggere, con carattere e versione modificabili.
- Segnare parole con il dito e ritrovarle, ciascuna con la sua nota.
- Un obiettivo di lettura, i promemoria e una serie da non interrompere, come in Duolingo.
- Tutto funziona senza internet e senza account.

## Fuori dalla prima versione

Copertina con elastico, account, sincronizzazione, YouVersion, graffetta e frecce, note scritte sulle pagine, pubblicazione sull'App Store. La CEI 2008 e la Nuova Riveduta non si includono: serve il permesso dell'editore.

## Da evitare

- Un effetto pagina che va a scatti o parte in ritardo rispetto al dito.
- Perdere segni o note quando si cambia carattere, versione o si chiude il telefono.
- Testo biblico modificato o tagliato senza dirlo.

## Che cosa si vede

### Libro aperto

Due pagine color crema separate dalla piega, numeri di pagina in basso. A destra una colonna con quattro pulsanti rotondi: segnalibro, "Aa", penna, indice. L'app si apre sull'ultima pagina letta.

- Telefono chiuso: una pagina sola, stessi segni e stesse note.
- Aperto in verticale: una pagina sola **(scelta mia)**.
- La posizione si ricorda per versetto, non per numero di pagina: aprendo, chiudendo o cambiando carattere si resta nello stesso punto.

### Giro pagina

- Il foglio segue il dito, anche in diagonale, da destra e da sinistra.
- Angolo arrotondato, leggera curvatura vicino alla piega, ombra morbida sui due lati.
- Sul retro del foglio si vede già la pagina successiva.
- Lasciandolo a metà, il foglio finisce il giro o torna indietro secondo posizione e velocità.
- Con "Riduci movimento" attivo, dissolvenza semplice **(scelta mia)**.

### Aa

Carattere, dimensione e versione. Pochi caratteri, scelti per la lettura lunga e provati sul telefono **(scelta mia)**.

### Penna

- Cerchi, sottolineature ed evidenziazioni fatte con il dito si agganciano alle parole.
- Un segno che non è riconosciuto resta un disegno libero, legato al versetto più vicino.
- **Con Apple Pencil:** solo la penna disegna. Un dito gira pagina, due dita ingrandiscono.
- **Senza Apple Pencil:** un dito disegna, due dita ingrandiscono. Per girare pagina si spegne la penna.
- La scelta "dito" o "Apple Pencil" si fa al primo avvio. Se l'app sente toccare una Pencil passa da sola alla modalità Pencil **(scelta mia)**, perché iOS non dice alle app se una Pencil è collegata. Si può cambiare dopo.
- L'ingrandimento serve a segnare con precisione: arriva a 2,5 volte e torna normale quando si gira pagina **(scelta mia)**. Per leggere più grande si usa "Aa".
- Il Duo funziona solo con Apple Pencil (USB-C), da iOS 27.2 (fonte: supporto Apple).
- Colori, gomma e annulla.

### Segnalibro

Un cartoncino che sembra infilato nel libro, sopra la pagina destra. Elenca i passi segnati, ognuno con il suo segno e uno spazio per la nota. Toccando un passo si torna lì. Da qui si salva anche la pagina intera: si salva l'intervallo di versetti visibile **(scelta mia)**, perché le pagine cambiano con il carattere.

### Primo avvio

Animato e curato, con lo stesso linguaggio del libro: ogni passo è una pagina che si gira **(scelta mia)**.

1. Nome.
2. Avatar, scelto tra quelli di Winkfold.
3. Livello di lettura: "comincio adesso", "leggo ogni tanto", "leggo spesso". Il livello propone un obiettivo, che si può cambiare **(scelta mia)**.
4. Obiettivo: ogni quanti giorni, quanti minuti per volta (5, 10 o 20) e a che ora.
5. Come si segna: dito o Apple Pencil.
6. Richiesta del permesso per le notifiche.

### Obiettivo, serie e promemoria

- La serie conta gli appuntamenti rispettati, non i giorni di fila: chi legge ogni tre giorni non la perde nei giorni di pausa **(scelta mia)**.
- Un appuntamento è rispettato quando si raggiungono i minuti scelti entro la scadenza. Il tempo conta solo con il libro in primo piano **(scelta mia)**.
- La serie si vede accanto all'avatar, non sopra le pagine **(scelta mia)**.
- Il promemoria arriva il giorno dell'appuntamento all'ora scelta e si ripete con lo stesso intervallo. Se si è già letto, quello del giorno non arriva.
- Senza permesso l'app funziona uguale. Tutto si può cambiare dopo, da una voce nell'indice **(scelta mia)**.

## Testi

| Versione | Libri | Nota |
|---|---|---|
| Riveduta 1927 | 66 | Predefinita |
| Diodati 1885 | 66 | |
| Bibbia della libertà 2026 | 78 | Etichetta "bozza" visibile nel menu |

Tutte e tre sono di pubblico dominio e stanno dentro l'app.

**Bibbia della libertà.** Nei 41 versetti delicati confrontati con la Riveduta e con la World English Bible (WEB) non ci sono alterazioni di dottrina. Il resto del testo non è stato controllato. L'editore, eBible.org, la definisce una bozza. Dichiara che la versione russa della stessa serie è una traduzione della WEB, dall'inglese, fatta con l'aiuto dell'intelligenza artificiale. Quella italiana ha esattamente gli stessi versetti della WEB: è molto probabile che sia nata allo stesso modo, ma non c'è una dichiarazione esplicita.

**Libri in più.** I 12 testi presenti solo nella versione 2026 (Tobia, Giuditta, Sapienza e altri) stanno in una sezione separata dell'indice, visibile con quella versione **(scelta mia)**.

**Pulizia.** Nella Riveduta 228 versetti contengono indicazioni di numerazione come "(H26-34)". Vanno tolte dal testo mostrato. Un controllo automatico confronta prima e dopo: deve cambiare solo quello.

**Segni e cambio di versione.** Le parole cambiano da una traduzione all'altra, quindi un cerchio non può spostarsi con precisione. Il segno appare completo nella versione in cui è stato fatto; nelle altre copre l'intero versetto, con l'evidenziatore più chiaro o una linea tratteggiata, e a margine c'è la sigla della versione d'origine (Riv., Diod., Lib.) **(richiesta del 26/12)**. Dove la numerazione è diversa serve una tabella di corrispondenza. Se manca la corrispondenza, il segno non compare sulla pagina, ma il segno resta nel segnalibro.

## Approcci per il giro pagina

| Strada | Pro | Contro |
|---|---|---|
| Effetto pronto di Apple | Poco lavoro | Non si controllano angoli e ombre |
| Animazione a strati (Core Animation) | Più semplice di Metal | Curvatura e retro del foglio poco credibili |
| Effetto su misura con Metal | Controllo completo di piega, retro, ombre | Più lavoro, da provare presto sul Duo |

Scelta: effetto su misura, approvato in conversazione. Metal è la tecnologia proposta **(scelta mia)**.

## Come è fatta

- Swift, SwiftUI per le schermate, UIKit e Metal per il libro, PencilKit per la penna. iOS 27.2 o successivo.
- Un componente impagina il testo e sa dove sta ogni parola; il giro pagina riceve le pagine già disegnate; i segni si salvano come versione, libro, capitolo, versetto e intervallo di parole.
- Segni, note, profilo e ultima posizione salvati sul dispositivo. Rientrano nel normale backup dell'iPhone.
- La disposizione dipende dallo spazio disponibile, non dall'angolo della cerniera.
- Gli avatar di Winkfold sono SVG animati: si prova prima a mostrarli in una piccola vista web, altrimenti si usano quelli fermi. La licenza MIT va riportata nell'app.
- VoiceOver legge i versetti e gira le pagine; i pulsanti hanno un nome.

## Ordine dei lavori

1. **Giro pagina** con testo vero, sul Duo. Si va avanti solo quando convince.
2. Lettura: impaginazione, indice, Aa, tre versioni, ultima posizione, telefono chiuso.
3. Penna.
4. Segnalibro e note.
5. Primo avvio, avatar, obiettivo, serie, promemoria.

## Quando è finita

- Sul Duo il foglio resta attaccato al dito senza scatti visibili, nelle quattro direzioni diagonali.
- Cambiando carattere, versione o piegando il telefono, si resta sullo stesso versetto e nessun segno si perde.
- I testi inclusi hanno tutti i capitoli e nessun versetto vuoto.
- I promemoria arrivano all'ora giusta e non arrivano se si è già letto.
- La serie resta corretta con cambio di fuso orario, ora legale e cambio di obiettivo.

## Lasciato a chi costruisce

Colori esatti, elenco dei caratteri, durata delle animazioni, soglie per riconoscere i segni. Si regolano provando sul telefono.

## Ancora aperto

Il nome dell'app. Non blocca i lavori.
