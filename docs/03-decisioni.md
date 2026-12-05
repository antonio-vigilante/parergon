# Decisioni di progetto

## Licenza (22/11/2026)
**AGPL-3.0 o successiva**, la stessa di KOReader. Il testo integrale è in
`parergon.koplugin/LICENSE`, copiato da `COPYING` di KOReader. Tutte le intestazioni
dei file sono aggiornate.

## Indice personale: quali annotazioni e con quale titolo
Al momento di consolidare si sceglie tra tre criteri:

| Criterio | Annotazioni nell'indice |
|---|---|
| Tutte | ogni sottolineatura consolidata |
| **Solo con una nota** (predefinito) | quelle che hanno una nota |
| Solo con un titolo `#` | quelle la cui nota inizia con `#` |

**Sintassi della nota**, opzionale e facile da scrivere anche con la tastiera dell'e-reader:

```
# Il tema del viaggio
Qui l'autore riprende l'immagine del capitolo 1.
```

- Se la **prima riga inizia con `# ` (cancelletto e spazio)**, quella riga è il **titolo della voce** e
  **non** viene inserita nel testo. Il resto della nota, se c'è, va nel testo tra parentesi
  quadre.
- Senza `#`, il titolo è la prima riga della nota, accorciata a circa 60 caratteri. La nota
  intera va nel testo.
- Senza nota, il titolo sono le prime parole del passo, circa 8, seguite da "…".
- `#` è anche la sintassi dei titoli Markdown, quindi resta coerente con le note di formato `md`.

**Ordinamento e struttura:**
- nella TOC, un ramo "Indice personale" con le voci **in un solo livello**, nell'ordine del
  libro. Le TOC a più livelli sono gestite male da diverse applicazioni;
- nella pagina XHTML, voci **raggruppate per capitolo** (campo `chapter` dell'annotazione), con
  il passo, la nota e il link all'àncora.

## Visibilità nel menu
- La voce **"Parergon"** sta nella **prima pagina della scheda Strumenti**
  (`sorting_hint = "tools"`), vicino a "Esporta evidenziazioni", e non più in "Altri strumenti".
  Viene aggiunta in fondo all'elenco ufficiale. Un plugin esterno non può scegliere una posizione
  diversa senza modificare `reader_menu_order.lua` di KOReader.
- **Azione del Dispatcher** `parergon_annotations`, sezione "rolling". Permette di associare il
  plugin a un **gesto**, a un **tasto**, al **menu rapido** (Quick menu) o a un **profilo**.
  Nel menu dei gesti si trova fra le azioni dei documenti a scorrimento.
- Non è possibile, senza patch a KOReader, aggiungere una scheda propria nella barra del menu.
  Lo stesso vale per un pulsante nella finestra dell'elenco delle annotazioni.

## Nome e lingua (22/11/2026)
- Nome: **Parergon** (dal greco *pàrergon*, «ciò che sta accanto all'opera»), scelto il
  23/11/2026 al posto di *Marginalia*, già usato da due plugin KOReader (rmmr111/Marginalia.Koplugin
  e samfoy/marginalia). Cartella `parergon.koplugin`, chiave interna `name = "parergon"`,
  azione `parergon_annotations`. **Da non cambiare dopo la pubblicazione**, perché gli utenti
  perderebbero le impostazioni.
- Classi CSS nella copia consolidata: prefisso `parergon-` (`parergon-hl-continua`,
  `parergon-nota`, `parergon-lettore`...), al posto del `consolida-` dell'analisi iniziale.
- Interfaccia **in inglese** (frasi di base), con **traduzione italiana** in
  `locales/it.po`. Lingua scelta da *Parergon → Language*: "Automatic", che segue KOReader
  ed è il valore predefinito, "English" oppure "Italiano". L'impostazione è globale
  (`parergon_language`).
- `_meta.lua` (nome e descrizione nella gestione dei plugin di KOReader) resta in inglese:
  viene letto prima che il plugin carichi le proprie traduzioni.
- Commenti nel codice e documentazione in italiano. **README in due lingue** (23/11/2026):
  `README.md` in inglese, la pagina predefinita su GitHub, e `README.it.md` in italiano, con
  lo stesso contenuto. Ogni modifica va fatta in entrambi.
- Per aggiungere una lingua: `python tools/estrai_frasi.py` genera `locales/parergon.pot`.
  Da lì si crea `locales/<codice>.po` e si aggiunge la lingua a `i18n.DISPONIBILI`.
  `python tools/estrai_frasi.py --check` verifica che la traduzione sia completa.

## Nome della copia (22/11/2026)
Suffisso del nome del file e del titolo: **(annotato)** in italiano, **(annotated)** in inglese
(frase tradotta `"annotated"`). Le voci di menu continuano a chiamare l'operazione "copia consolidata".

## Temi della patch «Indice tematico» e titoli (22/11/2026)
La patch utente `2-indice-tematico.lua` marca le annotazioni con temi scritti nella nota:
`#tema`, anche annidati come `#genitore/figlio` (criterio `#([^%s#]+)`). Per non entrare
in conflitto, Parergon distingue i due usi di `#` come fa Markdown:
- `#tema`, **attaccato**: è un **tema**. Non va mai nel testo del libro, ovunque si trovi
  nella nota. La punteggiatura finale (`#digitale,`) non fa parte del nome e resta nel
  testo.
- `# Titolo`, **con lo spazio**: è il **titolo** della voce dell'indice personale e non va
  nel testo.
- Una nota fatta solo di temi non aggiunge nulla al testo, ma non è "vuota": conta fra le
  annotazioni con una nota.
- Nell'indice i nomi dei temi si mostrano con gli spazi al posto di `-` e `_`
  (23/11/2026). I temi scritti in modo diverso ma letti allo stesso modo si uniscono.
  Effetto voluto anche per parole composte: `#post-moderno` si legge «post moderno».
- Nella fase 5 l'indice personale sarà organizzato per temi (vedi la proposta nella
  conversazione).

## Prova su un libro reale (23/11/2026)
«La scuola inclusiva ha fallito», EPUB 3, sul Kindle (DOM 20240114): 67 annotazioni, 24 con
una nota e 19 con dei temi. Libro e sidecar sono stati copiati sul PC, senza modificare il
Kindle. Risultati: 66 annotazioni su 67 ritrovate e 46 scritte; 17 temi nell'indice, con i
nomi leggibili; copie valide per epubcheck. Due regole sono nate da questa prova:
- **Copie dello stesso passo.** Il sidecar conteneva 18 annotazioni con lo stesso inizio, la
  stessa data e fini via via più avanti, più tre coppie con date distanti 2 ore, in cui una
  versione è la stessa sottolineatura senza la prima parola. Fra annotazioni sovrapposte
  ora, a parità di inizio, vince la **più lunga** (prima vinceva la prima, che qui era la più
  corta). Quelle tutte dentro un'altra sono segnalate come «contenuta in un'altra
  evidenziazione» (`riscrivi.senzaSovrapposizioni`).
- **Testo vuoto.** Un'evidenziazione con una nota aveva il testo vuoto nel sidecar: la
  selezione cominciava su un link nel titolo di un capitolo. Sul dispositivo il testo
  mancante si chiede a crengine (`getTextFromXPointers(pos0, pos1)`), su una copia della
  voce: le annotazioni di KOReader non cambiano (`Parergon:annotazioni`). Fuori dal
  dispositivo resta saltata come «testo vuoto».
- **Evidenziazione dentro un'altra, con una nota.** Sul Kindle la copia aveva 46
  evidenziazioni e non 47. Il passo del cap. 5, ritrovato grazie al testo chiesto a crengine,
  conteneva una sottolineatura con `#tempo-pieno`, che veniva scartata insieme al suo tema.
  Ora un'evidenziazione contenuta in un'altra non si avvolge una seconda volta, ma, se ha
  una nota o dei temi, li conserva: la nota (nel testo o con il richiamo) va dopo la fine
  dell'evidenziazione che la contiene, perché dentro sarebbe sottolineata anche lei, e
  l'indice punta a un'àncora all'inizio del passo contenuto. Il riepilogo la conta a parte
  («Evidenziazioni contenute in un'altra (nota e temi conservati)»). Quelle contenute senza
  nota restano saltate come «contenuta».
- **Asterisco finale nei temi.** `#logica-della-carenza*` era un refuso (lo ha confermato
  l'utente). Un `*` in fondo a un tema non fa parte del nome e, a differenza della
  punteggiatura, non resta nel testo (`note.separaPunteggiatura`).

## Indice personale separato dai temi (05/12/2026)
L'utente trovava poco chiara la sovrapposizione fra voci d'indice (`# Titolo`) e temi
(`#tema`). Decisione: sono due cose distinte.
- **Indice tematico** (come un indice analitico): i `#temi` delle note individuano
  l'argomento di un passo. Contiene **solo** le annotazioni con un tema; spariscono «Altre
  annotazioni», il raggruppamento per capitolo e la scelta Tutte / Con un #tema / Con una
  nota. Restano l'ordine dei temi (A–Z o del libro) e i sotto-temi nella TOC. Pagina
  `parergon-themes.xhtml`, ramo «Indice tematico» nella TOC.
- **Indice personale** (come il sommario del libro): i punti salienti scelti dal lettore.
  Si aggiunge **selezionando il testo** e toccando *Indice personale* nel menu della
  selezione (pulsante `04_parergon_index`, subito dopo «Aggiungi nota»); si dà un titolo
  (proposto: le prime 8 parole). **Non evidenzia** il passo. Le voci stanno nel sidecar
  (`parergon_index`: `pos0`, `pos1`, `text`, `title`, `chapter`, `datetime`), non fra le
  annotazioni di KOReader. Elenco in *Strumenti → Parergon → Indice personale*: vai,
  modifica il titolo, rimuovi. Riselezionando lo stesso passo si modifica la voce.
- **`# Titolo` non esiste più.** La riga resta nel commento, senza il cancelletto (è un
  titolo Markdown). Il cancelletto ha un solo significato: il tema.
- **TOC dell'indice personale.** Le voci portano alla loro riga nella pagina
  `parergon-index.xhtml` (`#parergon-v-N`), e il titolo nella pagina porta al passo
  (àncora vuota `parergon-i-N`). Un link diretto al passo fa tornare indietro la TOC:
  epubcheck dà NAV-011 e KOReader, che presume una TOC in ordine di pagina, «ripara» le
  voci spostandole (`ReaderToc:validateAndFixToc`), quindi porterebbero nel posto sbagliato.
- **Opzioni ricordate.** `indice` ora è l'indice personale; `temi`, `temi_ordine`,
  `temi_toc_sottotemi` l'indice tematico. Le vecchie `indice_ordine` e
  `indice_toc_sottotemi` vengono riprese una volta; `indice_criterio` si scarta.

## Aggiorna la copia (05/12/2026)
L'utente chiedeva se si può continuare a modificare un EPUB dopo aver creato la copia.
Scelta la versione semplice: **l'originale resta il libro di lavoro**, la copia si rigenera.
- **Aggiorna la copia**, voce del menu Parergon attiva solo nelle copie (marcatore
  nell'OPF), e pulsante nell'avviso «è già una copia». Trova l'originale nella stessa
  cartella togliendo « (annotated)» o « (annotato)» (suffissi di tutte le lingue
  dell'interfaccia, `i18n.traduci`; estensione `.epub` o `.EPUB`).
- Serve **aprire l'originale** (`switchDocument`): crengine calcola il prefisso e il testo
  mancante sul libro caricato, e prima della 2025.08 senza `ffi/archiver` le voci
  compresse si leggono solo dal documento aperto. L'aggiornamento resta in sospeso in
  `parergon_update_pending` = { originale, copia } e parte in `onReaderReady`, con le
  opzioni salvate e senza la finestra; si ricrea il file della copia di partenza.
- **Annotazioni fatte sulla copia:** non vengono riportate. Dopo la sostituzione si
  cancellano dal sidecar della copia (`annotations`, `highlight`, `bookmarks`,
  `parergon_index`), perché KOReader le riassocerebbe al file nuovo con posizioni del
  testo vecchio. Prima l'avviso, che ora dice che verranno cancellate.
- Scartata per ora la versione completa (annotare anche la copia, riportando le
  annotazioni nella copia nuova grazie a un elenco degli inserimenti salvato nella copia).

## Voci dell'indice aggiunte nella copia (05/12/2026)
Prova sul Kindle con «Experiments in Mystical Atheism»: l'utente ha aggiunto una voce
dell'indice personale **nella copia** e poi ha lanciato *Aggiorna la copia*. La voce era nel
sidecar della copia: la copia è stata ricreata dall'originale (che aveva una sola voce,
«Misticismo ateistico») e la pulizia del sidecar l'ha cancellata. Non era recuperabile
nemmeno dal `metadata.epub.lua.old`.
- **Correzione.** Nella copia il pulsante *Indice personale* salva la voce nel sidecar
  dell'**originale**, sotto `parergon_index_pending`, con testo, titolo, capitolo, file
  del capitolo (dallo spine della copia, uguale nell'originale) e occorrenza dell'inizio
  del passo in quel capitolo (`findAllText` nella copia). Le posizioni della copia non
  valgono per l'originale: i marcatori di Parergon spostano gli indirizzi.
- **All'apertura dell'originale** (`onReaderReady`, prima dell'eventuale aggiornamento)
  ogni voce in attesa si ritrova con `findAllText` (presente dalla 2024.07): la prima riga
  del passo per l'inizio, nell'occorrenza salvata; per un passo su più paragrafi l'ultima
  riga, cercata dopo l'inizio, per la fine. Diventa una voce normale; quelle non ritrovate
  restano in attesa e vengono elencate in un messaggio.
- **Nella copia** la voce di menu *Indice personale* non mostra un elenco: spiega che
  l'indice appartiene all'originale e dice quante voci aspettano l'aggiornamento.
