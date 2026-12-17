-- Comms.lua: sending and receiving payloads (text notes, visual notes) over addon messages.
--
-- Wire format, one addon message each (255 byte limit):  kind~id~seq~total~data
--   kind  one letter: N = text note, V = visual note
--   id    6 hex characters identifying one transfer
--   data  a slice of the payload; slices are cut on UTF-8 character boundaries
-- Payload text is percent-escaped with ns.Esc so it never contains our separators.
local addonName, ns = ...

ns.PREFIX = "YRT"
ns.OnPayload = {}          -- ns.OnPayload[kind] = function(sender, channel, payload)
ns.rx = {}                 -- partially received transfers
ns.rxDone = {}             -- recently completed transfers, so a repeated message is not applied twice

local CHUNK, MAX_CHUNKS, MAX_BUFFERS, EXPIRE, MAX_PAYLOAD = 220, 400, 24, 90, 80000

local function safe(v)
    if type(issecretvalue) == "function" and issecretvalue(v) then return nil end
    return v
end

local function now() return (GetTime and GetTime()) or 0 end

-- ------------------------------------------------------------------ escaping
function ns.Esc(s)
    return (string.gsub(tostring(s or ""), "[%%~,;:|\r\n%z]", function(c)
        return string.format("%%%02X", string.byte(c))
    end))
end

function ns.Unesc(s)
    return (string.gsub(tostring(s or ""), "%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

-- Cut a payload into slices of at most `size` bytes without splitting a UTF-8 character.
function ns.SplitPayload(payload, size)
    size = size or CHUNK
    local out, i, n = {}, 1, #payload
    while i <= n do
        local j = math.min(i + size - 1, n)
        while j < n and j > i do
            local nextByte = string.byte(payload, j + 1)
            if nextByte >= 0x80 and nextByte < 0xC0 then j = j - 1 else break end
        end
        out[#out + 1] = string.sub(payload, i, j)
        i = j + 1
    end
    if #out == 0 then out[1] = "" end
    return out
end

local function newId()
    return string.format("%06x", math.random(0, 0xFFFFFF))
end

-- ------------------------------------------------------------------ sending
function ns.ResolveChannel(choice)
    if choice == "GUILD" then
        if IsInGuild and IsInGuild() then return "GUILD" end
        return nil, "You are not in a guild."
    end
    if choice == "WHISPER" then return "WHISPER" end
    if IsInGroup and IsInGroup() then
        local cat = LE_PARTY_CATEGORY_INSTANCE or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance)
        if cat and IsInGroup(cat) then return "INSTANCE_CHAT" end
        if IsInRaid() then return "RAID" end
        return "PARTY"
    end
    return nil, "You are not in a group."
end

local function resultOk(res)
    if res == nil or res == true then return true end
    local E = Enum and Enum.SendAddonMessageResult
    if E then
        if res == E.Success then return true end
        if res == E.AddonMessageThrottle or res == E.ChannelThrottle then return false, "throttle" end
        return false, "fail"
    end
    if res == 0 then return true end
    return false, "fail"
end

local queue, ticker, holdUntil = {}, nil, 0

local function stopTicker()
    if ticker then ticker:Cancel() ticker = nil end
end

local function pump()
    if #queue == 0 then stopTicker() return end
    if now() < holdUntil then return end
    local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if not send then
        ns.Print("This client has no addon message API.")
        queue = {} stopTicker() return
    end
    local m = queue[1]
    local ok, res = pcall(send, ns.PREFIX, m.text, m.channel, m.target)
    local good, why = true, nil
    if ok then good, why = resultOk(res) else good, why = false, "fail" end
    if good then
        table.remove(queue, 1)
        if m.onSent then m.onSent() end
        return
    end
    if why == "throttle" and (m.tries or 0) < 8 then
        m.tries = (m.tries or 0) + 1
        holdUntil = now() + 1.0
        return
    end
    if m.urgent and (m.fails or 0) < 5 then
        -- small time critical messages (cooldown reports) are not given up on: the game may only be blocking addon
        -- messages for a moment, for instance at the end of an encounter
        m.fails = (m.fails or 0) + 1
        holdUntil = now() + 5
        return
    end
    ns.Print("Sending failed (the game refused the message). Cancelled the rest of this transfer.")
    queue = {}
    stopTicker()
end

ns.PumpMessages = pump       -- one step of the send queue (the ticker calls this; tests call it directly)

-- Queue a payload for sending. choice: "GROUP", "GUILD" or "WHISPER" (with target).
-- Returns true, messageCount or false.
function ns.SendPayload(kind, payload, choice, target, urgent)
    local channel, err = ns.ResolveChannel(choice)
    if not channel then ns.Print(err) return false end
    if channel == "WHISPER" and (not target or target == "") then
        ns.Print("Type a player name to whisper.")
        return false
    end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        ns.Print("Addon messages are locked right now (encounter in progress). Try again after the fight.")
        return false
    end
    local parts = ns.SplitPayload(payload)
    if #parts > MAX_CHUNKS then ns.Print("That is too large to send.") return false end
    local id = newId()
    for i, part in ipairs(parts) do
        local entry = {
            text = string.format("%s~%s~%d~%d~%s", kind, id, i, #parts, part),
            channel = channel, target = target, urgent = urgent and true or nil,
        }
        -- urgent (small, time critical) messages jump ahead of long transfers waiting in the queue
        if urgent then table.insert(queue, math.min(i, #queue + 1), entry) else queue[#queue + 1] = entry end
    end
    if not ticker and C_Timer and C_Timer.NewTicker then
        ticker = C_Timer.NewTicker(0.15, pump)
    end
    return true, #parts
end

function ns.PendingMessages() return #queue end

-- ------------------------------------------------------------------ receiving
local function groupEntry(sender)
    local key = string.lower(sender)
    for _, c in ipairs(ns.ReadGroup()) do
        if c.name == key then return c end
    end
    return nil
end

-- Which tier a sender belongs to: leader (leader or assistant in my group), group (anyone else in my group),
-- groupguild (arrived on the GUILD channel), anyone (everybody else).
function ns.SenderTier(sender, channel)
    local entry = groupEntry(sender)
    if entry and (entry.rank or 0) >= 1 then return "leader" end
    if entry then return "group" end
    if channel == "GUILD" then return "groupguild" end
    return "anyone"
end

-- Returns accepted (true/false) and the sender's tier; the tier's rule says what to do on arrival.
function ns.IsTrustedSender(sender, channel)
    local tier = ns.SenderTier(sender, channel)
    return ns.NoteRule(tier).accept == true, tier
end

local function expire()
    local t, count, oldestKey, oldest = now(), 0, nil, nil
    for key, when in pairs(ns.rxDone) do
        if t - when > EXPIRE then ns.rxDone[key] = nil end
    end
    for key, buf in pairs(ns.rx) do
        if t - buf.t > EXPIRE then ns.rx[key] = nil
        else
            count = count + 1
            if not oldest or buf.t < oldest then oldest, oldestKey = buf.t, key end
        end
    end
    if count > MAX_BUFFERS and oldestKey then ns.rx[oldestKey] = nil end
end

-- CHAT_MSG_ADDON handler.
function ns.HandleAddonMessage(prefix, text, channel, sender)
    prefix, text, channel, sender = safe(prefix), safe(text), safe(channel), safe(sender)
    if (prefix == "D4" or prefix == "D5" or prefix == "BigWigs") and type(text) == "string" and type(sender) == "string" then
        if ns.OnBossModMessage then ns.OnBossModMessage(prefix, text, channel, sender) end   -- DBM / BigWigs pull and break timers
        return
    end
    if prefix ~= ns.PREFIX or type(text) ~= "string" or type(sender) ~= "string" then return end
    local base = ns.BaseName and ns.BaseName(sender) or string.match(sender, "^[^-]+")
    if not base then return end
    local lower = string.lower(base)
    if lower == ns.PlayerKey() then return end
    -- WoW Forever can show us as first name only or first + last; our own message may come back as the other spelling
    if GetUnitName then
        local ok, full = pcall(GetUnitName, "player", false)
        if ok and type(full) == "string" and full ~= "" and string.lower(full) == lower then return end
    end
    local kind, id, seq, total, data = string.match(text, "^(%a)~(%w+)~(%d+)~(%d+)~(.*)$")
    seq, total = tonumber(seq), tonumber(total)
    if not kind or not seq or not total or seq < 1 or seq > total or total > MAX_CHUNKS then return end
    expire()
    local key = base .. "|" .. id
    if ns.rxDone[key] then return end
    local buf = ns.rx[key]
    if not buf then
        buf = { kind = kind, total = total, parts = {}, got = 0, t = now() }
        ns.rx[key] = buf
    end
    if buf.total ~= total or buf.kind ~= kind then ns.rx[key] = nil return end
    if not buf.parts[seq] then
        buf.parts[seq] = data
        buf.got = buf.got + 1
    end
    if buf.got < buf.total then return end
    ns.rx[key] = nil
    ns.rxDone[key] = now()
    local payload = table.concat(buf.parts, "", 1, total)
    if #payload > MAX_PAYLOAD then return end
    local handler = ns.OnPayload[kind]
    if handler then handler(base, channel, payload) end
end

function ns.RegisterPrefix()
    local reg = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
    if reg then
        pcall(reg, ns.PREFIX)
        pcall(reg, "D4")          -- DBM and BigWigs timers, so we can show theirs too
        pcall(reg, "D5")
        pcall(reg, "BigWigs")
    end
end
