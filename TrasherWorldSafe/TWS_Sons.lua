-- TrasherWorldSafe : jukebox de sons (/tw sons)
-- Les sons viennent du jeu lui-même : pas de fichier audio à installer.
-- Rangés par créature : clique sur une créature pour voir tous ses sons.
--
-- Pour en trouver d'autres : https://www.wowhead.com/sounds
--   cherche (ex. "gnoll"), ouvre le son, et prends le NUMÉRO dans l'adresse :
--   wowhead.com/sound=416/murlocaggro  ->  416
--
-- Sons du jeu = niveau Vanilla : entendus par TOUS les joueurs qui ont TWS
-- autour de toi (groupe, raid, guilde dans ta zone) et qui ont accepté le contrat.
-- Un son ne joue chez quelqu'un que s'il est aussi dans SA liste :
-- personne ne peut te faire jouer un son que tu n'as pas dans ton jukebox.
-- (Futur : des sons hors jeu demanderont un pack installé ET d'être contacts TWS.)

local ADDON, ns = ...
local L = ns.L

-- Types de sons (suffixes des noms Wowhead : aggro, preaggro, attack, wound...)
local A, P, AT, AC, W, WC, D, F, AL, WG = "Aggro", "Pré-aggro", "Attaque", "Attaque critique",
  "Blessure", "Blessure critique", "Mort", "Attente", "Alerte", "Battement d'ailes"

-- Numéros tirés du plan du site de Wowhead. Les cris d'aggro ont été vérifiés
-- dans la base Wowhead de WoW Forever (1.60.1) ; les autres sons de la même
-- créature viennent de la même série de numéros.
ns.CREATURES = {
  -- Humanoïdes
  { name = "Murloc", cat = "Humanoïdes", sounds = { {416, A}, {1109, AL}, {417, AT}, {418, W}, {419, WC}, {420, D}, {414, F .. " 1"}, {415, F .. " 2"} } },
  { name = "Kobold", cat = "Humanoïdes", sounds = { {694, A}, {312, AT}, {315, W}, {316, WC}, {314, D} } },
  { name = "Gnoll", cat = "Humanoïdes", sounds = { {1015, A}, {306, AT}, {307, AC}, {309, W}, {310, WC}, {308, D}, {311, F} } },
  { name = "Ogre", cat = "Humanoïdes", sounds = { {396, A}, {397, AT}, {398, W}, {399, WC}, {400, D}, {395, F} } },
  { name = "Ogre-mage", cat = "Humanoïdes", sounds = { {402, A}, {403, AT}, {404, W}, {405, WC}, {406, D} } },
  { name = "Troll", cat = "Humanoïdes", sounds = { {1034, A}, {1029, AT}, {1030, W}, {1031, WC}, {1032, D}, {1033, F} } },
  { name = "Huran (quilboar)", cat = "Humanoïdes", sounds = { {1181, A}, {1180, P}, {1176, AT}, {1177, W}, {1178, WC}, {1179, D} } },
  { name = "Centaure", cat = "Humanoïdes", sounds = { {1044, A}, {1040, AT}, {1041, W}, {1042, WC}, {1043, D} } },
  { name = "Harpie", cat = "Humanoïdes", sounds = { {584, A}, {580, AT}, {581, W}, {582, WC}, {583, D} } },
  { name = "Satyre", cat = "Humanoïdes", sounds = { {1010, A}, {1006, AT}, {1007, W}, {1008, WC}, {1009, D}, {1011, F} } },
  { name = "Gobelin", cat = "Humanoïdes", sounds = { {1415, A}, {1414, P}, {1409, AT}, {1410, W}, {1411, WC}, {1413, D}, {1416, F} } },
  { name = "Gnome", cat = "Humanoïdes", sounds = { {1039, A}, {1035, AT}, {1036, W}, {1037, WC}, {1038, D} } },
  { name = "Pirate", cat = "Humanoïdes", sounds = { {1300, A}, {1299, P}, {1295, AT}, {1296, W}, {1297, WC}, {1298, D} } },
  { name = "Pirate costaud", cat = "Humanoïdes", sounds = { {1306, A}, {1305, P}, {1301, AT}, {1302, W}, {1304, D} } },
  { name = "Worgen", cat = "Humanoïdes", sounds = { {437, A}, {558, AT}, {439, W}, {440, WC}, {441, D}, {556, F .. " 1"}, {557, F .. " 2"} } },
  { name = "Troglodyte", cat = "Humanoïdes", sounds = { {659, A}, {655, AT}, {656, W}, {657, WC}, {658, D}, {660, F} } },
  -- Bêtes
  { name = "Loup", cat = "Bêtes", sounds = { {390, A}, {1108, AL}, {391, AT}, {392, W}, {393, WC}, {394, D}, {1018, F} } },
  { name = "Ours", cat = "Bêtes", sounds = { {478, A}, {473, AT}, {474, AC}, {476, W}, {477, WC}, {475, D} } },
  { name = "Raptor", cat = "Bêtes", sounds = { {708, A}, {704, AT}, {705, W}, {706, WC}, {707, D} } },
  { name = "Tarentule", cat = "Bêtes", sounds = { {422, A}, {423, AT}, {424, W}, {425, WC}, {426, D}, {421, F} } },
  { name = "Charognard", cat = "Bêtes", sounds = { {447, A}, {442, AT}, {445, W}, {446, WC}, {444, D} } },
  { name = "Hyène", cat = "Bêtes", sounds = { {2511, A}, {2510, P}, {2506, AT}, {2507, W}, {2508, WC}, {2509, D} } },
  { name = "Gorille", cat = "Bêtes", sounds = { {1391, A}, {1390, P}, {1386, AT}, {1387, W}, {1388, WC}, {1389, D}, {1392, F} } },
  { name = "Haut-trotteur", cat = "Bêtes", sounds = { {1481, A}, {1480, P}, {1476, AT}, {1477, W}, {1478, WC}, {1479, D} } },
  { name = "Kodo", cat = "Bêtes", sounds = { {771, A}, {772, AT}, {773, W}, {774, WC}, {775, D}, {776, F} } },
  { name = "Lézard-tonnerre", cat = "Bêtes", sounds = { {1974, A}, {1973, P}, {1969, AT}, {1970, W}, {1971, WC}, {1972, D} } },
  { name = "Basilic", cat = "Bêtes", sounds = { {570, A}, {565, AT}, {567, W}, {568, WC}, {569, D}, {571, F .. " 1"}, {572, F .. " 2"} } },
  { name = "Crabe", cat = "Bêtes", sounds = { {1230, A}, {1229, P}, {1225, AT}, {1226, W}, {1227, WC}, {1228, D} } },
  { name = "Serpent des vents", cat = "Bêtes", sounds = { {590, A}, {586, AT}, {587, W}, {588, WC}, {589, D}, {591, F} } },
  { name = "Guêpe silithide", cat = "Bêtes", sounds = { {719, A}, {715, AT}, {716, W}, {717, WC}, {718, D}, {720, F} } },
  { name = "Cheval", cat = "Bêtes", sounds = { {729, A}, {725, AT}, {726, W}, {727, WC}, {728, D}, {730, F} } },
  { name = "Hippogriffe", cat = "Bêtes", sounds = { {713, A}, {709, AT}, {710, W}, {711, WC}, {712, D}, {714, F} } },
  { name = "Griffon", cat = "Bêtes", sounds = { {1378, A}, {1377, P}, {1373, AT}, {1374, W}, {1375, WC}, {1376, D} } },
  { name = "Wyverne", cat = "Bêtes", sounds = { {761, A}, {755, AT}, {758, W}, {759, WC}, {760, D}, {764, F .. " 1"}, {765, F .. " 2"}, {1103, WG} } },
  { name = "Dragonnet", cat = "Bêtes", sounds = { {428, A}, {429, AT}, {430, W}, {431, WC}, {432, D}, {427, F}, {433, WG} } },
  { name = "Hydre", cat = "Bêtes", sounds = { {455, A}, {448, AT}, {450, W}, {451, WC}, {449, D}, {452, F} } },
  -- Morts-vivants et démons
  { name = "Goule", cat = "Morts-vivants et démons", sounds = { {409, A}, {410, AT}, {411, W}, {412, WC}, {413, D}, {407, F .. " 1"}, {408, F .. " 2"} } },
  { name = "Zombie", cat = "Morts-vivants et démons", sounds = { {1473, A}, {1472, P}, {1468, AT}, {1469, W}, {1470, WC}, {1471, D} } },
  { name = "Banshee", cat = "Morts-vivants et démons", sounds = { {1168, A}, {1172, P}, {1167, AT}, {1169, W}, {1170, WC}, {1171, D} } },
  { name = "Squelette mage", cat = "Morts-vivants et démons", sounds = { {2517, A}, {2516, P}, {2512, AT}, {2513, W}, {2514, WC}, {2515, D} } },
  { name = "Marcheur du Vide", cat = "Morts-vivants et démons", sounds = { {1398, A}, {1397, P}, {1393, AT}, {1394, W}, {1395, WC}, {1396, D} } },
  { name = "Succube", cat = "Morts-vivants et démons", sounds = { {1122, A}, {1117, AT}, {1118, W}, {1119, WC}, {1120, D}, {1121, F} } },
  { name = "Chasseur corrompu", cat = "Morts-vivants et démons", sounds = { {1249, A}, {1248, P}, {1245, AT}, {1246, W}, {1247, WC}, {1250, D} } },
  { name = "Infernal", cat = "Morts-vivants et démons", sounds = { {466, A}, {463, AT}, {465, W}, {464, D} } },
  -- Élémentaires et machines
  { name = "Élémentaire de terre", cat = "Élémentaires et machines", sounds = { {739, A}, {736, AT}, {737, W}, {738, D} } },
  { name = "Élémentaire de feu", cat = "Élémentaires et machines", sounds = { {1288, A}, {1287, P}, {1283, AT}, {1284, W}, {1285, WC}, {1286, D} } },
  { name = "Élémentaire d'eau", cat = "Élémentaires et machines", sounds = { {1408, A}, {1407, P}, {1403, AT}, {1404, W}, {1405, WC}, {1406, D} } },
  { name = "Gelée", cat = "Élémentaires et machines", sounds = { {724, A}, {721, AT}, {722, W}, {723, D} } },
  { name = "Golem des moissons", cat = "Élémentaires et machines", sounds = { {2092, A}, {2091, P}, {2087, AT}, {2088, W}, {2089, WC}, {2518, D} } },
  { name = "Déchiqueteur gobelin", cat = "Élémentaires et machines", sounds = { {1982, A}, {1981, P}, {1977, AT}, {1978, W}, {1979, WC}, {1980, D} } },
}

local S, Print = ns.S, ns.Print
local MINE = L["Mes sons"]
ns.OnRelocalize(function() MINE = ns.Tr(MINE) end)

-- Libellé d'une voix traduit (« Fâché 3 » -> « Annoyed 3 »)
local function VL(label)
  local base, num = label:match("^(.-)( %d+)$")
  return L[base or label] .. (num or "")
end

-- Voix de la race du joueur (homme et femme), débloquées d'office
local function MyRaceVoices()
  local ok, raceName, raceFile = pcall(UnitRace, "player")
  if not ok or not raceFile or not ns.VOICES or not ns.VOICES[raceFile] then return {} end
  local v = ns.VOICES[raceFile]
  local race = raceName or raceFile
  return {
    { name = string.format(L["Voix %s (homme)"], race), cat = L["Voix de ta race"], sounds = v.male or {}, voice = true },
    { name = string.format(L["Voix %s (femme)"], race), cat = L["Voix de ta race"], sounds = v.female or {}, voice = true },
  }
end

-- Toutes les créatures, avec les voix de ta race au début et "Mes sons"
-- (ajoutés par le joueur) à la fin
-- « Mes sons » est caché pour l'instant (gardé pour de futurs packs de sons)
local SHOW_MY_SOUNDS = false

local function Creatures()
  local list = {}
  for _, c in ipairs(MyRaceVoices()) do list[#list + 1] = c end
  for _, c in ipairs(ns.CREATURES) do list[#list + 1] = c end
  if SHOW_MY_SOUNDS then
    local mine = { name = MINE, cat = L["Ajoutés par toi"], sounds = {}, mine = true }
    for _, snd in ipairs(S().sounds or {}) do mine.sounds[#mine.sounds + 1] = { snd.id, snd.name } end
    list[#list + 1] = mine
  end
  return list
end
ns.JukeboxCreatures = Creatures

-- ---------- Paliers de déblocage ----------
-- Du plus banal au plus emblématique : palier 1 = Repéré (10 kills),
-- 2 = Familier (50), 3 = Respecté (150), 4 = Honoré (350), 5 = Exalté (750).
-- Le cri d'aggro, signature de la créature, est réservé à Exalté.
ns.SOUND_TIER_BY_TYPE = {
  ["Blessure"] = 1, ["Attente"] = 1, ["Pré-aggro"] = 1,
  ["Attaque"] = 2,
  ["Blessure critique"] = 3, ["Attaque critique"] = 3,
  ["Mort"] = 4, ["Alerte"] = 4, ["Battement d'ailes"] = 4,
  ["Aggro"] = 5,
}
-- Ajustements à la main : [numéro du son] = palier (0 à 5)
ns.SOUND_TIER_OVERRIDE = {
}

local function TypeOf(label) return (label:match("^(.-) %d+$")) or label end

-- Palier d'un son d'une créature (0 = toujours débloqué)
local function SoundTier(c, snd)
  if c.voice or c.mine then return 0 end
  local o = ns.SOUND_TIER_OVERRIDE[snd[1]]
  if o then return o end
  return ns.SOUND_TIER_BY_TYPE[TypeOf(snd[2])] or 5
end

local function TierKills(t) return (ns.KILL_TIERS[t + 1] or ns.KILL_TIERS[#ns.KILL_TIERS]).kills end

local function IsUnlocked(c, snd)
  if S().allSounds then return true end
  local t = SoundTier(c, snd)
  if t == 0 then return true end
  return (ns.KillCount and ns.KillCount(c.name) or 0) >= TierKills(t)
end

-- Numéro -> créature et son (pour les vérifications hors fenêtre)
local function Owner(id)
  for _, c in ipairs(ns.CREATURES) do
    for _, snd in ipairs(c.sounds) do if snd[1] == id then return c, snd end end
  end
end

-- Un son est-il utilisable par toi ? (voix et sons hors jukebox : oui)
function ns.SoundUnlocked(id)
  local c, snd = Owner(id)
  if not c then return true end
  return IsUnlocked(c, snd)
end

-- Ce qu'il faut pour débloquer un son : « Murloc, palier Exalté (750 kills) »
function ns.SoundRequirement(id)
  local c, snd = Owner(id)
  if not c then return nil end
  local t = SoundTier(c, snd)
  local tier = ns.KILL_TIERS[t + 1]
  return L[c.name] .. L[", palier "] .. tier.name .. " (" .. tier.kills .. L[" kills)"]
end

-- Sons débloqués d'une créature (pour le bouton au hasard et /tw jouer)
function ns.UnlockedSounds(c)
  local out = {}
  for _, snd in ipairs(c.sounds) do if IsUnlocked(c, snd) then out[#out + 1] = snd end end
  return out
end

-- Noms des sons qui se débloquent exactement à ce palier
function ns.SoundsAtTier(creatureName, t)
  local out = {}
  for _, c in ipairs(ns.CREATURES) do
    if c.name == creatureName then
      for _, snd in ipairs(c.sounds) do
        if SoundTier(c, snd) == t then out[#out + 1] = VL(snd[2]) end
      end
    end
  end
  return out
end



-- Index numéro -> { id, name } (nom complet "Créature : type")
-- Toutes les voix (toutes races) y sont, pour pouvoir jouer celle d'un
-- joueur d'une autre race qui partage un son avec toi.
local function Index()
  local idx = {}
  for race, v in pairs(ns.VOICES or {}) do
    for g, list in pairs(v) do
      for _, snd in ipairs(list) do
        idx[snd[1]] = { id = snd[1], name = string.format(g == "male" and L["Voix %s (homme)"] or L["Voix %s (femme)"], race) .. " : " .. VL(snd[2]) }
      end
    end
  end
  for _, c in ipairs(Creatures()) do
    for _, snd in ipairs(c.sounds) do
      if not idx[snd[1]] then
        idx[snd[1]] = { id = snd[1], name = c.mine and snd[2] or (L[c.name] .. " : " .. VL(snd[2])) }
      end
    end
  end
  return idx
end

function ns.KnownSound(id)
  id = tonumber(id)
  return id and Index()[id] or nil
end

-- Garde-fou : le même son n'est jamais joué deux fois en moins de 2 s chez
-- toi, quelle que soit la cause (deux déclencheurs sur le même sort, copie
-- reçue par un autre canal...). Un AUTRE son passe tout de suite.
local lastPlayed = {}
function ns.PlayTWSSound(id)
  id = tonumber(id)
  if not id or S().soundOff then return end
  local now = GetTime()
  if lastPlayed[id] and now - lastPlayed[id] < 2 then
    if ns.Debug then ns.Debug(L["son #"] .. id .. L[" ignoré : déjà joué il y a moins de 2 s"], "warn") end
    return
  end
  lastPlayed[id] = now
  if id < 0 then
    pcall(PlaySoundFile, -id, "SFX")   -- voix : fichier du jeu
  else
    pcall(PlaySound, id, "SFX")        -- créature : kit de son
  end
end

-- ---------- Petits outils d'interface ----------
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

local function Window(name, w, h)
  local f = CreateFrame("Frame", name, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(w, h)
  f:SetFrameStrata("DIALOG")
  ns.Toplevel(f)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  ns.Backdrop(f)
  -- Pas dans UISpecialFrames : reste ouvert quand on ouvre le grimoire.
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -6, -6)
  f.title = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  f.title:SetPoint("TOP", 0, -18)
  return f
end

-- ---------- Fenêtre 1 : les créatures ----------
local J, C                      -- liste des créatures, sons d'une créature
local jRows, cRows = {}, {}
local jPage, cPage = 1, 1
local ROWS = 12
local pickCallback, openCreature
local ebName, ebId
local RefreshC

local function RefreshJ()
  local list = Creatures()
  local pages = math.max(1, math.ceil(#list / ROWS))
  if jPage > pages then jPage = pages end
  local lastCat
  for i = 1, ROWS do
    local idx = (jPage - 1) * ROWS + i
    local c, row = list[idx], jRows[i]
    if c then
      row.creature = c
      local open = (openCreature == c.name and C and C:IsShown()) and "|cff00ff00" or "|cffffffff"
      row.text:SetText(open .. L[c.name] .. L["|r  |cff888888("] .. #c.sounds .. ")|r")
      if c.mine or c.voice or not ns.KillTier then
        row.bar:Hide()
      else
        local n = ns.KillCount(c.name)
        local tier, nxt = ns.KillTier(n)
        local r, g, b = tonumber(tier.color:sub(1, 2), 16) / 255, tonumber(tier.color:sub(3, 4), 16) / 255, tonumber(tier.color:sub(5, 6), 16) / 255
        row.bar:SetStatusBarColor(r, g, b)
        if nxt then
          row.bar:SetMinMaxValues(tier.kills, nxt.kills)
          row.bar:SetValue(n)
          row.bar.text:SetText(tier.name .. " " .. n .. "/" .. nxt.kills)
        else
          row.bar:SetMinMaxValues(0, 1)
          row.bar:SetValue(1)
          row.bar.text:SetText(tier.name .. " (" .. n .. ")")
        end
        row.bar:Show()
      end
      row:Show()
    else
      row:Hide()
    end
  end
  J.pageText:SetText(jPage .. " / " .. pages ..
    (S().soundOff and L["   |cffff3333(sons TWS coupés : /tw son on)|r"] or ""))
  J.hint:SetText(pickCallback and L["|cff33ff33Ouvre une créature, puis « Choisir » le son de ton emote.|r"]
    or L["Clique sur une créature pour écouter tous ses sons."])
end

-- Petit secret : une suite de touches tapée pendant que le jukebox est ouvert
-- (les touches continuent de fonctionner normalement dans le jeu)
local seq, SECRET = {}, 7959
local function Sig(t)
  local h = 0
  for i, k in ipairs(t) do
    for j = 1, #k do h = (h * 31 + k:byte(j) * i) % 9973 end
  end
  return h
end
local function OnKey(_, key)
  seq[#seq + 1] = key
  if #seq > 10 then table.remove(seq, 1) end
  if #seq == 10 and Sig(seq) == SECRET then
    wipe(seq)
    local st = S()
    st.allSounds = not st.allSounds
    if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.LEVELUP or 888) end
    Print(st.allSounds and L["|cffff80ff*** Tous les sons du jukebox sont débloqués. Tricheur. ***|r"]
      or L["|cffff80ffSons remis aux paliers normaux. Retour à la chasse !|r"])
    if ns.RefreshJukebox then ns.RefreshJukebox() end
  end
end

local function BuildJ()
  J = Window("TWSJukebox", 400, SHOW_MY_SOUNDS and 440 or 380)
  if not (InCombatLockdown and InCombatLockdown()) then
    pcall(J.EnableKeyboard, J, true)
    pcall(J.SetPropagateKeyboardInput, J, true)
    J:SetScript("OnKeyDown", OnKey)
  end
  J:SetPoint("CENTER", 120, 0)
  J:SetScript("OnHide", function()
    pickCallback = nil
    if C then C:Hide() end
  end)
  J.title:SetText(L["TrasherWorldSafe — Jukebox"])
  J.hint = Label(J, "", 24, -40)

  for i = 1, ROWS do
    local row = CreateFrame("Frame", nil, J)
    row:SetSize(360, 22)
    row:SetPoint("TOPLEFT", 20, -60 - (i - 1) * 23)
    row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", 4, 0)
    row.text:SetWidth(160)
    row.text:SetJustifyH("LEFT")
    -- Barre de progression façon réputation
    row.bar = CreateFrame("StatusBar", nil, row)
    row.bar:SetSize(116, 14)
    row.bar:SetPoint("LEFT", 166, 0)
    row.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    row.bar.bg = row.bar:CreateTexture(nil, "BACKGROUND")
    row.bar.bg:SetAllPoints()
    row.bar.bg:SetColorTexture(0, 0, 0, 0.5)
    row.bar.text = row.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.bar.text:SetPoint("CENTER")
    Btn(row, L["Ouvrir"], 70, 288, 0, function()
      openCreature = row.creature.name
      cPage = 1
      RefreshC()
      RefreshJ()
    end)
    jRows[i] = row
  end
  Btn(J, "<", 30, 20, -340, function() jPage = math.max(1, jPage - 1) RefreshJ() end)
  J.pageText = Label(J, "", 60, -345)
  Btn(J, ">", 30, 350, -340, function() jPage = jPage + 1 RefreshJ() end)

  if not SHOW_MY_SOUNDS then return end
  Label(J, L["Ajouter un son du jeu dans « "] .. MINE .. L[" » :  nom"], 24, -372)
  ebName = EB(J, 160, 18, -388, 40)
  Label(J, L["n° Wowhead"], 196, -372)
  ebId = EB(J, 70, 190, -388, 9)
  ebId:SetNumeric(true)
  Btn(J, L["Écouter"], 64, 270, -387, function()
    local id = tonumber(ebId:GetText())
    if id then pcall(PlaySound, id, "SFX") end
  end)
  Btn(J, L["Ajouter"], 50, 336, -387, function()
    local id, name = tonumber(ebId:GetText()), ebName:GetText():match("^%s*(.-)%s*$")
    if not id then Print(L["entre le numéro du son (dans l'adresse Wowhead : sound=416 → 416)."]) return end
    if name == "" then name = L["Son #"] .. id end
    if ns.KnownSound(id) then Print(L["ce son est déjà dans ton jukebox : "] .. ns.KnownSound(id).name .. ".") return end
    S().sounds = S().sounds or {}
    table.insert(S().sounds, { id = id, name = name })
    ebId:SetText("") ebName:SetText("")
    openCreature = MINE
    RefreshJ()
    RefreshC()
  end)
  Label(J, L["Sons sur wowhead.com/sounds : le numéro est dans l'adresse (sound=416)."], 24, -416, "GameFontDisableSmall")
end

-- ---------- Fenêtre 2 : les sons d'une créature ----------
local function FindCreature(name)
  for _, c in ipairs(Creatures()) do if c.name == name then return c end end
end

RefreshC = function()
  local c = openCreature and FindCreature(openCreature)
  if not c then if C then C:Hide() end return end
  if not C then
    C = Window("TWSJukeboxCreature", 380, 360)
    C:SetPoint("TOPLEFT", J, "TOPRIGHT", -4, 0)
    C:SetScript("OnHide", function() openCreature = nil if J and J:IsShown() then RefreshJ() end end)
    for i = 1, 10 do
      local row = CreateFrame("Frame", nil, C)
      row:SetSize(340, 22)
      row:SetPoint("TOPLEFT", 20, -46 - (i - 1) * 24)
      row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
      row.text:SetPoint("LEFT", 4, 0)
      row.text:SetWidth(126)
      row.text:SetJustifyH("LEFT")
      row.listen = Btn(row, L["Écouter"], 60, 132, 0, function()
        if row.id < 0 then pcall(PlaySoundFile, -row.id, "SFX") else pcall(PlaySound, row.id, "SFX") end
      end)
      row.btn = Btn(row, L["Bouton"], 60, 194, 0, function()
        local c = FindCreature(openCreature)
        local snd = ns.KnownSound(row.id)
        ns.OpenButtonMaker(L["/tw jouer "] .. row.id, snd and snd.name or (L["Son "] .. row.id))
      end)
      row.pick = Btn(row, L["Choisir"], 60, 256, 0, function()
        local cb = pickCallback
        J:Hide()
        if cb then cb(row.id) end
      end)
      row.del = Btn(row, "X", 24, 318, 0, function()
        local mine = S().sounds or {}
        for k = #mine, 1, -1 do if mine[k].id == row.id then table.remove(mine, k) end end
        RefreshC()
        RefreshJ()
      end)
      cRows[i] = row
    end
    Btn(C, "<", 30, 20, -294, function() cPage = math.max(1, cPage - 1) RefreshC() end)
    C.pageText = Label(C, "", 60, -299)
    Btn(C, ">", 30, 330, -294, function() cPage = cPage + 1 RefreshC() end)
    C.randomBtn = Btn(C, L["Bouton au hasard"], 150, 115, -324, function()
      local c = FindCreature(openCreature)
      if c and not c.mine then
        if #ns.UnlockedSounds(c) == 0 then
          Print(L["aucun son débloqué pour cette créature : chasse-la pour atteindre le palier Repéré (10 kills)."])
          return
        end
        ns.OpenButtonMaker(L["/tw jouer "] .. c.name, c.name)
      end
    end)
  end
  local titleTxt = L[c.name]
  if not c.mine and not c.voice and ns.KillTier then
    local n = ns.KillCount(c.name)
    local tier, nxt = ns.KillTier(n)
    titleTxt = L[c.name] .. L["  |cff"] .. tier.color .. tier.name .. L["|r  |cff888888"] .. n ..
      (nxt and (" / " .. nxt.kills) or "") .. L[" kills|r"]
  end
  C.title:SetText(titleTxt)
  if c.mine then C.randomBtn:Hide() else C.randomBtn:Show() end
  -- Liste affichée : sons classés par palier, avec un titre par palier
  local items = {}
  if c.voice or c.mine then
    for _, snd in ipairs(c.sounds) do items[#items + 1] = { snd = snd, open = true } end
  else
    local n = ns.KillCount and ns.KillCount(c.name) or 0
    for t = 1, 5 do
      local list = {}
      for _, snd in ipairs(c.sounds) do if SoundTier(c, snd) == t then list[#list + 1] = snd end end
      if #list > 0 then
        local tier = ns.KILL_TIERS[t + 1]
        local done = n >= tier.kills
        items[#items + 1] = { header = "|cff" .. (done and tier.color or "777777") .. tier.name .. " — " ..
          tier.kills .. L[" kills"] .. (done and "" or ("  (" .. n .. "/" .. tier.kills .. ")")) .. "|r" }
        for _, snd in ipairs(list) do items[#items + 1] = { snd = snd, open = done } end
      end
    end
  end
  local pages = math.max(1, math.ceil(#items / 10))
  if cPage > pages then cPage = pages end
  for i = 1, 10 do
    local it, row = items[(cPage - 1) * 10 + i], cRows[i]
    if it and it.header then
      row.id = nil
      row.text:SetText(it.header)
      row.text:SetWidth(330)
      row.listen:Hide() row.btn:Hide() row.pick:Hide() row.del:Hide()
      row:Show()
    elseif it then
      local snd = it.snd
      row.id = snd[1]
      row.text:SetWidth(126)
      local label = (c.mine and snd[2] or VL(snd[2]))
      row.text:SetText((it.open and "" or "|cff777777") .. label .. L["  |cff888888#"] .. snd[1] .. "|r")
      row.listen:Show() row.btn:Show()
      if it.open then row.btn:Enable() row.pick:Enable() else row.btn:Disable() row.pick:Disable() end
      if pickCallback then row.pick:Show() else row.pick:Hide() end
      if c.mine then row.del:Show() else row.del:Hide() end
      row:Show()
    else
      row:Hide()
    end
  end
  C.pageText:SetText(#items == 0 and L["Aucun son. Ajoutes-en un dans le jukebox."] or (cPage .. " / " .. pages))
  C:Show()
end

function ns.RefreshJukebox()
  if J and J:IsShown() then RefreshJ() end
  if C and C:IsShown() then RefreshC() end
end

-- onPick : si fourni, le jukebox sert à choisir un son pour une emote
function ns.OpenJukebox(onPick)
  if not J then BuildJ() end
  J:Show()
  pickCallback = onPick   -- après Show : OnHide d'une fermeture précédente l'aurait effacé
  RefreshJ()
  if C and C:IsShown() then RefreshC() end
end
