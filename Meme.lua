-- Meme.lua: the "Virgin tracker" joke. Picks a share of your group at random, calls them out in chat.
-- Pure fun: the pick is random and means nothing. Keep it to groups that are in on the joke.
local addonName, ns = ...

local M = {}
ns.Meme = M

M.CHANNELS = {
    { key = "GROUP", label = "Raid / party" },
    { key = "GUILD", label = "Guild" },
    { key = "SAY",   label = "Say" },
}

local OPENERS = {
    "VIRGIN TRACKER: scan complete. %d of %d tested positive: ",
    "VIRGIN TRACKER: results are in. %d of %d confirmed: ",
    "Scientists scanned the group. %d of %d are certified: ",
}
local CLOSERS = {
    "Results are 100%% scientific. Appeals are not accepted.",
    "Please touch grass and report back.",
    "The rest of you are probably lying.",
    "Treatment: a shower and a social life.",
    "This message was brought to you by sheer luck.",
}

local function db() return ns.db or {} end

function M.Percent() return tonumber(db().memePct) or 90 end
function M.Channel()
    local c = db().memeChannel
    for _, x in ipairs(M.CHANNELS) do if x.key == c then return c end end
    return "GROUP"
end
function M.ChannelLabel(key)
    for _, x in ipairs(M.CHANNELS) do if x.key == key then return x.label end end
    return "Raid / party"
end
function M.IncludeSelf() return db().memeSelf ~= false end

-- Random pick of the group: returns names, total.
function M.Pick(pct)
    pct = pct or M.Percent()
    local pool = {}
    local me = ns.PlayerKey and ns.PlayerKey()
    for _, c in ipairs(ns.ReadGroup()) do
        if M.IncludeSelf() or c.name ~= me then pool[#pool + 1] = c.display end
    end
    local total = #pool
    for i = total, 2, -1 do
        local j = math.random(1, i)
        pool[i], pool[j] = pool[j], pool[i]
    end
    local count = math.floor(total * pct / 100 + 0.5)
    count = math.max(0, math.min(total, count))
    local out = {}
    for i = 1, count do out[i] = pool[i] end
    table.sort(out)
    return out, total
end

-- Chat lines for a pick (names split over lines of at most ~230 characters).
function M.Lines(names, total)
    if #names == 0 then return { "VIRGIN TRACKER: nobody tested positive. Suspicious." } end
    local head = string.format(OPENERS[math.random(1, #OPENERS)], #names, total)
    local out, cur, first = {}, head, true
    for _, n in ipairs(names) do
        local piece = (first and "" or ", ") .. n
        if #cur + #piece > 230 and not first then
            out[#out + 1] = cur
            cur = "... " .. n
        else
            cur = cur .. piece
        end
        first = false
    end
    out[#out + 1] = cur .. "."
    out[#out + 1] = string.format(CLOSERS[math.random(1, #CLOSERS)])
    return out
end

local lastPost = 0
function M.Roll(post)
    if not (ns.ReadGroup and #ns.ReadGroup() > 0) then ns.Print("You are not in a group.") return nil end
    local names, total = M.Pick()
    local lines = M.Lines(names, total)
    M.last = lines
    if post then
        local now = (GetTime and GetTime()) or 0
        if now - lastPost < 10 then ns.Print("Easy there. Wait a few seconds between posts.") return lines end
        local choice = M.Channel()
        local ct
        if choice == "GUILD" then
            if IsInGuild and IsInGuild() then ct = "GUILD" else ns.Print("You are not in a guild.") return lines end
        elseif choice == "GROUP" then
            local c, why = ns.ResolveChannel("GROUP")
            if not c then ns.Print(why) return lines end
            ct = c
        else
            ct = "SAY"
        end
        local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
        if not send then ns.Print("This client has no chat API for addons.") return lines end
        lastPost = now
        for i, m in ipairs(lines) do
            local function go() pcall(send, m, ct) end
            if i == 1 or not (C_Timer and C_Timer.After) then go() else C_Timer.After((i - 1) * 0.6, go) end
        end
    end
    if ns.RefreshMeme then ns.RefreshMeme() end
    return lines
end
