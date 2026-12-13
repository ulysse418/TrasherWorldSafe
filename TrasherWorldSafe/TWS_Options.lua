-- TrasherWorldSafe : page dans les options du jeu
-- Échap > Options > onglet AddOns > TrasherWorldSafe
-- Raccourcis vers les fenêtres de l'addon et les réglages on/off.

local ADDON, ns = ...
local L = ns.L

local function Cmd(c) if SlashCmdList and SlashCmdList.TRASHERWS then SlashCmdList.TRASHERWS(c) end end

-- Ferme la fenêtre des options avant d'ouvrir une fenêtre TWS (hors combat)
local function CloseOptions()
  if InCombatLockdown and InCombatLockdown() then return end
  if SettingsPanel and SettingsPanel:IsShown() then pcall(HideUIPanel, SettingsPanel) end
  if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then pcall(HideUIPanel, InterfaceOptionsFrame) end
end

local panel = CreateFrame("Frame", "TWSOptionsPanel")
panel.name = "TrasherWorldSafe"

local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -16)
title:SetText("TrasherWorldSafe")

local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
sub:SetWidth(560)
sub:SetJustifyH("LEFT")
sub:SetText(L["Emotes custom entre contacts TWS consentants, sons du jukebox et emotes du jeu. Toutes les commandes : /tw"])

-- Boutons d'ouverture
local function Button(text, x, y, cmd)
  local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  b:SetSize(180, 24)
  b:SetPoint("TOPLEFT", x, y)
  b:SetText(text)
  b:SetScript("OnClick", function() CloseOptions() Cmd(cmd) end)
  return b
end

local section1 = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
section1:SetPoint("TOPLEFT", 16, -70)
section1:SetText(L["Ouvrir"])
Button(L["Gestionnaire d'emotes"], 16, -92, "emotes")
Button("Jukebox", 206, -92, "jukebox")
Button(L["Registre de langue"], 396, -92, "registre")
Button(L["Questionnaire"], 16, -122, "questionnaire")
Button(L["Contrat"], 206, -122, "contrat")
Button(L["Mes contacts TWS"], 396, -122, "contacts")

-- Cases à cocher : lisent l'état actuel, et passent par les commandes /tw
local checks = {}
local function Check(label, y, isOn, onCmd, offCmd)
  local c = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  c:SetPoint("TOPLEFT", 16, y)
  local t = (type(rawget(c, "Text")) == "table" and c.Text) or (type(rawget(c, "text")) == "table" and c.text)
  if not t then
    t = c:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    t:SetPoint("LEFT", c, "RIGHT", 4, 0)
  end
  t:SetText(label)
  c:SetScript("OnClick", function(self)
    Cmd(self:GetChecked() and onCmd or offCmd)
    self:SetChecked(isOn())
  end)
  c.isOn = isOn
  checks[#checks + 1] = c
  return c
end

local function S() return TWS_Settings or {} end
local section2 = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
section2:SetPoint("TOPLEFT", 16, -164)
section2:SetText(L["Réglages"])
Check(L["Sons TWS activés"], -184, function() return not S().soundOff end, L["son on"], L["son off"])
Check(L["Bulles au-dessus des têtes"], -212, function() return not S().noBubbles end, L["bulles on"], L["bulles off"])
Check(L["Bannière de palier du jukebox"], -240, function() return not S().noBanner end, L["banniere on"], L["banniere off"])
Check(L["Mode stream (plafonné à Casual Vulgarity)"], -268, function() return S().stream and true or false end, "stream", "stream")
Check(L["Mode débogage (messages de test)"], -296, function() return S().debug and true or false end, "debug", "debug")

local reset = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
reset:SetPoint("TOPLEFT", 16, -336)
reset:SetWidth(560)
reset:SetJustifyH("LEFT")
reset:SetText(L["Réinitialiser : /tw reset (contrat, emotes de ce perso, jukebox, ou tout l'addon)."])

panel:SetScript("OnShow", function()
  for _, c in ipairs(checks) do c:SetChecked(c.isOn()) end
end)

-- Enregistrement dans les options du jeu (nouvelle ou ancienne interface)
if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
  local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, panel, "TrasherWorldSafe")
  if ok and cat then
    pcall(Settings.RegisterAddOnCategory, cat)
    ns.optionsCategory = cat
  end
elseif InterfaceOptions_AddCategory then
  pcall(InterfaceOptions_AddCategory, panel)
end

function ns.OpenOptions()
  if ns.optionsCategory and Settings and Settings.OpenToCategory then
    local id = ns.optionsCategory.GetID and ns.optionsCategory:GetID() or ns.optionsCategory.ID
    if pcall(Settings.OpenToCategory, id) then return end
  end
  if InterfaceOptionsFrame_OpenToCategory then pcall(InterfaceOptionsFrame_OpenToCategory, panel) return end
  print(L["|cffff8800TrasherWorldSafe|r : ouvre Échap > Options > AddOns > TrasherWorldSafe."])
end
