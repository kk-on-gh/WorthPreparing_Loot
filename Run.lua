local _, L = ...
local D = L.Data

-- This run, tracked here: which bosses are down, what dropped and who got it, which boss is next.
-- Forever Dungeon Routes, when installed, adds its kill ticks and its route's boss order.
local R = {}
L.Run = R

-- back in within this long of leaving, same instance: the same run
local RUN_IDLE_SECONDS = 1800
local RUN_EVENTS = {
	"ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL", "UNIT_DIED", "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_LOOT",
	"START_LOOT_ROLL", "LOOT_OPENED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED",
	"ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA",
}

local run -- { instance, wing, dungeon, kills = { [key] = time }, drops = { { id, key, who, t } }, focus, focusWhy, last, left }
local firstZone = true
local here = {} -- the dungeon (or wings) you're in
local startOver
-- for /wprep debug: creature IDs read vs hidden (the copy check needs readable ones)
local copyStats = { read = 0, hidden = 0 }
local byName, byNpc, byKey = {}, {}, {}
local itemBosses = {} -- [itemID] = { group keys whose loot has it }
local events = CreateFrame("Frame")

-- Forever keeps some values secret in instances; those read as nil here
local function plain(v)
	if issecretvalue and issecretvalue(v) then
		return nil
	end
	return v
end

local function store()
	L.db.runs = L.db.runs or {}
	return L.db.runs, UnitGUID("player") or "?"
end

local function contains(list, value)
	for _, v in ipairs(list) do
		if v == value then
			return true
		end
	end
	return false
end

local function index()
	byName, byNpc, byKey, itemBosses = {}, {}, {}, {}
	for _, dungeon in ipairs(here) do
		for _, boss in ipairs(D.Bosses(dungeon)) do
			byKey[boss.key] = boss
			byName[boss.name:lower()] = byName[boss.name:lower()] or boss
			for _, alias in ipairs(boss.aliases) do
				byName[alias:lower()] = byName[alias:lower()] or boss
			end
			if boss.npcID then
				byNpc[boss.npcID] = boss
			end
		end
		for _, item in ipairs(D.Items(dungeon)) do
			if item.kind ~= "quest" then
				local list = itemBosses[item.id] or {}
				if not contains(list, item.group) then
					list[#list + 1] = item.group
				end
				itemBosses[item.id] = list
			end
		end
	end
end

local function npcFromGUID(guid)
	guid = plain(guid)
	if type(guid) ~= "string" then
		return nil
	end
	local kind, _, _, _, _, npc = strsplit("-", guid)
	if kind == "Creature" or kind == "Vehicle" then
		return tonumber(npc)
	end
end

local function itemFromLink(link)
	link = plain(link)
	return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

local function notify()
	if L.RunChanged then
		L.RunChanged()
	end
end

-- Forever Dungeon Routes: { [key] = true } for its ticked bosses, and its route's bosses in order; nil without it
local function fromRoutes()
	local DR = _G.ForeverDungeonRoutes
	if type(DR) ~= "table" or type(DR.GetActiveRoute) ~= "function" or type(DR.IsStopDone) ~= "function" then
		return nil
	end
	local ok, done, order = pcall(function()
		local key = DR.currentKey
		local route = key and DR:GetActiveRoute(key)
		if type(route) ~= "table" or type(route.stops) ~= "table" then
			return {}, {}
		end
		local done, order = {}, {}
		for i, stop in ipairs(route.stops) do
			local boss
			for _, id in ipairs(type(stop.encounters) == "table" and stop.encounters or {}) do
				local _, name = D.Encounter(id)
				boss = boss or (name and byName[name:lower()])
			end
			boss = boss or (type(stop.name) == "string" and byName[stop.name:lower()])
			if boss then
				order[#order + 1] = boss
				if DR:IsStopDone(key, route, i) then
					done[boss.key] = true
				end
			end
		end
		return done, order
	end)
	if ok then
		return done, order
	end
end

function R.Inside()
	return #here > 0 and run ~= nil
end

-- the wing you're in, when Worth Preparing is sure (Scarlet Monastery); nil on Worth Preparing 0.5.1 and older
local function sureWing()
	if #here < 2 then
		return nil
	end
	local api = L.API()
	if not (api and type(api.CurrentWing) == "function") then
		return nil
	end
	local ok, wing = pcall(api.CurrentWing)
	if ok and type(wing) == "string" and contains(here, wing) then
		return wing
	end
end

-- which wing of this instance the run is in: the one you're surely in, else the last boss killed or targeted,
-- else the one open in Worth Preparing, else the first
function R.Dungeon()
	if not R.Inside() then
		return nil
	end
	local wing = sureWing()
	if wing then
		return wing
	end
	if run.dungeon and contains(here, run.dungeon) then
		return run.dungeon
	end
	local api = L.API()
	local selected = api and api.SelectedDungeon()
	if selected and contains(here, selected) then
		return selected
	end
	return here[1]
end

function R.Killed(key)
	if not R.Inside() then
		return false
	end
	if run.kills[key] then
		return true
	end
	local done = fromRoutes()
	return done ~= nil and done[key] == true
end

-- who got each copy of this item from this boss, this run: { names or false for "not known yet" }, or nil if it didn't drop
function R.Dropped(id, key)
	if not R.Inside() then
		return nil
	end
	local who
	for _, drop in ipairs(run.drops) do
		if drop.id == id and drop.key == key then
			who = who or {}
			who[#who + 1] = drop.who or false
		end
	end
	return who
end

function R.Boss(key)
	return byKey[key]
end

function R.KilledCount()
	local dungeon = R.Dungeon()
	local down, total = 0, 0
	for _, boss in ipairs(dungeon and D.Bosses(dungeon) or {}) do
		if boss.kind == "boss" then
			total = total + 1
			if R.Killed(boss.key) then
				down = down + 1
			end
		end
	end
	return down, total
end

-- without a target or a pick: FDR's route, else the journal's order
local function auto()
	local dungeon = R.Dungeon()
	local _, order = fromRoutes()
	for _, boss in ipairs(order or {}) do
		if boss.dungeon == dungeon and boss.kind == "boss" and not R.Killed(boss.key) then
			return boss, "route"
		end
	end
	for _, boss in ipairs(D.Bosses(dungeon)) do
		if boss.kind == "boss" and not R.Killed(boss.key) then
			return boss, "journal"
		end
	end
	return nil, "done"
end

-- the boss to show next, and why: "target" (you targeted it), "picked" (the arrows), "route" (FDR), "journal"
function R.Next()
	if not R.Inside() then
		return nil
	end
	if run.focus and byKey[run.focus] and not R.Killed(run.focus) then
		return byKey[run.focus], run.focusWhy or "target"
	end
	return auto()
end

-- the strip of bosses: route order (FDR's, else the journal's), then the rares
function R.Order()
	if not R.Inside() then
		return {}
	end
	local dungeon = R.Dungeon()
	local list, seen = {}, {}
	local function add(boss, kind)
		if boss.dungeon == dungeon and boss.kind == kind and not seen[boss.key] then
			seen[boss.key] = true
			list[#list + 1] = boss
		end
	end
	local _, route = fromRoutes()
	for _, boss in ipairs(route or {}) do
		add(boss, "boss")
	end
	for _, kind in ipairs({ "boss", "rare" }) do
		for _, boss in ipairs(D.Bosses(dungeon)) do
			add(boss, kind)
		end
	end
	return list
end

-- a boss picked from the strip; the one it would show anyway is no pick at all
function R.Pick(key)
	if not R.Inside() or not byKey[key] then
		return
	end
	local natural = auto()
	if natural and natural.key == key then
		run.focus, run.focusWhy = nil, nil
	else
		run.focus, run.focusWhy = key, "picked"
	end
	notify()
end

-- the arrows: the boss before or after the one shown, in the strip's order (rares and killed ones too)
function R.Step(direction)
	local order = R.Order()
	if #order == 0 then
		return
	end
	local current = R.Shown()
	local at = 1
	for i, boss in ipairs(order) do
		if current and boss.key == current.key then
			at = i
		end
	end
	R.Pick(order[((at - 1 + direction) % #order) + 1].key)
end

-- a pick can be a boss that's down; showing it anyway
function R.Shown()
	if not R.Inside() then
		return nil
	end
	-- just killed: it stays up a while (an option) to show what dropped, then moves on
	if run.focusWhy == "killed" then
		if run.focus and byKey[run.focus] and GetTime() < (run.holdUntil or 0) then
			return byKey[run.focus], "killed"
		end
		run.focus, run.focusWhy = nil, nil
	end
	if run.focus and byKey[run.focus] and (run.focusWhy == "picked" or not R.Killed(run.focus)) then
		return byKey[run.focus], run.focusWhy or "target"
	end
	return R.Next()
end

-- when this item was last seen dropping from this boss (time()), or nil
function R.DropTime(id, key)
	if not R.Inside() then
		return nil
	end
	local at
	for _, drop in ipairs(run.drops) do
		if drop.id == id and drop.key == key and (not at or drop.t > at) then
			at = drop.t
		end
	end
	return at
end

-- how: what said so, for /wprep debug
local function killed(boss, how)
	if not boss or not run then
		return
	end
	local fresh = not run.kills[boss.key]
	run.kills[boss.key] = run.kills[boss.key] or time()
	run.how = run.how or {}
	run.how[boss.key] = run.how[boss.key] or how
	run.dungeon = boss.dungeon
	-- a kill moves things on: a pick or that boss's target lets go. A repeat report of it (BOSS_KILL, XP, corpse) doesn't
	if fresh and (run.focus == boss.key or run.focusWhy == "picked") then
		run.focus, run.focusWhy = nil, nil
	end
	-- a new kill stays up for a while first, unless something else (a target, a pull) takes over
	-- -1: until you move on yourself (the arrows, a target, a pull)
	local hold = L.db.holdKilled or 0
	if fresh and hold ~= 0 and run.focusWhy ~= "target" and run.focusWhy ~= "fight" then
		run.focus, run.focusWhy = boss.key, "killed"
		if hold < 0 then
			run.holdUntil = math.huge
		else
			run.holdUntil = GetTime() + hold
			C_Timer.After(hold + 0.1, notify)
		end
	end
	run.last = time()
	notify()
end

-- [itemID] = how many bosses list it, across every dungeon (shared drops, recipes most of all, list several)
local listedBy
local function bossesListing(id)
	if not listedBy then
		listedBy = {}
		local api = L.API()
		for _, d in ipairs(api and api.Dungeons and api.Dungeons() or {}) do
			for _, item in ipairs(D.Items(d.name)) do
				if item.kind ~= "quest" then
					listedBy[item.id] = (listedBy[item.id] or 0) + 1
				end
			end
		end
	end
	return listedBy[id] or 0
end

-- the boss this item came from: the one whose corpse it was on, else the latest kill that lists it, else trash.
-- fromTrash: the corpse was a known mob that isn't a boss
local function bossForItem(id, sourceBoss, fromTrash)
	local keys = itemBosses[id]
	if not keys then
		return nil
	end
	if sourceBoss and contains(keys, sourceBoss.key) then
		return sourceBoss.key
	end
	if fromTrash then
		for _, key in ipairs(keys) do
			if not byKey[key] then
				return key
			end
		end
		return "trash"
	end
	local best, bestAt
	for _, key in ipairs(keys) do
		local at = run.kills[key]
		if at and (not bestAt or at > bestAt) then
			best, bestAt = key, at
		end
	end
	if best then
		return best
	end
	for _, key in ipairs(keys) do
		if not byKey[key] then
			return key -- trash
		end
	end
	-- only one boss anywhere lists it, and it isn't a recipe (those drop more widely than listed): it must have died
	if #keys == 1 and byKey[keys[1]] and bossesListing(id) == 1 then
		local slot
		for _, item in ipairs(D.Items(byKey[keys[1]].dungeon)) do
			if item.id == id then
				slot = item.slot
			end
		end
		if slot ~= "recipe" then
			killed(byKey[keys[1]], "its loot")
			return keys[1]
		end
	end
	-- no telling which boss: still a drop, so a wanted one is told
	return "trash"
end

-- a wanted item, once per drop: up for a roll or on a corpse you opened, else when someone gets it
local function tell(drop, link)
	if drop.told or not L.IsWanted(drop.id) then
		return
	end
	drop.told = true
	if L.WantedDropped then
		L.WantedDropped(drop, link, byKey[drop.key])
	end
end

local function dropped(id, who, sourceBoss, link, fromTrash)
	if not id or not run then
		return
	end
	-- loot chat after its loot window or roll: the same drop, so no second guess at its boss
	if not sourceBoss and not fromTrash then
		for _, drop in ipairs(run.drops) do
			if drop.id == id and not drop.who and who then
				drop.who = who
				tell(drop, link)
				notify()
				return
			end
		end
	end
	local key = bossForItem(id, sourceBoss, fromTrash)
	if not key then
		return
	end
	for _, drop in ipairs(run.drops) do
		if drop.id == id and drop.key == key and (drop.who == who or not drop.who) then
			drop.who = drop.who or who
			tell(drop, link)
			notify()
			return
		end
	end
	local drop = { id = id, key = key, who = who, t = time() }
	run.drops[#run.drops + 1] = drop
	run.last = time()
	tell(drop, link)
	notify()
end

-- a global format string ("%s receives loot: %s.") as a pattern
local function pattern(format)
	if type(format) ~= "string" then
		return nil
	end
	local p = format:gsub("([%(%)%.%[%]%*%+%-%?%^%$])", "%%%1")
	p = p:gsub("%%%d%$s", "(.-)"):gsub("%%s", "(.-)"):gsub("%%%d%$d", "(%%d+)"):gsub("%%d", "(%%d+)")
	return "^" .. p .. "$"
end

local lootPatterns, resetPattern
local function patterns()
	if lootPatterns then
		return
	end
	lootPatterns = {}
	for _, spec in ipairs({
		{ _G.LOOT_ITEM_SELF_MULTIPLE, true }, { _G.LOOT_ITEM_SELF, true },
		{ _G.LOOT_ITEM_MULTIPLE, false }, { _G.LOOT_ITEM, false },
	}) do
		local p = pattern(spec[1])
		if p then
			lootPatterns[#lootPatterns + 1] = { p, spec[2] }
		end
	end
	resetPattern = pattern(_G.INSTANCE_RESET_SUCCESS)
end

local function onLootChat(text)
	text = plain(text)
	if type(text) ~= "string" then
		return
	end
	patterns()
	for _, spec in ipairs(lootPatterns) do
		local a, b = text:match(spec[1])
		if a then
			if spec[2] then
				dropped(itemFromLink(a), UnitName("player"), nil, plain(a))
			else
				dropped(itemFromLink(b), a, nil, plain(b))
			end
			return
		end
	end
end

-- names the kill; secret mid-fight, so mostly the last of a pack, which bosses usually are
local xpPattern
local function onXPChat(text)
	text = plain(text)
	if type(text) ~= "string" then
		return
	end
	-- "X dies, you gain N experience." with rested and group tails, so not anchored at the end
	if not xpPattern then
		local xp = pattern(_G.COMBATLOG_XPGAIN_FIRSTPERSON)
		xpPattern = xp and xp:gsub("%%%.%$$", ""):gsub("%$$", "") or false
	end
	local name = xpPattern and text:match(xpPattern)
	if name and byName[name:lower()] then
		killed(byName[name:lower()], "xp in chat")
	end
end

local function onLootWindow()
	local count = GetNumLootItems and GetNumLootItems() or 0
	for slot = 1, count do
		local link = GetLootSlotLink and GetLootSlotLink(slot)
		local source = GetLootSourceInfo and npcFromGUID((GetLootSourceInfo(slot)))
		dropped(itemFromLink(link), nil, source and byNpc[source], plain(link), source ~= nil and not byNpc[source])
	end
end

-- Every creature's ID carries the number of the instance copy it's in (Creature-0-server-map-copy-npc-spawn).
-- A different number from the one this run first saw: a fresh copy, whoever reset it. FDJ's run log does
-- the same. Only works while the game lets the ID through
local function checkCopy(unit)
	local ok, guid = pcall(UnitGUID, unit)
	if not ok or guid == nil then
		return
	end
	if issecretvalue and issecretvalue(guid) then
		copyStats.hidden = copyStats.hidden + 1
		return
	end
	local kind, _, server, map, copy = strsplit("-", guid)
	if (kind ~= "Creature" and kind ~= "Vehicle") or not copy then
		return
	end
	local okI, _, _, _, _, _, _, _, instanceMap = pcall(GetInstanceInfo)
	if okI and instanceMap and tonumber(map) ~= tonumber(instanceMap) then
		return
	end
	copyStats.read = copyStats.read + 1
	copy = server .. ":" .. copy
	if not run.copy then
		run.copy = copy
	elseif run.copy ~= copy then
		startOver()
		run.copy = copy
	end
end

-- the shown boss follows your target: a living boss shows, anything else (or nothing) hands back to the
-- automatic order. Where the game hides who you targeted, our portraits' clicks say instead (R.Targeted)
local function onTarget()
	checkCopy("target")
	local npc = npcFromGUID(UnitGUID("target"))
	local boss = npc and byNpc[npc]
	if boss and plain(UnitIsDead("target")) then
		killed(boss, "dead target")
		return
	end
	if boss and not R.Killed(boss.key) then
		if run.focus ~= boss.key or run.focusWhy ~= "target" then
			run.focus, run.focusWhy = boss.key, "target"
			run.dungeon = boss.dungeon
			notify()
		end
		return
	end
	if run.focusWhy == "target" then
		run.focus, run.focusWhy = nil, nil
		notify()
	end
end

-- a portrait click that left you with a target: that boss, even where the game won't say who it is
function R.Targeted(key)
	if not R.Inside() or not byKey[key] or R.Killed(key) then
		return
	end
	run.focus, run.focusWhy = key, "target"
	run.dungeon = byKey[key].dungeon
	notify()
end

-- for the /wpl test report: can this client tell us who the target is
function R.TargetReadable()
	local guid = UnitGUID("target")
	if issecretvalue and issecretvalue(guid) then
		return false
	end
	return guid ~= nil
end

local function newRun(instanceName)
	local all, guid = store()
	run = { instance = instanceName, kills = {}, drops = {}, last = time() }
	all[guid] = run
end

-- each wing is its own instance: a run from another wing starts over. Only once Worth Preparing is sure
-- of the wing; true if the run changed
local function checkWing()
	local wing = run and sureWing()
	if not wing then
		return false
	end
	local was = (run.dungeon and contains(here, run.dungeon) and run.dungeon) or run.wing
	local changed = was ~= nil and was ~= wing
	if changed then
		newRun(run.instance)
	end
	run.wing = wing
	return changed
end

events:SetScript("OnEvent", function(_, event, ...)
	if not run then
		return
	end
	if event == "ENCOUNTER_START" then
		-- a pull says which boss, even where the target can't: show it while you fight
		local id, name = ...
		local dungeon, bossName = D.Encounter(plain(id))
		bossName = bossName or plain(name)
		local boss = type(bossName) == "string" and byName[bossName:lower()]
		-- fighting a boss this run already killed: it's a fresh copy (a reset this run didn't hear, or one by
		-- your group's leader). Unless only its loot said so: then that guess was wrong
		if boss and run.kills[boss.key] then
			if run.how and run.how[boss.key] == "its loot" then
				run.kills[boss.key], run.how[boss.key] = nil, nil
			else
				startOver()
			end
		end
		if boss and not R.Killed(boss.key) then
			run.focus, run.focusWhy = boss.key, "fight"
			run.dungeon = boss.dungeon
			notify()
		end
	elseif event == "ENCOUNTER_END" or event == "BOSS_KILL" then
		local id, name, success = ...
		if event == "ENCOUNTER_END" then
			success = plain(select(5, ...))
		else
			success = 1
		end
		if success ~= 1 and success ~= true then
			-- a wipe: back to the usual order
			if run.focusWhy == "fight" then
				run.focus, run.focusWhy = nil, nil
				notify()
			end
			return
		end
		local dungeon, bossName = D.Encounter(plain(id))
		bossName = bossName or plain(name)
		local boss = type(bossName) == "string" and byName[bossName:lower()]
		if boss and (not dungeon or boss.dungeon == dungeon or contains(here, dungeon)) then
			killed(boss, "encounter")
		end
	elseif event == "UNIT_DIED" then
		local npc = npcFromGUID((...))
		if npc and byNpc[npc] then
			killed(byNpc[npc], "died")
		end
	elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
		onXPChat((...))
	elseif event == "CHAT_MSG_LOOT" then
		onLootChat((...))
	elseif event == "START_LOOT_ROLL" then
		local rollID = plain((...))
		if rollID and GetLootRollItemLink then
			local link = GetLootRollItemLink(rollID)
			dropped(itemFromLink(link), nil, nil, plain(link))
		end
	elseif event == "LOOT_OPENED" then
		onLootWindow()
	elseif event == "PLAYER_TARGET_CHANGED" then
		onTarget()
	elseif event == "UPDATE_MOUSEOVER_UNIT" then
		checkCopy("mouseover")
	elseif event == "NAME_PLATE_UNIT_ADDED" then
		local unit = plain((...))
		if type(unit) == "string" then
			checkCopy(unit)
		end
	elseif event:find("^ZONE_CHANGED") then
		if checkWing() then
			notify()
		end
	end
end)

-- a fresh copy of the dungeon: same instance, nothing killed or dropped yet
function startOver()
	if not run then
		return
	end
	run.kills, run.drops, run.focus, run.focusWhy, run.holdUntil, run.copy, run.how = {}, {}, nil, nil, nil, nil, nil
	run.last = time()
	notify()
end
R.StartOver = startOver
-- Worth Preparing's Start over (the Mini Panel's arrow, /wprep startover) restarts every add-on's run at once
do
	local api = L.API()
	if api and api.startOver and api.RegisterStartOver then
		api.RegisterStartOver("loot", startOver)
	end
	-- WP 0.5.3: the wing can become sure with no zone event
	if api and type(api.RegisterWingChanged) == "function" then
		api.RegisterWingChanged("loot", function()
			if R.Inside() and checkWing() then
				notify()
			end
		end)
	end
end

-- "Ruins of Lordaeron has been reset." comes while you're outside (you can only reset from there), so this
-- listens all the time; system messages are rare
local resets = CreateFrame("Frame")
resets:RegisterEvent("CHAT_MSG_SYSTEM")
resets:SetScript("OnEvent", function(_, _, text)
	text = plain(text)
	if not run or type(text) ~= "string" then
		return
	end
	patterns()
	local name = resetPattern and text:match(resetPattern)
	if not name then
		return
	end
	if name == run.instance or contains(here, name) then
		startOver()
	end
	-- only whoever resets is told; pass it on to the group's Worth Preparing: Loot (an option)
	local comms = _G.WorthComms
	if L.db.shareResets and type(comms) == "table" and comms.Send and comms.InGroup and comms.InGroup() then
		pcall(comms.Send, "WPL", "R", name)
	end
end)

-- someone in the group reset a dungeon: start that run over here too
if type(_G.WorthComms) == "table" and _G.WorthComms.Register then
	_G.WorthComms.Register("WPL", function(payload, kind)
		if kind == "R" and run and type(payload) == "string" and (payload == run.instance or contains(here, payload)) then
			startOver()
		end
	end)
end

-- only listening while you're inside; events this client doesn't have are skipped
local listening = {}
local function listen(on)
	for _, event in ipairs(RUN_EVENTS) do
		if on and not listening[event] then
			listening[event] = pcall(events.RegisterEvent, events, event) or nil
		elseif not on and listening[event] then
			pcall(events.UnregisterEvent, events, event)
			listening[event] = nil
		end
	end
end

-- walking in: the same instance within the idle time of leaving carries on the run, anything else starts a new
-- one. Logging in or reloading inside keeps it: you're still in that copy
function R.OnZone()
	local api = L.API()
	if not api then
		return
	end
	local wasInside = R.Inside()
	local loggedIn = firstZone
	firstZone = false
	here = api.CurrentDungeons()
	local all, guid = store()
	run = all[guid]
	if #here > 0 then
		local ok, instanceName = pcall(GetInstanceInfo)
		instanceName = ok and instanceName or here[1]
		local away = run and time() - (run.left or run.last or 0) or 0
		local walkedIn = not wasInside and not loggedIn
		if not run or run.instance ~= instanceName or (walkedIn and away > RUN_IDLE_SECONDS) then
			newRun(instanceName)
		end
		index()
		checkWing()
		run.last, run.left = time(), nil
		listen(true)
	else
		if run and wasInside then
			run.left = time()
		end
		listen(false)
	end
	if wasInside ~= R.Inside() and L.OnInsideChanged then
		L.OnInsideChanged(R.Inside())
	end
	notify()
end

L.OnZoneChanged = R.OnZone

-- logging out or reloading inside counts as leaving, for when you next come in from outside
local leaving = CreateFrame("Frame")
leaving:RegisterEvent("PLAYER_LEAVING_WORLD")
leaving:SetScript("OnEvent", function()
	if run and R.Inside() then
		run.left = time()
	end
end)

-- for /wprep debug
function R.DebugText()
	local lines = {}
	local function add(...)
		local parts = {}
		for i = 1, select("#", ...) do
			parts[#parts + 1] = tostring((select(i, ...)))
		end
		lines[#lines + 1] = table.concat(parts, "")
	end
	add("Inside: ", tostring(R.Inside()), ", here: ", table.concat(here, " / "), ", wing: ", tostring(R.Dungeon()),
		", sure of: ", tostring(sureWing()))
	if run then
		local kills = {}
		for key in pairs(run.kills) do
			kills[#kills + 1] = (byKey[key] and byKey[key].name or key) .. " (" .. tostring(run.how and run.how[key] or "?") .. ")"
		end
		add("Run: ", tostring(run.instance), ", wing: ", tostring(run.wing), ", boss kills: ", #kills > 0 and table.concat(kills, ", ") or "none", ", drops: ", #run.drops,
			", focus: ", tostring(run.focus and byKey[run.focus] and byKey[run.focus].name), " (", tostring(run.focusWhy), ")")
	end
	local boss, why = R.Shown()
	add("Showing: ", tostring(boss and boss.name), " (", tostring(why), ")")
	add("Instance copy: ", tostring(run and run.copy), ", creature IDs read ", copyStats.read, ", hidden ", copyStats.hidden)
	if run then
		local drops = {}
		for i, drop in ipairs(run.drops) do
			if i > 15 then
				break
			end
			local name
			for _, item in ipairs(D.Items(byKey[drop.key] and byKey[drop.key].dungeon or R.Dungeon() or "")) do
				if item.id == drop.id then
					name = item.name
				end
			end
			local mine = drop.who and drop.who == UnitName("player")
			local have = mine and L.ItemCount and L.ItemCount(drop.id)
			local elsewhere = ""
			if mine and have == 0 and name and L.FindCarried then
				local found = L.FindCarried(name)
				elsewhere = #found > 0 and (" carried as: " .. table.concat(found, "; ")) or " not found by name either"
			end
			drops[#drops + 1] = drop.id .. " " .. tostring(name) .. (drop.who and ("/" .. drop.who) or "") .. (drop.told and " (told)" or "")
				.. (mine and (" [wanted " .. tostring(L.IsWanted(drop.id)) .. ", have " .. tostring(have) .. elsewhere .. "]") or "")
		end
		add("Drops seen: ", #drops > 0 and table.concat(drops, ", ") or "none")
	end
	local DR = _G.ForeverDungeonRoutes
	if type(DR) == "table" then
		local done, order = fromRoutes()
		local names = {}
		for _, b in ipairs(order or {}) do
			names[#names + 1] = b.name .. ((done and done[b.key]) and " (done)" or "")
		end
		add("Forever Dungeon Routes: key ", tostring(DR.currentKey), ", matched stops: ", #names > 0 and table.concat(names, ", ") or "none")
	else
		add("Forever Dungeon Routes: not installed")
	end
	return table.concat(lines, "\n")
end

-- the harness's way in
R.Debug = { Run = function() return run end, Here = function() return here end }
