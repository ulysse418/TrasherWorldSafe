-- TrasherWorldSafe : boutons d'emote (macros)
-- Comme les boutons du jukebox : on choisit une emote de son grimoire dans
-- le tableau (ou par recherche), et on en fait un bouton de macro.
-- La macro lance l'emote du jeu elle-même (/rire...) : c'est un vrai clic du
-- joueur, donc elle passe même en combat, contrairement à une emote lancée
-- par l'addon. Puis « /tw emote <id> » envoie le texte custom et le son.

local ADDON, ns = ...
local L = ns.L

local ROWS = 9
local W, rows, page, filter = nil, {}, 1, ""

local function S() return TWS_Settings or {} end

local function Btn(parent, text, w, x, y, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, 22)
  b:SetPoint("TOPLEFT", x, y)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

-- Identifiant stable d'une emote (survit aux réorganisations de la liste)
local function Uid(e)
  if not e.uid then
    e.uid = string.format("%x%04x", time(), math.random(0, 65535))
  end
  return e.uid
end

local function KeyLabel(key)
  return (ns.EventLabel and ns.EventLabel(key)) or key
end

function ns.FindEmoteByUid(uid)
  uid = tostring(uid):lower()
  for key, entry in pairs(S().lib or {}) do
    for _, e in ipairs(entry.list or {}) do
      if e.uid == uid then return e, KeyLabel(key) end
    end
  end
end

local function Plain(t)
  return (t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
end

-- Seulement les emotes « Bouton seulement » : celles liées à une attaque ou
-- à un événement restent des réactions, pas des boutons
local BUTTON_KEY = "@bouton"
local function Collect()
  local out, want = {}, filter:lower()
  local entry = (S().lib or {})[BUTTON_KEY]
  for _, e in ipairs(entry and entry.list or {}) do
    local hay = ((e.trash or "") .. " " .. (e.emote or "")):lower()
    if want == "" or hay:find(want, 1, true) then
      out[#out + 1] = { e = e, label = KeyLabel(BUTTON_KEY) }
    end
  end
  table.sort(out, function(a, b) return (a.e.trash or a.e.emote or "") < (b.e.trash or b.e.emote or "") end)
  return out
end

local function Describe(e)
  local parts = {}
  if e.trash and e.trash ~= "" then parts[#parts + 1] = Plain(e.trash) end
  if e.emote and e.emote ~= "" then parts[#parts + 1] = "|cff88ccff/" .. e.emote:gsub("^/", "") .. "|r" end
  if tonumber(e.sound) then parts[#parts + 1] = "|cffffd100♪|r" end
  local d = table.concat(parts, "  ")
  if #d > 40 then d = d:sub(1, 37) .. "..." end
  return d ~= "" and d or "|cff666666" .. L["(vide)"] .. "|r"
end

-- Le bouton de macro déjà créé pour cette emote (nom et icône), retrouvé par
-- son contenu « /tw emote <id> » : suit les renommages faits dans /macro
local function FindMacro(e)
  if not e.uid or not GetMacroInfo then return end
  local want = "/tw emote " .. e.uid
  local total = (MAX_ACCOUNT_MACROS or 120) + (MAX_CHARACTER_MACROS or 18)
  for i = 1, total do
    local name, icon, body = GetMacroInfo(i)
    if name and body and body:find(want, 1, true) then return i, name, icon end
  end
end

local function MakeButton(e, label)
  local lines = {}
  -- L'emote du jeu dans la macro (sauf en « Moi seul » : rien de public)
  if e.emote and e.emote ~= "" and e.vis ~= "moi" then
    lines[#lines + 1] = "/" .. e.emote:gsub("^/", "")
  end
  lines[#lines + 1] = "/tw emote " .. Uid(e)
  local name = Plain(e.trash ~= "" and e.trash or e.emote or label)
  if ns.OpenButtonMaker then ns.OpenButtonMaker(table.concat(lines, "\n"), name ~= "" and name or "TWS emote") end
end

local Refresh

-- Supprimer une emote de bouton : l'emote, et son bouton de macro s'il existe
-- (sinon le bouton resterait sur la barre et dirait « emote introuvable »)
StaticPopupDialogs["TWS_DELETE_BUTTON_EMOTE"] = {
  text = L["Veux-tu supprimer cette emote « %s » ?"],
  button1 = L["Supprimer"], button2 = L["Annuler"],
  OnAccept = function(_, e)
    if InCombatLockdown() then
      print(L["|cffff8800TrasherWorldSafe|r : "] .. L["impossible en combat (Blizzard bloque la suppression des macros)."])
      return
    end
    local idx = FindMacro(e)
    if idx and DeleteMacro then pcall(DeleteMacro, idx) end
    local entry = (S().lib or {})[BUTTON_KEY]
    for i, x in ipairs(entry and entry.list or {}) do
      if x == e then table.remove(entry.list, i) break end
    end
    if ns.RefreshManager then ns.RefreshManager() end
    Refresh()
  end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
ns.OnRelocalize(function()
  ns.TrTable(StaticPopupDialogs.TWS_DELETE_BUTTON_EMOTE, { text = true, button1 = true, button2 = true })
end)

Refresh = function()
  if not W then return end
  local list = Collect()
  local pages = math.max(1, math.ceil(#list / ROWS))
  page = math.min(math.max(page, 1), pages)
  for i = 1, ROWS do
    local r, it = rows[i], list[(page - 1) * ROWS + i]
    if it then
      r.it = it
      local idx, mname, micon = FindMacro(it.e)
      r.macro = idx
      if idx then
        r.icon:SetTexture(micon)
        r.icon:SetDesaturated(false)
        r.name:SetText("|cffffd100" .. mname .. "|r")
      else
        r.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        r.icon:SetDesaturated(true)
        r.name:SetText("|cff666666" .. L["pas de bouton"] .. "|r")
      end
      r.text:SetText(Describe(it.e))
      r:Show()
    else
      r.it = nil
      r:Hide()
    end
  end
  W.pageText:SetText(page .. " / " .. pages)
  W.empty:SetShown(#list == 0)
end
ns.RefreshEmoteButtons = Refresh

-- Panneau de l'onglet « TWSmacro » de la fenêtre principale (450 x 340)
function ns.BuildMacroPanel(parent)
  W = CreateFrame("Frame", nil, parent)
  W:SetSize(450, 350)
  W:SetPoint("TOPLEFT", 20, -62)

  local info = W:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  info:SetPoint("TOPLEFT", 4, -2)
  info:SetWidth(440)
  info:SetJustifyH("LEFT")
  info:SetText(L["Tes emotes de bouton : elles partent à chaque clic, sans fréquence. L'emote du jeu part avec la macro, même en combat."])

  local lbl = W:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  lbl:SetPoint("TOPLEFT", 4, -30)
  lbl:SetText(L["Rechercher :"])
  local eb = CreateFrame("EditBox", nil, W, "InputBoxTemplate")
  eb:SetSize(200, 20)
  eb:SetPoint("TOPLEFT", 84, -26)
  eb:SetAutoFocus(false)
  eb:SetScript("OnTextChanged", function(self) filter = self:GetText() or "" page = 1 Refresh() end)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  W.search = eb

  for i = 1, ROWS do
    local r = CreateFrame("Frame", nil, W)
    r:SetSize(450, 22)
    r:SetPoint("TOPLEFT", 0, -50 - (i - 1) * 23)
    -- Icône du bouton : clic = le prendre en main pour le poser sur une barre
    r.iconBtn = CreateFrame("Button", nil, r)
    r.iconBtn:SetSize(20, 20)
    r.iconBtn:SetPoint("LEFT", 2, 0)
    r.icon = r.iconBtn:CreateTexture(nil, "ARTWORK")
    r.icon:SetAllPoints()
    r.iconBtn:SetScript("OnClick", function()
      if r.macro and PickupMacro and not InCombatLockdown() then PickupMacro(r.macro) end
    end)
    r.iconBtn:SetScript("OnEnter", function(self)
      if not r.macro then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(L["Clique pour prendre le bouton et le poser sur une barre."], 1, 1, 1, true)
      GameTooltip:Show()
    end)
    r.iconBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.name = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", 26, 0)
    r.name:SetWidth(92)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.text = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT", 122, 0)
    r.text:SetWidth(150)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    Btn(r, L["Modifier"], 62, 274, -1, function()
      if not r.it then return end
      if ns.OpenEmoteEditor then ns.OpenEmoteEditor(BUTTON_KEY, r.it.e) end
    end)
    Btn(r, L["Bouton"], 60, 338, -1, function() if r.it then MakeButton(r.it.e, r.it.label) end end)
    Btn(r, "X", 24, 400, -1, function()
      if not r.it then return end
      local _, mname = FindMacro(r.it.e)
      local shown = mname or Plain(r.it.e.trash ~= "" and r.it.e.trash or r.it.e.emote or "?")
      if #shown > 40 then shown = shown:sub(1, 37) .. "..." end
      StaticPopup_Show("TWS_DELETE_BUTTON_EMOTE", shown, nil, r.it.e)
    end)
    rows[i] = r
  end
  W.empty = W:CreateFontString(nil, "ARTWORK", "GameFontDisable")
  W.empty:SetPoint("TOPLEFT", 4, -80)
  W.empty:SetWidth(440)
  W.empty:SetText(L["Aucune emote de bouton pour l'instant : clique « Nouvelle emote »."])

  Btn(W, "<", 30, 0, -256, function() page = page - 1 Refresh() end)
  W.pageText = W:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  W.pageText:SetPoint("TOPLEFT", 40, -261)
  Btn(W, ">", 30, 420, -256, function() page = page + 1 Refresh() end)
  Btn(W, L["Nouvelle emote"], 160, 0, -300, function()
    if ns.OpenEmoteEditor then ns.OpenEmoteEditor(BUTTON_KEY) end
  end)
  W:SetScript("OnShow", Refresh)
  return W
end

-- /tw boutons, le bouton des Options... : la fenêtre principale, onglet TWSmacro
function ns.OpenEmoteButtons()
  if ns.OpenManagerTab then ns.OpenManagerTab("macro") end
end

-- Un bouton créé, renommé ou supprimé dans /macro : la liste suit
local ev = CreateFrame("Frame")
ev:RegisterEvent("UPDATE_MACROS")
ev:SetScript("OnEvent", function() if W and W:IsVisible() then Refresh() end end)
