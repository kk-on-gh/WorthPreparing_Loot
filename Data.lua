local _, L = ...

-- Read-only bridge to ForeverDungeonJournal's loot. Its namespace isn't a public API, so every read is guarded.
local D = {}
L.Data = D

local function fdj()
	local t = _G.ForeverDungeonJournal_NS
	return type(t) == "table" and type(t.DB) == "table" and t or nil
end

function D.Available()
	return fdj() ~= nil
end

D.SLOTS = {
	{ key = "head", label = "Head" },
	{ key = "neck", label = "Neck" },
	{ key = "shoulder", label = "Shoulder" },
	{ key = "back", label = "Back" },
	{ key = "chest", label = "Chest" },
	{ key = "wrist", label = "Wrist" },
	{ key = "hands", label = "Hands" },
	{ key = "waist", label = "Waist" },
	{ key = "legs", label = "Legs" },
	{ key = "feet", label = "Feet" },
	{ key = "finger", label = "Rings" },
	{ key = "trinket", label = "Trinkets" },
	{ key = "onehand", label = "One-hand weapons" },
	{ key = "twohand", label = "Two-hand weapons" },
	{ key = "ranged", label = "Ranged" },
	{ key = "offhand", label = "Shields and off-hands" },
	{ key = "relic", label = "Relics" },
	{ key = "bag", label = "Bags" },
	{ key = "recipe", label = "Recipes" },
	{ key = "quest", label = "Quest items" },
	{ key = "other", label = "Everything else" },
}

D.TYPES = {
	{ title = "Armor" },
	{ key = "cloth", label = "Cloth" },
	{ key = "leather", label = "Leather" },
	{ key = "mail", label = "Mail" },
	{ key = "plate", label = "Plate" },
	{ key = "shield", label = "Shield" },
	{ title = "Weapons" },
	{ key = "dagger", label = "Dagger" },
	{ key = "sword", label = "Sword" },
	{ key = "axe", label = "Axe" },
	{ key = "mace", label = "Mace" },
	{ key = "fist", label = "Fist weapon" },
	{ key = "polearm", label = "Polearm" },
	{ key = "staff", label = "Staff" },
	{ key = "bow", label = "Bow" },
	{ key = "gun", label = "Gun" },
	{ key = "crossbow", label = "Crossbow" },
	{ key = "wand", label = "Wand" },
	{ key = "thrown", label = "Thrown" },
	{ title = "Relics" },
	{ key = "libram", label = "Libram" },
	{ key = "idol", label = "Idol" },
	{ key = "totem", label = "Totem" },
	{ title = "Recipes" },
	{ key = "leatherworking", label = "Leatherworking" },
	{ key = "blacksmithing", label = "Blacksmithing" },
	{ key = "tailoring", label = "Tailoring" },
	{ key = "engineering", label = "Engineering" },
	{ key = "alchemy", label = "Alchemy" },
	{ key = "enchanting", label = "Enchanting" },
	{ key = "cooking", label = "Cooking" },
	{ key = "blueprint", label = "Blueprints" },
	{ key = "recipe", label = "Other recipes" },
	{ title = "Everything else" },
	{ key = "none", label = "No type (jewelry, cloaks, bags...)" },
}

D.SOURCES = {
	{ key = "boss", label = "Bosses" },
	{ key = "rare", label = "Rare spawns" },
	{ key = "trash", label = "Trash" },
	{ key = "quest", label = "Quest rewards" },
}

local SLOT_LABEL, TYPE_LABEL = {}, {}
for _, s in ipairs(D.SLOTS) do
	SLOT_LABEL[s.key] = s.label
end
for _, t in ipairs(D.TYPES) do
	if t.key then
		TYPE_LABEL[t.key] = t.label
	end
end

function D.SlotLabel(key)
	return SLOT_LABEL[key] or key
end

function D.TypeLabel(key)
	return TYPE_LABEL[key] or key
end

-- FDJ's "Slot, Type" text
local SLOT_WORDS = {
	head = "head", neck = "neck", shoulder = "shoulder", back = "back", chest = "chest", shirt = "other", tabard = "other",
	wrist = "wrist", hands = "hands", waist = "waist", legs = "legs", feet = "feet", finger = "finger", trinket = "trinket",
	["one-hand"] = "onehand", ["main hand"] = "onehand", ["two-hand"] = "twohand", ranged = "ranged", thrown = "ranged",
	relic = "relic", bag = "bag", quiver = "bag", ["ammo pouch"] = "bag", ["held in off-hand"] = "offhand",
	["quest item"] = "quest", key = "quest",
}
local TYPE_WORDS = {
	cloth = "cloth", leather = "leather", mail = "mail", plate = "plate", shield = "shield",
	dagger = "dagger", sword = "sword", axe = "axe", mace = "mace", ["fist weapon"] = "fist", polearm = "polearm",
	staff = "staff", bow = "bow", gun = "gun", crossbow = "crossbow", wand = "wand", thrown = "thrown",
	libram = "libram", idol = "idol", totem = "totem",
}
local PROFESSIONS = {
	leatherworking = true, blacksmithing = true, tailoring = true, engineering = true,
	alchemy = true, enchanting = true, cooking = true,
}
local RECIPE_PREFIX = { "Pattern:", "Plans:", "Schematic:", "Formula:", "Recipe:", "Manual:", "Design:", "Blueprint:" }

local function looksLikeRecipe(name)
	for _, prefix in ipairs(RECIPE_PREFIX) do
		if name:sub(1, #prefix) == prefix then
			return true
		end
	end
	return false
end

local function fromText(text, name)
	local a, b = text:match("^([^,]+),%s*(.+)$")
	a = (a or text):lower()
	b = b and b:lower() or nil
	if a == "recipe" or a == "blueprint" or a:find("recipe") or PROFESSIONS[a] or looksLikeRecipe(name) then
		local prof = (b and PROFESSIONS[b] and b) or (PROFESSIONS[a] and a) or a:match("^(%a+) recipe$")
		if a == "blueprint" or name:find("^Blueprint:") then
			return "recipe", "blueprint"
		end
		return "recipe", (prof and PROFESSIONS[prof]) and prof or "recipe"
	end
	if a == "off hand" then
		if b == "shield" then
			return "offhand", "shield"
		elseif b and TYPE_WORDS[b] then
			return "onehand", TYPE_WORDS[b]
		end
		return "offhand", "none"
	end
	if a == "thrown" then
		return "ranged", "thrown"
	end
	local slot = SLOT_WORDS[a] or "other"
	if slot == "back" then
		return slot, "none"
	end
	return slot, (b and TYPE_WORDS[b]) or "none"
end

-- from the client, for items FDJ has no text for (quest rewards)
local EQUIP_SLOT = {
	INVTYPE_HEAD = "head", INVTYPE_NECK = "neck", INVTYPE_SHOULDER = "shoulder", INVTYPE_CLOAK = "back",
	INVTYPE_CHEST = "chest", INVTYPE_ROBE = "chest", INVTYPE_BODY = "other", INVTYPE_TABARD = "other",
	INVTYPE_WRIST = "wrist", INVTYPE_HAND = "hands", INVTYPE_WAIST = "waist", INVTYPE_LEGS = "legs",
	INVTYPE_FEET = "feet", INVTYPE_FINGER = "finger", INVTYPE_TRINKET = "trinket",
	INVTYPE_WEAPON = "onehand", INVTYPE_WEAPONMAINHAND = "onehand", INVTYPE_WEAPONOFFHAND = "onehand",
	INVTYPE_2HWEAPON = "twohand", INVTYPE_SHIELD = "offhand", INVTYPE_HOLDABLE = "offhand",
	INVTYPE_RANGED = "ranged", INVTYPE_RANGEDRIGHT = "ranged", INVTYPE_THROWN = "ranged",
	INVTYPE_RELIC = "relic", INVTYPE_BAG = "bag", INVTYPE_QUIVER = "bag",
}
local WEAPON_TYPE = {
	[0] = "axe", [1] = "axe", [2] = "bow", [3] = "gun", [4] = "mace", [5] = "mace", [6] = "polearm",
	[7] = "sword", [8] = "sword", [10] = "staff", [13] = "fist", [15] = "dagger", [16] = "thrown",
	[18] = "crossbow", [19] = "wand",
}
local ARMOR_TYPE = { [1] = "cloth", [2] = "leather", [3] = "mail", [4] = "plate", [6] = "shield", [7] = "libram", [8] = "idol", [9] = "totem" }
local RECIPE_TYPE = { [1] = "leatherworking", [2] = "tailoring", [3] = "engineering", [4] = "blacksmithing", [5] = "cooking", [6] = "alchemy", [8] = "enchanting" }

local function instant(id)
	local get = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
	if not get then
		return nil
	end
	local ok, _, _, _, equipLoc, icon, classID, subclassID = pcall(get, id)
	if ok then
		return equipLoc, icon, classID, subclassID
	end
end

local function fromClient(id, name)
	local equipLoc, _, classID, subclassID = instant(id)
	if classID == 9 or looksLikeRecipe(name) then
		return "recipe", RECIPE_TYPE[subclassID] or (name:find("^Blueprint:") and "blueprint") or "recipe"
	elseif classID == 12 then
		return "quest", "none"
	elseif classID == 1 then
		return "bag", "none"
	end
	local slot = EQUIP_SLOT[equipLoc or ""] or "other"
	local kind = "none"
	if classID == 2 then
		kind = WEAPON_TYPE[subclassID] or "none"
	elseif classID == 4 and slot ~= "back" then
		kind = ARMOR_TYPE[subclassID] or "none"
	end
	return slot, kind
end

function D.Icon(id)
	local get = C_Item and C_Item.GetItemIconByID
	if get then
		local ok, icon = pcall(get, id)
		if ok and icon then
			return icon
		end
	end
	local _, icon = instant(id)
	return icon or 134400
end

-- name, link, item level and required level once the client has them; asks for them otherwise
local details, requested = {}, {}
function D.Details(id)
	local known = details[id]
	if known then
		return known
	end
	local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	if not get then
		return nil
	end
	local ok, _, link, _, ilvl, req = pcall(get, id)
	if ok and link then
		known = { link = link, ilvl = ilvl, req = req }
		details[id] = known
		return known
	end
	if not requested[id] and C_Item and C_Item.RequestLoadItemDataByID then
		requested[id] = true
		pcall(C_Item.RequestLoadItemDataByID, id)
	end
end

-- extra search words for a stat, by its key without ITEM_MOD_ and _SHORT; spell power is damage and healing
local STAT_ALIASES = {
	MANA_REGENERATION = "mp5", POWER_REGEN0 = "mp5",
	HEALTH_REGEN = "hp5", HEALTH_REGENERATION = "hp5",
	SPELL_POWER = "sp spell damage healing",
	SPELL_DAMAGE_DONE = "sp spell damage",
	SPELL_HEALING_DONE = "spell healing",
	ATTACK_POWER = "ap",
	RANGED_ATTACK_POWER = "rap ranged",
}
-- a short name only matches as a whole word, so "sp" isn't spirit
local ALIAS_WORDS = {}
for _, words in pairs(STAT_ALIASES) do
	for word in words:gmatch("%S+") do
		ALIAS_WORDS[word] = true
	end
end

-- its stats for the search: { text = every stat's words, list = { { words, value } } }; nil until the game
-- has the item's data
local statCache = {}
function D.Stats(id)
	local known = statCache[id]
	if known then
		return known
	end
	local info = D.Details(id)
	local getStats = (C_Item and C_Item.GetItemStats) or GetItemStats
	if not info or not getStats then
		return nil
	end
	local ok, stats = pcall(getStats, info.link)
	if not ok then
		return nil
	end
	known = { list = {} }
	local texts = {}
	for key, value in pairs(type(stats) == "table" and stats or {}) do
		local label = _G[key]
		if type(label) == "string" and type(value) == "number" then
			local words = (label:gsub("%%.", "")):lower()
			local alias = STAT_ALIASES[(key:gsub("^ITEM_MOD_", ""):gsub("_SHORT$", ""))]
			if alias then
				words = words .. " " .. alias
			end
			known.list[#known.list + 1] = { words = words, starts = " " .. words .. " ", value = value }
			texts[#texts + 1] = words
		end
	end
	known.text = table.concat(texts, "\n")
	statCache[id] = known
	return known
end

-- name matches the start of a stat word, so "ag" is agility and not "damage"
local function hasStat(stats, name, amount)
	if not name:find("^%a") then
		return false
	end
	local find = ALIAS_WORDS[name] and (" " .. name .. " ") or (" " .. name)
	for _, stat in ipairs(stats.list) do
		if stat.value >= amount and stat.starts:find(find, 1, true) then
			return true
		end
	end
	return false
end

-- "5spi" or "spirit5": a stat with at least that much; "mp53" also tries mp5 at 3, so the split doesn't matter
function D.StatAtLeast(stats, word)
	local amount, name = word:match("^(%d+)(.+)$")
	if amount and hasStat(stats, name, tonumber(amount)) then
		return true
	end
	for i = #word, 2, -1 do
		name, amount = word:sub(1, i - 1), word:sub(i)
		if not amount:find("^%d+$") then
			break
		end
		if hasStat(stats, name, tonumber(amount)) then
			return true
		end
	end
	return false
end

-- what each class can learn to use; mail and plate come at 40 for some
local function set(...)
	local t = {}
	for i = 1, select("#", ...) do
		t[select(i, ...)] = true
	end
	return t
end
D.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local EVERYONE = set(unpack(D.CLASSES))
local ARMOR = {
	cloth = EVERYONE,
	leather = set("WARRIOR", "PALADIN", "HUNTER", "ROGUE", "SHAMAN", "DRUID"),
	mail = set("WARRIOR", "PALADIN", "HUNTER", "SHAMAN"),
	plate = set("WARRIOR", "PALADIN"),
	shield = set("WARRIOR", "PALADIN", "SHAMAN"),
	libram = set("PALADIN"),
	idol = set("DRUID"),
	totem = set("SHAMAN"),
}
local ARMOR_AT = { mail = { HUNTER = 40, SHAMAN = 40 }, plate = { WARRIOR = 40, PALADIN = 40 } }
local RANGED = set("WARRIOR", "HUNTER", "ROGUE")
local WEAPONS = {
	dagger = { one = set("WARRIOR", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID") },
	sword = { one = set("WARRIOR", "PALADIN", "HUNTER", "ROGUE", "MAGE", "WARLOCK"), two = set("WARRIOR", "PALADIN", "HUNTER") },
	axe = { one = set("WARRIOR", "PALADIN", "HUNTER", "SHAMAN"), two = set("WARRIOR", "PALADIN", "HUNTER", "SHAMAN") },
	mace = { one = set("WARRIOR", "PALADIN", "ROGUE", "PRIEST", "SHAMAN", "DRUID"), two = set("WARRIOR", "PALADIN", "SHAMAN", "DRUID") },
	fist = { one = set("WARRIOR", "HUNTER", "ROGUE", "SHAMAN", "DRUID") },
	polearm = { two = set("WARRIOR", "PALADIN", "HUNTER") },
	staff = { two = set("WARRIOR", "HUNTER", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID") },
	bow = { one = RANGED, two = RANGED },
	gun = { one = RANGED, two = RANGED },
	crossbow = { one = RANGED, two = RANGED },
	thrown = { one = RANGED, two = RANGED },
	wand = { one = set("PRIEST", "MAGE", "WARLOCK"), two = set("PRIEST", "MAGE", "WARLOCK") },
}

-- the recipe professions this character has, or nil when the client won't say
local SKILL_LINE = { [164] = "blacksmithing", [165] = "leatherworking", [197] = "tailoring", [202] = "engineering", [171] = "alchemy", [333] = "enchanting", [185] = "cooking" }
function D.MyProfessions()
	local known = {}
	if GetProfessions and GetProfessionInfo then
		local ok, a, b, c, d, e = pcall(GetProfessions)
		if not ok then
			return nil
		end
		for _, index in pairs({ a, b, c, d, e }) do
			local got, name, _, _, _, _, _, skillLine = pcall(GetProfessionInfo, index)
			if got then
				local key = SKILL_LINE[skillLine] or (type(name) == "string" and name:lower())
				if key then
					known[key] = true
				end
			end
		end
		return known
	elseif GetNumSkillLines and GetSkillLineInfo then
		for i = 1, GetNumSkillLines() do
			local name, header = GetSkillLineInfo(i)
			if name and not header then
				known[name:lower()] = true
			end
		end
		return known
	end
end

-- level and professions only when it's the character you're on: the 40 armor step, recipes you can learn
function D.Usable(item, class, level, professions)
	if item.classOnly and item.classOnly ~= class then
		return false
	end
	if professions and item.slot == "recipe" and PROFESSIONS[item.type] then
		return professions[item.type] == true
	end
	local armor = ARMOR[item.type]
	if armor then
		if not armor[class] then
			return false
		end
		local at = ARMOR_AT[item.type] and ARMOR_AT[item.type][class]
		return not (at and level and level < at)
	end
	local weapon = WEAPONS[item.type]
	if weapon then
		local who = (item.slot == "twohand" and weapon.two) or weapon.one or weapon.two
		return who[class] == true
	end
	return true
end

local BODY_ARMOR = { cloth = true, leather = true, mail = true, plate = true }

function D.BestArmor(class, level)
	if class == "WARRIOR" or class == "PALADIN" then
		return (level and level < 40) and "mail" or "plate"
	elseif class == "HUNTER" or class == "SHAMAN" then
		return (level and level < 40) and "leather" or "mail"
	elseif class == "ROGUE" or class == "DRUID" then
		return "leather"
	end
	return "cloth"
end

-- false only for body armor that isn't the class's best type
function D.IsBestArmor(item, class, level)
	if not BODY_ARMOR[item.type] or item.slot == "back" then
		return true
	end
	return item.type == D.BestArmor(class, level)
end

local cache, bossCache = {}, {}

-- the real bosses and rares of a dungeon, in FDJ's order: { key, name, aliases, npcID, displayID, kind, dungeon, icon }
-- key matches the group key of their items in D.Items
function D.Bosses(dungeon)
	if bossCache[dungeon] then
		return bossCache[dungeon]
	end
	local t = fdj()
	local page = t and t.DB[dungeon]
	local list = {}
	if type(page) ~= "table" then
		return list
	end
	local displays = type(t.STATIC_DISPLAY_IDS) == "table" and t.STATIC_DISPLAY_IDS or {}
	for bi, boss in ipairs(type(page.bosses) == "table" and page.bosses or {}) do
		if type(boss) == "table" and type(boss.name) == "string" and not boss.trash and not boss.recipeTab
			and not boss.fdjDungeon and not boss.listHidden then
			local aliases = {}
			for _, alias in ipairs(type(boss.aliases) == "table" and boss.aliases or {}) do
				if type(alias) == "string" then
					aliases[#aliases + 1] = alias
				end
			end
			list[#list + 1] = {
				key = dungeon .. "|" .. bi,
				name = boss.name,
				aliases = aliases,
				npcID = tonumber(boss.npcID),
				displayID = tonumber(boss.displayID) or displays[tonumber(boss.npcID) or 0],
				kind = boss.rare and "rare" or "boss",
				dungeon = dungeon,
				icon = boss.customIcon or page.icon,
			}
		end
	end
	bossCache[dungeon] = list
	return list
end

-- FDJ's map of the game's encounter IDs: dungeon, boss name
function D.Encounter(id)
	local t = fdj()
	local map = t and type(t.RUNLOG_ENCOUNTERS) == "table" and t.RUNLOG_ENCOUNTERS
	local hit = map and map[tonumber(id) or 0]
	if type(hit) == "table" then
		return hit[1], hit[2]
	end
end

local function add(list, dungeon, raw, fields)
	local id, name = tonumber(raw[1]), raw[2]
	if not id or type(name) ~= "string" then
		return
	end
	local slot, kind
	if type(raw[3]) == "string" then
		slot, kind = fromText(raw[3], name)
	else
		slot, kind = fromClient(id, name)
	end
	local item = {
		id = id,
		name = name,
		quality = tonumber(type(raw[3]) == "string" and raw[4] or raw[3]) or 1,
		slotText = type(raw[3]) == "string" and raw[3]:match("^([^,]+)") or nil,
		typeText = type(raw[3]) == "string" and raw[3]:match(",%s*(.+)$") or nil,
		slot = slot,
		type = kind,
		dungeon = dungeon,
		mob = type(raw[5]) == "string" and raw[5] ~= "" and raw[5] or nil,
	}
	-- "Gnomeregan trash (rare)": any trash, not a mob (FDJ's own test)
	if item.mob and (item.mob:lower() == "trash" or item.mob:lower():find(" trash", 1, true)) then
		local note = item.mob:lower():match("%((.-)%)%s*$")
		item.dropNote = (note == "rare" or note == "very rare") and (note .. " drop") or nil
		item.mob = nil
	end
	for k, v in pairs(fields) do
		item[k] = v
	end
	item.order = #list + 1
	item.search = table.concat({ name, item.from or "", item.mob or "", dungeon, D.SlotLabel(slot), D.TypeLabel(kind), item.slotText or "", item.typeText or "" }, "\n"):lower()
	list[#list + 1] = item
end

-- FDJ's level text for a boss or rare: "38" or "52-53"
local function bossLevel(t, dungeon, name)
	local byDungeon = type(t.BOSS_LEVELS) == "table" and t.BOSS_LEVELS[dungeon]
	local level = type(byDungeon) == "table" and type(name) == "string" and byDungeon[name]
	return (type(level) == "string" or type(level) == "number") and tostring(level) or nil
end

-- every item one dungeon gives, bosses in FDJ's order, then its quests' rewards
function D.Items(dungeon)
	if cache[dungeon] then
		return cache[dungeon]
	end
	local t = fdj()
	local page = t and t.DB[dungeon]
	local list = {}
	if type(page) ~= "table" then
		return list
	end
	for bi, boss in ipairs(type(page.bosses) == "table" and page.bosses or {}) do
		-- recipeTab: FDJ's runtime "Recipes and Patterns" tab, copies of recipes the bosses already list
		if type(boss) == "table" and type(boss.loot) == "table" and not boss.listHidden and not boss.recipeTab and not boss.fdjDungeon then
			local kind = boss.trash and "trash" or boss.rare and "rare" or "boss"
			local displays = type(t.STATIC_DISPLAY_IDS) == "table" and t.STATIC_DISPLAY_IDS or {}
			local fields = {
				kind = kind,
				from = boss.name,
				group = dungeon .. "|" .. bi,
				groupLabel = boss.name or "?",
				groupOrder = bi,
				level = not boss.trash and bossLevel(t, dungeon, boss.name) or nil,
				groupDisplayID = not boss.trash and (tonumber(boss.displayID) or displays[tonumber(boss.npcID) or 0]) or nil,
				groupIcon = boss.customIcon or page.icon,
			}
			for _, raw in ipairs(boss.loot) do
				if type(raw) == "table" then
					add(list, dungeon, raw, fields)
				end
			end
			local shared = type(t.GetBossSharedLoot) == "function" and select(2, pcall(t.GetBossSharedLoot, dungeon, boss))
			if type(shared) == "table" then
				for _, raw in ipairs(shared) do
					if type(raw) == "table" then
						add(list, dungeon, raw, fields)
					end
				end
			end
		end
	end
	local base = #(page.bosses or {})
	for qi, quest in ipairs(type(page.quests) == "table" and page.quests or {}) do
		if type(quest) == "table" then
			local fields = {
				kind = "quest",
				from = quest.name,
				questID = quest.id,
				faction = quest.faction,
				classOnly = quest.classOnly,
				group = dungeon .. "|q" .. qi,
				groupLabel = "Quest: " .. tostring(quest.name or "?"),
				groupOrder = base + qi,
				groupIcon = "Interface\\AddOns\\WorthPreparing\\Media\\Icons\\Pickup.png",
			}
			if quest.rewardChoice then
				fields.choice = true
			end
			for _, raw in ipairs(type(quest.rewardItems) == "table" and quest.rewardItems or {}) do
				if type(raw) == "table" then
					add(list, dungeon, raw, fields)
				end
			end
			fields.choice = nil
			for _, raw in ipairs(type(quest.additionalRewardItems) == "table" and quest.additionalRewardItems or {}) do
				if type(raw) == "table" then
					add(list, dungeon, raw, fields)
				end
			end
		end
	end
	cache[dungeon] = list
	return list
end
