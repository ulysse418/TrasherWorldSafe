-- TrasherWorldSafe : écran de choix du niveau (/tw niveau) et fenêtre de témoin
local ADDON, ns = ...
local L = ns.L
local S, Print, LEVELS = ns.S, ns.Print, ns.LEVELS
local TIERS, EXAMPLES = ns.TIERS, ns.EXAMPLES

local function Fr() return ns.IsFr() end

local function Window(name, w, h)
  local f = CreateFrame("Frame", name, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(w, h)
  f:SetPoint("CENTER")
  f:SetFrameStrata("DIALOG")
  ns.Toplevel(f)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  ns.Backdrop(f)
  f.title = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  f.title:SetPoint("TOP", 0, -18)
  return f
end

local function Btn(parent, text, w, x, y, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, 22)
  b:SetPoint("TOPLEFT", x, y)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

local function Text(parent, x, y, w, font)
  local t = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlightSmall")
  t:SetPoint("TOPLEFT", x, y)
  t:SetWidth(w)
  t:SetJustifyH("LEFT")
  return t
end

-- Description + exemples d'un niveau, %t remplacé
local function TierText(lvl)
  local t = TIERS[lvl]
  local lines = { "|cffaaaaaa" .. (Fr() and t.fr or t.en) .. "|r" }
  local who = UnitName("player") or "Toi"
  local target = Fr() and L["le kobold"] or L["the kobold"]
  for _, e in ipairs(EXAMPLES[lvl] or {}) do
    lines[#lines + 1] = "   « " .. who .. " " .. L[e]:gsub("%%t", target) .. " »"
  end
  return table.concat(lines, "\n")
end

-- Un bloc par niveau : nom, description, exemples, bouton
local function TierBlocks(parent, y0, onPick, minLvl)
  local blocks = {}
  minLvl = minLvl or 0
  for lvl = minLvl, 3 do
    local y = y0 - (lvl - minLvl) * 78
    local name = Text(parent, 24, y, 300, "GameFontNormal")
    name:SetText(lvl .. " — " .. LEVELS[lvl])
    local body = Text(parent, 24, y - 18, 380)
    body:SetSpacing(2)
    body:SetText(TierText(lvl))
    local b = Btn(parent, L["Choisir"], 90, 410, y - 2, function() onPick(lvl) end)
    blocks[lvl] = { name = name, btn = b }
  end
  return blocks
end

-- ---------- Choix du niveau ----------
local Q, qBlocks

local function MarkQ()
  local cur = ns.Adult() and S().tier or 0
  for lvl = 0, 3 do
    qBlocks[lvl].name:SetText((cur == lvl and L["|cff00ff00> |r"] or "") .. lvl .. " — " .. LEVELS[lvl])
  end
end

-- Les registres crus passent derrière une déclaration 18+ (sur l'honneur)
ns.OnRelocalize(function()
  ns.TrTable(StaticPopupDialogs.TWS_ADULT, { button1 = true, button2 = true })
end)
StaticPopupDialogs["TWS_ADULT"] = {
  text = "%s",
  button1 = L["Je déclare avoir 18 ans ou plus"],
  button2 = L["Pas de déclaration"],
  OnAccept = function(_, data)
    local s = S()
    s.adult = true
    s.adultTime = time()
    data.pick(data.lvl)
  end,
  OnCancel = function(_, data, reason)
    if reason == "clicked" then
      data.pick(0)
      Print(L["pas de déclaration : emotes custom désactivées. Les sons et les emotes du jeu marchent normalement."])
    end
  end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function AdultText(lvl)
  return Fr() and (L["Les emotes custom sont écrites par les joueurs : même étiquetées « Casual Vulgarity », personne ne peut garantir qu'elles ne sont pas crues. Elles sont réservées aux adultes.\n\n"] ..
      L["Le développeur ne peut pas vérifier ton âge : c'est une déclaration sur l'honneur, enregistrée avec la date.\n\n"] ..
      L["Sans déclaration, tu gardes les sons, le jukebox et les emotes du jeu."])
    or (L["Custom emotes are written by players: even labeled « Casual Vulgarity », nobody can guarantee they aren't crude. They are for adults only.\n\n"] ..
      L["The developer can't verify your age: this is a declaration on your honor, saved with the date.\n\n"] ..
      L["Without it, you keep sounds, the jukebox and game emotes."])
end

function ns.OpenQuestionnaire()
  if not Q then
    Q = Window("TWSQuestionnaire", 530, 420)
    tinsert(UISpecialFrames, "TWSQuestionnaire")
    Q.title:SetText(L["TrasherWorldSafe — Ton registre de langue"])
    Text(Q, 24, -40, 480):SetText(L["Choisis le registre de langue maximum des emotes que tu acceptes de voir. Tu verras tout ce qui est à ce registre ou en dessous. Tu pourras le changer avec /tw registre."])
    local function pick(lvl)
      ns.SetTier(lvl)
      MarkQ()
      Print(L["registre de langue enregistré : "] .. LEVELS[lvl] .. ".")
      Q:Hide()
    end
    qBlocks = TierBlocks(Q, -76, function(lvl)
      if lvl > 0 and not ns.Adult() then
        StaticPopup_Show("TWS_ADULT", AdultText(lvl), nil, { lvl = lvl, pick = pick })
      else
        pick(lvl)
      end
    end)
  end
  Q:Show()
  MarkQ()
end

-- ---------- Questionnaire : explication, puis classer des emotes ----------
-- Mode exercice : on montre la bonne réponse, sans score minimum (sauf si
-- ns.QUIZ_MIN_SCORE est monté dans TWS_Data.lua).
local QZ, qz = nil, {}

local function QuizPool()
  local pool = {}
  for _, q in ipairs(ns.QUIZ or {}) do
    if q.text and not q.text:find("^%[") then pool[#pool + 1] = q end
  end
  -- Mélange
  for i = #pool, 2, -1 do
    local j = math.random(i)
    pool[i], pool[j] = pool[j], pool[i]
  end
  local n = math.min(ns.QUIZ_QUESTIONS or 6, #pool)
  local out = {}
  for i = 1, n do out[i] = pool[i] end
  return out
end

local function EmoteLine(text)
  local who = UnitName("player") or "Toi"
  return "« " .. who .. " " .. L[text]:gsub("%%t", Fr() and "le kobold" or "the kobold") .. " »"
end

local ShowQuestion, ShowEnd

local function ShowIntro()
  qz.intro:Show(); qz.quiz:Hide(); qz.done:Hide()
end

ShowQuestion = function()
  qz.intro:Hide(); qz.quiz:Show(); qz.done:Hide()
  local q = qz.list[qz.i]
  qz.num:SetText(L["Question "] .. qz.i .. " / " .. #qz.list)
  qz.emote:SetText(EmoteLine(q.text))
  qz.feedback:SetText("")
  qz.answered = false
  qz.next:Hide()
  for lvl = 1, 3 do qz.choices[lvl]:Enable() qz.choices[lvl]:SetText(LEVELS[lvl]) end
end

local function Answer(lvl)
  if qz.answered or not qz.list or not qz.list[qz.i] then return end
  qz.answered = true
  local q = qz.list[qz.i]
  local good = (lvl == q.lvl)
  if good then qz.score = qz.score + 1 end
  for l = 1, 3 do
    qz.choices[l]:Disable()
    if l == q.lvl then qz.choices[l]:SetText("|cff00ff00" .. LEVELS[l] .. "|r")
    elseif l == lvl then qz.choices[l]:SetText("|cffff4040" .. LEVELS[l] .. "|r") end
  end
  local t = TIERS[q.lvl]
  qz.feedback:SetText((good and L["|cff00ff00Bonne réponse !|r"] or (L["|cffff4040Pas tout à fait.|r Bonne réponse : |cffffd100"] .. LEVELS[q.lvl] .. "|r")) ..
    "\n|cffaaaaaa" .. LEVELS[q.lvl] .. " : " .. (Fr() and t.fr or t.en) .. "|r")
  qz.next:SetText(qz.i < #qz.list and L["Suivant"] or L["Voir le résultat"])
  qz.next:Show()
end

ShowEnd = function()
  qz.intro:Hide(); qz.quiz:Hide(); qz.done:Show()
  local n, sc, min = #qz.list, qz.score, ns.QUIZ_MIN_SCORE or 0
  local txt = L["Résultat : |cffffd100"] .. sc .. " / " .. n .. "|r\n\n"
  if min > 0 and sc < min then
    txt = txt .. L["|cffff4040Il faut au moins "] .. min .. L[" bonnes réponses pour débloquer les registres au-dessus de Vanilla.|r Tu peux recommencer quand tu veux (/tw questionnaire)."]
    qz.passed = false
  else
    if sc == n and n > 0 then
      S().quizPassed = time()
      txt = txt .. L["|cff00ff00Sans faute !|r Le questionnaire ne reviendra plus chaque semaine."] .. "\n"
    else
      txt = txt .. L["Le questionnaire reviendra chaque semaine jusqu'à un sans-faute."] .. "\n"
    end
    txt = txt .. (sc == n and L["Parfait, tu as l'œil."] or L["Les registres demandent un peu de pratique : en cas de doute, choisis toujours le registre le plus haut."]) ..
      L["\n\nChoisis maintenant le registre maximum des emotes que tu acceptes de voir."]
    qz.passed = true
  end
  qz.result:SetText(txt)
end

local function StartQuiz()
  qz.list = QuizPool()
  qz.i, qz.score = 1, 0
  if #qz.list == 0 then ShowEnd() return end
  ShowQuestion()
end

function ns.OpenQuiz()
  if not QZ then
    QZ = Window("TWSQuiz", 530, 420)
    tinsert(UISpecialFrames, "TWSQuiz")
    QZ.title:SetText(L["TrasherWorldSafe — Les registres de langue"])
    local function Panel()
      local p = CreateFrame("Frame", nil, QZ)
      p:SetAllPoints()
      return p
    end

    -- Écran 1 : explication
    qz.intro = Panel()
    Text(qz.intro, 24, -42, 480):SetText(L["Chaque emote custom porte un registre de langue. Il sert à ce que chacun voie seulement ce qu'il accepte. Bien étiqueter tes emotes, c'est la base du respect entre contacts TWS."])
    for lvl = 0, 3 do
      local t = TIERS[lvl]
      local name = Text(qz.intro, 24, -96 - lvl * 54, 480, "GameFontNormal")
      name:SetText(lvl .. " — " .. LEVELS[lvl])
      Text(qz.intro, 24, -114 - lvl * 54, 480):SetText("|cffaaaaaa" .. (Fr() and t.fr or t.en) .. "|r")
    end
    Text(qz.intro, 24, -318, 480):SetText(L["Petit exercice : classe quelques emotes custom dans le bon registre (une emote custom n'est jamais Vanilla). Aucune note éliminatoire, c'est pour pratiquer."])
    Btn(qz.intro, L["Commencer"], 140, 120, -370, StartQuiz)
    Btn(qz.intro, L["Passer"], 140, 270, -370, function() QZ:Hide() ns.OpenQuestionnaire() end)

    -- Écran 2 : une question
    qz.quiz = Panel()
    qz.num = Text(qz.quiz, 24, -42, 480, "GameFontNormal")
    Text(qz.quiz, 24, -66, 480):SetText(L["Dans quel registre cette emote devrait-elle être étiquetée ?"])
    qz.emote = Text(qz.quiz, 24, -100, 480, "GameFontHighlight")
    qz.choices = {}
    for lvl = 1, 3 do
      qz.choices[lvl] = Btn(qz.quiz, LEVELS[lvl], 150, 24 + (lvl - 1) * 160, -160, function() Answer(lvl) end)
    end
    qz.feedback = Text(qz.quiz, 24, -240, 480)
    qz.next = Btn(qz.quiz, L["Suivant"], 160, 185, -370, function()
      if qz.i < #qz.list then qz.i = qz.i + 1 ShowQuestion() else ShowEnd() end
    end)

    -- Écran 3 : résultat
    qz.done = Panel()
    qz.result = Text(qz.done, 24, -60, 480, "GameFontHighlight")
    qz.choose = Btn(qz.done, L["Choisir mon registre"], 180, 175, -370, function()
      QZ:Hide()
      if qz.passed then ns.OpenQuestionnaire()
      else ns.SetTier(0) Print(L["registre : Vanilla jusqu'à la réussite du questionnaire."]) end
    end)
  end
  QZ:Show()
  ShowIntro()
end

-- ---------- Fenêtre de témoin ----------
local W, item

function ns.WitnessOpen() return W and W:IsShown() end

function ns.OpenWitness(it)
  item = it
  if not W then
    W = Window("TWSWitness", 530, 500)
    W.title:SetText(L["Vérification — quel est le registre de cette emote ?"])
    Text(W, 24, -40, 480):SetText(L["La liste de mots pense que cette emote est mal étiquetée. Compare-la aux exemples et choisis son vrai registre de langue. Juge seulement l'étiquette, pas tes goûts : une emote peut te déplaire et être bien étiquetée. Ça sert seulement aux avertissements, jamais à bloquer quelqu'un."])
    W.emote = Text(W, 24, -80, 480, "GameFontNormal")
    W.tags = Text(W, 24, -104, 480)
    TierBlocks(W, -140, function(lvl)
      W:Hide()
      ns.WitnessResult(item, lvl)
      C_Timer.After(2, ns.NextWitness)
    end, 1)
    Btn(W, L["Je ne sais pas / passer"], 170, 24, -462, function()
      W:Hide()
      C_Timer.After(2, ns.NextWitness)
    end)
  end
  W.emote:SetText("|cffff8000" .. Ambiguate(it.from, "short") .. " " .. it.text .. "|r")
  W.tags:SetText(L["Étiquette donnée : |cffffffff"] .. ns.Tag(it.lvl) ..
    L["|r     La liste de mots voit au moins : |cffffffff"] .. ns.Tag(it.detected or 0) .. "|r")
  W:Show()
end
