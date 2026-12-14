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

local logo = panel:CreateTexture(nil, "ARTWORK")
logo:SetSize(48, 48)
logo:SetPoint("TOPLEFT", 16, -10)
logo:SetTexture("Interface\\AddOns\\TrasherWorldSafe\\Media\\TWS_Logo")

local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -6)
title:SetText("TrasherWorldSafe")

local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
sub:SetWidth(500)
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
Button(L["Boutons d'emote"], 16, -152, "boutons")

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
section2:SetPoint("TOPLEFT", 16, -194)
section2:SetText(L["Réglages"])
Check(L["Sons TWS activés"], -214, function() return not S().soundOff end, L["son on"], L["son off"])
Check(L["Bulles au-dessus des têtes"], -242, function() return not S().noBubbles end, L["bulles on"], L["bulles off"])
Check(L["Bannière de palier du jukebox"], -270, function() return not S().noBanner end, L["banniere on"], L["banniere off"])
Check(L["Mode stream (plafonné à Casual Vulgarity)"], -298, function() return S().stream and true or false end, "stream", "stream")
Check(L["Limiter les sons des joueurs hors contacts TWS (1 aux 60 s par joueur)"], -326, function() return S().rxLimit ~= false end, "limite on", "limite off")
Check(L["Anti-spam : 1 emote custom aux 20 s par joueur"], -354, function() return S().rxAntiSpam and true or false end, "antispam on", "antispam off")
Check(L["Sourdine automatique en cas d'abus (plus de 12 emotes en 30 s)"], -382, function() return not S().noAutoMute end, "automute on", "automute off")
Check(L["Bouton autour de la minicarte"], -410, function() return not S().hideMinimap end, "minimap on", "minimap off")
Check(L["Mode débogage (messages de test)"], -438, function() return S().debug and true or false end, "debug", "debug")

-- Langue de l'interface (pour les captures d'écran), recharge l'interface
local langBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
langBtn:SetSize(220, 24)
langBtn:SetPoint("TOPLEFT", 16, -506)
local function LangText()
  return ns.IsFr() and "Switch to English (reload)" or "Passer en français (recharge)"
end
langBtn:SetScript("OnClick", function() Cmd(ns.IsFr() and "langue en" or "langue fr") end)
langBtn:SetText(LangText())
ns.OnRelocalize(function()
  ns.TrFrame(panel)
  langBtn:SetText(LangText())
end)

local reset = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
reset:SetPoint("TOPLEFT", 16, -478)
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
