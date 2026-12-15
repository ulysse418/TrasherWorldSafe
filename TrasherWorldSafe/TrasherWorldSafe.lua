-- TrasherWorldSafe v6
-- Gestionnaire d'emotes liées aux attaques.
--  * Emotes du jeu (/rire, /poulet...) : visibles par tous
--  * Emotes custom : canal privé, seulement entre joueurs qui se sont acceptés
--  * Une échelle à 4 niveaux : Vanilla (aucune custom), Casual Vulgarity, Vulgar Warrior, Dung Eater
--  * Contrat (réaccepté à chaque démarrage) + chuchotement de consentement
--  * Liste de mots qui remonte le niveau des emotes mal étiquetées
--  * Témoin, avertissements partagés (jamais de blocage), droit de réponse, logs
--  * Distance maximale, limite de 20 s, anti-spam automatique
-- Toutes les protections sont appliquées CHEZ LE RECEVEUR.

local ADDON, ns = ...
local L = ns.L
local PREFIX = "TrasherWS"
C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)

local TIERS, WORDS = ns.TIERS, ns.WORDS
local LEVELS = {}
for i = 0, 3 do LEVELS[i] = TIERS[i].name end

local CONTRACT_VERSION = 5   -- v5 : contrat revu, Vanilla = aucune custom, déclaration 18+
local CONTRACT_DAYS    = 7   -- le contrat (et le questionnaire) reviennent aux 7 jours
local MIN_DELAY        = 1   -- délai technique : évite les doublons et la limite des messages d'addon
                             -- (le rythme, c'est le hasard des fréquences ; le filtre est chez le receveur)
local CHANCE           = 20  -- pour les anciennes macros Em()
local PUBLIC_DELAY     = 300 -- public : une fois aux 5 minutes
local ABUSE_WINDOW, ABUSE_MAX = 30, 12  -- plus de 12 emotes en 30 s d'une même personne = abus (sourdine 5 min)
local RX_SPAM_DELAY    = 20  -- option anti-spam du receveur : 1 emote aux 20 s par joueur
local INVITE_MAX       = 3
local INVITE_WINDOW    = 600
local LOG_DAYS         = 30  -- logs et avertissements gardés 30 jours
local LOG_MAX          = 300
local WARN_WITNESSES   = 2   -- témoins différents avant d'afficher un ⚠ partagé
local WITNESS_PER_HOUR = 3   -- fenêtres de témoin max par heure (anti-fatigue)

-- ---------- Contrat ----------
local CONTRACT_FR = [[
|cffff8800CONTRAT D'UTILISATION — TrasherWorldSafe (vX)|r

|cffffd1001. Ce que c'est.|r Des emotes et des sons pour tout le monde, et un espace d'humour cru entre adultes consentants. Ce n'est pas un free-for-all, et ce n'est pas une place pour se faire choquer contre son gré.
|cffffd1002. Âge.|r Les emotes custom (texte écrit par les joueurs) demandent de déclarer avoir 18 ans ou plus, peu importe leur registre, parce que personne ne peut garantir qu'une étiquette est honnête. C'est une déclaration sur l'honneur.
|cffffd1003. Consentement.|r Aucune emote custom ne passe sans invitation acceptée. Tu choisis ton registre de langue (Vanilla, Casual Vulgarity, Vulgar Warrior ou Dung Eater), et tu peux le baisser, te retirer (/tw leave) ou bloquer (/tw block) en tout temps.
|cffffd1004. L'esprit.|r Si t'es capable de rire de toi-même, t'as le droit de rire de tout, mais pas avec tout le monde.
|cffffd1005. Pas de cible.|r On ne vise jamais un joueur qui ne fait pas partie de l'échange, ni un joueur qu'on sait mineur.
|cffffd1006. Étiquettes honnêtes.|r Chaque emote doit porter son vrai registre de langue. Mal étiqueter exprès, c'est un abus. Les emotes envoyées et reçues sont gardées dans un log des deux côtés pendant 30 jours.
|cffffd1007. Les règles de Blizzard s'appliquent toujours.|r Cet addon ne protège personne contre les sanctions pour harcèlement, propos haineux ou contenu interdit, et n'enlève à personne le droit de signaler.
|cffffd1008. Responsabilité.|r En acceptant, tu sais dans quoi tu t'embarques. L'erreur est humaine : une emote mal étiquetée, ça arrive, et un désaccord se règle d'abord entre les personnes concernées. Par contre, importuner quelqu'un exprès est interdit.
]]

local CONTRACT_EN = [[
|cffff8800TERMS OF USE — TrasherWorldSafe (vX)|r

|cffffd1001. What it is.|r Emotes and sounds for everyone, and a space for crude humor between consenting adults. Not a free-for-all, and not a place to get shocked against your will.
|cffffd1002. Age.|r Custom emotes (text written by players) require declaring that you are 18 or older, whatever their level, because nobody can guarantee a label is honest. It's a declaration on your honor.
|cffffd1003. Consent.|r No custom emote gets through without an accepted invite. You pick your language level (Vanilla, Casual Vulgarity, Vulgar Warrior or Dung Eater), and you can lower it, leave (/tw leave) or block (/tw block) at any time.
|cffffd1004. The spirit.|r If you can laugh at yourself, you can laugh at anything, but not with everyone.
|cffffd1005. No targets.|r Never aim at a player who isn't part of the exchange, or at a player you know is a minor.
|cffffd1006. Honest labels.|r Every emote must carry its real language level. Mislabeling on purpose is abuse. Sent and received emotes are logged on both sides for 30 days.
|cffffd1007. Blizzard's rules still apply.|r This addon doesn't protect anyone from penalties for harassment, hate speech or prohibited content, and doesn't take away anyone's right to report.
|cffffd1008. Responsibility.|r By accepting, you know what you're signing up for. To err is human: a mislabeled emote happens, and disagreements are first settled between the people involved. Harassment, however, is forbidden.
]]
-- Le numéro affiché dans le titre suit toujours CONTRACT_VERSION
CONTRACT_FR = CONTRACT_FR:gsub("%(vX%)", "(v" .. CONTRACT_VERSION .. ")")
CONTRACT_EN = CONTRACT_EN:gsub("%(vX%)", "(v" .. CONTRACT_VERSION .. ")")

local me
local last, lastPublic, lastGame = 0, -PUBLIC_DELAY, -3600
local lastFrom, lastShownFrom, lastShownAt, invites = {}, {}, {}, {}
local idCounter = 0

-- ---------- Réglages ----------
-- PAR PERSONNAGE (TWS_Char) : le grimoire d'emotes et les contacts TWS
-- (comme une vieille liste d'amis : on ajoute un perso, pas un compte).
-- Au niveau du compte (TWS_Settings) : contrat, registre, déclaration,
-- blocages, kills et réglages.
local svLoaded = false
local function DeepCopy(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = DeepCopy(v) end
  return c
end

local function S()
  TWS_Settings = TWS_Settings or {}
  local s = TWS_Settings
  if svLoaded then
    -- Ancienne bibliothèque commune : gardée comme modèle, copiée une fois
    -- dans chaque perso à sa première connexion avec cette version.
    if s.lib and not s.libPerChar then
      s.sharedLib = s.lib
      s.libPerChar = true
    end
    TWS_Char = TWS_Char or {}
    if not TWS_Char.lib then TWS_Char.lib = DeepCopy(s.sharedLib) or {} end
    s.lib = TWS_Char.lib
    -- Contacts : les anciens contacts du compte vont au premier perso qui se
    -- connecte avec cette version (les autres persos commencent vides).
    if not TWS_Char.friends then
      if not s.friendsPerChar then
        TWS_Char.friends   = s.friends or {}
        TWS_Char.pending   = s.pending or {}
        TWS_Char.reconsent = s.reconsent or {}
        s.friendsPerChar = true
      else
        TWS_Char.friends, TWS_Char.pending, TWS_Char.reconsent = {}, {}, {}
      end
    end
    TWS_Char.pending = TWS_Char.pending or {}
    TWS_Char.reconsent = TWS_Char.reconsent or {}
    s.friends, s.pending, s.reconsent = TWS_Char.friends, TWS_Char.pending, TWS_Char.reconsent
  end
  s.friends   = s.friends or {}     -- consentement mutuel : clé -> nom
  s.pending   = s.pending or {}     -- invitations envoyées
  s.block     = s.block or {}
  s.range     = s.range or 40
  s.lib       = s.lib or {}         -- bibliothèque d'emotes (gestionnaire)
  s.reconsent = s.reconsent or {}
  s.sentLog   = s.sentLog or {}     -- emotes envoyées
  s.recvLog   = s.recvLog or {}     -- emotes reçues
  s.incidents = s.incidents or {}   -- clé envoyeur -> { incidents confirmés par toi }
  s.flagsOnMe = s.flagsOnMe or {}   -- tes emotes classées trompeuses par un témoin
  s.witnessQueue = s.witnessQueue or {}
  return s
end

local function Key(name)   return Ambiguate(name, "short"):lower() end
local function Short(name) return Ambiguate(name, "short") end
local function Print(m) print(L["|cffff8800TrasherWorldSafe|r : "] .. m) end

-- ---------- Journal de test (debug) et statistiques de session ----------
-- Couleurs : vert = ça marche, orange = retenu/à surveiller, rouge = problème.
local LOG_STYLE = {
  ok   = { "33ff33", "[OK]" },
  warn = { "ffaa00", "[!]" },
  err  = { "ff3333", L["[ERREUR]"] },
  info = { "999999", "" },
}
ns.OnRelocalize(function()
  LOG_STYLE.err[2] = ns.Tr(LOG_STYLE.err[2])
  ns.TrTable(StaticPopupDialogs.TWS_BUGREPORT, { text = true, button1 = true, button2 = true })
end)
local stats = { fired = {}, sent = 0, received = 0, refused = 0, blocked = 0, start = date("%H:%M") }
ns.stats = stats
local errShown = {}

-- kind : "ok", "warn", "err" ou "info". Les erreurs s'affichent toujours
-- (une fois par type et par session), le reste seulement en mode débogage.
local function Log(kind, m, errKey)
  local st = LOG_STYLE[kind] or LOG_STYLE.info
  local line = "|cff" .. st[1] .. L["[TW] "] .. (st[2] ~= "" and (st[2] .. " ") or "") .. m .. "|r"
  local debug = TWS_Settings and TWS_Settings.debug
  if debug then
    print(line)
  elseif kind == "err" and errKey and not errShown[errKey] then
    errShown[errKey] = true
    print(line)
    print(L["|cffff3333[TW]|r tape |cffffffff/tw rapport|r et envoie une capture au développeur."])
  end
end
ns.Log = Log
local function Secret(v) return issecretvalue and issecretvalue(v) end
ns.Secret = Secret

-- Les messages d'addon peuvent être bloqués (en donjon, sur certaines cartes) :
-- on n'insiste pas, on le note en débogage.
local function Send(msg, name)
  local ok, err = pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, "WHISPER", name)
  if not ok or err == false then
    stats.refused = stats.refused + 1
    stats.refusedWhere = GetRealZoneText()
    Log("err", L["message privé refusé par le jeu à "] .. tostring(GetRealZoneText()) ..
      L[" (donjon ou zone restreinte ?) : les emotes custom ne passent pas ici."], "refused")
  else
    stats.sent = stats.sent + 1
  end
end
local function Fr() return ns.IsFr() end
local function Tag(l) return LEVELS[tonumber(l) or 3] or "?" end

local function Questionnaired() return S().tier ~= nil end

-- ---------- Logs ----------
local function Prune(list)
  local cutoff = time() - LOG_DAYS * 86400
  local out = {}
  for _, e in ipairs(list) do if (e.t or 0) >= cutoff then out[#out + 1] = e end end
  while #out > LOG_MAX do table.remove(out, 1) end
  return out
end

local function PruneAll()
  local s = S()
  s.sentLog = Prune(s.sentLog)
  s.recvLog = Prune(s.recvLog)
  for k, list in pairs(s.incidents) do
    s.incidents[k] = Prune(list)
    if #s.incidents[k] == 0 then s.incidents[k] = nil end
  end
  local cutoff = time() - LOG_DAYS * 86400
  for id, f in pairs(s.flagsOnMe) do if (f.t or 0) < cutoff then s.flagsOnMe[id] = nil end end
end

local function NewId()
  idCounter = idCounter + 1
  return string.format("%x%02x", time(), idCounter % 256)
end

-- ---------- Détection par mots-clés ----------
local function Normalize(t)
  t = t:lower():gsub("[%p%d]", " "):gsub("%s+", " ")
  return " " .. t .. " "
end

-- Renvoie le niveau le plus haut trouvé par la liste de mots (0 si rien)
local function Detect(text)
  local found = 0
  local norm, raw = Normalize(text), text:lower()
  -- Exceptions : mots composés moins crus que ce qu'ils contiennent
  -- (« dickhead » contient « dick », mais c'est une insulte Vulgar Warrior)
  for w, lvl in pairs(ns.WORD_EXCEPTIONS or {}) do
    local lw = w:lower()
    if raw:find(lw, 1, true) or norm:find(Normalize(w), 1, true) then
      found = math.max(found, lvl)
      raw = raw:gsub(lw:gsub("%p", "%%%0"), " ")
      norm = norm:gsub(Normalize(w):gsub("%p", "%%%0"), " ")
    end
  end
  for lvl = 3, 1, -1 do
    for _, w in ipairs(WORDS[lvl] or {}) do
      local hit
      if w:sub(1, 1) == "*" then hit = raw:find(w:sub(2):lower(), 1, true)
      else hit = norm:find(Normalize(w), 1, true) end
      if hit then return math.max(lvl, found) end
    end
  end
  return found
end

-- Niveau effectif : le déclaré, remonté si la liste de mots trouve plus cru
local function Effective(lvl, detected)
  lvl = math.max(tonumber(lvl) or 3, 1)   -- une emote custom n'est jamais Vanilla
  if detected > lvl then return detected, true end
  return lvl, false
end

-- Mode stream : tout est plafonné à Casual Vulgarity (custom sans vulgarité),
-- sans toucher à ton vrai niveau. Vanilla = aucune emote custom.
local function Streaming() return S().stream == true end
-- Emotes custom (n'importe quel registre : une étiquette peut mentir) seulement
-- après une déclaration 18+. Sans elle : sons et emotes du jeu seulement.
local function Adult() return S().adult == true end
ns.Adult = Adult
local function MaxTier()
  if not Adult() then return 0 end
  if Streaming() then return math.min(S().tier or 0, 1) end
  return S().tier or 0
end
local function Allowed(lvl) return lvl <= MaxTier() end
ns.Streaming = Streaming

-- ---------- Position ----------
local function MyPos()
  local ok, y, x, _, inst = pcall(UnitPosition, "player")
  if ok and y and not Secret(y) and not Secret(x) then return inst, x, y end
  local _, _, _, _, _, _, _, inst2 = GetInstanceInfo()
  return inst2, nil, nil
end

-- ---------- Affichage ----------
local function WarnCount(k)
  local list = S().incidents[k]
  return list and #list or 0
end

-- Style d'une emote custom, selon le début du texte :
--   "/crie ..." ou "/y ..."  -> comme un cri  : « Nom crie : ... », couleur du canal Crier
--   "/dire ..." ou "/s ..."  -> comme un dire : « Nom dit : ... »,  couleur du canal Dire
--   sinon                    -> comme un /e   : « Nom ... »,        couleur des emotes
local STYLES = {
  yell = { "crie", "crier", "cri", "y", "yell" },
  say  = { "dire", "dit", "s", "say" },
}
ns.STYLE_PREFIX = { yell = "/crie ", say = "/dire " }
local function Style(text)
  local cmd, rest = text:match("^%s*/(%S+)%s*(.*)$")
  if cmd then
    cmd = cmd:lower()
    for style, list in pairs(STYLES) do
      for _, c in ipairs(list) do if cmd == c then return style, rest end end
    end
  end
  return "emote", text
end
ns.Style = Style

-- Texte venu d'un autre joueur : on neutralise les codes de mise en forme
-- de WoW (|c couleur, |H lien, |T image, |A atlas, |K...) en doublant les
-- barres verticales (« || » s'affiche comme une simple barre), et on retire
-- les sauts de ligne et caractères de contrôle (faux messages sur deux lignes).
-- Seule exception : un vrai lien d'objet (|c...|Hitem:...|h[Nom]|h|r), pour
-- les mots-clés {arme}. Il est gardé tel quel, tout le reste est neutralisé.
local LINK_PATTERNS = {
  "|c%x%x%x%x%x%x%x%x|Hitem:[^|]+|h%[[^%]|]+%]|h|r",
  "|cn[%w_]+:|Hitem:[^|]+|h%[[^%]|]+%]|h|r",
}
local function Safe(t)
  if type(t) ~= "string" then return "" end
  t = t:gsub("%c", " ")
  local links = {}
  for _, pat in ipairs(LINK_PATTERNS) do
    t = t:gsub(pat, function(l) links[#links + 1] = l return "\1" .. #links .. "\1" end)
  end
  t = t:gsub("|", "||")
  return (t:gsub("\1(%d+)\1", function(i) return links[tonumber(i)] end))
end
-- Lien d'objet -> simple [Nom] (quand le message serait trop long)
local function StripLinks(t)
  return (t:gsub("|c[^|]*|Hitem:[^|]+|h(%[[^%]|]+%])|h|r", "%1"))
end
ns.Safe = Safe

local function Show(name, text, k, isPreview)
  local warn = (k and WarnCount(k) > 0) and L["|cffff4040(!)|r "] or ""
  local style, body = Style(text)
  local line, c
  if style == "yell" then
    c = ChatTypeInfo["YELL"]
    line = (CHAT_YELL_GET and CHAT_YELL_GET:format(name) or (name .. L[" crie : "])) .. body
  elseif style == "say" then
    c = ChatTypeInfo["SAY"]
    line = (CHAT_SAY_GET and CHAT_SAY_GET:format(name) or (name .. L[" dit : "])) .. body
  else
    c = ChatTypeInfo["EMOTE"]
    line = name .. " " .. body
  end
  c = c or { r = 1, g = 0.5, b = 0.25 }
  DEFAULT_CHAT_FRAME:AddMessage(warn .. L["[TW] "] .. line, c.r, c.g, c.b)
  -- Cri ou parole : bulle au-dessus de la tête, visible seulement ici
  if (style == "yell" or style == "say") and ns.ShowBubble and not isPreview then
    ns.ShowBubble(name, body, c, name == me)
  end
end

-- ---------- Consentement (vrai chuchotement, enregistré par le serveur) ----------
local function ConsentWhisper(name)
  SendChatMessage(string.format(
    L["[TrasherWorldSafe] I have read and accepted the TWS terms of use (v%d) "] ..
    L["and I consent to receive your TWS emotes up to language level: %s. (%s)"],
    CONTRACT_VERSION, LEVELS[Adult() and S().tier or 0], date("%Y-%m-%d")), "WHISPER", nil, name)
end

-- Appelé par l'écran de choix : si le niveau monte, nouveau consentement à venir
function ns.SetTier(t)
  local s = S()
  if t > 0 and not Adult() then t = 0 end
  local old = s.tier
  s.tier = t
  if old and t > old then
    for k in pairs(s.friends) do s.reconsent[k] = true end
  end
end

-- ---------- Contrat ----------
-- Le contrat est réaccepté au premier lancement, aux 7 jours, et quand son
-- texte change (CONTRACT_VERSION). Sinon, l'addon est inactif.
local function Active()
  local s = S()
  return s.contract == CONTRACT_VERSION and s.contractTime ~= nil
    and (time() - s.contractTime) < CONTRACT_DAYS * 86400
end

local function Backdrop(f)
  f:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
  })
end
ns.Backdrop = Backdrop

-- Toutes les fenêtres TWS sont dans la même strate (DIALOG). Sans ça, les
-- boutons et textes d'une fenêtre en arrière-plan passent par-dessus le fond
-- de celle d'en avant (les niveaux des enfants se chevauchent). Une fenêtre
-- « toplevel » est remontée au complet (avec ses enfants) quand on clique
-- dessus ou qu'on l'ouvre.
local function Toplevel(f)
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:HookScript("OnShow", function(self) self:Raise() end)
  f:HookScript("OnMouseDown", function(self) self:Raise() end)
end
ns.Toplevel = Toplevel

local contract
local function OpenContract()
  if not contract then
    contract = CreateFrame("Frame", "TWSContract", UIParent,
      BackdropTemplateMixin and "BackdropTemplate" or nil)
    contract:SetSize(500, 520)
    contract:SetPoint("CENTER")
    contract:SetFrameStrata("DIALOG")
    contract:EnableMouse(true)
    Toplevel(contract)
    Backdrop(contract)
    local text = contract:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", 26, -26)
    text:SetWidth(448)
    text:SetJustifyH("LEFT")
    text:SetSpacing(3)
    text:SetText(Fr() and CONTRACT_FR or CONTRACT_EN)

    local yes = CreateFrame("Button", nil, contract, "UIPanelButtonTemplate")
    yes:SetSize(150, 26)
    yes:SetPoint("BOTTOMLEFT", 70, 22)
    yes:SetText(Fr() and "J'accepte" or L["I accept"])
    yes:SetScript("OnClick", function()
      local s = S()
      s.contract = CONTRACT_VERSION
      s.contractTime = time()
      s.refused = nil
      contract:Hide()
      Print(L["contrat accepté pour "] .. CONTRACT_DAYS .. L[" jours."])
      -- Explication + questionnaire + choix du registre, à chaque acceptation
      -- du contrat (premier lancement, aux 7 jours, nouveau contrat)
      -- Le questionnaire revient chaque semaine jusqu'à un sans-faute ; ensuite
      -- on laisse le joueur tranquille (sauf étiquettes trompeuses confirmées)
      if s.quizPassed then
        if not s.tier and ns.OpenQuestionnaire then ns.OpenQuestionnaire() end
      elseif ns.OpenQuiz then ns.OpenQuiz()
      elseif ns.OpenQuestionnaire then ns.OpenQuestionnaire() end
    end)

    local no = CreateFrame("Button", nil, contract, "UIPanelButtonTemplate")
    no:SetSize(150, 26)
    no:SetPoint("BOTTOMRIGHT", -70, 22)
    no:SetText(Fr() and L["Je refuse"] or L["I decline"])
    no:SetScript("OnClick", function()
      local s = S()
      s.contract = nil
      s.refused = true
      contract:Hide()
      Print(L["addon inactif : tu ne recevras et n'enverras aucune emote trash. /tw contrat pour le relire."])
    end)
  end
  contract:Show()
end

-- ---------- Blocage ----------
-- Blocage automatique (spam) : temporaire, 5 minutes, et le joueur reste
-- ton contact. Blocage manuel (/tw block) : permanent, retire le contact.
local AUTO_BLOCK_TIME = 300
local function Muted(k)
  local s = S()
  local u = s.muted and s.muted[k]
  if not u then return false end
  if time() >= u then s.muted[k] = nil return false end
  return true
end
ns.Muted = Muted

local function Block(k, name, auto, quiet)
  local s = S()
  if auto then
    s.muted = s.muted or {}
    s.muted[k] = time() + AUTO_BLOCK_TIME
    local msg = name .. L[" est ignoré 5 minutes (spam). "] .. L["/tw unblock "] .. name .. L[" pour annuler.|r"]
    if quiet then Log("warn", msg) else Print("|cffff4040" .. msg) end
    C_Timer.After(AUTO_BLOCK_TIME + 1, function()
      if not Muted(k) and s.friends[k] then
        if quiet then Log("info", name .. L[" n'est plus ignoré."]) else Print(name .. L[" n'est plus ignoré."]) end
      end
    end)
    return
  end
  s.block[k] = name
  s.friends[k] = nil
  s.pending[k] = nil
  if s.muted then s.muted[k] = nil end
  Print(name .. L[" bloqué."])
end

-- ---------- Connexions en ligne ----------
local function RefreshGuild()
  if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
  elseif GuildRoster then GuildRoster() end
end

-- Amis mutuels joignables. sameZone = true : seulement ceux dans ta zone.
local function Connections(sameZone)
  local s, t, zone = S(), {}, GetRealZoneText()
  local function add(name, z)
    if not name then return end
    if sameZone and z and z ~= zone then return end
    local k = Key(name)
    if s.friends[k] and not s.block[k] then t[k] = s.friends[k] end
  end
  local unit = IsInRaid() and "raid" or "party"
  local count = IsInRaid() and GetNumGroupMembers() or GetNumSubgroupMembers()
  for i = 1, count do add(UnitName(unit .. i)) end
  if IsInGuild() then
    for i = 1, GetNumGuildMembers() do
      local name, _, _, _, _, z, _, _, online = GetGuildRosterInfo(i)
      if online then add(name, z) end
    end
  end
  for i = 1, C_FriendList.GetNumFriends() do
    local f = C_FriendList.GetFriendInfoByIndex(i)
    if f and f.connected then add(f.name, f.area) end
  end
  return t
end

-- ---------- Invitations ----------
local function InviteText(name, k)
  local lines = { name .. L[" t'invite dans TrasherWorldSafe."] }
  local n = WarnCount(k)
  if n > 0 then lines[#lines + 1] = L["|cffff4040(!) Tu as toi-même confirmé "] .. n .. L[" étiquette(s) trompeuse(s) de cette personne.|r"] end
  lines[#lines + 1] = L["Ses emotes pourront s'afficher chez toi, jusqu'à ton registre de langue ("] .. LEVELS[Adult() and S().tier or 0] .. L["). Accepter ?"]
  return table.concat(lines, "\n")
end

StaticPopupDialogs["TWS_INVITE"] = {
  text = "%s",
  button1 = ACCEPT,
  button2 = DECLINE,
  OnAccept = function(_, data)
    S().friends[data.key] = data.name
    Send("ACC", data.name)
    ConsentWhisper(data.name)
    S().reconsent[data.key] = nil
    Print(L["t'as accepté "] .. data.name .. ".")
    if ns.RefreshContacts then ns.RefreshContacts() end
  end,
  OnCancel = function(_, data) Send("DEC", data.name) end,
  timeout = 60,
  whileDead = true,
  hideOnEscape = true,
  preferredIndex = 3,
}

-- ---------- Avertissements partagés ----------
-- On demande à TES connexions si elles ont confirmé des étiquettes trompeuses
-- de cette personne. Ce n'est que de l'information : jamais de blocage.
local queries = {}   -- clé -> { name, witnesses = {témoin = {n, reply}}, t }

local function AskAbout(name)
  local k = Key(name)
  queries[k] = { name = name, witnesses = {}, t = GetTime() }
  local local_n = WarnCount(k)
  if local_n > 0 then queries[k].witnesses[me:lower()] = { n = local_n } end
  for ck, cname in pairs(Connections(false)) do
    if ck ~= k then Send("Q|" .. k, cname) end
  end
  C_Timer.After(4, function()
    local q = queries[k]
    if not q then return end
    local count, total, reply = 0, 0, nil
    for _, w in pairs(q.witnesses) do
      count = count + 1
      total = total + w.n
      reply = reply or w.reply
    end
    if count >= WARN_WITNESSES then
      Print(L["|cffff4040(!) "] .. q.name .. " : " .. total .. L[" étiquette(s) trompeuse(s) confirmée(s) par "] ..
        count .. L[" témoins différents (30 derniers jours).|r Ce n'est qu'une information, c'est toi qui décides."])
      if reply then Print(L["Réponse de "] .. q.name .. " : « " .. Safe(reply) .. " »") end
    elseif count == 1 then
      Print(q.name .. L[" : un seul témoin a signalé quelque chose. Pas assez pour un avertissement."])
    end
    queries[k] = nil
  end)
end
ns.AskAbout = AskAbout

-- ---------- Témoin ----------
-- Appelé par la fenêtre de témoin quand tu as classé une emote suspecte.
function ns.WitnessResult(item, lvl)
  local s = S()
  for _, r in ipairs(s.recvLog) do
    if r.id == item.id and Key(r.from) == item.k then r.judged = lvl end
  end
  if lvl > item.lvl then
    s.incidents[item.k] = s.incidents[item.k] or {}
    table.insert(s.incidents[item.k], {
      id = item.id, t = time(), declared = Tag(item.lvl), judged = Tag(lvl), text = item.text,
    })
    Send("N|" .. item.id .. "|" .. lvl, item.from)
    Print(L["merci. Étiquette trompeuse confirmée pour "] .. Short(item.from) .. ".")
  else
    Print(L["merci. Étiquette jugée correcte : rien n'est retenu contre "] .. Short(item.from) .. ".")
  end
end

local witnessShownAt = {}
local function NextWitness()
  local s = S()
  if Streaming() then return end   -- jamais de fenêtre de témoin pendant un stream
  if InCombatLockdown() or #s.witnessQueue == 0 or not ns.OpenWitness then return end
  if ns.WitnessOpen and ns.WitnessOpen() then return end
  local now, recent = time(), 0
  for _, t in ipairs(witnessShownAt) do if now - t < 3600 then recent = recent + 1 end end
  if recent >= WITNESS_PER_HOUR then return end
  table.insert(witnessShownAt, now)
  ns.OpenWitness(table.remove(s.witnessQueue, 1))
end
ns.NextWitness = NextWitness

-- ---------- Déclenchement des emotes ----------
local function SpellName(x)
  if not x then return nil end
  if C_Spell and C_Spell.GetSpellInfo then
    local ok, info = pcall(C_Spell.GetSpellInfo, x)
    if ok and type(info) == "table" and info.name then return info.name end
    if ok and type(info) == "string" then return info end
  end
  if GetSpellInfo then
    local ok, name = pcall(GetSpellInfo, x)
    if ok and name then return name end
  end
  return nil
end
ns.SpellName = SpellName

-- %t = nom de la cible, SEULEMENT si c'est un PNJ (point 5 du contrat)
local function Sub(text)
  if not text or text == "" then return nil end
  if text:find("%%t") then
    local n
    if UnitExists("target") and not UnitIsPlayer("target") then n = UnitName("target") end
    -- En combat, le nom d'un PNJ peut être une valeur secrète : on ne l'utilise pas
    if not n or Secret(n) then n = Fr() and L["son adversaire"] or L["his opponent"] end
    text = text:gsub("%%t", (n:gsub("%%", "%%%%")))
  end
  -- {arme} = main droite, {maingauche} = main gauche, {arme:mod} = main
  -- gauche si une touche Maj/Ctrl/Alt est enfoncée (comme [mod]17;16)
  if text:find("{") then
    local function Link(slot)
      local l = GetInventoryItemLink and GetInventoryItemLink("player", slot)
      if not l or Secret(l) then return L["ses mains nues"] end
      return l
    end
    local mod = IsModifierKeyDown and IsModifierKeyDown()
    local subs = {
      ["arme:mod"] = function() return Link(mod and 17 or 16) end,
      ["weapon:mod"] = function() return Link(mod and 17 or 16) end,
      arme = function() return Link(16) end, weapon = function() return Link(16) end,
      maingauche = function() return Link(17) end, offhand = function() return Link(17) end,
    }
    text = text:gsub("{([%w:]+)}", function(key)
      local f = subs[key:lower()]
      return f and f() or nil
    end)
  end
  return text
end

-- ---------- Emotes du jeu : nom tapé -> jeton du jeu ----------
-- DoEmote veut le jeton anglais (ROAR, LAUGH...). Le joueur peut taper la
-- commande de son client ("/crie", "rire") : on retrouve le jeton avec les
-- listes du jeu (EMOTE1_TOKEN, EMOTE1_CMD1...), dans la langue du client.
local EMOTE_MAP
local function BuildEmoteMap()
  EMOTE_MAP = {}
  for i = 1, 3000 do
    local tok = _G["EMOTE" .. i .. "_TOKEN"]
    if tok then
      EMOTE_MAP[tok:lower()] = tok
      for j = 1, 10 do
        local cmd = _G["EMOTE" .. i .. "_CMD" .. j]
        if type(cmd) == "string" then EMOTE_MAP[(cmd:lower():gsub("^/", ""))] = tok end
      end
    end
  end
end

function ns.ResolveEmote(input)
  if not input or input == "" then return nil end
  if not EMOTE_MAP then BuildEmoteMap() end
  local key = input:lower():gsub("^%s*/", ""):gsub("%s+$", "")
  if next(EMOTE_MAP) == nil then return key:upper() end  -- listes absentes : on tente tel quel
  return EMOTE_MAP[key]
end

-- e = { trash, public, emote, cat, level }
-- Joue un son chez toi et le partage avec les joueurs TWS autour (groupe,
-- raid, guilde), si le contrat est accepté.
function ns.ShareSound(sound, groupOnly)
  if ns.PlayTWSSound then ns.PlayTWSSound(sound) end
  local inst, x, y = MyPos()
  local msg = "SND|" .. sound .. "|" .. (inst or 0) .. "|" ..
    (x and string.format("%.1f", x) or "") .. "|" .. (y and string.format("%.1f", y) or "")
  local chans = {}
  if not Active() then
    Log("warn", L["son joué chez toi seulement : accepte le contrat (/tw contrat) pour le partager."])
  elseif IsInRaid() then chans[#chans + 1] = "RAID" elseif IsInGroup() then chans[#chans + 1] = "PARTY"
  end
  if Active() and IsInGuild() and not groupOnly then chans[#chans + 1] = "GUILD" end
  for _, ch in ipairs(chans) do
    local ok = pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, ch)
    if not ok then Log("err", L["son refusé par le jeu sur le canal "] .. ch .. L[" (donjon ou zone restreinte ?)"], "snd_" .. ch) end
  end
  if #chans > 0 then Log("ok", L["son #"] .. sound .. L[" diffusé ("] .. table.concat(chans, ", ") .. ")")
  elseif Active() then Log("info", L["son #"] .. sound .. L[" joué chez toi seulement (ni groupe ni guilde)"]) end
end

-- doEmote / doSound : false pour sauter cette partie (chacune a sa propre limite)
local function Fire(e, doEmote, doSound, noGame)
  local now = GetTime()
  if doEmote == nil then doEmote = true end
  if doSound == nil then doSound = true end
  local trash = doEmote and Sub(e.trash) or nil
  local level = math.min(math.max(tonumber(e.level) or 3, 1), 3)

  if trash and Streaming() and level > 1 then
    Log("warn", L["mode stream : emote "] .. Tag(level) .. L[" non envoyée"])
    trash = nil
  end
  local sound = doSound and tonumber(e.sound) or nil
  -- Son pas encore débloqué : l'emote part, mais sans son
  if sound and ns.SoundUnlocked and not ns.SoundUnlocked(sound) then
    Log("warn", L["son #"] .. sound .. L[" pas encore débloqué ("] .. (ns.SoundRequirement(sound) or "?") .. L[") : emote sans son."])
    sound = nil
  end
  -- Visibilité : "moi" = seulement toi (rien n'est envoyé), "groupe" = tes
  -- contacts du groupe, sinon tous tes contacts proches
  if e.vis == "moi" then
    if trash then Show(me, trash) end
    if sound and ns.PlayTWSSound then ns.PlayTWSSound(sound) end
    trash, sound = nil, nil
  end
  if trash and not Adult() then
    if not ns.adultWarned then
      ns.adultWarned = true
      Print(L["|cffff4040emote custom non envoyée|r : les emotes custom demandent la déclaration 18+ (/tw registre). Les sons et les emotes du jeu marchent normalement."])
    end
    trash = nil
  end
  if trash and Active() then
    local s = S()
    local id = NewId()
    local inst, x, y = MyPos()
    -- E4 : comme E3, avec le numéro du son (0 = aucun). Le texte peut être vide (son seul).
    local payload = "E4|" .. id .. "|" .. level .. "|0|" .. (inst or 0) .. "|" ..
      (x and string.format("%.1f", x) or "") .. "|" ..
      (y and string.format("%.1f", y) or "") .. "|"
    -- Un message d'addon fait 255 octets max : liens d'objet trop longs ->
    -- simple [Nom], puis texte coupé en dernier recours
    local body = trash or ""
    if #payload + #body > 255 then body = StripLinks(body) end
    if #payload + #body > 255 then body = body:sub(1, 255 - #payload) end
    payload = payload .. body
    local to = {}
    for _, name in pairs(Connections(true)) do
      local short = Ambiguate(name, "short")
      if e.vis ~= "groupe" or UnitInParty(short) or UnitInRaid(short) then
        Send(payload, name)
        to[#to + 1] = name
      end
    end
    table.insert(s.sentLog, { id = id, t = time(), lvl = level, text = trash or "", sound = sound, to = to })
    if #to > 0 then
      Log("ok", L["emote privée envoyée à "] .. #to .. L[" contact(s) TWS : "] .. table.concat(to, ", "))
    else
      Log("warn", L["emote privée non envoyée (aucun contact TWS dans ton groupe ou ta zone)"])
      -- Explique pourquoi chaque membre du groupe n'a rien reçu
      local unit = IsInRaid() and "raid" or "party"
      local count = IsInRaid() and GetNumGroupMembers() or GetNumSubgroupMembers()
      if count == 0 then Log("warn", L["   tu n'es dans aucun groupe."]) end
      for i = 1, count do
        local n = UnitName(unit .. i)
        if n and not Secret(n) and n ~= me then
          local gk = Key(n)
          local why = s.block[gk] and L["bloqué chez toi"]
            or (not s.friends[gk] and L["absent de TES contacts TWS (l'invitation a-t-elle été acceptée des deux côtés ? /tw list)"])
            or L["contact OK"]
          Log("warn", "   " .. n .. " : " .. why)
        end
      end
    end
    if trash and Allowed(level) then Show(me, trash) end
  end
  -- Le son joue chez toi aussi (sauf si tu as coupé les sons)
  -- Sons du jeu : niveau Vanilla, entendus par TOUS les joueurs qui ont TWS
  -- autour de toi (groupe, raid, guilde dans ta zone), contacts ou pas, à
  -- condition d'avoir accepté le contrat (envoi comme réception).
  if sound then ns.ShareSound(sound, e.vis == "groupe") end

  -- Emotes du jeu (/rire, /poulet, /lick...) : visibles par tous, contenu
  -- connu et inoffensif.
  -- « Moi seul » s'applique à toute l'action : l'emote du jeu, publique par
  -- nature, ne part pas non plus
  local token = doEmote and not noGame and e.vis ~= "moi" and ns.ResolveEmote(e.emote) or nil
  if doEmote and not noGame and e.vis ~= "moi" and e.emote and e.emote ~= "" and not token then
    Log("err", L["emote du jeu inconnue : « "] .. e.emote .. L[" ». Vérifie-la dans /tw emotes."], "emote_" .. e.emote)
  end
  -- Certaines emotes du jeu (celles avec animation, comme /rire) sont bloquées
  -- par Blizzard quand un addon les lance en combat ; d'autres (/lick) passent.
  -- L'addon apprend lesquelles : une emote bloquée une fois n'est plus essayée
  -- dans la même situation (en combat, ou partout).
  local st = S()
  local inCombat = InCombatLockdown and InCombatLockdown() or false
  if token and st.gameEmoteOff then
    token = nil
  elseif token and ((st.emoteBlockedAll or {})[token] or (inCombat and (st.emoteBlockedCombat or {})[token])) then
    Log("info", L["emote du jeu « "] .. token:lower() .. L[" » non lancée : Blizzard la bloque"] ..
      (inCombat and L[" en combat"] or "") .. ".")
    token = nil
  end
  -- Plus de limite chez l'envoyeur : chaque receveur filtre (option cochée
  -- par défaut, 1 emote du jeu aux 60 s par joueur). Seul le délai technique reste.
  if token and now - lastGame >= MIN_DELAY then
    lastGame = now
    ns.lastEmoteTry = { token = token, t = GetTime(), combat = inCombat, trigger = ns.fireLabel }
    DoEmote(token)
  end

  -- Plus de texte public custom : trop de risques de drama.
  -- Seules les emotes du jeu sont publiques.
end

-- Aperçu local : rien n'est envoyé
function ns.Preview(e)
  local trash = Sub(e.trash)
  local who = me or UnitName("player")
  local level = math.max(tonumber(e.level) or 3, 1)
  if trash and Streaming() and level > 1 then
    Print(L["aperçu caché : mode stream actif ("] .. Tag(level) .. ").")
    trash = nil
  end
  if trash then
    Show(who .. L[" |cffaaaaaa(test : "] .. Tag(level) .. ")|r", trash, nil, true)
    local st, body = Style(trash)
    if (st == "yell" or st == "say") and ns.ShowBubble then
      ns.ShowBubble(who, body, ChatTypeInfo[st == "yell" and "YELL" or "SAY"] or { r = 1, g = 1, b = 1 }, true)
    end
    if Style(trash) == "emote" and trash:match("^%s*/") then
      Print(L["|cffffd100ton texte commence par « "] .. trash:match("^%s*(/%S+)") ..
        L[" », mais seuls /crie et /dire changent le style. Pour une vraie emote du jeu, utilise le champ « Emote du jeu ».|r"])
    end
    local detected = Detect(trash)
    if detected > level then
      Print(L["|cffffd100attention : la liste de mots classe ce texte au moins « "] .. Tag(detected) ..
        L[" ». Chez les autres, le registre sera remonté.|r"])
    end
  end
  if tonumber(e.sound) and ns.KnownSound then
    local snd = ns.KnownSound(e.sound)
    print(L["|cffaaaaaa[son] "] .. (snd and snd.name or ("#" .. e.sound)) .. "|r")
    pcall(PlaySound, tonumber(e.sound), "SFX")
  end
  if e.emote and e.emote ~= "" then
    local tok = ns.ResolveEmote(e.emote)
    if tok then print(L["|cffaaaaaa[emote du jeu] « "] .. e.emote .. " » → " .. tok .. "|r")
    else Print(L["|cffff3333emote du jeu inconnue : « "] .. e.emote .. L[" »|r. Essaie le nom de la commande, ex. crie, rire, lick, roar."]) end
  end
end
ns.Detect, ns.Effective = Detect, Effective

-- Ancien format : /run Em("trash", nil, niveau 0-3, délai)
function Em(trashText, publicText, level, delay)
  local now = GetTime()
  delay = math.max(delay or MIN_DELAY, MIN_DELAY)
  if now - last < delay or random(CHANCE) > 1 then return end
  last = now
  Fire({ trash = trashText, level = level })
end

-- Gestionnaire : S().lib[sort] = { freq = "combat"|3|5|10|20, list = { e, ... } }
local usedCombat = {}
-- Comparaison tolérante : sans majuscules ni accents ("Eviscération" = "Éviscération")
local ACCENTS = {
  ["à"]="a",["â"]="a",["ä"]="a",["À"]="a",["Â"]="a",["Ä"]="a",
  ["é"]="e",["è"]="e",["ê"]="e",["ë"]="e",["É"]="e",["È"]="e",["Ê"]="e",["Ë"]="e",
  ["î"]="i",["ï"]="i",["Î"]="i",["Ï"]="i",["ô"]="o",["ö"]="o",["Ô"]="o",["Ö"]="o",
  ["ù"]="u",["û"]="u",["ü"]="u",["Ù"]="u",["Û"]="u",["Ü"]="u",["ç"]="c",["Ç"]="c",
}
local function NormName(n)
  n = n:gsub("[\195\197][\128-\191]", function(ch) return ACCENTS[ch] or ch end)
  return (n:lower():gsub("^%s+", ""):gsub("%s+$", ""))
end
ns.NormName = NormName

local function FindEntry(name)
  local lib = S().lib
  if lib[name] then return lib[name], name end
  local n = NormName(name)
  for k, v in pairs(lib) do
    if NormName(k) == n then return v, k end
  end
end

local function Debug(m, kind) Log(kind or "info", m) end

-- Rareté : "combat" est la plus rare, puis 1/20, 1/10, 1/5, 1/3.
local function Rarity(f) return f == "combat" and 1000 or (tonumber(f) or 20) end

-- Lance les dés de chaque emote de l'attaque (fréquence propre à l'emote,
-- ou celle de l'attaque par défaut). Si plusieurs réussissent en même temps,
-- c'est la PLUS RARE qui passe (égalité : au hasard).
-- used = table des emotes "1 fois par combat" déjà utilisées (ou nil).
local function Roll(entry, key, used)
  local best, bestR, ties = nil, -1, 0
  for idx, e in ipairs(entry.list) do
    local f = e.freq or entry.freq
    local ok
    if f == "combat" then ok = not (used and used[key .. "#" .. idx])
    else ok = random(tonumber(f) or 20) == 1 end
    if ok then
      local r = Rarity(f)
      if r > bestR then best, bestR, ties = idx, r, 1
      elseif r == bestR then
        ties = ties + 1
        if random(ties) == 1 then best = idx end
      end
    end
  end
  if best and used and (entry.list[best].freq or entry.freq) == "combat" then
    used[key .. "#" .. best] = true
  end
  return best
end
ns.Roll, ns.Rarity = Roll, Rarity

-- Déclenche la liste d'emotes d'une clé (attaque ou événement "@...")
-- Deux limites indépendantes : les emotes (texte + emote du jeu) et les sons.
-- Un son qui part ne bloque pas une emote, et l'inverse.
local lastSound = -1000
-- Limite des sons REÇUS des joueurs hors contacts, si l'option est cochée
local function SoundDelay() return math.max(10, S().soundDelay or 60) end
local function RxLimit() return S().rxLimit ~= false end

local function Trigger(key, label)
  local entry = S().lib[key]
  label = label or key
  if not entry or not entry.list or #entry.list == 0 then return end
  local now = GetTime()
  local canEmote = now - last >= MIN_DELAY
  local canSound = now - lastSound >= MIN_DELAY
  if not canEmote and not canSound then
    Debug(label .. L[" : emotes et sons en attente (encore "] .. math.ceil(MIN_DELAY - (now - last)) ..
      " s / " .. math.ceil(MIN_DELAY - (now - lastSound)) .. " s)")
    return
  end
  local idx = Roll(entry, key, usedCombat)
  if not idx then Debug(label .. L[" : aucun jet réussi cette fois"]) return end
  local e = entry.list[idx]
  local hasEmote = (e.trash and e.trash ~= "") or (e.emote and e.emote ~= "")
  local hasSound = tonumber(e.sound) ~= nil
  local doEmote, doSound = hasEmote and canEmote, hasSound and canSound
  if not doEmote and not doSound then
    Debug(label .. L[" : emote "] .. idx .. L[" tirée, mais "] .. (hasEmote and L["les emotes"] or L["les sons"]) ..
      L[" sont en attente"])
    return
  end
  if doEmote then last = now S().lastEmoteAt = now end
  if doSound then lastSound = now end
  if not Active() and doEmote then Debug(label .. L[" : contrat non accepté, seule l'emote du jeu peut partir"], "warn") end
  stats.fired[label] = (stats.fired[label] or 0) + 1
  Debug(label .. L[" : emote "] .. idx .. L[" déclenchée"] ..
    ((hasEmote and not doEmote) and L[" (son seulement, emote en attente)"] or "") ..
    ((hasSound and not doSound) and L[" (sans le son, son en attente)"] or ""), "ok")
  ns.fireLabel = label
  Fire(e, doEmote, doSound)
  ns.fireLabel = nil
end
ns.Trigger, ns.Debug = Trigger, Debug

local function OnSpell(spellID)
  local name = SpellName(spellID)
  if not name then Debug(L["sort "] .. tostring(spellID) .. L[" : nom introuvable"], "warn") return end
  local entry, key = FindEntry(name)
  if not entry then return end   -- sort sans emote : silence, sinon trop de bruit
  if not entry.list or #entry.list == 0 then Debug(name .. L[" : aucune emote configurée"]) return end
  Trigger(key, name)
end

-- ---------- Réception ----------
-- Le message vient-il de ta portée ? Même instance obligatoire. Coordonnées :
-- dans le monde ouvert, elles sont toujours disponibles, donc un message sans
-- coordonnées y est refusé ; en instance (donjon, raid, champ de bataille),
-- Blizzard les cache aux addons, alors on accepte sur la seule instance.
local function InRange(inst, x, y)
  local mi, mx, my = MyPos()
  if tostring(mi or 0) ~= inst then return false end
  local tx, ty = tonumber(x), tonumber(y)
  if tx and ty and mx and my then
    local dx, dy = tx - mx, ty - my
    return dx * dx + dy * dy <= S().range * S().range
  end
  local ok, inInst = pcall(IsInInstance)
  return ok and inInst and true or false
end

local function OnEmote(k, sender, id, lvl, inst, x, y, text, sound)
  local s = S()
  local name = Short(sender)
  if not Adult() then return end   -- pas de déclaration 18+ : aucune emote custom
  if not s.friends[k] then return end
  if Muted(k) then return end
  local raw = text or ""
  text = Safe(raw)
  local now = GetTime()

  -- Provenance d'abord : une emote d'une autre instance ou hors de portée est
  -- ignorée sans compter pour l'anti-spam (elle n'est jamais arrivée jusqu'à toi).
  if not InRange(inst, x, y) then return end

  lvl = math.min(math.max(tonumber(lvl) or 3, 0), 3)
  local detected = Detect(raw)
  local eff, suspicious = Effective(lvl, detected)
  local shown = not s.off and Allowed(eff)

  -- Anti-spam : c'est le RYTHME d'envoi qui compte, pas ce que tu affiches.
  -- Un addon normal ne peut pas envoyer deux emotes en moins de 20 s, donc deux
  -- emotes en moins de 10 s viennent d'un addon modifié, même si ton registre
  -- ou ton option les masque. Dans ce cas, la pause se fait en silence (tu n'as
  -- rien vu, pas besoin d'un message qui parle de spam invisible).
  -- Abus : c'est le RYTHME d'envoi qui compte, pas ce que tu affiches. Le hasard
  -- des fréquences ne dépasse pas ce seuil en jeu normal ; au-delà, c'est un
  -- addon modifié ou une macro qui spamme : sourdine 5 min (en silence si tu
  -- n'as rien vu).
  local hist = lastFrom[k]
  if type(hist) ~= "table" then hist = {} lastFrom[k] = hist end
  local kept = {}
  for _, t in ipairs(hist) do if now - t < ABUSE_WINDOW then kept[#kept + 1] = t end end
  kept[#kept + 1] = now
  lastFrom[k] = kept
  if #kept > ABUSE_MAX and not s.noAutoMute then
    lastFrom[k] = nil
    Block(k, name, true, not (shown or lastShownFrom[k]))
    return
  end
  -- Option du receveur (décochée par défaut) : 1 emote aux 20 s par joueur
  if s.rxAntiSpam and shown and lastShownAt[k] and now - lastShownAt[k] < RX_SPAM_DELAY then
    shown = false
  end
  if shown then lastShownAt[k] = now end
  lastShownFrom[k] = shown

  if s.reconsent[k] then s.reconsent[k] = nil; ConsentWhisper(sender) end

  table.insert(s.recvLog, {
    id = id, t = time(), from = name, lvl = lvl, text = text,
    suspicious = suspicious or nil, shown = shown,
  })

  stats.received = stats.received + 1
  if shown and text ~= "" then Show(name, text, k) end
  -- Son : seulement s'il est dans TON jukebox, et si l'emote t'est permise
  sound = tonumber(sound)
  if shown and sound and sound > 0 and ns.KnownSound then
    if ns.KnownSound(sound) then ns.PlayTWSSound(sound)
    else Log("warn", name .. L[" a joué un son (#"] .. sound .. L[") qui n'est pas dans ton jukebox : ignoré."]) end
  end

  -- Étiquette suspecte : on te demande de la classer, seulement si tu as pu
  -- la voir (on ne t'impose jamais un contenu au-dessus de ton niveau).
  if suspicious and shown and text ~= "" then
    table.insert(s.witnessQueue, { id = id, k = k, from = sender, lvl = lvl, text = text, detected = detected })
    C_Timer.After(1, NextWitness)
  end
end

local lastSoundFrom = {}
local lastSoundId, SOUND_DUP_WINDOW = {}, 10
local function OnSound(msg, sender)
  local s = S()
  local k = Key(sender)
  -- Il faut au minimum avoir accepté le contrat pour entendre les sons des autres
  if not Active() then return end
  if Short(sender) == me or s.block[k] or Muted(k) or s.soundOff then return end
  local now = GetTime()
  local id, inst, x, y = msg:match("^SND|(%-?%d+)|(.-)|(.-)|(.-)$")
  if not id then return end
  -- Doublons : le même son arrive par le groupe ET par la guilde, et le canal
  -- de guilde peut avoir plusieurs secondes de retard. Le même son du même
  -- joueur en moins de 10 s = la même diffusion, on ne le rejoue pas.
  local dk = k .. "#" .. id
  if lastSoundId[dk] and now - lastSoundId[dk] < SOUND_DUP_WINDOW then return end
  -- Option du receveur (cochée par défaut) : les joueurs qui ne sont PAS tes
  -- contacts TWS (inconnus en capitale, groupe, guilde) sont limités à 1 son
  -- aux 60 s. Tes contacts, eux, ne sont jamais limités.
  if RxLimit() and not s.friends[k] and lastSoundFrom[k] and now - lastSoundFrom[k] < SoundDelay() then return end
  if not InRange(inst, x, y) then return end
  lastSoundFrom[k] = now
  lastSoundId[dk] = now
  if ns.KnownSound and ns.KnownSound(id) then
    ns.PlayTWSSound(id)
    Log("ok", Short(sender) .. L[" : son #"] .. id)
  else
    Log("warn", Short(sender) .. L[" a joué un son (#"] .. id .. L[") qui n'est pas dans ton jukebox : ignoré."])
  end
end

-- ---------- Invitations en masse (groupe / guilde) ----------
-- On ne connaît pas d'avance qui a l'addon : on lance un « PING » sur le canal
-- du groupe ou de la guilde, ceux qui ont TWS (et ont accepté le contrat)
-- répondent « PONG » en privé, et seuls ceux-là reçoivent une invitation.
local MASS_WINDOW, MASS_MAX = 5, 40
local mass = nil          -- { until=, label=, sent=, skipped= }
local pongTo = {}         -- anti-spam : une réponse par demandeur aux 30 s

local function GroupChannel()
  if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and not IsInGroup(LE_PARTY_CATEGORY_HOME) then return "INSTANCE_CHAT" end
  if IsInRaid() then return "RAID" end
  if IsInGroup() then return "PARTY" end
end

local function MassInvite(which)
  local s = S()
  if not Active() then Print(L["accepte le contrat d'abord : /tw contrat"]) return end
  if not Questionnaired() then Print(L["remplis le questionnaire d'abord : /tw themes"]) return end
  if not Adult() then Print(L["les contacts TWS servent aux emotes custom : fais d'abord la déclaration 18+ (/tw registre)."]) return end
  if mass and GetTime() < mass.untilT then Print(L["une recherche est déjà en cours, attends quelques secondes."]) return end
  local chan, label
  if which == "guilde" then
    if not IsInGuild() then Print(L["tu n'es dans aucune guilde."]) return end
    chan, label = "GUILD", L["ta guilde"]
  else
    chan = GroupChannel()
    if not chan then Print(L["tu n'es dans aucun groupe."]) return end
    label = L["ton groupe"]
  end
  local ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX, "PING", chan)
  if not ok or res == false then
    Log("err", L["recherche refusée par le jeu sur "] .. chan .. L[" (donjon ou zone restreinte ?)"], "ping_" .. chan)
    return
  end
  mass = { untilT = GetTime() + MASS_WINDOW, label = label, sent = 0, skipped = 0 }
  Print(L["recherche des joueurs TWS dans "] .. label .. "…")
  local m = mass
  C_Timer.After(MASS_WINDOW + 0.5, function()
    if mass ~= m then return end
    if m.sent == 0 then
      Print(L["aucun nouveau joueur TWS trouvé dans "] .. m.label ..
        (m.skipped > 0 and (" (" .. m.skipped .. L[" déjà contacts, en attente ou bloqués)"]) or "") .. ".")
    else
      Print(m.sent .. L[" invitation(s) envoyée(s) dans "] .. m.label ..
        (m.skipped > 0 and (", " .. m.skipped .. L[" ignoré(s) (déjà contacts, en attente ou bloqués)"]) or "") ..
        L[". Chacun doit accepter de son côté."])
    end
  end)
end

-- Quelqu'un du groupe ou de la guilde cherche les joueurs TWS
local function OnPing(sender)
  local s = S()
  if not Active() or not Adult() or not sender then return end
  local k = Key(sender)
  if Short(sender) == me or s.block[k] then return end
  local now = GetTime()
  if pongTo[k] and now - pongTo[k] < 30 then return end
  pongTo[k] = now
  Send("PONG", sender)
end

local function OnPong(sender)
  local s = S()
  if not mass or GetTime() > mass.untilT then return end
  local k, name = Key(sender), Short(sender)
  if name == me then return end
  if s.friends[k] or s.pending[k] or s.block[k] then mass.skipped = mass.skipped + 1 return end
  if mass.sent >= MASS_MAX then mass.skipped = mass.skipped + 1 return end
  mass.sent = mass.sent + 1
  s.pending[k] = name
  Send("INV", sender)
  Log("ok", L["invitation TWS envoyée à "] .. name)
end

local function OnAddonMessage(msg, sender)
  local s = S()
  local k, name = Key(sender), Short(sender)
  if s.block[k] then return end
  local now = GetTime()

  if not Active() then
    -- Contrat pas accepté (ou expiré) : invitation refusée
    if msg == "INV" then Send("DEC", sender) end
    return
  end

  if msg == "INV" and not Adult() then
    Send("DEC", sender)
    Print(name .. L[" t'a invité comme contact TWS : fais la déclaration 18+ (/tw registre) pour pouvoir accepter."])
    return
  end

  if msg == "INV" then
    local inv = invites[k]
    if not inv or now - inv.t > INVITE_WINDOW then inv = { t = now, n = 0 } end
    inv.n = inv.n + 1
    invites[k] = inv
    if inv.n > INVITE_MAX then Block(k, name, true) return end
    if s.friends[k] then Send("ACC", sender) return end
    -- Invitations croisées : vous vous êtes invités en même temps.
    -- Chacun a invité l'autre volontairement : c'est un consentement des deux côtés.
    local pk = s.pending[k] and k
    if not pk then
      for pkey in pairs(s.pending) do
        if NormName(pkey) == NormName(k) then pk = pkey break end
      end
    end
    if pk then
      s.pending[pk] = nil
      s.friends[k] = name
      Send("ACC", sender)
      ConsentWhisper(sender)
      Print(L["invitations croisées avec "] .. name .. L[" : vous êtes maintenant contacts TWS."])
      return
    end
    AskAbout(name)
    StaticPopup_Show("TWS_INVITE", InviteText(name, k), nil, { key = k, name = name })

  elseif msg == "ACC" then
    -- Tolérant : "/tw invite thrall" doit marcher même si le perso s'appelle "Thrâll"
    local pk = s.pending[k] and k
    if not pk then
      for pkey in pairs(s.pending) do
        if NormName(pkey) == NormName(k) then pk = pkey break end
      end
    end
    if pk then
      s.pending[pk] = nil
      s.friends[k] = name
      Print(name .. L[" a accepté. Vous êtes maintenant contacts TWS."])
    else
      Log("warn", name .. L[" a accepté une invitation que tu n'avais pas envoyée : ignoré."])
    end

  elseif msg == "PONG" then
    OnPong(sender)

  elseif msg == "DEC" then
    if s.pending[k] then s.pending[k] = nil; Print(name .. L[" a refusé ton invitation."]) end

  elseif msg == "BYE" then
    if s.friends[k] then s.friends[k] = nil; Print(name .. L[" s'est retiré. Vous n'êtes plus contacts TWS."]) end

  elseif msg:sub(1, 2) == "Q|" then
    -- Une connexion demande si tu as confirmé des étiquettes trompeuses de quelqu'un
    if not s.friends[k] then return end
    local about = msg:sub(3)
    local list = s.incidents[about]
    if list and #list > 0 then
      local reply = ""
      for i = #list, 1, -1 do if list[i].reply then reply = list[i].reply break end end
      Send("R|" .. about .. "|" .. #list .. "|" .. reply:sub(1, 150), sender)
    end

  elseif msg:sub(1, 2) == "R|" then
    if not s.friends[k] then return end
    local about, n, reply = msg:match("^R|(.-)|(%d+)|(.*)$")
    local q = about and queries[about]
    if q then
      q.witnesses[k] = { n = tonumber(n), reply = (reply ~= "" and reply or nil) }
    end

  elseif msg:sub(1, 2) == "N|" then
    -- Un témoin a classé une de TES emotes comme trompeuse
    if not s.friends[k] then return end
    local id, lvl = msg:match("^N|(.-)|(%d)$")
    if not id then return end
    lvl = tonumber(lvl)
    local sent
    for _, e in ipairs(s.sentLog) do if e.id == id then sent = e end end
    s.flagsOnMe[id] = {
      t = time(), by = name, judged = Tag(lvl),
      declared = sent and Tag(sent.lvl) or "?", text = sent and sent.text or "?",
      mismatch = not sent or nil,
    }
    Print("|cffff4040" .. name .. L[" a classé ton emote #"] .. id .. L[" en « "] .. Tag(lvl) ..
      L[" » (tu l'avais étiquetée « "] .. s.flagsOnMe[id].declared .. " »).|r")
    if not sent then Print(L["|cffffd100Cette emote n'existe pas dans ton log : incident marqué « contesté ».|r"]) end
    Print(L["Tu peux répondre : /tw reponse "] .. id .. L[" ton explication"])
    -- Deux témoins différents ou plus (30 jours) jugent tes étiquettes trop
    -- basses : le questionnaire hebdomadaire revient jusqu'au prochain sans-faute
    if s.quizPassed then
      local by, since = {}, time() - 30 * 86400
      for _, f in pairs(s.flagsOnMe) do if f.t >= since and f.by then by[f.by] = true end end
      local nb = 0 for _ in pairs(by) do nb = nb + 1 end
      if nb >= 2 then
        s.quizPassed = nil
        Print(L["|cffffd100Plusieurs témoins jugent tes étiquettes trop basses : le questionnaire sur les registres reviendra chaque semaine jusqu'au prochain sans-faute.|r"])
      end
    end

  elseif msg:sub(1, 2) == "A|" then
    -- L'envoyeur répond à ton classement (droit de réponse)
    local id, reply = msg:match("^A|(.-)|(.*)$")
    local list = id and s.incidents[k]
    if list then
      for _, inc in ipairs(list) do
        if inc.id == id then inc.reply = reply:sub(1, 150); Print(name .. L[" a répondu à ton classement : « "] .. Safe(inc.reply) .. " »") end
      end
    end

  else
    local id4, lvl4, snd4, inst4, x4, y4, text4 = msg:match("^E4|(.-)|(%d)|(%d+)|(.-)|(.-)|(.-)|(.*)$")
    if text4 then OnEmote(k, sender, id4, lvl4, inst4, x4, y4, text4, snd4) return end
    local id, lvl, inst, x, y, text = msg:match("^E3|(.-)|(%d)|(.-)|(.-)|(.-)|(.*)$")
    if text then OnEmote(k, sender, id, lvl, inst, x, y, text) return end
    -- format v5 (avec catégorie) : on garde seulement le niveau
    local id5, _, lvl5, inst5, x5, y5, text5 = msg:match("^E2|(.-)|(.-)|(%d)|(.-)|(.-)|(.-)|(.*)$")
    if text5 then OnEmote(k, sender, id5, lvl5, inst5, x5, y5, text5) return end
    -- ancien format (v3/v4)
    local lvl2, inst2, x2, y2, text2 = msg:match("^EM|(%d)|(.-)|(.-)|(.-)|(.*)$")
    if text2 then OnEmote(k, sender, "old", lvl2, inst2, x2, y2, text2) end
  end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
  if event == "PLAYER_LOGIN" then
    me = UnitName("player")
    PruneAll()
    C_Timer.After(10, function() if ns.AskBugReport then ns.AskBugReport() end end)
    local s = S()
    -- Le délai entre deux emotes survit à un /reload (GetTime continue de
    -- compter) : un /reload ne permet pas d'envoyer deux emotes coup sur coup
    if s.lastEmoteAt and s.lastEmoteAt <= GetTime() then last = s.lastEmoteAt end
    -- Passage à l'échelle unique (v6) : on enlève les catégories
    if (s.schema or 0) < 6 then
      s.witnessQueue = {}
      for _, entry in pairs(s.lib) do
        for _, e in ipairs(entry.list or {}) do e.cat = nil end
      end
      s.catMax = nil
      s.schema = 6
    end
    -- v7 : Vanilla = aucune emote custom. Les emotes custom étiquetées Vanilla
    -- passent à Casual Vulgarity (custom sans vulgarité).
    if (s.schema or 0) < 7 then
      for _, entry in pairs(s.lib) do
        for _, e in ipairs(entry.list or {}) do
          if tonumber(e.level) == 0 then e.level = 1 end
        end
      end
      s.schema = 7
    end
    -- Contrat : premier lancement, aux 7 jours ou nouveau texte (pas si refusé)
    if not Active() and not s.refused then
      if s.contract then Print(L["le contrat a changé ou ton acceptation a plus de "] .. CONTRACT_DAYS .. L[" jours : relis-le."]) end
      OpenContract()
    end
    if s.tier ~= nil and not Adult() then
      Print(L["|cffff4040emotes custom désactivées|r : elles demandent maintenant une déclaration 18+. /tw registre pour la faire."])
    end
    if s.stream then
      Print(L["|cffff4040mode stream actif|r : tout est plafonné à Casual Vulgarity. /tw stream pour le désactiver."])
    end
    C_Timer.After(10, NextWitness)
  elseif event == "PLAYER_ENTERING_WORLD" then
    RefreshGuild()
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    if a1 == "player" then OnSpell(a3) end
  elseif event == "PLAYER_REGEN_ENABLED" then
    wipe(usedCombat)
    C_Timer.After(2, NextWitness)
  elseif event == "CHAT_MSG_ADDON" then
    if a1 == PREFIX and type(a2) == "string" and a2:sub(1, 4) == "SND|" then OnSound(a2, a4)
    elseif a1 == PREFIX and a2 == "PING" and a3 ~= "WHISPER" then OnPing(a4)
    elseif a1 == PREFIX and a3 == "WHISPER" then
      OnAddonMessage(a2, a4)
      if ns.RefreshContacts then ns.RefreshContacts() end
    end
  end
end)

C_Timer.NewTicker(60, RefreshGuild)

-- ---------- Diagnostic : quelle action Blizzard a bloquée ----------
-- La fenêtre du jeu ne donne pas le nom de la fonction, on l'affiche nous-mêmes.
local diag = CreateFrame("Frame")
pcall(diag.RegisterEvent, diag, "ADDON_ACTION_FORBIDDEN")
pcall(diag.RegisterEvent, diag, "ADDON_ACTION_BLOCKED")
diag:SetScript("OnEvent", function(_, event, addon, func)
  if (event == "ADDON_ACTION_FORBIDDEN" or event == "ADDON_ACTION_BLOCKED") and addon == ADDON then
    local s = S()
    s.lastBlocked = { event = event, func = tostring(func), t = date("%Y-%m-%d %H:%M:%S"),
      combat = InCombatLockdown() and true or nil,
      instance = select(2, IsInInstance()) }
    stats.blocked = stats.blocked + 1
    ns.sessionErrors = ns.sessionErrors or {}
    if #ns.sessionErrors < 50 then
      table.insert(ns.sessionErrors, s.lastBlocked.t .. " " .. event .. " " .. tostring(func) ..
        (s.lastBlocked.combat and " (combat)" or "") .. " " .. tostring(s.lastBlocked.instance or "none"))
    end
    -- Emote du jeu bloquée : on retient laquelle et dans quelle situation,
    -- pour ne plus l'essayer (sinon une erreur à chaque déclencheur)
    local try = ns.lastEmoteTry
    if tostring(func):find("Emote") and try and GetTime() - try.t < 2 then
      ns.lastEmoteTry = nil
      -- Journal pour le rapport de fin de session (et le fichier de sauvegarde)
      local where = try.combat and "combat" or "partout"
      local _, zoneType = IsInInstance()
      ns.sessionBlocked = ns.sessionBlocked or {}
      table.insert(ns.sessionBlocked, { token = try.token, where = where, trigger = try.trigger,
        zone = tostring(zoneType or "none"), t = date("%Y-%m-%d %H:%M") })
      if try.combat then
        s.emoteBlockedCombat = s.emoteBlockedCombat or {}
        s.emoteBlockedCombat[try.token] = true
        Print(L["|cffffd100L'emote du jeu « "] .. try.token:lower() .. L[" » est bloquée par Blizzard en combat : TWS ne l'essaiera plus en combat. Pour réagir à une esquive, utilise plutôt un son (ex. le rire de ta race dans le jukebox).|r"])
      else
        s.emoteBlockedAll = s.emoteBlockedAll or {}
        s.emoteBlockedAll[try.token] = true
        Print(L["|cffffd100L'emote du jeu « "] .. try.token:lower() .. L[" » est bloquée par Blizzard même hors combat : TWS ne l'essaiera plus. Mets-la directement dans ta macro.|r"])
      end
      return
    end
    Print(L["|cffff4040action bloquée par Blizzard|r : "] .. event .. L[" → fonction « "] .. tostring(func) ..
      " » (" .. (InCombatLockdown() and L["en combat"] or L["hors combat"]) .. ", " .. tostring((select(2, IsInInstance()))) ..
      L["). Envoie cette ligne au développeur."])
  end
end)

-- ---------- Commandes ----------
local function List(t)
  local out = {}
  for _, v in pairs(t) do out[#out + 1] = v end
  return #out > 0 and table.concat(out, ", ") or L["(aucun)"]
end

SLASH_TRASHERWS1 = "/tw"
SlashCmdList["TRASHERWS"] = function(arg)
  local s = S()
  local cmd, rest = arg:match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  -- Raccourcis
  if cmd == "e" then cmd = "emotes" elseif cmd == "inv" then cmd = "invite" elseif cmd == "j" then cmd = "jukebox" end
  -- Commandes en anglais
  local EN_CMD = { sounds = "sons", level = "registre", report = "rapport", reply = "reponse",
    quiz = "questionnaire", game = "jeu", sound = "son", bubbles = "bulles", banner = "banniere",
    check = "verif", sounddelay = "sondelai", play = "jouer", info = "infos", autoreport = "rapportauto", language = "langue", lang = "langue", limit = "limite", buttons = "boutons" }
  cmd = EN_CMD[cmd] or cmd
  if cmd == "reset" then
    local r = rest:lower()
    if r == "terms" then rest = "contrat" elseif r == "all" then rest = "tout" end
  end
  if cmd == "invite" then
    local r = rest:lower()
    if r == "g" then rest = "guilde" elseif r == "gr" or r == "grp" then rest = "groupe" end
  end
  local name = rest
  local k = name ~= "" and Key(name) or nil

  if cmd == "contrat" or cmd == "terms" then
    OpenContract()
  elseif cmd == "contacts" or cmd == "c" then
    if ns.OpenContacts then ns.OpenContacts() end
  elseif cmd == "options" or cmd == "config" then
    if ns.OpenOptions then ns.OpenOptions() end
  elseif cmd == "reset" then
    local what = (name or ""):lower()
    if what == "contrat" or what == "terms" then
      -- Refus involontaire : on efface l'ancien choix et on rouvre le contrat
      s.contract, s.contractTime, s.refused = nil, nil, nil
      OpenContract()
    elseif what == "emotes" or what == "kills" or what == "tout" or what == "all" then
      local labels = {
        emotes = L["Effacer TOUTES tes emotes (attaques, jouets, combat, général) ?\n\nTes contacts, ton registre et ta progression du jukebox sont gardés."],
        kills = L["Remettre à zéro ta progression du jukebox (kills par créature) ?"],
        tout = L["Réinitialiser TrasherWorldSafe au complet ?\n\nEmotes et contacts de ce perso, registre, déclaration, contrat et réglages sont effacés. Rien n'est envoyé à tes contacts. Seule ta progression du jukebox est gardée.\n\nL'interface va se recharger."],
      }
      StaticPopupDialogs["TWS_RESET"] = {
        text = labels[what == "all" and "tout" or what],
        button1 = L["Réinitialiser"], button2 = L["Annuler"],
        OnAccept = function()
          local st = S()
          if what == "emotes" then
            TWS_Char = TWS_Char or {}
            TWS_Char.lib = {}
            if ns.RefreshManager then ns.RefreshManager() end
            Print(L["toutes tes emotes ont été effacées."])
          elseif what == "kills" then
            st.kills = {}
            if ns.RefreshJukebox then ns.RefreshJukebox() end
            Print(L["progression du jukebox remise à zéro."])
          else
            local kills = st.kills
            TWS_Settings = { kills = kills, libPerChar = true, friendsPerChar = true }
            TWS_Char = { lib = {} }
            Print(L["TrasherWorldSafe réinitialisé. Rechargement…"])
            C_Timer.After(1, ReloadUI)
          end
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3, showAlert = true,
      }
      StaticPopup_Show("TWS_RESET", "")
    else
      Print(L["/tw reset contrat : rouvre le contrat (après un refus par erreur)"])
      Print(L["/tw reset emotes : efface toutes tes emotes"])
      Print(L["/tw reset kills : remet la progression du jukebox à zéro"])
      Print(L["/tw reset tout : réinitialise l'addon au complet (garde le jukebox)"])
    end
  elseif cmd == "questionnaire" then
    if ns.OpenQuiz then ns.OpenQuiz() end
  elseif cmd == "themes" or cmd == "niveau" or cmd == "registre" then
    if ns.OpenQuestionnaire then ns.OpenQuestionnaire() end
  elseif cmd == "sons" or cmd == "jukebox" then
    if ns.OpenJukebox then ns.OpenJukebox() end
  elseif cmd == "kills" then
    if ns.PrintKills then ns.PrintKills() end
  elseif cmd == "limite" then
    if name == "on" then s.rxLimit = nil elseif name == "off" then s.rxLimit = false
    else s.rxLimit = (s.rxLimit == false) and nil or false end
    Print(RxLimit() and (L["sons des joueurs hors contacts limités : 1 aux "] .. SoundDelay() .. L[" s par joueur. Tes contacts TWS ne sont pas limités."])
      or L["sons des joueurs hors contacts : aucune limite."])
  elseif cmd == "automute" then
    if name == "on" then s.noAutoMute = nil elseif name == "off" then s.noAutoMute = true
    else s.noAutoMute = not s.noAutoMute or nil end
    Print(s.noAutoMute and L["sourdine automatique désactivée : aucun contact n'est coupé automatiquement, même en cas d'abus."]
      or L["sourdine automatique activée : un contact qui envoie plus de 12 emotes en 30 s est coupé 5 minutes."])
  elseif cmd == "antispam" then
    if name == "on" then s.rxAntiSpam = true elseif name == "off" then s.rxAntiSpam = nil
    else s.rxAntiSpam = not s.rxAntiSpam or nil end
    Print(s.rxAntiSpam and L["anti-spam activé : au plus 1 emote custom aux 20 s par joueur s'affiche chez toi."]
      or L["anti-spam désactivé : toutes les emotes custom de tes contacts s'affichent."])
  elseif cmd == "emote" and name ~= "" then
    -- Lancée par un bouton de macro : l'emote précise, sans tirage au hasard.
    -- L'emote du jeu est dans la macro elle-même (un vrai clic : elle passe
    -- même en combat), donc l'addon ne la relance pas.
    local e, label = ns.FindEmoteByUid and ns.FindEmoteByUid(name)
    if not e then Print(L["emote introuvable (supprimée ?). Refais le bouton dans /tw boutons."]) return end
    local now = GetTime()
    if now - last < MIN_DELAY then return end
    last = now
    local hasSound = tonumber(e.sound) ~= nil
    if hasSound then lastSound = now end
    ns.fireLabel = label
    Fire(e, true, hasSound, true)
    ns.fireLabel = nil
  elseif cmd == "boutons" then
    if ns.OpenEmoteButtons then ns.OpenEmoteButtons() end
  elseif cmd == "langue" then
    if name == "en" or name == "fr" then s.lang = name
    elseif name == "auto" then s.lang = nil
    else s.lang = ns.IsFr() and "en" or "fr" end
    -- Les fenêtres déjà construites gardent leur langue : il faut recharger
    if ReloadUI then ReloadUI() end
  elseif cmd == "minimap" then
    if name == "on" then s.hideMinimap = nil
    elseif name == "off" then s.hideMinimap = true
    else s.hideMinimap = not s.hideMinimap or nil end
    if ns.RefreshMinimap then ns.RefreshMinimap() end
    Print(s.hideMinimap and L["bouton de la minicarte caché (/tw minimap on pour le remettre)."] or L["bouton de la minicarte affiché."])
  elseif cmd == "bulles" and (name == "on" or name == "off") then
    s.noBubbles = (name == "off")
    Print(s.noBubbles and L["bulles TWS désactivées (le texte reste dans le chat)."] or
      L["bulles TWS activées. Affiche les plaques de nom alliées (Maj+V) pour voir celles des autres."])
  elseif cmd == "banniere" and (name == "on" or name == "off") then
    s.noBanner = (name == "off")
    Print(s.noBanner and L["bannière de palier désactivée (le message reste dans le chat)."] or L["bannière de palier activée."])
  elseif cmd == "banniere" and name == "test" then
    if ns.TierBanner then ns.TierBanner("Kobold", { name = "Familier", color = "ffd100" }, 50) end
  elseif cmd == "son" and (name == "on" or name == "off") then
    s.soundOff = (name == "off")
    Print(s.soundOff and L["sons TWS coupés chez toi (tes contacts entendent encore les tiens)."] or L["sons TWS activés."])
  elseif cmd == "emotes" then
    if ns.OpenManager then ns.OpenManager() end
  elseif cmd == "invite" and not rest:find("-", 1, true) and
      (k == "groupe" or k == "group" or k == "raid" or k == "guilde" or k == "guild") then
    -- (un perso qui s'appelle vraiment « Guilde » : /tw invite Guilde-Serveur)
    MassInvite((k == "guilde" or k == "guild") and "guilde" or "groupe")
  elseif cmd == "invite" and k then
    if not Active() then Print(L["accepte le contrat d'abord : /tw contrat"]) return end
    if not Questionnaired() then Print(L["remplis le questionnaire d'abord : /tw themes"]) return end
    if not Adult() then Print(L["les contacts TWS servent aux emotes custom : fais d'abord la déclaration 18+ (/tw registre)."]) return end
    if s.block[k] then Print(L["débloque "] .. name .. L[" avant de l'inviter."]) return end
    s.pending[k] = name
    Send("INV", name)
    Print(L["invitation envoyée à "] .. name .. ".")
  elseif cmd == "leave" and k then
    if s.friends[k] then Send("BYE", s.friends[k]) end
    s.friends[k] = nil
    s.pending[k] = nil
    Print(name .. L[" n'est plus dans tes contacts TWS."])
  elseif cmd == "block" and k then
    if s.friends[k] then Send("BYE", s.friends[k]) end
    Block(k, name, false)
  elseif cmd == "unblock" and k then
    s.block[k] = nil
    if s.muted then s.muted[k] = nil end
    lastFrom[k] = nil
    invites[k] = nil
    Print(name .. L[" débloqué. Il faudra se réinviter pour redevenir contacts TWS."])
  elseif cmd == "infos" and k then
    AskAbout(name)
    Print(L["je demande à tes contacts TWS… réponse dans quelques secondes."])
  elseif cmd == "reponse" then
    local id, text = rest:match("^(%S+)%s+(.+)$")
    local flag = id and s.flagsOnMe[id]
    if not flag then Print(L["usage : /tw reponse ID ton explication (l'ID est dans le message reçu)."]) return end
    flag.reply = text:sub(1, 150)
    Send("A|" .. id .. "|" .. flag.reply, flag.by)
    Print(L["réponse envoyée à "] .. flag.by .. ".")
  elseif cmd == "verif" then
    if #s.witnessQueue == 0 then Print(L["aucune emote à vérifier."]) else
      witnessShownAt = {}
      NextWitness()
    end
  elseif cmd == "log" then
    Print(L["dernières emotes reçues :"])
    for i = math.max(1, #s.recvLog - 9), #s.recvLog do
      local r = s.recvLog[i]
      print(string.format("  #%s %s %s [%s] %s%s", r.id, date("%m-%d %H:%M", r.t), r.from,
        Tag(r.lvl), r.suspicious and L["|cffffd100(suspecte)|r "] or "",
        (Streaming() and r.lvl > 1) and L["|cff888888(caché : mode stream)|r"] or r.text))
    end
    Print(L["signalements sur tes emotes :"])
    for id, fl in pairs(s.flagsOnMe) do
      print(string.format(L["  #%s par %s : %s -> %s%s"], id, fl.by, fl.declared, fl.judged,
        fl.mismatch and L[" |cffffd100(contesté)|r"] or ""))
    end
  elseif cmd == "jouer" and name ~= "" then
    -- Pour une macro :  /tw jouer 416   ou   /tw jouer kobold  (un son au hasard)
    local id = tonumber(name)
    if not id then
      local want = NormName(name)
      for _, c in ipairs(ns.JukeboxCreatures and ns.JukeboxCreatures() or ns.CREATURES or {}) do
        if NormName(c.name) == want or NormName(c.name):find(want, 1, true) == 1 then
          local pool = ns.UnlockedSounds and ns.UnlockedSounds(c) or c.sounds
          if #pool == 0 then
            Print(L["aucun son débloqué pour cette créature : chasse-la pour atteindre le palier Repéré (10 kills)."])
            return
          end
          id = pool[random(#pool)][1]
          break
        end
      end
    end
    if not id then Print(L["créature ou son introuvable : « "] .. name .. L[" ». Exemples : /tw jouer kobold, /tw jouer 416"]) return end
    if not ns.KnownSound(id) then Print(L["le son #"] .. id .. L[" n'est pas dans ton jukebox (ajoute-le dans /tw sons)."]) return end
    if ns.SoundUnlocked and not ns.SoundUnlocked(id) then
      Print(L["son verrouillé : "] .. (ns.SoundRequirement(id) or "?") .. ".")
      return
    end
    local now = GetTime()
    if now - lastSound < MIN_DELAY then return end
    lastSound = now
    ns.ShareSound(id)
  elseif cmd == "sondelai" and tonumber(name) then
    s.soundDelay = math.max(10, tonumber(name))
    Print(L["sons des joueurs hors contacts : maximum un aux "] .. s.soundDelay .. L[" s par joueur (si la limite est cochée)."])
  elseif cmd == "jeu" and name == "on" then
    s.gameEmoteOff, s.emoteBlockedCombat, s.emoteBlockedAll = nil, nil, nil
    Print(L["TWS oublie les emotes du jeu bloquées et va toutes les réessayer."])
  elseif cmd == "jeu" and (name == "bloquees" or name == "bloquées" or name == "blocked") then
    -- Liste des emotes du jeu apprises comme bloquées, avec une ligne prête à
    -- copier pour les pré-remplir dans une future version
    local function keys(t)
      local r = {}
      for k in pairs(t or {}) do r[#r + 1] = k end
      table.sort(r)
      return r
    end
    local c, a = keys(s.emoteBlockedCombat), keys(s.emoteBlockedAll)
    if #c == 0 and #a == 0 then
      Print(L["aucune emote du jeu bloquée apprise pour l'instant."])
    else
      local low = function(t) local r = {} for i, k in ipairs(t) do r[i] = k:lower() end return table.concat(r, ", ") end
      Print(L["bloquées en combat ("] .. #c .. ") : " .. (#c > 0 and low(c) or "-"))
      Print(L["bloquées partout ("] .. #a .. ") : " .. (#a > 0 and low(a) or "-"))
      local q = function(t) local r = {} for i, k in ipairs(t) do r[i] = k .. "=true" end return "{" .. table.concat(r, ",") .. "}" end
      for _, b in ipairs(ns.sessionBlocked or {}) do
        Print(L["  cette session : "] .. b.token:lower() .. " — " .. (b.where == "combat" and L["en combat"] or L["partout"]) ..
          L[", déclencheur "] .. tostring(b.trigger or "?") .. " (" .. b.zone .. ", " .. b.t .. ")")
      end
      Print(L["à copier pour le développeur :"])
      print("combat=" .. q(c) .. " partout=" .. q(a))
    end
  elseif cmd == "rapportauto" then
    if name == "on" then s.autoReport = true
    elseif name == "off" then s.autoReport = false
    else s.autoReport = not s.autoReport end
    Print(s.autoReport and L["rapports de bugs sauvegardés automatiquement à chaque déconnexion (dans le dossier SavedVariables)."]
      or L["rapports de bugs automatiques désactivés (l'ancien rapport sera effacé à la déconnexion)."])
  elseif cmd == "stream" then
    s.stream = not s.stream
    if s.stream then
      Print(L["|cffff4040mode stream activé|r : tu vois et tu envoies seulement du Casual Vulgarity (rien de vulgaire). "] ..
        L["Ton vrai registre de langue ("] .. (s.tier and LEVELS[s.tier] or "?") .. L[") est gardé pour après."])
    else
      Print(L["mode stream désactivé : retour à "] .. (s.tier and LEVELS[s.tier] or "?") .. ".")
      C_Timer.After(2, NextWitness)
    end
    if ns.RefreshManager then ns.RefreshManager() end
  elseif cmd == "rapport" then
    local w = function(m) print("|cffffd100" .. m .. "|r") end
    local _, build, _, iface = GetBuildInfo()
    w(L["===== Rapport TrasherWorldSafe "] .. (C_AddOns and C_AddOns.GetAddOnMetadata and
      C_AddOns.GetAddOnMetadata(ADDON, "Version") or "?") .. L[" — session depuis "] .. stats.start .. " =====")
    print(L["Client : build "] .. tostring(build) .. L[", interface "] .. tostring(iface))
    print(L["Contrat : "] .. (Active() and L["|cff33ff33accepté|r"] or L["|cffff3333pas accepté|r"]) ..
      L[" · registre de langue : "] .. (s.tier and LEVELS[s.tier] or "?") .. (s.stream and L[" (mode stream)"] or ""))
    local n = 0 for _ in pairs(s.friends) do n = n + 1 end
    print(L["Contacts TWS : "] .. n .. L[" · emotes privées envoyées : "] .. stats.sent .. L[" · reçues : "] .. stats.received)
    print(L["Messages refusés par le jeu : "] .. (stats.refused > 0 and ("|cffff3333" .. stats.refused ..
      L["|r (dernier à "] .. tostring(stats.refusedWhere) .. ")") or "|cff33ff330|r"))
    print(L["Actions bloquées par Blizzard : "] .. (stats.blocked > 0 and ("|cffff3333" .. stats.blocked .. "|r") or "|cff33ff330|r") ..
      (s.lastBlocked and (L[" · dernière : « "] .. s.lastBlocked.func .. " »") or ""))
    -- Chaque déclencheur configuré, et combien de fois il est parti
    local lines = {}
    for key, entry in pairs(s.lib) do
      if entry.list and #entry.list > 0 then
        local label = (ns.EventLabel and ns.EventLabel(key)) or key
        local c = stats.fired[label] or stats.fired[key] or 0
        lines[#lines + 1] = (c > 0 and "|cff33ff33" or "|cff999999") .. label .. " : " .. c .. "|r"
      end
    end
    table.sort(lines)
    print(L["Déclencheurs configurés (combien de fois partis) :"])
    for i = 1, #lines, 3 do print("   " .. table.concat({ lines[i], lines[i + 1], lines[i + 2] }, "   ")) end
    if #lines == 0 then print(L["   (aucun)"]) end
    w(L["===== fin du rapport ====="])
  elseif cmd == "bloque" then
    local b = s.lastBlocked
    if b then Print(L["dernière action bloquée : "] .. b.event .. " → « " .. b.func .. L[" », le "] .. b.t ..
      (b.combat and L[", en combat"] or L[", hors combat"]) .. L[", lieu : "] .. tostring(b.instance))
    else Print(L["aucune action bloquée enregistrée depuis l'installation de cette version."]) end
  elseif cmd == "debug" then
    s.debug = not s.debug
    if s.debug then
      Print(L["mode débogage activé. Légende :"])
      print(L["   |cff33ff33[TW] [OK]|r ça marche   |cffffaa00[TW] [!]|r retenu ou à surveiller   |cffff3333[TW] [ERREUR]|r problème   |cff999999[TW]|r info"])
      print(L["   Quand t'as fini de tester : |cffffffff/tw rapport|r, puis une capture d'écran."])
    else
      Print(L["mode débogage désactivé."])
    end
  elseif cmd == "range" and tonumber(name) then
    s.range = tonumber(name)
    Print(L["portée : "] .. s.range .. L[" yards."])
  elseif cmd == "off" then
    s.off = true;  Print(L["emotes des autres masquées."])
  elseif cmd == "on" then
    s.off = false; Print(L["emotes des autres visibles."])
  elseif cmd == "list" then
    Print(L["ton registre de langue : "] .. (s.tier and LEVELS[s.tier] or L["pas encore choisi"]) ..
      (not Adult() and L[" |cffff4040(pas de déclaration 18+ : emotes custom désactivées)|r"] or "") ..
      (s.stream and L[" |cffff4040(mode stream : Casual Vulgarity)|r"] or "") .. L[" | portée : "] .. s.range .. L[" yards"])
    Print(L["contacts TWS : "] .. List(s.friends))
    Print(L["invitations en attente : "] .. List(s.pending))
    Print(L["bloqués : "] .. List(s.block))
  else
    Print(L["/tw invite|leave|block|unblock|infos Nom"])
    Print(L["/tw invite groupe|guilde (raccourcis : /tw inv gr, /tw inv g) : invite tous les joueurs TWS du groupe ou de la guilde"])
    Print(L["/tw contacts (/tw c) : ta liste de contacts TWS (groupe, guilde, retirer)"])
    Print(L["/tw options : page de TrasherWorldSafe dans Échap > Options > AddOns"])
    Print(L["/tw reset : réinitialiser le contrat, les emotes, le jukebox ou tout l'addon"])
    Print(L["/tw e : ouvre le gestionnaire d'emotes · /tw j : ouvre le jukebox (aussi /jukebox si aucun autre addon l'utilise)"])
    Print(L["/tw emotes, /tw themes, /tw verif, /tw log, /tw reponse ID texte"])
    Print(L["/tw kills, /tw banniere on|off|test, /tw bulles on|off, /tw sons, /tw jouer 416|kobold, /tw son on|off, /tw boutons, /tw limite on|off, /tw antispam on|off, /tw automute on|off, /tw sondelai 60, /tw stream, /tw range 40, /tw jeu bloquees, /tw rapportauto on|off, /tw minimap on|off, /tw langue en|fr|auto, /tw list, /tw on|off, /tw contrat, /tw debug, /tw rapport"])
  end
end

-- ---------- Partagé avec les autres fichiers ----------
ns.S, ns.Print, ns.LEVELS, ns.Tag = S, Print, LEVELS, Tag

-- Raccourci direct /jukebox : seulement si aucun autre addon l'utilise déjà.
-- On vérifie à la connexion (tous les addons sont chargés) et on lui laisse
-- la priorité ; /tw j et /tw sons marchent de toute façon.
local jbCheck = CreateFrame("Frame")
jbCheck:RegisterEvent("PLAYER_LOGIN")
jbCheck:SetScript("OnEvent", function(self)
  self:UnregisterAllEvents()
  for key in pairs(SlashCmdList) do
    for i = 1, 20 do
      local v = _G["SLASH_" .. key .. i]
      if not v then break end
      if type(v) == "string" and v:lower() == "/jukebox" then
        Log("info", L["/jukebox est déjà utilisé par un autre addon : utilise /tw j."])
        return
      end
    end
  end
  SLASH_TWSJUKEBOX1 = "/jukebox"
  SlashCmdList["TWSJUKEBOX"] = function() if ns.OpenJukebox then ns.OpenJukebox() end end
end)

-- Chargement des données sauvegardées : on active le grimoire par perso.
-- À la déconnexion, on retire le lien vers le grimoire du perso pour qu'il
-- ne soit pas recopié dans les données du compte.
-- ---------- Rapports de bug sauvegardés (opt-in) ----------
-- Si le joueur accepte, un rapport est écrit à chaque déconnexion ou /reload
-- dans WTF\Account\<COMPTE>\SavedVariables\TrasherWorldSafe.lua
-- (champ ZZ_RAPPORT_BUGS). Rien n'est envoyé : le fichier reste sur son PC.
StaticPopupDialogs["TWS_BUGREPORT"] = {
  text = L["|cffff8800TrasherWorldSafe|r\n\nVeux-tu que TWS sauvegarde automatiquement un rapport de bugs à chaque déconnexion ?\n\nIl est écrit dans le fichier de sauvegarde de l'addon :\nWTF\\Account\\<TON_COMPTE>\\SavedVariables\\TrasherWorldSafe.lua\n\nIl contient seulement : la version, les actions bloquées par Blizzard et les emotes du jeu bloquées. Rien n'est envoyé, le fichier reste sur ton PC. Tu pourras l'envoyer au développeur si tu veux.\n\n(/tw rapportauto on|off pour changer d'avis)"],
  button1 = L["Oui"],
  button2 = L["Non"],
  OnAccept = function()
    S().autoReport = true
    Print(L["rapports de bugs sauvegardés automatiquement (/tw rapportauto off pour arrêter)."])
  end,
  OnCancel = function(_, _, reason)
    if reason == "clicked" then S().autoReport = false end
  end,
  timeout = 0, whileDead = true, hideOnEscape = false, preferredIndex = 3,
}

-- Demandé une seule fois, après le contrat (pour ne pas empiler les fenêtres)
function ns.AskBugReport(tries)
  local s = S()
  if s.autoReport ~= nil then return end
  tries = tries or 0
  if not Active() or InCombatLockdown() then
    if tries < 20 then C_Timer.After(30, function() ns.AskBugReport(tries + 1) end) end
    return
  end
  StaticPopup_Show("TWS_BUGREPORT")
end

function ns.WriteBugReport()
  local s = TWS_Settings
  if not s then return end
  if not s.autoReport then s.ZZ_RAPPORT_BUGS = nil return end
  local function keys(t)
    local r = {}
    for k in pairs(t or {}) do r[#r + 1] = k:lower() end
    table.sort(r)
    return #r > 0 and table.concat(r, ", ") or "-"
  end
  local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version") or "?"
  local _, build, _, iface = GetBuildInfo()
  local rep = {
    "TWS " .. tostring(version) .. " / client " .. tostring(build) .. " (" .. tostring(iface) .. ") / " ..
      tostring(GetLocale()) .. " / fin de session " .. date("%Y-%m-%d %H:%M") .. " (debut " .. stats.start .. ")",
    "Emotes du jeu bloquees en combat : " .. keys(s.emoteBlockedCombat),
    "Emotes du jeu bloquees partout : " .. keys(s.emoteBlockedAll),
  }
  for _, b in ipairs(ns.sessionBlocked or {}) do
    rep[#rep + 1] = "  nouvelle : " .. b.token:lower() .. " (" .. b.where .. ", declencheur " ..
      tostring(b.trigger or "?") .. ", " .. b.zone .. ", " .. b.t .. ")"
  end
  local errs = ns.sessionErrors or {}
  rep[#rep + 1] = "Actions bloquees par Blizzard cette session : " .. #errs
  for _, e in ipairs(errs) do rep[#rep + 1] = "  " .. e end
  s.ZZ_RAPPORT_BUGS = rep
end

local svFrame = CreateFrame("Frame")
svFrame:RegisterEvent("ADDON_LOADED")
svFrame:RegisterEvent("PLAYER_LOGOUT")
svFrame:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name == ADDON then
    svLoaded = true
    S()
    ns.Relocalize()
  elseif event == "PLAYER_LOGOUT" and TWS_Settings then
    if ns.WriteBugReport then ns.WriteBugReport() end
    TWS_Settings.lib, TWS_Settings.friends, TWS_Settings.pending, TWS_Settings.reconsent = nil, nil, nil, nil
  end
end)
