# Parergon

*[English](README.md) · Italiano*

**Parergon** è un plugin per [KOReader](https://koreader.rocks) che scrive le tue
evidenziazioni, le tue note e un indice personale dentro una **copia** del libro EPUB.
Le annotazioni di KOReader vivono in un file a parte e si vedono solo in KOReader. Nella
copia diventano parte del libro: si vedono in qualsiasi applicazione di lettura, si possono
stampare, condividere o archiviare.

L'originale e le sue annotazioni non vengono mai modificati.

Il nome viene dal greco *pàrergon*, «ciò che sta accanto all'opera».

## Cosa fa

- **Evidenziazioni e sottolineature** scritte nel testo, con lo stile di KOReader oppure con
  uno stile scelto da te: sfondo, sottolineatura continua, tratteggiata o a zigzag, anche
  diverso per ogni colore. Per gli schermi in bianco e nero c'è un'opzione in grigio
  uniforme.
- **Note del lettore**, in due modi:
  - nel testo, subito dopo il passo, tra parentesi quadre e se vuoi in corsivo;
  - a comparsa: un richiamo `[1]` nel testo porta alla nota, raccolta in una pagina «Note del
    lettore» in fondo al libro, con il link di ritorno al passo.
- **Indice personale**: i passi salienti che scegli mentre leggi, ciascuno con un titolo,
  nell'ordine del libro. Funziona come un secondo indice del libro (vedi sotto).
- **Indice tematico**: le annotazioni raggruppate per i temi che scrivi nelle note
  (`#tema`), come l'indice analitico di un libro (vedi sotto).
- **Nota di lettura** nel frontespizio, per esempio «Letto e annotato da Maria nel novembre
  2026». La frase si può modificare prima di creare la copia.
- **Analisi** delle annotazioni senza modificare nulla: per ognuna dice dove si trova nel
  libro e, se non si può scrivere, perché.

La copia si chiama `Titolo (annotato).epub` e sta nella stessa cartella dell'originale.
Ha un identificatore proprio, così le applicazioni di lettura non la confondono con
l'originale. Continua ad annotare l'**originale**: è il libro su cui lavori, e la copia nasce da lì.
Se ricrei la copia, quella nuova sostituisce la precedente. Se hai aperto la copia,
**Strumenti → Parergon → Aggiorna la copia** fa tutto in un passo: Parergon apre
l'originale, ricrea la copia con le scelte salvate e propone di riaprirla. Le annotazioni
fatte direttamente sulla copia non vengono riprese: Parergon ti avvisa e, quando la copia
viene sostituita, le cancella, perché nella copia nuova sarebbero nel punto sbagliato.

## Requisiti

- KOReader **2024.07** o successivo, su qualsiasi dispositivo: Kindle con jailbreak, Kobo,
  PocketBook, BOOX e altri Android, Linux, macOS, Windows.
- Libri **EPUB** (2 o 3) senza DRM. I libri protetti vengono rifiutati.

## Installazione

1. Scarica `parergon-<versione>.zip` dall'[ultima release](../../releases/latest) e
   decomprimilo: ottieni la cartella `parergon.koplugin`.
2. Copia la cartella nella cartella `plugins` di KOReader:

   | Dispositivo | Cartella |
   |---|---|
   | Kindle | `koreader/plugins/` nella memoria del Kindle collegato al computer |
   | Kobo | `.adds/koreader/plugins/` |
   | PocketBook | `applications/koreader/plugins/` |
   | BOOX e altri Android | `koreader/plugins/` nella memoria interna |

3. Riavvia KOReader.

Il plugin compare in **Strumenti → Parergon**, a libro aperto. Puoi anche assegnarlo a un
gesto: *Parergon: scrivi le annotazioni nel libro*.

## Uso

1. Leggi e annota il libro in KOReader come al solito.
2. Apri **Strumenti → Parergon → Crea la copia consolidata…**.
3. Scegli che cosa scrivere nella copia: evidenziazioni, note (nel testo o a comparsa),
   indice personale, indice tematico, nota di lettura, tutte le annotazioni o solo quelle
   con una nota. Le scelte vengono ricordate.
4. Tocca **Crea**. Alla fine Parergon mostra un riepilogo e propone di aprire la copia.

Le altre voci del menu sono **Indice personale** (l'elenco delle tue voci), **Analizza le annotazioni**, **Stile delle evidenziazioni**,
**Stile per colore**, **Colori**, **Richiamo delle note a comparsa** (sulla riga o in
apice) e **Lingua**. La lingua è automatica (come KOReader), inglese o italiano.

### Note a comparsa in KOReader

Per vedere le note in una finestrella invece di saltare alla pagina delle note, attiva in
KOReader *Impostazioni → Tocchi e gesti → Collegamenti → Show footnotes in popup*. Di
default l'opzione è spenta. Con l'opzione attiva, la nota compare in fondo alla pagina.

## Indice personale

L'indice personale è un indice tutto tuo: i passi che vuoi ritrovare in fretta, ciascuno
con un titolo.

- **Aggiungere un passo:** selezionalo e scegli **Indice personale** nel menu che compare.
  Dai un titolo alla voce (Parergon propone le prime parole del passo) e tocca
  **Aggiungi**. Il passo non viene evidenziato.
- **Modificare o togliere una voce:** seleziona di nuovo lo stesso passo, oppure apri
  **Strumenti → Parergon → Indice personale**. L'elenco mostra le voci nell'ordine del
  libro, con la pagina; toccandone una puoi andarci, cambiarne il titolo o toglierla.

Nella copia, l'indice personale è una pagina in fondo al libro, con il titolo di ogni
voce, il passo e il capitolo; il titolo porta al passo. Nell'indice del libro compare il
ramo «Indice personale» con i titoli delle voci, che portano alla pagina. (Non portano
direttamente ai passi: l'indice del libro deve restare nell'ordine di lettura, altrimenti
KOReader sposta le voci.)

Le voci si salvano con le altre impostazioni del libro (la cartella `.sdr`), non come
annotazioni. L'indice personale appartiene al libro originale: se aggiungi una voce mentre
leggi la copia, Parergon la salva nell'originale, ritrova il passo la prossima volta che
l'originale viene aperto, e la voce compare nella copia quando la aggiorni.

## Indice tematico

Nelle note puoi scrivere dei **temi** con il cancelletto attaccato alla parola:

```
#viaggi
#arte/arte-greca
Il passo che riprende il primo capitolo.
```

- `#tema` assegna l'annotazione a un tema. `#tema/sottotema` la mette in un sotto-tema.
  Un'annotazione con più temi compare sotto ciascuno.
- I temi non vengono mai scritti nel testo del libro: nella copia resta solo il commento.
- Nell'indice trattini e trattini bassi diventano spazi: `#arte-greca` si legge «arte
  greca».
- Ogni voce mostra la prima riga del commento (oppure l'inizio del passo), il passo e il
  capitolo. Le annotazioni senza tema non entrano nell'indice tematico.

Il modo più rapido per dare un tema a un passo è selezionarlo e scegliere **Aggiungi
tema**: una schermata elenca i temi già usati nel libro, ciascuno col numero di passi, e
*Nuovo tema…* per scriverne uno nuovo («arte greca» diventa `#arte-greca`). Parergon salva
l'evidenziazione e mette il tema in testa alla sua nota. Per vedere i temi mentre leggi c'è
*Strumenti → Parergon → Temi*.

Puoi ordinare i temi alfabeticamente o nell'ordine del libro. Nell'indice del libro
compaiono i temi e, se vuoi, anche i sotto-temi (opzione *Sotto-temi nell'indice del
libro*).

Se usi già un modo per scrivere `#tema` nelle note, per esempio una patch utente di
KOReader, Parergon lo riconosce: la convenzione è la stessa.

Fino alla versione 1.0 una riga `# Titolo` (cancelletto e spazio) nella nota dava il
titolo alla voce dell'indice. Ora è una riga del commento come le altre, senza il
cancelletto.

## Limiti noti

- Un passo che continua in un altro capitolo, cioè in un altro file del libro, non viene
  scritto. I passi su più paragrafi dello stesso capitolo invece sì.
- Due evidenziazioni sovrapposte: viene scritta la prima (a parità di inizio, la più
  lunga), l'altra viene saltata e indicata nel riepilogo. Se una è tutta dentro l'altra e ha
  una nota o dei temi, la nota e i temi si conservano: la nota compare dopo la fine
  dell'evidenziazione più lunga.
- Se un passo compare più volte nello stesso paragrafo e la posizione è incerta, Parergon
  preferisce saltarlo piuttosto che sottolineare il punto sbagliato.
- Un'evidenziazione il cui testo è stato modificato in KOReader può non essere ritrovata.
- I lettori che non usano il motore di KOReader possono mostrare gli stili in modo un po'
  diverso. Per i lettori in bianco e nero di Kobo e PocketBook conviene l'opzione *Grigio
  uniforme*.

Ogni annotazione saltata è elencata, con il motivo, nel riepilogo e nell'analisi.

## Licenza

Copyright © 2026 Antonio Vigilante.

[GNU Affero General Public License v3.0](parergon.koplugin/LICENSE) o successiva, la
stessa di KOReader.
