-- TrasherWorldSafe : bulles au-dessus de la tête pour les emotes custom
-- « /crie ... » et « /dire ... » font apparaître une bulle, comme une vraie
-- bulle de chat, mais SEULEMENT chez les joueurs qui voient déjà l'emote
-- (contacts TWS, selon leur registre). Personne d'autre ne la voit.
--
-- Limite du jeu : un addon ne peut pas créer de vraie bulle. On dessine la
-- nôtre et on l'accroche à la PLAQUE DE NOM du joueur. Il faut donc que les
-- plaques de nom des alliés soient affichées (touche par défaut : Maj+V).

local ADDON, ns = ...
local L = ns.L
local S = ns.S

local LIFE = 6          -- secondes à l'écran
local pool = {}

local function GetBubble()
  for _, b in ipairs(pool) do if not b:IsShown() then return b end end
  local b = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  b:SetFrameStrata("HIGH")
  b:SetBackdrop({
    bgFile = "Interface\\Tooltips\\ChatBubble-Background",
    edgeFile = "Interface\\Tooltips\\ChatBubble-Backdrop",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 16, right = 16, top = 16, bottom = 16 },
  })
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  if ChatBubbleFont then b.text:SetFontObject(ChatBubbleFont) end
  b.text:SetPoint("CENTER")
  b.text:SetWidth(220)
  b.text:SetJustifyH("CENTER")
  b:SetScript("OnUpdate", function(self, elapsed)
    self.age = (self.age or 0) + elapsed
    if self.age > LIFE then
      self:SetAlpha(math.max(0, 1 - (self.age - LIFE)))
      if self.age > LIFE + 1 then self:Hide() end
    end
  end)
  pool[#pool + 1] = b
  return b
end

-- Plaque de nom du joueur qui parle (groupe/raid d'abord, puis toutes les plaques visibles)
local function FindPlate(name)
  if not C_NamePlate then return nil end
  local unitPrefix = IsInRaid() and "raid" or "party"
  local count = IsInRaid() and GetNumGroupMembers() or GetNumSubgroupMembers()
  for i = 1, count do
    local u = unitPrefix .. i
    local n = UnitName(u)
    if n and not (ns.Secret and ns.Secret(n)) and n == name then
      local plate = C_NamePlate.GetNamePlateForUnit(u)
      if plate then return plate end
    end
  end
  for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
    local u = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
    if u then
      local n = UnitName(u)
      if n and not (ns.Secret and ns.Secret(n)) and n == name then return plate end
    end
  end
end

local warned = false

-- name : qui parle ; text : le texte (sans « /crie ») ; color : { r, g, b }
function ns.ShowBubble(name, text, color, isMe)
  if S().noBubbles then return end
  local anchor, point, x, y
  if isMe then
    -- Ton propre perso n'a pas de plaque de nom : on place la bulle au-dessus
    -- du centre de l'écran, là où la caméra garde ton personnage.
    anchor, point, x, y = UIParent, "CENTER", 0, 140
  else
    local plate = FindPlate(name)
    if not plate then
      if not warned and ns.Log then
        warned = true
        ns.Log("info", L["bulle de "] .. name .. L[" non affichée : active les plaques de nom alliées (Maj+V) pour voir les bulles TWS."])
      end
      return
    end
    anchor, point, x, y = plate, "BOTTOM", 0, 10
  end
  -- Une seule bulle par personne : la nouvelle remplace l'ancienne
  for _, b in ipairs(pool) do if b:IsShown() and b.owner == name then b:Hide() end end
  local b = GetBubble()
  b.owner = name
  b.text:SetText(text)
  b.text:SetTextColor(color.r, color.g, color.b)
  b:SetSize(math.min(250, (b.text:GetStringWidth() or 150) + 36), (b.text:GetStringHeight() or 14) + 30)
  b:ClearAllPoints()
  if point == "BOTTOM" then b:SetPoint("BOTTOM", anchor, "TOP", x, y)
  else b:SetPoint("CENTER", anchor, "CENTER", x, y) end
  b.age = 0
  b:SetAlpha(1)
  b:Show()
end
