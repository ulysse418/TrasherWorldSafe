-- TrasherWorldSafe : liste des contacts TWS (par personnage)
-- Pour chaque contact : inviter dans le groupe, inviter dans la guilde, retirer.
-- En bas : ajouter un contact, inviter les joueurs TWS du groupe ou de la
-- guilde, et voir les joueurs bloqués.

local ADDON, ns = ...
local L = ns.L

local ROWS = 10
local W, rows, page, showBlocked = nil, {}, 1, false

local function S() return TWS_Settings or {} end
local function Cmd(c) if SlashCmdList and SlashCmdList.TRASHERWS then SlashCmdList.TRASHERWS(c) end end
local function Print(m) print(L["|cffff8800TrasherWorldSafe|r : "] .. m) end

local function Btn(parent, text, w, x, y, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, 22)
  b:SetPoint("TOPLEFT", x, y)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

-- Où est ce contact en ce moment (si le jeu le sait) : groupe, guilde, amis
local function Status(name)
  local short = Ambiguate(name, "short")
  if (UnitInParty and UnitInParty(short)) or (UnitInRaid and UnitInRaid(short)) then
    return L["|cff00ff00dans ton groupe|r"], true
  end
  local want = short:lower()
  if IsInGuild and IsInGuild() and GetNumGuildMembers then
    for i = 1, GetNumGuildMembers() do
      local n, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
      if n and Ambiguate(n, "short"):lower() == want then
        return online and L["|cff40ff40guilde, en ligne|r"] or L["|cff888888guilde, hors ligne|r"], true, true
      end
    end
  end
  if C_FriendList and C_FriendList.GetNumFriends then
    for i = 1, C_FriendList.GetNumFriends() do
      local f = C_FriendList.GetFriendInfoByIndex(i)
      if f and f.name and Ambiguate(f.name, "short"):lower() == want then
        return f.connected and L["|cff40ff40ami, en ligne|r"] or L["|cff888888ami, hors ligne|r"]
      end
    end
  end
  return "|cff666666?|r"
end

local function GroupInvite(name)
  if C_PartyInfo and C_PartyInfo.InviteUnit then C_PartyInfo.InviteUnit(name)
  elseif InviteUnit then InviteUnit(name) end
  Print(L["invitation de groupe envoyée à "] .. name .. ".")
end

local function GuildInvite(name)
  if not (CanGuildInvite and CanGuildInvite()) then
    Print(L["tu n'as pas la permission d'inviter dans ta guilde."])
    return
  end
  if C_GuildInfo and C_GuildInfo.Invite then C_GuildInfo.Invite(name)
  elseif GuildInvite then GuildInvite(name) end
  Print(L["invitation de guilde envoyée à "] .. name .. ".")
end

ns.OnRelocalize(function()
  ns.TrTable(StaticPopupDialogs.TWS_REMOVE_CONTACT, { text = true, button1 = true, button2 = true })
end)
StaticPopupDialogs["TWS_REMOVE_CONTACT"] = {
  text = L["Retirer %s de tes contacts TWS ?\n\nVous ne verrez plus les emotes custom de l'autre. Il faudra vous réinviter."],
  button1 = L["Retirer"], button2 = L["Annuler"],
  OnAccept = function(_, name) Cmd(L["leave "] .. name) if ns.RefreshContacts then ns.RefreshContacts() end end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function Sorted(t)
  local list = {}
  for _, n in pairs(t or {}) do list[#list + 1] = n end
  table.sort(list, function(a, b) return a:lower() < b:lower() end)
  return list
end

local function Refresh()
  if not W or not W:IsShown() then return end
  local s = S()
  local list = Sorted(showBlocked and s.block or s.friends)
  local pend = 0
  for _ in pairs(s.pending or {}) do pend = pend + 1 end
  W.title:SetText(showBlocked and (L["Joueurs bloqués ("] .. #list .. ")")
    or (L["Contacts TWS de "] .. (UnitName("player") or L["ce perso"]) .. " (" .. #list .. ")"))
  W.info:SetText(showBlocked and L["Les blocages s'appliquent à tous tes persos."]
    or (pend > 0 and (pend .. L[" invitation(s) en attente de réponse."]) or L["Chaque perso a sa propre liste, comme une liste d'amis."]))
  local pages = math.max(1, math.ceil(#list / ROWS))
  if page > pages then page = pages end
  W.pageText:SetText(#list == 0 and (showBlocked and L["Personne de bloqué."] or L["Aucun contact. Ajoutes-en un en bas."]) or (page .. " / " .. pages))
  for i = 1, ROWS do
    local name, r = list[(page - 1) * ROWS + i], rows[i]
    if name then
      r.name = name
      if showBlocked then
        r.text:SetText("|cffff6060" .. name .. "|r")
        r.status:SetText("")
        r.grp:Hide() r.gld:Hide()
        r.del:SetText(L["Débloquer"])
      else
        local st, inGroup, inGuild = Status(name)
        r.text:SetText(name)
        r.status:SetText(st)
        r.grp:Show() r.gld:Show()
        if inGroup then r.grp:Disable() else r.grp:Enable() end
        if inGuild or not (IsInGuild and IsInGuild()) then r.gld:Disable() else r.gld:Enable() end
        r.del:SetText(L["Retirer"])
      end
      r:Show()
    else
      r:Hide()
    end
  end
  W.blockedBtn:SetText(showBlocked and L["Voir mes contacts"] or L["Voir les bloqués"])
  for _, w in ipairs(W.addWidgets) do if showBlocked then w:Hide() else w:Show() end end
end
ns.RefreshContacts = Refresh

function ns.OpenContacts()
  if not W then
    W = CreateFrame("Frame", "TWSContacts", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    W:SetSize(520, 440)
    W:SetPoint("CENTER")
    W:SetFrameStrata("DIALOG")
    if ns.Toplevel then ns.Toplevel(W) end
    W:SetMovable(true)
    W:EnableMouse(true)
    W:RegisterForDrag("LeftButton")
    W:SetScript("OnDragStart", W.StartMoving)
    W:SetScript("OnDragStop", W.StopMovingOrSizing)
    if ns.Backdrop then ns.Backdrop(W) end
    local close = CreateFrame("Button", nil, W, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)
    W.title = W:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    W.title:SetPoint("TOP", 0, -18)
    W.info = W:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    W.info:SetPoint("TOP", 0, -36)

    for i = 1, ROWS do
      local r = CreateFrame("Frame", nil, W)
      r:SetSize(480, 24)
      r:SetPoint("TOPLEFT", 20, -56 - (i - 1) * 26)
      r.text = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
      r.text:SetPoint("LEFT", 4, 0)
      r.text:SetWidth(120)
      r.text:SetJustifyH("LEFT")
      r.status = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
      r.status:SetPoint("LEFT", 128, 0)
      r.status:SetWidth(120)
      r.status:SetJustifyH("LEFT")
      r.grp = Btn(r, L["Groupe"], 70, 252, -1, function() GroupInvite(r.name) end)
      r.gld = Btn(r, L["Guilde"], 70, 326, -1, function() GuildInvite(r.name) end)
      r.del = Btn(r, L["Retirer"], 80, 400, -1, function()
        if showBlocked then
          Cmd(L["unblock "] .. r.name)
          Refresh()
        else
          StaticPopup_Show("TWS_REMOVE_CONTACT", r.name, nil, r.name)
        end
      end)
      rows[i] = r
    end

    Btn(W, "<", 30, 20, -322, function() page = math.max(1, page - 1) Refresh() end)
    W.pageText = W:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    W.pageText:SetPoint("TOP", 0, -326)
    Btn(W, ">", 30, 470, -322, function() page = page + 1 Refresh() end)

    -- Ajouter / inviter en masse
    local lbl = W:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    lbl:SetPoint("TOPLEFT", 22, -356)
    lbl:SetText(L["Inviter un joueur (nom du perso) :"])
    local eb = CreateFrame("EditBox", nil, W, "InputBoxTemplate")
    eb:SetSize(170, 20)
    eb:SetPoint("TOPLEFT", 26, -372)
    eb:SetAutoFocus(false)
    local function AddTyped()
      local n = (eb:GetText() or ""):match("^%s*(.-)%s*$")
      if n ~= "" then Cmd(L["invite "] .. n) eb:SetText("") eb:ClearFocus() C_Timer.After(0.5, Refresh) end
    end
    eb:SetScript("OnEnterPressed", AddTyped)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local addBtn = Btn(W, L["Inviter"], 70, 204, -371, AddTyped)
    local grpBtn = Btn(W, L["Inviter TWS du groupe"], 150, 20, -402, function() Cmd(L["invite groupe"]) C_Timer.After(6, Refresh) end)
    local gldBtn = Btn(W, L["Inviter TWS de la guilde"], 150, 176, -402, function() Cmd(L["invite guilde"]) C_Timer.After(6, Refresh) end)
    W.addWidgets = { lbl, eb, addBtn, grpBtn, gldBtn }
    W.blockedBtn = Btn(W, L["Voir les bloqués"], 150, 350, -402, function()
      showBlocked = not showBlocked
      page = 1
      Refresh()
    end)
    W:SetScript("OnShow", Refresh)
  end
  W:Show()
  Refresh()
end

-- Mise à jour quand quelqu'un arrive ou part du groupe / de la guilde
local ev = CreateFrame("Frame")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("GUILD_ROSTER_UPDATE")
ev:RegisterEvent("FRIENDLIST_UPDATE")
ev:SetScript("OnEvent", function() Refresh() end)
