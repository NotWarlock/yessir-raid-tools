-- PageTimers.lua: the "Timers" page. Pull and break timers, and the battle res tracker settings.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local T, B = ns.Timers, ns.BRez

local tp = {}
ns.ui.timers = tp

local function build(page)
    local half = math.floor((PAGE_W - 12) / 2)
    local inner = half - 28

    local c1 = W.Card(page, "Pull and break timers", half, BODY_H)
    c1:SetPoint("TOPLEFT", 0, 0)
    tp.pullSec = W.Slider(c1, "Pull timer length", inner, 3, 30, 1,
        function() return T.PullDefault() end, function(v) if ns.db then ns.db.pullDefault = v end end,
        function(v) return v .. " s" end)
    tp.pullSec:SetPoint("TOPLEFT", 14, -36)
    tp.pull = W.Button(c1, "Start pull timer", 150, function() T.StartPull() end, true)
    tp.pull:SetPoint("TOPLEFT", 14, -86)
    tp.breakMin = W.Slider(c1, "Break length", inner, 1, 30, 1,
        function() return T.BreakDefault() end, function(v) if ns.db then ns.db.breakDefault = v end end,
        function(v) return v .. " min" end)
    tp.breakMin:SetPoint("TOPLEFT", 14, -134)
    tp.brk = W.Button(c1, "Start break timer", 150, function() T.StartBreak() end, true)
    tp.brk:SetPoint("TOPLEFT", 14, -184)
    tp.cancel = W.Button(c1, "Cancel timer", 110, function() T.Cancel(true) end)
    tp.cancel:SetPoint("LEFT", tp.brk, "RIGHT", 8, 0)
    -- break picture (belongs with the break timer)
    local pl = W.Text(c1, 12, C.text)
    pl:SetPoint("TOPLEFT", 14, -244)
    pl:SetText("Break picture")
    tp.pic = W.Dropdown(c1, 190, function() return T.PictureLabel(T.PictureKey()) end, function()
        local items = { { key = "off", label = T.PictureLabel("off") }, { key = "random", label = T.PictureLabel("random") } }
        for _, c in ipairs(T.PICS) do items[#items + 1] = { key = c.key, label = c.label } end
        return { items = items, onPick = function(it)
            if ns.db then ns.db.breakPicture = it.key end
            tp.pic:Refresh()
            T.RepaintTimer()
        end }
    end)
    tp.pic:SetPoint("TOPLEFT", 130, -240)
    tp.sync = W.Toggle(c1, "Show on everyone's screen", "Group members with the addon see the timer too.", inner,
        function() return T.SyncOn() end, function(v) if ns.db then ns.db.timerSync = v and true or false end end)
    tp.sync:SetPoint("TOPLEFT", 14, -292)
    tp.chat = W.Toggle(c1, "Announce in raid chat", "Posts \"Pull in 10 / 5 / 3 / 2 / 1\" and break messages.", inner,
        function() return T.ChatOn() end, function(v) if ns.db then ns.db.timerChat = v and true or false end end)
    tp.chat:SetPoint("TOPLEFT", 14, -336)
    local hint = W.Text(c1, 10, C.dim)
    hint:SetPoint("TOPLEFT", 14, -392)
    hint:SetWidth(inner)
    hint:SetText("Only the raid leader or an assistant can start a timer. Commands: /pull 10, /break 5, /pull cancel (also /yrt pull ...). Drag the timer to move it.")

    -- spoken countdown
    local VH = 232
    local c2 = W.Card(page, "Voice countdown", half, VH)
    c2:SetPoint("TOPLEFT", half + 12, 0)
    local D = ns.Deaths
    tp.voice = W.Toggle(c2, "Voice countdown", "Says 5, 4, 3, 2, 1 out loud, for pulls and breaks.", inner,
        function() return T.VoiceOn() end, function(v) if ns.db then ns.db.timerVoice = v and true or false end end)
    tp.voice:SetPoint("TOPLEFT", 14, -36)
    local vl = W.Text(c2, 12, C.text)
    vl:SetPoint("TOPLEFT", 14, -94)
    vl:SetText("Countdown voice")
    tp.vsel = W.Dropdown(c2, 190, function() return T.VoiceLabel(T.VoiceKey()) end, function()
        local items = { { key = "mix", label = T.VoiceLabel("mix") } }
        for _, c in ipairs(T.VOICES) do items[#items + 1] = { key = c.key, label = c.label } end
        return { items = items, onPick = function(it)
            if ns.db then ns.db.timerVoiceSet = it.key end
            tp.vsel:Refresh()
            T.TestVoice()
        end }
    end)
    tp.vsel:SetPoint("TOPLEFT", 140, -90)
    local sl = W.Text(c2, 12, C.text)
    sl:SetPoint("TOPLEFT", 14, -138)
    sl:SetText("Sound Level")
    tp.level = W.Dropdown(c2, 190, function() return D.SoundLabel(D.SoundKey()) end, function()
        local items = {}
        for _, c in ipairs(D.SOUNDS) do items[#items + 1] = { key = c.key, label = c.label } end
        return { items = items, onPick = function(it)
            if ns.db then ns.db.deathSoundFile = it.key end
            tp.level:Refresh()
            if ns.RefreshMeme then ns.RefreshMeme() end
            T.TestVoice()
        end }
    end)
    tp.level:SetPoint("TOPLEFT", 140, -134)
    tp.test = W.Button(c2, "Test voice", 120, function() T.TestVoice() end)
    tp.test:SetPoint("TOPLEFT", 14, -184)

    -- battle res tracker
    local c3 = W.Card(page, "Battle res tracker", half, BODY_H - VH - 12)
    c3:SetPoint("TOPLEFT", half + 12, -(VH + 12))
    local d = W.Text(c3, 10, C.dim)
    d:SetPoint("TOPLEFT", 14, -32)
    d:SetWidth(inner)
    d:SetText("A Rebirth icon that lists, by name, every druid in your group who can cast it right now. The icon is greyed out when no druid is ready, or when there are none. Rebirth is not shared in this version, so cooldowns are taken from spell casts and reset after every boss.")
    tp.show = W.Toggle(c3, "Show the tracker", "Drag it anywhere; drag its corner to resize.", inner,
        function() return B.ShowOn() end, function(v) if ns.db then ns.db.brezShow = v and true or false end B.Repaint() end)
    tp.show:SetPoint("TOPLEFT", 14, -96)
    tp.raidOnly = W.Toggle(c3, "Only in a raid group", "Hide it in parties and when solo. Off by default.", inner,
        function() return B.RaidOnly() end,
        function(v) if ns.db then ns.db.brezRaidOnly = v and true or false end B.Repaint() end)
    tp.raidOnly:SetPoint("TOPLEFT", 14, -140)
    tp.lock = W.Toggle(c3, "Lock position", "Stops the tracker from being dragged. Untick to move it.", inner,
        function() return B.Locked() end,
        function(v) if ns.db then ns.db.brezLock = v and true or false end B.Repaint() end)
    tp.lock:SetPoint("TOPLEFT", 14, -184)
    tp.reset = W.Button(c3, "Reset position and size", 190, function() B.ResetPosition() end)
    tp.reset:SetPoint("TOPLEFT", 14, -232)
end

function ns.RefreshTimers()
    if not tp.pull then return end
    for _, k in ipairs({ "pullSec", "breakMin", "sync", "chat", "voice", "vsel", "level", "show", "raidOnly", "lock", "pic" }) do tp[k]:Refresh() end
end

ns.RegisterPage({ key = "timers", label = "Timers", title = "Timers and battle res", sub = "Pull and break timers, and the battle res tracker.", order = 66,
    build = build, refresh = function() ns.RefreshTimers() end })
