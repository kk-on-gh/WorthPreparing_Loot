local ADDON, L = ...
L.name = ADDON

local NEEDS = "Worth Preparing 0.3 or newer"

-- the two Mini Panel pieces (Panel.lua); Worth Preparing keeps the player's order and hiding by these
L.BOSS_PIECE, L.LOOT_PIECE = "loot.boss", "loot.list"

local DEFAULTS = {
	scope = "open",
	mode = "icons",
	group = "boss",
	sort = "natural",
	sortDesc = false,
	columns = { slot = true, type = true, req = true, ilvl = false, from = true, dungeon = true },
	widths = {},
	hiddenSlots = {},
	hiddenTypes = {},
	hiddenQualities = {},
	hiddenSources = {},
	usable = "anyone",
	-- what "Usable by" does with the rest: "hide", or "fade" to keep them listed but faded
	usableRest = "hide",
	hideAboveLevel = false,
	bestArmor = false,
	otherFaction = false,
	hideDoneQuests = false,
	wantedOnly = false,
	collapsed = {},
	portraits = true,
	unwantOnLoot = true,
	questStars = true,
	notifyWanted = true,
	notifyScreen = false,
	notifySound = true,
	notifySoundKey = "reward",
	notifyChat = true,
	notifyFlash = true,
	panelWantedSize = 32,
	panelOtherSize = 22,
	clickTarget = true,
	-- a small boss portrait's click: "show" (its loot) or "target"
	tinyClick = "show",
	-- the Mini Panel's bosses row: compact (smaller, portraits above the name), and whether it counts kills
	bossCompact = false,
	bossCount = true,
	hideGone = false,
	shareResets = true,
	holdKilled = 30,
	clickMark = 0,
	clickPing = false,
	liveOnEnter = true,
	panelFilter = { other = true, armor = true, weapons = true, jewelry = true, recipes = true, rest = true, usable = false },
	-- [player GUID] = this character's current run (Run.lua)
	runs = {},
	banners = true,
	-- [player GUID] = { [itemID] = how many you had when you starred it (true: not counted yet) }
	wanted = {},
	-- [player GUID] = { [profession] = true }, saved at logout, for "Usable by" while viewing that character
	professions = {},
}

local function fill(db, defaults)
	for k, v in pairs(defaults) do
		if db[k] == nil then
			if type(v) == "table" then
				db[k] = {}
				fill(db[k], v)
			else
				db[k] = v
			end
		elseif type(v) == "table" and type(db[k]) == "table" and (k == "columns" or k == "panelFilter") then
			fill(db[k], v)
		end
	end
end

-- force: the /wpl test report, which you asked for by typing it
function L.Print(msg, force)
	local api = L.API()
	if not force and api and api.ChatAllowed and not api.ChatAllowed() then
		return
	end
	DEFAULT_CHAT_FRAME:AddMessage("|cffd9a54aWorth Preparing: Loot|r: " .. tostring(msg))
end

function L.Version()
	local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
	return get and get(ADDON, "Version") or "?"
end

-- /ping is newer than some clients
function L.CanPing()
	return _G.SLASH_PING1 ~= nil or (C_Ping ~= nil)
end

-- a crisp 1px edge around an item icon, the icon inset inside it. answers SetShown, SetVertexColor, SetDesaturated
local EDGE_SIDES = {
	{ "TOPLEFT", "TOPRIGHT", "SetHeight" },
	{ "BOTTOMLEFT", "BOTTOMRIGHT", "SetHeight" },
	{ "TOPLEFT", "BOTTOMLEFT", "SetWidth" },
	{ "TOPRIGHT", "BOTTOMRIGHT", "SetWidth" },
}
local Edge = {}
for _, method in ipairs({ "SetShown", "SetVertexColor", "SetDesaturated" }) do
	Edge[method] = function(self, ...)
		for _, line in ipairs(self.lines) do
			line[method](line, ...)
		end
	end
end

function L.IconEdge(button, tex)
	tex:ClearAllPoints()
	tex:SetPoint("TOPLEFT", 1, -1)
	tex:SetPoint("BOTTOMRIGHT", -1, 1)
	local edge = setmetatable({ lines = {} }, { __index = Edge })
	for i, side in ipairs(EDGE_SIDES) do
		local line = button:CreateTexture(nil, "OVERLAY", nil, 1)
		line:SetColorTexture(1, 1, 1)
		line:SetPoint(side[1])
		line:SetPoint(side[2])
		line[side[3]](line, 1)
		edge.lines[i] = line
	end
	return edge
end

function L.API()
	local wp = _G.WorthPreparing
	local api = type(wp) == "table" and wp.API
	return (type(api) == "table" and (api.version or 0) >= 1) and api or nil
end

-- below the button like a dropdown, not at the cursor on top of it; a context menu where the client can't
local function openBelow(owner, generator)
	local ok, menu = pcall(function()
		local manager = Menu and Menu.GetManager and Menu.GetManager()
		local mixin = owner.menuMixin or (MenuVariants and MenuVariants.GetDefaultContextMenuMixin and MenuVariants.GetDefaultContextMenuMixin())
		local anchor = (AnchorUtil and AnchorUtil.CreateAnchor) or CreateAnchor
		if not (manager and manager.OpenMenu and mixin and anchor and MenuUtil.CreateRootMenuDescription and Menu.PopulateDescription) then
			return nil
		end
		local root = MenuUtil.CreateRootMenuDescription(mixin)
		Menu.PopulateDescription(generator, owner, root)
		return manager:OpenMenu(owner, root, anchor("TOPLEFT", owner, "BOTTOMLEFT", 0, -2))
	end)
	if ok and menu then
		return menu
	end
	return L.API().UI.Skin.ContextMenu(owner, generator)
end

local function claimsClick(_, buttonName, event)
	return event == "GLOBAL_MOUSE_DOWN" and buttonName == "LeftButton"
end

-- a button's menu, toggled the way Blizzard's dropdowns do it: the button claims its own clicks
-- (HandlesGlobalMouseEvent), so the menu manager doesn't close the menu before the click reopens it
function L.ToggleMenu(owner, generator)
	if owner.HandlesGlobalMouseEvent == nil then
		owner.HandlesGlobalMouseEvent = claimsClick
	end
	if owner.wplMenu then
		owner.wplMenu = nil
		local manager = Menu and Menu.GetManager and Menu.GetManager()
		if manager and manager.CloseMenus then
			pcall(manager.CloseMenus, manager)
		end
		return
	end
	local m = openBelow(owner, generator)
	if type(m) == "table" and m.SetClosedCallback then
		owner.wplMenu = m
		m:SetClosedCallback(function()
			if owner.wplMenu == m then
				owner.wplMenu = nil
			end
		end)
	end
end

-- key: another character's GUID, nil for the one playing
function L.Wanted(key)
	local guid = key or UnitGUID("player") or "?"
	L.db.wanted[guid] = L.db.wanted[guid] or {}
	return L.db.wanted[guid]
end

-- bags, bank and what you're wearing (the game's count includes worn items)
local function itemCount(id)
	local get = (C_Item and C_Item.GetItemCount) or GetItemCount
	if not get then
		return nil
	end
	local ok, n = pcall(get, id, true)
	return ok and tonumber(n) or nil
end

-- for /wprep debug: what you carry or wear by this name, as "id link" pairs (to catch an ID that differs from the journal's)
function L.FindCarried(name)
	local found = {}
	local function check(link)
		if type(link) == "string" and link:find("[" .. name .. "]", 1, true) then
			found[#found + 1] = tostring(link:match("item:(%d+)")) .. " " .. link:gsub("|", "||")
		end
	end
	local container = C_Container
	for bag = 0, 5 do
		local okN, slots = pcall(container and container.GetContainerNumSlots or GetContainerNumSlots, bag)
		for slot = 1, (okN and tonumber(slots) or 0) do
			local okI, info = pcall(container.GetContainerItemInfo, bag, slot)
			check(okI and type(info) == "table" and info.hyperlink or nil)
		end
	end
	for slot = 1, 19 do
		local okL, link = pcall(GetInventoryItemLink, "player", slot)
		check(okL and link or nil)
	end
	return found
end

function L.ItemCount(id)
	return itemCount(id)
end

function L.IsWanted(id, key)
	return L.Wanted(key)[id] ~= nil
end

-- redraw what shows the stars: the Mini Panel and quest rewards
local function wantedChanged()
	local api = L.API()
	if api and api.RefreshGuideWindow then
		api.RefreshGuideWindow()
	end
	if L.db.questStars then
		L.ApplyQuestStars()
	end
end

-- another character's bags can't be read: its count is taken at its next bag check
function L.SetWanted(id, on, key)
	L.Wanted(key)[id] = on and (key and true or itemCount(id) or 0) or nil
	wantedChanged()
end

-- the sounds a wanted drop can play: the game's own, by SOUNDKIT name with its ID as a fallback
L.SOUNDS = {
	{ key = "sparkles", label = "Sparkles", file = 7467280 },
	{ key = "shimmer", label = "Shimmer", file = 5259954 },
	{ key = "alarm", label = "Alarm clock", kit = "ALARM_CLOCK_WARNING_3", id = 12889 },
	{ key = "bell", label = "Holding bell", file = 5902978 },
	{ key = "reward", label = "Reward", file = 4956080 },
}

-- a key from an older save that's no longer listed plays the default
function L.PlayWantedSound(key)
	local pick
	for _, sound in ipairs(L.SOUNDS) do
		if sound.key == key then
			pick = sound
		elseif not pick and sound.key == DEFAULTS.notifySoundKey then
			pick = sound
		end
	end
	if pick.file then
		pcall(PlaySoundFile, pick.file, "Master")
	else
		pcall(PlaySound, (SOUNDKIT and SOUNDKIT[pick.kit]) or pick.id, "Master")
	end
end

-- a wanted item dropped: a raid-warning style message, a sound and a chat line, each optional
function L.WantedDropped(drop, link, boss)
	local db = L.db
	if not db.notifyWanted then
		return
	end
	if not link then
		local info = L.Data.Details(drop.id)
		link = info and info.link
	end
	link = link or ("item " .. drop.id)
	local text
	if drop.who and drop.who == UnitName("player") then
		text = "Wanted drop: you got " .. link .. "!"
	elseif drop.who then
		text = "Wanted drop: " .. link .. ", " .. drop.who .. " got it"
	else
		text = "Wanted drop: " .. link .. (boss and (" from " .. boss.name) or "")
	end
	if db.notifyScreen and RaidNotice_AddMessage and RaidWarningFrame then
		pcall(RaidNotice_AddMessage, RaidWarningFrame, text, ChatTypeInfo and ChatTypeInfo.RAID_WARNING or { r = 1, g = 0.82, b = 0 })
	end
	if db.notifySound and PlaySound then
		L.PlayWantedSound(db.notifySoundKey)
	end
	if db.notifyChat then
		L.Print(text)
	end
end

-- bag counts can read low for a moment after a loading screen
local BAGS_SETTLE_SECONDS = 5
local bagsReadyAt
local checkQueued
-- for /wprep debug
local bagChecks, lastBagCheck, lastSkip = 0, nil, nil
-- [itemID] = GetTime() when unstar-on-loot took it off this character's list, this session (IsWanted's grace)
local gotAt = {}

-- a wanted item you now have more of than when you starred it: you got it
local function checkBags()
	checkQueued = false
	if not L.db.unwantOnLoot or not bagsReadyAt or GetTime() < bagsReadyAt then
		lastSkip = not L.db.unwantOnLoot and "option off" or (not bagsReadyAt and "no loading screen seen yet") or "settling after a loading screen"
		return
	end
	bagChecks, lastBagCheck, lastSkip = bagChecks + 1, GetTime(), nil
	local wanted = L.Wanted()
	local got = {}
	for id, had in pairs(wanted) do
		local n = itemCount(id)
		if n then
			if had == true then
				wanted[id] = n
			elseif n > had then
				got[#got + 1] = id
			elseif n < had then
				wanted[id] = n
			end
		end
	end
	for _, id in ipairs(got) do
		wanted[id] = nil
		gotAt[id] = GetTime()
		local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
		local ok, _, link = pcall(get, id)
		L.Print("Got " .. ((ok and link) or ("item " .. id)) .. ". Took it off your wanted list.")
	end
	if #got > 0 then
		wantedChanged()
		if L.Changed then
			L.Changed()
		end
		if L.RefreshOptions then
			L.RefreshOptions()
		end
	end
end

-- for /wprep debug: each link of the unstar-on-loot chain
function L.WantedDebugText()
	local lines = {}
	local wanted = L.Wanted()
	local count, carried = 0, {}
	for id, had in pairs(wanted) do
		count = count + 1
		local n = itemCount(id)
		if n and n > 0 then
			carried[#carried + 1] = id .. " (starred at " .. tostring(had) .. ", have " .. n .. ")"
		end
	end
	lines[#lines + 1] = "Unstar on loot: " .. tostring(L.db.unwantOnLoot) .. ", bag checks: " .. bagChecks
		.. (lastBagCheck and (", last " .. math.floor(GetTime() - lastBagCheck) .. " s ago") or ", none yet")
		.. (lastSkip and (", last skipped: " .. lastSkip) or "") .. ", bag events heard: " .. tostring(L.bagEvents or 0)
	lines[#lines + 1] = "Wanted: " .. count .. " items; carried now: " .. (#carried > 0 and table.concat(carried, ", ", 1, math.min(#carried, 12)) or "none")
		.. ", GetItemCount: " .. ((C_Item and C_Item.GetItemCount) and "C_Item" or (GetItemCount and "global" or "missing"))
	return table.concat(lines, "\n")
end

local function queueCheck(delay)
	if checkQueued then
		return
	end
	checkQueued = true
	C_Timer.After(delay or 0.5, checkBags)
end

-- for other add-ons, documented in API.md. Read-only, never errors, fine in combat
WorthPreparingLoot = WorthPreparingLoot or {}
WorthPreparingLoot.API = {
	version = 1,
	-- grace: also true if unstar-on-loot took it off within the last `grace` seconds
	IsWanted = function(itemID, grace)
		local id = tonumber(itemID)
		if not id or not L.db then
			return false
		end
		local ok, wanted = pcall(L.IsWanted, id)
		if ok and wanted then
			return true
		end
		local at, seconds = gotAt[id], tonumber(grace)
		return at ~= nil and seconds ~= nil and GetTime() - at <= seconds or false
	end,
}

function L.WantedCount()
	local n = 0
	for _ in pairs(L.Wanted()) do
		n = n + 1
	end
	return n
end

function L.ClearWanted()
	L.db.wanted[UnitGUID("player") or "?"] = {}
	wantedChanged()
end

-- the Options page and the Mini Panel's filter; everything else in DEFAULTS is the Loot tab's
local OPTION_KEYS = { "portraits", "banners", "unwantOnLoot", "questStars", "tinyClick", "bossCompact", "bossCount", "liveOnEnter", "panelFilter", "panelWantedSize", "panelOtherSize", "clickTarget", "clickMark",
	"clickPing", "hideGone", "holdKilled", "shareResets", "notifyWanted", "notifyScreen", "notifySound", "notifySoundKey", "notifyChat",
	"notifyFlash" }

-- view, filters and layout; wanted items, runs, the options and pending upgrade steps stay
function L.ResetTab()
	local db, keep = L.db, { wanted = L.db.wanted, runs = L.db.runs, guidePanel = L.db.guidePanel, professions = L.db.professions }
	for _, key in ipairs(OPTION_KEYS) do
		keep[key] = db[key]
	end
	for k in pairs(db) do
		db[k] = nil
	end
	fill(db, DEFAULTS)
	for k, v in pairs(keep) do
		db[k] = v
	end
end

function L.ResetOptions()
	local db = L.db
	for _, key in ipairs(OPTION_KEYS) do
		db[key] = nil
	end
	fill(db, DEFAULTS)
	local api = L.API()
	if api and api.SetGuidePanelShown then
		api.SetGuidePanelShown(L.BOSS_PIECE, true)
		api.SetGuidePanelShown(L.LOOT_PIECE, true)
	end
	if L.ApplyPanelSizes then
		L.ApplyPanelSizes()
	end
end

-- 0.1.2's "Show loot in the Guide Me window" is now Worth Preparing's switch for each piece
local function migrateGuidePanel(api)
	if L.db.guidePanel == nil or not (api and api.SetGuidePanelShown) then
		return
	end
	if L.db.guidePanel == false then
		api.SetGuidePanelShown(L.BOSS_PIECE, false)
		api.SetGuidePanelShown(L.LOOT_PIECE, false)
	end
	L.db.guidePanel = nil
end

function L.ResetFilters()
	local db = L.db
	db.hiddenSlots, db.hiddenTypes, db.hiddenQualities, db.hiddenSources = {}, {}, {}, {}
	db.usable, db.hideAboveLevel, db.bestArmor, db.otherFaction, db.hideDoneQuests, db.wantedOnly = "anyone", false, false, false, false, false
end

function L.FiltersActive()
	local db = L.db
	return next(db.hiddenSlots) ~= nil or next(db.hiddenTypes) ~= nil or next(db.hiddenQualities) ~= nil
		or next(db.hiddenSources) ~= nil or db.usable ~= "anyone" or db.hideAboveLevel or db.bestArmor
		or db.otherFaction or db.hideDoneQuests or db.wantedOnly
end

local events = CreateFrame("Frame")

-- off: no bag events at all
function L.ApplyUnwant()
	if L.db.unwantOnLoot then
		events:RegisterEvent("BAG_UPDATE_DELAYED")
		queueCheck()
	else
		events:UnregisterEvent("BAG_UPDATE_DELAYED")
	end
end

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
events:RegisterEvent("MODIFIER_STATE_CHANGED")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" and arg1 == ADDON then
		-- new since 0.1.2: off for saves that predate it
		if WorthPreparingLootDB and WorthPreparingLootDB.questStars == nil then
			WorthPreparingLootDB.questStars = false
		end
		local old = WorthPreparingLootDB
		-- 0.1.2's small portraits targeted while the big one did, else they showed their boss's loot
		if old and old.tinyClick == nil then
			old.tinyClick = old.clickTarget == false and "show" or "target"
		end
		-- 0.1.2's bosses row was the compact one; 0.2 test builds saved a size
		if old and old.bossCompact == nil then
			old.bossCompact = old.bossSize == nil or old.bossSize == "compact"
		end
		if old then
			old.bossSize = nil
		end
		WorthPreparingLootDB = WorthPreparingLootDB or {}
		fill(WorthPreparingLootDB, DEFAULTS)
		L.db = WorthPreparingLootDB
		if L.ApplyPanelSizes then
			L.ApplyPanelSizes()
		end
		local known = false
		for _, sound in ipairs(L.SOUNDS) do
			known = known or sound.key == L.db.notifySoundKey
		end
		if not known then
			L.db.notifySoundKey = DEFAULTS.notifySoundKey
		end
		L.ApplyUnwant()
	elseif event == "PLAYER_LOGIN" then
		L.ApplyQuestStars()
		local api = L.API()
		migrateGuidePanel(api)
		if not api then
			L.Print("needs " .. NEEDS .. ". The Loot tab is off until Worth Preparing is updated.")
		elseif not L.registered then
			L.Print("couldn't add its tab to Worth Preparing. /wprep debug shows more.")
		elseif not L.panelPieces then
			L.Print("update Worth Preparing to 0.5 or newer to see each boss and its loot inside dungeons. The Loot tab works as usual.")
		end
	elseif event == "PLAYER_ENTERING_WORLD" then
		bagsReadyAt = GetTime() + BAGS_SETTLE_SECONDS
		if L.db.unwantOnLoot then
			-- its own timer: a check already queued by a bag update would skip it, and the first
			-- check after a loading screen is when older stars get their starting count
			C_Timer.After(BAGS_SETTLE_SECONDS + 0.5, checkBags)
		end
		if L.OnZoneChanged then
			L.OnZoneChanged()
		end
	elseif event == "BAG_UPDATE_DELAYED" then
		L.bagEvents = (L.bagEvents or 0) + 1
		queueCheck()
	elseif event == "GET_ITEM_INFO_RECEIVED" then
		if L.OnItemInfo then
			L.OnItemInfo(arg1)
		end
	elseif event == "PLAYER_LOGOUT" then
		local guid = UnitGUID("player")
		local ok, known = pcall(L.Data.MyProfessions)
		if guid and ok and type(known) == "table" then
			L.db.professions[guid] = known
		end
	elseif event == "MODIFIER_STATE_CHANGED" then
		if L.OnModifier then
			L.OnModifier()
		end
	end
end)
