-- TrasherWorldSafe : suivi des kills par créature (déblocage du jukebox, phase 1)
-- Comme une barre de réputation : chaque créature monte de palier en palier.
-- Compté PAR COMPTE (tous tes persos ensemble).
-- Un kill compte si tu as ciblé ou looté le mob, et qu'il est mort.
--
-- Limite de Forever : le journal de combat est interdit aux addons (confirmé en
-- jeu). On repère donc les morts par trois chemins : ta CIBLE (quand elle meurt),
-- le LOOT (le corps qu'on fouille) et les MESSAGES D'XP (« X meurt, vous gagnez
-- ... »). Chaque mob n'est compté qu'une fois, même s'il passe par plusieurs chemins.

local ADDON, ns = ...
local L = ns.L
local S, Print = ns.S, ns.Print

-- Un rare (portrait à bordure argentée) vaut 25 kills d'un coup : même un
-- bas niveau qui tombe sur le gnoll rare de la forêt d'Elwynn progresse.
local RARE_WEIGHT = 25
-- Un boss (de donjon ou de raid) vaut 50 kills de sa créature.
local BOSS_WEIGHT = 50

-- ---------- Paliers ----------
ns.KILL_TIERS = {
  { kills = 0,   name = L["Inconnu"],  color = "888888" },
  { kills = 10,  name = L["Repéré"],   color = "ff8040" },
  { kills = 50,  name = L["Familier"], color = "ffd100" },
  { kills = 150, name = L["Respecté"], color = "40c040" },
  { kills = 350, name = L["Honoré"],   color = "40a0ff" },
  { kills = 750, name = L["Exalté"],   color = "c060ff" },
}
ns.OnRelocalize(function()
  for _, t in ipairs(ns.KILL_TIERS) do t.name = ns.Tr(t.name) end
end)

-- Palier actuel, palier suivant, progression dans le palier
function ns.KillTier(count)
  local tiers = ns.KILL_TIERS
  local cur, nxt = tiers[1], nil
  for i, t in ipairs(tiers) do
    if count >= t.kills then cur, nxt = t, tiers[i + 1] end
  end
  return cur, nxt
end

-- ---------- Reconnaître une créature ----------
-- Mots-clés (français et anglais) cherchés dans le NOM du mob et dans sa
-- FAMILLE (pour les bêtes). Le mot-clé le plus long gagne : « worgen » bat
-- « worg », « ogre-mage » bat « ogre ». La communauté peut compléter.
-- share = les kills comptent pour une autre créature (même famille de sons).
-- Les noms de certains boss sont aussi listés (Mutanus, Gahz'rilla...) : un boss
-- dont le nom ne dit pas ce qu'il est sera quand même reconnu. La communauté
-- peut en ajouter.
ns.CREATURE_KEYS = {
  ["Murloc"] = { "murloc", "mutanus", "gelihast", "old murk-eye", "vieil oeil-trouble" },
  ["Kobold"] = { "kobold" },
  ["Gnoll"] = { "gnoll", "hogger", "lardeur" },
  ["Ogre"] = { "ogre", "rhahk'zor" },
  ["Ogre-mage"] = { "ogre mage", "ogre-mage", "mage ogre" },
  ["Troll"] = { "troll" },
  ["Huran (quilboar)"] = { "huran", "quilboar", "razormane", "bristleback", "agathelos", "charlga" },
  ["Centaure"] = { "centaure", "centaur" },
  ["Harpie"] = { "harpie", "harpy" },
  ["Satyre"] = { "satyre", "satyr", "bazzalan" },
  ["Gobelin"] = { "gobelin", "goblin" },
  ["Gnome"] = { "gnome" },
  ["Pirate"] = { "pirate", "flibustier", "boucanier", "buccaneer", "corsaire", "bloodsail", "voile sanglante" },
  ["Pirate costaud"] = { share = "Pirate" },
  ["Worgen"] = { "worgen" },
  ["Troglodyte"] = { "troglodyte", "trogg", "grubbis", "revelosh", "grimlok" },
  ["Loup"] = { "loup", "wolf", "worg" },
  ["Ours"] = { "ours", "bear" },
  ["Raptor"] = { "raptor" },
  ["Tarentule"] = { "tarentule", "tarantula", "araignee", "spider" },
  ["Charognard"] = { "charognard", "carrion", "vautour", "vulture", "buse", "buzzard" },
  ["Hyène"] = { "hyene", "hyena" },
  ["Gorille"] = { "gorille", "gorilla" },
  ["Haut-trotteur"] = { "haut-trotteur", "trotteur", "tallstrider", "strider" },
  ["Kodo"] = { "kodo" },
  ["Lézard-tonnerre"] = { "lezard-tonnerre", "lezard tonnerre", "thunder lizard", "thunderhead" },
  ["Basilic"] = { "basilic", "basilisk" },
  ["Crabe"] = { "crabe", "crab", "clacker" },
  ["Serpent des vents"] = { "serpent des vents", "wind serpent" },
  ["Guêpe silithide"] = { "silithide", "silithid" },
  ["Cheval"] = { "cheval", "horse", "etalon", "stallion" },
  ["Hippogriffe"] = { "hippogriffe", "hippogryph" },
  ["Griffon"] = { "griffon", "gryphon" },
  ["Wyverne"] = { "wyverne", "wyvern" },
  ["Dragonnet"] = { "dragonnet", "whelp" },
  ["Hydre"] = { "hydre", "hydra", "gahz'rilla" },
  ["Goule"] = { "goule", "ghoul" },
  ["Zombie"] = { "zombie" },
  ["Banshee"] = { "banshee" },
  ["Squelette mage"] = { "squelette", "skeleton", "skeletal" },
  ["Marcheur du Vide"] = { "marcheur du vide", "voidwalker" },
  ["Succube"] = { "succube", "succubus" },
  ["Chasseur corrompu"] = { "chasseur corrompu", "felhound" },
  ["Infernal"] = { "infernal" },
  ["Élémentaire de terre"] = { "elementaire de terre", "earth elemental" },
  ["Élémentaire de feu"] = { "elementaire de feu", "fire elemental" },
  ["Élémentaire d'eau"] = { "elementaire d'eau", "elementaire d eau", "water elemental" },
  ["Gelée"] = { "gelee", "ooze", "slime", "limon" },
  ["Golem des moissons"] = { "golem des moissons", "harvest golem", "moissonneuse", "harvest watcher", "harvest reaper" },
  ["Déchiqueteur gobelin"] = { "dechiqueteur", "shredder" },
}

-- Créature dont les kills comptent pour celle-ci
function ns.KillKey(creatureName)
  local k = ns.CREATURE_KEYS[creatureName]
  return (k and k.share) or creatureName
end

function ns.KillCount(creatureName)
  return (S().kills or {})[ns.KillKey(creatureName)] or 0
end

local function Secret(v) return ns.Secret and ns.Secret(v) end

-- Renvoie le nom de la créature (clé des kills) pour un texte (nom ou famille)
local function Match(...)
  local best, bestLen
  for i = 1, select("#", ...) do
    local txt = select(i, ...)
    if txt and not Secret(txt) then
      local norm = " " .. ns.NormName(txt):gsub("[%p]", " ") .. " "
      for creature, keys in pairs(ns.CREATURE_KEYS) do
        for _, key in ipairs(keys) do
          local nk = ns.NormName(key):gsub("[%p]", " ")
          -- début de mot obligatoire : « ours » ne doit pas trouver « Bourse »
          if norm:find(" " .. nk, 1, true) and (not bestLen or #nk > bestLen) then
            best, bestLen = creature, #nk
          end
        end
      end
    end
  end
  return best and ns.KillKey(best)
end

-- Identité d'une unité (si le jeu la laisse lire) : guid, créature
local function Identify(unit)
  if not UnitExists(unit) then return end
  local okP, isPlayer = pcall(UnitIsPlayer, unit)
  if not okP or Secret(isPlayer) or isPlayer then return end
  local okG, guid = pcall(UnitGUID, unit)
  if not okG or not guid or Secret(guid) then return end
  local okN, name = pcall(UnitName, unit)
  local okF, family = pcall(UnitCreatureFamily, unit)
  local creature = Match(okN and name or nil, okF and family or nil)
  local okC, class = pcall(UnitClassification, unit)
  local rare = okC and not Secret(class) and (class == "rare" or class == "rareelite") or false
  -- Boss : boss de raid (« worldboss ») ou mob affiché dans les cadres de boss
  -- du jeu (boss1 à boss5) pendant une rencontre de donjon
  local boss = okC and not Secret(class) and class == "worldboss" or false
  if not boss then
    for i = 1, 5 do
      local u = "boss" .. i
      if UnitExists(u) then
        local okB, g = pcall(UnitGUID, u)
        if okB and g and not Secret(g) and g == guid then boss = true break end
      end
    end
  end
  local bonus = boss and BOSS_WEIGHT or (rare and RARE_WEIGHT) or false
  return guid, creature, (okN and not Secret(name)) and name or nil, bonus
end

-- ---------- Comptage ----------
local engaged = {}      -- guid -> créature (mobs ciblés)
local counted = {}      -- guid -> true (déjà compté)

-- ---------- Bannière de palier (style level up) ----------
-- Un addon peut pas faire jouer l'aura dorée du level up sur le perso dans le
-- monde (c'est un effet de sort géré par le jeu). On reproduit le reste : le son
-- du level up, la bande sombre au centre de l'écran et le texte doré qui apparaît
-- puis s'efface, plus une lueur dorée.
local banner, bannerAG, bannerToken = nil, nil, 0
local function TierBanner(creature, tier, kills)
  if S().noBanner then return end
  if not banner then
    banner = CreateFrame("Frame", "TWSTierBanner", UIParent)
    banner:SetSize(620, 110)
    banner:SetPoint("TOP", 0, -170)
    banner:SetFrameStrata("HIGH")
    banner:EnableMouse(false)
    local band = banner:CreateTexture(nil, "BACKGROUND")
    band:SetAllPoints()
    band:SetColorTexture(0, 0, 0, 0.55)
    local glow = banner:CreateTexture(nil, "BORDER")
    glow:SetPoint("CENTER")
    glow:SetSize(620, 150)
    glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    glow:SetBlendMode("ADD")
    glow:SetVertexColor(1, 0.82, 0.2, 0.9)
    local top = banner:CreateTexture(nil, "ARTWORK")
    top:SetPoint("TOPLEFT") top:SetPoint("TOPRIGHT") top:SetHeight(2)
    top:SetColorTexture(1, 0.82, 0.2, 0.9)
    local bot = banner:CreateTexture(nil, "ARTWORK")
    bot:SetPoint("BOTTOMLEFT") bot:SetPoint("BOTTOMRIGHT") bot:SetHeight(2)
    bot:SetColorTexture(1, 0.82, 0.2, 0.9)
    banner.small = banner:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    banner.small:SetPoint("TOP", 0, -14)
    banner.big = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    banner.big:SetPoint("CENTER", 0, -2)
    banner.sub = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    banner.sub:SetPoint("BOTTOM", 0, 14)
    local ag = banner.CreateAnimationGroup and banner:CreateAnimationGroup()
    if ag then
    local fin = ag:CreateAnimation("Alpha")
    fin:SetFromAlpha(0) fin:SetToAlpha(1) fin:SetDuration(0.4) fin:SetOrder(1)
    local hold = ag:CreateAnimation("Alpha")
    hold:SetFromAlpha(1) hold:SetToAlpha(1) hold:SetDuration(3.5) hold:SetOrder(2)
    local fout = ag:CreateAnimation("Alpha")
    fout:SetFromAlpha(1) fout:SetToAlpha(0) fout:SetDuration(1.2) fout:SetOrder(3)
    ag:SetScript("OnFinished", function() banner:Hide() end)
    bannerAG = ag
    end
  end
  banner.small:SetText(L["JUKEBOX TWS"])
  banner.big:SetText("|cff" .. tier.color .. L[creature] .. " : " .. tier.name .. "|r")
  banner.sub:SetText(kills .. L[" kills — nouveaux sons au jukebox (/tw sons)"])
  banner:Show()
  if bannerAG then
    banner:SetAlpha(0)
    bannerAG:Stop()
    bannerAG:Play()
  else
    -- Pas d'animations : on l'affiche 5 s
    banner:SetAlpha(1)
    bannerToken = bannerToken + 1
    local t = bannerToken
    C_Timer.After(5, function() if bannerToken == t then banner:Hide() end end)
  end
  local kit = SOUNDKIT and (SOUNDKIT.LEVELUP or SOUNDKIT.UI_REPUTATION_LEVEL_UP)
  if PlaySound then pcall(PlaySound, kit or 888) end
end
ns.TierBanner = TierBanner

-- Ajoute un kill à une créature (et annonce un nouveau palier)
local function Add(creature, how, weight)
  weight = weight or 1
  local s = S()
  s.kills = s.kills or {}
  local before = s.kills[creature] or 0
  local after = before + weight
  if weight >= BOSS_WEIGHT then
    Print("|cffff8040" .. L[creature] .. L[" BOSS tué : +"] .. weight .. L[" kills !|r"])
  elseif weight > 1 then
    Print("|cffc0c0ff" .. L[creature] .. L[" RARE tué : +"] .. weight .. L[" kills !|r"])
  end
  s.kills[creature] = after
  local oldTier = ns.KillTier(before)
  local newTier, nxt = ns.KillTier(after)
  if ns.Log then
    ns.Log("ok", L["kill compté ("] .. how .. ") : " .. creature .. " " .. after ..
      (nxt and (" / " .. nxt.kills) or "") .. " — " .. newTier.name)
  end
  if newTier ~= oldTier then
    Print("|cff" .. newTier.color .. L[creature] .. L[" : palier « "] .. newTier.name .. L[" » atteint ("] .. after .. L[" kills) !|r"])
    TierBanner(creature, newTier, after)
    if ns.SoundsAtTier then
      local idx
      for i, t in ipairs(ns.KILL_TIERS) do if t == newTier then idx = i - 1 end end
      local news = idx and ns.SoundsAtTier(creature, idx) or {}
      if #news > 0 then
        Print(L["nouveaux sons débloqués : "] .. table.concat(news, ", ") .. ".")
      end
    end
  end
  if ns.RefreshJukebox then ns.RefreshJukebox() end
end

-- Les trois chemins (cible, loot, message d'XP) peuvent voir le même mob.
-- recentGuid : kills comptés par cible/loot, que le message d'XP doit ignorer
-- xpCredits  : kills comptés par XP (sans GUID), que le loot doit ignorer ensuite
local recentGuid, xpCredits = {}, {}

local function Count(guid, creature, mobName, how, rare)
  if not guid or counted[guid] then return end
  local weight = (type(rare) == "number" and rare) or (rare and RARE_WEIGHT) or 1
  if weight >= BOSS_WEIGHT and creature then ns.bossCredited = { creature = creature, t = GetTime() } end
  counted[guid] = true
  if not creature then
    if ns.Log then ns.Log("info", L["kill de « "] .. tostring(mobName or "?") .. L[" » : créature non reconnue (absente du jukebox)."]) end
    return
  end
  local now = GetTime()
  -- Corps fouillé déjà compté par un message d'XP ? On l'associe, sans recompter.
  -- (Seulement au loot : la mort de la cible arrive AVANT le message d'XP.)
  for _, c in ipairs(how == "loot" and xpCredits or {}) do
    if not c.used and now - c.t < 120 and c.creature == creature and (not mobName or c.name == mobName) then
      c.used = true
      -- Le message d'XP avait compté 1 : si c'était un rare, on ajoute le reste
      if weight > 1 then Add(creature, L["rare au loot"], weight - 1) end
      return
    end
  end
  table.insert(recentGuid, { creature = creature, name = mobName, t = now })
  if #recentGuid > 50 then table.remove(recentGuid, 1) end
  Add(creature, how, weight)
end

-- Message d'XP : « Vermine kobold meurt, vous gagnez 45 points d'expérience. »
local XP_PATTERNS
local function ToPattern(fmt)
  fmt = fmt:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
  fmt = fmt:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
  local first = true
  fmt = fmt:gsub("\1", function() if first then first = false return "(.-)" end return ".-" end)
  return "^" .. fmt:gsub("\2", "%%d+") .. "$"
end

local function XPPatterns()
  if XP_PATTERNS then return XP_PATTERNS end
  XP_PATTERNS = {}
  for _, g in ipairs({ "COMBATLOG_XPGAIN_FIRSTPERSON", "COMBATLOG_XPGAIN_FIRSTPERSON_GROUP",
    "COMBATLOG_XPGAIN_FIRSTPERSON_RAID", "COMBATLOG_XPGAIN_EXHAUSTION1", "COMBATLOG_XPGAIN_EXHAUSTION2",
    "COMBATLOG_XPGAIN_EXHAUSTION4", "COMBATLOG_XPGAIN_EXHAUSTION5", "COMBATLOG_XPGAIN_EXHAUSTION1_GROUP",
    "COMBATLOG_XPGAIN_EXHAUSTION2_GROUP", "COMBATLOG_XPGAIN_EXHAUSTION4_GROUP",
    "COMBATLOG_XPGAIN_EXHAUSTION5_GROUP", "COMBATLOG_XPGAIN_EXHAUSTION1_RAID",
    "COMBATLOG_XPGAIN_EXHAUSTION2_RAID", "COMBATLOG_XPGAIN_EXHAUSTION4_RAID",
    "COMBATLOG_XPGAIN_EXHAUSTION5_RAID" }) do
    local fmt = _G[g]
    if type(fmt) == "string" and fmt:find("%%") then XP_PATTERNS[#XP_PATTERNS + 1] = ToPattern(fmt) end
  end
  -- Les patrons les plus longs d'abord (les variantes avec bonus avant la simple)
  table.sort(XP_PATTERNS, function(a, b) return #a > #b end)
  return XP_PATTERNS
end

local function OnXP(msg)
  if type(msg) ~= "string" or Secret(msg) then return end
  local mobName
  for _, p in ipairs(XPPatterns()) do
    mobName = msg:match(p)
    if mobName then break end
  end
  if not mobName or mobName == "" then return end
  local creature = Match(mobName)
  if not creature then
    if ns.Log then ns.Log("info", L["kill de « "] .. mobName .. L[" » (XP) : créature non reconnue."]) end
    return
  end
  -- On attend un peu : la cible ou le loot l'ont peut-être déjà compté
  C_Timer.After(2, function()
    local now = GetTime()
    for _, r in ipairs(recentGuid) do
      if not r.xpUsed and now - r.t < 6 and r.creature == creature and (not r.name or r.name == mobName) then
        r.xpUsed = true
        return
      end
    end
    table.insert(xpCredits, { name = mobName, creature = creature, t = now })
    if #xpCredits > 50 then table.remove(xpCredits, 1) end
    Add(creature, "XP")
  end)
end

-- Cible : on note les mobs, et on compte quand la cible meurt
local function CheckTarget()
  local guid, creature, name, rare = Identify("target")
  if not guid then return end
  -- On note le mob dès qu'on le cible (le statut rare peut devenir illisible en combat)
  local e = engaged[guid] or {}
  e.creature = creature or e.creature
  e.rare = e.rare or rare
  e.name = name or e.name
  engaged[guid] = e
  local ok, dead = pcall(UnitIsDead, "target")
  if ok and not Secret(dead) and dead then
    Count(guid, e.creature, e.name, "cible", e.rare)
  end
end

-- Loot : chaque corps fouillé compte (s'il n'a pas déjà été compté)
local function OnLoot()
  if not GetNumLootItems or not GetLootSourceInfo then return end
  local tGuid, tCreature, tName, tRare = Identify("target")
  for slot = 1, GetNumLootItems() do
    local sources = { pcall(GetLootSourceInfo, slot) }
    if sources[1] then
      for i = 2, #sources, 2 do
        local guid = sources[i]
        if guid and not Secret(guid) and guid:find("^Creature") then
          local e = engaged[guid] or {}
          local isT = guid == tGuid
          Count(guid, e.creature or (isT and tCreature) or nil, e.name or (isT and tName) or nil, "loot",
            e.rare or (isT and tRare) or false)
        end
      end
    end
  end
end

local f = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "UNIT_HEALTH", "LOOT_OPENED", "PLAYER_REGEN_ENABLED",
  "CHAT_MSG_COMBAT_XP_GAIN", "ENCOUNTER_START", "ENCOUNTER_END" }) do
  pcall(f.RegisterEvent, f, e)
end
-- ---------- Rencontres de boss (signal officiel du jeu) ----------
-- ENCOUNTER_START / ENCOUNTER_END : le jeu annonce le début et la fin d'un
-- combat de boss (comme le journal des donjons). Au début, on note de quelle
-- créature est le boss (cadre boss1, sinon son nom) ; si la rencontre se
-- termine par une victoire, le boss compte pour 50 kills.
local encounter
local function OnEncounterStart(name)
  local creature
  if UnitExists("boss1") then
    local okN, n = pcall(UnitName, "boss1")
    local okF, fam = pcall(UnitCreatureFamily, "boss1")
    creature = Match(okN and n or nil, okF and fam or nil)
  end
  encounter = { name = name, creature = creature or Match(name, nil) }
end

local function OnEncounterEnd(name, success)
  local e = encounter
  encounter = nil
  if success ~= 1 or not e or not e.creature then return end
  -- Déjà compté comme boss par la cible ou le loot il y a quelques secondes ?
  local b = ns.bossCredited
  if b and b.creature == e.creature and GetTime() - b.t < 30 then return end
  ns.bossCredited = { creature = e.creature, t = GetTime() }
  Add(e.creature, L["boss vaincu"], BOSS_WEIGHT)
end

f:SetScript("OnEvent", function(_, event, unit, a2, a3, a4, a5)
  if event == "ENCOUNTER_START" then OnEncounterStart(a2)
  elseif event == "ENCOUNTER_END" then OnEncounterEnd(a2, a5)
  elseif event == "PLAYER_TARGET_CHANGED" then CheckTarget()
  elseif event == "UNIT_HEALTH" then if unit == "target" then CheckTarget() end
  elseif event == "LOOT_OPENED" then OnLoot()
  elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then OnXP(unit)
  elseif event == "PLAYER_REGEN_ENABLED" then
    -- Fin du combat : la cible est peut-être lisible maintenant
    CheckTarget()
    -- Ménage : on oublie les mobs ciblés il y a longtemps
    local n = 0 for _ in pairs(engaged) do n = n + 1 end
    if n > 500 then wipe(engaged) end
  end
end)

-- ---------- /tw kills ----------
function ns.PrintKills()
  local list = {}
  for creature, n in pairs(S().kills or {}) do list[#list + 1] = { creature, n } end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  if #list == 0 then Print(L["aucun kill compté pour l'instant."]) return end
  Print(L["tes kills (tous tes persos) :"])
  for i = 1, math.min(15, #list) do
    local tier, nxt = ns.KillTier(list[i][2])
    print(string.format(L["   |cff%s%s|r : %d%s — %s"], tier.color, L[list[i][1]], list[i][2],
      nxt and (" / " .. nxt.kills) or L[" (max)"], tier.name))
  end
end
