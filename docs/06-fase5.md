# Fase 5 — indice personale e nota di lettura

> **05/12/2026:** l'indice per temi descritto qui è diventato l'**indice tematico**, con
> le sole annotazioni che hanno un tema, e l'**indice personale** è ora un'altra cosa: i
> passi scelti dalla selezione (vedi `03-decisioni.md`, «Indice personale separato dai
> temi», e la sezione in fondo). La riga `# Titolo` non dà più il titolo delle voci.

## Finestra di consolidamento (righe nuove)
```
☑ Indice personale
   ◉ Tutte   ○ Con un #tema   ○ Con una nota
   ◉ Temi dalla A alla Z   ○ Temi nell'ordine del libro
☐ Nota di lettura nel frontespizio
```
Per default l'indice è attivo e la nota di lettura no. Le scelte vengono ricordate.

## Indice personale (`parergon/indice.lua`)
- **Organizzazione per temi.** I temi sono `#tema` nella nota, anche annidati come
  `#genitore/figlio`: è la stessa convenzione della patch utente «Indice tematico», ma
  Parergon **non dipende dalla patch** e non ne legge le preferenze. Un'annotazione con
  più temi compare sotto ciascuno. Le annotazioni senza tema vanno in fondo, sotto
  «Altre annotazioni». Se nessuna annotazione ha un tema, le voci si raggruppano per
  capitolo.
- **Nomi leggibili** (23/11/2026). Nell'indice e nella TOC trattini e trattini bassi
  diventano spazi: `#arte-greca` e `#arte_greca` si leggono «arte greca», sia come temi
  sia come sotto-temi. Più separatori di fila danno un solo spazio, e quelli agli estremi
  si tolgono. Le maiuscole restano. Due temi che si leggono allo stesso modo
  finiscono sotto un unico titolo. La nota non cambia (`indice.nomeVisibile`).
- **Titolo della voce.** Viene, nell'ordine, dalla riga `# Titolo`, dalla prima riga del
  commento o dalle prime 8 parole del passo.
- **Pagina** `parergon-index.xhtml`, in fondo allo spine e prima delle «Note del
  lettore»:
  - un titolo per tema con il numero di voci (sotto-temi compresi);
  - per ogni voce il titolo come link al passo, poi il passo citato col capitolo, poi il
    commento quando aggiunge qualcosa al titolo;
  - margini e corpo come in un capitolo.
- **Àncore.** Con le evidenziazioni, il link punta all'id del primo span. Senza, si
  inserisce davanti al passo uno `<span id="…"></span>` vuoto, scritto per esteso perché
  crengine legge i file con un parser HTML.

## TOC (`parergon/toc.lua`)
- **nav.xhtml.** Nuovo `<li>` «Indice personale» in fondo all'`<ol>` principale del nav
  `toc`, con un livello di sotto-voci, una per gruppo (tema), che portano alla sezione
  della pagina. Se ci sono note a comparsa, c'è anche la voce «Note del lettore».
- **toc.ncx.** Nuovi `<navPoint>` in fondo a `<navMap>`: `playOrder` successivi al
  massimo esistente, id univoci, `dtb:depth` portato almeno alla profondità del nuovo
  ramo (2, oppure 3 con i sotto-temi).
- **Sotto-temi nella TOC** (23/11/2026, opzione *Sub-themes in the table of contents*,
  in italiano «Sotto-temi nell'indice del libro», spenta di default). Ogni tema porta
  sotto di sé i suoi sotto-temi diretti (`#viaggi/mare` → «mare» sotto «viaggi»), sia nel
  nav sia nel ncx. I livelli più profondi (`#a/b/c`) restano solo nella pagina. L'opzione
  è spenta di default perché alcune applicazioni gestiscono male le TOC profonde.
  Opzione interna `indice_toc_sottotemi`. Verificata sul Kindle il 23/11/2026.
- **Voci dell'autore** e **landmarks** intatti. Le singole voci dell'indice stanno solo
  nella pagina, non nella TOC.

## Nota di lettura (`parergon/frontespizio.lua`, `parergon/data.lua`)
- **Nome.** Viene chiesto la prima volta e poi ricordato (`parergon_reader_name`). Si
  cambia con «Cambia nome».
- **Frase.** Quella proposta, «Letto e annotato da *Nome* nel novembre 2026», è
  modificabile per intero. I mesi sono scritti nel plugin, non presi da `os.date`.
  Le elisioni sono gestite: «nell'aprile», «nell'agosto», «nell'ottobre».
- **Frontespizio.** Lo si cerca solo da indicazioni esplicite: landmark
  `epub:type="titlepage"` nel nav, poi `<guide>` `type="title-page"`/`"titlepage"`. Il
  file deve essere nello spine. La frase va in un paragrafo `parergon-reader`, centrato
  e in corsivo, prima di `</body>`.
- **Frontespizio non individuato con certezza.** Si crea `parergon-reader.xhtml`, subito
  dopo la copertina (landmark `cover` o guide `cover`) oppure, se la copertina non è nota,
  all'inizio dello spine. I file incerti non vengono toccati.

## Correzioni collegate
- L'aggiornamento di `dtb:uid` in `toc.ncx` ora parte dalla versione già modificata,
  quindi non cancella il ramo appena aggiunto alla TOC.
- `test/verifica_epub.py` controlla anche i `content src` di `toc.ncx` (file e id) e che
  i `playOrder` non si ripetano.

## Test
```
luajit test/esegui_fase5.lua    # 79 verifiche
```
Produce `test/uscita/Indice personale (annotated).epub`: in italiano, con temi annidati,
annotazioni senza tema e la nota di lettura nel frontespizio. Produce anche
`test/uscita/Sotto-temi nella TOC (annotated).epub`, con i sotto-temi «arte moderna» e
«mare aperto» (scritti `#arte/arte-moderna` e `#viaggi/mare_aperto`) nella TOC.

## Indice personale dalla selezione (05/12/2026)
- **Pulsante** *Personal index* / *Indice personale* nel menu della selezione
  (`ReaderHighlight:addToHighlightDialog`, presente dalla 2024.07), solo negli EPUB.
  Apre una finestra con il passo e il titolo proposto: *Aggiungi*; se il passo è già una
  voce, *Salva* o *Rimuovi*.
- **Salvataggio** nel sidecar (`parergon/voci.lua`, chiave `parergon_index`), scritto
  subito (`flush`). Le voci sono nell'ordine del libro (`document:compareXPointers`).
- **Elenco** in *Strumenti → Parergon → Indice personale (n)*: titolo e pagina; toccando
  una voce: *Vai* (con ritorno possibile, `addCurrentLocationToStack`), *Modifica il
  titolo*, *Rimuovi*.
- **Copia.** `analisi.analizza` ritrova le voci come i passi (`voci_indice`); in
  `copia.crea` ogni voce diventa un'àncora vuota `parergon-i-N` davanti al passo, prima
  delle aperture delle evidenziazioni nello stesso punto. Pagina `parergon-index.xhtml`
  (titolo con link al passo, passo, capitolo), poi `parergon-themes.xhtml` e le «Note del
  lettore» in fondo allo spine. Una voce non ritrovata è nel riepilogo come «voce
  dell'indice personale: motivo».
- **Finestra di consolidamento.** *Indice personale (voci: n)* e *Indice tematico
  (annotazioni con un #tema: n)*, disattivate se non c'è nulla da scrivere. Si può creare
  una copia con le sole voci dell'indice personale, anche senza evidenziazioni.
- **Test:** `test/esegui_fase5.lua` (122 verifiche), `test/simula_koreader.lua`
  (pulsante, finestra, elenco, vai, rimuovi), epubcheck 11/11.

## Aggiungi tema dalla selezione (17/12/2026)
- **Pulsante** *Add theme* / *Aggiungi tema* nel menu della selezione, dopo *Indice
  personale* (`04b_parergon_theme`), solo negli EPUB. Riprende il funzionamento della
  patch utente «Indice tematico» (pulsante *Tema…*), che non serve più.
- **Schermata** a tutto schermo: *Nuovo tema…* in alto, poi i temi già usati nel libro
  (`Parergon:temiUsati`, letti con `note.analizza`), scritti come nella nota (`#viaggio/selva`),
  in ordine alfabetico senza distinguere le maiuscole, col numero di passi.
- **Tema nuovo.** `note.temaDaTesto`: toglie i `#`, gli spazi diventano trattini («storia
  antica» → `#storia-antica`), la punteggiatura finale si toglie come nelle note.
- **Salvataggio.** `showHighlightPrompt` (come *Aggiungi nota*, con la richiesta di stile o
  colore se attiva); senza, `saveHighlight(true)`. `#tema` va in testa alla nota, seguito
  da un a capo se c'era già una nota. Evento `AnnotationsModified` con gli stessi conteggi
  di ReaderBookmark (evidenziazione → nota).
- **Copia annotata.** Nessuna evidenziazione: un avviso chiede di aggiungere il tema
  nell'originale, perché le annotazioni della copia si perdono quando la si aggiorna.
- **Test:** `test/simula_koreader.lua` (elenco dei temi, tema esistente, tema nuovo, copia).
