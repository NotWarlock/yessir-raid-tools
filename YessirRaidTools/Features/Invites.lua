-- Invites.lua: invite people who whisper you a keyword.
local addonName, ns = ...

local function safe(v)
    if type(issecretvalue) == "function" and issecretvalue(v) then return nil end
    return v
end
local function now() return (GetTime and GetTime()) or 0 end

local lastInvite = {}
ns.inviteLog = {}               -- newest first: { t = "HH:MM", name, word, ok, note }
ns.guildNames = {}

local function log(name, word, ok, note)
    table.insert(ns.inviteLog, 1, { t = (date and date("%H:%M")) or "", name = name, word = word, ok = ok, note = note })
    while #ns.inviteLog > 12 do table.remove(ns.inviteLog) end
    if ns.db and ns.db.inviteNotify then
        if ok then ns.Print(string.format("Invited %s (said \"%s\").", name, word))
        else ns.Print(string.format("Did not invite %s: %s.", name, note)) end
    end
    if ns.RefreshInvites then ns.RefreshInvites() end
end

function ns.ParseWords(str)
    local out, seen = {}, {}
    for word in string.gmatch(string.lower(tostring(str or "")), "[^,]+") do
        word = string.gsub(word, "^%s+", "")
        word = string.gsub(word, "%s+$", "")
        if word ~= "" and not seen[word] then seen[word] = true out[#out + 1] = word end
    end
    return out
end

-- mode "exact": the whole message is the keyword (a leading ! is ignored).
-- mode "word":  the keyword appears as a word anywhere in the message.
function ns.MatchKeyword(msg, words, mode)
    msg = string.lower(tostring(msg or ""))
    msg = string.gsub(msg, "^%s+", "")
    msg = string.gsub(msg, "%s+$", "")
    msg = string.gsub(msg, "%s+", " ")
    if msg == "" then return nil end
    local bare = string.gsub(msg, "^!", "")
    if mode == "word" then
        local padded = " " .. string.gsub(msg, "%p", " ") .. " "
        padded = string.gsub(padded, "%s+", " ")
        for _, w in ipairs(words) do
            if string.find(padded, " " .. w .. " ", 1, true) then return w end
        end
        return nil
    end
    for _, w in ipairs(words) do
        if msg == w or bare == w then return w end
    end
    return nil
end

-- GUILD_ROSTER_UPDATE: remember guild names so name-only checks work.
function ns.UpdateGuildNames()
    if not IsInGuild or not IsInGuild() then ns.guildNames = {} return end
    local names = {}
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local name = GetGuildRosterInfo(i)
        name = safe(name)
        if type(name) == "string" then names[string.lower(string.match(name, "^[^-]+") or name)] = true end
    end
    ns.guildNames = names
end

function ns.InviteAllowed(name, guid)
    local who = ns.db.inviteWho or "guild"
    if who == "any" then return true end
    local key = string.lower(name)
    if who == "plan" then
        local raid = ns.plan and ns.plan.raids[ns.raidIndex or 1]
        if raid then
            for _, party in ipairs(raid.parties) do
                for _, m in ipairs(party) do if m.key == key then return true end end
            end
        end
        return false, "not in the selected raid plan"
    end
    guid = safe(guid)
    if guid then
        if IsGuildMember and IsGuildMember(guid) then return true end
        if C_FriendList and C_FriendList.IsFriend and C_FriendList.IsFriend(guid) then return true end
    end
    if ns.guildNames[key] then return true end
    return false, "not in your guild or friends list"
end

local function reply(name, text)
    if not ns.db.inviteReply then return end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return end
    if SendChatMessage then pcall(SendChatMessage, text, "WHISPER", nil, name) end
end

-- CHAT_MSG_WHISPER handler.
function ns.HandleWhisper(msg, sender, guid)
    local db = ns.db
    if not db or not db.inviteOn then return end
    msg, sender = safe(msg), safe(sender)
    if type(msg) ~= "string" or type(sender) ~= "string" then return end
    local word = ns.MatchKeyword(msg, ns.ParseWords(db.inviteWords), db.inviteMode)
    if not word then return end
    local name = string.match(sender, "^[^-]+") or sender
    local key = string.lower(name)
    if key == ns.PlayerKey() then return end
    local t = now()
    if lastInvite[key] and t - lastInvite[key] < 10 then return end
    lastInvite[key] = t

    local allowed, why = ns.InviteAllowed(name, guid)
    if not allowed then log(name, word, false, why) return end
    for _, c in ipairs(ns.ReadGroup()) do
        if c.name == key then log(name, word, false, "already in your group") return end
    end
    if IsInGroup() and not ns.CanManage() then
        log(name, word, false, "you are not the leader or an assistant")
        return
    end
    local count = IsInGroup() and GetNumGroupMembers() or 1
    if count >= (tonumber(db.inviteMax) or 40) then
        log(name, word, false, "the group is full")
        reply(name, "Sorry, the group is full.")
        return
    end
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if not invite then log(name, word, false, "no invite API on this client") return end
    if IsInGroup() and not IsInRaid() and count >= 5 then
        local convert = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid
        if convert then
            convert()
            C_Timer.After(0.8, function() invite(name) end)
            log(name, word, true, "converted to raid first")
            return
        end
    end
    invite(name)
    log(name, word, true)
end

-- "Request to join" (the game's own request to the leader, not a whisper): accepted by the same rules as the keyword invites.
-- Somebody who is not allowed is left alone, so the game's normal accept/decline popup stays for you to decide.
local handledRequest = {}
function ns.HandleJoinRequests()
    local db = ns.db
    if not db or not db.inviteRequests then return end
    local getNext, getInfo, respond = GetNextPendingInviteConfirmation, GetInviteConfirmationInfo, RespondToInviteConfirmation
    if type(getNext) ~= "function" or type(getInfo) ~= "function" or type(respond) ~= "function" then return end
    local requestType = LE_INVITE_CONFIRMATION_REQUEST
    local invite = safe(getNext())
    if not invite or handledRequest[invite] then return end
    handledRequest[invite] = true
    local ctype, name, guid, _, willConvert = getInfo(invite)
    ctype, name, guid = safe(ctype), safe(name), safe(guid)
    if type(name) ~= "string" then return end
    if requestType ~= nil and ctype ~= requestType then return end        -- only people asking to join
    name = string.match(name, "^[^-]+") or name
    local key = string.lower(name)
    local allowed, why = ns.InviteAllowed(name, guid)
    if not allowed then log(name, "join request", false, why .. ", left for you to decide") return end
    if IsInGroup() and not ns.CanManage() then log(name, "join request", false, "you are not the leader or an assistant") return end
    local count = IsInGroup() and GetNumGroupMembers() or 1
    if count >= (tonumber(db.inviteMax) or 40) then log(name, "join request", false, "the group is full, left for you to decide") return end
    local ok = pcall(respond, invite, true)
    if ok then log(name, "join request", true, willConvert and "raid created" or nil)
    else log(name, "join request", false, "the game refused") end
    if ok and StaticPopup_Hide then pcall(StaticPopup_Hide, "GROUP_INVITE_CONFIRMATION") end
end

local reqFrame = CreateFrame("Frame")
pcall(reqFrame.RegisterEvent, reqFrame, "GROUP_INVITE_CONFIRMATION")
reqFrame:SetScript("OnEvent", function()
    if not (ns.db and ns.db.inviteRequests) then return end
    if C_Timer and C_Timer.After then C_Timer.After(0.3, ns.HandleJoinRequests) else ns.HandleJoinRequests() end
end)
