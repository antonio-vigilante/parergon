--[[--
Voci dell'indice personale: i punti salienti del libro scelti dal lettore, ciascuno
con un titolo, nell'ordine del libro. È un sommario aggiunto a quello dell'autore.

Le voci NON sono annotazioni di KOReader: non evidenziano nulla e non hanno una nota.
Si salvano nel sidecar del libro (doc_settings), sotto la chiave `parergon_index`,
come lista di { pos0, pos1, text, title, chapter, datetime }.

I temi (#tema nelle note) sono un'altra cosa: danno l'indice tematico (indice.lua).

Modulo in Lua puro, testabile fuori dal dispositivo: il confronto fra posizioni
arriva dall'esterno (crengine sul dispositivo).

Copyright (C) 2026 — parergon.koplugin
Licenza: GNU AGPL v3 o successiva (vedi LICENSE).
]]

local testo = require("parergon/testo")

local M = {}

M.CHIAVE = "parergon_index"

--- Prime `n` parole di un testo, con "…" se tagliato.
function M.primeParole(s, n)
    local parole = {}
    for p in (s or ""):gmatch("%S+") do
        parole[#parole + 1] = p
        if #parole > n then break end
    end
    if #parole > n then
        parole[n + 1] = nil
        return table.concat(parole, " ") .. "…"
    end
    return table.concat(parole, " ")
end

--- Titolo proposto per una nuova voce: le prime parole del passo.
function M.titoloProposto(passo)
    return M.primeParole(testo.normalizza(passo or ""), 8)
end

--- Titolo da mostrare: quello scelto dal lettore, altrimenti l'inizio del passo.
function M.titolo(v)
    if type(v.title) == "string" and v.title:match("%S") then
        return (v.title:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " "))
    end
    return M.titoloProposto(v.text)
end

--- Lista valida dal sidecar: scarta le voci senza posizioni.
function M.leggi(grezza)
    local lista = {}
    if type(grezza) ~= "table" then return lista end
    for __, v in ipairs(grezza) do
        if type(v) == "table" and type(v.pos0) == "string" and type(v.pos1) == "string" then
            lista[#lista + 1] = v
        end
    end
    return lista
end

--- Posizione della voce con lo stesso passo (stessi pos0 e pos1), o nil.
function M.trova(lista, pos0, pos1)
    for i, v in ipairs(lista) do
        if v.pos0 == pos0 and v.pos1 == pos1 then return i end
    end
end

--[[--
Aggiunge una voce nell'ordine del libro.
@param prima function(a, b) → true se la posizione a viene prima di b (nil: in fondo)
@return indice della voce nella lista
]]
function M.aggiungi(lista, voce, prima)
    local dove = #lista + 1
    if prima then
        for i, v in ipairs(lista) do
            local ok, r = pcall(prima, voce.pos0, v.pos0)
            if ok and r then dove = i break end
        end
    end
    table.insert(lista, dove, voce)
    return dove
end

return M
