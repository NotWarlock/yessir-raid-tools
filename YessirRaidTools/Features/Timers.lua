-- Timers.lua: pull and break timers. The leader or an assistant starts one; everyone with the addon sees it.
local addonName, ns = ...

local T = {}
ns.Timers = T

local state          -- { kind = "pull"|"break", endT, total }
local announced = {}
local frame

local function now() return (GetTime and GetTime()) or 0 end
local function db() return ns.db or {} end

function T.PullDefault() return tonumber(db().pullDefault) or 10 end
function T.BreakDefault() return tonumber(db().breakDefault) or 5 end
function T.SyncOn() return db().timerSync ~= false end
function T.ChatOn() return db().timerChat == true end
function T.BossModsOn() return db().timerBossMods ~= false end
function T.VoiceOn() return db().timerVoice ~= false end

-- Say a number from 1 to 5 out loud with the recorded clips in the Sounds folder (master sound channel).
-- Falls back to the game's text to speech if the clip cannot be played.
local SOUND_DIR = "Interface\\AddOns\\YessirRaidTools\\Sounds\\"

local function tts(text)
    local cv = C_VoiceChat
    if not (cv and cv.SpeakText) then return false end
    local vid = 0
    if C_TTSSettings and C_TTSSettings.GetVoiceOptionID then
        local ok, v = pcall(C_TTSSettings.GetVoiceOptionID, 0)
        if ok and type(v) == "number" then vid = v end
    end
    if pcall(cv.SpeakText, vid, text, 0, 100) then return true end
    local dest = (Enum and Enum.VoiceTtsDestination and Enum.VoiceTtsDestination.LocalPlayback) or 1
    return pcall(cv.SpeakText, vid, text, dest, 0, 100) and true or false
end

-- Countdown voices. Clips live in Sounds\\<voice>\\<level>\\ (level = the shared Sound Level). To add a voice:
-- cut 1.ogg to 5.ogg (and pull.ogg if it has a "pull now" call) for each level, then add a line here.
T.VOICES = {
    { key = "chartdown", label = "Chartdown", pull = true },
    { key = "gildown",   label = "Gildown",   pull = false },
    { key = "doofdown",  label = "Doofdown",  pull = false },
    { key = "facedown",  label = "Facedown",  pull = true },
}
-- DBM's own countdown voices (Corsica, Kolt, Smooth and any voice pack). Nothing from DBM is copied into this addon: if DBM is
-- installed its sound files are played from where DBM keeps them, and without DBM only the voices above are offered.
local function dbmVoices()
    local D = rawget(_G, "DBM")
    local out, seen = {}, {}
    if type(D) ~= "table" or type(D.GetCountSounds) ~= "function" then return out end
    local ok, list = pcall(D.GetCountSounds, D)
    if not ok or type(list) ~= "table" then return out end
    for k, e in pairs(list) do
        if type(e) == "table" then
            local path = e.path
            if type(path) ~= "string" and type(e.value) == "string" and string.find(e.value, "\\", 1, true) then path = e.value end
            local name = e.text
            if type(name) ~= "string" then name = (type(e.value) == "string" and not string.find(e.value, "\\", 1, true)) and e.value or (type(k) == "string" and k or nil) end
            if type(path) == "string" and path ~= "" and type(name) == "string" and not seen[path] then
                if string.sub(path, -1) ~= "\\" then path = path .. "\\" end
                seen[path] = true
                local shown = string.gsub(name, "^VP: ", "")
                out[#out + 1] = { key = "dbm:" .. name, label = "DBM: " .. shown, name = name, shown = shown, value = e.value, path = path, pull = false, dbm = true }
            end
        end
    end
    table.sort(out, function(a, b) return a.label < b.label end)
    return out
end
T.DbmVoices = dbmVoices

-- "DBM voice": whichever voice this player has picked in DBM for pull timers (DBM's default is Corsica).
local function dbmDefault()
    local list = dbmVoices()
    if #list == 0 then return nil end
    local D = rawget(_G, "DBM")
    local opts = type(D) == "table" and D.Options
    local want = type(opts) == "table" and (opts.PullVoice or opts.CountdownVoice)
    if want then
        for _, v in ipairs(list) do
            if v.value == want or v.name == want or v.shown == want then return v end
        end
    end
    for _, v in ipairs(list) do if string.find(string.lower(v.shown), "corsica", 1, true) then return v end end
    return list[1]
end

local function voiceByKey(k)
    for _, v in ipairs(T.VOICES) do if v.key == k then return v end end
    if k == "dbm" then
        local d = dbmDefault()
        if d then return { key = "dbm", label = "DBM voice (the one you use in DBM)", path = d.path, pull = false, dbm = true } end
    elseif type(k) == "string" and string.sub(k, 1, 4) == "dbm:" then
        for _, v in ipairs(dbmVoices()) do if v.key == k then return v end end
    end
end

-- Everything the voice picker offers, in order.
function T.VoiceChoices()
    local items = { { key = "mix", label = "Mix them all" } }
    local d = voiceByKey("dbm")
    if d then items[#items + 1] = { key = "dbm", label = d.label } end
    for _, c in ipairs(T.VOICES) do items[#items + 1] = { key = c.key, label = c.label } end
    for _, c in ipairs(dbmVoices()) do items[#items + 1] = { key = c.key, label = c.label } end
    return items
end

-- Saved choice: a voice key or "mix" (a random voice for every number). Until a choice is made, DBM's voice if DBM is there.
function T.VoiceKey()
    local v = db().timerVoiceSet
    if v == "mix" or voiceByKey(v) then return v end
    if v == nil and voiceByKey("dbm") then return "dbm" end
    return "chartdown"
end
function T.VoiceLabel(k)
    if k == "mix" then return "Mix them all" end
    local v = voiceByKey(k) return v and v.label or "Chartdown"
end

local function pickVoice(needPull)
    local k = T.VoiceKey()
    local v = voiceByKey(k)
    if v and v.dbm then return T.VOICES[1] end                 -- a DBM voice that could not play: the first built-in voice
    if v and (not needPull or v.pull) then return v end
    local pool = {}
    for _, c in ipairs(T.VOICES) do if not needPull or c.pull then pool[#pool + 1] = c end end
    if #pool == 0 then return T.VOICES[1] end
    return pool[math.random(1, #pool)]       -- "mix", a DBM voice that failed, or a voice without a pull call
end

local function cdPlay(file)
    local D = ns.Deaths
    local key = D and D.SoundKey and D.SoundKey() or "comp"
    local want = voiceByKey(T.VoiceKey())
    if want and want.dbm then
        if file == "pull.ogg" then return true end                       -- DBM's voices only count down, no "pull now" call
        local dpath = want.path .. file
        local played
        if D and D.PlayFile then played = D.PlayFile(dpath)
        elseif PlaySoundFile then
            local ok, willPlay = pcall(PlaySoundFile, dpath, ns.SoundChannel())
            played = ok and willPlay ~= false
        end
        if played then return true end
    end
    local voice = pickVoice(file == "pull.ogg")
    local path = SOUND_DIR .. voice.key .. "\\" .. key .. "\\" .. file
    if D and D.PlayFile then return D.PlayFile(path) end
    if not PlaySoundFile then return false end
    local ok, willPlay = pcall(PlaySoundFile, path, ns.SoundChannel())
    return ok and willPlay ~= false
end
T.PlayCountdown = cdPlay

function T.Speak(text, force)
    if not force and ns.SoundsOn and not ns.SoundsOn() then return false end
    local n = tonumber(text)
    if n and n >= 1 and n <= 5 and PlaySoundFile then
        if cdPlay(math.floor(n) .. ".ogg") then return true end
    end
    return tts(tostring(text))
end

-- Plays 5 4 3 2 1 for the "Test voice" button.
function T.TestVoice()
    for i = 5, 1, -1 do
        local delay = (5 - i) * 1.0
        if delay == 0 or not (C_Timer and C_Timer.After) then T.Speak(tostring(i), true)
        else C_Timer.After(delay, function() T.Speak(tostring(i), true) end) end
    end
end

function T.Active() return state end
function T.Remaining() return state and math.max(0, state.endT - now()) or 0 end

function T.Format(sec)
    sec = math.ceil(sec - 0.0001)
    if sec >= 60 then return string.format("%d:%02d", math.floor(sec / 60), sec % 60) end
    return tostring(sec)
end

local function chat(text)
    if not T.ChatOn() then return end
    if not (ns.CanManage and ns.CanManage()) then return end
    local ct = ns.ResolveChannel and ns.ResolveChannel("GROUP")
    if not ct then return end
    local fn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if fn then pcall(fn, text, ct) end
end

-- ----------------------------------------------------------------- display
local function build()
    local W = ns.W
    local C = W.C
    local f = W.Box(UIParent, { 0.076, 0.057, 0.046, 0.92 }, C.border, "YessirRaidToolsTimer")
    f:SetSize(260, 52)
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() f:StartMoving() end)
    f:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local point, _, relPoint, x, y = f:GetPoint()
        if ns.db and type(x) == "number" then ns.db.timerPos = { point = point, relPoint = relPoint, x = x, y = y } end
    end)
    local pos = db().timerPos
    f:ClearAllPoints()
    if pos and pos.point then f:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
    else f:SetPoint("TOP", UIParent, "TOP", 0, -160) end
    f.fill = f:CreateTexture(nil, "ARTWORK")
    f.fill:SetPoint("TOPLEFT", 1, -1)
    f.fill:SetPoint("BOTTOMLEFT", 1, 1)
    f.label = W.Text(f, 11, C.dim)
    f.label:SetPoint("TOPLEFT", 10, -7)
    f.time = W.Text(f, 20, C.text)
    f.time:SetPoint("RIGHT", -12, 0)
    f.close = CreateFrame("Button", nil, f)
    f.close:SetSize(16, 16)
    f.close:SetPoint("TOPLEFT", 6, -26)
    f.close.t = W.Text(f.close, 10, C.dim)
    f.close.t:SetPoint("CENTER", 0, 0)
    f.close.t:SetText("cancel")
    f.close:SetWidth(40)
    f.close:SetScript("OnClick", function() T.Cancel(true) end)
    -- picture shown under the break timer
    f.pic = f:CreateTexture(nil, "ARTWORK")
    f.pic:SetSize(114, 106)
    f.pic:SetPoint("TOP", f, "BOTTOM", 0, -6)
    f.pic:Hide()
    f:Hide()
    return f
end

-- Break pictures. To add one: put a .tga (width and height 64, 128 or 256) in Media\\ and add a line here.
-- weight (default 1) is how likely a picture is when "Random each break" is chosen; 0.16 is about a 3% "mega rare".
-- w and h are the used part of the image (the rest is padding); aspect is the shape on screen.
T.PICS = {
    { key = "break", label = "Conductive Seal", file = "break.tga",        w = 57,  h = 53,  tw = 64 },
    { key = "break1", label = "Guild Idiot", file = "break1.tga", w = 152, h = 256, tw = 256 },
    { key = "break2", label = "BUG", file = "break2.tga", w = 193, h = 256, tw = 256 },
    { key = "break3", label = "Tibet", file = "break3.tga", w = 256, h = 243, tw = 256 },
    { key = "break4", label = "Ben?", file = "break4.tga", w = 130, h = 256, tw = 256 },
}
-- pictures were renumbered when break1 was removed: an old saved choice of breakN (N 2-5) becomes break(N-1), once
local migrate = CreateFrame("Frame")
migrate:RegisterEvent("PLAYER_LOGIN")
migrate:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    local d = ns.db
    if not d or d.breakRenumbered then return end
    d.breakRenumbered = true
    local n = type(d.breakPicture) == "string" and tonumber(string.match(d.breakPicture, "^break(%d)$"))
    if n then d.breakPicture = (n == 1) and "break" or ("break" .. (n - 1)) end
end)
local function picByKey(k) for _, p in ipairs(T.PICS) do if p.key == k then return p end end end

-- Saved choice: a picture key, "random", or "off" (older versions saved true / false).
function T.PictureKey()
    local v = db().breakPicture
    if v == false or v == "off" then return "off" end
    if v == "random" then return "random" end
    if picByKey(v) then return v end
    return "off"                          -- nothing chosen yet: no picture
end
function T.PictureLabel(k)
    if k == "off" then return "No picture" end
    if k == "random" then return "Random each break" end
    local p = picByKey(k) return p and p.label or "Gauntlet"
end

local shownPic     -- the picture used for the current break (random is picked once per break)
local lastPic      -- the previous random pick, so the same one does not come up twice in a row
local function randomPic()
    local total = 0
    for _, p in ipairs(T.PICS) do if p ~= lastPic then total = total + (p.weight or 1) end end
    local r = math.random() * total
    for _, p in ipairs(T.PICS) do
        if p ~= lastPic then
            r = r - (p.weight or 1)
            if r <= 0 then return p end
        end
    end
    return T.PICS[1]
end
local function currentPic()
    local k = T.PictureKey()
    if k == "off" then return nil end
    if k == "random" then
        if not shownPic then shownPic = randomPic() lastPic = shownPic end
        return shownPic
    end
    return picByKey(k)
end

local lastTxt, lastKind, lastRed
local function paint()
    if not frame then frame = build() end
    if not state then frame:Hide() lastTxt, lastKind, lastRed, shownPic = nil, nil, nil, nil return end
    local W = ns.W
    local rem = T.Remaining()
    local red = state.kind == "pull" and rem <= 5
    if red ~= lastRed or state.kind ~= lastKind then     -- colour and label only change now and then
        local r, g, b = W.Accent()
        if red then r, g, b = 0.95, 0.35, 0.3 end
        frame.fill:SetColorTexture(r, g, b, 0.35)
        frame.label:SetText(state.kind == "pull" and "PULL" or "BREAK")
        lastRed, lastKind = red, state.kind
    end
    local pct = state.total > 0 and (rem / state.total) or 0
    frame.fill:SetWidth(math.max(1, (frame:GetWidth() - 2) * pct))
    local pic = state.kind == "break" and currentPic() or nil
    if pic then
        if frame.picKey ~= pic.key then
            frame.picKey = pic.key
            frame.pic:SetTexture("Interface\\AddOns\\YessirRaidTools\\Media\\" .. pic.file)
            frame.pic:SetTexCoord(0, pic.w / pic.tw, 0, pic.h / (pic.th or pic.tw))
            local sz = pic.sz or 130
            frame.pic:SetSize(pic.w >= pic.h and sz or sz * pic.w / pic.h, pic.h >= pic.w and sz or sz * pic.h / pic.w)
        end
        frame.pic:Show()
    else
        frame.pic:Hide()
    end
    local txt = T.Format(rem)
    if txt ~= lastTxt then frame.time:SetText(txt) lastTxt = txt end
    frame:Show()
end

function T.RepaintTimer() if state then paint() end end

-- ----------------------------------------------------------------- driving
local function announceStep(rem)
    if not state then return end
    local s = math.ceil(rem - 0.0001)
    if state.kind == "pull" then
        if (s == 10 or s == 5 or s == 3 or s == 2 or s == 1) and not announced[s] and s <= state.total then
            announced[s] = true
            chat("Pull in " .. s)
        end
    elseif s == 60 and not announced[60] and state.total > 60 then
        announced[60] = true
        chat("Break ends in 1 minute")
    end
    if s <= 5 and s >= 1 and s < state.total and not announced["b" .. s] then
        announced["b" .. s] = true
        if T.VoiceOn() then T.Speak(tostring(s)) end
    end
end

function T.Tick()
    if not state then return end
    local rem = T.Remaining()
    if rem <= 0 then
        local kind = state.kind
        state = nil
        if kind == "pull" then
            chat("Pull now!")
            if T.VoiceOn() then cdPlay("pull.ogg") end
        else chat("Break is over. Back to your spots!") end
        paint()
        return
    end
    announceStep(rem)
    paint()
end

local ticker
local function ensureTicker()
    if ticker or not (C_Timer and C_Timer.NewTicker) then return end
    ticker = C_Timer.NewTicker(0.1, function()
        T.Tick()
        if not state and ticker then ticker:Cancel() ticker = nil end
    end)
end

local function begin(kind, seconds)
    seconds = math.max(1, math.min(3600, math.floor(tonumber(seconds) or 0)))
    state = { kind = kind, endT = now() + seconds, total = seconds, startT = now() }
    announced = {}
    if kind == "break" then chat(string.format("Break for %d minute(s)", math.max(1, math.floor(seconds / 60 + 0.5)))) end
    ensureTicker()
    T.Tick()
end

local function broadcast(text)
    if T.SyncOn() and IsInGroup and IsInGroup() then ns.SendPayload("T", text, "GROUP") end
end

-- DBM and BigWigs only react to their own addon messages, so the same timer is also sent in their format. Only the leader or an
-- assistant gets here (they check that on their side too). DBM: prefix "D4", "PT<tab>seconds<tab>map id" (breaks "BT").
-- BigWigs: prefix "BigWigs", "P^Pull^seconds" ("P^Break^seconds"). 0 seconds cancels.
local function sendOk(res)
    if res == nil or res == true or res == 0 then return true end
    local E = Enum and Enum.SendAddonMessageResult
    return E ~= nil and res == E.Success
end

-- True while the game's own countdown is being started. On some clients that call runs the /pull command again,
-- which is YRT's own handler: without this guard each pull started itself again until the stack overflowed.
local countdownBusy = false

local function bossMods(kind, seconds)
    local dbg = db().timerDebug
    local function say(msg) if dbg then ns.Print("[pull debug] " .. msg) end end
    if not T.BossModsOn() then say("DBM/BigWigs link is switched off") return end
    if not (IsInGroup and IsInGroup()) then say("not in a group, nothing sent to DBM/BigWigs") return end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then say("addon messages are locked") return end
    local channel = ns.ResolveChannel and ns.ResolveChannel("GROUP")
    local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if not channel or not send then say("no channel or no send function") return end
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    local map = (GetInstanceInfo and select(8, GetInstanceInfo())) or 0
    local dbm = kind == "pull" and ("PT\t" .. seconds .. "\t" .. tostring(map)) or ("BT\t" .. seconds)
    local bw = "P^" .. (kind == "pull" and "Pull" or "Break") .. "^" .. seconds
    -- Current DBM and BigWigs mostly follow the game's own countdown (the one /pull in the default UI starts)
    if kind == "pull" and C_PartyInfo and C_PartyInfo.DoCountdown then
        countdownBusy = true
        local ok, err = pcall(C_PartyInfo.DoCountdown, seconds)
        countdownBusy = false
        say(ok and ("game countdown started: " .. seconds) or ("game countdown refused: " .. tostring(err)))
    else
        say("this client has no game countdown (C_PartyInfo.DoCountdown)")
    end
    -- newer DBM message: "name-realm<tab>protocol<tab>PT<tab>seconds<tab>map" on prefix "D5"
    local me = UnitName and UnitName("player") or "?"
    local realm = GetNormalizedRealmName and GetNormalizedRealmName() or ""
    local full = realm ~= "" and (me .. "-" .. realm) or me
    local d5 = full .. "\t1\t" .. (kind == "pull" and "PT" or "BT") .. "\t" .. seconds .. (kind == "pull" and ("\t" .. tostring(map)) or "")
    for _, m in ipairs({ { "D4", dbm }, { "D5", d5 }, { "BigWigs", bw } }) do
        local ok, res = pcall(send, m[1], m[2], channel)
        if not ok or not sendOk(res) then
            ns.Print("The game refused the " .. (m[1] == "BigWigs" and "BigWigs" or "DBM") .. " timer message (" .. tostring(ok and res or "error") .. ").")
        else
            say("sent " .. m[1] .. " on " .. channel .. ": " .. string.gsub(m[2], "\t", " | "))
        end
    end
end

-- /yrt pull voices: what DBM offers, and which one "DBM voice" plays.
function T.PrintVoices()
    local list = dbmVoices()
    if #list == 0 then ns.Print("DBM is not installed or does not list countdown voices here. Only the voices that come with YRT are used.") return end
    for _, v in ipairs(list) do ns.Print(v.label .. "  " .. v.path .. "1.ogg") end
    local d = dbmDefault()
    ns.Print("\"DBM voice\" plays: " .. (d and d.label or "none") .. ". Current choice: " .. T.VoiceLabel(T.VoiceKey()) .. ".")
end

-- /yrt pull debug: the next timers say what was sent to DBM and BigWigs, and what arrives from them.
function T.ToggleDebug()
    if not ns.db then return end
    ns.db.timerDebug = not ns.db.timerDebug
    ns.Print("Pull debug is " .. (ns.db.timerDebug and "ON: start a pull and read what is printed. Type /yrt pull debug again to turn it off." or "off."))
end

function T.StartPull(seconds)
    if countdownBusy then return false end
    if IsInGroup and IsInGroup() and not ns.CanManage() then ns.Print("Only the raid leader or an assistant can start a timer.") return false end
    seconds = tonumber(seconds) or T.PullDefault()
    begin("pull", seconds)
    broadcast("pull~" .. math.floor(seconds))
    bossMods("pull", seconds)
    return true
end

function T.StartBreak(minutes)
    if IsInGroup and IsInGroup() and not ns.CanManage() then ns.Print("Only the raid leader or an assistant can start a timer.") return false end
    minutes = tonumber(minutes) or T.BreakDefault()
    begin("break", minutes * 60)
    broadcast("break~" .. math.floor(minutes * 60))
    bossMods("break", minutes * 60)
    return true
end

function T.Cancel(send)
    if not state then return end
    if send and IsInGroup and IsInGroup() and not ns.CanManage() then
        state = nil paint() return          -- a regular member can only hide their own copy
    end
    local kind = state.kind
    state = nil
    paint()
    if send then broadcast("cancel~0") bossMods(kind, 0) end
end

ns.OnPayload.T = function(sender, channel, payload)
    if not T.SyncOn() then return end
    if ns.SenderTier(sender, channel) ~= "leader" then return end
    local me = ns.BaseName and ns.BaseName((UnitName and UnitName("player")) or "")
    if me and ns.BaseName and string.lower(ns.BaseName(sender)) == string.lower(me) then return end   -- our own message echoed back
    local kind, n = string.match(payload or "", "^(%a+)~(%d+)$")
    n = tonumber(n)
    if state and state.kind == kind and n and math.abs((state.endT - now()) - n) < 2 and now() - (state.startT or 0) < 3 then return end
    if kind == "pull" and n then begin("pull", n)
    elseif kind == "break" and n then begin("break", n)
    elseif kind == "cancel" then state = nil paint() end
end

-- A pull or break timer started with DBM or BigWigs by the raid leader or an assistant also runs here.
-- DBM: "PT<tab>seconds<tab>map" / "BT<tab>seconds"; BigWigs: "P^Pull^seconds" / "P^Break^seconds"; 0 seconds cancels.
function ns.OnBossModMessage(prefix, text, channel, sender)
    if db().timerDebug then ns.Print("[pull debug] got " .. prefix .. " on " .. tostring(channel) .. " from " .. tostring(sender) .. ": " .. string.gsub(tostring(text), "[%z\t]", " | ")) end
    if not T.BossModsOn() or not T.SyncOn() then return end
    if channel ~= "RAID" and channel ~= "PARTY" and channel ~= "INSTANCE_CHAT" then return end
    local kind, n
    if prefix == "D5" then
        local k, v = string.match(text, "^[^\t]*\t%d+\t(%u%u)\t(%d+)")
        if k == "PT" then kind = "pull" elseif k == "BT" then kind = "break" end
        n = tonumber(v)
    elseif prefix == "D4" then
        local k, v = string.match(text, "^(%u%u)\t(%d+)")
        if k == "PT" then kind = "pull" elseif k == "BT" then kind = "break" end
        n = tonumber(v)
    else
        local k, v = string.match(text, "^P%^(%a+)%^(%d+)")
        if k == "Pull" then kind = "pull" elseif k == "Break" then kind = "break" end
        n = tonumber(v)
    end
    if not kind or not n then return end
    local base = ns.BaseName and ns.BaseName(sender) or sender
    local lower = string.lower(base or "")
    if lower == (ns.PlayerKey and ns.PlayerKey() or "") then return end              -- our own message coming back
    if ns.SenderTier(sender, channel) ~= "leader" then return end
    if n == 0 then
        if state and state.kind == kind then state = nil paint() end
        return
    end
    -- the same timer arrives from YRT, DBM and BigWigs at once: start it once
    if state and state.kind == kind and math.abs((state.endT - now()) - n) < 2 and now() - (state.startT or 0) < 3 then return end
    begin(kind, n)
end

-- The game's own countdown (what /pull in the default UI, DBM and BigWigs start on current clients): show it here too.
local cd = CreateFrame("Frame")
for _, e in ipairs({ "START_PLAYER_COUNTDOWN", "CANCEL_PLAYER_COUNTDOWN" }) do pcall(cd.RegisterEvent, cd, e) end
cd:SetScript("OnEvent", function(_, event, _, remaining)
    if db().timerDebug then ns.Print("[pull debug] game countdown event " .. tostring(event) .. " " .. tostring(remaining)) end
    if not T.BossModsOn() or not T.SyncOn() then return end
    if event == "CANCEL_PLAYER_COUNTDOWN" then
        if state and state.kind == "pull" then state = nil paint() end
        return
    end
    if type(remaining) ~= "number" or remaining <= 0 then return end
    if state and state.kind == "pull" and math.abs((state.endT - now()) - remaining) < 2 and now() - (state.startT or 0) < 3 then return end
    begin("pull", remaining)
end)

-- ----------------------------------------------------------------- /pull and /break
-- Plain /pull 10, /break 5 and /pull cancel. If another addon (BigWigs, DBM...) already owns the command, ours
-- is added to theirs so both timers start; otherwise we register the command ourselves.
local function arg(msg)
    msg = string.lower(string.gsub(tostring(msg or ""), "^%s+", ""))
    if string.sub(msg, 1, 6) == "cancel" or msg == "stop" or msg == "0" then return "cancel" end
    return tonumber(string.match(msg, "^(%d+%.?%d*)"))
end

function T.SlashPull(msg)
    local a = arg(msg)
    if a == "debug" then T.ToggleDebug() elseif a == "cancel" then T.Cancel(true) else T.StartPull(a) end
end

function T.SlashBreak(msg)
    local a = arg(msg)
    if a == "cancel" then T.Cancel(true) else T.StartBreak(a) end
end

local function owners(cmd)
    local out = {}
    if type(SlashCmdList) ~= "table" then return out end
    for key, fn in pairs(SlashCmdList) do
        if key ~= "YESSIRPULL" and key ~= "YESSIRBREAK" and type(fn) == "function" then
            for i = 1, 20 do
                local s = _G["SLASH_" .. key .. i]
                if not s then break end
                if string.lower(s) == cmd then out[#out + 1] = key end
            end
        end
    end
    return out
end

local hooked = {}
local function claim(cmd, name, ours)
    local others = owners(cmd)
    if #others == 0 then
        _G["SLASH_" .. name .. "1"] = cmd
        SlashCmdList[name] = ours
        return
    end
    for _, key in ipairs(others) do
        if not hooked[key .. cmd] then
            hooked[key .. cmd] = true
            local theirs = SlashCmdList[key]
            local running = false
            SlashCmdList[key] = function(msg, ...)
                -- the countdown (ours or the other addon's) calling /pull back is the same pull, not a new one
                if countdownBusy or running then return end
                running = true
                pcall(ours, msg)
                local res = { pcall(theirs, msg, ...) }
                running = false
                if res[1] then return unpack(res, 2) end
            end
        end
    end
end

function T.RegisterSlash()
    if T.slashDone then return end
    T.slashDone = true
    claim("/pull", "YESSIRPULL", T.SlashPull)
    claim("/break", "YESSIRBREAK", T.SlashBreak)
end

local login = CreateFrame("Frame")
login:SetScript("OnEvent", function() T.RegisterSlash() end)
pcall(login.RegisterEvent, login, "PLAYER_LOGIN")
