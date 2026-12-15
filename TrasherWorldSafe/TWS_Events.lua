-- TrasherWorldSafe : événements qui déclenchent des emotes
-- Chaque événement a sa propre liste d'emotes (clé "@..." dans S().lib),
-- configurée dans le gestionnaire, onglets Combat et Général.
-- Même limite que les attaques : une emote aux 20 s, tout confondu.

local ADDON, ns = ...
local L = ns.L
local S = ns.S

ns.EVENTS = {
  combat = {
    { key = "@crit_dealt",   label = L["Critique donné"] },
    { key = "@crit_taken",   label = L["Critique reçu"] },
    { key = "@dodge",        label = L["Tu esquives"] },
    { key = "@parry",        label = L["Tu pares"] },
    { key = "@block",        label = L["Tu bloques"] },
    { key = "@miss_taken",   label = L["Un ennemi te rate"] },
    { key = "@miss_dealt",   label = L["Tu rates ta cible"] },
    { key = "@cc_charm",     label = L["Tu es sous contrôle mental"] },
    { key = "@ally_charmed", label = L["Un allié est sous contrôle mental"] },
    { key = "@cc_fear",      label = L["Tu es apeuré"] },
    { key = "@cc_confuse",   label = L["Tu es métamorphosé / désorienté"] },
    { key = "@cc_root",      label = L["Tu es immobilisé"] },
    { key = "@cc_disarm",    label = L["Tu es désarmé"] },
    { key = "@first_blood",  label = L["Début du combat"] },
    { key = "@target_death", label = L["Mort de ta cible"] },
    { key = "@target_low",   label = L["Ta cible sous 20 %"] },
  },
  general = {
    { key = "@lvl_self",  label = L["Tu montes de niveau"] },
    { key = "@lvl_ally",  label = L["Un allié monte de niveau"] },
    { key = "@loot_0",    label = L["Loot médiocre (gris)"] },
    { key = "@loot_1",    label = L["Loot commun (blanc)"] },
    { key = "@loot_2",    label = L["Loot peu commun (vert)"] },
    { key = "@loot_3",    label = L["Loot rare (bleu)"] },
    { key = "@loot_4",    label = L["Loot épique (violet)"] },
    { key = "@loot_5",    label = L["Loot légendaire (orange)"] },
    { key = "@quest",     label = L["Quête rendue"] },
    { key = "@prof_75",   label = L["Métier : palier 75 (Compagnon)"] },
    { key = "@prof_150",  label = L["Métier : palier 150 (Expert)"] },
    { key = "@prof_225",  label = L["Métier : palier 225 (Artisan)"] },
    { key = "@prof_300",  label = L["Métier : palier 300 (Maître)"] },
    { key = "@bouton",    label = L["Bouton seulement (aucun déclencheur)"] },
  },
}

local LABEL = {}
for _, group in pairs(ns.EVENTS) do
  for _, ev in ipairs(group) do LABEL[ev.key] = ev.label end
end
ns.OnRelocalize(function()
  for _, group in pairs(ns.EVENTS) do
    for _, ev in ipairs(group) do ev.label = ns.Tr(ev.label) LABEL[ev.key] = ev.label end
  end
end)
function ns.EventLabel(key) return LABEL[key] end

local function Fire(key) ns.Trigger(key, LABEL[key]) end

-- ---------- Combat ----------
-- Forever tourne sur un client récent : le journal de combat est INTERDIT aux
-- addons, et plusieurs valeurs de combat sont "secrètes" (illisibles).
-- On utilise donc seulement des événements permis, et on vérifie chaque valeur.
local function Secret(v) return issecretvalue and issecretvalue(v) end
local deadDone = false         -- "mort de ta cible" déjà déclenchée pour la cible actuelle
local lowDone = false          -- "sous 20 %" déjà déclenché pour la cible actuelle
local allyLevels = {}          -- GUID -> niveau connu

-- Critiques, esquives, parades... : événement UNIT_COMBAT (si le client le
-- donne lisible). Pour "player", c'est toi qui reçois l'attaque.
local DEFENSE = { DODGE = "@dodge", PARRY = "@parry", BLOCK = "@block", MISS = "@miss_taken" }
local function OnUnitCombat(unit, action, flags)
  if Secret(action) or Secret(flags) then return end
  if unit == "player" and DEFENSE[action] then Fire(DEFENSE[action]) return end
  -- Ta cible évite un coup (raté, esquive, parade). Le jeu ne dit pas de qui
  -- venait le coup : en groupe, ça peut être celui d'un autre (comme le crit donné).
  if unit == "target" and (action == "MISS" or action == "DODGE" or action == "PARRY") then
    Fire("@miss_dealt") return
  end
  if action ~= "WOUND" or flags ~= "CRITICAL" then return end
  if unit == "target" then Fire("@crit_dealt")
  elseif unit == "player" then Fire("@crit_taken") end
end

-- ---------- Perte de contrôle ----------
-- Le jeu signale lui-même les effets qui te font perdre le contrôle (c'est ce
-- qui affiche l'icône au centre de l'écran) : pas besoin du journal de combat.
local CC = {
  CHARM = "@cc_charm", POSSESS = "@cc_charm",
  FEAR = "@cc_fear", FEAR_MECHANIC = "@cc_fear",
  CONFUSE = "@cc_confuse",
  ROOT = "@cc_root",
  DISARM = "@cc_disarm",
}
local ccSeen = {}
local function OnLossOfControl()
  local LoC = C_LossOfControl
  if not LoC then return end
  local getCount = LoC.GetActiveLossOfControlDataCount
  local getData = LoC.GetActiveLossOfControlData
  if not getCount or not getData then return end
  local okN, n = pcall(getCount)
  if not okN or Secret(n) or not n then return end
  local fired = {}
  for i = 1, n do
    local ok, d = pcall(getData, i)
    if ok and type(d) == "table" and not Secret(d.locType) then
      local key = CC[d.locType]
      local id = tostring(d.spellID) .. ":" .. tostring(d.startTime)
      if key and not ccSeen[id] and not fired[key] then
        ccSeen[id] = true
        fired[key] = true
        Fire(key)
      end
    end
  end
end

-- Contrôle mental d'un membre du groupe (ou de toi, en secours)
local charmed = {}
local function CheckCharm(unit)
  if not unit then return end
  local isMe = UnitIsUnit and UnitIsUnit(unit, "player")
  local inGroup = unit:match("^party%d") or unit:match("^raid%d")
  if not isMe and not inGroup then return end
  local ok, c = pcall(UnitIsCharmed, unit)
  if not ok or Secret(c) then return end
  local guid = UnitGUID(unit)
  if not guid or Secret(guid) then return end
  if c and not charmed[guid] then
    charmed[guid] = true
    if isMe then
      -- La perte de contrôle l'a peut-être déjà annoncé : le délai de l'emote filtre le doublon
      if not C_LossOfControl then Fire("@cc_charm") end
    else
      Fire("@ally_charmed")
    end
  elseif not c then
    charmed[guid] = nil
  end
end

local function CheckTarget()
  if not UnitExists("target") then return end
  local ok, dead = pcall(UnitIsDead, "target")
  if ok and not Secret(dead) and dead then
    if not deadDone and not UnitIsFriend("player", "target") then
      deadDone = true
      Fire("@target_death")
    end
    return
  end
  if lowDone then return end
  local okH, hp = pcall(UnitHealth, "target")
  local okM, max = pcall(UnitHealthMax, "target")
  if not okH or not okM or Secret(hp) or Secret(max) or not max or max == 0 then return end
  if hp / max < 0.2 then
    lowDone = true
    Fire("@target_low")
  end
end

-- ---------- Général ----------
-- Loot : on lit la couleur du lien de l'objet
local QUALITY_BY_COLOR = {
  ["9d9d9d"] = 0, ["ffffff"] = 1, ["1eff00"] = 2, ["0070dd"] = 3, ["a335ee"] = 4, ["ff8000"] = 5,
}

-- Transforme un format du jeu ("You receive loot: %s.") en motif de recherche
local function ToPattern(fmt)
  if not fmt then return nil end
  fmt = fmt:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
  fmt = fmt:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
  return "^" .. fmt:gsub("\1", "(.+)"):gsub("\2", "%%d+")
end

local SELF_LOOT
local function SelfLootPatterns()
  if SELF_LOOT then return SELF_LOOT end
  SELF_LOOT = {}
  for _, g in ipairs({ "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF",
                       "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_CREATED_SELF" }) do
    local p = ToPattern(_G[g])
    if p then SELF_LOOT[#SELF_LOOT + 1] = p end
  end
  return SELF_LOOT
end

local pendingLoot
local function OnLoot(msg)
  local isMine = false
  for _, p in ipairs(SelfLootPatterns()) do
    if msg:find(p) then isMine = true break end
  end
  if not isMine then return end
  local color = msg:match("|c%x%x(%x%x%x%x%x%x)|Hitem:")
  local q = color and QUALITY_BY_COLOR[color:lower()]
  if not q then return end
  -- Un corps peut donner plusieurs objets d'un coup : on les regroupe pendant
  -- une seconde, puis seul le loot le PLUS RARE déclenche (s'il a des emotes).
  if pendingLoot then
    pendingLoot = math.max(pendingLoot, q)
  else
    pendingLoot = q
    C_Timer.After(1, function()
      local best = pendingLoot
      pendingLoot = nil
      ns.Debug(L["loot : le plus rare de ce lot est « "] .. LABEL["@loot_" .. best] .. " »")
      Fire("@loot_" .. best)
    end)
  end
end

-- Métier : seulement aux paliers, et seulement pour un vrai métier
local CAPS = { [75] = true, [150] = true, [225] = true, [300] = true }

local function IsProfession(skillName)
  if not GetNumSkillLines or not GetSkillLineInfo then return true end
  local header
  for i = 1, GetNumSkillLines() do
    local name, isHeader = GetSkillLineInfo(i)
    if isHeader then header = name
    elseif name == skillName then
      return header == TRADE_SKILLS or header == SECONDARY_SKILLS
        or header == "Professions" or header == "Secondary Skills"
    end
  end
  return false
end

local function OnSkill(msg)
  local value = tonumber(msg:match("(%d+)%D*$"))
  if not value or not CAPS[value] then return end
  local pattern = ToPattern(SKILL_RANK_UP)          -- "Your skill in %s has increased to %d."
  local skill = pattern and msg:match(pattern)
  if skill and not IsProfession(skill) then return end
  Fire("@prof_" .. value)
end

local function OnUnitLevel(unit)
  if not unit or not (unit:find("^party%d") or unit:find("^raid%d")) then return end
  local guid = UnitGUID(unit)
  local lvl = UnitLevel(unit)
  if not guid or not lvl or lvl <= 0 then return end
  local known = allyLevels[guid]
  allyLevels[guid] = lvl
  if known and lvl > known and not UnitIsUnit(unit, "player") then Fire("@lvl_ally") end
end

local function ScanGroupLevels()
  local unit = IsInRaid() and "raid" or "party"
  local n = IsInRaid() and GetNumGroupMembers() or GetNumSubgroupMembers()
  for i = 1, n do
    local u = unit .. i
    local guid = UnitGUID(u)
    if guid then allyLevels[guid] = allyLevels[guid] or UnitLevel(u) end
  end
end

-- ---------- Branchement ----------
local f = CreateFrame("Frame")
for _, e in ipairs({ "UNIT_COMBAT", "UNIT_HEALTH", "PLAYER_TARGET_CHANGED",
  "PLAYER_REGEN_DISABLED", "PLAYER_LEVEL_UP", "UNIT_LEVEL", "GROUP_ROSTER_UPDATE",
  "CHAT_MSG_LOOT", "QUEST_TURNED_IN", "CHAT_MSG_SKILL", "PLAYER_LOGIN",
  "LOSS_OF_CONTROL_ADDED", "LOSS_OF_CONTROL_UPDATE", "UNIT_FLAGS" }) do
  pcall(f.RegisterEvent, f, e)
end

f:SetScript("OnEvent", function(_, event, a1, a2, a3)
  if event == "UNIT_COMBAT" then OnUnitCombat(a1, a2, a3)
  elseif event == "LOSS_OF_CONTROL_ADDED" or event == "LOSS_OF_CONTROL_UPDATE" then OnLossOfControl()
  elseif event == "UNIT_FLAGS" then CheckCharm(a1)
  elseif event == "UNIT_HEALTH" then if a1 == "target" then CheckTarget() end
  elseif event == "PLAYER_TARGET_CHANGED" then deadDone, lowDone = false, false; CheckTarget()
  elseif event == "PLAYER_REGEN_DISABLED" then Fire("@first_blood")
  elseif event == "PLAYER_LEVEL_UP" then Fire("@lvl_self")
  elseif event == "UNIT_LEVEL" then OnUnitLevel(a1)
  elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_LOGIN" then
    if event == "PLAYER_LOGIN" then
      local lib = S().lib
      local old = lib["@prof_cap"]
      if old then
        for _, cap in ipairs({ 75, 150, 225, 300 }) do
          local key = "@prof_" .. cap
          if not lib[key] then
            local copy = { list = {} }
            for i, e in ipairs(old.list or {}) do
              local c = {} for k, v in pairs(e) do c[k] = v end
              copy.list[i] = c
            end
            lib[key] = copy
          end
        end
        lib["@prof_cap"] = nil
      end
    end
    ScanGroupLevels()
  elseif event == "CHAT_MSG_LOOT" then OnLoot(a1)
  elseif event == "QUEST_TURNED_IN" then Fire("@quest")
  elseif event == "CHAT_MSG_SKILL" then OnSkill(a1)
  end
end)
