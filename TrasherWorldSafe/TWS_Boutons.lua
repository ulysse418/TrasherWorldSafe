-- TrasherWorldSafe : créateur de boutons de son
-- Fabrique une vraie macro du jeu (« /tw jouer ... ») avec le nom et l'icône
-- de ton choix, puis te la met dans la main : tu n'as qu'à la déposer sur ta barre.
-- Limites de Blizzard : pas en combat, et l'addon ne peut pas la poser lui-même.

local ADDON, ns = ...
local L = ns.L
local S, Print = ns.S, ns.Print

local COLS, LINES = 10, 5
local PER_PAGE = COLS * LINES
local DEFAULT_ICON = 134400      -- point d'interrogation

-- ---------- Toutes les icônes du jeu (celles de l'éditeur de macros) ----------
local allIcons
local function AllIcons()
  if allIcons then return allIcons end
  allIcons = {}
  local seen = {}
  local function add(list)
    for _, icon in ipairs(list) do
      if icon and not seen[icon] then seen[icon] = true; allIcons[#allIcons + 1] = icon end
    end
  end
  for _, fn in ipairs({ "GetMacroIcons", "GetMacroItemIcons" }) do
    if _G[fn] then
      local t = {}
      local ok = pcall(_G[fn], t)
      if ok then add(t) end
    end
  end
  if #allIcons == 0 then allIcons = { DEFAULT_ICON } end
  return allIcons
end

-- ---------- Index nom -> icône (pour la loupe) ----------
-- Les icônes n'ont pas de nom : on passe par les sorts et les objets.
-- Construit une seule fois, en arrière-plan, sans geler le jeu.
local index, indexing, indexDone = {}, false, false
local SPELL_MAX = 60000
local onIndexProgress

local function AddEntry(name, icon, kind)
  if not name or not icon or (ns.Secret and (ns.Secret(name) or ns.Secret(icon))) then return end
  index[#index + 1] = { name = name, norm = ns.NormName(name), icon = icon, kind = kind }
end

local function SpellNameIcon(id)
  if C_Spell and C_Spell.GetSpellInfo then
    local ok, info = pcall(C_Spell.GetSpellInfo, id)
    if ok and type(info) == "table" then return info.name, info.iconID end
  end
  if GetSpellInfo then
    local ok, name, _, icon = pcall(GetSpellInfo, id)
    if ok then return name, icon end
  end
end

local function ItemNameIcon(link)
  if C_Item and C_Item.GetItemInfo then
    local ok, name, _, _, _, _, _, _, _, _, icon = pcall(C_Item.GetItemInfo, link)
    if ok and name then return name, icon end
  end
  if GetItemInfo then
    local ok, name, _, _, _, _, _, _, _, _, icon = pcall(GetItemInfo, link)
    if ok then return name, icon end
  end
end

local function IndexItems()
  -- Objets connus : sacs et équipement
  local getSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  local getLink = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
  if getSlots and getLink then
    for bag = 0, 4 do
      for slot = 1, (getSlots(bag) or 0) do
        local link = getLink(bag, slot)
        if link then AddEntry(ItemNameIcon(link)) end
      end
    end
  end
  for slot = 1, 19 do
    local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
    if link then AddEntry(ItemNameIcon(link)) end
  end
end

local function BuildIndex()
  if indexing or indexDone then return end
  indexing = true
  local seenName = {}
  IndexItems()
  local id = 1
  local ticker
  ticker = C_Timer.NewTicker(0, function()
    local stop = math.min(id + 1500, SPELL_MAX)
    for i = id, stop do
      local name, icon = SpellNameIcon(i)
      if name and icon and not seenName[name .. icon] then
        seenName[name .. icon] = true
        AddEntry(name, icon, "sort")
      end
    end
    id = stop + 1
    if onIndexProgress then onIndexProgress(id / SPELL_MAX) end
    if id > SPELL_MAX then
      ticker:Cancel()
      indexing, indexDone = false, true
      if onIndexProgress then onIndexProgress(1) end
    end
  end)
end

local function Search(query)
  local q = ns.NormName(query or "")
  if q == "" then return AllIcons() end
  local res, seen = {}, {}
  -- Nom exact d'un sort que tu connais (même les sorts propres à Forever)
  local _, exact = SpellNameIcon(query)
  if exact and not (ns.Secret and ns.Secret(exact)) then seen[exact] = true; res[1] = exact end
  for _, e in ipairs(index) do
    if e.norm:find(q, 1, true) and not seen[e.icon] then
      seen[e.icon] = true
      res[#res + 1] = e.icon
    end
  end
  return res
end

-- ---------- Fenêtre ----------
local B, grid = nil, {}
local page, results, chosenIcon = 1, nil, nil
local current = {}          -- { body = "/tw jouer 416", name = "..." }
local ebName, ebSearch, preview, status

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
  e:SetMaxLetters(max or 60)
  e:SetScript("OnEscapePressed", e.ClearFocus)
  e:SetScript("OnEnterPressed", e.ClearFocus)
  return e
end

local function Label(parent, text, x, y, font)
  local l = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlightSmall")
  l:SetPoint("TOPLEFT", x, y)
  l:SetJustifyH("LEFT")
  l:SetText(text)
  return l
end

local function RefreshGrid()
  results = results or AllIcons()
  local pages = math.max(1, math.ceil(#results / PER_PAGE))
  if page > pages then page = pages end
  for i = 1, PER_PAGE do
    local icon, b = results[(page - 1) * PER_PAGE + i], grid[i]
    if icon then
      b.icon = icon
      b.tex:SetTexture(icon)
      if icon == chosenIcon then b:LockHighlight() else b:UnlockHighlight() end
      b:Show()
    else
      b:Hide()
    end
  end
  B.pageText:SetText(#results == 0 and L["Aucune icône trouvée."] or (page .. " / " .. pages .. "  ·  " .. #results .. L[" icône(s)"]))
  preview:SetTexture(chosenIcon or DEFAULT_ICON)
end

local function DoSearch()
  local q = ebSearch:GetText()
  if q ~= "" and not indexDone then
    BuildIndex()
    status:SetText(L["|cffffd100Préparation de la recherche (une seule fois)…|r"])
  end
  results = Search(q)
  page = 1
  RefreshGrid()
end

local function CreateButton()
  if InCombatLockdown() then Print(L["impossible de créer une macro en combat. Réessaie après le combat."]) return end
  local name = ebName:GetText():match("^%s*(.-)%s*$")
  if name == "" then Print(L["donne un nom à ton bouton."]) return end
  name = name:sub(1, 16)
  local body = current.body   -- pas de #showtooltip : il pourrait remplacer ton icône
  local icon = chosenIcon or DEFAULT_ICON
  local existing = GetMacroIndexByName and GetMacroIndexByName(name) or 0
  local ok, err
  if existing and existing > 0 then
    ok, err = pcall(EditMacro, existing, name, icon, body)
  else
    local numGeneral = GetNumMacros and select(1, GetNumMacros()) or 0
    local max = MAX_ACCOUNT_MACROS or 120
    if numGeneral >= max then
      Print(L["tu as déjà "] .. numGeneral .. L[" macros générales (maximum "] .. max .. L["). Supprimes-en une d'abord."])
      return
    end
    ok, err = pcall(CreateMacro, name, icon, body, false)
  end
  if not ok then Print(L["le jeu a refusé de créer la macro : "] .. tostring(err)) return end
  B:Hide()
  if PickupMacro then pcall(PickupMacro, name) end
  Print(L["bouton « "] .. name .. L[" » créé"] .. (existing and existing > 0 and L[" (mis à jour)"] or "") ..
    L[" : il est dans ta main, dépose-le sur ta barre. Il est aussi dans tes macros (/macro)."])
end

local function Build()
  B = CreateFrame("Frame", "TWSButtonMaker", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  B:SetSize(470, 440)
  B:SetPoint("CENTER", 0, 40)
  B:SetFrameStrata("DIALOG")
  ns.Toplevel(B)
  B:SetMovable(true)
  B:EnableMouse(true)
  B:RegisterForDrag("LeftButton")
  B:SetScript("OnDragStart", B.StartMoving)
  B:SetScript("OnDragStop", B.StopMovingOrSizing)
  ns.Backdrop(B)
  local close = CreateFrame("Button", nil, B, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -6, -6)
  B.title = B:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  B.title:SetPoint("TOP", 0, -18)

  -- Aperçu + nom
  local pv = CreateFrame("Frame", nil, B)
  pv:SetSize(40, 40)
  pv:SetPoint("TOPLEFT", 24, -42)
  preview = pv:CreateTexture(nil, "ARTWORK")
  preview:SetAllPoints()
  Label(B, L["Nom du bouton (16 caractères max) :"], 76, -44)
  ebName = EB(B, 200, 70, -60, 16)
  B.cmd = Label(B, "", 290, -64, "GameFontDisableSmall")

  -- Loupe
  Label(B, L["Recherche (nom d'un sort ou d'un objet que tu as) :"], 24, -96)
  ebSearch = EB(B, 260, 18, -112, 40)
  ebSearch:SetScript("OnEnterPressed", function(self) self:ClearFocus() DoSearch() end)
  Btn(B, L["Chercher"], 80, 292, -111, DoSearch)
  Btn(B, L["Tout"], 60, 376, -111, function() ebSearch:SetText("") results = AllIcons() page = 1 RefreshGrid() end)
  status = Label(B, "", 24, -136, "GameFontDisableSmall")

  -- Grille d'icônes
  for i = 1, PER_PAGE do
    local b = CreateFrame("Button", nil, B)
    b:SetSize(36, 36)
    local col, line = (i - 1) % COLS, math.floor((i - 1) / COLS)
    b:SetPoint("TOPLEFT", 24 + col * 42, -152 - line * 42)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetAllPoints()
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnClick", function(self) chosenIcon = self.icon RefreshGrid() end)
    grid[i] = b
  end
  Btn(B, "<", 30, 24, -368, function() page = math.max(1, page - 1) RefreshGrid() end)
  B.pageText = Label(B, "", 64, -373)
  Btn(B, ">", 30, 412, -368, function() page = page + 1 RefreshGrid() end)

  Btn(B, L["Créer le bouton et le prendre en main"], 260, 104, -402, CreateButton)

  onIndexProgress = function(p)
    if not B:IsShown() then return end
    if p >= 1 then
      status:SetText(L["|cff33ff33Recherche prête.|r"])
      if ebSearch:GetText() ~= "" then results = Search(ebSearch:GetText()) page = 1 RefreshGrid() end
    else
      status:SetText(L["|cffffd100Préparation de la recherche… "] .. math.floor(p * 100) .. " %|r")
    end
  end
end

-- body : la commande de la macro (ex. "/tw jouer 416") ; name : nom proposé
function ns.OpenButtonMaker(body, name)
  if not B then Build() end
  current = { body = body, name = name }
  B.title:SetText(L["Créer un bouton : "] .. (name or body))
  B.cmd:SetText(body)
  ebName:SetText((name or L["TWS son"]):sub(1, 16))
  ebSearch:SetText("")
  results, page, chosenIcon = AllIcons(), 1, nil
  status:SetText(indexDone and "" or L["La recherche se prépare la première fois (quelques secondes)."])
  B:Show()
  RefreshGrid()
end
