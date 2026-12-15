-- TrasherWorldSafe : gestionnaire d'emotes (/tw emotes)
-- Fenêtre 1 : la liste de tes attaques.
-- Fenêtre 2 : les emotes d'UNE attaque (s'ouvre avec « Configurer »).
-- Quand l'attaque est lancée, l'addon pige une de ses emotes au hasard.
-- Limite globale : une emote aux 20 secondes, toutes attaques confondues.

local ADDON, ns = ...
local L = ns.L
local S, Print, LEVELS, TIERS = ns.S, ns.Print, ns.LEVELS, ns.TIERS

-- Du plus fréquent au plus rare ; « combat » à part : garantie à la
-- première utilisation de chaque combat, puis plus rien jusqu'au prochain.
local FREQS = { 5, 10, 20, 50, "combat" }
local FREQ_NAMES = {
  [3] = L["1 fois sur 3 (souvent)"],
  [5] = L["1 fois sur 5"],
  [10] = L["1 fois sur 10"],
  [20] = L["1 fois sur 20 (rare)"],
  [50] = L["1 fois sur 50 (très rare)"],
  combat = L["1 fois par combat"],
}
ns.OnRelocalize(function() ns.TrTable(FREQ_NAMES) end)
local function FreqLabel(f) return FREQ_NAMES[f] or (L["1 fois sur "] .. tostring(f)) end

local SPELL_ROWS, EMOTE_ROWS = 10, 6
local M, E                       -- fenêtre des attaques, fenêtre d'une attaque
local spellRows, emoteRows = {}, {}
local spellPage, emotePage = 1, 1
local current                    -- attaque ouverte dans la fenêtre 2
local editIdx                    -- emote en modification (nil = nouvelle)
local curLevel, curFreq, curVis, curStyle = 3, nil, "contacts", "emote"
local curSound
local lvlBtns = {}
local addBox, ebBox, styleBtns, soundBtn, counter, editTitle
local SetStyle, LoadForEdit

-- ---------- Outils ----------
local function Backdrop(f)
  f:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
  })
end

local function Window(name, w, h)
  local f = CreateFrame("Frame", name, UIParent,
    BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(w, h)
  f:SetFrameStrata("DIALOG")
  ns.Toplevel(f)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  Backdrop(f)
  -- Pas dans UISpecialFrames : sinon le jeu ferme la fenêtre quand on ouvre
  -- le grimoire (et on ne peut plus y glisser un sort). On ferme avec le X.
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -6, -6)
  f.title = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  f.title:SetPoint("TOP", 0, -18)
  return f
end

local function Label(parent, text, x, y, font)
  local l = parent:CreateFontString(nil, "ARTWORK", font or "GameFontNormalSmall")
  l:SetPoint("TOPLEFT", x, y)
  l:SetJustifyH("LEFT")
  l:SetText(text)
  return l
end

local function Btn(parent, text, w, x, y, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, 22)
  b:SetPoint("TOPLEFT", x, y)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

local function EB(parent, w, x, y, max)
  local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  e:SetSize(w, 20)
  e:SetPoint("TOPLEFT", x + 6, y)
  e:SetAutoFocus(false)
  e:SetMaxLetters(max or 200)
  e:SetScript("OnEscapePressed", e.ClearFocus)
  e:SetScript("OnEnterPressed", e.ClearFocus)
  return e
end

local function Short(text, n)
  if not text or text == "" then return nil end
  return #text > n and (text:sub(1, n - 3) .. "...") or text
end

local curTab = "attaques"        -- "attaques", "jouets", "combat" ou "general"

-- Onglets où on ajoute soi-même des déclencheurs (nom ou glisser-déposer)
local function Editable() return curTab == "attaques" or curTab == "jouets" end

-- Nom affiché : le nom du jouet, le libellé de l'événement, ou le nom du sort
local function Display(key)
  local e = S().lib[key]
  if e and e.toy then return e.toy end
  return (ns.EventLabel and ns.EventLabel(key)) or key
end

-- Jouets : la clé est le sort que lance le jouet (c'est ce que le jeu
-- signale quand tu l'utilises) ; entry.toy garde le nom du jouet.
local function SortedSpells(toys)
  local t = {}
  for name, e in pairs(S().lib) do
    if name:sub(1, 1) ~= "@" and (e.toy ~= nil) == toys then t[#t + 1] = name end
  end
  table.sort(t, function(a, b) return Display(a) < Display(b) end)
  return t
end

-- Les clés affichées dans l'onglet courant
local function TabKeys()
  if curTab == "attaques" then return SortedSpells(false) end
  if curTab == "jouets" then return SortedSpells(true) end
  local t = {}
  for _, ev in ipairs(ns.EVENTS[curTab] or {}) do
    -- « Bouton seulement » a son propre onglet (TWSmacro)
    if ev.key ~= "@bouton" then t[#t + 1] = ev.key end
  end
  return t
end

-- ---------- Fenêtre 1 : les attaques ----------
local RefreshSpells, OpenEditor

RefreshSpells = function()
  if not M then return end
  local isMacro = curTab == "macro"
  for _, w in ipairs(M.spellWidgets or {}) do if isMacro then w:Hide() else w:Show() end end
  if M.macroPanel then
    if isMacro then M.macroPanel:Show() if ns.RefreshEmoteButtons then ns.RefreshEmoteButtons() end
    else M.macroPanel:Hide() end
  end
  if isMacro then
    for _, row in ipairs(spellRows) do row:Hide() end
    for _, w in ipairs(M.addWidgets) do w:Hide() end
    for tab, b in pairs(M.tabs) do
      b:SetText((tab == curTab and "> " or "") .. b.label .. (tab == curTab and " <" or ""))
    end
    return
  end
  local list = TabKeys()
  local pages = math.max(1, math.ceil(#list / SPELL_ROWS))
  if spellPage > pages then spellPage = pages end
  for i = 1, SPELL_ROWS do
    local name = list[(spellPage - 1) * SPELL_ROWS + i]
    local row = spellRows[i]
    if name then
      local entry = S().lib[name] or { list = {} }
      row.spell = name
      local shown = Display(name)
      row.name:SetText((name == current and E and E:IsShown()) and ("|cff00ff00" .. shown .. "|r") or shown)
      if Editable() then row.del:Show() else row.del:Hide() end
      local fs, seen = {}, {}
      for _, e in ipairs(entry.list) do
        local f = e.freq or entry.freq or 20
        if not seen[f] then seen[f] = true; fs[#fs + 1] = (f == "combat" and L["1 par combat"] or (L["1 sur "] .. f)) end
      end
      row.info:SetText(#entry.list .. L[" emote(s)"] .. (#fs > 0 and (" · " .. table.concat(fs, ", ")) or ""))
      row:Show()
    else
      row:Hide()
    end
  end
  M.pageText:SetText(#list == 0 and (curTab == "jouets" and L["Aucun jouet. Ajoutes-en un en bas."] or L["Aucune attaque. Ajoutes-en une en bas."])
    or (spellPage .. " / " .. pages))
  -- La zone d'ajout n'existe que dans les onglets Attaques et Jouets
  for _, w in ipairs(M.addWidgets) do if Editable() then w:Show() else w:Hide() end end
  M.addLabel:SetText(curTab == "jouets"
    and L["Ajouter un jouet ou un objet (écris son nom, ou glisse-le dans la fenêtre) :"]
    or L["Ajouter une attaque (écris son nom, ou glisse-la dans la fenêtre) :"])
  for tab, b in pairs(M.tabs) do
    b:SetText((tab == curTab and "> " or "") .. b.label .. (tab == curTab and " <" or ""))
  end
end

local function AddSpell(name)
  name = name and name:match("^%s*(.-)%s*$")
  if not name or name == "" then
    Print(L["écris le nom d'une attaque, ou glisse-la depuis ton grimoire."])
    return
  end
  local real = ns.SpellName(name)
  if not real then
    Print("« " .. name .. L[" » introuvable chez ce perso. Ajoutée quand même : vérifie l'orthographe et les accents."])
    real = name
  end
  local lib = S().lib
  lib[real] = lib[real] or { freq = 20, list = {} }
  addBox:SetText("")
  addBox:ClearFocus()
  RefreshSpells()
  OpenEditor(real)
end

-- ---------- Jouets ----------
-- Un jouet (ou un objet utilisable) lance un sort quand on s'en sert : on
-- retrouve ce sort et c'est lui qui déclenche l'emote, comme une attaque.
local function ItemSpell(itemID)
  local name, spellID
  if C_Item and C_Item.GetItemSpell then name, spellID = C_Item.GetItemSpell(itemID)
  elseif GetItemSpell then name, spellID = GetItemSpell(itemID) end
  if spellID and ns.SpellName(spellID) then name = ns.SpellName(spellID) end
  return name
end

local function ItemName(itemID)
  local n
  if C_Item and C_Item.GetItemNameByID then n = C_Item.GetItemNameByID(itemID) end
  if not n and C_ToyBox and C_ToyBox.GetToyInfo then
    local _, toyName = C_ToyBox.GetToyInfo(itemID)
    n = toyName
  end
  if not n and GetItemInfo then n = GetItemInfo(itemID) end
  return n
end

-- Trouve l'objet par son nom : sacs/cache du jeu, puis coffre à jouets
local function FindItemID(name)
  local id
  if C_Item and C_Item.GetItemInfoInstant then id = C_Item.GetItemInfoInstant(name)
  elseif GetItemInfoInstant then id = GetItemInfoInstant(name) end
  if id then return id end
  if C_ToyBox and C_ToyBox.GetNumFilteredToys and C_ToyBox.GetToyFromIndex and C_ToyBox.GetToyInfo then
    local want = ns.NormName(name)
    for i = 1, C_ToyBox.GetNumFilteredToys() do
      local tid = C_ToyBox.GetToyFromIndex(i)
      if tid and tid > 0 then
        local _, tname = C_ToyBox.GetToyInfo(tid)
        if tname and ns.NormName(tname) == want then return tid end
      end
    end
  end
end

local function AddToy(arg)
  local itemID = type(arg) == "number" and arg or nil
  local name = type(arg) == "string" and arg:match("^%s*(.-)%s*$") or nil
  if not itemID and (not name or name == "") then
    Print(L["écris le nom d'un jouet, ou glisse-le depuis ton coffre à jouets ou tes sacs."])
    return
  end
  itemID = itemID or FindItemID(name)
  local toyName = itemID and ItemName(itemID) or name
  local spell = itemID and ItemSpell(itemID)
  if not spell then
    if itemID then
      Print("« " .. tostring(toyName) .. L[" » n'a pas d'effet utilisable : il ne peut rien déclencher."])
      return
    end
    -- Introuvable : on suppose que le sort porte le même nom que le jouet
    Print("« " .. name .. L[" » introuvable dans tes sacs ou ton coffre à jouets. Ajouté quand même : vérifie l'orthographe, ou glisse-le plutôt."])
    spell = name
  end
  local lib = S().lib
  if lib[spell] and not lib[spell].toy then
    Print("« " .. spell .. L[" » est déjà dans l'onglet Attaques."])
    return
  end
  lib[spell] = lib[spell] or { freq = 20, list = {} }
  lib[spell].toy = toyName or spell
  lib[spell].toyID = itemID
  addBox:SetText("")
  addBox:ClearFocus()
  RefreshSpells()
  OpenEditor(spell)
end

-- Glisser-déposer n'importe où dans la fenêtre : un objet va dans Jouets,
-- un sort dans Attaques, peu importe l'onglet ouvert.
function ns.RefreshManager()
  if M and M:IsShown() then RefreshSpells() end
  if E and E:IsShown() then E:Hide() end
end

local function SpellFromCursor()
  local kind, id, book, spellID = GetCursorInfo()
  if kind == "item" or kind == "toy" then
    ClearCursor()
    curTab, spellPage = "jouets", 1
    AddToy(tonumber(id))
    return
  end
  if kind ~= "spell" then return end
  curTab, spellPage = "attaques", 1
  local name = ns.SpellName(spellID)
  if not name and C_SpellBook and C_SpellBook.GetSpellBookItemName then
    name = C_SpellBook.GetSpellBookItemName(id, book)
  elseif not name and GetSpellBookItemName then
    name = GetSpellBookItemName(id, book)
  end
  ClearCursor()
  AddSpell(name)
end

local TestRoll
-- Jet de test : lance les dés de cette attaque, sans limite de temps,
-- et affiche le résultat SEULEMENT chez toi (rien n'est envoyé, pas
-- même à tes connexions, et aucune emote du jeu n'est jouée).
TestRoll = function(spell, n)
  local entry = spell and S().lib[spell]
  local shown = Display(spell)
  if not entry or #entry.list == 0 then Print(shown .. L[" : aucune emote configurée."]) return end
  local hits, counts = 0, {}
  for _ = 1, n do
    local idx = ns.Roll(entry, spell, nil)   -- nil : on ignore "déjà utilisée ce combat"
    if idx then
      hits = hits + 1
      counts[idx] = (counts[idx] or 0) + 1
      if n == 1 then
        Print(L["jet sur "] .. shown .. L[" : |cff00ff00réussi|r → emote "] .. idx .. L[" (aperçu, juste chez toi)"])
        ns.Preview(entry.list[idx])
      end
    elseif n == 1 then
      Print(L["jet sur "] .. shown .. L[" : |cffff4040raté|r"])
    end
  end
  if n > 1 then
    local parts = {}
    for i = 1, #entry.list do parts[#parts + 1] = "#" .. i .. " : " .. (counts[i] or 0) end
    Print(n .. L[" jets sur "] .. shown .. " : " .. hits .. L[" réussi(s) → "] .. table.concat(parts, ", "))
  end
end

local function BuildMain()
  M = Window("TWSManager", 490, 430)
  M:SetPoint("CENTER", -250, 0)
  M.title:SetText(L["TrasherWorldSafe — Gestionnaire d'emotes"])

  M.tabs = {}
  for i, t in ipairs({ { "attaques", L["Attaques"] }, { "jouets", L["Jouets"] }, { "combat", L["Combat"] }, { "general", L["Général"] }, { "macro", "TWSmacro" } }) do
    local b = Btn(M, t[2], 86, 20 + (i - 1) * 90, -38, function()
      curTab = t[1]
      spellPage = 1
      RefreshSpells()
    end)
    b.label = t[2]
    M.tabs[t[1]] = b
  end
  M.spellWidgets = { Label(M, L["Déclencheur"], 24, -66), Label(M, L["Emotes · fréquence"], 150, -66) }

  for i = 1, SPELL_ROWS do
    local row = CreateFrame("Frame", nil, M)
    row:SetSize(450, 24)
    row:SetPoint("TOPLEFT", 20, -82 - (i - 1) * 23)
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetWidth(122)
    row.name:SetJustifyH("LEFT")
    row.info = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    row.info:SetPoint("LEFT", 130, 0)
    row.info:SetWidth(120)
    row.info:SetJustifyH("LEFT")
    Btn(row, L["Jet"], 40, 252, -1, function() TestRoll(row.spell, 1) end)
    Btn(row, "x20", 44, 294, -1, function() TestRoll(row.spell, 20) end)
    Btn(row, L["Configurer"], 80, 340, -1, function() OpenEditor(row.spell) end)
    row.del = Btn(row, "X", 24, 422, -1, function()
      S().lib[row.spell] = nil
      if current == row.spell and E then E:Hide() end
      RefreshSpells()
    end)
    spellRows[i] = row
  end

  local prev = Btn(M, "<", 30, 20, -318, function() spellPage = math.max(1, spellPage - 1) RefreshSpells() end)
  M.pageText = Label(M, "", 60, -323, "GameFontHighlightSmall")
  local nextB = Btn(M, ">", 30, 440, -318, function() spellPage = spellPage + 1 RefreshSpells() end)
  table.insert(M.spellWidgets, prev)
  table.insert(M.spellWidgets, nextB)
  table.insert(M.spellWidgets, M.pageText)

  local addLabel = Label(M, L["Ajouter une attaque (écris son nom, ou glisse-la dans la fenêtre) :"], 24, -348, "GameFontHighlightSmall")
  addBox = EB(M, 250, 18, -364, 60)
  local function AddTyped(text) if curTab == "jouets" then AddToy(text) else AddSpell(text) end end
  addBox:SetScript("OnEnterPressed", function(self) AddTyped(self:GetText()) end)
  addBox:SetScript("OnReceiveDrag", SpellFromCursor)
  addBox:SetScript("OnMouseDown", function() if GetCursorInfo() then SpellFromCursor() end end)
  local addBtn = Btn(M, L["Ajouter"], 90, 290, -363, function() AddTyped(addBox:GetText()) end)
  M.addWidgets = { addLabel, addBox, addBtn }
  M.addLabel = addLabel
  -- Toute la fenêtre accepte le glisser-déposer, pas juste la case
  M:SetScript("OnReceiveDrag", SpellFromCursor)
  M:HookScript("OnMouseUp", function() if GetCursorInfo() then SpellFromCursor() end end)

  Label(M, L["Le rythme, c'est le hasard des fréquences.\nChaque receveur filtre ce qu'il reçoit (Options)."],
    24, -398, "GameFontDisableSmall"):SetWidth(250)
  -- Onglet TWSmacro : les emotes de bouton, dans la même fenêtre
  if ns.BuildMacroPanel then
    M.macroPanel = ns.BuildMacroPanel(M)
    M.macroPanel:Hide()
  end
  Btn(M, "Jukebox", 90, 380, -396, function() ns.OpenJukebox() end)
end

-- ---------- Fenêtre 2 : les emotes d'une attaque ----------
local RefreshEditor

-- Trois boutons de registre (une emote custom n'est jamais Vanilla)
local LEVEL_SHORT = { [0] = "Vanilla", [1] = "Casual", [2] = L["Vulgar W."], [3] = L["Dung Eater"] }
ns.OnRelocalize(function() ns.TrTable(LEVEL_SHORT) end)
local LEVEL_COLOR = { [0] = "ffffff", [1] = "33ff33", [2] = "ffaa00", [3] = "ff3333" }
local function SetLevel(l)
  curLevel = l
  for lvl = 1, 3 do
    local b = lvlBtns[lvl]
    if b then
      if lvl == l then
        b:SetText("|cff" .. LEVEL_COLOR[lvl] .. LEVEL_SHORT[lvl] .. "|r")
        b:LockHighlight()
      else
        b:SetText("|cff666666" .. LEVEL_SHORT[lvl] .. "|r")
        b:UnlockHighlight()
      end
    end
  end
end

local function ShortFreq(f) return f == "combat" and L["1 par combat"] or (L["1 sur "] .. f) end

local DEFAULT_FREQ = 10   -- fréquence d'une nouvelle emote

-- Menu déroulant de fréquence : le bouton affiche le choix actuel
local freqDrop, freqList
local function SetFreq(f)
  curFreq = f or DEFAULT_FREQ
  if freqDrop then freqDrop:SetText(FreqLabel(curFreq)) end
  if freqList then freqList:Hide() end
end

-- Qui voit l'emote custom (et entend le son) : toi seul, tes contacts du
-- groupe, ou tous tes contacts proches (par défaut)
local VIS = { "moi", "groupe", "contacts" }
local VIS_NAMES = { moi = L["Moi seul (rien ne part)"], groupe = L["Visible : contacts du groupe"], contacts = L["Visible : mes contacts"] }
ns.OnRelocalize(function() ns.TrTable(VIS_NAMES) end)
local VIS_SHORT = { moi = "moi", groupe = "groupe", contacts = "contacts" }
local visDrop, visList
local function SetVis(v)
  curVis = VIS_NAMES[v or ""] and v or "contacts"
  if visDrop then visDrop:SetText(VIS_NAMES[curVis]) end
  if visList then visList:Hide() end
end



local function SetSound(id)
  curSound = tonumber(id)
  if not soundBtn then return end
  local snd = curSound and ns.KnownSound and ns.KnownSound(curSound)
  soundBtn:SetText(curSound and (L["Son : "] .. (snd and snd.name or ("#" .. curSound))) or L["Choisir un son (jukebox)"])
end

SetStyle = function(st)
  curStyle = (st == "say" or st == "yell") and st or "emote"
  for k, b in pairs(styleBtns or {}) do
    if k == curStyle then b:SetText("|cff00ff00" .. b.label .. "|r") b:LockHighlight()
    else b:SetText("|cff888888" .. b.label .. "|r") b:UnlockHighlight() end
  end
end

local function ClearForm()
  editIdx = nil
  ebBox:SetText("")
  SetStyle("emote")
  SetSound(nil)
  SetLevel(3)   -- par défaut le plus haut : une emote oubliée reste cachée aux autres
  SetFreq(nil)
  SetVis(nil)
  editTitle:SetText(L["Nouvelle emote"])
end

-- Une seule boîte : une ligne qui commence par « / » = emote du jeu (une
-- seule), toutes les autres lignes = le texte custom (réunies sur une ligne).
-- Le style (emote, parler, crier) vient des boutons, pas du texte.
local function ParseBox()
  local game, texts, err = nil, {}, nil
  for raw in (ebBox:GetText() .. "\n"):gmatch("([^\n]*)\n") do
    local line = raw:match("^%s*(.-)%s*$")
    if line ~= "" then
      local cmd, rest = line:match("^/(%S+)%s*(.*)$")
      if cmd then
        local st = ns.Style("/" .. cmd)
        local lc = cmd:lower()
        if lc == "e" or lc == "me" or lc == "emote" then st = "emote_cmd" end
        if st == "emote_cmd" then
          -- « /e texte » : le style Emote, en privé (jamais un vrai /e public)
          SetStyle("emote")
          if rest ~= "" then texts[#texts + 1] = rest end
        elseif st ~= "emote" then
          -- Ancienne habitude « /crie texte » : devient le style Crier
          SetStyle(st)
          if rest ~= "" then texts[#texts + 1] = rest end
        elseif rest ~= "" then
          err = err or (L["« /"] .. cmd .. " " .. rest .. L[" » : une ligne qui commence par / doit être une emote du jeu seule (ex. /rire). Mets ton texte sur une autre ligne."])
        elseif game then
          err = err or L["une seule emote du jeu par emote (sinon plusieurs emotes publiques partent d'un coup)."]
        elseif not ns.ResolveEmote(cmd) then
          err = err or (L["« /"] .. cmd .. L[" » n'est pas une emote du jeu. Pour parler ou crier, utilise les boutons Parler / Crier."])
        else
          game = cmd:lower()
        end
      else
        texts[#texts + 1] = line
      end
    end
  end
  local text = table.concat(texts, " ")
  if text ~= "" and curStyle ~= "emote" then text = ns.STYLE_PREFIX[curStyle] .. text end
  return text, game or "", err
end

-- Remet une emote enregistrée dans la boîte (style -> boutons)
local function FillBox(e)
  local st, body = ns.Style(e.trash or "")
  SetStyle(st)
  local lines = {}
  if e.emote and e.emote ~= "" then lines[#lines + 1] = "/" .. e.emote:gsub("^/", "") end
  if body and body ~= "" then lines[#lines + 1] = body end
  ebBox:SetText(table.concat(lines, "\n"))
end

local function FormEmote()
  local text, game, err = ParseBox()
  return {
    trash = text,
    emote = game,
    sound = curSound,
    level = curLevel,
    freq = curFreq,
    vis = (curVis ~= "contacts") and curVis or nil,
  }, err
end

local function SaveForm()
  local entry = current and S().lib[current]
  if not entry then return end
  local e, err = FormEmote()
  if err then Print("|cffff3333" .. err .. "|r") return end
  if e.trash == "" and e.emote == "" and not e.sound then
    Print(L["l'emote est vide."])
    return
  end
  if e.emote ~= "" and not ns.ResolveEmote(e.emote) then
    Print(L["|cffff3333emote du jeu inconnue : « "] .. e.emote .. L[" »|r. Tape le nom d'une emote de ton jeu (ex. rire, lick, poulet), sans le /. Pour crier, mets « /crie ton texte » dans le champ Emote custom."])
    return
  end
  if editIdx and entry.list[editIdx] then
    entry.list[editIdx] = e
  else
    table.insert(entry.list, e)
    emotePage = math.ceil(#entry.list / EMOTE_ROWS)
  end
  ClearForm()
  RefreshEditor()
  RefreshSpells()
end

RefreshEditor = function()
  if ns.RefreshEmoteButtons then ns.RefreshEmoteButtons() end
  local entry = current and S().lib[current]
  if not entry then E:Hide() return end
  E.title:SetText(L["Emotes de : |cffffffff"] .. Display(current) .. "|r")

  local list = entry.list
  local pages = math.max(1, math.ceil(#list / EMOTE_ROWS))
  if emotePage > pages then emotePage = pages end
  for i = 1, EMOTE_ROWS do
    local idx = (emotePage - 1) * EMOTE_ROWS + i
    local e, row = list[idx], emoteRows[i]
    if e then
      row.idx = idx
      local hide = ns.Streaming() and (tonumber(e.level) or 3) > 1 and e.trash and e.trash ~= ""
      local txt = (hide and L["|cff888888(caché : mode stream)|r"]) or Short(e.trash, 36) or
        ((e.emote or "") ~= "" and ("/" .. e.emote:lower())) or (e.sound and L["(son seul)"]) or "?"
      if e.sound then txt = txt .. L[" |cff66ccff(son)|r"] end
      local mark = (idx == editIdx) and L["|cff00ff00> |r"] or ""
      local tag = TIERS[math.max(tonumber(e.level) or 3, 1)].short ..
        " · " .. (current == "@bouton" and L["bouton"] or ShortFreq(e.freq or entry.freq or 20)) ..
        ((e.vis and VIS_SHORT[e.vis]) and (" · " .. VIS_SHORT[e.vis]) or "")
      row.text:SetText(mark .. "|cffffd100" .. idx .. ". [" .. tag .. "]|r " .. txt)
      row:Show()
    else
      row:Hide()
    end
  end
  E.listInfo:SetText(#list == 0
    and L["Aucune emote pour cette attaque. Écris-en une en bas."]
    or (#list .. L[" emote(s)   "] .. emotePage .. " / " .. pages))
end

local function BuildEditor()
  E = Window("TWSEmoteEditor", 440, 540)
  E:SetPoint("TOPLEFT", M, "TOPRIGHT", -4, 0)
  E:SetScript("OnHide", function() current = nil RefreshSpells() end)

  E.listInfo = Label(E, "", 22, -50, "GameFontHighlightSmall")
  Label(E, L["Chaque emote a sa propre chance. Si plusieurs réussissent en même temps, la plus rare passe."],
    22, -68, "GameFontDisableSmall")
  for i = 1, EMOTE_ROWS do
    local row = CreateFrame("Frame", nil, E)
    row:SetSize(400, 22)
    row:SetPoint("TOPLEFT", 20, -94 - (i - 1) * 24)
    row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", 2, 0)
    row.text:SetWidth(286)
    row.text:SetJustifyH("LEFT")
    Btn(row, L["Modifier"], 70, 290, 0, function() LoadForEdit(row.idx) end)
    Btn(row, "X", 26, 364, 0, function()
      table.remove(S().lib[current].list, row.idx)
      if editIdx then ClearForm() end
      RefreshEditor()
      RefreshSpells()
    end)
    emoteRows[i] = row
  end
  LoadForEdit = function(idx)
      local e = S().lib[current].list[idx]
      if not e then return end
      if ns.Streaming() and (tonumber(e.level) or 3) > 1 and e.trash and e.trash ~= "" then
        Print(L["mode stream : impossible d'ouvrir une emote au-dessus de Casual Vulgarity (son texte s'afficherait à l'écran)."])
        return
      end
      editIdx = idx
      FillBox(e)
      SetSound(e.sound)
      SetLevel(math.max(tonumber(e.level) or 3, 1))
      SetFreq(e.freq)
      SetVis(e.vis)
      editTitle:SetText(L["Modifier l'emote "] .. idx)
      RefreshEditor()
  end
  Btn(E, "<", 30, 20, -240, function() emotePage = math.max(1, emotePage - 1) RefreshEditor() end)
  Btn(E, ">", 30, 390, -240, function() emotePage = emotePage + 1 RefreshEditor() end)

  -- Formulaire
  editTitle = Label(E, L["Nouvelle emote"], 22, -272, "GameFontNormal")
  Label(E, L["Pour changer une emote existante : clique « Modifier » sur sa ligne."], 60, -246, "GameFontDisableSmall")
  Label(E, L["Texte pour tes contacts TWS. Une ligne « /rire » = emote du jeu, visible par tous :"], 22, -292, "GameFontHighlightSmall")
  -- Boîte sur plusieurs lignes (avec ascenseur si le modèle existe)
  local ok, sf = pcall(CreateFrame, "ScrollFrame", nil, E, "InputScrollFrameTemplate")
  if ok and sf and type(sf.EditBox) == "table" then
    sf:SetSize(384, 40)
    sf:SetPoint("TOPLEFT", 26, -310)
    ebBox = sf.EditBox
    ebBox:SetWidth(370)
    if sf.CharCount then sf.CharCount:Hide() end
  else
    ebBox = EB(E, 390, 18, -306, 230)
  end
  ebBox:SetMultiLine(true)
  ebBox:SetMaxLetters(230)
  ebBox:SetAutoFocus(false)
  ebBox:SetFontObject(ChatFontNormal)
  ebBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

  -- Style du texte custom : comme une emote, comme si ton perso parlait ou criait
  Label(E, L["Style :"], 22, -358, "GameFontHighlightSmall")
  styleBtns = {}
  for i, st in ipairs({ { "emote", L["Emote"] }, { "say", L["Parler"] }, { "yell", L["Crier"] } }) do
    local b = Btn(E, st[2], 76, 70 + (i - 1) * 80, -354, function() SetStyle(st[1]) end)
    b.label = st[2]
    styleBtns[st[1]] = b
  end
  SetStyle("emote")

  local freqLbl = Label(E, L["Fréquence :"], 22, -384, "GameFontHighlightSmall")
  -- Bouton qui ouvre la liste des choix, un sous l'autre
  freqDrop = Btn(E, "", 160, 90, -380, function()
    if visList then visList:Hide() end
    if freqList:IsShown() then freqList:Hide() else freqList:Show() end
  end)
  local arrow = freqDrop:CreateTexture(nil, "OVERLAY")
  arrow:SetSize(16, 16)
  arrow:SetPoint("RIGHT", -6, 0)
  arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
  freqList = CreateFrame("Frame", nil, E, BackdropTemplateMixin and "BackdropTemplate" or nil)
  freqList:SetSize(208, #FREQS * 22 + 12)
  freqList:SetPoint("TOPLEFT", freqDrop, "BOTTOMLEFT", -4, 2)
  freqList:SetFrameStrata("FULLSCREEN_DIALOG")   -- toujours par-dessus le formulaire
  freqList:EnableMouse(true)
  if freqList.SetBackdrop then
    freqList:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
      insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    freqList:SetBackdropColor(0, 0, 0, 0.95)
  end
  freqList:Hide()
  for i, v in ipairs(FREQS) do
    local b = Btn(freqList, FreqLabel(v), 196, 6, -6 - (i - 1) * 22, function()
      SetFreq(v)
      -- Emote existante en modification : appliqué tout de suite, à elle seule
      local entry = current and S().lib[current]
      if editIdx and entry and entry.list[editIdx] then
        entry.list[editIdx].freq = curFreq
        RefreshEditor()
      end
    end)
  end
  E:HookScript("OnHide", function() freqList:Hide() end)
  -- Emotes « bouton seulement » : lancées à chaque clic, pas de fréquence
  E.freqWidgets = { freqLbl, freqDrop }

  -- Menu déroulant de visibilité, même principe
  visDrop = Btn(E, "", 172, 254, -380, function()
    freqList:Hide()
    if visList:IsShown() then visList:Hide() else visList:Show() end
  end)
  local varrow = visDrop:CreateTexture(nil, "OVERLAY")
  varrow:SetSize(16, 16)
  varrow:SetPoint("RIGHT", -6, 0)
  varrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
  visList = CreateFrame("Frame", nil, E, BackdropTemplateMixin and "BackdropTemplate" or nil)
  visList:SetSize(208, #VIS * 22 + 12)
  visList:SetPoint("TOPRIGHT", visDrop, "BOTTOMRIGHT", 4, 2)
  visList:SetFrameStrata("FULLSCREEN_DIALOG")
  visList:EnableMouse(true)
  if visList.SetBackdrop then
    visList:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
      insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    visList:SetBackdropColor(0, 0, 0, 0.95)
  end
  visList:Hide()
  for i, v in ipairs(VIS) do
    Btn(visList, VIS_NAMES[v], 196, 6, -6 - (i - 1) * 22, function()
      SetVis(v)
      local entry = current and S().lib[current]
      if editIdx and entry and entry.list[editIdx] then
        entry.list[editIdx].vis = (curVis ~= "contacts") and curVis or nil
        RefreshEditor()
      end
    end)
  end
  E:HookScript("OnHide", function() visList:Hide() end)
  Label(E, L["Registre :"], 22, -412, "GameFontHighlightSmall")
  for lvl = 1, 3 do
    lvlBtns[lvl] = Btn(E, "", 100, 70 + (lvl - 1) * 104, -408, function()
      SetLevel(lvl)
      -- Emote existante en modification : appliqué tout de suite
      local entry = current and S().lib[current]
      if editIdx and entry and entry.list[editIdx] then
        entry.list[editIdx].level = curLevel
        entry.list[editIdx].vis = (curVis ~= "contacts") and curVis or nil
        RefreshEditor()
      end
    end)
  end

  Label(E, L["Son du jeu (entendu par tous les joueurs TWS autour, optionnel) :"], 22, -436, "GameFontHighlightSmall")
  soundBtn = Btn(E, "", 230, 20, -452, function()
    ns.OpenJukebox(function(id)
      SetSound(id)
      local entry = current and S().lib[current]
      if editIdx and entry and entry.list[editIdx] then entry.list[editIdx].sound = id; RefreshEditor() end
    end)
  end)
  Btn(E, L["Aucun son"], 90, 254, -452, function()
    SetSound(nil)
    local entry = current and S().lib[current]
    if editIdx and entry and entry.list[editIdx] then entry.list[editIdx].sound = nil; RefreshEditor() end
  end)
  Btn(E, L["Écouter"], 70, 348, -452, function() if curSound then pcall(PlaySound, curSound, "SFX") end end)

  counter = Label(E, "", 22, -480, "GameFontDisableSmall")
  local function Count()
    local text = ParseBox()
    local links = select(2, text:gsub("{[%w:]+}", ""))
    counter:SetText(#text .. " / 200" .. (links > 0 and (L["  (+~90 par lien d'arme)"]) or "") ..
      L["  ·  %t = cible (PNJ)  ·  {arme} {maingauche} {arme:mod}"])
  end
  ebBox:SetScript("OnTextChanged", Count)

  Btn(E, L["Nouvelle"], 100, 20, -500, ClearForm)
  Btn(E, L["Sauvegarder"], 120, 126, -500, SaveForm)
  Btn(E, L["Tester (aperçu)"], 130, 252, -500, function()
    local e, err = FormEmote()
    if err then Print("|cffff3333" .. err .. "|r") return end
    ns.Preview(e)
  end)
end

OpenEditor = function(spell)
  if not spell then return end
  if spell:sub(1, 1) == "@" then S().lib[spell] = S().lib[spell] or { list = {} } end
  if not S().lib[spell] then return end
  if not E then BuildEditor() end
  current = spell
  emotePage = 1
  local entry = S().lib[spell]
  for _, e in ipairs(entry.list) do e.freq = e.freq or entry.freq or 20 end
  E:Show()
  for _, w in ipairs(E.freqWidgets or {}) do if spell == "@bouton" then w:Hide() else w:Show() end end
  ClearForm()
  if ns.Streaming() then Print(L["|cffff4040mode stream actif|r : les textes au-dessus de Casual Vulgarity sont masqués dans la liste. Elles ne peuvent pas être ouvertes avant la fin du stream."]) end
  RefreshEditor()
  RefreshSpells()
end

function ns.RefreshManager()
  if M and M:IsShown() then RefreshSpells() end
  if E and E:IsShown() then RefreshEditor() end
end

-- Ouvre l'éditeur sur une clé (ex. "@bouton" depuis la fenêtre des boutons)
function ns.OpenEmoteEditor(key, e)
  if not M then BuildMain() end
  if not M:IsShown() then M:Show() end
  OpenEditor(key)
  -- Ouvrir directement une emote précise (bouton « Modifier » de TWSmacro)
  if e and current then
    for i, x in ipairs(S().lib[current].list) do
      if x == e then
        emotePage = math.ceil(i / EMOTE_ROWS)
        LoadForEdit(i)
        break
      end
    end
  end
end

-- Ouvre la fenêtre principale directement sur un onglet (ex. "macro")
function ns.OpenManagerTab(tab)
  if not M then BuildMain() end
  curTab, spellPage = tab, 1
  M:Show()
  RefreshSpells()
end

function ns.OpenManager()
  if not M then BuildMain() end
  M:Show()
  RefreshSpells()
end
