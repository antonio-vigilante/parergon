--[[--
Parergon — trasforma le annotazioni di un libro in modifiche permanenti
di una copia dell'EPUB, visibili in qualunque applicazione di lettura.

Copyright (C) 2026 Antonio Vigilante. Licenza AGPL-3.0 o successiva (vedi LICENSE).

Crea la copia «Titolo (annotato).epub» con le evidenziazioni, le note del lettore,
l'indice personale (i passi scelti dalla selezione, come un sommario), l'indice
tematico (i #temi delle note) e la nota di lettura. L'originale e le sue
annotazioni non vengono toccati.

Interfaccia in inglese, con traduzione italiana (locales/it.po) attivabile dal menu
o automatica quando KOReader è in italiano.

Compatibilità: KOReader 2024.07 o successivo (serve il modulo ReaderAnnotation).
Moduli più recenti (ffi/archiver dalla 2025.08, ffi.loadlib dalla 2024.09) vengono
usati solo se presenti.

Copyright (C) 2026 — parergon.koplugin
Licenza: GNU AGPL v3 o successiva (vedi LICENSE).
]]

local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("ui/widget/confirmbox")
local InputDialog = require("ui/widget/inputdialog")
local DataStorage = require("datastorage")
local Event = require("ui/event")
local InfoMessage = require("ui/widget/infomessage")
local Menu = require("ui/widget/menu")
local TextViewer = require("ui/widget/textviewer")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")

local _ = require("parergon/i18n")
local analisi = require("parergon/analisi")
local copia = require("parergon/copia")
local data = require("parergon/data")
local deflate = require("parergon/deflate")
local epub = require("parergon/epub")
local indice = require("parergon/indice")
local note = require("parergon/note")
local pacchetto = require("parergon/pacchetto")
local stile = require("parergon/stile")
local testo = require("parergon/testo")
local voci = require("parergon/voci")
local xpointer = require("parergon/xpointer")
local zip = require("parergon/zip")

-- Chiavi delle impostazioni globali.
local IMPOSTAZIONE_LINGUA = "parergon_language"   -- "auto", "en", "it"
local IMPOSTAZIONE_STILE = "parergon_style"       -- { forma, per_colore, colori }
local IMPOSTAZIONE_OPZIONI = "parergon_options"   -- finestra di consolidamento
local IMPOSTAZIONE_NOME = "parergon_reader_name"  -- nome per la nota di lettura
local IMPOSTAZIONE_AGGIORNA = "parergon_update_pending" -- «Aggiorna la copia»: { originale, copia }

local Parergon = WidgetContainer:extend{
    name = "parergon",
    is_doc_only = true,
}

function Parergon:init()
    _.configura{
        modo = G_reader_settings:readSetting(IMPOSTAZIONE_LINGUA) or "auto",
        lingua_koreader = function() return G_reader_settings:readSetting("language") end,
    }
    self:onDispatcherRegisterActions()
    self.ui.menu:registerToMainMenu(self)
    self:aggiungiPulsanteSelezione()
    self:aggiungiPulsanteTema()
end

--[[--
Azione del Dispatcher: permette di associare il plugin a un gesto, a un tasto,
al menu rapido (Quick menu) o a un profilo. Visibile solo nei documenti
a scorrimento (sezione "rolling"), cioè quelli gestiti da crengine.
]]
function Parergon:onDispatcherRegisterActions()
    local ok, Dispatcher = pcall(require, "dispatcher")
    if not ok or type(Dispatcher) ~= "table" or not Dispatcher.registerAction then return end
    Dispatcher:registerAction("parergon_annotations", {
        category = "none",
        event = "ParergonAnnotations",
        title = _("Parergon: write annotations into the book"),
        rolling = true,
    })
end

--- Evento inviato dal Dispatcher (gesti, menu rapido).
function Parergon:onParergonAnnotations()
    if not self:isEpub() then
        UIManager:show(InfoMessage:new{ text = _("Parergon works only with EPUB books.") })
        return true
    end
    self:creaCopia()
    return true
end

--- Il libro aperto è un EPUB gestito da crengine?
function Parergon:isEpub()
    local file = self.ui.document and self.ui.document.file
    return self.ui.rolling ~= nil and type(file) == "string" and file:lower():match("%.epub$") ~= nil
end

-- ---------------------------------------------------------------------------
-- Indice personale: voci scelte dalla selezione, salvate nel sidecar del libro
-- ---------------------------------------------------------------------------

--- Voci dell'indice personale del libro aperto, nell'ordine del libro.
function Parergon:vociIndice()
    local ds = self.ui.doc_settings
    return voci.leggi(ds and ds:readSetting(voci.CHIAVE))
end

function Parergon:salvaVociIndice(lista)
    local ds = self.ui.doc_settings
    if not ds then return end
    ds:saveSetting(voci.CHIAVE, lista)
    -- scritto subito: le voci non sono annotazioni e non hanno altro salvataggio
    if ds.flush then pcall(ds.flush, ds) end
end

--- Confronto fra due posizioni del libro (crengine): true se a viene prima di b.
function Parergon:primaNelLibro()
    local doc = self.ui.document
    if not (doc and doc.compareXPointers) then return nil end
    return function(a, b) return (doc:compareXPointers(a, b) or 0) > 0 end
end

--[[--
Pulsante «Personal index» nel menu che compare selezionando del testo. Il nome
"04_parergon_index" lo mette subito dopo «Aggiungi nota» (i pulsanti sono in
ordine alfabetico di nome); "04b_parergon_theme" («Add theme») viene subito dopo.
]]
function Parergon:aggiungiPulsanteSelezione()
    local hl = self.ui.highlight
    if not (hl and hl.addToHighlightDialog) then return end
    hl:addToHighlightDialog("04_parergon_index", function(this)
        return {
            text = _("Personal index"),
            show_in_highlight_dialog_func = function() return self:isEpub() end,
            callback = function()
                -- come fa KOReader prima di salvare un'evidenziazione
                if this.highlightFromHoldPos then this:highlightFromHoldPos() end
                local sel = this.selected_text
                local scelta = sel and type(sel.pos0) == "string" and type(sel.pos1) == "string"
                    and { pos0 = sel.pos0, pos1 = sel.pos1, text = sel.text } or nil
                this:onClose()
                if not scelta then return end
                -- in una copia la voce va all'originale: l'indice appartiene a lui
                if self:eCopiaParergon() then
                    self:aggiungiDaCopia(scelta)
                else
                    self:modificaVoce(scelta)
                end
            end,
        }
    end)
end

-- ---------------------------------------------------------------------------
-- Temi dalla selezione: «Add theme» sceglie fra i temi già usati o ne crea uno
-- (come la patch utente «Indice tematico», di cui riprende il funzionamento)
-- ---------------------------------------------------------------------------

--[[--
Temi già usati nelle note del libro aperto, così come sono scritti (#viaggi/mare resta
«viaggi/mare»), in ordine alfabetico.
@return lista di { tema, n } dove n è il numero di annotazioni con quel tema
]]
function Parergon:temiUsati()
    local annotation = self.ui.annotation
    local conta, lista = {}, {}
    for __, a in ipairs(annotation and annotation.annotations or {}) do
        if type(a.note) == "string" and a.note:find("#", 1, true) then
            for __, t in ipairs(note.analizza(a).temi) do
                if not conta[t] then conta[t] = 0 lista[#lista + 1] = t end
                conta[t] = conta[t] + 1
            end
        end
    end
    table.sort(lista, function(x, y)
        local a, b = x:lower(), y:lower()
        if a ~= b then return a < b end
        return x < y
    end)
    local risultato = {}
    for i, t in ipairs(lista) do risultato[i] = { tema = t, n = conta[t] } end
    return risultato
end

--[[--
Pulsante «Add theme» nel menu della selezione, subito dopo «Personal index».
Salva l'evidenziazione come «Aggiungi nota» (con la richiesta di stile o colore, se
attiva in KOReader) e scrive #tema in testa alla sua nota.
]]
function Parergon:aggiungiPulsanteTema()
    local hl = self.ui.highlight
    if not (hl and hl.addToHighlightDialog) then return end
    hl:addToHighlightDialog("04b_parergon_theme", function(this)
        return {
            text = _("Add theme"),
            show_in_highlight_dialog_func = function() return self:isEpub() end,
            callback = function()
                -- in una copia l'evidenziazione andrebbe persa alla prossima «Update the copy»
                if self:eCopiaParergon() then
                    UIManager:show(InfoMessage:new{ text = _("This is an annotated copy: highlights made here are lost when the copy is updated.\n\nAdd the theme in the original book.") })
                    return
                end
                self:scegliTema(function(tema) self:applicaTema(this, tema) end)
            end,
        }
    end)
end

--[[--
Schermata dei temi: «New theme…» in alto, poi i temi già usati nel libro, ciascuno col
numero di passi. Scelto un tema, chiama scelto(tema).
]]
function Parergon:scegliTema(scelto)
    local finestra
    local righe = {
        {
            text = _("New theme…"),
            bold = true,
            callback = function()
                UIManager:close(finestra)
                self:chiediNuovoTema(scelto)
            end,
        },
    }
    for __, t in ipairs(self:temiUsati()) do
        righe[#righe + 1] = {
            text = "#" .. t.tema,
            mandatory = tostring(t.n),
            callback = function()
                UIManager:close(finestra)
                scelto(t.tema)
            end,
        }
    end
    finestra = Menu:new{
        title = _("Add theme"),
        item_table = righe,
        is_borderless = true,
        is_popout = false,
        covers_fullscreen = true,
        close_callback = function() UIManager:close(finestra) end,
    }
    UIManager:show(finestra)
end

--- Finestra per scrivere un tema nuovo («arte greca» diventa #arte-greca).
function Parergon:chiediNuovoTema(scelto)
    local dialogo
    dialogo = InputDialog:new{
        title = _("New theme"),
        description = _("Sub-themes: theme/sub-theme"),
        input_hint = _("e.g. freedom"),
        buttons = {{
            { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialogo) end },
            { text = _("Add"), is_enter_default = true, callback = function()
                local tema = note.temaDaTesto(dialogo:getInputText())
                UIManager:close(dialogo)
                if tema then scelto(tema) end
            end },
        }},
    }
    UIManager:show(dialogo)
    dialogo:onShowKeyboard()
end

--- Salva la selezione come evidenziazione e mette #tema in testa alla sua nota.
function Parergon:applicaTema(hl, tema)
    local function segna(indice_ann)
        local a = indice_ann and self.ui.annotation.annotations[indice_ann]
        if not a then return end
        local marca = "#" .. tema
        local aveva = type(a.note) == "string" and a.note ~= ""
        a.note = aveva and (marca .. "\n" .. a.note) or marca
        -- come ReaderBookmark quando a un'evidenziazione si aggiunge una nota
        self.ui:handleEvent(Event:new("AnnotationsModified", {
            a,
            nb_highlights_added = aveva and 0 or -1,
            nb_notes_added = aveva and 0 or 1,
        }))
        UIManager:setDirty(hl.dialog, "ui") -- segno della nota sul passo
    end
    if hl.showHighlightPrompt then
        hl:showHighlightPrompt(segna)
    else
        -- KOReader senza showHighlightPrompt: come faceva allora «Aggiungi nota»
        if hl.highlight_dialog then UIManager:close(hl.highlight_dialog) hl.highlight_dialog = nil end
        local i = hl:saveHighlight(true)
        hl:clear()
        segna(i)
    end
end

--- Titolo del capitolo di una posizione (indice del libro), o nil.
function Parergon:capitoloDi(xp)
    local toc = self.ui.toc
    if not (toc and toc.getTocTitleByPage) then return nil end
    local ok, c = pcall(toc.getTocTitleByPage, toc, xp)
    if ok and type(c) == "string" and c ~= "" then return c end
end

--- Impostazioni (sidecar) di un libro che non è quello aperto.
local function sidecarDi(percorso)
    local ok, ds = pcall(function() return require("docsettings"):open(percorso) end)
    return ok and ds or nil
end

--- Voci in attesa nel sidecar dell'originale (aggiunte da una copia).
local function vociInAttesa(ds)
    local a = ds and ds:readSetting(voci.CHIAVE_ATTESA)
    return type(a) == "table" and a or {}
end

--[[--
Dove si trova, nella copia aperta, un passo selezionato: il file del capitolo (uguale
nell'originale) e quante volte il suo inizio compare nel capitolo fino a quel punto.
@return { file, occorrenza } oppure nil
]]
function Parergon:localizzaNellaCopia(sel)
    local inizio = voci.chiaviRicerca(sel.text)
    local n = voci.frammento(sel.pos0)
    if not inizio or not n then return nil end
    local file
    pcall(function()
        local lettore = self:creaLettore(self.ui.document.file)
        local libro = lettore and epub.leggi(lettore)
        if lettore then lettore.chiudi() end
        local fr = libro and epub.frammenti(libro, self.ui.doc_settings:readSetting("cre_dom_version"))
        file = fr and fr[n] and fr[n].percorso
    end)
    if not file then return nil end
    local doc = self.ui.document
    local occorrenza = 1
    local ok, ris = pcall(doc.findAllText, doc, inizio, false, 0, 5000, false)
    if ok then
        for i, r in ipairs(voci.risultatiNelFrammento(ris, n)) do
            -- l'ultimo risultato che comincia non dopo l'inizio della selezione
            local ok2, c = pcall(doc.compareXPointers, doc, r.start, sel.pos0)
            if ok2 and c and c >= 0 then occorrenza = i end
        end
    end
    return { file = file, occorrenza = occorrenza }
end

--[[--
Voce aggiunta mentre si legge una copia: va nel sidecar dell'originale come voce in
attesa (voci.CHIAVE_ATTESA) e diventa una voce normale alla prossima apertura
dell'originale, cioè anche con «Aggiorna la copia».
]]
function Parergon:aggiungiDaCopia(sel)
    local originale = self:originaleDellaCopia()
    local dove = originale and self:localizzaNellaCopia(sel)
    if not dove then
        UIManager:show(InfoMessage:new{ text = _("This is an annotated copy and the original book was not found in the same folder: the entry cannot be saved.\n\nAdd it in the original book.") })
        return
    end
    local passo, tronco = testo.primiCaratteri(testo.normalizza(sel.text or ""), 160)
    local dialogo
    dialogo = InputDialog:new{
        title = _("Add to the personal index"),
        description = "«" .. passo .. (tronco and "…" or "") .. "»\n\n"
            .. _("This is an annotated copy: the entry is saved in the original book and appears in the copy when you update it."),
        input = voci.titoloProposto(sel.text),
        input_hint = _("Title of the entry"),
        buttons = {{
            { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialogo) end },
            { text = _("Add"), is_enter_default = true, callback = function()
                local titolo = dialogo:getInputText():gsub("^%s+", ""):gsub("%s+$", "")
                UIManager:close(dialogo)
                local ds = sidecarDi(originale)
                if not ds then
                    UIManager:show(InfoMessage:new{ text = _("The settings of the original book cannot be opened: the entry was not saved.") })
                    return
                end
                local attesa = vociInAttesa(ds)
                attesa[#attesa + 1] = { text = sel.text, title = titolo, chapter = self:capitoloDi(sel.pos0),
                    file = dove.file, occorrenza = dove.occorrenza, datetime = os.date("%Y-%m-%d %H:%M:%S") }
                ds:saveSetting(voci.CHIAVE_ATTESA, attesa)
                ds:flush()
                UIManager:show(InfoMessage:new{ text = _("Saved in the original book. Use «Update the copy» to see it in the copy."), timeout = 3 })
            end },
        }},
    }
    UIManager:show(dialogo)
    dialogo:onShowKeyboard()
end

--[[--
Ritrova nel libro aperto (l'originale) una voce in attesa: cerca l'inizio del passo nel
suo capitolo e ne prende l'occorrenza giusta; per un passo su più paragrafi la fine è
quella dell'ultima riga, cercata dopo l'inizio.
@param n numero del DocFragment del file della voce
@return pos0, pos1 oppure nil
]]
function Parergon:ritrovaVoce(a, n)
    local doc = self.ui.document
    local inizio, fine = voci.chiaviRicerca(a.text)
    if not inizio then return nil end
    local ok, ris = pcall(doc.findAllText, doc, inizio, false, 0, 5000, false)
    local r = ok and voci.scegliOccorrenza(voci.risultatiNelFrammento(ris, n), a.occorrenza)
    if not r then return nil end
    local pos0, pos1 = r.start, r["end"]
    if fine ~= inizio then
        pos1 = nil
        local ok2, ris2 = pcall(doc.findAllText, doc, fine, false, 0, 5000, false)
        for __, f in ipairs(ok2 and voci.risultatiNelFrammento(ris2, n) or {}) do
            local ok3, c = pcall(doc.compareXPointers, doc, pos0, f.start)
            if ok3 and c and c > 0 then pos1 = f["end"] break end
        end
        if not pos1 then return nil end
    end
    return pos0, pos1
end

--[[--
All'apertura dell'originale: le voci aggiunte da una copia diventano voci normali.
Quelle non ritrovate restano in attesa e vengono segnalate.
]]
function Parergon:risolviVociInAttesa()
    local ds = self.ui.doc_settings
    local attesa = vociInAttesa(ds)
    if #attesa == 0 or not self:isEpub() or self:eCopiaParergon() then return end
    local doc = self.ui.document
    if not (doc and doc.findAllText) then return end
    local perFile = {}
    pcall(function()
        local lettore = self:creaLettore(doc.file)
        local libro = lettore and epub.leggi(lettore)
        if lettore then lettore.chiudi() end
        for n, v in pairs(libro and epub.frammenti(libro, ds:readSetting("cre_dom_version")) or {}) do
            perFile[v.percorso] = n
        end
    end)
    local lista, restano, aggiunte = self:vociIndice(), {}, 0
    for __, a in ipairs(attesa) do
        local n = perFile[a.file]
        local pos0, pos1
        if n then pos0, pos1 = self:ritrovaVoce(a, n) end
        if pos0 then
            local k = voci.trova(lista, pos0, pos1)
            if k then
                lista[k].title = a.title
            else
                voci.aggiungi(lista, { pos0 = pos0, pos1 = pos1, text = a.text, title = a.title,
                    chapter = self:capitoloDi(pos0) or a.chapter, datetime = a.datetime }, self:primaNelLibro())
            end
            aggiunte = aggiunte + 1
        else
            restano[#restano + 1] = a
        end
    end
    if #restano > 0 then ds:saveSetting(voci.CHIAVE_ATTESA, restano) else ds:delSetting(voci.CHIAVE_ATTESA) end
    self:salvaVociIndice(lista) -- salva anche le voci in attesa rimaste (flush)
    if #restano > 0 then
        local righe = { _.trf("Personal index: %d entries added in the copy were not found in this book:", #restano) }
        for __, a in ipairs(restano) do righe[#righe + 1] = "• " .. voci.titolo(a) end
        UIManager:show(InfoMessage:new{ text = table.concat(righe, "\n") })
    elseif aggiunte > 0 then
        UIManager:show(InfoMessage:new{ text = _.trf("Personal index: %d entries added from the copy.", aggiunte), timeout = 3 })
    end
end

--- Pagina di una posizione, per l'elenco (nil se crengine non risponde).
function Parergon:paginaDi(xp)
    local doc = self.ui.document
    if not (doc and doc.getPageFromXPointer) then return nil end
    local ok, pagina = pcall(doc.getPageFromXPointer, doc, xp)
    return ok and pagina or nil
end

--[[--
Finestra di una voce: nuova (dalla selezione) o già presente (stesso passo, oppure
dall'elenco). Il titolo proposto sono le prime parole del passo.
@param sel { pos0, pos1, text }
@param dopo function() facoltativa, chiamata dopo una modifica (aggiorna l'elenco)
]]
function Parergon:modificaVoce(sel, dopo)
    local lista = self:vociIndice()
    local i = voci.trova(lista, sel.pos0, sel.pos1)
    local esistente = i and lista[i]
    local passo, tronco = testo.primiCaratteri(testo.normalizza(sel.text or ""), 160)
    local dialogo
    local pulsanti = {
        { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialogo) end },
    }
    if esistente then
        pulsanti[#pulsanti + 1] = { text = _("Remove"), callback = function()
            UIManager:close(dialogo)
            local l = self:vociIndice()
            local k = voci.trova(l, sel.pos0, sel.pos1)
            if k then table.remove(l, k) self:salvaVociIndice(l) end
            if dopo then dopo() end
        end }
    end
    pulsanti[#pulsanti + 1] = { text = esistente and _("Save") or _("Add"), is_enter_default = true, callback = function()
        local titolo = dialogo:getInputText():gsub("^%s+", ""):gsub("%s+$", "")
        UIManager:close(dialogo)
        local l = self:vociIndice()
        local k = voci.trova(l, sel.pos0, sel.pos1)
        if k then
            l[k].title = titolo
        else
            local capitolo
            if self.ui.toc and self.ui.toc.getTocTitleByPage then
                local ok, c = pcall(self.ui.toc.getTocTitleByPage, self.ui.toc, sel.pos0)
                if ok and type(c) == "string" and c ~= "" then capitolo = c end
            end
            voci.aggiungi(l, { pos0 = sel.pos0, pos1 = sel.pos1, text = sel.text, title = titolo,
                chapter = capitolo, datetime = os.date("%Y-%m-%d %H:%M:%S") }, self:primaNelLibro())
            UIManager:show(InfoMessage:new{ text = _("Added to the personal index."), timeout = 2 })
        end
        self:salvaVociIndice(l)
        if dopo then dopo() end
    end }
    dialogo = InputDialog:new{
        title = esistente and _("Personal index entry") or _("Add to the personal index"),
        description = "«" .. passo .. (tronco and "…" or "") .. "»",
        input = esistente and voci.titolo(esistente) or voci.titoloProposto(sel.text),
        input_hint = _("Title of the entry"),
        buttons = { pulsanti },
    }
    UIManager:show(dialogo)
    dialogo:onShowKeyboard()
end

--- Elenco delle voci dell'indice personale: toccandone una si sceglie che cosa farne.
function Parergon:mostraIndicePersonale()
    if self:eCopiaParergon() then
        -- nella copia l'indice non si modifica: appartiene all'originale
        local originale = self:originaleDellaCopia()
        local n = originale and #vociInAttesa(sidecarDi(originale)) or 0
        local t = _("This is an annotated copy: the personal index belongs to the original book. Entries you add here are saved in the original and appear in the copy when you update it (Tools → Parergon → Update the copy).")
        if n > 0 then t = t .. "\n\n" .. _.trf("Entries waiting for the update: %d", n) end
        UIManager:show(InfoMessage:new{ text = t })
        return
    end
    local lista = self:vociIndice()
    if #lista == 0 then
        UIManager:show(InfoMessage:new{
            text = _("The personal index is empty.\n\nTo add a passage, select it and choose «Personal index»."),
        })
        return
    end
    local elenco
    local function righe()
        local r = {}
        for __, v in ipairs(self:vociIndice()) do
            local pagina = self:paginaDi(v.pos0)
            r[#r + 1] = {
                text = voci.titolo(v),
                mandatory = pagina and tostring(pagina) or nil,
                callback = function() self:azioniVoce(v, elenco) end,
            }
        end
        return r
    end
    elenco = Menu:new{
        title = _("Personal index"),
        item_table = righe(),
        is_borderless = true,
        is_popout = false,
        covers_fullscreen = true,
    }
    elenco.aggiorna = function()
        local r = righe()
        if #r == 0 then UIManager:close(elenco) return end
        elenco:switchItemTable(_("Personal index"), r)
    end
    UIManager:show(elenco)
end

--- Va a una posizione del libro; «Indietro» riporta al punto di partenza.
function Parergon:vaiA(xp)
    if self.ui.link and self.ui.link.addCurrentLocationToStack then
        self.ui.link:addCurrentLocationToStack()
    end
    if self.ui.rolling and self.ui.rolling.onGotoXPointer then
        self.ui.rolling:onGotoXPointer(xp, xp)
    end
end

--- Azioni su una voce dell'elenco: andarci, cambiare il titolo, toglierla.
function Parergon:azioniVoce(v, elenco)
    local passo, tronco = testo.primiCaratteri(testo.normalizza(v.text or ""), 160)
    local finestra
    finestra = ButtonDialog:new{
        title = voci.titolo(v) .. "\n\n«" .. passo .. (tronco and "…" or "") .. "»"
            .. (v.chapter and ("\n— " .. v.chapter) or ""),
        buttons = {
            {
                { text = _("Go to"), callback = function()
                    UIManager:close(finestra)
                    UIManager:close(elenco)
                    self:vaiA(v.pos0)
                end },
            },
            {
                { text = _("Edit title"), callback = function()
                    UIManager:close(finestra)
                    self:modificaVoce(v, elenco.aggiorna)
                end },
                { text = _("Remove"), callback = function()
                    UIManager:close(finestra)
                    local l = self:vociIndice()
                    local k = voci.trova(l, v.pos0, v.pos1)
                    if k then table.remove(l, k) self:salvaVociIndice(l) end
                    elenco.aggiorna()
                end },
            },
        },
    }
    UIManager:show(finestra)
end

-- ---------------------------------------------------------------------------
-- Impostazioni
-- ---------------------------------------------------------------------------

function Parergon:impostazioniStile()
    local imp = G_reader_settings:readSetting(IMPOSTAZIONE_STILE) or {}
    imp.forma = imp.forma or "koreader"
    imp.per_colore = imp.per_colore or {}
    imp.colori = imp.colori or "keep"
    imp.richiamo = imp.richiamo or "linea"
    return imp
end

function Parergon:salvaStile(imp)
    G_reader_settings:saveSetting(IMPOSTAZIONE_STILE, imp)
end

--- Nome leggibile di una forma.
local function nomeForma(codice)
    if codice == "koreader" then return _("As in KOReader") end
    if codice == "highlight" then return _("Highlight (background)") end
    if codice == "solid" then return _("Solid underline") end
    if codice == "dashed" then return _("Dashed underline") end
    if codice == "wavy" then return _("Wavy underline") end
    return codice
end

--- Nome leggibile di un colore di KOReader.
local function nomeColore(c)
    local nomi = {
        red = _("Red"), orange = _("Orange"), yellow = _("Yellow"), green = _("Green"),
        olive = _("Olive"), cyan = _("Cyan"), blue = _("Blue"), purple = _("Purple"), gray = _("Gray"),
    }
    return nomi[c] or c
end

--- Voci radio per scegliere una forma; `prima` è la voce "nessuna scelta" (o nil).
function Parergon:vociForma(leggi, scrivi, prima)
    local voci = {}
    local codici = { prima }
    for __, f in ipairs(stile.FORME) do codici[#codici + 1] = f end
    for __, codice in ipairs(codici) do
        voci[#voci + 1] = {
            text_func = function()
                if codice == "generale" then return _("Use the general setting") end
                return nomeForma(codice)
            end,
            checked_func = function() return leggi() == codice end,
            radio = true,
            callback = function() scrivi(codice) end,
        }
    end
    return voci
end

function Parergon:menuForma()
    return self:vociForma(
        function() return self:impostazioniStile().forma end,
        function(c) local imp = self:impostazioniStile() imp.forma = c self:salvaStile(imp) end,
        "koreader")
end

function Parergon:menuPerColore()
    local voci = {}
    for __, colore in ipairs(stile.ORDINE_COLORI) do
        voci[#voci + 1] = {
            text_func = function()
                local scelta = self:impostazioniStile().per_colore[colore]
                return nomeColore(colore) .. ": " .. (scelta and nomeForma(scelta) or _("general setting"))
            end,
            sub_item_table_func = function()
                return self:vociForma(
                    function() return self:impostazioniStile().per_colore[colore] or "generale" end,
                    function(c)
                        local imp = self:impostazioniStile()
                        imp.per_colore[colore] = c ~= "generale" and c or nil
                        self:salvaStile(imp)
                    end,
                    "generale")
            end,
        }
    end
    return voci
end

function Parergon:menuColori()
    local function voce(codice, testo_func)
        return {
            text_func = testo_func,
            checked_func = function() return self:impostazioniStile().colori == codice end,
            radio = true,
            callback = function() local imp = self:impostazioniStile() imp.colori = codice self:salvaStile(imp) end,
        }
    end
    return {
        voce("keep", function() return _("Keep KOReader colors") end),
        voce("gray", function() return _("Uniform gray (black and white screens)") end),
    }
end

--- Forma del richiamo [n] delle note a comparsa: in apice oppure sulla riga.
function Parergon:menuRichiamo()
    local function voce(codice, testo_func)
        return {
            text_func = testo_func,
            checked_func = function() return self:impostazioniStile().richiamo == codice end,
            radio = true,
            callback = function() local imp = self:impostazioniStile() imp.richiamo = codice self:salvaStile(imp) end,
        }
    end
    return {
        voce("linea", function() return _("On the line, larger [1]") end),
        voce("apice", function() return _("Superscript [1]") end),
    }
end

--- Sottomenu per scegliere la lingua del plugin.
function Parergon:menuLingua()
    local voci = {
        {
            text_func = function() return _("Automatic (same as KOReader)") end,
            checked_func = function() return _.modo == "auto" end,
            radio = true,
            callback = function() self:impostaLingua("auto") end,
        },
    }
    for __, l in ipairs(_.DISPONIBILI) do
        voci[#voci + 1] = {
            text = l[2], -- il nome di ogni lingua è scritto nella lingua stessa
            checked_func = function() return _.modo == l[1] end,
            radio = true,
            callback = function() self:impostaLingua(l[1]) end,
        }
    end
    return voci
end

function Parergon:impostaLingua(modo)
    G_reader_settings:saveSetting(IMPOSTAZIONE_LINGUA, modo)
    _.configura{ modo = modo }
end

function Parergon:addToMainMenu(menu_items)
    menu_items.parergon = {
        text = "Parergon",
        -- Prima pagina della scheda Strumenti, accanto a "Esporta evidenziazioni",
        -- invece che nascosta in "Altri strumenti".
        sorting_hint = "tools",
        sub_item_table = {
            {
                text_func = function()
                    local n = self:isEpub() and not self:eCopiaParergon() and #self:vociIndice() or 0
                    return n > 0 and _.trf("Personal index (%d)", n) or _("Personal index")
                end,
                enabled_func = function() return self:isEpub() end,
                callback = function() self:mostraIndicePersonale() end,
            },
            {
                text_func = function()
                    local s = self:isEpub() and self:strutturaTemi()
                    local n = s and #s.gruppi or 0
                    return n > 0 and _.trf("Themes (%d)", n) or _("Themes")
                end,
                enabled_func = function() return self:isEpub() end,
                callback = function() self:mostraTemi() end,
                separator = true,
            },
            {
                text_func = function() return _("Create consolidated copy…") end,
                enabled_func = function() return self:isEpub() end,
                callback = function() self:creaCopia() end,
            },
            {
                -- solo quando è aperta una copia: la ricrea dall'originale
                text_func = function() return _("Update the copy") end,
                enabled_func = function() return self:isEpub() and self:eCopiaParergon() end,
                callback = function() self:aggiornaCopia() end,
            },
            {
                text_func = function() return _("Analyze annotations (changes nothing)") end,
                enabled_func = function() return self:isEpub() end,
                callback = function() self:avviaAnalisi() end,
                separator = true,
            },
            {
                text_func = function()
                    return _.trf("Highlight style: %s", nomeForma(self:impostazioniStile().forma))
                end,
                sub_item_table_func = function() return self:menuForma() end,
            },
            {
                text_func = function() return _("Style by color") end,
                sub_item_table_func = function() return self:menuPerColore() end,
            },
            {
                text_func = function() return _("Colors") end,
                sub_item_table_func = function() return self:menuColori() end,
            },
            {
                text_func = function() return _("Pop-up note reference") end,
                sub_item_table_func = function() return self:menuRichiamo() end,
                separator = true,
            },
            {
                text_func = function() return _("Language") end,
                sub_item_table_func = function() return self:menuLingua() end,
            },
        },
    }
end

-- ---------------------------------------------------------------------------
-- Lettura dell'EPUB originale (solo lettura)
-- ---------------------------------------------------------------------------

--[[--
Crea un lettore del contenuto dell'EPUB:
  - le voci non compresse si leggono direttamente dal file (zip.lua);
  - per quelle compresse si usa ffi/archiver (KOReader >= 2025.08) se disponibile,
    altrimenti crengine (document:getDocumentFileContent), presente in tutte le versioni.
]]
function Parergon:creaLettore(percorso)
    local arch, err = zip.apri(percorso)
    if not arch then return nil, err end
    local doc = self.ui.document
    local archiver_ok, Archiver = pcall(require, "ffi/archiver")
    local reader
    local lettore = { arch = arch }
    function lettore.leggi(nome)
        local v = arch.perNome[nome]
        if not v then return nil, _.trf("entry not found: %s", nome) end
        if v.metodo == 0 then return zip.datiGrezzi(arch, v) end
        if archiver_ok and type(Archiver) == "table" and Archiver.Reader then
            if reader == nil then
                reader = Archiver.Reader:new()
                if reader:open(percorso) then
                    for __ in reader:iterate() do end -- indicizza le voci
                else
                    reader = false
                end
            end
            if reader then
                local c = reader:extractToMemory(nome)
                if c then return c end
            end
        end
        local c = doc:getDocumentFileContent(nome)
        if c then return c end
        return nil, _.trf("cannot decompress %s", nome)
    end
    function lettore.chiudi()
        if reader then reader:close() end
    end
    return lettore
end

--- Testo da inizio blocco a pos0, calcolato da crengine (serve a disambiguare).
function Parergon:prefissoDaCrengine(x0, ann)
    local b = xpointer.indiceBlocco(x0.passi)
    local xp = "/body/DocFragment[" .. x0.frammento .. "]/body"
    for k = 1, b do
        xp = xp .. "/" .. x0.passi[k].nome .. "[" .. x0.passi[k].indice .. "]"
    end
    local doc = self.ui.document
    local ok, valido = pcall(doc.isXPointerInDocument, doc, xp)
    if not ok or not valido then return nil end
    local ok2, t = pcall(doc.getTextFromXPointers, doc, xp, ann.pos0)
    -- Che il carattere in pos0 sia incluso o no sposta la posizione di un solo
    -- carattere: rientra nella tolleranza di corrisp.TOLLERANZA.
    if ok2 and type(t) == "string" then return t end
end

--- Annotazioni del libro aperto, oppure nil se la versione di KOReader non è supportata.
function Parergon:annotazioni()
    local annotation = self.ui.annotation
    if not annotation or type(annotation.annotations) ~= "table" then return nil end
    -- Un'evidenziazione può avere il testo vuoto nel sidecar (visto su un libro reale: una
    -- selezione che comincia su un link in un titolo, con una nota). Il testo si chiede a
    -- crengine con le due posizioni, su una COPIA della voce: le annotazioni di KOReader
    -- non si toccano.
    local doc = self.ui.document
    local lista = {}
    for i, a in ipairs(annotation.annotations) do
        lista[i] = a
        if a.pos0 and a.pos1 and (type(a.text) ~= "string" or not a.text:match("%S"))
                and doc and doc.getTextFromXPointers then
            local ok, t = pcall(doc.getTextFromXPointers, doc, a.pos0, a.pos1)
            if ok and type(t) == "string" and t:match("%S") then
                local c = {}
                for k, v in pairs(a) do c[k] = v end
                c.text = t
                lista[i] = c
            end
        end
    end
    return lista
end

local MESSAGGIO_VERSIONE = function()
    return _("This KOReader version is not supported: version 2024.07 or later is required.")
end

--- Scrive un rapporto in DataStorage, utile per segnalare problemi.
local function salvaRapporto(contenuto)
    local percorso = DataStorage:getDataDir() .. "/parergon-report.txt"
    local f = io.open(percorso, "w")
    if not f then return nil end
    f:write(contenuto)
    f:close()
    return percorso
end

-- ---------------------------------------------------------------------------
-- Temi: le annotazioni con un #tema nella nota, sfogliabili mentre si legge
-- ---------------------------------------------------------------------------

--[[--
Temi del libro aperto, con la stessa struttura dell'indice tematico della copia
(indice.costruisci): temi, sotto-temi e passi. L'ordine è quello scelto per la copia.
@return struttura, oppure nil se la versione di KOReader non è supportata
]]
function Parergon:strutturaTemi()
    local annotazioni = self:annotazioni()
    if not annotazioni then return nil end
    local lista = {}
    for __, a in ipairs(annotazioni) do
        local xp = type(a.pos0) == "string" and a.pos0 or type(a.page) == "string" and a.page or nil
        if xp and type(a.note) == "string" and a.note:find("#", 1, true) then
            lista[#lista + 1] = { ann = a, xp = xp }
        end
    end
    return indice.costruisci(lista, { ordine = self:opzioniCopia().temi_ordine })
end

--[[--
Elenco dei temi. Toccando un tema si vedono i suoi sotto-temi e i suoi passi; toccando
un passo ci si va (e «Indietro» riporta al punto di partenza). Ogni livello è una
finestra a sé: chiudendola si torna al livello precedente.
]]
function Parergon:mostraTemi()
    local struttura = self:strutturaTemi()
    if not struttura then
        UIManager:show(InfoMessage:new{ text = MESSAGGIO_VERSIONE() })
        return
    end
    if struttura.n == 0 then
        UIManager:show(InfoMessage:new{
            text = _("No annotation has a theme.\n\nTo give a passage a theme, select it and choose «Add theme», or write #theme in the note of its highlight (sub-themes: #theme/sub-theme)."),
        })
        return
    end
    local aperte = {}
    local function chiudiTutte()
        for i = #aperte, 1, -1 do UIManager:close(aperte[i]) end
        aperte = {}
    end
    local apri
    apri = function(titolo, figli, passi)
        local righe = {}
        for __, g in ipairs(figli) do
            righe[#righe + 1] = {
                text = g.nome,
                bold = true,
                mandatory = tostring(indice.totale(g)),
                callback = function() apri(titolo .. " / " .. g.nome, g.figli, g.voci) end,
            }
        end
        for __, v in ipairs(passi or {}) do
            local pagina = self:paginaDi(v.xp)
            righe[#righe + 1] = {
                text = v.titolo,
                mandatory = pagina and tostring(pagina) or nil,
                callback = function()
                    chiudiTutte()
                    self:vaiA(v.xp)
                end,
            }
        end
        local finestra
        finestra = Menu:new{
            title = titolo,
            item_table = righe,
            is_borderless = true,
            is_popout = false,
            covers_fullscreen = true,
            close_callback = function()
                -- secondo la versione, Menu chiude da sé la finestra oppure lo lascia fare qui
                UIManager:close(finestra)
                for i = #aperte, 1, -1 do
                    if aperte[i] == finestra then table.remove(aperte, i) end
                end
            end,
        }
        aperte[#aperte + 1] = finestra
        UIManager:show(finestra)
    end
    apri(_("Themes"), struttura.gruppi)
end

-- ---------------------------------------------------------------------------
-- Analisi (non modifica nulla)
-- ---------------------------------------------------------------------------

function Parergon:analizza()
    local annotazioni = self:annotazioni()
    if not annotazioni then return MESSAGGIO_VERSIONE() end
    local lettore, err = self:creaLettore(self.ui.document.file)
    if not lettore then return _.trf("Cannot read the EPUB: %s", tostring(err)) end
    local dom = self.ui.doc_settings:readSetting("cre_dom_version")
    local ris, aerr = analisi.analizza{
        lettore = lettore,
        annotazioni = annotazioni,
        versione_dom = dom,
        prefisso = function(x0, ann) return self:prefissoDaCrengine(x0, ann) end,
    }
    lettore.chiudi()
    if not ris then return _.trf("Invalid EPUB: %s", tostring(aerr)) end
    return analisi.rapporto(ris, dom)
end

function Parergon:avviaAnalisi()
    local attesa = InfoMessage:new{ text = _("Analyzing annotations…") }
    UIManager:show(attesa)
    UIManager:forceRePaint()
    local ok, rapporto = pcall(self.analizza, self)
    UIManager:close(attesa)
    if not ok then
        logger.err("parergon: errore durante l'analisi:", rapporto)
        rapporto = _("Unexpected error during the analysis:") .. "\n" .. tostring(rapporto)
    end
    local percorso = salvaRapporto(rapporto)
    if percorso then rapporto = rapporto .. "\n\n" .. _.trf("Report saved to: %s", percorso) end
    UIManager:show(TextViewer:new{
        title = _("Parergon — annotation analysis"),
        text = rapporto,
    })
end

-- ---------------------------------------------------------------------------
-- Copia consolidata
-- ---------------------------------------------------------------------------

local function esiste(percorso)
    local f = io.open(percorso, "rb")
    if f then f:close() return true end
    return false
end

local function nomeFile(percorso)
    return percorso:match("([^/\\]+)$") or percorso
end

--- Il libro aperto è già una copia prodotta da Parergon? (marcatore nell'OPF; il
--- risultato si ricorda, perché il menu lo chiede a ogni apertura)
function Parergon:eCopiaParergon()
    local file = self.ui.document and self.ui.document.file
    if self._copia_di == file then return self._e_copia end
    local ok, risultato = pcall(function()
        local lettore = self:creaLettore(file)
        if not lettore then return false end
        local libro = epub.leggi(lettore)
        lettore.chiudi()
        return libro and pacchetto.marcatore(libro) ~= nil
    end)
    self._copia_di, self._e_copia = file, ok and risultato == true
    return self._e_copia
end

--[[--
Annotazioni fatte direttamente su una copia già esistente (nel suo sidecar).
Sostituendo la copia si cancellano (pulisciSidecar): lo diciamo prima.
]]
local function annotazioniProprie(percorso)
    local ok, n = pcall(function()
        local DocSettings = require("docsettings")
        if not DocSettings:hasSidecarFile(percorso) then return 0 end
        local ds = DocSettings:open(percorso)
        local a = ds:readSetting("annotations")
        local v = ds:readSetting("parergon_index")
        return (type(a) == "table" and #a or 0) + (type(v) == "table" and #v or 0)
    end)
    return ok and n or 0
end

--[[--
Toglie dal sidecar della copia appena sostituita le annotazioni e le voci dell'indice
fatte sulla copia vecchia: le loro posizioni si riferiscono al testo vecchio e nella
copia nuova finirebbero nel punto sbagliato. Il resto (pagina, impostazioni) resta.
]]
local function pulisciSidecar(percorso)
    pcall(function()
        local DocSettings = require("docsettings")
        if not DocSettings:hasSidecarFile(percorso) then return end
        local ds = DocSettings:open(percorso)
        -- "highlight" e "bookmarks": formato delle versioni di KOReader prima della 2024.07
        for __, k in ipairs({ "annotations", "highlight", "bookmarks", "parergon_index" }) do
            ds:delSetting(k)
        end
        ds:flush()
    end)
end

--- Primo passo: conferma, con il nome della copia e il numero di sottolineature.
function Parergon:creaCopia()
    local annotazioni = self:annotazioni()
    if not annotazioni then
        UIManager:show(InfoMessage:new{ text = MESSAGGIO_VERSIONE() })
        return
    end
    if self:eCopiaParergon() then
        UIManager:show(ConfirmBox:new{
            text = _("This book is already an annotated copy made by Parergon.\n\nTo update it, annotate the original book and create the copy again from the original: the new copy will replace this one."),
            ok_text = _("Update the copy"),
            ok_callback = function() self:aggiornaCopia() end,
            other_buttons = {{{
                text = _("Continue anyway"),
                callback = function() self:confermaCopia(#analisi.sottolineature(annotazioni)) end,
            }}},
        })
        return
    end
    local n = #analisi.sottolineature(annotazioni)
    if n == 0 and #self:vociIndice() == 0 then
        UIManager:show(InfoMessage:new{ text = _("This book has no highlights and no personal index entries to write into the copy.") })
        return
    end
    self:confermaCopia(n)
end

--- Originale della copia aperta, cercato nella stessa cartella, o nil.
function Parergon:originaleDellaCopia()
    local suffissi = { _("annotated") }
    for __, l in ipairs(_.DISPONIBILI) do
        local s = _.traduci(l[1], "annotated")
        if s then suffissi[#suffissi + 1] = s end
    end
    for __, p in ipairs(copia.candidatiOriginale(self.ui.document.file, suffissi)) do
        if esiste(p) then return p end
    end
end

--[[--
«Aggiorna la copia», dalla copia aperta: apre l'originale e lì ricrea la copia con le
opzioni ricordate. Serve l'originale aperto: crengine calcola le posizioni delle
annotazioni sul libro che ha caricato.
]]
function Parergon:aggiornaCopia()
    local originale = self:originaleDellaCopia()
    if not originale then
        UIManager:show(InfoMessage:new{ text = _.trf("The original of %s was not found in the same folder.\n\nOpen the original book and create the copy again from there.",
            nomeFile(self.ui.document.file)) })
        return
    end
    G_reader_settings:saveSetting(IMPOSTAZIONE_AGGIORNA, { originale = originale, copia = self.ui.document.file })
    self.ui:switchDocument(originale)
end

--- All'apertura di un libro: se c'è un aggiornamento in sospeso per questo libro, lo esegue.
function Parergon:onReaderReady()
    -- prima le voci dell'indice aggiunte da una copia: devono entrare nella copia aggiornata
    local ok, err = pcall(self.risolviVociInAttesa, self)
    if not ok then logger.err("parergon: voci in attesa non risolte:", err) end
    local attesa = G_reader_settings:readSetting(IMPOSTAZIONE_AGGIORNA)
    if type(attesa) ~= "table" then return end
    G_reader_settings:delSetting(IMPOSTAZIONE_AGGIORNA)
    if attesa.originale ~= (self.ui.document and self.ui.document.file) then return end
    UIManager:nextTick(function() self:eseguiAggiornamento(attesa.copia) end)
end

--- Ricrea la copia `destinazione` dall'originale aperto, senza la finestra delle opzioni.
function Parergon:eseguiAggiornamento(destinazione)
    if not self:annotazioni() then
        UIManager:show(InfoMessage:new{ text = MESSAGGIO_VERSIONE() })
        return
    end
    local o = self:opzioniCopia()
    local function procedi()
        if annotazioniProprie(destinazione) > 0 then
            self:verificaDestinazione(destinazione, o)
        else
            self:eseguiCopia(destinazione, o)
        end
    end
    if o.lettore then
        self:chiediFraseLettore(function(frase) o.frase_lettore = frase procedi() end)
    else
        procedi()
    end
end

--- Opzioni della finestra di consolidamento, ricordate fra un uso e l'altro.
function Parergon:opzioniCopia()
    local o = G_reader_settings:readSetting(IMPOSTAZIONE_OPZIONI) or {}
    if o.evidenziazioni == nil then o.evidenziazioni = true end
    if o.note == nil then o.note = true end
    o.filtro = o.filtro or "tutte"
    o.note_modo = o.note_modo or "testo"
    if o.corsivo == nil then o.corsivo = true end
    if o.indice == nil then o.indice = true end
    -- indice tematico: fino alla 1.0 si chiamava «indice personale» e usava le chiavi indice_*
    if o.temi == nil then o.temi = true end
    o.temi_ordine = o.temi_ordine or o.indice_ordine or "alfabetico"
    if o.temi_toc_sottotemi == nil then o.temi_toc_sottotemi = o.indice_toc_sottotemi == true end
    o.indice_criterio, o.indice_ordine, o.indice_toc_sottotemi = nil, nil, nil
    if o.lettore == nil then o.lettore = false end
    o.frase_lettore = nil -- la frase si compone ogni volta (contiene la data)
    return o
end

--[[--
Nota di lettura: chiede il nome la prima volta (poi lo ricorda), propone la frase
con mese e anno correnti e la lascia modificare per intero prima della scrittura.
@param alla_fine function(frase)
]]
function Parergon:chiediFraseLettore(alla_fine)
    local nome = G_reader_settings:readSetting(IMPOSTAZIONE_NOME)
    if not nome or nome == "" then
        local dialogo
        dialogo = InputDialog:new{
            title = _("Your name, for the reading note"),
            input = "",
            buttons = {{
                { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialogo) end },
                { text = _("OK"), is_enter_default = true, callback = function()
                    local n = dialogo:getInputText():match("^%s*(.-)%s*$")
                    UIManager:close(dialogo)
                    if n ~= "" then
                        G_reader_settings:saveSetting(IMPOSTAZIONE_NOME, n)
                        self:chiediFraseLettore(alla_fine)
                    end
                end },
            }},
        }
        UIManager:show(dialogo)
        dialogo:onShowKeyboard()
        return
    end
    local proposta = _.trf("Read and annotated by %s %s", nome, data.meseAnno(_.lingua()))
    local dialogo
    dialogo = InputDialog:new{
        title = _("Reading note on the title page"),
        input = proposta,
        buttons = {{
            { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialogo) end },
            { text = _("Change name"), callback = function()
                UIManager:close(dialogo)
                G_reader_settings:saveSetting(IMPOSTAZIONE_NOME, "")
                self:chiediFraseLettore(alla_fine)
            end },
            { text = _("OK"), is_enter_default = true, callback = function()
                local frase = dialogo:getInputText()
                UIManager:close(dialogo)
                if frase:match("%S") then alla_fine(frase) end
            end },
        }},
    }
    UIManager:show(dialogo)
    dialogo:onShowKeyboard()
end

--[[--
Finestra di consolidamento: che cosa scrivere nella copia e quali annotazioni usare.
Sobria per l'e-ink: ogni scelta chiude e riapre la finestra (un solo aggiornamento
dello schermo, nessuna animazione).
]]
function Parergon:confermaCopia(n)
    local destinazione = copia.percorsoCopia(self.ui.document.file, _("annotated"))
    local o = self:opzioniCopia()
    local con_nota, con_tema = 0, 0
    for __, el in ipairs(analisi.sottolineature(self:annotazioni())) do
        local nota = note.analizza(el.ann)
        if not nota.vuota then con_nota = con_nota + 1 end
        if #nota.temi > 0 then con_tema = con_tema + 1 end
    end
    local n_voci = #self:vociIndice()
    local finestra
    local function riapri(modifica)
        UIManager:close(finestra)
        modifica(o)
        G_reader_settings:saveSetting(IMPOSTAZIONE_OPZIONI, o)
        self:confermaCopia(n)
    end
    local function casella(attiva, etichetta) return (attiva and "☑ " or "☐ ") .. etichetta end
    local function scelta(attiva, etichetta) return (attiva and "◉ " or "○ ") .. etichetta end
    local nessuna = not o.evidenziazioni and not o.note and not o.lettore
        and not (o.indice and n_voci > 0) and not (o.temi and con_tema > 0)
    local pulsanti = {
        {{ text = casella(o.evidenziazioni, _("Highlights in the text")),
           callback = function() riapri(function(x) x.evidenziazioni = not x.evidenziazioni end) end }},
        {{ text = casella(o.note, _("Reader's notes")),
           callback = function() riapri(function(x) x.note = not x.note end) end }},
    }
    if o.note then
        -- come mostrare le note: nel testo [tra parentesi quadre] oppure a comparsa con un richiamo [1]
        pulsanti[#pulsanti + 1] = {
            { text = scelta(o.note_modo == "testo", _("In the text, in brackets")),
              callback = function() riapri(function(x) x.note_modo = "testo" end) end },
            { text = scelta(o.note_modo == "comparsa", _("Pop-up, with a reference [1]")),
              callback = function() riapri(function(x) x.note_modo = "comparsa" end) end },
        }
        if o.note_modo == "testo" then
            pulsanti[#pulsanti + 1] = {{ text = casella(o.corsivo, _("Notes in italics")),
                callback = function() riapri(function(x) x.corsivo = not x.corsivo end) end }}
        end
    end
    -- indice personale (le voci scelte dalla selezione) e indice tematico (i #temi)
    pulsanti[#pulsanti + 1] = {{ text = casella(o.indice and n_voci > 0, _.trf("Personal index (entries: %d)", n_voci)),
        enabled = n_voci > 0,
        callback = function() riapri(function(x) x.indice = not x.indice end) end }}
    pulsanti[#pulsanti + 1] = {{ text = casella(o.temi and con_tema > 0, _.trf("Thematic index (annotations with a #theme: %d)", con_tema)),
        enabled = con_tema > 0,
        callback = function() riapri(function(x) x.temi = not x.temi end) end }}
    if o.temi and con_tema > 0 then
        pulsanti[#pulsanti + 1] = {
            { text = scelta(o.temi_ordine == "alfabetico", _("Themes A–Z")),
              callback = function() riapri(function(x) x.temi_ordine = "alfabetico" end) end },
            { text = scelta(o.temi_ordine == "posizione", _("Themes in book order")),
              callback = function() riapri(function(x) x.temi_ordine = "posizione" end) end },
        }
        pulsanti[#pulsanti + 1] = {{ text = casella(o.temi_toc_sottotemi, _("Sub-themes in the table of contents")),
            callback = function() riapri(function(x) x.temi_toc_sottotemi = not x.temi_toc_sottotemi end) end }}
    end
    pulsanti[#pulsanti + 1] = {{ text = casella(o.lettore, _("Reading note on the title page")),
        callback = function() riapri(function(x) x.lettore = not x.lettore end) end }}
    pulsanti[#pulsanti + 1] = {
        { text = scelta(o.filtro == "tutte", _("All annotations")),
          callback = function() riapri(function(x) x.filtro = "tutte" end) end },
        { text = scelta(o.filtro == "con_nota", _("Only with a note")),
          callback = function() riapri(function(x) x.filtro = "con_nota" end) end },
    }
    pulsanti[#pulsanti + 1] = {
        { text = _("Cancel"), callback = function() UIManager:close(finestra) end },
        { text = _("Create"), enabled = not nessuna,
          callback = function()
              UIManager:close(finestra)
              if o.lettore then
                  self:chiediFraseLettore(function(frase)
                      o.frase_lettore = frase
                      self:verificaDestinazione(destinazione, o)
                  end)
              else
                  self:verificaDestinazione(destinazione, o)
              end
          end },
    }
    -- la finestra si crea dopo aver preparato tutte le righe: ButtonDialog le legge in init
    finestra = ButtonDialog:new{
        title = _.trf("Parergon will create a new book:\n%s\n\nHighlights in this book: %d (with a note: %d).\nThe original book and its annotations will not be modified.",
            nomeFile(destinazione), n, con_nota),
        buttons = pulsanti,
    }
    UIManager:show(finestra)
end

--- Se la copia esiste già, chiede se sostituirla (avvisando delle annotazioni proprie).
function Parergon:verificaDestinazione(destinazione, o)
    if not esiste(destinazione) then
        self:eseguiCopia(destinazione, o)
        return
    end
    local testo_conf = _.trf("A consolidated copy already exists:\n\n%s\n\nReplace it?", nomeFile(destinazione))
    local proprie = annotazioniProprie(destinazione)
    if proprie > 0 then
        testo_conf = testo_conf .. "\n\n" .. _.trf("Warning: the existing copy has %d annotations made directly on it. They are not part of the original and will be deleted: the copy is made only from the annotations of the original.", proprie)
    end
    UIManager:show(ConfirmBox:new{
        text = testo_conf,
        ok_text = _("Replace"),
        ok_callback = function() self:eseguiCopia(destinazione, o) end,
    })
end

--- Rapporto dettagliato: ogni annotazione saltata, con il passo e il motivo.
local function dettagli(rapporto)
    local righe = { copia.riepilogo(rapporto), "", _.trf("Copy: %s", rapporto.destinazione) }
    if #rapporto.saltate > 0 then
        righe[#righe + 1] = ""
        righe[#righe + 1] = _("Skipped highlights:")
        for i, s in ipairs(rapporto.saltate) do
            local passo, tronco = testo.primiCaratteri(testo.normalizza(s.ann.text), 60)
            righe[#righe + 1] = string.format("%d. «%s%s»%s", i, passo, tronco and "…" or "",
                s.ann.chapter and (" — " .. s.ann.chapter) or "")
            righe[#righe + 1] = "   " .. s.motivo
        end
    end
    return table.concat(righe, "\n")
end

--- Secondo passo: crea la copia e mostra il riepilogo.
function Parergon:eseguiCopia(destinazione, opzioni)
    local attesa = InfoMessage:new{ text = _("Creating the consolidated copy…") }
    UIManager:show(attesa)
    UIManager:forceRePaint()
    local ok, rapporto, err = pcall(function()
        local lettore, lerr = self:creaLettore(self.ui.document.file)
        if not lettore then return nil, lerr end
        local r, e = copia.crea{
            originale = self.ui.document.file,
            lettore = lettore,
            annotazioni = self:annotazioni(),
            voci_indice = self:vociIndice(),
            versione_dom = self.ui.doc_settings:readSetting("cre_dom_version"),
            prefisso = function(x0, ann) return self:prefissoDaCrengine(x0, ann) end,
            imp = self:impostazioniStile(),
            destinazione = destinazione,
            comprimi = deflate.funzione(),
            suffisso = " (" .. _("annotated") .. ")",
            opzioni = opzioni or self:opzioniCopia(),
        }
        lettore.chiudi()
        return r, e
    end)
    UIManager:close(attesa)
    if not ok or not rapporto then
        local msg = ok and err or rapporto
        logger.err("parergon: copia non riuscita:", msg)
        UIManager:show(InfoMessage:new{ text = _.trf("The consolidated copy was not created:\n%s", tostring(msg)) })
        return
    end
    -- le annotazioni della copia vecchia non valgono per la nuova
    pulisciSidecar(destinazione)
    local testo_dettagli = dettagli(rapporto)
    salvaRapporto(testo_dettagli)
    UIManager:show(ConfirmBox:new{
        text = copia.riepilogo(rapporto) .. "\n\n" .. _("Open the consolidated copy now?"),
        ok_text = _("Open"),
        cancel_text = _("Close"),
        ok_callback = function() self.ui:switchDocument(destinazione) end,
        other_buttons = {{{
            text = _("Details"),
            callback = function()
                UIManager:show(TextViewer:new{ title = _("Parergon — consolidated copy"), text = testo_dettagli })
            end,
        }}},
    })
end

return Parergon
