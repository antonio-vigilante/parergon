--[[
Simulazione minima di KOReader per caricare main.lua fuori dal dispositivo.

Sostituisce i moduli dell'interfaccia (UIManager, InfoMessage, ConfirmBox,
TextViewer...) con finti oggetti che registrano cosa viene mostrato, e fornisce
un documento finto basato sull'EPUB di prova. Verifica che main.lua si carichi,
registri menu e azione, esegua l'analisi e crei la copia consolidata.
Non sostituisce la prova sul dispositivo.

Uso: luajit test/simula_koreader.lua
]]

package.path = "parergon.koplugin/?.lua;test/?.lua;" .. package.path

-- impostazioni globali di KOReader (finte)
local impostazioni = { language = "en_US" }
G_reader_settings = { -- luacheck: ignore
    readSetting = function(_, k) return impostazioni[k] end,
    saveSetting = function(_, k, v) impostazioni[k] = v end,
    delSetting = function(_, k) impostazioni[k] = nil end,
}

local mostrati = {}
local function modulo(nome, valore) package.loaded[nome] = valore end

local Widget = {}
function Widget:extend(o) o = o or {} setmetatable(o, { __index = self }) return o end
function Widget:new(o) o = o or {} setmetatable(o, { __index = self }) if o.init then o:init() end return o end

modulo("gettext", function(s) return s end)
modulo("logger", { err = print, warn = print, info = function() end, dbg = function() end })
modulo("datastorage", { getDataDir = function() return "test/uscita" end })
modulo("ui/widget/container/widgetcontainer", Widget)
local azioni = {}
modulo("dispatcher", { registerAction = function(_, nome, v) azioni[nome] = v end })
modulo("ui/widget/infomessage", Widget:extend{ tipo = "InfoMessage" })
modulo("ui/widget/confirmbox", Widget:extend{ tipo = "ConfirmBox" })
modulo("ui/widget/buttondialog", Widget:extend{ tipo = "ButtonDialog" })
modulo("ui/widget/inputdialog", Widget:extend{
    tipo = "InputDialog",
    getInputText = function(self) return self.input end,
    onShowKeyboard = function() end,
})
modulo("ui/event", { new = function(_, nome, args) return { nome = nome, args = args } end })
modulo("ui/widget/textviewer", Widget:extend{ tipo = "TextViewer" })
modulo("ui/widget/menu", Widget:extend{
    tipo = "Menu",
    switchItemTable = function(self, titolo, voci) self.title = titolo self.item_table = voci end,
})
modulo("ui/uimanager", {
    show = function(_, w) mostrati[#mostrati + 1] = w end,
    close = function() end,
    setDirty = function() end,
    forceRePaint = function() end,
    nextTick = function(_, f) f() end,
})
-- sidecar finti: la copia esistente ha 3 annotazioni proprie
-- (le chiavi cancellate dal sidecar della copia vengono registrate)
-- Il sidecar dell'originale (Simulazione.epub) è la stessa tabella del libro aperto: così
-- ciò che la copia scrive nell'originale si ritrova quando l'originale viene aperto.
local cancellate_copia = {}
local sidecar = { cre_dom_version = 20260812 } -- impostazioni del libro (finte)
modulo("docsettings", {
    hasSidecarFile = function(_, p) return p:find("(annotated)", 1, true) ~= nil end,
    open = function(_, p)
        if p:find("Simulazione.epub", 1, true) then
            return {
                readSetting = function(_, k) return sidecar[k] end,
                saveSetting = function(_, k, v) sidecar[k] = v end,
                delSetting = function(_, k) sidecar[k] = nil end,
                flush = function() end,
            }
        end
        return {
            readSetting = function(_, k) if k == "annotations" then return { {}, {}, {} } end end,
            delSetting = function(_, k) cancellate_copia[k] = true end,
            flush = function() cancellate_copia.flush = true end,
        }
    end,
})
-- ffi/archiver non esiste fuori da KOReader: il plugin deve funzionare lo stesso
package.preload["ffi/archiver"] = function() error("modulo non disponibile") end

os.execute(package.config:sub(1, 1) == "\\" and 'mkdir "test\\uscita" 2>nul' or "mkdir -p test/uscita")
-- l'originale viene copiato in test/uscita, così la copia consolidata nasce lì
local function copiaFile(da, a)
    local f = assert(io.open(da, "rb")) local s = f:read("*a") f:close()
    f = assert(io.open(a, "wb")) f:write(s) f:close()
end
local libro = "test/uscita/Simulazione.epub"
copiaFile("test/libro-prova-store.epub", libro)

local prove = require("annotazioni_prova")
local menu_items = {}
local aperto, salto
local pulsanti_selezione = {}
local trovati = {} -- risultati della ricerca di crengine (finti), per testo cercato
local eventi = {} -- eventi inviati dal plugin (ui:handleEvent)
local ui = {
    handleEvent = function(_, e) eventi[#eventi + 1] = e end,
    rolling = { onGotoXPointer = function(_, xp) salto = xp end },
    link = { addCurrentLocationToStack = function() end },
    toc = { getTocTitleByPage = function(_, xp) return xp:find("DocFragment[4]", 1, true) and "Capitolo secondo" or "Capitolo primo" end },
    highlight = { addToHighlightDialog = function(_, id, f) pulsanti_selezione[id] = f end },
    annotation = { annotations = prove },
    doc_settings = {
        readSetting = function(_, k) return sidecar[k] end,
        saveSetting = function(_, k, v) sidecar[k] = v end,
        delSetting = function(_, k) sidecar[k] = nil end,
        flush = function() end,
    },
    menu = { registerToMainMenu = function(_, plugin) plugin:addToMainMenu(menu_items) end },
    switchDocument = function(_, f) aperto = f end,
    document = {
        file = libro,
        getDocumentFileContent = function() return nil end,
        isXPointerInDocument = function() return true end,
        -- crengine non c'è: simuliamo l'assenza del prefisso
        getTextFromXPointers = function() return nil end,
        findAllText = function(_, testo_cercato) return trovati[testo_cercato] or {} end,
        -- le posizioni di prova si confrontano come stringhe: basta per l'ordine nei test
        compareXPointers = function(_, a, b) return a < b and 1 or (a == b and 0 or -1) end,
        getPageFromXPointer = function(_, xp) return xp:find("DocFragment[4]", 1, true) and 12 or 5 end,
    },
}

--- Voce del menu Parergon il cui testo (in inglese) inizia con `inizio`.
local function voce(inizio)
    for __, v in ipairs(menu_items.parergon.sub_item_table) do
        local t = v.text_func and v.text_func() or v.text
        if t:sub(1, #inizio) == inizio then return v end
    end
    error("voce di menu assente: " .. inizio)
end

local Parergon = dofile("parergon.koplugin/main.lua")
local plugin = Parergon:new{ ui = ui }
assert(menu_items.parergon, "voce di menu non registrata")
assert(menu_items.parergon.sorting_hint == "tools", "la voce deve stare nella scheda Strumenti")
assert(azioni.parergon_annotations and azioni.parergon_annotations.rolling, "azione del Dispatcher non registrata")
assert(voce("Create consolidated copy").enabled_func(), "la creazione deve essere attiva per un EPUB")
print("menu Strumenti e azione del Dispatcher: ok")

-- indice personale: pulsante sulla selezione, finestra del titolo, elenco
do
    local crea_pulsante = pulsanti_selezione["04_parergon_index"]
    assert(crea_pulsante, "pulsante «Personal index» non aggiunto al menu della selezione")
    local C1s = "/body/DocFragment[3]/body/section[1]/"
    local C2s = "/body/DocFragment[4]/body/div[1]/"
    local function seleziona(pos0, pos1, testo_sel)
        local chiuso = false
        local hl = { selected_text = { pos0 = pos0, pos1 = pos1, text = testo_sel },
            onClose = function() chiuso = true end }
        local b = crea_pulsante(hl)
        assert(b.text == "Personal index", "testo del pulsante: " .. tostring(b.text))
        assert(b.show_in_highlight_dialog_func(), "il pulsante deve comparire negli EPUB")
        mostrati = {}
        b.callback()
        assert(chiuso, "il menu della selezione deve chiudersi")
        return mostrati[#mostrati]
    end
    assert(voce("Personal index").text_func() == "Personal index", "voce di menu senza conteggio")
    voce("Personal index").callback()
    assert(mostrati[#mostrati].text:find("The personal index is empty", 1, true), "manca l'avviso di indice vuoto")
    -- prima voce, in cap. 2; titolo proposto dalle prime parole
    local d = seleziona(C2s .. "div[1]/p[1]/text()[1].10", C2s .. "div[1]/p[1]/text()[1].25", "vive mille vite")
    assert(d.tipo == "InputDialog" and d.title == "Add to the personal index", "finestra inattesa: " .. tostring(d.title))
    assert(d.input == "vive mille vite", "titolo proposto: " .. tostring(d.input))
    assert(d.description == "«vive mille vite»", "passo nella finestra: " .. tostring(d.description))
    d.input = "  Le mille vite "
    d.buttons[1][#d.buttons[1]].callback()
    assert(mostrati[#mostrati].text == "Added to the personal index.", "manca la conferma")
    local l = sidecar.parergon_index
    assert(l and #l == 1 and l[1].title == "Le mille vite" and l[1].chapter == "Capitolo secondo",
        "voce non salvata nel sidecar")
    -- seconda voce, prima nel libro: va in testa
    d = seleziona(C1s .. "p[1]/text()[1].48", C1s .. "p[1]/text()[1].68", "per una selva oscura")
    d.buttons[1][#d.buttons[1]].callback()
    assert(#sidecar.parergon_index == 2 and sidecar.parergon_index[1].text == "per una selva oscura",
        "le voci devono stare nell'ordine del libro")
    -- lo stesso passo di nuovo: si modifica la voce, non se ne crea un'altra
    d = seleziona(C1s .. "p[1]/text()[1].48", C1s .. "p[1]/text()[1].68", "per una selva oscura")
    assert(d.title == "Personal index entry" and d.buttons[1][2].text == "Remove", "voce esistente: finestra di modifica")
    d.input = "La selva"
    d.buttons[1][3].callback()
    assert(#sidecar.parergon_index == 2 and sidecar.parergon_index[1].title == "La selva", "titolo non aggiornato")
    -- elenco dal menu Parergon
    assert(voce("Personal index").text_func() == "Personal index (2)", "conteggio nel menu")
    mostrati = {}
    voce("Personal index").callback()
    local elenco = mostrati[#mostrati]
    assert(elenco.tipo == "Menu" and #elenco.item_table == 2, "elenco delle voci non mostrato")
    assert(elenco.item_table[1].text == "La selva" and elenco.item_table[1].mandatory == "5", "prima voce dell'elenco")
    elenco.item_table[2].callback()
    local azioni_voce = mostrati[#mostrati]
    assert(azioni_voce.tipo == "ButtonDialog" and azioni_voce.title:find("Le mille vite", 1, true), "azioni sulla voce")
    azioni_voce.buttons[1][1].callback() -- Vai
    assert(salto == C2s .. "div[1]/p[1]/text()[1].10", "«Go to» deve portare al passo")
    -- togliere una voce dall'elenco
    voce("Personal index").callback()
    elenco = mostrati[#mostrati]
    elenco.item_table[2].callback()
    mostrati[#mostrati].buttons[2][2].callback() -- Rimuovi
    assert(#sidecar.parergon_index == 1 and #elenco.item_table == 1, "voce non rimossa o elenco non aggiornato")
    print("indice personale dalla selezione, elenco, vai e rimuovi: ok")
end

-- analisi
mostrati = {}
voce("Analyze annotations").callback()
local viewer = mostrati[#mostrati]
assert(viewer and viewer.tipo == "TextViewer", "il rapporto non è stato mostrato")
assert(viewer.text:find("Certain matches: 14", 1, true), "rapporto inatteso:\n" .. viewer.text)
print("analisi: ok")

-- impostazioni di stile dal menu
local forme = voce("Highlight style").sub_item_table_func()
forme[3].callback() -- "Solid underline"
assert(impostazioni.parergon_style.forma == "solid", "forma generale non salvata")
assert(voce("Highlight style").text_func() == "Highlight style: Solid underline", "testo della voce non aggiornato")
forme[1].callback() -- di nuovo "As in KOReader"
local perColore = voce("Style by color").sub_item_table_func()
assert(#perColore == 9, "nove colori nel menu")
perColore[9].sub_item_table_func()[5].callback() -- Grigio → zigzag
assert(impostazioni.parergon_style.per_colore.gray == "wavy", "mappatura per colore non salvata")
assert(perColore[9].text_func() == "Gray: Wavy underline", "testo della mappatura")
perColore[9].sub_item_table_func()[1].callback() -- Grigio → impostazione generale
assert(impostazioni.parergon_style.per_colore.gray == nil, "mappatura non rimossa")
print("impostazioni di stile: ok")

--- Pulsante di una finestra ButtonDialog il cui testo contiene `parte`.
local function pulsante(finestra, parte)
    for __, riga in ipairs(finestra.buttons) do
        for __, b in ipairs(riga) do
            if b.text:find(parte, 1, true) then return b end
        end
    end
    error("pulsante assente: " .. parte)
end

-- finestra di consolidamento: opzioni → creazione → riepilogo → apertura
mostrati = {}
voce("Create consolidated copy").callback()
local finestra = mostrati[#mostrati]
assert(finestra.tipo == "ButtonDialog" and finestra.title:find("Simulazione (annotated).epub", 1, true),
    "finestra di consolidamento inattesa")
assert(finestra.title:find("Highlights in this book: 18 (with a note: 2)", 1, true), "conteggi inattesi:\n" .. finestra.title)
assert(pulsante(finestra, "Highlights in the text").text:sub(1, 3) == "☑", "evidenziazioni attive per default")
-- disattiva e riattiva le note: la finestra si riapre con la casella aggiornata
pulsante(finestra, "Reader's notes").callback()
finestra = mostrati[#mostrati]
assert(pulsante(finestra, "Reader's notes").text:sub(1, 3) == "☐", "le note devono risultare disattivate")
assert(impostazioni.parergon_options.note == false, "scelta non ricordata")
pulsante(finestra, "Reader's notes").callback()
finestra = mostrati[#mostrati]
-- note a comparsa: la riga del corsivo sparisce, la scelta è ricordata
pulsante(finestra, "Pop-up, with a reference").callback()
finestra = mostrati[#mostrati]
assert(impostazioni.parergon_options.note_modo == "comparsa", "modo delle note non ricordato")
assert(not pcall(pulsante, finestra, "Notes in italics"), "il corsivo non vale per le note a comparsa")
pulsante(finestra, "In the text, in brackets").callback()
finestra = mostrati[#mostrati]
assert(pulsante(finestra, "Notes in italics").text:sub(1, 3) == "☑", "corsivo attivo per default")
assert(pulsante(finestra, "Personal index (entries: 1)").text:sub(1, 3) == "☑", "indice personale attivo, con una voce")
assert(pulsante(finestra, "Thematic index (annotations with a #theme: 0)").enabled == false,
    "indice tematico disattivato senza temi")
-- senza evidenziazioni, note, indice personale e nota di lettura "Create" è disattivato
pulsante(finestra, "Highlights in the text").callback()
pulsante(mostrati[#mostrati], "Reader's notes").callback()
assert(pulsante(mostrati[#mostrati], "Create").enabled ~= false, "con una voce nell'indice si può creare la copia")
pulsante(mostrati[#mostrati], "Personal index").callback()
assert(pulsante(mostrati[#mostrati], "Create").enabled == false, "Create deve essere disattivato senza contenuti")
pulsante(mostrati[#mostrati], "Highlights in the text").callback()
pulsante(mostrati[#mostrati], "Reader's notes").callback()
pulsante(mostrati[#mostrati], "Personal index").callback()
finestra = mostrati[#mostrati]
os.remove("test/uscita/Simulazione (annotated).epub")
pulsante(finestra, "Create").callback()
local fine = mostrati[#mostrati]
assert(fine.tipo == "ConfirmBox", "riepilogo non mostrato: " .. tostring(fine.text))
assert(fine.text:find("Highlights written into the copy: 14", 1, true), "riepilogo inatteso:\n" .. fine.text)
assert(fine.text:find("Notes written into the text: 2", 1, true), "note nel riepilogo:\n" .. fine.text)
assert(fine.text:find("Personal index entries: 1", 1, true), "indice personale nel riepilogo:\n" .. fine.text)
fine.ok_callback()
assert(aperto == "test/uscita/Simulazione (annotated).epub", "la copia non viene aperta")
print("finestra di consolidamento, copia creata e aperta: ok")
local r = os.execute('python test/verifica_epub.py "test/uscita/Simulazione (annotated).epub"')
assert(r == 0 or r == true, "la copia creata dall'interfaccia non supera la verifica")

-- seconda creazione: deve chiedere se sostituire
mostrati = {}
voce("Create consolidated copy").callback()
pulsante(mostrati[#mostrati], "Create").callback()
assert(mostrati[#mostrati].text:find("already exists", 1, true), "manca la richiesta di sostituzione")
assert(mostrati[#mostrati].text:find("has 3 annotations made directly on it", 1, true),
    "manca l'avviso sulle annotazioni proprie della copia")
print("richiesta di sostituzione con avviso: ok")

-- nota di lettura: nome chiesto la prima volta, frase proposta e modificabile
mostrati = {}
voce("Create consolidated copy").callback()
pulsante(mostrati[#mostrati], "Reading note on the title page").callback()
finestra = mostrati[#mostrati]
assert(pulsante(finestra, "Reading note on the title page").text:sub(1, 3) == "☑", "nota di lettura attivata")
assert(pulsante(finestra, "Personal index").text:sub(1, 3) == "☑", "indice personale attivo per default")
os.remove("test/uscita/Simulazione (annotated).epub")
pulsante(finestra, "Create").callback()
local chiedi = mostrati[#mostrati]
assert(chiedi.tipo == "InputDialog" and chiedi.title:find("Your name", 1, true), "manca la richiesta del nome")
chiedi.input = "Maria Rossi"
chiedi.buttons[1][2].callback()
assert(impostazioni.parergon_reader_name == "Maria Rossi", "nome non ricordato")
local frase = mostrati[#mostrati]
assert(frase.tipo == "InputDialog" and frase.input:find("^Read and annotated by Maria Rossi in %a+ %d%d%d%d$"),
    "frase proposta inattesa: " .. tostring(frase.input))
frase.input = "Letto e annotato da Maria Rossi, in treno."
frase.buttons[1][3].callback()
local fine2 = mostrati[#mostrati]
assert(fine2.tipo == "ConfirmBox" and fine2.text:find("Reading note: added to the title page", 1, true),
    "riepilogo senza nota di lettura:\n" .. tostring(fine2.text))
assert(fine2.text:find("Personal index entries: 1", 1, true),
    "riepilogo senza indice:\n" .. fine2.text)
local r2 = os.execute('python test/verifica_epub.py "test/uscita/Simulazione (annotated).epub"')
assert(r2 == 0 or r2 == true, "la copia con indice e nota di lettura non supera la verifica")
-- la seconda volta il nome non viene più chiesto
mostrati = {}
voce("Create consolidated copy").callback()
pulsante(mostrati[#mostrati], "Create").callback()
assert(mostrati[#mostrati].title == "Reading note on the title page", "il nome non deve essere richiesto di nuovo")
-- spegne la nota di lettura per i passi successivi
mostrati = {}
voce("Create consolidated copy").callback()
pulsante(mostrati[#mostrati], "Reading note on the title page").callback()
print("indice personale e nota di lettura dall'interfaccia: ok")

-- aprire la copia e chiedere di consolidarla: avviso
ui.document.file = "test/uscita/Simulazione (annotated).epub"
mostrati = {}
voce("Create consolidated copy").callback()
assert(mostrati[#mostrati].text:find("already an annotated copy", 1, true), "manca l'avviso sulla copia")
assert(mostrati[#mostrati].ok_text == "Update the copy", "l'avviso deve proporre di aggiornare la copia")
print("avviso su copia già annotata: ok")

-- «Aggiorna la copia» dalla copia: apre l'originale e lì ricrea la copia
ui.document.file = libro
assert(not voce("Update the copy").enabled_func(), "«Update the copy» solo nelle copie")
ui.document.file = "test/uscita/Simulazione (annotated).epub"
assert(voce("Update the copy").enabled_func(), "«Update the copy» attiva nella copia")
-- prova sul Kindle (05/12/2026): una voce dell'indice aggiunta nella copia andava persa.
-- Ora va nell'originale, in attesa, e si ritrova all'apertura dell'originale.
local C1c = "/body/DocFragment[3]/body/section[1]/"
local P0, P1 = C1c .. "p[6]/text()[1].7", C1c .. "p[6]/text()[1].20"
trovati["testo normale"] = { { start = P0, ["end"] = P1 } }
do
    local hl = { selected_text = { pos0 = P0, pos1 = P1, text = "testo normale" }, onClose = function() end }
    mostrati = {}
    pulsanti_selezione["04_parergon_index"](hl).callback()
    local d = mostrati[#mostrati]
    assert(d.tipo == "InputDialog" and d.description:find("saved in the original book", 1, true),
        "nella copia la finestra deve dire che la voce va all'originale")
    d.input = "Un testo normale"
    d.buttons[1][2].callback()
    local attesa = sidecar.parergon_index_pending
    assert(attesa and #attesa == 1 and attesa[1].file == "OEBPS/testo/cap1.xhtml" and attesa[1].occorrenza == 1
        and attesa[1].title == "Un testo normale", "voce in attesa non salvata nell'originale")
    assert(#sidecar.parergon_index == 1, "le voci normali dell'originale non cambiano subito")
    assert(voce("Personal index").text_func() == "Personal index", "nella copia il menu non conta le voci")
    voce("Personal index").callback()
    assert(mostrati[#mostrati].text:find("Entries waiting for the update: 1", 1, true),
        "nella copia l'elenco spiega dove va l'indice")
end
aperto = nil
voce("Update the copy").callback()
assert(aperto == libro, "deve aprire l'originale: " .. tostring(aperto))
assert(impostazioni.parergon_update_pending and impostazioni.parergon_update_pending.copia
    == "test/uscita/Simulazione (annotated).epub", "aggiornamento in sospeso non salvato")
-- KOReader apre l'originale: nuova istanza del plugin, evento ReaderReady
ui.document.file = libro
local plugin2 = Parergon:new{ ui = ui }
mostrati = {}
cancellate_copia = {}
plugin2:onReaderReady()
assert(impostazioni.parergon_update_pending == nil, "l'aggiornamento in sospeso va tolto")
assert(sidecar.parergon_index_pending == nil, "la voce in attesa è stata ritrovata")
assert(#sidecar.parergon_index == 2 and sidecar.parergon_index[2].pos0 == P0
    and sidecar.parergon_index[2].title == "Un testo normale", "voce della copia non aggiunta all'indice dell'originale")
local sostituisci = mostrati[#mostrati]
assert(sostituisci.tipo == "ConfirmBox" and sostituisci.text:find("will be deleted", 1, true),
    "la copia ha annotazioni proprie: prima va chiesto")
sostituisci.ok_callback()
local fine3 = mostrati[#mostrati]
assert(fine3.tipo == "ConfirmBox" and fine3.text:find("Highlights written into the copy: 14", 1, true),
    "copia non ricreata: " .. tostring(fine3.text))
assert(fine3.text:find("Personal index entries: 2", 1, true), "la voce della copia deve entrare nella copia aggiornata")
assert(cancellate_copia.annotations and cancellate_copia.parergon_index and cancellate_copia.flush,
    "le annotazioni della copia vecchia vanno cancellate")
fine3.ok_callback()
assert(aperto == "test/uscita/Simulazione (annotated).epub", "la copia aggiornata si riapre")
-- un altro libro aperto: l'aggiornamento in sospeso non lo riguarda
impostazioni.parergon_update_pending = { originale = "altro.epub", copia = "x" }
mostrati = {}
plugin2:onReaderReady()
assert(#mostrati == 0 and impostazioni.parergon_update_pending == nil, "aggiornamento per un altro libro: ignorato")
-- copia senza originale nella cartella
ui.document.file = "test/uscita/Senza originale (annotated).epub"
mostrati = {}
plugin2:aggiornaCopia()
assert(mostrati[#mostrati].text:find("was not found in the same folder", 1, true), "manca l'avviso sull'originale assente")
print("aggiorna la copia dalla copia: ok")
ui.document.file = libro

-- versione di KOReader senza ReaderAnnotation
mostrati = {}
ui.annotation = nil
plugin:avviaAnalisi()
assert(mostrati[#mostrati].text:find("2024.07", 1, true), "messaggio di versione non supportata assente")
print("versione non supportata: messaggio corretto")

-- passaggio all'italiano dal menu Lingua
ui.annotation = { annotations = prove }
local lingue = voce("Language").sub_item_table_func()
assert(lingue[3].text == "Italiano", "la terza voce del menu Lingua deve essere Italiano")
lingue[3].callback()
assert(impostazioni.parergon_language == "it", "la lingua scelta deve essere salvata")
assert(voce("Indice personale").text_func() == "Indice personale (2)", "voce dell'indice in italiano")
assert(menu_items.parergon.sub_item_table[5].text_func() == "Analizza le annotazioni (non modifica nulla)",
    "il menu deve passare all'italiano")
mostrati = {}
plugin:avviaAnalisi()
assert(mostrati[#mostrati].text:find("Corrispondenze certe: 14", 1, true), "rapporto non tradotto")
mostrati = {}
plugin:creaCopia()
assert(mostrati[#mostrati].title:find("Simulazione (annotato).epub", 1, true), "nome della copia non tradotto")
print("lingua italiana dal menu: ok")
os.remove("test/uscita/parergon-report.txt")

-- evidenziazione con il testo vuoto nel sidecar (visto su un libro reale): il testo
-- si chiede a crengine, su una copia della voce
do
    local C1x = "/body/DocFragment[3]/body/section[1]/"
    local vuota = { drawer = "lighten", text = "", note = "Nota da non perdere",
        pos0 = C1x .. "p[1]/text()[1].48", pos1 = C1x .. "p[1]/text()[1].68" }
    ui.annotation = { annotations = { vuota } }
    local prima = ui.document.getTextFromXPointers
    ui.document.getTextFromXPointers = function(_, p0, p1)
        if p0 == vuota.pos0 and p1 == vuota.pos1 then return "per una selva oscura" end
    end
    local lista = plugin:annotazioni()
    assert(lista[1].text == "per una selva oscura", "il testo vuoto deve essere chiesto a crengine")
    assert(vuota.text == "", "l'annotazione di KOReader non deve cambiare")
    assert(lista[1].note == "Nota da non perdere", "la copia conserva la nota")
    ui.document.getTextFromXPointers = prima
    ui.annotation = { annotations = prove }
    print("testo vuoto recuperato da crengine: ok")
end

-- Temi: la voce del menu funziona senza la patch «Indice tematico»
do
    local C1t = "/body/DocFragment[3]/body/section[1]/"
    local C2t = "/body/DocFragment[4]/body/div[1]/"
    local function tema(pos0, text, nota)
        return { drawer = "lighten", text = text, note = nota, pos0 = pos0, pos1 = pos0 .. "9" }
    end
    ui.annotation = { annotations = { tema(C1t .. "p[1]/text()[1].48", "per una selva oscura", "Inizio #viaggio/selva") } }
    ui.annotation.annotations[2] = tema(C2t .. "p[1]/text()[1].10", "vive mille vite", "#lettura")
    ui.annotation.annotations[3] = tema(C2t .. "p[2]/text()[1].1", "un passo senza tema", "solo una nota")
    local v = voce("Temi")
    assert(v.text_func() == "Temi (2)", "conteggio dei temi: " .. v.text_func())
    mostrati = {}
    v.callback()
    local temi = mostrati[#mostrati]
    assert(temi.tipo == "Menu" and temi.title == "Temi" and #temi.item_table == 2, "elenco dei temi")
    assert(temi.item_table[1].text == "lettura" and temi.item_table[2].text == "viaggio", "temi in ordine alfabetico")
    temi.item_table[2].callback() -- viaggio: un sotto-tema
    local viaggio = mostrati[#mostrati]
    assert(viaggio.title == "Temi / viaggio" and viaggio.item_table[1].text == "selva"
        and viaggio.item_table[1].mandatory == "1", "sotto-tema di «viaggio»")
    viaggio.item_table[1].callback()
    local selva = mostrati[#mostrati]
    assert(selva.item_table[1].text == "Inizio" and selva.item_table[1].mandatory == "5", "passo del sotto-tema")
    salto = nil
    selva.item_table[1].callback()
    assert(salto == C1t .. "p[1]/text()[1].48", "toccando il passo si deve andare lì")
    -- nessun tema: avviso
    ui.annotation = { annotations = { ui.annotation.annotations[3] } }
    assert(voce("Temi").text_func() == "Temi", "voce senza conteggio")
    mostrati = {}
    voce("Temi").callback()
    assert(mostrati[#mostrati].text:find("Nessuna annotazione ha un tema", 1, true), "avviso senza temi")
    ui.annotation = { annotations = prove }
    print("temi dal menu: ok")
end

-- «Aggiungi tema» dalla selezione: temi già usati, tema nuovo, nota dell'evidenziazione
do
    local C1t = "/body/DocFragment[3]/body/section[1]/"
    local crea = pulsanti_selezione["04b_parergon_theme"]
    assert(crea, "pulsante «Add theme» non aggiunto al menu della selezione")
    ui.annotation = { annotations = {
        { drawer = "lighten", text = "a", pos0 = C1t .. "p[1]/text()[1].1", pos1 = C1t .. "p[1]/text()[1].2", note = "#viaggio/selva e #Lettura" },
        { drawer = "lighten", text = "b", pos0 = C1t .. "p[2]/text()[1].1", pos1 = C1t .. "p[2]/text()[1].2", note = "#arte-greca, poi #Lettura" },
    } }
    --- Selezione finta: showHighlightPrompt salva l'evidenziazione come fa KOReader.
    local function seleziona(nota_esistente)
        local hl = { dialog = {} }
        function hl.showHighlightPrompt(_, cb)
            local l = ui.annotation.annotations
            l[#l + 1] = { drawer = "lighten", text = "nuovo", note = nota_esistente,
                pos0 = C1t .. "p[3]/text()[1].1", pos1 = C1t .. "p[3]/text()[1].9" }
            cb(#l)
        end
        local b = crea(hl)
        assert(b.text == "Aggiungi tema" and b.show_in_highlight_dialog_func(), "pulsante del tema")
        mostrati = {}
        b.callback()
        return mostrati[#mostrati]
    end
    local scelta = seleziona()
    assert(scelta.tipo == "Menu" and scelta.title == "Aggiungi tema", "schermata dei temi")
    local t = scelta.item_table
    assert(#t == 4 and t[1].text == "Nuovo tema…", "prima la voce del tema nuovo")
    assert(t[2].text == "#arte-greca" and t[3].text == "#Lettura" and t[3].mandatory == "2"
        and t[4].text == "#viaggio/selva", "temi già usati, in ordine alfabetico, col numero di passi")
    eventi = {}
    t[3].callback()
    local nuova = ui.annotation.annotations[3]
    assert(nuova.note == "#Lettura", "tema nella nota: " .. tostring(nuova.note))
    assert(eventi[1].nome == "AnnotationsModified" and eventi[1].args.nb_notes_added == 1
        and eventi[1].args.nb_highlights_added == -1, "evento di KOReader per la nota aggiunta")
    -- tema nuovo, scritto con spazi e cancelletto
    ui.annotation.annotations[3] = nil
    scelta = seleziona("commento")
    scelta.item_table[1].callback()
    local d = mostrati[#mostrati]
    assert(d.tipo == "InputDialog" and d.title == "Nuovo tema", "finestra del tema nuovo")
    d.input = "  #storia antica. "
    d.buttons[1][2].callback()
    assert(ui.annotation.annotations[3].note == "#storia-antica\ncommento", "tema nuovo in testa alla nota: "
        .. tostring(ui.annotation.annotations[3].note))
    -- nella copia: avviso, nessuna evidenziazione
    ui.annotation.annotations[3] = nil
    ui.document.file = "test/uscita/Simulazione (annotated).epub"
    local hl = { showHighlightPrompt = function() error("non deve salvare") end }
    mostrati = {}
    crea(hl).callback()
    assert(mostrati[#mostrati].text:find("Aggiungi il tema nel libro originale", 1, true), "avviso nella copia")
    ui.document.file = libro
    ui.annotation = { annotations = prove }
    print("aggiungi tema dalla selezione: ok")
end
