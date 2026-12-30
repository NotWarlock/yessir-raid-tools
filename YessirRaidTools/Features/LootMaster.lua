-- LootMaster.lua: the "Loot Master" addon, sideloaded into Yessir Raid Tools.
--
-- Two ways to hand out loot, picked by raid size (10-man = rolls, 20 and 40-man = loot council, changeable):
--   Council: every raider answers with a button (+ note); the council sees all answers next to gear and past wins,
--            votes, and the loot master awards.
--   Rolls:   raiders roll (1-100 main spec, 1-99 off spec); rolls are ranked for the loot master. A "roll-off" lets the
--            loot master pick raiders and the addon rolls for them in raid chat.
-- Every award is written to a loot history that is kept per day and shared between guild ranks 0 and 1.
--
-- Wire kinds (see Comms.lua), all fields escaped with ns.Esc, fields joined by ";":
--   l  session start (loot master -> group)      id;boss;mode;timer;council;items
--   r  a raider's answer (-> group)              sid;idx;resp;ilvl;equipped;note
--   v  a council vote (-> group)                 sid;idx;candidate
--   e  session event (loot master -> group)      sid;type;idx;a;b      types: A awarded, S roll started, R re-opened, G gone, X extend, E end
--   w  one history entry (-> guild, ranks 0/1)   see encodeEntry
--   q  history sync request (-> guild)           token;day:count:removed,...
--   y  history sync reply (-> guild)             entries joined by "|"
local addonName, ns = ...

local M = {}
ns.LM = M

M.RESP = {
    M = { label = "Main spec", rank = 1 },
    U = { label = "Upgrade",   rank = 2 },
    O = { label = "Off spec",  rank = 3 },
    T = { label = "Transmog",  rank = 4 },
    P = { label = "Pass",      rank = 9 },
}
M.COUNCIL_BUTTONS = { "M", "U", "O", "T", "P" }
M.ROLL_BUTTONS = { "M", "O", "P" }

local DEFAULTS = { mode = "auto", timer = 45, announce = true, announceStart = true, autoOffer = true, de = "", bags = true, autoBags = true, autoLow = false, autoLowTo = "", autoLowAll = true, autoTrade = false, owedShow = true }
local MAX_ITEMS = 12
local MAX_HIST = 20000

local function safe(v)
    if type(issecretvalue) == "function" and issecretvalue(v) then return nil end
    return v
end
local function nowT() return (time and time()) or 0 end
local function clock() return (GetTime and GetTime()) or 0 end
local function after(t, f)
    if C_Timer and C_Timer.After then C_Timer.After(t, f) else f() end
end

local function cfg()
    if not ns.db then return {} end
    local c = ns.db.lm
    if type(c) ~= "table" then c = {} ns.db.lm = c end
    for k, v in pairs(DEFAULTS) do if c[k] == nil then c[k] = v end end
    if type(c.council) ~= "table" then c.council = {} end
    return c
end
M.Config = cfg

-- WoW Forever shows a player as "First" or "First Last", and different parts of the game hand out either one. So a short name
-- is widened to the guild roster's full name when exactly one guildmate has that first name; everything (council list, senders,
-- votes, awards) then compares the same spelling.
local fullCache = { src = nil, n = -1, map = {} }
local function fullNames()
    local S = ns.Specs
    local roster = S and S.roster
    if type(roster) ~= "table" then return fullCache.map end
    if fullCache.src ~= roster or fullCache.n ~= #roster then
        local count, map = {}, {}
        for _, m in ipairs(roster) do
            local f = string.match(m.key or "", "^(%S+)%s")
            if f then count[f] = (count[f] or 0) + 1 map[f] = m end
        end
        for f, c in pairs(count) do if c > 1 then map[f] = nil end end
        fullCache = { src = roster, n = #roster, map = map }
    end
    return fullCache.map
end

local function keyOf(name)
    name = safe(name)
    if type(name) ~= "string" or name == "" then return nil end
    local b = (ns.BaseName and ns.BaseName(name)) or string.match(name, "^[^-]+") or name
    local key = string.lower(b)
    if not string.find(key, "%s") then
        local m = fullNames()[key]
        if m then return m.key, m.name end
    end
    return key, b
end
M.KeyOf = keyOf

local function me()
    local n = UnitName and safe(UnitName("player"))
    if GetUnitName then
        local ok, full = pcall(GetUnitName, "player", false)
        full = ok and safe(full) or nil
        if type(full) == "string" and #full > #(n or "") then n = full end
    end
    return keyOf(n or "")
end

local function linkName(link) return string.match(tostring(link or ""), "%[(.-)%]") or "?" end
local function linkId(link) return tonumber(string.match(tostring(link or ""), "item:(%d+)")) end
M.LinkName = linkName

local function reopenWindow()
    if ns.LMUI and ns.LMUI.Reopen then pcall(ns.LMUI.Reopen) end
end

local function refresh()
    if ns.LMUI and ns.LMUI.Refresh then pcall(ns.LMUI.Refresh) end
    if ns.RefreshLootMaster then pcall(ns.RefreshLootMaster) end
end

function M.On()
    if not ns.Sideload then return true end
    return ns.Sideload.IsOn("lootmaster")
end

-- ------------------------------------------------------------------ who is who
local function classOfKey(key)
    -- you yourself: always known, even alone or outside a group (solo test)
    local mk = me and me()
    if mk and mk == key and UnitClass then
        local ok, _, token = pcall(UnitClass, "player")
        if ok and type(token) == "string" then return token end
    end
    for _, c in ipairs(ns.ReadGroup and ns.ReadGroup() or {}) do
        if c.name == key or keyOf(c.name) == key then return c.class end
    end
    local S = ns.Specs
    if S then for _, m in ipairs(S.roster or {}) do if m.key == key then return m.class end end end
    return nil
end
M.ClassOf = classOfKey

local function senderRank(sender)
    local S = ns.Specs
    if not S then return nil end
    local key = keyOf(sender)
    for pass = 1, 2 do
        for _, m in ipairs(S.roster or {}) do
            if m.key == key then return tonumber(m.rankIndex) end
        end
        if pass == 1 and S.ReadRoster then S.ReadRoster() end
    end
    return nil
end

function M.SenderIsLeader(sender)
    local r = senderRank(sender)
    return r ~= nil and r <= 1
end

function M.Leader() return ns.IsLeadershipRank() end

-- Am I the master looter with a loot window open? Any slot with a candidate list says yes (slot 1 can be coins or a grey
-- item, which have none).
local function canMasterLoot()
    if not (GetMasterLootCandidate and GetNumLootItems) then return false end
    local n = tonumber(GetNumLootItems()) or 0
    for slot = 1, n do
        local ok, name = pcall(GetMasterLootCandidate, slot, 1)
        if ok and type(safe(name)) == "string" then return true end
    end
    return false
end

-- Step by step account of what the auto-give did, when switched on with /yclc autoloot debug.
local function trace(msg)
    if M.autoDebug then ns.Print("YCLC auto-give: " .. msg) end
end

-- /yclc autoloot: what the game and the settings say right now.
function M.AutoStatus()
    local c = cfg()
    local method, mlId = "?", nil
    if GetLootMethod then
        local ok, m, p, r = pcall(GetLootMethod)
        if ok then method = tostring(safe(m)) mlId = tostring(safe(p)) .. "/" .. tostring(safe(r)) end
    end
    ns.Print("YCLC auto-give: option " .. (c.autoLow and "ON" or "OFF") .. ", everything " .. (c.autoLowAll and "ON" or "OFF")
        .. ", target " .. ((c.autoLowTo or "") ~= "" and c.autoLowTo or "me") .. ", YCLC " .. (M.On() and "on" or "OFF"))
    ns.Print("Loot method: " .. method .. " (master looter slot " .. tostring(mlId) .. "). Council minimum quality " .. tostring((ns.Loot and ns.Loot.MinQuality and ns.Loot.MinQuality()) or "?")
        .. ", game loot threshold " .. tostring(GetLootThreshold and safe(GetLootThreshold()) or "?"))
    local n = (GetNumLootItems and tonumber(GetNumLootItems())) or 0
    ns.Print("Loot window items: " .. n .. ". I am master looter with a window open: " .. tostring(canMasterLoot()))
    if n == 0 then ns.Print("Open a corpse, then type /yclc autoloot again to see each slot.") end
    for slot = 1, n do
        local link = safe(GetLootSlotLink(slot))
        local cand = "no list"
        if GetMasterLootCandidate then
            local ok, name = pcall(GetMasterLootCandidate, slot, 1)
            if ok and type(safe(name)) == "string" then cand = "has candidates" end
        end
        ns.Print(string.format("  slot %d: %s  quality %s  %s", slot, type(link) == "string" and link or "(coins or no link)", tostring(link and M.SlotQuality(slot, link)), cand))
    end
end


-- Who may start a loot session: guild ranks 0/1, the raid leader or an assistant, or the master looter. Alone (no group) is allowed
-- so the test works on one character.
function M.CanRun()
    if M.Leader() then return true end
    if not (IsInGroup and IsInGroup()) then return true end
    if UnitIsGroupLeader and safe(UnitIsGroupLeader("player")) == true then return true end
    if UnitIsGroupAssistant and safe(UnitIsGroupAssistant("player")) == true then return true end
    return canMasterLoot()
end

local function senderMayRun(sender)
    if M.SenderIsLeader(sender) then return true end
    return ns.SenderTier and ns.SenderTier(sender, "RAID") == "leader"
end

-- ------------------------------------------------------------------ mode
function M.RaidSize()
    if GetInstanceInfo then
        local ok, _, _, _, _, maxPlayers = pcall(GetInstanceInfo)
        maxPlayers = ok and tonumber(safe(maxPlayers)) or nil
        if maxPlayers and maxPlayers > 5 then return maxPlayers end
    end
    return (GetNumGroupMembers and tonumber(GetNumGroupMembers())) or 1
end

function M.Mode()
    local m = cfg().mode
    if m == "council" or m == "rolls" then return m end
    return M.RaidSize() <= 10 and "rolls" or "council"
end

function M.ModeLabel(m)
    m = m or M.Mode()
    return m == "rolls" and "Rolls" or "Loot council"
end

function M.SetMode(m)
    if m == "auto" or m == "council" or m == "rolls" then cfg().mode = m refresh() end
end

-- ------------------------------------------------------------------ council
function M.CouncilList()
    local out = {}
    for k, v in pairs(cfg().council) do out[#out + 1] = { key = k, name = v } end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end

function M.IsCouncil(key)
    local c = cfg().council
    if c[key] ~= nil then return true end
    local k = keyOf(key)
    return k ~= nil and c[k] ~= nil
end

function M.SetCouncil(name, on)
    local key, shown = keyOf(name)
    if not key then return false end
    local c = cfg().council
    if on then c[key] = shown else c[key] = nil end
    refresh()
    return true
end

-- ------------------------------------------------------------------ items: slots and levels
local EQUIP_SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
M.SLOT_NAMES = {
    [1] = "Head", [2] = "Neck", [3] = "Shoulder", [5] = "Chest", [6] = "Waist", [7] = "Legs", [8] = "Feet", [9] = "Wrist",
    [10] = "Hands", [11] = "Ring 1", [12] = "Ring 2", [13] = "Trinket 1", [14] = "Trinket 2", [15] = "Back",
    [16] = "Main hand", [17] = "Off hand", [18] = "Ranged",
}

function M.SlotsFor(link)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if type(f) ~= "function" then return {} end
    local ok, _, _, _, loc = pcall(f, link)
    if not ok or type(loc) ~= "string" then return {} end
    return EQUIP_SLOTS[loc] or {}
end

local function itemLevel(link)
    if not link then return 0 end
    if C_Item and C_Item.GetDetailedItemLevelInfo then
        local ok, v = pcall(C_Item.GetDetailedItemLevelInfo, link)
        if ok and tonumber(v) and tonumber(v) > 0 then return tonumber(v) end
    end
    if GetItemInfo then
        local ok, _, _, _, lvl = pcall(GetItemInfo, link)
        if ok and tonumber(lvl) then return tonumber(lvl) end
    end
    return 0
end
M.ItemLevel = itemLevel

-- What I wear in the slot(s) an item would replace: links and the level to compare against.
function M.MyEquipped(link)
    local links, lowest = {}, nil
    for _, id in ipairs(M.SlotsFor(link)) do
        local l = GetInventoryItemLink and safe(GetInventoryItemLink("player", id))
        if type(l) == "string" then
            links[#links + 1] = l
            local lv = itemLevel(l)
            if not lowest or lv < lowest then lowest = lv end
        else
            lowest = 0
        end
    end
    return links, lowest or 0
end

-- ------------------------------------------------------------------ tier pieces
-- The Corrupted Chestguard / Boots / Pauldrons / Leggings / Gloves / Helm "of the Warden / Sentinel / Harbinger" are tokens,
-- each for three classes. They turn into a piece of the class set (ns.TierData lists every set with its item ids). For such a
-- token the raider's answer carries how many pieces of their class set they would wear with it (1P to 6P): set pieces worn or
-- in the bags (by item id), tokens of their family still in the bags, the other tokens they bid on this session, plus this one.
local TD = ns.TierData
local TIER_SLOT = TD.TOKEN_SLOT
local function tierOf(name) return TD.TokenOf(name) end
function M.TierPiece(link) return tierOf(linkName(link)) end

local function myClass()
    if not UnitClass then return nil end
    local ok, _, c = pcall(UnitClass, "player")
    if ok and type(c) == "string" then return c end
end
-- can my class use this tier token? (true when it cannot be told)
function M.TierUsable(link)
    local family = tierOf(linkName(link))
    if not family then return true end
    local class = myClass()
    if not class then return true end
    return TD.FAMILY_CLASSES[family][class] == true
end

local TIER_BID = { M = true, U = true, O = true }   -- answers that count as bidding (not Pass, not Transmog)
-- Returns: pieces of my class set I would have with this token, how many of them are only my other bids, and a list of what I
-- already have in this token's slot ({ link =, where = "worn" | "bag" }). nil when it is not a tier token.
function M.TierCount(link, sess, selfIdx)
    local family, piece = tierOf(linkName(link))
    if not family then return nil end
    local slotOf = TIER_SLOT[piece]
    local class = myClass()
    local sets = class and TD.setsOfClass[class] or nil
    local pieces, tokens, have = {}, {}, {}
    local function note(l, where)
        if type(l) ~= "string" then return end
        local id = tonumber(string.match(l, "|Hitem:(%d+)"))
        local info = id and TD.byId[id]
        if info then
            if info.class == class then
                pieces[info.set] = pieces[info.set] or {}
                if not pieces[info.set][info.slot] or where == "worn" then pieces[info.set][info.slot] = where end
                if info.slot == slotOf then have[#have + 1] = { link = l, where = where } end
            end
            return
        end
        local f2, p2 = tierOf(linkName(l))
        if f2 == family and p2 then
            tokens[TIER_SLOT[p2]] = true
            if p2 == piece then have[#have + 1] = { link = l, where = where } end
        end
    end
    for _, slot in pairs(TIER_SLOT) do
        note(GetInventoryItemLink and safe(GetInventoryItemLink("player", slot)), "worn")
    end
    local c = C_Container
    local numSlots = (c and c.GetContainerNumSlots) or GetContainerNumSlots
    local itemLink = (c and c.GetContainerItemLink) or GetContainerItemLink
    if numSlots and itemLink then
        for bag = 0, 5 do
            local ok, n = pcall(numSlots, bag)
            if ok and tonumber(n) then
                for slot = 1, tonumber(n) do
                    local ok2, l = pcall(itemLink, bag, slot)
                    if ok2 then note(safe(l), "bag") end
                end
            end
        end
    end
    -- the other tokens of my family I am bidding on in this session
    local bidSlots = {}
    if sess then
        for idx2, it in pairs(sess.items) do
            local m = sess.mine[idx2]
            if idx2 ~= selfIdx and m and TIER_BID[m.resp] then
                local f2, p2 = tierOf(linkName(it.link))
                if f2 == family and p2 and p2 ~= piece then bidSlots[TIER_SLOT[p2]] = true end
            end
        end
    end
    -- the best of my class sets (a shaman has three) decides; without a known class only the tokens count
    local best, bestBids = 0, 0
    for _, set in ipairs(sets or { false }) do
        local n, bidN = 1, 0
        for _, slot in pairs(TIER_SLOT) do
            if slot ~= slotOf then
                if (set and pieces[set] and pieces[set][slot]) or tokens[slot] then n = n + 1
                elseif bidSlots[slot] then n = n + 1 bidN = bidN + 1 end
            end
        end
        if n > best then best, bestBids = n, bidN end
    end
    return best, bestBids, have
end

-- the other pieces of the same set that a raider answered with a bid in this session (for the loot master's view)
function M.TierOtherBids(idx, candKey)
    local s = M.session
    local out = {}
    if not s or not s.items[idx] then return out end
    local set, piece = tierOf(linkName(s.items[idx].link))
    if not set then return out end
    for idx2, it in pairs(s.items) do
        local r = s.resp[idx2] and s.resp[idx2][candKey]
        if idx2 ~= idx and r and TIER_BID[r.resp] then
            local s2, p2 = tierOf(linkName(it.link))
            if s2 == set and p2 ~= piece then out[#out + 1] = it.link end
        end
    end
    table.sort(out)
    return out
end

-- ------------------------------------------------------------------ can I use this item?
-- Hidden from my answer window when I cannot wear or use it. The tooltip tells: the game colours what I do not meet red (class,
-- armor or weapon type, level, ...). When the tooltip cannot be read the item is shown. The armor type rule is a second check.
local ARMOR_RANK = { Cloth = 1, Leather = 2, Mail = 3, Plate = 4 }
local CLASS_ARMOR = { MAGE = 1, PRIEST = 1, WARLOCK = 1, ROGUE = 2, DRUID = 2, MONK = 2, DEMONHUNTER = 2, HUNTER = 3, SHAMAN = 3, EVOKER = 3,
    WARRIOR = 4, PALADIN = 4, DEATHKNIGHT = 4 }
local ARMOR_SLOTS = { INVTYPE_HEAD = true, INVTYPE_SHOULDER = true, INVTYPE_CHEST = true, INVTYPE_ROBE = true, INVTYPE_WRIST = true,
    INVTYPE_HAND = true, INVTYPE_WAIST = true, INVTYPE_LEGS = true, INVTYPE_FEET = true }
-- weapon types each class can use (English names as GetItemInfoInstant returns them)
local W1, W2 = "One-Handed ", "Two-Handed "
local CLASS_WEAPONS = {
    WARRIOR = { W1.."Axes", W2.."Axes", W1.."Maces", W2.."Maces", W1.."Swords", W2.."Swords", "Daggers", "Fist Weapons", "Polearms", "Staves", "Bows", "Crossbows", "Guns", "Thrown" },
    PALADIN = { W1.."Axes", W2.."Axes", W1.."Maces", W2.."Maces", W1.."Swords", W2.."Swords", "Polearms" },
    HUNTER  = { W1.."Axes", W2.."Axes", W1.."Swords", W2.."Swords", "Daggers", "Fist Weapons", "Polearms", "Staves", "Bows", "Crossbows", "Guns", "Thrown" },
    ROGUE   = { W1.."Axes", W1.."Maces", W1.."Swords", "Daggers", "Fist Weapons", "Bows", "Crossbows", "Guns", "Thrown" },
    PRIEST  = { W1.."Maces", "Daggers", "Staves", "Wands" },
    SHAMAN  = { W1.."Axes", W2.."Axes", W1.."Maces", W2.."Maces", "Daggers", "Fist Weapons", "Staves" },
    MAGE    = { W1.."Swords", "Daggers", "Staves", "Wands" },
    WARLOCK = { W1.."Swords", "Daggers", "Staves", "Wands" },
    DRUID   = { W1.."Maces", W2.."Maces", "Daggers", "Fist Weapons", "Polearms", "Staves" },
}
local CLASS_WEAPON_SET = {}
for cls, list in pairs(CLASS_WEAPONS) do
    CLASS_WEAPON_SET[cls] = {}
    for _, n in ipairs(list) do CLASS_WEAPON_SET[cls][n] = true end
end
local KNOWN_WEAPON = {}
for _, list in pairs(CLASS_WEAPONS) do for _, n in ipairs(list) do KNOWN_WEAPON[n] = true end end
local useTip
local function redText(t)
    -- some clients colour a line with an escape inside its text instead of the font colour
    return type(t) == "string" and (string.find(t, "|cffff[0-5]%x[0-5]%x") or string.find(t, "|cffe[0-9a-f][0-4]%x[0-4]%x")) and true or false
end
local function isRed(fs)
    if not (fs and fs.GetTextColor) then return false end
    local ok, r, g, b = pcall(fs.GetTextColor, fs)
    return ok and type(r) == "number" and r > 0.85 and (g or 1) < 0.3 and (b or 1) < 0.3
end
-- true / false, or nil when it cannot be told yet (item not loaded)
local function usableNow(link)
    -- 1. armor type against my class
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if getInstant then
        local ok, _, itemType, subType, equipLoc = pcall(getInstant, link)
        if ok and itemType == "Armor" and ARMOR_SLOTS[equipLoc] and ARMOR_RANK[subType] then
            local class
            if UnitClass then local okc, _, c = pcall(UnitClass, "player") if okc then class = c end end
            local mine = class and CLASS_ARMOR[class]
            if mine and ARMOR_RANK[subType] > mine then return false end
        end
        -- weapons: a type my class cannot use (only judged for the names listed above)
        if ok and itemType == "Weapon" and KNOWN_WEAPON[subType] then
            local class
            if UnitClass then local okc, _, c = pcall(UnitClass, "player") if okc then class = c end end
            if class and CLASS_WEAPON_SET[class] and not CLASS_WEAPON_SET[class][subType] then return false end
        end
    end
    -- 2. anything the tooltip shows in red
    if not (CreateFrame and _G and UIParent) then return nil end
    if not useTip then
        local ok, t = pcall(CreateFrame, "GameTooltip", "YRTLMUseTip", nil, "GameTooltipTemplate")
        if not ok or not t then return nil end
        useTip = t
    end
    local ok = pcall(function()
        useTip:SetOwner(UIParent, "ANCHOR_NONE")
        useTip:ClearLines()
        useTip:SetHyperlink(link)
    end)
    if not ok then return nil end
    local lines = 0
    for i = 1, 40 do
        local l, r = _G["YRTLMUseTipTextLeft" .. i], _G["YRTLMUseTipTextRight" .. i]
        local lt = l and l.GetText and l:GetText()
        if type(lt) == "string" and lt ~= "" then
            lines = lines + 1
            if i > 1 and (isRed(l) or redText(lt)) then return false end
            -- "Classes: Hunter, Mage": not mine
            local list = string.match(lt, "^Classes:%s*(.+)$")
            if list and UnitClass then
                local okc, localized = pcall(UnitClass, "player")
                if okc and type(localized) == "string" and not string.find(string.lower(list), string.lower(localized), 1, true) then return false end
            end
        end
        local rt = r and r.GetText and r:GetText()
        if type(rt) == "string" and rt ~= "" and isRed(r) then return false end
    end
    if lines < 2 then return nil end
    return true
end
-- /yrt lmuse <item link>: what the usability check sees, for when an item shows that should not
function M.DebugUse(link)
    if type(link) ~= "string" or not string.find(link, "|Hitem:") then ns.Print("Usage: /yrt lmuse <shift-click an item>") return end
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if getInstant then
        local ok, _, itemType, subType, equipLoc = pcall(getInstant, link)
        ns.Print("type=" .. tostring(itemType) .. " sub=" .. tostring(subType) .. " slot=" .. tostring(equipLoc))
    end
    local ok, u = pcall(usableNow, link)
    ns.Print("usable=" .. tostring(u) .. (ok and "" or (" (error " .. tostring(u) .. ")")) .. "  tier token ok=" .. tostring(M.TierUsable(link)))
    if useTip then
        for i = 1, 25 do
            local l = _G["YRTLMUseTipTextLeft" .. i]
            local t = l and l.GetText and l:GetText()
            if type(t) == "string" and t ~= "" then
                local ok2, r, g, b = pcall(l.GetTextColor, l)
                ns.Print(string.format("%d: %s  [%.2f %.2f %.2f]", i, (string.gsub(t, "|", "||")), ok2 and r or -1, ok2 and g or -1, ok2 and b or -1))
            end
        end
    end
end
-- cached per session; an unreadable item is treated as usable and looked at again later
function M.CanUse(item, sess)
    if not item or not item.link then return true end
    if item.usable ~= nil then return item.usable end
    if M.TierPiece(item.link) and not M.TierUsable(item.link) then item.usable = false return false end
    local ok, u = pcall(usableNow, item.link)
    if ok and u ~= nil then item.usable = u return u end
    return true
end

-- ------------------------------------------------------------------ history (per day, shared by ranks 0 and 1)
local solo = {}            -- awards made in the solo test: shown, never saved or sent
M.soloEntries = solo
local byId, byIdFor

local function hist()
    if not ns.db then return {} end
    if type(ns.db.lmHist) ~= "table" then ns.db.lmHist = {} end
    return ns.db.lmHist
end
local function index()
    local h = hist()
    if byIdFor ~= h then
        byId = {}
        for _, e in ipairs(h) do byId[e.id] = e end
        byIdFor = h
    end
    return byId
end

local function dayOf(t) return (date and date("%Y-%m-%d", t)) or "0000-00-00" end
M.DayOf = dayOf

local function newId()
    return string.format("%x%06x", nowT(), math.random(0, 0xFFFFFF))
end

function M.AddEntry(e)
    if type(e) ~= "table" or not e.id or not e.link then return false end
    local idx = index()
    local old = idx[e.id]
    if old then
        if e.removed and not old.removed then old.removed = true return true end
        return false
    end
    local h = hist()
    h[#h + 1] = e
    idx[e.id] = e
    while #h > MAX_HIST do
        local x = table.remove(h, 1)
        idx[x.id] = nil
    end
    return true
end

-- every visible entry: saved ones (not undone) and the solo test's
local function visible()
    local out = {}
    for _, e in ipairs(hist()) do if not e.removed then out[#out + 1] = e end end
    for _, e in ipairs(solo) do if not e.removed then out[#out + 1] = e end end
    return out
end

-- days newest first: { day, n }
function M.Days()
    local counts, out = {}, {}
    for _, e in ipairs(visible()) do counts[e.day] = (counts[e.day] or 0) + 1 end
    for d, n in pairs(counts) do out[#out + 1] = { day = d, n = n } end
    table.sort(out, function(a, b) return a.day > b.day end)
    return out
end

-- Entries of one day (day given, no text) or every day that matches the text (text given). Newest first.
function M.Query(day, text)
    local out = {}
    text = string.lower(tostring(text or ""))
    text = string.gsub(text, "^%s+", "")
    text = string.gsub(text, "%s+$", "")
    for _, e in ipairs(visible()) do
        local ok
        if text ~= "" then
            local hay = string.lower(table.concat({ linkName(e.link), e.who or "", e.how or "", e.boss or "", e.by or "", e.day or "" }, " "))
            ok = string.find(hay, text, 1, true) ~= nil
        else
            ok = (day == nil) or e.day == day
        end
        if ok then out[#out + 1] = e end
    end
    table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
    return out
end

-- awards won by a player in the last `days` days (default 28), test awards excluded
function M.Wins(key, days)
    local since = nowT() - (days or 28) * 86400
    local n = 0
    for _, e in ipairs(visible()) do
        if not e.test and (e.t or 0) >= since and string.lower(e.who or "") == key then n = n + 1 end
    end
    return n
end

-- all awards (newest first) to one player
function M.AwardsOf(key, days)
    local since = days and (nowT() - days * 86400) or 0
    local out = {}
    for _, e in ipairs(visible()) do
        if string.lower(e.who or "") == key and (e.t or 0) >= since then out[#out + 1] = e end
    end
    table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
    return out
end

local function encodeEntry(e)
    return table.concat({
        e.id, tostring(e.t or 0), e.day or "", tostring(e.item or 0), ns.Esc(e.link), ns.Esc(e.who), ns.Esc(e.how or ""),
        ns.Esc(e.boss or ""), ns.Esc(e.by or ""), e.mode or "", (e.removed and "r" or "") .. (e.test and "t" or ""),
    }, ";")
end

local function decodeEntry(s)
    local f = {}
    for part in string.gmatch(tostring(s) .. ";", "([^;]*);") do f[#f + 1] = part end
    if #f < 11 then return nil end
    local id = f[1]
    if not string.match(id, "^%x+$") or #id > 24 then return nil end
    local link = ns.Unesc(f[5])
    local day = f[3]
    if not string.find(link, "|Hitem:", 1, true) or #link > 300 then return nil end
    if not string.match(day, "^%d%d%d%d%-%d%d%-%d%d$") then return nil end
    local who = ns.Unesc(f[6])
    if who == "" or #who > 60 then return nil end
    local flags = f[11]
    return {
        id = id, t = tonumber(f[2]) or 0, day = day, item = tonumber(f[4]) or 0, link = link, who = who,
        how = string.sub(ns.Unesc(f[7]), 1, 120), boss = string.sub(ns.Unesc(f[8]), 1, 60), by = string.sub(ns.Unesc(f[9]), 1, 40),
        mode = (f[10] == "rolls" or f[10] == "council") and f[10] or "",
        removed = string.find(flags, "r", 1, true) ~= nil or nil, test = string.find(flags, "t", 1, true) ~= nil or nil,
    }
end

-- online guild members of rank 0 and 1 exist on the guild channel; everyone else ignores these messages
local function sendGuild(kind, payload)
    if not (IsInGuild and IsInGuild()) then return false end
    return ns.SendPayload(kind, payload, "GUILD", nil, false)
end

function M.Undo(id)
    local e = index()[id]
    if not e then
        for _, s in ipairs(solo) do if s.id == id then e = s end end
    end
    if not e or e.removed then return false end
    e.removed = true
    if not e.solo then sendGuild("w", encodeEntry(e)) end
    refresh()
    return true
end

-- Remove every test award (saved ones are undone for all leaders too)
function M.PurgeTest()
    local n = 0
    for _, e in ipairs(hist()) do
        if e.test and not e.removed then
            e.removed = true
            sendGuild("w", encodeEntry(e))
            n = n + 1
        end
    end
    for i = #solo, 1, -1 do solo[i] = nil end
    refresh()
    return n
end

-- ------------------------------------------------------------------ history sync between leaders
local function digest()
    local per = {}
    for _, e in ipairs(hist()) do
        local d = per[e.day]
        if not d then d = { n = 0, r = 0 } per[e.day] = d end
        d.n = d.n + 1
        if e.removed then d.r = d.r + 1 end
    end
    return per
end

function M.Sync()
    if not M.On() or not M.Leader() then return false end
    if not (IsInGuild and IsInGuild()) then return false end
    local per = digest()
    local days = {}
    for d in pairs(per) do days[#days + 1] = d end
    table.sort(days, function(a, b) return a > b end)
    local parts = {}
    for i = 1, math.min(#days, 120) do parts[#parts + 1] = days[i] .. ":" .. per[days[i]].n .. ":" .. per[days[i]].r end
    local token = string.format("%06x", math.random(0, 0xFFFFFF))
    sendGuild("q", token .. ";" .. table.concat(parts, ","))
    return true
end

local answered = {}

ns.OnPayload.q = function(sender, channel, payload)
    if channel ~= "GUILD" or not M.On() or not M.Leader() or not M.SenderIsLeader(sender) then return end
    local token, list = string.match(payload or "", "^(%x+);(.*)$")
    if not token or answered[token] then return end
    answered[token] = true
    local theirs = {}
    for d, n, r in string.gmatch(list, "(%d%d%d%d%-%d%d%-%d%d):(%d+):(%d+)") do theirs[d] = { n = tonumber(n), r = tonumber(r) } end
    local mine = digest()
    local send = {}
    for d, m in pairs(mine) do
        local t = theirs[d]
        if not t or t.n ~= m.n or t.r ~= m.r then send[#send + 1] = d end
    end
    table.sort(send, function(a, b) return a > b end)
    if #send == 0 then return end
    local delay = 0.5 + math.random() * 5
    for i = 1, math.min(#send, 14) do
        local day = send[i]
        after(delay + (i - 1) * 2, function()
            local parts = {}
            for _, e in ipairs(hist()) do
                if e.day == day and #parts < 150 then parts[#parts + 1] = encodeEntry(e) end
            end
            if #parts > 0 then sendGuild("y", table.concat(parts, "|")) end
        end)
    end
end

ns.OnPayload.y = function(sender, channel, payload)
    if channel ~= "GUILD" or not M.On() or not M.Leader() or not M.SenderIsLeader(sender) then return end
    local added = 0
    for part in string.gmatch(tostring(payload) .. "|", "([^|]*)|") do
        local e = decodeEntry(part)
        if e and M.AddEntry(e) then added = added + 1 end
    end
    if added > 0 then refresh() end
end

ns.OnPayload.w = function(sender, channel, payload)
    if channel ~= "GUILD" or not M.On() or not M.Leader() or not M.SenderIsLeader(sender) then return end
    local e = decodeEntry(payload)
    if e and M.AddEntry(e) then refresh() end
end

-- ------------------------------------------------------------------ the session
M.session = nil
M.pending = {}            -- items waiting to be sent: { link =, slot = }

local function newSession(id, lmKey, lmName, boss, mode, timer, councilSet, items, isLM, soloMode, testFlag)
    local s = {
        id = id, lmKey = lmKey, lm = lmName, boss = boss or "", mode = mode, timer = timer, endsAt = clock() + timer,
        council = councilSet, items = items, isLM = isLM, solo = soloMode or false, test = testFlag or false,
        resp = {}, votes = {}, rolls = {}, mine = {}, pick = {}, rollOff = {},
    }
    local myK = me()
    s.isCouncil = myK ~= nil and (councilSet[myK] ~= nil or lmKey == myK)
    for idx in pairs(items) do s.resp[idx] = {} s.votes[idx] = {} s.rolls[idx] = {} end
    return s
end

local function say(lines)
    local ch, err = ns.ResolveChannel and ns.ResolveChannel("GROUP")
    if not ch then ns.Print("Not posted to chat: " .. tostring(err or "no group channel") .. ".") return false end
    if ns.Loot and ns.Loot.PostLines then ns.Loot.PostLines(lines, "GROUP") return true end
    return false
end

local function chatOrPrint(s, lines)
    if s and s.solo then
        for _, l in ipairs(lines) do ns.Print("|cff9fd3ff[raid chat]|r " .. l) end
    else
        if s and s.test then
            -- the game drops chat lines with made-up item links, so a live TEST posts plain item names
            local plain = {}
            for i, l in ipairs(lines) do plain[i] = (string.gsub(l, "|c[^|]*|H[^|]*|h(%[[^%]]*%])|h|r", "%1")) end
            lines = plain
        end
        say(lines)
    end
end

function M.Active() return M.session end

-- items: { {link=, slot=}, ... }. opts: { boss =, test = true (live test: awards are tagged test), solo = true (nothing is sent) }
function M.Start(items, opts)
    opts = opts or {}
    if not M.On() then ns.Print("YCLC is switched off (Addons page).") return false end
    if not M.CanRun() then ns.Print("Only guild ranks 0 and 1, the raid leader, an assistant or the master looter can start a loot session.") return false end
    if M.session and M.session.isLM and not opts.replace then ns.Print("A loot session is already running. End it first (/yclc end).") return false end
    items = items or {}
    local list, byIdx = {}, {}
    for _, it in ipairs(items) do
        if #list < MAX_ITEMS and type(it.link) == "string" and string.find(it.link, "|Hitem:", 1, true) then
            local idx = #list + 1
            list[idx] = it
            byIdx[idx] = { idx = idx, link = it.link, slot = it.slot, state = "queued" }
        end
    end
    if #list == 0 then ns.Print("There are no items to send. Open a corpse as master looter, or add items with /yclc add [item link].") return false end
    local mode = M.Mode()
    local myK, myN = me()
    myK = myK or "me"
    myN = myN or "Me"
    local c = cfg()
    local councilSet = {}
    for k, v in pairs(c.council) do
        local ck, cd = keyOf(v)
        councilSet[ck or k] = cd or v
    end
    councilSet[myK] = myN
    for _, it in pairs(byIdx) do it.state = (mode == "council") and "open" or "queued" end
    local id = string.format("%06x", math.random(0, 0xFFFFFF))
    local boss = opts.boss or (ns.Encounters and ns.Encounters.LastBoss and ns.Encounters.LastBoss()) or (GetZoneText and GetZoneText()) or ""
    local s = newSession(id, myK, myN, boss, mode, c.timer, councilSet, byIdx, true, opts.solo, opts.test)
    if not opts.solo then
        local parts, council = {}, {}
        for i = 1, #list do parts[#parts + 1] = i .. ":" .. ns.Esc(list[i].link) end
        for k, v in pairs(councilSet) do council[#council + 1] = ns.Esc(v) end
        local payload = table.concat({ id, ns.Esc(boss), mode, tostring(c.timer), table.concat(council, ","), table.concat(parts, ",") }, ";")
        if not ns.SendPayload("l", payload, "GROUP", nil, true) then return false end
    end
    M.session = s
    M.pending = {}
    if c.announceStart and mode == "council" then
        local links = {}
        for i = 1, #list do links[#links + 1] = list[i].link end
        local lines, cur = {}, "Loot council for " .. s.boss .. ": "
        for i, l in ipairs(links) do
            if #cur + #l > 220 then lines[#lines + 1] = cur cur = "" end
            cur = cur .. (i > 1 and cur ~= "" and " " or "") .. l
        end
        lines[#lines + 1] = cur
        lines[#lines + 1] = "Answer in the Yessir Raid Tools window (" .. c.timer .. "s)."
        chatOrPrint(s, lines)
    end
    if ns.LMUI then pcall(ns.LMUI.OnSession) end
    refresh()
    return true
end

ns.OnPayload.l = function(sender, channel, payload)
    if not M.On() or channel == "GUILD" or not senderMayRun(sender) then return end
    local id, boss, mode, timer, council, items = string.match(payload or "", "^(%x+);([^;]*);(%a+);(%d+);([^;]*);(.*)$")
    if not id or (mode ~= "council" and mode ~= "rolls") then return end
    local lmKey, lmName = keyOf(sender)
    if not lmKey then return end
    if M.session and M.session.isLM then return end
    local set = {}
    for name in string.gmatch(council, "([^,]+)") do
        local k, d = keyOf(ns.Unesc(name))
        if k then set[k] = d end
    end
    set[lmKey] = lmName
    local byIdx, n = {}, 0
    for idx, link in string.gmatch(items, "(%d+):([^,]+)") do
        link = ns.Unesc(link)
        idx = tonumber(idx)
        if idx and idx <= MAX_ITEMS and string.find(link, "|Hitem:", 1, true) and not byIdx[idx] then
            byIdx[idx] = { idx = idx, link = link, state = (mode == "council") and "open" or "queued" }
            n = n + 1
        end
    end
    if n == 0 then return end
    M.session = newSession(id, lmKey, lmName, ns.Unesc(boss), mode, tonumber(timer) or 45, set, byIdx, false)
    if ns.LMUI then pcall(ns.LMUI.OnSession) end
    refresh()
end

local function addResponse(s, idx, name, resp, ilvl, eq, note, tier, base)
    local key, shown = keyOf(name)
    if not key or not s.items[idx] or not M.RESP[resp] then return end
    s.resp[idx] = s.resp[idx] or {}
    s.resp[idx][key] = {
        name = shown, resp = resp, ilvl = tonumber(ilvl) or 0, eq = eq or {}, note = string.sub(note or "", 1, 100), tier = tier, tierBase = base,
        class = classOfKey(key), t = clock(),
    }
end

-- send (and for the loot master / council, record) my answer to one item, with my current set piece count
local function sendAnswer(s, idx, code, note)
    local item = s.items[idx]
    local eq, lvl = M.MyEquipped(item.link)
    local gain = itemLevel(item.link) - lvl
    local tier, bidN = M.TierCount(item.link, s, idx)
    if tier and not M.TierUsable(item.link) then tier, bidN = nil, nil end    -- a token for another class has no count
    local base = tier and (tier - (bidN or 0)) or nil     -- pieces from this one alone, without my other bids
    local myK, myN = me()
    if not s.solo then
        local eqs = {}
        for _, l in ipairs(eq) do eqs[#eqs + 1] = ns.Esc(l) end
        -- a tier piece adds a "T<count>" entry; older versions skip it (they only keep entries that are item links)
        if tier then eqs[#eqs + 1] = "T" .. tier end
        if tier and base ~= tier then eqs[#eqs + 1] = "B" .. base end
        ns.SendPayload("r", table.concat({ s.id, idx, code, tostring(gain), table.concat(eqs, ","), ns.Esc(note) }, ";"), "GROUP", nil, true)
    end
    if (s.isLM or s.isCouncil) and myK then addResponse(s, idx, myN, code, gain, eq, note, tier, base) end
end

-- My bids on the other pieces of a set change what each piece would give me: tell the council the new counts.
local function resendTierAnswers(s, changedIdx)
    local set = M.TierPiece(s.items[changedIdx].link)
    if not set then return end
    for idx2, it in pairs(s.items) do
        local m = s.mine[idx2]
        if idx2 ~= changedIdx and m and it.state == "open" and clock() <= s.endsAt and M.TierPiece(it.link) == set then
            sendAnswer(s, idx2, m.resp, m.note or "")
        end
    end
end

-- The raider presses a button. In rolls mode the same press rolls.
function M.Respond(idx, code, note)
    local s = M.session
    if not s then return false end
    local item = s.items[idx]
    if not item or not M.RESP[code] then return false end
    if item.state == "awarded" or item.state == "gone" then return false end
    if s.mode == "council" and item.state ~= "open" then return false end
    if s.mode == "rolls" and (item.state ~= "rolling" or code == "T" or code == "U") then return false end
    if clock() > s.endsAt then
        ns.Print("Time is up for this item.")
        return false
    end
    note = string.sub(tostring(note or ""), 1, 100)
    local myK, myN = me()
    s.mine[idx] = { resp = code, note = note }
    if s.mode == "council" then
        sendAnswer(s, idx, code, note)
        resendTierAnswers(s, idx)
    elseif code ~= "P" then
        local hi = (code == "M") and 100 or 99
        if s.solo then
            M.AddRoll(idx, myN, math.random(1, hi), hi)
        elseif RandomRoll then
            RandomRoll(1, hi)
        end
    end
    refresh()
    return true
end

ns.OnPayload.r = function(sender, channel, payload)
    local s = M.session
    if not s or not M.On() or channel == "GUILD" or not (s.isLM or s.isCouncil) or s.mode ~= "council" then return end
    local sid, idx, code, gain, eqs, note = string.match(payload or "", "^(%x+);(%d+);(%a);(%-?%d+);([^;]*);(.*)$")
    if sid ~= s.id then return end
    idx = tonumber(idx)
    local item = s.items[idx]
    if not item or item.state ~= "open" then return end
    if clock() > s.endsAt + 5 and not s.solo then return end            -- too late (5 seconds of lag allowed)
    local eq, tier, base = {}, nil, nil
    for l in string.gmatch(eqs, "([^,]+)") do
        local t = string.match(l, "^T(%d)$")
        local b = string.match(l, "^B(%d)$")
        if t then
            tier = tonumber(t)
        elseif b then
            base = tonumber(b)
        else
            l = ns.Unesc(l)
            if string.find(l, "|Hitem:", 1, true) then eq[#eq + 1] = l end
        end
    end
    if tier and (tier < 1 or tier > 6) then tier = nil end
    if not tier or (base and (base < 1 or base > tier)) then base = nil end
    addResponse(s, idx, sender, code, gain, eq, ns.Unesc(note), tier, base)
    refresh()
end

function M.Vote(idx, candKey)
    local s = M.session
    if not s or s.mode ~= "council" or not s.items[idx] then return false end
    if not (s.isLM or s.isCouncil) then return false end
    local myK = me()
    if not myK then return false end
    local cur = s.votes[idx][myK]
    if cur == candKey then candKey = "" end                  -- pressing the same vote again takes it back
    s.votes[idx][myK] = candKey ~= "" and candKey or nil
    if not s.solo then ns.SendPayload("v", table.concat({ s.id, idx, ns.Esc(candKey) }, ";"), "GROUP", nil, true) end
    refresh()
    return true
end

ns.OnPayload.v = function(sender, channel, payload)
    local s = M.session
    if not s or not M.On() or channel == "GUILD" or not (s.isLM or s.isCouncil) then return end
    local sid, idx, cand = string.match(payload or "", "^(%x+);(%d+);(.*)$")
    if sid ~= s.id then return end
    idx = tonumber(idx)
    local voter = keyOf(sender)
    if not voter or not s.items[idx] or not (s.council[voter] or voter == s.lmKey) then return end
    cand = ns.Unesc(cand)
    if cand == "" then s.votes[idx][voter] = nil else s.votes[idx][voter] = string.lower(cand) end
    refresh()
end

function M.VoteCount(idx, candKey)
    local s = M.session
    if not s or not s.votes[idx] then return 0 end
    local n = 0
    for _, c in pairs(s.votes[idx]) do if c == candKey then n = n + 1 end end
    return n
end

-- candidates of one item, best first: answer priority, then votes, then name. Passes last.
function M.Candidates(idx)
    local s = M.session
    local out = {}
    if not s or not s.resp[idx] then return out end
    for key, r in pairs(s.resp[idx]) do
        out[#out + 1] = {
            key = key, name = r.name, resp = r.resp, ilvl = r.ilvl, eq = r.eq, note = r.note, class = r.class, tier = r.tier, tierBase = r.tierBase,
            votes = M.VoteCount(idx, key), wins = M.Wins(key, 28),
        }
    end
    table.sort(out, function(a, b)
        if a.votes ~= b.votes then return a.votes > b.votes end          -- most votes first, then answer type
        local ra, rb = M.RESP[a.resp].rank, M.RESP[b.resp].rank
        if ra ~= rb then return ra < rb end
        if a.ilvl ~= b.ilvl then return a.ilvl > b.ilvl end
        return a.key < b.key
    end)
    return out
end

-- ------------------------------------------------------------------ rolls
local ROLL_PATTERN
local function rollPattern()
    if ROLL_PATTERN ~= nil then return ROLL_PATTERN or nil end
    local fmt = _G and _G.RANDOM_ROLL_RESULT
    if type(fmt) ~= "string" then ROLL_PATTERN = false return nil end
    local esc = string.gsub(fmt, "([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
    local pat = string.gsub(esc, "%%([sd])", function(t) return t == "s" and "(.-)" or "(%d+)" end)
    ROLL_PATTERN = "^" .. pat .. "$"
    return ROLL_PATTERN
end

-- one roll of a player for item idx (first roll counts). hi = 100 main spec, 99 off spec.
function M.AddRoll(idx, name, value, hi)
    local s = M.session
    if not s or not s.isLM then return false end
    local item = s.items[idx]
    if not item or item.state ~= "rolling" then return false end
    local key, shown = keyOf(name)
    if not key then return false end
    local tier
    if hi == 100 then tier = "M" elseif hi == 99 then tier = "O" else return false end
    local r = s.rolls[idx]
    if r[key] then r[key].dupes = (r[key].dupes or 0) + 1 refresh() return false end
    r[key] = { name = shown, roll = value, tier = tier, class = classOfKey(key), dupes = 0 }
    refresh()
    return true
end

function M.OnSystemMessage(msg)
    local s = M.session
    if not s or not s.isLM or s.mode ~= "rolls" or not s.rollIdx then return end
    msg = safe(msg)
    if type(msg) ~= "string" then return end
    local pat = rollPattern()
    if not pat then return end
    local who, value, lo, hi = string.match(msg, pat)
    if not who then return end
    if tonumber(lo) ~= 1 then return end
    M.AddRoll(s.rollIdx, who, tonumber(value), tonumber(hi))
end

-- ranked rolls of an item: main spec rolls first, then off spec; roll-off results (if any) lead the list
function M.RankedRolls(idx)
    local s = M.session
    local out = {}
    if not s or not s.rolls[idx] then return out end
    for key, r in pairs(s.rolls[idx]) do
        out[#out + 1] = { key = key, name = r.name, roll = r.roll, tier = r.tier, class = r.class, dupes = r.dupes or 0, off = r.off }
    end
    table.sort(out, function(a, b)
        if a.tier ~= b.tier then return a.tier == "M" end
        if a.roll ~= b.roll then return a.roll > b.roll end
        return a.key < b.key
    end)
    return out
end

function M.StartRoll(idx)
    local s = M.session
    if not s or not s.isLM or s.mode ~= "rolls" then return false end
    local item = s.items[idx]
    if not item or item.state == "awarded" or item.state == "gone" then return false end
    for i, other in pairs(s.items) do if other.state == "rolling" then other.state = "queued" end end
    item.state = "rolling"
    s.rollIdx = idx
    s.rolls[idx] = {}
    s.pick[idx] = nil
    s.endsAt = clock() + cfg().timer
    reopenWindow()
    if not s.solo then ns.SendPayload("e", table.concat({ s.id, "S", idx, "", "" }, ";"), "GROUP", nil, true) end
    chatOrPrint(s, { "Rolling for " .. item.link .. ": /roll = main spec, /roll 99 = off spec (" .. cfg().timer .. "s). YRT users press the button." })
    if s.solo then M.FakeRolls(idx) end
    refresh()
    return true
end

function M.StopRolls(idx)
    local s = M.session
    if not s or not s.isLM then return false end
    local item = s.items[idx]
    if not item or item.state ~= "rolling" then return false end
    item.state = "rolled"
    s.rollIdx = nil
    local ranked = M.RankedRolls(idx)
    local top = ranked[1]
    chatOrPrint(s, { "Rolls closed for " .. item.link .. (top and (". Highest: " .. top.name .. " " .. top.roll .. (top.tier == "O" and " (off spec)" or "")) or ". Nobody rolled.") })
    refresh()
    return true
end

-- The roll-off: the loot master picks raiders (keys) and the addon rolls 1-100 for each in raid chat. Ties are rolled again.
function M.RollOff(idx, keys)
    local s = M.session
    if not s or not s.isLM then return false end
    local item = s.items[idx]
    if not item or item.state == "awarded" or item.state == "gone" then return false end
    if not keys or #keys < 2 then ns.Print("Pick at least two raiders for a roll-off.") return false end
    local names = {}
    local function nameOf(k)
        local c = s.resp[idx] and s.resp[idx][k]
        if c then return c.name end
        local r = s.rolls[idx] and s.rolls[idx][k]
        if r then return r.name end
        local _, d = keyOf(k)
        for _, g in ipairs(ns.ReadGroup and ns.ReadGroup() or {}) do if g.name == k then d = g.display end end
        return d or k
    end
    local lines = {}
    local contenders = {}
    for _, k in ipairs(keys) do contenders[#contenders + 1] = k names[#names + 1] = nameOf(k) end
    lines[#lines + 1] = "Rolling off " .. item.link .. ": " .. table.concat(names, ", ")
    local winner
    for round = 1, 6 do
        local best, tied = -1, {}
        for _, k in ipairs(contenders) do
            local v = math.random(1, 100)
            lines[#lines + 1] = nameOf(k) .. " rolls " .. v .. " (1-100)"
            if v > best then best, tied = v, { k } elseif v == best then tied[#tied + 1] = k end
        end
        if #tied == 1 then winner = tied[1] break end
        local tn = {}
        for _, k in ipairs(tied) do tn[#tn + 1] = nameOf(k) end
        lines[#lines + 1] = "Tie between " .. table.concat(tn, " and ") .. ", rolling again."
        contenders = tied
    end
    if not winner then winner = contenders[math.random(1, #contenders)] end
    lines[#lines + 1] = nameOf(winner) .. " wins the roll-off for " .. item.link
    s.pick[idx] = winner
    s.rollOff[idx] = { winner = winner, t = clock() }
    chatOrPrint(s, lines)
    refresh()
    return true
end

-- ------------------------------------------------------------------ awarding
local function giveMasterLoot(item, winnerKey)
    if not (item.slot and GiveMasterLoot and GetMasterLootCandidate and GetLootSlotLink) then return false end
    local link = safe(GetLootSlotLink(item.slot))
    if type(link) ~= "string" or linkId(link) ~= linkId(item.link) then return false end
    for i = 1, 40 do
        local ok, name = pcall(GetMasterLootCandidate, item.slot, i)
        if ok and type(safe(name)) == "string" and keyOf(name) == winnerKey then
            return (pcall(GiveMasterLoot, item.slot, i))
        end
    end
    return false
end

-- key: winner's lowercase key; display: shown name; how: text for the history ("Council: Main spec, 3 votes")
function M.Award(idx, key, display, how)
    local s = M.session
    if not s or not s.isLM then return false end
    local item = s.items[idx]
    if not item or item.state == "awarded" or item.state == "gone" then return false end
    if not key then return false end
    display = display or key
    local given = (not s.solo) and giveMasterLoot(item, key)
    if not given and not s.solo and not s.test and key ~= me() then
        -- not handed over through the corpse: it goes on the hand-out list, and is traded when the winner is near
        M.AddOwed(item.link, key, display)
        if cfg().bags and not cfg().autoTrade then M.TradeOwed(key) end
    end
    item.state = "awarded"
    item.winner = display
    item.how = how or ""
    if s.rollIdx == idx then s.rollIdx = nil end
    local t = nowT()
    local entry = {
        id = newId(), t = t, day = dayOf(t), item = linkId(item.link) or 0, link = item.link, who = display, how = how or "",
        boss = s.boss, by = s.lm, mode = s.mode, test = (s.test or s.solo) or nil,
    }
    if s.solo then
        entry.solo = true
        solo[#solo + 1] = entry
    else
        M.AddEntry(entry)
        sendGuild("w", encodeEntry(entry))
    end
    if not s.solo then
        ns.SendPayload("e", table.concat({ s.id, "A", idx, ns.Esc(display), ns.Esc(how or "") }, ";"), "GROUP", nil, true)
    end
    local line = display .. " wins " .. item.link .. ((how and how ~= "") and (" (" .. how .. ")") or "")
    if cfg().announce or s.solo then chatOrPrint(s, { line }) end
    if not given and not traded and not s.solo then ns.Print("Trade " .. item.link .. " to " .. display .. " (master loot was not available for this item).") end
    -- everything handed out? close the session
    local open = false
    for _, it in pairs(s.items) do if it.state ~= "awarded" and it.state ~= "gone" then open = true end end
    if not open then ns.Print("All items handed out. Press End session to close the windows.") end
    refresh()
    return true
end

function M.AwardCandidate(idx, key)
    local s = M.session
    if not s then return false end
    local c = s.resp[idx] and s.resp[idx][key]
    local r = s.rolls[idx] and s.rolls[idx][key]
    local display = (c and c.name) or (r and r.name)
    if not display then
        for _, g in ipairs(ns.ReadGroup and ns.ReadGroup() or {}) do if g.name == key then display = g.display end end
    end
    if not display then ns.Print("That raider is not in the list for this item.") return false end
    local how
    if s.mode == "council" and c then
        local v = M.VoteCount(idx, key)
        how = "Council: " .. M.RESP[c.resp].label .. ", " .. v .. (v == 1 and " vote" or " votes")
    elseif s.rollOff[idx] and s.rollOff[idx].winner == key then
        how = "Roll-off"
    elseif r then
        how = "Rolled " .. r.roll .. (r.tier == "O" and " (off spec)" or "")
    else
        how = "Awarded by " .. (s.lm or "the loot master")
    end
    return M.Award(idx, key, display, how)
end

-- gives the item to the configured disenchanter / guild bank character
-- Several names can be listed, separated by commas. The first one who is in the group right now gets it
-- (so an alt that is not logged in is skipped); if none of them is in the group, the first name is used.
function M.AwardDE(idx)
    local first, pick
    local inGroup = {}
    for _, c in ipairs(ns.ReadGroup and ns.ReadGroup() or {}) do
        local k = keyOf(c.name)
        if k then inGroup[k] = true end
    end
    for part in string.gmatch((cfg().de or "") .. ",", "([^,;]*)[,;]") do
        local key, shown = keyOf((string.gsub(string.gsub(part, "^%s+", ""), "%s+$", "")))
        if key and key ~= "" then
            if not first then first = { key, shown } end
            if inGroup[key] and not pick then pick = { key, shown } end
        end
    end
    pick = pick or first
    if not pick then ns.Print("Set the disenchanter's name first (YCLC page, Session tab).") return false end
    return M.Award(idx, pick[1], pick[2], "Disenchant")
end

function M.Extend(sec)
    local s = M.session
    if not s or not s.isLM then return false end
    sec = tonumber(sec) or 30
    s.endsAt = clock() + sec
    reopenWindow()
    if not s.solo then ns.SendPayload("e", table.concat({ s.id, "X", 0, tostring(sec), "" }, ";"), "GROUP", nil, true) end
    refresh()
    return true
end

function M.Reopen(idx)
    local s = M.session
    if not s or not s.isLM or s.mode ~= "council" then return false end
    local item = s.items[idx]
    if not item or item.state == "awarded" then return false end
    item.state = "open"
    s.endsAt = clock() + cfg().timer
    reopenWindow()
    if not s.solo then ns.SendPayload("e", table.concat({ s.id, "R", idx, "", "" }, ";"), "GROUP", nil, true) end
    refresh()
    return true
end

function M.Drop(idx)
    local s = M.session
    if not s or not s.isLM then return false end
    local item = s.items[idx]
    if not item or item.state == "awarded" then return false end
    item.state = "gone"
    if s.rollIdx == idx then s.rollIdx = nil end
    if not s.solo then ns.SendPayload("e", table.concat({ s.id, "G", idx, "", "" }, ";"), "GROUP", nil, true) end
    refresh()
    return true
end

function M.End()
    local s = M.session
    if not s then return false end
    if s.isLM and not s.solo then
        ns.SendPayload("e", table.concat({ s.id, "E", 0, "", "" }, ";"), "GROUP", nil, true)
        if cfg().announce then
            local list = {}
            for _, it in pairs(s.items) do list[#list + 1] = it end
            table.sort(list, function(a, b) return a.idx < b.idx end)
            local lines, cur = { "Loot session over" .. (s.boss ~= "" and (" for " .. s.boss) or "") .. "." }, ""
            for _, it in ipairs(list) do
                if it.state == "awarded" then
                    local piece = it.link .. " > " .. tostring(it.winner or "?")
                    if #cur + #piece > 200 then lines[#lines + 1] = cur cur = "" end
                    cur = cur .. (cur ~= "" and ", " or "") .. piece
                end
            end
            if cur ~= "" then lines[#lines + 1] = cur end
            chatOrPrint(s, lines)
        end
    end
    M.session = nil
    if ns.LMUI and ns.LMUI.OnEnd then pcall(ns.LMUI.OnEnd) end
    refresh()
    return true
end

ns.OnPayload.e = function(sender, channel, payload)
    local s = M.session
    if not s or not M.On() or channel == "GUILD" or s.isLM then return end
    local sid, typ, idx, a, b = string.match(payload or "", "^(%x+);(%a);(%d+);([^;]*);(.*)$")
    if sid ~= s.id or keyOf(sender) ~= s.lmKey then return end
    idx = tonumber(idx)
    local item = s.items[idx]
    if typ == "E" then
        M.session = nil
        if ns.LMUI and ns.LMUI.OnEnd then pcall(ns.LMUI.OnEnd) end
    elseif typ == "X" then
        s.endsAt = clock() + (tonumber(ns.Unesc(a)) or 30)
        reopenWindow()
    elseif typ == "N" then
        local link = ns.Unesc(b)
        if not item and idx and idx > 0 and idx <= 200 and string.find(link, "|Hitem:", 1, true) then
            s.items[idx] = { idx = idx, link = link, state = (s.mode == "council") and "open" or "queued" }
            if s.mode == "council" then s.endsAt = math.max(s.endsAt, clock() + s.timer) end
            reopenWindow()
        end
    elseif item then
        if typ == "A" then
            item.state, item.winner, item.how = "awarded", ns.Unesc(a), ns.Unesc(b)
        elseif typ == "S" then
            for _, other in pairs(s.items) do if other.state == "rolling" then other.state = "queued" end end
            item.state = "rolling"
            s.endsAt = clock() + s.timer
            reopenWindow()
        elseif typ == "R" then
            item.state = "open"
            s.endsAt = clock() + s.timer
            reopenWindow()
        elseif typ == "G" then
            item.state = "gone"
        end
    end
    refresh()
end

-- ------------------------------------------------------------------ the loot window (master loot)
-- items in the open loot window that are worth handing out: { link =, slot = }
function M.ReadLootWindow()
    local out = {}
    if not (GetNumLootItems and GetLootSlotLink) then return out end
    local minQ = (ns.Loot and ns.Loot.MinQuality and ns.Loot.MinQuality()) or 4
    for slot = 1, (tonumber(GetNumLootItems()) or 0) do
        local link = safe(GetLootSlotLink(slot))
        if type(link) == "string" and string.find(link, "|Hitem:", 1, true) then
            local q = M.SlotQuality and M.SlotQuality(slot, link)
            if q and q >= minQ then
                local src
                if GetLootSourceInfo then local ok, g = pcall(GetLootSourceInfo, slot) if ok and type(safe(g)) == "string" then src = g end end
                out[#out + 1] = { link = link, slot = slot, src = src }
            end
        end
    end
    return out
end

-- Quality of what is in a loot slot: the game's own number first, then the colour in the link, then the item data.
local function slotQuality(slot, link)
    if GetLootSlotInfo then
        -- newer clients: icon, name, quantity, currencyID, quality, ...   older ones: icon, name, quantity, quality, ...
        local r = { pcall(GetLootSlotInfo, slot) }
        if r[1] then
            local newer, older = safe(r[6]), safe(r[5])
            if type(newer) == "number" then return newer end                      -- r[6]: quality when currencyID comes 4th
            if type(newer) == "boolean" and type(older) == "number" then return older end   -- older layout: quality 4th, then locked
        end
    end
    local tok = string.match(tostring(link or ""), "|cnIQ(%d):")
    if tok then return tonumber(tok) end
    local q = ns.Loot and ns.Loot.QualityOf and ns.Loot.QualityOf(link)
    if q then return q end
    local id = tonumber(string.match(tostring(link or ""), "item:(%d+)"))
    if id and C_Item and C_Item.GetItemQualityByID then
        local ok, v = pcall(C_Item.GetItemQualityByID, id)
        if ok and type(safe(v)) == "number" then return v end
    end
    local ok, _, _, rarity = pcall(GetItemInfo, link)
    if ok and type(safe(rarity)) == "number" then return rarity end
    return nil
end
M.SlotQuality = slotQuality

-- Quality of an item link outside the loot window (bags): colour token, link colour, item data.
local function linkQuality(link)
    local tok = string.match(tostring(link or ""), "|cnIQ(%d):")
    if tok then return tonumber(tok) end
    local q = ns.Loot and ns.Loot.QualityOf and ns.Loot.QualityOf(link)
    if q then return q end
    local id = tonumber(string.match(tostring(link or ""), "item:(%d+)"))
    if id and C_Item and C_Item.GetItemQualityByID then
        local ok, v = pcall(C_Item.GetItemQualityByID, id)
        if ok and type(safe(v)) == "number" then return v end
    end
    local ok, _, _, rarity = pcall(GetItemInfo, link)
    if ok and type(safe(rarity)) == "number" then return rarity end
    return nil
end
M.LinkQuality = linkQuality

-- Master looter: items below the council's minimum quality (greys, whites, greens...) are given straight to one character,
-- me unless a name is set in the options, so they do not have to be clicked one by one. Items at or above the minimum are left
-- for the council. Returns how many were given.
function M.AutoGiveLow()
    local c = cfg()
    if not c.autoLow then return 0 end
    if not (GetNumLootItems and GetLootSlotLink) then trace("this client has no loot window functions") return 0 end
    local typed = string.gsub(string.gsub(tostring(c.autoLowTo or ""), "^%s+", ""), "%s+$", "")
    local want = (typed ~= "") and keyOf(typed) or me()
    if not want then trace("could not work out who the target is") return 0 end
    local toMe = (want == me())
    trace("target " .. tostring(want) .. (toMe and " (me)" or "") .. ", " .. tostring(GetNumLootItems()) .. " slot(s)")
    local who = typed ~= "" and typed or "you"
    local minQ = (ns.Loot and ns.Loot.MinQuality and ns.Loot.MinQuality()) or 4
    local gameQ = (GetLootThreshold and tonumber(safe(GetLootThreshold()))) or 0
    local given, unknown, unknownInfo, blocked, noCand, kept = 0, 0, nil, 0, 0, 0
    for slot = 1, (tonumber(GetNumLootItems()) or 0) do
        local link = safe(GetLootSlotLink(slot))
        -- coins and currencies have no item link; locked slots are not ours to loot
        local locked = false
        if GetLootSlotInfo then
            local r = { pcall(GetLootSlotInfo, slot) }
            if r[1] and safe(r[7]) == true then locked = true end
        end
        if type(link) == "string" and string.find(link, "|Hitem:", 1, true) and not locked then
            local q = slotQuality(slot, link)
            trace("slot " .. slot .. " " .. link .. " quality " .. tostring(q))
            if q == nil then
                unknown = unknown + 1
                if not unknownInfo then
                    local r = { pcall(GetLootSlotInfo or function() end, slot) }
                    local parts = {}
                    for i = 2, 8 do local v = r[i] parts[#parts + 1] = (v == nil) and "nil" or (type(safe(v)) == "string" and string.gsub(tostring(safe(v)), "|", "||") or tostring(type(safe(v)) == "number" and v or type(v))) end
                    unknownInfo = "link=" .. string.gsub(link, "|", "||") .. " info=" .. table.concat(parts, ",")
                end
            elseif q >= minQ and not c.autoLowAll then
                kept = kept + 1
                trace("  -> left alone: quality " .. q .. " is at or above the minimum " .. minQ .. " (council items)")
            elseif q < minQ or c.autoLowAll then
                -- the candidate list belongs to the slot, so look the person up for this slot. Items under the game's own
                -- loot threshold have no candidate list: those can only be looted by me (the game does not allow giving them away).
                local idx
                if GiveMasterLoot and GetMasterLootCandidate then
                    for i = 1, 40 do
                        local ok, name = pcall(GetMasterLootCandidate, slot, i)
                        if ok and type(safe(name)) == "string" and keyOf(name) == want then idx = i break end
                    end
                end
                trace("  -> candidate index " .. tostring(idx) .. (idx and " (GiveMasterLoot)" or (toMe and " (no list: LootSlot)" or " (no list)")))
                if idx then
                    if pcall(GiveMasterLoot, slot, idx) then given = given + 1 end
                elseif toMe and LootSlot then
                    if pcall(LootSlot, slot) then given = given + 1 end
                elseif q < gameQ then
                    blocked = blocked + 1
                else
                    noCand = noCand + 1
                end
            end
        end
    end
    if unknown > 0 then
        ns.Print("YCLC: could not read the quality of " .. unknown .. " item(s) in the loot window, so they were left alone.")
        if unknownInfo and not M.reportedUnknown then
            M.reportedUnknown = true
            ns.Print("YCLC: please send this to the addon author: " .. unknownInfo)
        end
    end
    if kept > 0 then ns.Print("YCLC: " .. kept .. " item(s) at or above the council minimum were left for the council. To give those away too, turn on \"Give everything, epics too\" (YCLC page, Session tab).") end
    if blocked > 0 then ns.Print("YCLC: " .. blocked .. " item(s) are under the game's loot threshold, which the game only lets the master looter take. They stay in the window (put yourself as the target to take them).") end
    if noCand > 0 then ns.Print("YCLC: " .. who .. " cannot receive " .. noCand .. " item(s) (not in range or not in the group). They stay in the loot window.") end
    if given > 0 then trace("gave " .. given .. " item(s) to " .. who .. ".") end
    return given
end

function M.OnLootOpened()
    -- the step by step messages only appear when I really am the master looter with a window open
    if cfg().autoLow and M.autoDebug and M.On() and canMasterLoot() then trace("loot window opened as master looter") end
    if M.On() and canMasterLoot() and cfg().autoLow and cfg().autoLowAll then
        -- everything goes to the one character: nothing is left to offer to the raid
        local ok, err = pcall(M.AutoGiveLow)
        if not ok then ns.Print("YCLC: auto-give failed: " .. tostring(err)) end
        if C_Timer and C_Timer.After then C_Timer.After(0.6, function() if GetNumLootItems and (tonumber(GetNumLootItems()) or 0) > 0 then pcall(M.AutoGiveLow) end end) end
        return
    end
    if M.On() and canMasterLoot() and cfg().autoLow then
        local ok, err = pcall(M.AutoGiveLow)
        if not ok then ns.Print("YCLC: auto-give failed: " .. tostring(err)) end
        -- the game fills the candidate list a moment after the window opens: go over what is left once more
        if C_Timer and C_Timer.After then C_Timer.After(0.6, function() if GetNumLootItems and (tonumber(GetNumLootItems()) or 0) > 0 then pcall(M.AutoGiveLow) end end) end
    end
    if not M.On() or not canMasterLoot() or not M.CanRun() then return end
    local items = M.ReadLootWindow()
    if #items == 0 then return end
    M.RelinkSlots(items)
    M.MergePending(items)
    if ns.LMUI and ns.LMUI.OfferLoot then pcall(ns.LMUI.OfferLoot, M.pending) end
    refresh()
end

-- Add the items of a loot window to the waiting list without doubling what is already there: the same item from the same
-- corpse is only listed once, so opening the corpse again or pressing the button twice is harmless. Items from earlier
-- corpses stay, so a whole night's drops can be collected into one session.
-- Returns how many were added.
function M.MergePending(items)
    local have = {}
    for _, it in ipairs(M.pending) do
        local k = tostring(it.src or "?") .. "|" .. tostring(it.link)
        have[k] = (have[k] or 0) + 1
    end
    -- a corpse without a readable id cannot be told apart: its older entries are replaced instead
    local anon = false
    for _, it in ipairs(items) do if not it.src then anon = true end end
    if anon then
        local keep = {}
        for _, it in ipairs(M.pending) do if it.src or it.bag or not it.slot and not it.fromWindow then keep[#keep + 1] = it end end
        M.pending = keep
        have = {}
        for _, it in ipairs(M.pending) do local k = tostring(it.src or "?") .. "|" .. tostring(it.link) have[k] = (have[k] or 0) + 1 end
    end
    local added, seen = 0, {}
    for _, it in ipairs(items) do
        local k = tostring(it.src or "?") .. "|" .. tostring(it.link)
        seen[k] = (seen[k] or 0) + 1
        if seen[k] > (have[k] or 0) then
            if #M.pending < MAX_ITEMS then
                M.pending[#M.pending + 1] = { link = it.link, slot = it.slot, src = it.src, fromWindow = true }
                added = added + 1
            end
        else
            -- already waiting: it has a fresh slot number now
            for _, p in ipairs(M.pending) do
                if p.link == it.link and tostring(p.src or "?") == tostring(it.src or "?") and not p.slotFresh then p.slot = it.slot p.slotFresh = true break end
            end
        end
    end
    for _, p in ipairs(M.pending) do p.slotFresh = nil end
    return added
end

-- A running session keeps its items from corpse to corpse: when a window opens, items that lost their slot get the slot of the
-- same item in the new window, so the winner can be given it by master loot.
function M.RelinkSlots(items)
    local s = M.session
    if not s or not s.isLM then return end
    local used = {}
    for _, it in pairs(s.items) do if it.slot then used[it.slot] = true end end
    for _, it in pairs(s.items) do
        if not it.slot and it.state ~= "awarded" and it.state ~= "gone" then
            for _, w in ipairs(items) do
                if not used[w.slot] and w.link == it.link then it.slot = w.slot used[w.slot] = true break end
            end
        end
    end
end

-- Button / command: put everything that is in the open loot window (and optionally my bags) on the list at once. With a
-- session already running the items join it right away.
function M.AddAll(withBags)
    local items = M.ReadLootWindow()
    local n = 0
    local s = M.session
    if s and s.isLM then
        M.RelinkSlots(items)
        local have = {}
        for _, it in pairs(s.items) do have[it.link] = (have[it.link] or 0) + 1 end
        local fresh = {}
        for _, w in ipairs(items) do
            if (have[w.link] or 0) > 0 then have[w.link] = have[w.link] - 1 else fresh[#fresh + 1] = w end
        end
        n = M.AddItems(fresh)
    else
        n = M.MergePending(items)
    end
    if withBags and cfg().bags then n = n + (M.AddFromBags() or 0) end
    refresh()
    return n
end

function M.OnLootClosed()
    if ns.LMUI and ns.LMUI.HideOffer then pcall(ns.LMUI.HideOffer) end
    local s = M.session
    if s then for _, it in pairs(s.items) do it.slot = nil end end
    for _, it in ipairs(M.pending) do it.slot = nil end
end

-- items typed in with /yclc add [link] ...
-- Item links from typed text. Understands shift-clicked links, item ids (18816) and bracketed names ([Perdition's Blade]);
-- ids and names only work for items the game has seen (GetItemInfo knows them).
function M.ParseItems(text)
    text = tostring(text or "")
    local links, seen = {}, {}
    local function add(l) if l and not seen[l] then seen[l] = true links[#links + 1] = l end end
    -- an item link is |c<colour>|Hitem:...|h[Name]|h|r (the colour part can look like |cffa335ee or |cnIQ4:, or be missing)
    local COLORED = "|c[^|]*|Hitem:[^|]*|h%[[^%]]*%]|h|r"
    local PLAIN = "|Hitem:[^|]*|h%[[^%]]*%]|h"
    for link in string.gmatch(text, "(" .. COLORED .. ")") do add(link) end
    local rest = string.gsub(text, COLORED, " ")
    for link in string.gmatch(rest, "(" .. PLAIN .. ")") do add(link) end
    rest = string.gsub(rest, PLAIN, " ")
    rest = string.gsub(rest, "|H[^|]*|h", " ")            -- leftovers of a link that was cut: never read ids out of them
    rest = string.gsub(rest, "|H[^|%s]*", " ")
    rest = string.gsub(rest, "|c[^|]*", " ")
    local unknown, ids = 0, {}
    local function lookup(q)
        local ok, _, link = pcall(GetItemInfo, q)
        if ok and type(link) == "string" and string.find(link, "|Hitem:", 1, true) then add(link)
        else
            unknown = unknown + 1
            if type(q) == "number" then ids[#ids + 1] = q end
        end
    end
    for name in string.gmatch(rest, "%[(.-)%]") do lookup(name) end
    rest = string.gsub(rest, "%[.-%]", " ")
    for id in string.gmatch(rest, "%f[%w](%d%d%d+)%f[%W]") do lookup(tonumber(id)) end
    return links, unknown, ids
end

-- An item id the game has not seen yet: ask for it (the answer comes a moment later), then use the real link. If the game
-- still does not know it after a few seconds, a plain placeholder link is used so the item can still be put up.
local function askForItem(id)
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    pcall(GetItemInfo, id)
    local ok, tip = pcall(function()
        local t = M.itemTip or CreateFrame("GameTooltip", "YessirRaidToolsItemQuery", nil, "GameTooltipTemplate")
        M.itemTip = t
        t:SetOwner(UIParent, "ANCHOR_NONE")
        t:SetHyperlink("item:" .. id)
        return t
    end)
end

function M.ResolveIds(ids, cb)
    local got, left = {}, {}
    for _, id in ipairs(ids) do left[#left + 1] = id askForItem(id) end
    local tries = 0
    local function try()
        tries = tries + 1
        local still = {}
        for _, id in ipairs(left) do
            local ok, _, link = pcall(GetItemInfo, id)
            if ok and type(link) == "string" and string.find(link, "|Hitem:", 1, true) then got[#got + 1] = link else still[#still + 1] = id end
        end
        left = still
        if #left == 0 or tries >= 4 then
            local placeholders = {}
            for _, id in ipairs(left) do
                got[#got + 1] = "|cffffffff|Hitem:" .. id .. ":0:0:0:0:0:0:0:0:0:0:0:0|h[Item " .. id .. "]|h|r"
                placeholders[#placeholders + 1] = id
            end
            cb(got, placeholders)
        else
            after(1.2, try)
        end
    end
    after(1.2, try)
end

function M.AddPending(text)
    local links, unknown = M.ParseItems(text)
    local n = 0
    for _, link in ipairs(links) do
        if #M.pending < MAX_ITEMS then M.pending[#M.pending + 1] = { link = link } n = n + 1 end
    end
    refresh()
    return n, unknown
end

-- Add items to the session that is already running (loot master only); everyone in the group gets them too.
function M.AddItems(links)
    local s = M.session
    if not s or not s.isLM then return 0 end
    local count, maxIdx = 0, 0
    for i in pairs(s.items) do count = count + 1 if i > maxIdx then maxIdx = i end end
    local added = {}
    for _, entry in ipairs(links) do
        local link = type(entry) == "table" and entry.link or entry
        if count < MAX_ITEMS then
            count = count + 1
            maxIdx = maxIdx + 1
            s.items[maxIdx] = { idx = maxIdx, link = link, slot = type(entry) == "table" and entry.slot or nil, state = (s.mode == "council") and "open" or "queued" }
            added[#added + 1] = link
            if not s.solo then ns.SendPayload("e", table.concat({ s.id, "N", maxIdx, "", ns.Esc(link) }, ";"), "GROUP", nil, true) end
        end
    end
    if #added > 0 then
        if s.mode == "council" then
            local t = clock() + cfg().timer
            if t > s.endsAt then s.endsAt = t end
        end
        reopenWindow()
        if cfg().announceStart and s.mode == "council" then
            chatOrPrint(s, { "Added to the loot council: " .. table.concat(added, " ") })
        end
    end
    refresh()
    return #added
end

function M.ClearPending() M.pending = {} refresh() end


-- ------------------------------------------------------------------ items in the loot master's bags (trading)
local function bagFns()
    local c = C_Container
    local n = (c and c.GetContainerNumSlots) or GetContainerNumSlots
    local l = (c and c.GetContainerItemLink) or GetContainerItemLink
    local pick = (c and c.PickupContainerItem) or PickupContainerItem
    return n, l, pick
end

local scanTip
-- "trade" (soulbound but still tradable), "soulbound", or "free" (not bound). nil if the tooltip could not be read.
local function bindState(bag, slot)
    if not (CreateFrame and _G) then return nil end
    if not scanTip then
        local ok, t = pcall(CreateFrame, "GameTooltip", "YRTLMScanTip", nil, "GameTooltipTemplate")
        if not ok or not t then return nil end
        scanTip = t
    end
    local ok = pcall(function()
        scanTip:SetOwner(UIParent, "ANCHOR_NONE")
        scanTip:ClearLines()
        scanTip:SetBagItem(bag, slot)
    end)
    if not ok then return nil end
    local tradeText = _G.BIND_TRADE_TIME_REMAINING and string.match(_G.BIND_TRADE_TIME_REMAINING, "^(.-)%%s") or "You may trade this item"
    local soulbound = _G.ITEM_SOULBOUND or "Soulbound"
    local sawSoulbound, sawAny = false, false
    for i = 1, 30 do
        local fs = _G["YRTLMScanTipTextLeft" .. i]
        local text = fs and fs.GetText and fs:GetText()
        if type(text) == "string" then
            sawAny = true
            if tradeText ~= "" and string.find(text, tradeText, 1, true) then return "trade" end
            if text == soulbound then sawSoulbound = true end
        end
    end
    if not sawAny then return nil end
    return sawSoulbound and "soulbound" or "free"
end

-- Gear in my bags that I may still hand out: good enough quality, and either unbound or still inside the trade window.
function M.ScanBags()
    local out = {}
    local numSlots, getLink = bagFns()
    if not (numSlots and getLink) then return out end
    local minQ = (ns.Loot and ns.Loot.MinQuality and ns.Loot.MinQuality()) or 4
    for bag = 0, 4 do
        local n = tonumber(numSlots(bag)) or 0
        for slot = 1, n do
            local link = safe(getLink(bag, slot))
            if type(link) == "string" and string.find(link, "|Hitem:", 1, true) then
                local q = linkQuality(link)
                if q and q >= minQ then
                    local st = bindState(bag, slot)
                    if st ~= "soulbound" then out[#out + 1] = { link = link, bag = true, state = st } end
                end
            end
        end
    end
    return out
end

local function findInBags(link)
    local numSlots, getLink = bagFns()
    if not (numSlots and getLink) then return nil end
    local id = linkId(link)
    local fallback
    for bag = 0, 4 do
        for slot = 1, (tonumber(numSlots(bag)) or 0) do
            local l = safe(getLink(bag, slot))
            if type(l) == "string" then
                if l == link then return bag, slot end
                if not fallback and id and linkId(l) == id then fallback = { bag, slot } end
            end
        end
    end
    if fallback then return fallback[1], fallback[2] end
    return nil
end

-- add every item in my bags that qualifies to the waiting list (skips ones already waiting)
function M.AddFromBags()
    local added = 0
    local waiting = {}
    local live = M.session and M.session.isLM
    if live then
        for _, it in pairs(M.session.items) do waiting[it.link] = (waiting[it.link] or 0) + 1 end
    else
        for _, it in ipairs(M.pending) do waiting[it.link] = (waiting[it.link] or 0) + 1 end
    end
    local fresh = {}
    for _, it in ipairs(M.ScanBags()) do
        if waiting[it.link] and waiting[it.link] > 0 then
            waiting[it.link] = waiting[it.link] - 1
        else
            fresh[#fresh + 1] = it
        end
    end
    if live then
        local links = {}
        for _, it in ipairs(fresh) do links[#links + 1] = it.link end
        added = M.AddItems(links)
    else
        for _, it in ipairs(fresh) do
            if #M.pending < MAX_ITEMS then
                M.pending[#M.pending + 1] = { link = it.link, bag = true }
                added = added + 1
            end
        end
    end
    refresh()
    return added
end

-- Open a trade with the winner; the item is put into the trade window when it opens (TRADE_SHOW). The loot master still presses Trade.
function M.StartTrade(item, key, display)
    if not (InitiateTrade and (cfg().bags)) then return false end
    local bag = findInBags(item.link)
    if not bag then return false end
    local unit
    for i = 1, 40 do
        local u = "raid" .. i
        if UnitExists and UnitExists(u) and keyOf(UnitName(u) or "") == key then unit = u break end
    end
    if not unit then
        for i = 1, 4 do
            local u = "party" .. i
            if UnitExists and UnitExists(u) and keyOf(UnitName(u) or "") == key then unit = u break end
        end
    end
    if not unit then
        ns.Print("Could not find " .. display .. " in your group to trade with. Trade " .. item.link .. " to them by hand.")
        return false
    end
    if CheckInteractDistance and not CheckInteractDistance(unit, 2) then
        ns.Print(display .. " is too far away to trade. Walk up to them and press Trade, the item will be placed for you.")
    end
    M.tradeWant = { key = key, link = item.link, t = clock() }
    local ok = pcall(InitiateTrade, unit)
    if ok then ns.Print("Trading " .. item.link .. " to " .. display .. ". It goes into the trade window for you; check it and accept.") end
    return ok
end

local placeOwed          -- defined with the hand-out list below
function M.OnTradeShow()
    local w = M.tradeWant
    if not w then return end
    M.tradeWant = nil
    if clock() - w.t > 60 then return end
    local partner = UnitName and safe(UnitName("NPC"))
    if partner and keyOf(partner) ~= w.key then return end
    if w.ids then placeOwed(w) return end
    local bag, slot = findInBags(w.link)
    if not bag then ns.Print("The item is no longer in your bags.") return end
    local _, _, pick = bagFns()
    local ok = pcall(function()
        pick(bag, slot)
        if ClickTradeButton then ClickTradeButton(1) end
    end)
    if ok then ns.Print("Placed " .. w.link .. " in the trade window. Check it and accept.") end
end

-- ------------------------------------------------------------------ the hand-out list (who still has to be given what)
-- Every award that did not go through the open corpse is listed here with the winner, until the item has been traded to
-- them (or the loot master removes the line). Saved, so it survives /reload and relogging.
local owedSeq = 0
local function owedList()
    local c = cfg()
    if type(c.owed) ~= "table" then c.owed = {} end
    return c.owed
end
function M.Owed() return owedList() end

local function ownedCount(link)
    local numSlots, getLink = bagFns()
    if not (numSlots and getLink) then return 0 end
    local id, n = linkId(link), 0
    for bag = 0, 4 do
        for slot = 1, (tonumber(numSlots(bag)) or 0) do
            local l = safe(getLink(bag, slot))
            if type(l) == "string" and (l == link or (id and linkId(l) == id)) then n = n + 1 end
        end
    end
    return n
end

local function uiOwed() if ns.LMUI and ns.LMUI.RefreshOwed then pcall(ns.LMUI.RefreshOwed) end end

function M.AddOwed(link, key, display)
    owedSeq = owedSeq + 1
    local list = owedList()
    list[#list + 1] = { id = nowT() * 100 + owedSeq, link = link, key = key, name = display or key, t = nowT() }
    ns.Print("YCLC: " .. (display or key) .. " is owed " .. link .. ". It is on your hand-out list (/yclc owed).")
    if cfg().owedShow ~= false and ns.LMUI and ns.LMUI.ShowOwed then pcall(ns.LMUI.ShowOwed) end
    uiOwed()
end

function M.RemoveOwed(id)
    local list = owedList()
    for i = #list, 1, -1 do if list[i].id == id then table.remove(list, i) end end
    uiOwed()
end

function M.ClearOwed() local l = owedList() for i = #l, 1, -1 do l[i] = nil end uiOwed() end

-- the unit token of a group member by key
local function unitOfKey(key)
    -- the group list spells names the same way as the award did, so go by that first
    for _, c in ipairs(ns.ReadGroup and ns.ReadGroup() or {}) do
        if c.name == key and c.unit then return c.unit end
    end
    local function same(u)
        local a = UnitName and safe(UnitName(u))
        local full = GetUnitName and safe(GetUnitName(u, false))
        local ka, kf = keyOf(a or ""), keyOf(full or "")
        return ka == key or kf == key
    end
    for i = 1, 40 do
        local u = "raid" .. i
        if UnitExists and UnitExists(u) and same(u) then return u end
    end
    for i = 1, 4 do
        local u = "party" .. i
        if UnitExists and UnitExists(u) and same(u) then return u end
    end
end

-- "ready" (item in my bags, winner close), "far", "nobags", "away" (not in my group)
function M.OwedStatus(e)
    if ownedCount(e.link) == 0 then return "nobags" end
    local u = unitOfKey(e.key)
    if not u then return "away" end
    if CheckInteractDistance and not CheckInteractDistance(u, 2) then return "far" end
    return "ready"
end

local function isTradeOpen()
    return (TradeFrame and TradeFrame.IsShown and TradeFrame:IsShown()) or false
end

-- Open a trade with a winner; everything owed to them (up to 6 items) is placed in the trade window when it opens.
function M.TradeOwed(key)
    if not InitiateTrade then return false end
    if isTradeOpen() then ns.Print("YCLC: finish or close the open trade first.") return false end
    local ids, names = {}, {}
    for _, e in ipairs(owedList()) do
        if e.key == key and ownedCount(e.link) > 0 and #ids < 6 then ids[#ids + 1] = e.id names[#names + 1] = e.link end
    end
    if #ids == 0 then ns.Print("YCLC: nothing in your bags is owed to that player.") return false end
    local unit = unitOfKey(key)
    if not unit then ns.Print("YCLC: that player is not in your group.") return false end
    M.tradeWant = { key = key, ids = ids, t = clock() }
    if CheckInteractDistance and not CheckInteractDistance(unit, 2) then
        ns.Print("YCLC: they are too far away to trade. Walk up to them; the items go into the trade window when it opens.")
    end
    local ok = pcall(InitiateTrade, unit)
    if ok then ns.Print("YCLC: trading " .. table.concat(names, " ") .. ". Check the window and accept.") end
    return ok
end

-- Trade window opened: put the owed items in it.
function placeOwed(w)
    local numSlots, getLink, pick = bagFns()
    local used, slotNo = {}, 0
    for _, id in ipairs(w.ids) do
        local e
        for _, x in ipairs(owedList()) do if x.id == id then e = x break end end
        if e and slotNo < 6 then
            -- the bag slot with this item that is not used yet
            local fid, bagAt, slotAt = linkId(e.link), nil, nil
            for bag = 0, 4 do
                for slot = 1, (tonumber(numSlots(bag)) or 0) do
                    local l = safe(getLink(bag, slot))
                    if not bagAt and type(l) == "string" and not used[bag .. ":" .. slot] and (l == e.link or (fid and linkId(l) == fid)) then bagAt, slotAt = bag, slot end
                end
            end
            if bagAt then
                used[bagAt .. ":" .. slotAt] = true
                e.before = ownedCount(e.link)
                slotNo = slotNo + 1
                local ok = pcall(function() pick(bagAt, slotAt) if ClickTradeButton then ClickTradeButton(slotNo) end end)
                if ok then e.placed = true end
            end
        end
    end
    if slotNo > 0 then ns.Print("YCLC: placed " .. slotNo .. " item(s) in the trade window. Check it and accept.") end
end

-- Trade closed: whatever left my bags was delivered, take it off the list.
function M.OnTradeClosed()
    after(1.2, function()
        local list = owedList()
        local done = 0
        for i = #list, 1, -1 do
            local e = list[i]
            if e.placed then
                e.placed = nil
                if e.before and ownedCount(e.link) < e.before then
                    table.remove(list, i)
                    done = done + 1
                else
                    e.cool = clock() + 20
                end
                e.before = nil
            end
        end
        if done > 0 then ns.Print("YCLC: " .. done .. " item(s) handed over.") end
        uiOwed()
    end)
end

-- Automatic trades: when "open trades automatically" is on, the first winner who is close and has something owed in my bags gets a trade.
local autoTicker
local function autoTick()
    local c = cfg()
    if not c.autoTrade then return end
    local list = owedList()
    if #list == 0 then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if isTradeOpen() or (M.tradeWant and clock() - M.tradeWant.t < 30) then return end
    for _, e in ipairs(list) do
        if (e.cool or 0) <= clock() and M.OwedStatus(e) == "ready" then
            for _, x in ipairs(list) do if x.key == e.key then x.cool = clock() + 20 end end
            M.TradeOwed(e.key)
            return
        end
    end
end
function M.StartAutoTrade()
    if not autoTicker and C_Timer and C_Timer.NewTicker then autoTicker = C_Timer.NewTicker(2, function() pcall(autoTick) end) end
end

-- gear I loot myself (group loot or a master looter's choice) joins the waiting list
function M.OnLootMessage(msg)
    local c = cfg()
    if not (M.On() and c.bags and c.autoBags) or (M.session and M.session.isLM) then return end
    if not (IsInGroup and IsInGroup()) or not M.CanRun() then return end
    msg = safe(msg)
    if type(msg) ~= "string" then return end
    local patterns = { _G.LOOT_ITEM_SELF, _G.LOOT_ITEM_PUSHED_SELF }
    local link
    for _, fmt in ipairs(patterns) do
        if type(fmt) == "string" then
            local esc = string.gsub(fmt, "([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
            local pat = "^" .. string.gsub(esc, "%%s", "(.+)") .. "$"
            local got = string.match(msg, pat)
            if got then link = string.match(got, "(|c[^|]*|Hitem:[^|]*|h%[[^%]]*%]|h|r)") break end
        end
    end
    if not link then return end
    local q = ns.Loot and ns.Loot.QualityOf and ns.Loot.QualityOf(link)
    local minQ = (ns.Loot and ns.Loot.MinQuality and ns.Loot.MinQuality()) or 4
    if not q or q < minQ or #M.pending >= MAX_ITEMS then return end
    M.pending[#M.pending + 1] = { link = link, bag = true }
    if ns.LMUI and ns.LMUI.OfferLoot then pcall(ns.LMUI.OfferLoot, M.pending, "bags") end
    refresh()
end

-- ------------------------------------------------------------------ test helpers
local FAKES = {
    { "Arrowbark", "PRIEST" }, { "Moonmaul", "DRUID" }, { "Stonepaw", "ROGUE" }, { "Hexwhisper", "WARLOCK" },
    { "Ironvale", "WARRIOR" }, { "Sunblade", "PALADIN" }, { "Frostwick", "MAGE" }, { "Thornback", "HUNTER" },
}
local SAMPLE_ITEMS = {
    { 18816, "Perdition's Blade" }, { 17076, "Bonereaver's Edge" }, { 17063, "Band of Accuria" },
    { 18814, "Choker of the Firelord" }, { 19140, "Cauterizing Band" },
}

local function sampleLink(id, name)
    if GetItemInfo then
        local ok, _, link = pcall(GetItemInfo, id)
        if ok and type(link) == "string" and string.find(link, "|Hitem:", 1, true) then return link end
    end
    return string.format("|cffa335ee|Hitem:%d::::::::60:::::|h[%s]|h|r", id, name)
end

local function fakeRespond(s, idx, fake)
    local roll = math.random()
    local code
    if s.mode == "council" then
        code = roll < 0.45 and "M" or roll < 0.65 and "U" or roll < 0.8 and "O" or roll < 0.9 and "T" or "P"
        if code ~= "P" then
            local notes = { "", "", "No 1H yet", "Alt gear", "Needed for my set", "" }
            addResponse(s, idx, fake[1], code, math.random(-4, 28), {}, notes[math.random(1, #notes)])
            s.resp[idx][string.lower(fake[1])].class = fake[2]
        end
    end
end

-- fake raiders answer the current items (council) or are ready to roll (rolls); local only
function M.FakeRaiders(n)
    local s = M.session
    if not s or not s.isLM then ns.Print("Start a session first (/yclc test, or /yclc start).") return false end
    n = math.max(1, math.min(tonumber(n) or 5, #FAKES))
    s.fakes = s.fakes or {}
    local picked = {}
    for i = 1, n do
        local f = FAKES[i]
        picked[#picked + 1] = f
        s.fakes[string.lower(f[1])] = f
    end
    if s.mode == "council" then
        for idx, item in pairs(s.items) do
            if item.state == "open" then
                for _, f in ipairs(picked) do
                    after(0.5 + math.random() * 6, function()
                        if M.session == s and s.items[idx].state == "open" then fakeRespond(s, idx, f) refresh() end
                    end)
                end
            end
        end
    else
        ns.Print("Fake raiders will roll when you press Start roll.")
    end
    ns.Print(n .. " fake raiders added (local to you, nothing is sent).")
    return true
end

function M.FakeRolls(idx)
    local s = M.session
    if not s or not s.fakes then return end
    for _, f in pairs(s.fakes) do
        after(0.5 + math.random() * 5, function()
            if M.session == s and s.items[idx] and s.items[idx].state == "rolling" then
                local hi = math.random() < 0.8 and 100 or 99
                M.AddRoll(idx, f[1], math.random(1, hi), hi)
                s.rolls[idx][string.lower(f[1])].class = f[2]
            end
        end)
    end
end

-- Solo test: a pretend raid on one character. Nothing is sent and the awards are not saved.
function M.TestSolo(mode)
    if not M.On() then ns.Print("YCLC is switched off (Addons page).") return false end
    if M.session then M.End() end
    if mode == "council" or mode == "rolls" then
        local old = cfg().mode
        cfg().mode = mode
        local items = {}
        for i = 1, 3 do items[i] = { link = sampleLink(SAMPLE_ITEMS[i][1], SAMPLE_ITEMS[i][2]) } end
        local ok = M.Start(items, { solo = true, boss = "Ragnaros (test)", replace = true })
        cfg().mode = old
        if ok then
            local s = M.session
            M.FakeRaiders(6)
            if ns.LMUI and ns.LMUI.OpenLeader then pcall(ns.LMUI.OpenLeader) end
            ns.Print("Solo test started in " .. M.ModeLabel(s.mode) .. " mode. You are the loot master, a council member and a raider at once.")
        end
        return ok
    end
    return M.TestSolo(M.Mode())
end

-- Live test: real group, real messages. Add items by hand (the loot master needs no corpse); awards are tagged "test".
function M.TestLive()
    local items = {}
    for i = 1, 3 do items[i] = { link = sampleLink(SAMPLE_ITEMS[i][1], SAMPLE_ITEMS[i][2]) } end
    return M.Start(items, { test = true, boss = "Test boss", replace = true })
end

-- ------------------------------------------------------------------ gear mock-up: what a player has been awarded lately
-- { [slotId] = entry } the newest award that fits each slot of the player (what they most likely wear now)
function M.AwardedBySlot(key, days)
    local out = {}
    local list = M.AwardsOf(key, days or 28)
    for i = #list, 1, -1 do                         -- oldest first so the newest wins
        local e = list[i]
        if not e.test then
            local slots = M.SlotsFor(e.link)
            local used = false
            if #slots == 2 and slots[1] ~= 16 then          -- rings / trinkets: fill a free slot first, else replace the older
                for _, sl in ipairs(slots) do if not out[sl] and not used then out[sl] = e used = true end end
                if not used then out[slots[1]] = out[slots[2]] out[slots[2]] = e end
            elseif #slots == 2 then
                out[slots[1]] = e
            elseif #slots == 1 then
                out[slots[1]] = e
            end
        end
    end
    return out
end

-- ------------------------------------------------------------------ events and slash
local ev = CreateFrame("Frame")
for _, e in ipairs({ "LOOT_OPENED", "LOOT_CLOSED", "CHAT_MSG_SYSTEM", "CHAT_MSG_LOOT", "TRADE_SHOW", "TRADE_CLOSED", "PLAYER_ENTERING_WORLD" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, msg)
    if event == "LOOT_OPENED" then M.OnLootOpened()
    elseif event == "LOOT_CLOSED" then M.OnLootClosed()
    elseif event == "CHAT_MSG_SYSTEM" then M.OnSystemMessage(msg)
    elseif event == "CHAT_MSG_LOOT" then M.OnLootMessage(msg)
    elseif event == "TRADE_SHOW" then M.OnTradeShow()
    elseif event == "TRADE_CLOSED" then M.OnTradeClosed()
    elseif event == "PLAYER_ENTERING_WORLD" then
        after(25, function() M.Sync() end)
        M.StartAutoTrade()
        -- hand-out lines older than a day are dropped
        local l = owedList()
        for i = #l, 1, -1 do if nowT() - (l[i].t or 0) > 86400 then table.remove(l, i) end end
        if #l > 0 and cfg().owedShow ~= false and ns.LMUI and ns.LMUI.ShowOwed then after(4, function() pcall(ns.LMUI.ShowOwed) end) end
    end
end)
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(900, function() M.Sync() end) end

function M.Status()
    local s = M.session
    ns.Print("YCLC: " .. (M.On() and "on" or "off") .. ", mode " .. M.ModeLabel() .. " (setting: " .. tostring(cfg().mode) .. "), raid size " .. M.RaidSize() .. ".")
    local n = 0
    for _ in pairs(cfg().council) do n = n + 1 end
    ns.Print("Council: " .. n .. " member(s). History: " .. #hist() .. " entries. " .. (s and ("Session " .. s.id .. " by " .. s.lm .. ".") or "No session."))
end

-- "/yclc add all" (also loot / everything): the whole loot window, not an item called "all"
local function isAllWord(arg)
    local w = string.lower(string.gsub(tostring(arg or ""), "%s+", ""))
    return w == "all" or w == "loot" or w == "everything" or w == "allloot"
end

function M.Slash(rest)
    local cmd, arg = string.match(rest or "", "^(%S*)%s*(.*)$")
    cmd = string.lower(cmd or "")
    if cmd == "" or cmd == "open" then ns.ShowUI("lootmaster")
    elseif cmd == "test" then
        local a = string.lower(arg or "")
        if a == "live" then M.TestLive() elseif a == "rolls" or a == "council" then M.TestSolo(a) else M.TestSolo() end
    elseif cmd == "start" then
        local test = false
        local a = string.lower(arg or "")
        if string.sub(a, 1, 4) == "test" then test = true end
        local items = M.pending
        if #items == 0 then items = M.ReadLootWindow() end
        M.Start(items, { test = test })
    elseif cmd == "owed" then
        if string.lower(arg or "") == "clear" then M.ClearOwed() ns.Print("Hand-out list cleared.")
        elseif ns.LMUI and ns.LMUI.ToggleOwed then ns.LMUI.ToggleOwed() end
    elseif cmd == "autoloot" then
        if string.lower(arg or "") == "debug" then
            M.autoDebug = not M.autoDebug
            ns.Print("YCLC auto-give: step by step messages " .. (M.autoDebug and "ON. Open a corpse." or "off."))
        else M.AutoStatus() end
    elseif cmd == "addall" or cmd == "all" or (cmd == "add" and isAllWord(arg)) then
        local n = M.AddAll(true)
        local live = M.session and M.session.isLM
        ns.Print(n .. " item(s) added from the loot window" .. (cfg().bags and " and your bags" or "") .. ". " .. (live and "They joined the running session." or (#M.pending .. " waiting. /yclc start sends them.")))
    elseif cmd == "add" then
        local links, unknown, ids = M.ParseItems(arg)
        local live = M.session and M.session.isLM
        if #links == 0 and string.find(arg or "", "Hitem", 1, true) then
            ns.Print("I could not read that item link. Please send this to the addon author: " .. string.gsub(arg, "|", "||"))
        end
        if #ids > 0 then
            ns.Print("Asking the game about item id(s) " .. table.concat(ids, ", ") .. "...")
            M.ResolveIds(ids, function(found, placeholders)
                for _, l in ipairs(found) do links[#links + 1] = l end
                local n2 = 0
                if M.session and M.session.isLM then n2 = M.AddItems(links)
                else
                    for _, l in ipairs(links) do if #M.pending < MAX_ITEMS then M.pending[#M.pending + 1] = { link = l } n2 = n2 + 1 end end
                    refresh()
                end
                if #placeholders > 0 then ns.Print("The game does not know item id " .. table.concat(placeholders, ", ") .. " (yet). Added as a plain placeholder: the name may show as \"Item <id>\" until the game learns it.") end
                if n2 > 0 then ns.Print(n2 .. " item(s) added. " .. #M.pending .. " waiting. /yclc start sends them.") end
            end)
            return
        end
        local n
        if live then n = M.AddItems(links) else n = M.AddPending(arg) end
        if n > 0 then
            ns.Print(live and (n .. " item(s) added to the running session.") or (n .. " item(s) added. " .. #M.pending .. " waiting. /yclc start sends them."))
        else
            ns.Print("No item found. Shift-click the item (from your bags or the loot window) to put its link in the command: /yclc add [shift-click an item]. Item ids and names only work for items the game has already seen.")
        end
        if unknown > 0 and n > 0 then ns.Print(unknown .. " name(s) or id(s) were not known to the game and were skipped.") end
    elseif cmd == "bags" then
        if not M.Config().bags then ns.Print("Turn on \"Hand out items from my bags\" first (YCLC page, Session tab).") else
            local n = M.AddFromBags()
            ns.Print(n .. " item(s) from your bags added. " .. ((M.session and M.session.isLM) and "They joined the running session." or (#M.pending .. " waiting.")) .. (n == 0 and " (Only epic-or-better gear that is not soulbound, or still tradeable, is listed.)" or "")) end
    elseif cmd == "clear" then M.ClearPending() ns.Print("Cleared the waiting items.")
    elseif cmd == "end" then if not M.End() then ns.Print("No loot session.") end
    elseif cmd == "fake" then M.FakeRaiders(tonumber(arg) or 5)
    elseif cmd == "sync" then
        if M.Sync() then ns.Print("Asked the other leaders for their loot history.") else ns.Print("Only guild ranks 0 and 1 share the loot history.") end
    elseif cmd == "purge" then ns.Print("Removed " .. M.PurgeTest() .. " test award(s).")
    elseif cmd == "mode" then
        local m = string.lower(arg or "")
        if m == "auto" or m == "council" or m == "rolls" then M.SetMode(m) ns.Print("Mode: " .. m .. " (now " .. M.ModeLabel() .. ").")
        else ns.Print("Mode is " .. tostring(cfg().mode) .. ". Use /yclc mode auto|council|rolls.") end
    elseif cmd == "council" then
        local what, name = string.match(arg or "", "^(%S*)%s*(.*)$")
        what = string.lower(what or "")
        if what == "add" and name ~= "" then M.SetCouncil(name, true) ns.Print("Added " .. name .. " to the council.")
        elseif what == "remove" and name ~= "" then M.SetCouncil(name, false) ns.Print("Removed " .. name .. " from the council.")
        else
            local names = {}
            for _, c in ipairs(M.CouncilList()) do names[#names + 1] = c.name end
            ns.Print("Council: " .. (#names > 0 and table.concat(names, ", ") or "nobody yet") .. ". /yclc council add|remove Name")
        end
    elseif cmd == "status" then M.Status()
    elseif cmd == "layout" then if ns.LMUI and ns.LMUI.LayoutInfo then ns.LMUI.LayoutInfo() end
    elseif cmd == "history" then ns.ShowUI("lootmaster") if ns.LootMasterTab then ns.LootMasterTab("history") end
    else
        ns.Print("YCLC: /yclc [open|test [council|rolls|live]|start [test]|add [links]|addall|owed [clear]|autoloot [debug]|bags|clear|end|fake [n]|mode auto|council|rolls|council add|remove Name|sync|purge|status|history]")
    end
end

-- ------------------------------------------------------------------ sideload registration
local function apply(on)
    M.enabled = on and true or false
    if not on then
        if M.session then M.End() end
        if ns.LMUI and ns.LMUI.HideAll then pcall(ns.LMUI.HideAll) end
    end
end

ns.Sideload.Register({
    key = "lootmaster",
    name = "YCLC: Yessir Corrupt Loot Council",
    notes = "Loot council (20 and 40-man) or rolls (10-man) for raid loot: raiders answer in a window, the council votes, awards go through master loot and are saved in a loot history by day that guild ranks 0 and 1 share.",
    credit = "Inspired by RCLootCouncil and Gargul.",
    default = true,
    apply = apply,
    test = function() M.TestSolo() end,
})
