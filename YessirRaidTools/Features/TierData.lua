-- Tier sets of WoW Forever (Onyxia, Barrow Deeps, Hyjal Summit): the six-piece class sets and the Corrupted tokens that turn into them.
-- Used by the loot council to count set pieces (worn, in bags, or still a token in the bag) and to hide tokens of other classes.
-- Source: the Raid HQ loot lists of guildsforever.com (class sets, with item ids), checked 2026-12-29. Add new sets here.
local _, ns = ...
local T = {}
ns.TierData = T

-- Corrupted <piece> of the <family>: three tokens, each for three classes
T.FAMILY_CLASSES = {
    Harbinger = { WARRIOR = true, SHAMAN = true, WARLOCK = true },
    Sentinel  = { PALADIN = true, ROGUE = true, PRIEST = true },
    Warden    = { HUNTER = true, MAGE = true, DRUID = true },
}
T.TOKEN_SLOT = { Helm = 1, Pauldrons = 3, Chestguard = 5, Leggings = 7, Boots = 8, Gloves = 10 }

-- one entry per set: class token (as UnitClass returns it), set name, spec, and the item id per inventory slot
-- slots: 1 head, 3 shoulder, 5 chest, 7 legs, 8 feet, 10 hands
T.SETS = {
    { class = "WARRIOR", name = "Battlegear of Glory", specs = "Arms/Fury", role = "Damage", items = {
        [1] = { 280904, "Helm of Glory" },
        [3] = { 280903, "Shoulders of Glory" },
        [5] = { 280902, "Breastplate of Glory" },
        [7] = { 280901, "Legplates of Glory" },
        [8] = { 280900, "Greaves of Glory" },
        [10] = { 280899, "Gauntlets of Glory" },
    } },
    { class = "WARRIOR", name = "Battleplate of Glory", specs = "Protection", role = "Tank", items = {
        [1] = { 280910, "Greathelm of Glory" },
        [3] = { 280909, "Pauldrons of Glory" },
        [5] = { 280908, "Chestguard of Glory" },
        [7] = { 280907, "Legguards of Glory" },
        [8] = { 280906, "Sabatons of Glory" },
        [10] = { 280905, "Handguards of Glory" },
    } },
    { class = "PALADIN", name = "Justice Battlegear", specs = "Retribution", role = "Damage", items = {
        [1] = { 280930, "Justice Crown" },
        [3] = { 280929, "Justice Spaulders" },
        [5] = { 280928, "Justice Breastplate" },
        [7] = { 280927, "Justice Leggings" },
        [8] = { 280926, "Justice Greaves" },
        [10] = { 280925, "Justice Gauntlets" },
    } },
    { class = "PALADIN", name = "Justice Armor", specs = "Holy", role = "Healer", items = {
        [1] = { 280936, "Justice Headpiece" },
        [3] = { 280935, "Justice Epaulets" },
        [5] = { 280934, "Justice Tunic" },
        [7] = { 280933, "Justice Legplates" },
        [8] = { 280932, "Justice Treads" },
        [10] = { 280931, "Justice Gloves" },
    } },
    { class = "PALADIN", name = "Justice Battleplate", specs = "Protection", role = "Tank", items = {
        [1] = { 280937, "Justice Greathelm" },
        [3] = { 280942, "Justice Pauldrons" },
        [5] = { 280941, "Justice Chestguard" },
        [7] = { 280940, "Justice Legguards" },
        [8] = { 280939, "Justice Sabatons" },
        [10] = { 280938, "Justice Handguards" },
    } },
    { class = "HUNTER", name = "Wildstalker Armor", specs = "all specs", role = "Damage", items = {
        [1] = { 280898, "Wildstalker's Helm" },
        [3] = { 280897, "Wildstalker's Spaulders" },
        [5] = { 280896, "Wildstalker's Breastplate" },
        [7] = { 280895, "Wildstalker's Legguards" },
        [8] = { 280894, "Wildstalker's Greaves" },
        [10] = { 280893, "Wildstalker's Gauntlets" },
    } },
    { class = "ROGUE", name = "Grimstitch Armor", specs = "all specs", role = "Damage", items = {
        [1] = { 280877, "Grimstitch Mask" },
        [3] = { 280876, "Grimstitch Spaulders" },
        [5] = { 280879, "Grimstitch Chestpiece" },
        [7] = { 280872, "Grimstitch Pants" },
        [8] = { 280878, "Grimstitch Boots" },
        [10] = { 280875, "Grimstitch Gloves" },
    } },
    { class = "PRIEST", name = "Vestments of Conviction", specs = "Discipline/Holy", role = "Healer", items = {
        [1] = { 280918, "Halo of Conviction" },
        [3] = { 280917, "Pauldrons of Conviction" },
        [5] = { 280912, "Robes of Conviction" },
        [7] = { 280915, "Leggings of Conviction" },
        [8] = { 280914, "Boots of Conviction" },
        [10] = { 280913, "Handguards of Conviction" },
    } },
    { class = "PRIEST", name = "Raiments of Conviction", specs = "Shadow", role = "Damage", items = {
        [1] = { 280924, "Crown of Conviction" },
        [3] = { 280923, "Mantle of Conviction" },
        [5] = { 280919, "Garb of Conviction" },
        [7] = { 280922, "Pants of Conviction" },
        [8] = { 280921, "Treads of Conviction" },
        [10] = { 280920, "Gloves of Conviction" },
    } },
    { class = "SHAMAN", name = "The Spiritcaller", specs = "Restoration", role = "Healer", items = {
        [1] = { 280951, "Spiritcaller Helmet" },
        [3] = { 280944, "Spiritcaller Epaulets" },
        [5] = { 280950, "Spiritcaller Breastplate" },
        [7] = { 280947, "Spiritcaller Pants" },
        [8] = { 280945, "Spiritcaller Greaves" },
        [10] = { 280949, "Spiritcaller Gauntlets" },
    } },
    { class = "SHAMAN", name = "The Spiritcaller's Rage", specs = "Enhancement", role = "Damage", items = {
        [1] = { 280957, "Spiritcaller Crown" },
        [3] = { 280956, "Spiritcaller Spaulders" },
        [5] = { 280955, "Spiritcaller Armor" },
        [7] = { 280954, "Spiritcaller Leggings" },
        [8] = { 280953, "Spiritcaller Treads" },
        [10] = { 280952, "Spiritcaller Grips" },
    } },
    { class = "SHAMAN", name = "The Spiritcaller's Storm", specs = "Elemental", role = "Damage", items = {
        [1] = { 280963, "Spiritcaller Headdress" },
        [3] = { 280962, "Spiritcaller Mantle" },
        [5] = { 280961, "Spiritcaller Embrace" },
        [7] = { 280960, "Spiritcaller Kilt" },
        [8] = { 280959, "Spiritcaller Boots" },
        [10] = { 280958, "Spiritcaller Gloves" },
    } },
    { class = "MAGE", name = "Manaflare Regalia", specs = "all specs", role = "Damage", items = {
        [1] = { 280455, "Manaflare Crown" },
        [3] = { 280454, "Manaflare Mantle" },
        [5] = { 280450, "Manaflare Robes" },
        [7] = { 280453, "Manaflare Pants" },
        [8] = { 280452, "Manaflare Boots" },
        [10] = { 280451, "Manaflare Gloves" },
    } },
    { class = "WARLOCK", name = "Demonheart Raiment", specs = "all specs", role = "Damage", items = {
        [1] = { 280887, "Demonheart Skullcap" },
        [3] = { 280882, "Demonheart Spaulders" },
        [5] = { 280883, "Demonheart Robes" },
        [7] = { 280886, "Demonheart Leggings" },
        [8] = { 280889, "Demonheart Boots" },
        [10] = { 280888, "Demonheart Gloves" },
    } },
    { class = "DRUID", name = "Grovekeeper Raiment", specs = "Restoration", role = "Healer", items = {
        [1] = { 280977, "Grovekeeper Cover" },
        [3] = { 280976, "Grovekeeper Pauldrons" },
        [5] = { 280974, "Grovekeeper Chestguard" },
        [7] = { 280971, "Grovekeeper Legguards" },
        [8] = { 280967, "Grovekeeper Boots" },
        [10] = { 280965, "Grovekeeper Handguards" },
    } },
    { class = "DRUID", name = "Grovekeeper Rage", specs = "Guardian", role = "Tank", items = {
        [1] = { 280986, "Grovekeeper Headdress" },
        [3] = { 280987, "Grovekeeper Spaulders" },
        [5] = { 280988, "Grovekeeper Armor" },
        [7] = { 280989, "Grovekeeper Leggings" },
        [8] = { 280990, "Grovekeeper Treads" },
        [10] = { 280991, "Grovekeeper Gauntlets" },
    } },
    { class = "DRUID", name = "Grovekeeper Eclipse", specs = "Balance", role = "Damage", items = {
        [1] = { 280998, "Grovekeeper Cowl" },
        [3] = { 280999, "Grovekeeper Shoulderpads" },
        [5] = { 281000, "Grovekeeper Vest" },
        [7] = { 281001, "Grovekeeper Trousers" },
        [8] = { 281002, "Grovekeeper Stompers" },
        [10] = { 281003, "Grovekeeper Grips" },
    } },
    { class = "DRUID", name = "Grovekeeper Ferocity", specs = "Feral", role = "Damage", items = {
        [1] = { 280992, "Grovekeeper Antlers" },
        [3] = { 280993, "Grovekeeper Mantle" },
        [5] = { 280994, "Grovekeeper Leathers" },
        [7] = { 280995, "Grovekeeper Kilt" },
        [8] = { 280996, "Grovekeeper Sandals" },
        [10] = { 280997, "Grovekeeper Mitts" },
    } },
}

T.byId = {}            -- item id -> { class, set, slot, name }
T.setsOfClass = {}     -- class -> list of sets
for _, set in ipairs(T.SETS) do
    T.setsOfClass[set.class] = T.setsOfClass[set.class] or {}
    table.insert(T.setsOfClass[set.class], set)
    for slot, it in pairs(set.items) do
        T.byId[it[1]] = { class = set.class, set = set, slot = slot, name = it[2] }
    end
end

-- "Corrupted Boots of the Warden" -> "Warden", "Boots"
function T.TokenOf(name)
    local piece, family = string.match(tostring(name or ""), "^Corrupted (%a+) of the (%a+)$")
    if piece and family and T.TOKEN_SLOT[piece] and T.FAMILY_CLASSES[family] then return family, piece end
end
