-- TrasherWorldSafe : bouton autour de la minicarte
-- Clic gauche : emotes · Clic droit : jukebox · Maj+clic : contacts
-- Glisser pour le déplacer autour de la carte. /tw minimap on|off

local ADDON, ns = ...
local L = ns.L

local function S() return TWS_Settings or {} end

local btn = CreateFrame("Button", "TWSMinimapButton", Minimap)
btn:SetSize(31, 31)
btn:SetFrameStrata("MEDIUM")
btn:SetFrameLevel(8)
btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
btn:RegisterForDrag("LeftButton")
btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

-- Même habillage que les boutons de minicarte de Blizzard
local bg = btn:CreateTexture(nil, "BACKGROUND")
bg:SetSize(20, 20)
bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
bg:SetPoint("TOPLEFT", 7, -5)

local icon = btn:CreateTexture(nil, "ARTWORK")
icon:SetSize(20, 20)
icon:SetTexture("Interface\\AddOns\\TrasherWorldSafe\\Media\\TWS_Logo")
icon:SetPoint("TOPLEFT", 7, -6)

local border = btn:CreateTexture(nil, "OVERLAY")
border:SetSize(53, 53)
border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
border:SetPoint("TOPLEFT")

-- Position sur le bord de la carte (angle en degrés, gardé dans la sauvegarde)
local function Place()
  local a = math.rad(S().minimapAngle or 200)
  local r = ((Minimap:GetWidth() or 140) / 2) + 5
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function Follow()
  local mx, my = Minimap:GetCenter()
  if not mx then return end
  local cx, cy = GetCursorPosition()
  local scale = Minimap:GetEffectiveScale()
  cx, cy = cx / scale, cy / scale
  if TWS_Settings then
    TWS_Settings.minimapAngle = math.deg(math.atan2(cy - my, cx - mx)) % 360
  end
  Place()
end

btn:SetScript("OnDragStart", function(self)
  self:LockHighlight()
  self:SetScript("OnUpdate", Follow)
end)
btn:SetScript("OnDragStop", function(self)
  self:SetScript("OnUpdate", nil)
  self:UnlockHighlight()
end)

btn:SetScript("OnClick", function(_, button)
  if button == "RightButton" then
    if ns.OpenJukebox then ns.OpenJukebox() end
  elseif IsShiftKeyDown() then
    if ns.OpenContacts then ns.OpenContacts() end
  else
    if ns.OpenManager then ns.OpenManager() end
  end
end)

btn:SetScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_LEFT")
  GameTooltip:AddLine("TrasherWorldSafe")
  GameTooltip:AddLine(L["Clic gauche : emotes"], 1, 1, 1)
  GameTooltip:AddLine(L["Clic droit : jukebox"], 1, 1, 1)
  GameTooltip:AddLine(L["Maj+clic : contacts"], 1, 1, 1)
  GameTooltip:AddLine(L["Glisser : déplacer"], 0.7, 0.7, 0.7)
  GameTooltip:Show()
end)
btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

function ns.RefreshMinimap()
  if S().hideMinimap then btn:Hide() else Place() btn:Show() end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() ns.RefreshMinimap() end)
