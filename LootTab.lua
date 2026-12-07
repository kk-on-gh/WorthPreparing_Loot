local ADDON, L = ...
local D = L.Data
local API = L.API()
if not API then
	return
end
local UI, Skin = API.UI, API.UI.Skin

-- list view: one item per row. icons view: lines of cards, every line (header, banner, cards) LINE_H tall
local ROW_H = 20
local LINE_H, CARD_H, CARD_MIN_W, CARD_GAP = 60, 52, 210, 6
local ITEM_MIN_W, COL_MIN_W = 140, 30
local CIRCLE = "Interface\\AddOns\\WorthPreparing\\Media\\Circle.png"
local PORTRAIT_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
-- the client draws a boss portrait blank until the model has loaded
local PORTRAIT_LOAD_SECONDS = 3

local COLUMNS = {
	{ key = "slot", label = "Slot", width = 86, sort = "slot" },
	{ key = "type", label = "Type", width = 84, sort = "type" },
	{ key = "req", label = "Req", width = 36, sort = "req", tip = "The level you need to use it." },
	{ key = "ilvl", label = "iLvl", width = 36, sort = "ilvl", tip = "Item level." },
	{ key = "from", label = "From", width = 150, sort = "from" },
	{ key = "dungeon", label = "Dungeon", width = 140, sort = "dungeon" },
}
local COLUMN_NAMES = {
	slot = "Slot", type = "Type", req = "Required level", ilvl = "Item level",
	from = "Where it's from", dungeon = "Dungeon (when listing several)",
}
local SCOPES = {
	{ value = "open", text = "One dungeon" },
	{ value = "level", text = "Around my level" },
	{ value = "all", text = "All dungeons" },
}
-- Worth Preparing's verdicts reach add-ons from 0.3's API.Verdict
if API.Verdict then
	table.insert(SCOPES, 3, { value = "ready", text = "Ready to run" })
end
local GROUPS = {
	{ value = "boss", text = "By boss" },
	{ value = "dungeon", text = "By dungeon" },
	{ value = "none", text = "No groups" },
}
local SORTS = {
	{ value = "natural", text = "Journal order" },
	{ value = "name", text = "Name" },
	{ value = "quality", text = "Quality" },
	{ value = "slot", text = "Slot" },
	{ value = "type", text = "Type" },
	{ value = "req", text = "Required level" },
	{ value = "ilvl", text = "Item level" },
	{ value = "from", text = "Where it's from" },
	{ value = "dungeon", text = "Dungeon" },
}
local QUALITY_NAMES = { [0] = "Poor", [1] = "Common", [2] = "Uncommon", [3] = "Rare", [4] = "Epic", [5] = "Legendary" }
local QUALITY_FALLBACK = {
	[0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 },
	[3] = { 0, 0.44, 0.87 }, [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 },
}
local DIM = { 0.6, 0.6, 0.6 }
local STAR_ON, STAR_OFF = "auctionhouse-icon-favorite", "auctionhouse-icon-favorite-off"

local SLOT_ORDER, TYPE_ORDER = {}, {}
for i, s in ipairs(D.SLOTS) do
	SLOT_ORDER[s.key] = i
end
for i, t in ipairs(D.TYPES) do
	if t.key then
		TYPE_ORDER[t.key] = i
	end
end

local pane, scopeDropdown, dungeonDropdown, search, viewButton, listButton, iconButton, liveButton
local box, scroll, child, headerBar, footer, starsNote, hint, empty, resetButton, wantedCheck, windowButton
local menuButtons, headerButtons, handles = {}, {}, {}
local rows, lines = {}, {}
local groups, flat, parents = nil, {}, {}
local view, multi, dungeonCount = {}, false, 0
local shownCount, totalCount = 0, 0
local present = { slot = {}, type = {}, quality = {}, kind = {} }
local searchText = ""
local dirty, relayout = true, true
local layout = 0
local perLineShown, builtMode
local lastDungeon, lastLevel
local hovered
local renderQueued
local warmed = {}
-- Live: this run's dungeon, its killed bosses and what dropped. On as you enter (an option), off as you leave
local live = false
local KILLED_COLOR, DROPPED_COLOR = { 1, 0.35, 0.3 }, { 0.35, 0.9, 0.45 }
-- a killed boss's loot that didn't drop: faint, grey and colorless, so what did drop stands out
local GONE_ALPHA, GONE_TEXT = 0.25, { 0.5, 0.5, 0.5 }
local FADE_ALPHA, CANT = 0.25, { 1, 0.35, 0.3 }
-- [item] = "cant" (the class can't use it) or "armor" (not its best armor): kept by "Usable by" set to fade
local faded = {}

-- the character Worth Preparing's picker is on, nil for the one playing (0.5.1's API)
local function viewed()
	local v = API.ViewingCharacter and API.ViewingCharacter()
	return type(v) == "table" and v.key and v or nil
end

local function viewKey()
	local v = viewed()
	return v and v.key
end

-- Live is the run you're in, so only for the character playing
local function liveNow()
	return live and L.Run.Inside() and not viewed()
end

-- killed this run, when Live is showing that boss's dungeon
local function killedLive(key, dungeon)
	return liveNow() and dungeon == L.Run.Dungeon() and L.Run.Killed(key)
end

local function droppedText(who)
	local known = {}
	for _, name in ipairs(who) do
		if name then
			known[#known + 1] = name
		end
	end
	return #known > 0 and ("Dropped: " .. table.concat(known, ", ")) or "Dropped"
end

local function clear(t)
	for k in pairs(t) do
		t[k] = nil
	end
end

local function icons()
	return L.db.mode == "icons"
end

local function qualityColor(q)
	local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
	if c and c.r then
		return c.r, c.g, c.b
	end
	local f = QUALITY_FALLBACK[q] or QUALITY_FALLBACK[1]
	return f[1], f[2], f[3]
end

local function className(class)
	local names = LOCALIZED_CLASS_NAMES_MALE
	return (names and names[class]) or (class:sub(1, 1) .. class:sub(2):lower())
end

local function classText(class)
	local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	return c and UI.ColorText(className(class), { c.r, c.g, c.b }) or className(class)
end

-- class, level and faction of the character viewed
local function me()
	local v = viewed()
	if v then
		return v.class, v.level or API.PlayerLevel(), v.faction
	end
	local _, class = UnitClass("player")
	return class, API.PlayerLevel(), UnitFactionGroup("player")
end

local function viewedName(v)
	local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[v.class]
	return c and UI.ColorText(v.name or "?", { c.r, c.g, c.b }) or (v.name or "?")
end

local function dungeonInfo()
	local order, levels = {}, {}
	for i, d in ipairs(API.Dungeons()) do
		order[d.name] = i
		levels[d.name] = d.levelText
	end
	return order, levels
end

local function scopeDungeons()
	local db = L.db
	if liveNow() then
		return { L.Run.Dungeon() }
	end
	if db.scope == "open" then
		local name = API.SelectedDungeon()
		return name and { name } or {}
	end
	local _, level = me()
	local list, key = {}, viewKey()
	local ready = db.scope == "ready" and API.Verdict
	for _, d in ipairs(API.Dungeons()) do
		if (ready and API.Verdict(d.name, key) == "ready") or (not ready and (db.scope == "all" or API.IsAroundLevel(d.name, level))) then
			list[#list + 1] = d.name
		end
	end
	return list
end

-- who "Usable by" filters for: class, level and professions only count for "Me" (the character viewed)
local function chosenClass()
	local db = L.db
	if db.usable == "me" then
		local class, level = me()
		local key = viewKey()
		return class, level, key and L.db.professions[key] or not key and D.MyProfessions() or nil
	elseif db.usable ~= "anyone" then
		return db.usable, nil, nil
	end
end

local function questDone(id)
	if not id or not C_QuestLog or not C_QuestLog.IsQuestFlaggedCompleted then
		return false
	end
	local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, id)
	return ok and done == true
end

local waitingForStats = false
local function matches(item, word)
	if item.search:find(word, 1, true) then
		return true
	end
	local stats = D.Stats(item.id)
	-- its stats aren't known yet: search again as item data arrives
	if not stats then
		waitingForStats = true
		return false
	end
	return stats.text:find(word, 1, true) ~= nil or D.StatAtLeast(stats, word)
end

local function matchesAll(item, words)
	for _, word in ipairs(words) do
		if type(word) == "table" then
			-- "5 spi": both words as typed, or as one ("5spi")
			if not (matches(item, word[1]) and matches(item, word[2])) and not matches(item, word[1] .. word[2]) then
				return false
			end
		elseif not matches(item, word) then
			return false
		end
	end
	return true
end

-- anyOf: the search's comma-separated parts, each a list of words that all have to match
local function passes(item, anyOf, who, level, faction)
	local db = L.db
	if db.hideGone and killedLive(item.group, item.dungeon) and not L.Run.Dropped(item.id, item.group) then
		return false
	end
	if db.hiddenSlots[item.slot] or db.hiddenTypes[item.type] or db.hiddenQualities[item.quality] or db.hiddenSources[item.kind] then
		return false
	end
	if item.kind == "quest" then
		if not db.otherFaction and faction and item.faction and item.faction ~= "Both" and item.faction ~= faction then
			return false
		end
		if db.hideDoneQuests and questDone(item.questID) then
			return false
		end
	end
	if who.class then
		local cant = not D.Usable(item, who.class, who.level, who.professions)
		if cant or (db.bestArmor and not D.IsBestArmor(item, who.class, who.level)) then
			if db.usableRest ~= "fade" then
				return false
			end
			faded[item] = cant and "cant" or "armor"
		end
	end
	if db.hideAboveLevel then
		local info = D.Details(item.id)
		if info and info.req and info.req > level then
			return false
		end
	end
	if db.wantedOnly and not L.IsWanted(item.id, viewKey()) then
		return false
	end
	if #anyOf == 0 then
		return true
	end
	for _, words in ipairs(anyOf) do
		if matchesAll(item, words) then
			return true
		end
	end
	return false
end

local function sortValue(item, key, order)
	if key == "name" then
		return item.name:lower()
	elseif key == "quality" then
		return item.quality
	elseif key == "slot" then
		return SLOT_ORDER[item.slot] or 99
	elseif key == "type" then
		return TYPE_ORDER[item.type] or 99
	elseif key == "req" or key == "ilvl" then
		local info = D.Details(item.id)
		return info and info[key] or nil
	elseif key == "from" then
		return (item.mob or item.from or ""):lower()
	elseif key == "dungeon" then
		return order[item.dungeon] or 999
	end
end

local function natural(a, b, order)
	local da, db_ = order[a.dungeon] or 999, order[b.dungeon] or 999
	if da ~= db_ then
		return da < db_
	end
	return a.order < b.order
end

local function sortItems(items, order)
	local key, desc = L.db.sort, L.db.sortDesc
	local values = {}
	if key ~= "natural" then
		for _, item in ipairs(items) do
			values[item] = sortValue(item, key, order)
		end
	end
	table.sort(items, function(a, b)
		if key ~= "natural" then
			local va, vb = values[a], values[b]
			if va ~= vb then
				if va == nil then
					return false
				elseif vb == nil then
					return true
				end
				if desc then
					return va > vb
				end
				return va < vb
			end
			return natural(a, b, order)
		end
		if desc then
			return natural(b, a, order)
		end
		return natural(a, b, order)
	end)
end

-- filtered and sorted: groups (a list of { key, label, items, ... }) or, ungrouped, flat
local function rebuild()
	local db = L.db
	for _, set in pairs(present) do
		clear(set)
	end
	local dungeons = scopeDungeons()
	dungeonCount = #dungeons
	multi = dungeonCount > 1
	local order, levels = dungeonInfo()
	local anyOf = {}
	waitingForStats = false
	for part in searchText:lower():gmatch("[^,]+") do
		local words = {}
		for word in part:gmatch("%S+") do
			local last = words[#words]
			if type(last) == "string" and last:find("^%d+$") and word:find("^%a") then
				words[#words] = { last, word }
			else
				words[#words + 1] = word
			end
		end
		if #words > 0 then
			anyOf[#anyOf + 1] = words
		end
	end
	local class, classLevel, professions = chosenClass()
	faded = {}
	local who = { class = class, level = classLevel, professions = professions }
	local _, level, faction = me()
	local items = {}
	totalCount = 0
	for _, name in ipairs(dungeons) do
		for _, item in ipairs(D.Items(name)) do
			totalCount = totalCount + 1
			present.slot[item.slot] = (present.slot[item.slot] or 0) + 1
			present.type[item.type] = (present.type[item.type] or 0) + 1
			present.quality[item.quality] = (present.quality[item.quality] or 0) + 1
			present.kind[item.kind] = (present.kind[item.kind] or 0) + 1
			if passes(item, anyOf, who, level, faction) then
				items[#items + 1] = item
			end
		end
	end
	shownCount = #items
	sortItems(items, order)

	parents = {}
	if db.group == "none" then
		groups, flat = nil, items
		return
	end
	local byKey, list = {}, {}
	for _, item in ipairs(items) do
		local key = db.group == "dungeon" and item.dungeon or item.group
		local g = byKey[key]
		if not g then
			g = { key = key, items = {}, dungeon = item.dungeon, levelText = levels[item.dungeon] }
			if db.group == "dungeon" then
				g.isDungeon = true
				g.label = item.dungeon
				g.rank = (order[item.dungeon] or 999) * 1000
			else
				g.label = item.groupLabel
				g.kind = item.kind
				g.displayID = item.groupDisplayID
				g.level = item.level
				g.icon = item.groupIcon
				g.rank = (order[item.dungeon] or 999) * 1000 + (item.groupOrder or 0)
			end
			byKey[key] = g
			list[#list + 1] = g
		end
		if item.choice then
			g.choice = true
		end
		g.items[#g.items + 1] = item
	end
	table.sort(list, function(a, b) return a.rank < b.rank end)
	-- by boss: each dungeon heads its bosses and folds like they do (same key as "By dungeon"); list view
	-- shows these only with several dungeons, icons view always (the banner)
	if db.group == "boss" then
		local byDungeon = {}
		for _, g in ipairs(list) do
			local parent = byDungeon[g.dungeon]
			if not parent then
				parent = { key = g.dungeon, isDungeon = true, label = g.dungeon, levelText = g.levelText, items = {} }
				byDungeon[g.dungeon] = parent
				parents[#parents + 1] = parent
			end
			g.parent = parent
			for _, item in ipairs(g.items) do
				parent.items[#parent.items + 1] = item
			end
		end
	end
	groups, flat = list, {}
end

-- icons view: boss headers step in under a dungeon, cards under their header; cardIndent is where cards start
local ICON_INDENT = 24
local cardIndent = 0

local function perLine()
	local width = (tonumber(child:GetWidth()) or 600) - cardIndent
	local n = math.max(1, math.floor((width + CARD_GAP) / (CARD_MIN_W + CARD_GAP)))
	return n, math.floor((width - CARD_GAP * (n - 1)) / n)
end

local function addCards(items, n)
	for i = 1, #items, n do
		local chunk = {}
		for j = i, math.min(#items, i + n - 1) do
			chunk[#chunk + 1] = items[j]
		end
		view[#view + 1] = { cards = chunk }
	end
end

-- the lines the scroll area shows, for the current view and width
local function layoutLines()
	clear(view)
	local iconView = icons()
	local showParents = #parents > 0 and (multi or iconView)
	cardIndent = groups and ICON_INDENT * (showParents and 2 or 1) or 0
	local n = iconView and perLine() or 1
	perLineShown, builtMode = n, L.db.mode
	if not groups then
		if iconView then
			addCards(flat, n)
		else
			for _, item in ipairs(flat) do
				view[#view + 1] = { item = item }
			end
		end
		return
	end
	-- depth: how far list view indents a line (dungeon, then boss, then item)
	local current
	for _, g in ipairs(groups) do
		local parent = showParents and g.parent or nil
		local depth = parent and 1 or 0
		if parent and parent ~= current then
			current = parent
			view[#view + 1] = { header = parent, collapsed = L.db.collapsed[parent.key] == true, depth = 0 }
		end
		local collapsed = L.db.collapsed[g.key] == true
		if not (parent and L.db.collapsed[parent.key]) then
			view[#view + 1] = { header = g, collapsed = collapsed, depth = depth }
		end
		if not collapsed and not (parent and L.db.collapsed[parent.key]) then
			if iconView then
				addCards(g.items, n)
			else
				for _, item in ipairs(g.items) do
					view[#view + 1] = { item = item, depth = depth + 1 }
				end
			end
		end
	end
end

local function colWidth(col)
	return L.db.widths[col.key] or col.width
end

local function visibleColumns()
	local list = {}
	for _, col in ipairs(COLUMNS) do
		if L.db.columns[col.key] and (col.key ~= "dungeon" or multi) then
			list[#list + 1] = col
		end
	end
	return list
end

-- columns hang off the right edge; the item name takes what's left. Returns each column's left edge
local function placeCells(frame, cells, name)
	local shown, edges = {}, {}
	local right = -6
	local cols = visibleColumns()
	for i = #cols, 1, -1 do
		local col = cols[i]
		local width = colWidth(col)
		local cell = cells[col.key]
		cell:ClearAllPoints()
		cell:SetPoint("RIGHT", frame, "RIGHT", right, 0)
		cell:SetWidth(width - 8)
		cell:Show()
		shown[col.key] = true
		right = right - width
		edges[col.key] = right
	end
	for key, cell in pairs(cells) do
		if not shown[key] then
			cell:Hide()
		end
	end
	name:SetPoint("RIGHT", frame, "RIGHT", right - 4, 0)
	return edges, -right
end

local function linkFor(item)
	local info = D.Details(item.id)
	if info and info.link then
		return info.link
	end
	local r, g, b = qualityColor(item.quality)
	return ("|cff%02x%02x%02x|Hitem:%d::::::::::::|h[%s]|h|r"):format(r * 255, g * 255, b * 255, item.id, item.name)
end

local function itemsText(n)
	return n == 1 and "(1 item)" or ("(" .. n .. " items)")
end

local function fromText(item)
	if item.kind == "quest" then
		return "Quest: " .. tostring(item.from) .. (item.choice and ", pick one" or "")
	elseif item.kind == "trash" then
		return item.mob or ("Any trash" .. (item.dropNote and (", " .. item.dropNote) or ""))
	elseif item.kind == "rare" then
		return tostring(item.from) .. " (rare)"
	end
	return item.from or ""
end

local function typeText(item)
	return item.typeText or (item.type ~= "none" and D.TypeLabel(item.type) or nil)
end

-- the type in red when the class "Usable by" names can't use it (the slot when it has no type)
local function slotTypeText(item)
	local slot, kind = item.slotText or D.SlotLabel(item.slot), typeText(item)
	if faded[item] == "cant" then
		if kind then
			kind = UI.ColorText(kind, CANT)
		else
			slot = UI.ColorText(slot, CANT)
		end
	end
	return kind and (slot .. ", " .. kind) or slot
end

-- faded by "Usable by", unless it's starred
local function fadedOut(item)
	return faded[item] ~= nil and not L.IsWanted(item.id, viewKey())
end

local function showTooltip(owner)
	local item = owner.item
	if not item or not GameTooltip then
		return
	end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetItemByID(item.id)
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(fromText(item) .. ", " .. item.dungeon, DIM[1], DIM[2], DIM[3], true)
	GameTooltip:Show()
	if GameTooltip_ShowCompareItem and IsModifiedClick and IsModifiedClick("COMPAREITEMS") then
		GameTooltip_ShowCompareItem(GameTooltip)
	end
	D.Details(item.id)
end

local function insertLink(link)
	if ChatEdit_InsertLink and ChatEdit_InsertLink(link) then
		return
	end
	if ChatFrame_OpenChat then
		ChatFrame_OpenChat(link)
	end
end

local function changed()
	dirty = true
	L.Render()
end

local function itemMenu(owner, item)
	Skin.ContextMenu(owner, function(_, root)
		root:CreateTitle(item.name)
		local key, v = viewKey(), viewed()
		local whose = v and (" for " .. viewedName(v)) or ""
		root:CreateButton((L.IsWanted(item.id, key) and "Don't want this" or "Want this") .. whose, function()
			L.SetWanted(item.id, not L.IsWanted(item.id, key), key)
			changed()
		end)
		root:CreateButton("Link in chat", function() insertLink(linkFor(item)) end)
		if multi then
			root:CreateButton("Show only " .. item.dungeon, function()
				L.db.scope = "open"
				API.SelectDungeon(item.dungeon)
				changed()
			end)
		end
		root:CreateButton("Open " .. item.dungeon .. " in the Dungeons tab", function()
			API.SelectDungeon(item.dungeon)
			API.ShowTab("dungeons")
		end)
	end)
end

-- shared by list rows and icon cards: frame.item is what it shows
local function itemClick(self, button)
	local item = self.item
	if not item then
		return
	end
	if button == "RightButton" then
		itemMenu(self, item)
	elseif IsModifiedClick and IsModifiedClick() and HandleModifiedItemClick then
		HandleModifiedItemClick(linkFor(item))
	end
end

local function itemEnter(self)
	hovered = self
	showTooltip(self)
end

local function itemLeave()
	hovered = nil
	if GameTooltip then
		GameTooltip:Hide()
	end
end

-- a line cut off with "...": hovering it shows the whole text; right-click still opens the item's menu
local function fullTextOnHover(owner, fs, menu)
	local hit = CreateFrame("Button", nil, owner)
	hit:SetAllPoints(fs)
	hit:RegisterForClicks("RightButtonUp")
	hit:SetScript("OnClick", menu)
	hit:SetScript("OnEnter", function(self)
		if fs:IsShown() and fs.IsTruncated and fs:IsTruncated() then
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(fs:GetText() or "", 1, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	hit:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	return hit
end

local function createStar(parent, size)
	local star = CreateFrame("Button", nil, parent)
	star:SetSize(size, size)
	star.tex = star:CreateTexture(nil, "OVERLAY")
	star.tex:SetAllPoints()
	star:SetScript("OnClick", function()
		local item = parent.item or (parent.iconButton and parent.iconButton.item)
		if item then
			local key = viewKey()
			L.SetWanted(item.id, not L.IsWanted(item.id, key), key)
			changed()
		end
	end)
	UI.AttachTooltip(star, "Want it: mark it to find again. \"Wanted only\" lists just these. Kept per character"
		.. (API.ViewingCharacter and ", for the one picked at the top right." or "."))
	return star
end

local function paintStar(star, wanted)
	star.tex:SetAtlas(wanted and STAR_ON or STAR_OFF)
	star.tex:SetAlpha(wanted and 1 or 0.4)
end

-- the item's icon: the one spot to hover and click
local function createIconButton(parent, size)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(size, size)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button.tex = button:CreateTexture(nil, "ARTWORK")
	button.tex:SetAllPoints()
	button.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	button:SetScript("OnClick", itemClick)
	button:SetScript("OnEnter", itemEnter)
	button:SetScript("OnLeave", itemLeave)
	return button
end

-- themes: Worth Remembering's skinned button with a drawn sign; the stock look keeps the stock textures
local function createToggle(parent, size)
	local toggle = CreateFrame("Frame", nil, parent)
	toggle:SetSize(size, size)
	if Skin.IsActive() then
		for _, sign in ipairs({ "+", "-" }) do
			local button = CreateFrame("Button", nil, toggle, "UIPanelButtonTemplate")
			button:SetSize(18, 16)
			button:SetPoint("CENTER")
			Skin.Button(button)
			button:SetText(sign)
			Skin.Sign(button, sign)
			button:EnableMouse(false)
			toggle[sign] = button
		end
	else
		toggle.tex = toggle:CreateTexture(nil, "ARTWORK")
		toggle.tex:SetAllPoints()
	end
	function toggle:Set(collapsed)
		if self.tex then
			self.tex:SetTexture(collapsed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
		else
			self["+"]:SetShown(collapsed)
			self["-"]:SetShown(not collapsed)
		end
	end
	return toggle
end

local function toggleGroup(key, collapsed)
	L.db.collapsed[key] = (not collapsed) or nil
	relayout = true
	L.Render()
end

-- list view ---------------------------------------------------------------

local function createRow(i)
	local row = CreateFrame("Button", nil, child)
	row:SetHeight(ROW_H)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	row.stripe = row:CreateTexture(nil, "BACKGROUND")
	row.stripe:SetAllPoints()
	Skin.Hover(row.stripe, 0.05)
	row.hover = row:CreateTexture(nil, "HIGHLIGHT")
	row.hover:SetAllPoints()
	Skin.Hover(row.hover, 0.06)

	row.toggle = createToggle(row, 16)
	row.toggle:SetPoint("LEFT", 4, 0)
	row.headerText = Skin.Text(row, "ARTWORK", "GameFontNormal")
	row.headerText:SetPoint("LEFT", row.toggle, "RIGHT", 6, 0)
	row.headerText:SetPoint("RIGHT", -6, 0)
	row.headerText:SetJustifyH("LEFT")
	row.headerText:SetWordWrap(false)
	row.accent = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.accent:SetAllPoints()
	Skin.Accent(row.accent, 0.18)
	row.underline = row:CreateTexture(nil, "BORDER")
	row.underline:SetPoint("BOTTOMLEFT", 4, 0)
	row.underline:SetPoint("BOTTOMRIGHT", -4, 0)
	row.underline:SetHeight(1)
	Skin.Line(row.underline, 0.2)

	row.star = createStar(row, 14)
	row.star:SetPoint("LEFT", 4, 0)
	row.iconButton = createIconButton(row, 18)
	row.iconButton:SetPoint("LEFT", 22, 0)
	row.icon = row.iconButton
	row.border = L.IconEdge(row.iconButton, row.iconButton.tex)
	row.name = Skin.Text(row, "ARTWORK", "GameFontHighlight")
	row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.cells = {}
	for _, col in ipairs(COLUMNS) do
		local cell = Skin.Text(row, "ARTWORK", "GameFontHighlightSmall")
		cell:SetJustifyH(col.right and "RIGHT" or "LEFT")
		cell:SetWordWrap(false)
		row.cells[col.key] = cell
	end

	local function rowMenu()
		if row.data and row.data.item then
			itemMenu(row, row.data.item)
		end
	end
	row.hits = { fullTextOnHover(row, row.name, rowMenu) }
	for _, col in ipairs(COLUMNS) do
		row.hits[#row.hits + 1] = fullTextOnHover(row, row.cells[col.key], rowMenu)
	end

	-- item rows take only the right-click menu; the tooltip and modified clicks stay on the icon
	row:SetScript("OnClick", function(self, button)
		local data = self.data
		if data and data.header then
			toggleGroup(data.header.key, data.collapsed)
		elseif data and data.item and button == "RightButton" then
			itemMenu(self, data.item)
		end
	end)
	rows[i] = row
	return row
end

local INDENT = 16
local function indentRow(row, depth)
	depth = depth or 0
	if row.depth == depth then
		return
	end
	row.depth = depth
	local x = depth * INDENT
	row.toggle:ClearAllPoints()
	row.toggle:SetPoint("LEFT", 4 + x, 0)
	row.underline:ClearAllPoints()
	row.underline:SetPoint("BOTTOMLEFT", 4 + x, 0)
	row.underline:SetPoint("BOTTOMRIGHT", -4, 0)
	row.star:ClearAllPoints()
	row.star:SetPoint("LEFT", 4 + x, 0)
	row.iconButton:ClearAllPoints()
	row.iconButton:SetPoint("LEFT", 22 + x, 0)
end

local function fillHeaderRow(row, data)
	local g = data.header
	row.item, row.iconButton.item = nil, nil
	row.layout = nil
	row:EnableMouse(true)
	row.hover:SetAlpha(1)
	for _, hit in ipairs(row.hits) do
		hit:Hide()
	end
	indentRow(row, data.depth)
	row.star:Hide()
	row.icon:Hide()
	row.name:Hide()
	for _, cell in pairs(row.cells) do
		cell:Hide()
	end
	row.stripe:Hide()
	row.toggle:Show()
	row.toggle:Set(data.collapsed)
	row.headerText:Show()
	row.underline:Show()
	row.accent:SetShown(g.isDungeon == true)
	local text = g.kind == "rare" and (g.label .. " (rare)") or g.label
	local level = g.isDungeon and g.levelText or (not g.isDungeon and g.level)
	local tail = (level and ("- Level " .. level .. " ") or "") .. itemsText(#g.items)
	text = text .. " " .. UI.ColorText(tail, DIM)
	if multi and not g.isDungeon and not g.parent then
		text = text .. "  " .. UI.ColorText(g.dungeon, DIM)
	end
	if not g.isDungeon and killedLive(g.key, g.dungeon) then
		text = text .. "  " .. UI.ColorText("Killed", KILLED_COLOR)
	end
	row.headerText:SetText(text)
end

local function fillItemRow(row, data, index)
	local item = data.item
	row.item, row.iconButton.item = item, item
	row:EnableMouse(true)
	row.hover:SetAlpha(0)
	for _, hit in ipairs(row.hits) do
		hit:Show()
	end
	indentRow(row, data.depth)
	row.toggle:Hide()
	row.headerText:Hide()
	row.underline:Hide()
	row.accent:Hide()
	row.stripe:SetShown(index % 2 == 0)
	row.star:Show()
	row.icon:Show()
	row.name:Show()
	if row.layout ~= layout then
		placeCells(row, row.cells, row.name)
		row.layout = layout
	end
	paintStar(row.star, L.IsWanted(item.id, viewKey()))
	row.iconButton.tex:SetTexture(D.Icon(item.id))
	local r, g, b = qualityColor(item.quality)
	row.border:SetShown(item.quality >= 2)
	row.border:SetVertexColor(r, g, b)
	row.name:SetText(item.name)
	row.name:SetTextColor(r, g, b)
	local info = D.Details(item.id)
	local cells = row.cells
	local kind, cant = typeText(item), faded[item] == "cant"
	cells.slot:SetText(item.slotText or D.SlotLabel(item.slot))
	cells.slot:SetTextColor(1, 1, 1)
	cells.type:SetText(kind or "")
	cells.type:SetTextColor(1, 1, 1)
	if cant then
		local cell = kind and cells.type or cells.slot
		cell:SetTextColor(CANT[1], CANT[2], CANT[3])
	end
	local req = info and info.req
	cells.req:SetText(req and req > 1 and tostring(req) or "")
	if req and req > select(2, me()) then
		cells.req:SetTextColor(1, 0.35, 0.3)
	else
		cells.req:SetTextColor(1, 1, 1)
	end
	cells.ilvl:SetText(info and info.ilvl and tostring(info.ilvl) or "")
	cells.from:SetText(fromText(item))
	cells.dungeon:SetText(item.dungeon)
	-- a killed boss: what dropped says so, the rest fades
	local dimmed = false
	if killedLive(item.group, item.dungeon) then
		local who = L.Run.Dropped(item.id, item.group)
		if who then
			cells.from:SetText(UI.ColorText(droppedText(who), DROPPED_COLOR))
		else
			dimmed = true
		end
	end
	local fade = not dimmed and fadedOut(item)
	row:SetAlpha(dimmed and GONE_ALPHA or fade and FADE_ALPHA or 1)
	row.iconButton.tex:SetDesaturated(dimmed or fade)
	row.border:SetDesaturated(dimmed or fade)
	if dimmed or fade then
		row.name:SetTextColor(GONE_TEXT[1], GONE_TEXT[2], GONE_TEXT[3])
	end
end

-- icons view --------------------------------------------------------------

-- crop art to fill w x h, centered (a little above center vertically, where the scene usually is)
local function fitArt(tex, crop, aspect, w, h)
	local l, r, t, b = crop[1] or 0, crop[2] or 1, crop[3] or 0, crop[4] or 1
	if not (w and h and w > 0 and h > 0 and aspect) then
		tex:SetTexCoord(l, r, t, b)
		return
	end
	local regionAspect = ((r - l) * aspect) / (b - t)
	local target = w / h
	if regionAspect > target then
		local across = (b - t) * target / aspect
		l = l + ((r - l) - across) / 2
		r = l + across
	else
		local down = (r - l) * aspect / target
		t = t + ((b - t) - down) * 0.4
		b = t + down
	end
	tex:SetTexCoord(l, r, t, b)
end

local function setPortrait(hdr, g)
	local id = L.db.portraits and g.displayID or nil
	if id and SetPortraitTextureFromCreatureDisplayID then
		if hdr.portraitID ~= id then
			hdr.portraitID = id
			hdr.portrait:SetTexCoord(0, 1, 0, 1)
			pcall(SetPortraitTextureFromCreatureDisplayID, hdr.portrait, id)
			if not warmed[id] then
				warmed[id] = true
				C_Timer.After(PORTRAIT_LOAD_SECONDS, function()
					if hdr.portraitID == id and hdr:IsVisible() then
						pcall(SetPortraitTextureFromCreatureDisplayID, hdr.portrait, id)
					end
				end)
			end
		end
		return
	end
	hdr.portraitID = nil
	hdr.portrait:SetTexture(g.icon or 134400)
	hdr.portrait:SetTexCoord(0.07, 0.93, 0.07, 0.93)
end

local function createCard(line, j)
	local skinned = Skin.IsActive()
	local card = CreateFrame("Frame", nil, line, not skinned and "BackdropTemplate" or nil)
	card:SetHeight(CARD_H)
	if skinned then
		local bg = card:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		Skin.Hover(bg, 0.06)
	else
		-- Default: a dark panel with a faint gold edge, like Worth Preparing's own boxes
		card:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
		card:SetBackdropColor(0.08, 0.06, 0.03, 0.75)
		card:SetBackdropBorderColor(1, 0.82, 0, 0.22)
	end

	-- right-click anywhere on the card for the menu; the tooltip stays on the icon
	card.hit = CreateFrame("Button", nil, card)
	card.hit:SetAllPoints()
	card.hit:SetFrameLevel(card:GetFrameLevel())
	card.hit:RegisterForClicks("RightButtonUp")
	card.hit:SetScript("OnClick", function()
		if card.item then
			itemMenu(card, card.item)
		end
	end)

	card.iconButton = createIconButton(card, 40)
	card.iconButton:SetPoint("LEFT", 6, 0)
	card.icon = card.iconButton
	card.border = L.IconEdge(card.iconButton, card.iconButton.tex)
	card.star = createStar(card, 18)
	card.star:SetPoint("TOPRIGHT", -4, -4)

	card.name = Skin.Text(card, "ARTWORK", "GameFontHighlight")
	card.name:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 8, -1)
	card.name:SetPoint("RIGHT", -24, 0)
	card.name:SetJustifyH("LEFT")
	card.name:SetJustifyV("TOP")
	card.name:SetWordWrap(true)
	card.name:SetMaxLines(2)
	card.sub = Skin.Text(card, "ARTWORK", "GameFontHighlightSmall")
	card.sub:SetPoint("BOTTOMLEFT", card.icon, "BOTTOMRIGHT", 8, 0)
	card.sub:SetPoint("RIGHT", -6, 0)
	card.sub:SetJustifyH("LEFT")
	card.sub:SetWordWrap(false)
	card.sub:SetTextColor(DIM[1], DIM[2], DIM[3])
	local function cardMenu()
		if card.item then
			itemMenu(card, card.item)
		end
	end
	fullTextOnHover(card, card.name, cardMenu)
	fullTextOnHover(card, card.sub, cardMenu)

	line.cards[j] = card
	return card
end

local function fillCard(card, item)
	card.item, card.iconButton.item = item, item
	card.iconButton.tex:SetTexture(D.Icon(item.id))
	local r, g, b = qualityColor(item.quality)
	card.border:SetShown(item.quality >= 2)
	card.border:SetVertexColor(r, g, b)
	paintStar(card.star, L.IsWanted(item.id, viewKey()))
	card.name:SetText(item.name)
	card.name:SetTextColor(r, g, b)
	local sub = slotTypeText(item)
	local info = D.Details(item.id)
	if info and info.req and info.req > 1 then
		local need = "Level " .. info.req
		sub = sub .. "  " .. (info.req > select(2, me()) and UI.ColorText(need, { 1, 0.35, 0.3 }) or need)
	end
	if item.kind == "trash" and (item.mob or item.dropNote) then
		sub = sub .. "  " .. (item.mob and ("from " .. item.mob) or item.dropNote)
	end
	local dimmed = false
	if killedLive(item.group, item.dungeon) then
		local who = L.Run.Dropped(item.id, item.group)
		if who then
			sub = UI.ColorText(droppedText(who), DROPPED_COLOR)
		else
			dimmed = true
		end
	end
	card.sub:SetText(sub)
	local fade = not dimmed and fadedOut(item)
	card:SetAlpha(dimmed and GONE_ALPHA or fade and FADE_ALPHA or 1)
	card.iconButton.tex:SetDesaturated(dimmed or fade)
	card.border:SetDesaturated(dimmed or fade)
	if dimmed or fade then
		card.name:SetTextColor(GONE_TEXT[1], GONE_TEXT[2], GONE_TEXT[3])
	end
end

local function createLine(i)
	local line = CreateFrame("Frame", nil, child)
	line:SetHeight(LINE_H)
	line.cards = {}

	-- a boss (or trash, rares, a quest): portrait, name, what's under it
	local hdr = CreateFrame("Button", nil, line)
	hdr:SetAllPoints()
	local hover = hdr:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	Skin.Hover(hover, 0.04)
	hdr.ring = hdr:CreateTexture(nil, "BACKGROUND")
	hdr.ring:SetSize(52, 52)
	hdr.ring:SetPoint("LEFT", 4, 0)
	hdr.ring:SetTexture(CIRCLE)
	hdr.well = hdr:CreateTexture(nil, "BORDER")
	hdr.well:SetSize(48, 48)
	hdr.well:SetPoint("CENTER", hdr.ring)
	hdr.well:SetTexture(CIRCLE)
	hdr.well:SetVertexColor(0.05, 0.05, 0.05, 1)
	hdr.portrait = hdr:CreateTexture(nil, "ARTWORK")
	hdr.portrait:SetSize(46, 46)
	hdr.portrait:SetPoint("CENTER", hdr.ring)
	if hdr.CreateMaskTexture then
		local mask = hdr:CreateMaskTexture()
		mask:SetAllPoints(hdr.portrait)
		mask:SetTexture(PORTRAIT_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		hdr.portrait:AddMaskTexture(mask)
	end
	hdr.cross = hdr:CreateTexture(nil, "OVERLAY")
	hdr.cross:SetSize(32, 32)
	hdr.cross:SetPoint("CENTER", hdr.ring)
	hdr.cross:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
	hdr.cross:Hide()
	hdr.name = Skin.Text(hdr, "ARTWORK", "GameFontNormalLarge")
	hdr.name:SetPoint("BOTTOMLEFT", hdr.ring, "RIGHT", 10, 1)
	hdr.name:SetPoint("RIGHT", -30, 0)
	hdr.name:SetJustifyH("LEFT")
	hdr.name:SetWordWrap(false)
	hdr.sub = Skin.Text(hdr, "ARTWORK", "GameFontHighlightSmall")
	hdr.sub:SetPoint("TOPLEFT", hdr.ring, "RIGHT", 10, -3)
	hdr.sub:SetPoint("RIGHT", -30, 0)
	hdr.sub:SetJustifyH("LEFT")
	hdr.sub:SetWordWrap(false)
	hdr.sub:SetTextColor(DIM[1], DIM[2], DIM[3])
	hdr.toggle = createToggle(hdr, 19)
	hdr.toggle:SetPoint("RIGHT", -8, 0)
	local underline = hdr:CreateTexture(nil, "BORDER")
	underline:SetPoint("BOTTOMLEFT", 62, 2)
	underline:SetPoint("BOTTOMRIGHT", -4, 2)
	underline:SetHeight(1)
	Skin.Line(underline, 0.2)
	hdr:SetScript("OnClick", function()
		local data = line.data
		if data and data.header then
			toggleGroup(data.header.key, data.collapsed)
		end
	end)
	line.hdr = hdr

	-- a dungeon: its loading screen art as a banner
	local banner = CreateFrame("Button", nil, line)
	banner:SetPoint("TOPLEFT", 0, -2)
	banner:SetPoint("BOTTOMRIGHT", 0, 2)
	banner.fill = banner:CreateTexture(nil, "BACKGROUND")
	banner.fill:SetAllPoints()
	Skin.Accent(banner.fill, 0.18)
	banner.art = banner:CreateTexture(nil, "BORDER")
	banner.art:SetAllPoints()
	banner.shade = banner:CreateTexture(nil, "ARTWORK", nil, -1)
	banner.shade:SetAllPoints()
	banner.shade:SetColorTexture(0, 0, 0, 0.45)
	banner.name = Skin.Text(banner, "ARTWORK", "GameFontNormalLarge")
	banner.name:SetPoint("BOTTOMLEFT", banner, "LEFT", 14, 1)
	banner.name:SetTextColor(1, 1, 1)
	banner.sub = Skin.Text(banner, "ARTWORK", "GameFontHighlightSmall")
	banner.sub:SetPoint("TOPLEFT", banner, "LEFT", 14, -3)
	banner.toggle = createToggle(banner, 19)
	banner.toggle:SetPoint("RIGHT", -8, 0)
	banner:SetScript("OnClick", function()
		local data = line.data
		if data and data.header then
			toggleGroup(data.header.key, data.collapsed)
		end
	end)
	line.banner = banner

	lines[i] = line
	return line
end

local function hideCards(line, from)
	for j = from, #line.cards do
		line.cards[j]:Hide()
		line.cards[j].item, line.cards[j].iconButton.item = nil, nil
	end
end

local function fillBanner(line, name, levelText, data)
	local banner = line.banner
	line.hdr:Hide()
	hideCards(line, 1)
	banner:Show()
	local art, crop, aspect
	if L.db.banners then
		art, crop, aspect = API.DungeonArt(name)
	end
	if art then
		banner.art:SetTexture(art)
		fitArt(banner.art, crop or {}, aspect, tonumber(line:GetWidth()) or 600, LINE_H - 4)
	end
	banner.art:SetShown(art ~= nil)
	banner.shade:SetShown(art ~= nil)
	local count = data and data.header and (" " .. UI.ColorText(itemsText(#data.header.items), DIM)) or ""
	banner.name:SetText(name .. count)
	banner.sub:SetText(levelText and ("Level " .. levelText) or "")
	banner.toggle:SetShown(data ~= nil)
	if data then
		banner.toggle:Set(data.collapsed)
	end
end

local function fillHeaderLine(line, data)
	local g = data.header
	if g.isDungeon then
		fillBanner(line, g.label, g.levelText, data)
		return
	end
	local hdr = line.hdr
	line.banner:Hide()
	hideCards(line, 1)
	local x = (data.depth or 0) * ICON_INDENT
	if hdr.indent ~= x then
		hdr.indent = x
		hdr:ClearAllPoints()
		hdr:SetPoint("TOPLEFT", x, 0)
		hdr:SetPoint("BOTTOMRIGHT")
	end
	hdr:Show()
	hdr.ring:SetVertexColor(Skin.AccentColor())
	setPortrait(hdr, g)
	local killed = killedLive(g.key, g.dungeon)
	hdr.cross:SetShown(killed)
	hdr.portrait:SetDesaturated(killed)
	hdr.name:SetText(g.label)
	local bits = { #g.items == 1 and "1 item" or (#g.items .. " items") }
	if g.level then
		table.insert(bits, 1, "Level " .. g.level)
	end
	if killed then
		table.insert(bits, 1, UI.ColorText("Killed", KILLED_COLOR))
	end
	if g.kind == "rare" then
		bits[#bits + 1] = "rare spawn"
	elseif g.choice then
		bits[#bits + 1] = "pick one"
	end
	hdr.sub:SetText(table.concat(bits, ", "))
	hdr.toggle:Set(data.collapsed)
end

local function fillCardLine(line, data)
	line.hdr:Hide()
	line.banner:Hide()
	local _, width = perLine()
	local top = -(LINE_H - CARD_H) / 2
	for j, item in ipairs(data.cards) do
		local card = line.cards[j] or createCard(line, j)
		card:ClearAllPoints()
		card:SetPoint("TOPLEFT", line, "TOPLEFT", cardIndent + (j - 1) * (width + CARD_GAP), top)
		card:SetWidth(width)
		fillCard(card, item)
		card:Show()
	end
	hideCards(line, #data.cards + 1)
end

-- header, resize handles, controls -------------------------------------

local function sortArrow(button, key)
	local on = L.db.sort == key
	button.arrow:SetShown(on)
	if on and not Skin.SortArrow(button.arrow, L.db.sortDesc) then
		button.arrow:SetTexture("Interface\\Buttons\\UI-SortArrow")
		if L.db.sortDesc then
			button.arrow:SetTexCoord(0, 0.5625, 1, 0)
		else
			button.arrow:SetTexCoord(0, 0.5625, 0, 1)
		end
	end
end

local itemRoom = 0

local function placeHeaders()
	local edges, used = placeCells(headerBar, headerButtons.cells, headerButtons.item)
	itemRoom = (tonumber(headerBar:GetWidth()) or 600) - used - 48 - ITEM_MIN_W
	for _, col in ipairs(COLUMNS) do
		local handle = handles[col.key]
		local edge = edges[col.key]
		handle:SetShown(edge ~= nil)
		if edge then
			handle:ClearAllPoints()
			handle:SetPoint("CENTER", headerBar, "RIGHT", edge + 2, 0)
		end
	end
	sortArrow(headerButtons.item, "name")
	for _, col in ipairs(COLUMNS) do
		sortArrow(headerButtons.cells[col.key], col.sort)
	end
end

-- Worth Remembering's handle, on the line between two columns: dragging moves just that line,
-- trading width between its neighbors (with the item name when it's the first column)
local function createHandle(col)
	local handle = CreateFrame("Button", nil, headerBar)
	handle:SetSize(8, 18)
	handle:SetFrameLevel(headerBar:GetFrameLevel() + 5)
	local line = handle:CreateTexture(nil, "ARTWORK")
	line:SetPoint("TOP")
	line:SetPoint("BOTTOM")
	line:SetWidth(1)
	Skin.Line(line, 0.3)
	local glow = handle:CreateTexture(nil, "ARTWORK")
	glow:SetAllPoints()
	Skin.Accent(glow, 0.6)
	glow:Hide()
	handle:SetScript("OnEnter", function() glow:Show() end)
	handle:SetScript("OnLeave", function() glow:Hide() end)
	handle:SetScript("OnMouseDown", function(self)
		local cols = visibleColumns()
		local prev
		for i, c in ipairs(cols) do
			if c == col then
				prev = cols[i - 1]
			end
		end
		local scale = self:GetEffectiveScale()
		local startX = GetCursorPosition() / scale
		local startWidth, startPrev = colWidth(col), prev and colWidth(prev)
		-- how far right (+) the line may go: this column can't shrink past its minimum; left: the neighbor can't
		local maxRight = startWidth - COL_MIN_W
		local maxLeft = prev and (startPrev - COL_MIN_W) or math.max(0, itemRoom)
		self:SetScript("OnUpdate", function()
			local dx = math.floor(GetCursorPosition() / scale - startX + 0.5)
			dx = math.max(-maxLeft, math.min(maxRight, dx))
			if startWidth - dx ~= colWidth(col) then
				L.db.widths[col.key] = startWidth - dx
				if prev then
					L.db.widths[prev.key] = startPrev + dx
				end
				layout = layout + 1
				placeHeaders()
				L.Render()
			end
		end)
	end)
	handle:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
	UI.AttachHookTooltip(handle, "Drag to resize.")
	handles[col.key] = handle
end

local function hiddenCount(hidden)
	local n = 0
	for _ in pairs(hidden) do
		n = n + 1
	end
	return n
end

local function sizeToText(button)
	local fs = button:GetFontString()
	local w = fs and tonumber(fs:GetStringWidth()) or 50
	button:SetWidth(math.max(56, w + 22))
end

local function setSelected(button, selected)
	Skin.SetTabSelected(button, selected)
	if not Skin.IsActive() then
		if selected then
			button:LockHighlight()
		else
			button:UnlockHighlight()
		end
	end
end

-- Worth Saying's Rehearse look: pulsing and bright when on, greyed when off
local function paintLive(on)
	UI.SetPulsing(liveButton, on)
	if Skin.IsActive() then
		liveButton:SetNormalFontObject(on and Skin.AccentFont(GameFontNormal) or Skin.Font(GameFontDisable))
		return
	end
	for _, region in ipairs({ liveButton:GetRegions() }) do
		if region:GetObjectType() == "Texture" then
			region:SetDesaturated(not on)
		end
	end
	liveButton:SetNormalFontObject(Skin.Font(on and GameFontNormal or GameFontDisable))
end

local function updateControls()
	local db = L.db
	local labels = {
		slot = { "Slot", db.hiddenSlots },
		type = { "Type", db.hiddenTypes },
		quality = { "Quality", db.hiddenQualities },
		source = { "From", db.hiddenSources },
	}
	for key, spec in pairs(labels) do
		local n = hiddenCount(spec[2])
		menuButtons[key]:SetText(spec[1] .. (n > 0 and (" (" .. n .. " off)") or ""))
		sizeToText(menuButtons[key])
	end
	local v = viewed()
	local usable = db.usable == "anyone" and "Anyone" or db.usable == "me" and (v and viewedName(v) or "Me") or className(db.usable)
	menuButtons.usable:SetText("Usable by: " .. usable .. ((db.usable ~= "anyone" and db.usableRest == "fade") and " (fade)" or ""))
	sizeToText(menuButtons.usable)
	wantedCheck:SetChecked(db.wantedOnly)
	resetButton:SetShown(L.FiltersActive())
	windowButton:SetShown(L.LootWindowClosed ~= nil and L.LootWindowClosed())
	windowButton:ClearAllPoints()
	if resetButton:IsShown() then
		windowButton:SetPoint("RIGHT", resetButton, "LEFT", -6, 0)
	else
		windowButton:SetPoint("TOPRIGHT", 0, -30)
	end
	-- inside: the Live switch first; on, it stands in for the dungeon pickers
	local inside = L.Run.Inside() and not v
	liveButton:SetShown(inside)
	paintLive(liveNow())
	scopeDropdown:SetPoint("TOPLEFT", inside and 62 or 0, -2)
	scopeDropdown:SetShown(not liveNow())
	dungeonDropdown:SetShown(not liveNow() and db.scope == "open")
	search:ClearAllPoints()
	if liveNow() then
		search:SetPoint("LEFT", liveButton, "RIGHT", 6, 0)
	else
		search:SetPoint("LEFT", db.scope == "open" and dungeonDropdown or scopeDropdown, "RIGHT", 6, 0)
	end
	search:SetPoint("RIGHT", listButton, "LEFT", -6, 0)
	dungeonDropdown:Refresh()
	scopeDropdown:Refresh()
	setSelected(listButton, not icons())
	setSelected(iconButton, icons())
end

local function updateFooter()
	local v = viewed()
	local where
	if liveNow() then
		local down, total = L.Run.KilledCount()
		where = L.Run.Dungeon() .. " (live: " .. down .. " of " .. total .. " bosses down)"
	elseif L.db.scope == "open" then
		where = dungeonCount > 0 and API.SelectedDungeon() or nil
	elseif L.db.scope == "level" then
		where = dungeonCount .. " dungeon" .. (dungeonCount == 1 and "" or "s") .. " around " .. (v and (viewedName(v) .. "'s") or "your") .. " level"
	elseif L.db.scope == "ready" then
		where = dungeonCount > 0 and (dungeonCount .. " dungeon" .. (dungeonCount == 1 and "" or "s")
			.. (v and (" " .. viewedName(v) .. " is") or " you're") .. " ready to run") or nil
	else
		where = "all " .. dungeonCount .. " dungeons"
	end
	if not where then
		footer:SetText("")
	else
		local text = shownCount == totalCount and (totalCount .. " items") or ("Showing " .. shownCount .. " of " .. totalCount .. " items")
		footer:SetText(text .. " in " .. where .. (v and "." or ""))
	end
	starsNote:SetText(v and ("Stars here are " .. viewedName(v) .. "'s.") or "")
	starsNote:SetShown(v ~= nil)
	local bad = UI.COLORS and UI.COLORS.bad or { 1, 0.35, 0.3 }
	starsNote:SetTextColor(bad[1], bad[2], bad[3])
	if v and not starsNote.pulse:IsPlaying() then
		starsNote.pulse:Play()
	elseif not v then
		starsNote.pulse:Stop()
		starsNote:SetAlpha(1)
	end
	-- the hint gives way when both don't fit
	local width = tonumber(pane:GetWidth()) or 0
	local used = footer:GetStringWidth() + (v and (starsNote:GetStringWidth() + 4) or 0)
	hint:SetShown(width <= 0 or used + hint:GetStringWidth() + 16 <= width)
end

local function updateEmpty()
	local message
	if not D.Available() then
		message = "ForeverDungeonJournal isn't loaded."
	elseif L.db.scope == "open" and dungeonCount == 0 then
		message = "Pick a dungeon above, or open one in the Dungeons tab."
	elseif L.db.scope == "ready" and dungeonCount == 0 and not liveNow() then
		local v = viewed()
		message = (v and (viewedName(v) .. " isn't") or "You're not") .. " ready for any dungeon yet. The Dungeons tab shows what each one still needs."
	elseif totalCount == 0 then
		message = "DungeonJournal lists no loot here."
	elseif shownCount == 0 then
		message = L.FiltersActive() and "Nothing matches. Reset filters to see everything." or "Nothing matches that search."
	end
	empty:SetText(message or "")
	empty:SetShown(message ~= nil)
end

local function placeBox()
	box:ClearAllPoints()
	box:SetPoint("TOPLEFT", 0, icons() and -60 or -80)
	box:SetPoint("BOTTOMRIGHT", 0, 20)
	headerBar:SetShown(not icons())
end

function L.Render()
	if not pane or not pane:IsVisible() then
		return
	end
	if dirty then
		rebuild()
		dirty, relayout = false, true
		layout = layout + 1
		placeHeaders()
	end
	local iconView = icons()
	if builtMode ~= L.db.mode or (iconView and perLine() ~= perLineShown) then
		relayout = true
	end
	if relayout then
		layoutLines()
		relayout = false
	end
	local lineH = iconView and LINE_H or ROW_H
	local pool, other, create = rows, lines, createRow
	if iconView then
		pool, other, create = lines, rows, createLine
	end
	for _, frame in ipairs(other) do
		frame:Hide()
		frame.data, frame.item = nil, nil
	end
	child:SetHeight(math.max(1, #view * lineH))
	local offset = scroll:GetVerticalScroll() or 0
	local height = tonumber(scroll:GetHeight()) or 0
	local first = math.floor(offset / lineH) + 1
	local count = height > 0 and (math.ceil(height / lineH) + 1) or 40
	for i = 1, count do
		local frame = pool[i] or create(i)
		local index = first + i - 1
		local data = view[index]
		frame.data = data
		if data then
			frame:ClearAllPoints()
			frame:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -(index - 1) * lineH)
			frame:SetPoint("RIGHT", child, "RIGHT", 0, 0)
			if iconView then
				if data.cards then
					fillCardLine(frame, data)
				else
					fillHeaderLine(frame, data)
				end
			elseif data.header then
				fillHeaderRow(frame, data)
			else
				fillItemRow(frame, data, index)
			end
			frame:Show()
		else
			frame:Hide()
			frame.item = nil
		end
	end
	for i = count + 1, #pool do
		pool[i]:Hide()
		pool[i].data, pool[i].item = nil, nil
	end
	if hovered and hovered:IsVisible() and hovered.item then
		showTooltip(hovered)
	end
	updateControls()
	updateFooter()
	updateEmpty()
end

local function queueRender(rebuildToo)
	if rebuildToo then
		dirty = true
	end
	if renderQueued then
		return
	end
	renderQueued = true
	C_Timer.After(0.3, function()
		renderQueued = false
		L.Render()
	end)
end

function L.OnItemInfo()
	if not pane or not pane:IsVisible() then
		return
	end
	local db = L.db
	queueRender(waitingForStats or db.sort == "req" or db.sort == "ilvl" or db.hideAboveLevel)
end

function L.OnModifier()
	if hovered and hovered:IsVisible() and hovered.item then
		showTooltip(hovered)
	end
end

-- menus --------------------------------------------------------------------

-- checkboxes over one "hidden" set; shift-click shows only that one
local function filterMenu(owner, title, entries, hidden, counts)
	L.ToggleMenu(owner, function(_, root)
		root:CreateTitle(title)
		root:CreateButton("Show all", function()
			clear(hidden)
			changed()
		end)
		root:CreateButton("Hide all", function()
			for _, e in ipairs(entries) do
				if e.key ~= nil then
					hidden[e.key] = true
				end
			end
			changed()
		end)
		local pendingTitle
		for _, e in ipairs(entries) do
			if e.title then
				pendingTitle = e.title
			elseif counts[e.key] or hidden[e.key] then
				if pendingTitle then
					root:CreateTitle(pendingTitle)
					pendingTitle = nil
				end
				local label = e.label .. "  " .. UI.ColorText(tostring(counts[e.key] or 0), DIM)
				root:CreateCheckbox(label, function() return not hidden[e.key] end, function()
					if IsShiftKeyDown and IsShiftKeyDown() then
						for _, other in ipairs(entries) do
							if other.key ~= nil then
								hidden[other.key] = true
							end
						end
						hidden[e.key] = nil
					else
						hidden[e.key] = (not hidden[e.key]) or nil
					end
					changed()
				end)
			end
		end
	end)
end

local function qualityEntries()
	local list = {}
	for q = 0, 5 do
		local r, g, b = qualityColor(q)
		list[#list + 1] = { key = q, label = UI.ColorText(QUALITY_NAMES[q], { r, g, b }) }
	end
	return list
end

-- stays open while you change several things; picking Anyone or someone reopens it, since that adds or drops a section
local function usableMenu(owner)
	local db = L.db
	local stay = MenuResponse and MenuResponse.Refresh
	L.ToggleMenu(owner, function(_, root)
		root:CreateTitle("Usable by")
		local function radio(label, value)
			root:CreateRadio(label, function() return db.usable == value end, function()
				local reshaped = (db.usable == "anyone") ~= (value == "anyone")
				db.usable = value
				changed()
				if reshaped and stay then
					C_Timer.After(0, function()
						usableMenu(owner)
					end)
					return MenuResponse.CloseAll
				end
				return stay
			end)
		end
		radio("Anyone", "anyone")
		local class, level = me()
		local v = viewed()
		radio((v and viewedName(v) or "Me") .. " (" .. classText(class or "WARRIOR") .. ", " .. level .. ")", "me")
		root:CreateTitle("A class")
		for _, c in ipairs(D.CLASSES) do
			radio(classText(c), c)
		end
		if db.usable ~= "anyone" then
			root:CreateTitle("Items they can't use")
			for _, r in ipairs({ { "Hide them", "hide" }, { "Fade them", "fade" } }) do
				root:CreateRadio(r[1], function() return db.usableRest == r[2] end, function()
					db.usableRest = r[2]
					changed()
					return stay
				end)
			end
		end
		root:CreateDivider()
		root:CreateCheckbox("Only their best armor type", function() return db.bestArmor end, function()
			db.bestArmor = not db.bestArmor
			changed()
			return stay
		end)
		root:CreateCheckbox("Hide items above my level", function() return db.hideAboveLevel end, function()
			db.hideAboveLevel = not db.hideAboveLevel
			changed()
			return stay
		end)
	end)
end

local function sourceMenu(owner)
	local db = L.db
	L.ToggleMenu(owner, function(_, root)
		root:CreateTitle("From")
		for _, s in ipairs(D.SOURCES) do
			local label = s.label .. "  " .. UI.ColorText(tostring(present.kind[s.key] or 0), DIM)
			root:CreateCheckbox(label, function() return not db.hiddenSources[s.key] end, function()
				db.hiddenSources[s.key] = (not db.hiddenSources[s.key]) or nil
				changed()
			end)
		end
		root:CreateDivider()
		root:CreateCheckbox("Quests for the other faction", function() return db.otherFaction end, function()
			db.otherFaction = not db.otherFaction
			changed()
		end)
		root:CreateCheckbox("Hide rewards from quests you've done", function() return db.hideDoneQuests end, function()
			db.hideDoneQuests = not db.hideDoneQuests
			changed()
		end)
	end)
end

local function viewMenu(owner)
	local db = L.db
	L.ToggleMenu(owner, function(_, root)
		root:CreateTitle("Group")
		for _, g in ipairs(GROUPS) do
			root:CreateRadio(g.text, function() return db.group == g.value end, function()
				db.group = g.value
				changed()
			end)
		end
		root:CreateButton("Expand all groups", function()
			clear(db.collapsed)
			changed()
		end)
		root:CreateButton("Collapse all groups", function()
			for _, g in ipairs(groups or {}) do
				db.collapsed[g.key] = true
			end
			for _, g in ipairs(parents) do
				db.collapsed[g.key] = true
			end
			changed()
		end)
		root:CreateDivider()
		root:CreateTitle("Columns (list view)")
		for _, col in ipairs(COLUMNS) do
			root:CreateCheckbox(COLUMN_NAMES[col.key], function() return db.columns[col.key] end, function()
				db.columns[col.key] = not db.columns[col.key]
				changed()
			end)
		end
		root:CreateButton("Reset column widths", function()
			clear(db.widths)
			changed()
		end)
		root:CreateDivider()
		root:CreateTitle("Sort")
		for _, s in ipairs(SORTS) do
			root:CreateRadio(s.text, function() return db.sort == s.value end, function()
				db.sort = s.value
				changed()
			end)
		end
		root:CreateCheckbox("Reverse", function() return db.sortDesc end, function()
			db.sortDesc = not db.sortDesc
			changed()
		end)
	end)
end

local function clickSort(key)
	local db = L.db
	if db.sort ~= key then
		db.sort, db.sortDesc = key, false
	elseif not db.sortDesc then
		db.sortDesc = true
	else
		db.sort, db.sortDesc = "natural", false
	end
	changed()
end

local function headerButton(text, key, tip, right)
	local button = CreateFrame("Button", nil, headerBar)
	button:SetHeight(18)
	button.label = Skin.Text(button, "ARTWORK", "GameFontNormalSmall")
	button.label:SetText(text)
	button.label:SetJustifyH(right and "RIGHT" or "LEFT")
	button.label:SetAllPoints()
	Skin.Section(button.label)
	button.arrow = button:CreateTexture(nil, "ARTWORK")
	button.arrow:SetSize(9, 7)
	if right then
		button.arrow:SetPoint("RIGHT", button, "LEFT", -2, 0)
	else
		button.arrow:SetPoint("LEFT", button.label, "LEFT", button.label:GetStringWidth() + 4, 0)
	end
	button.arrow:Hide()
	button:SetScript("OnClick", function() clickSort(key) end)
	UI.AttachTooltip(button, (tip and (tip .. "\n\n") or "") .. "Click to sort, again to reverse, a third time for journal order.")
	return button
end

local function setMode(mode)
	L.db.mode = mode
	relayout = true
	placeBox()
	scroll:SetVerticalScroll(0)
	L.Render()
end

local function build(content)
	pane = CreateFrame("Frame", nil, content)
	pane:SetPoint("TOPLEFT", 12, -4)
	pane:SetPoint("BOTTOMRIGHT", -12, 0)

	scopeDropdown = UI.CreateDropdown(pane, SCOPES, function(v) return L.db.scope == v end, function(v)
		L.db.scope = v
		changed()
	end, 140, 22)
	scopeDropdown:SetPoint("TOPLEFT", 0, -2)
	liveButton = UI.CreateButton(pane, "Live", 56, 22, function()
		live = not live
		scroll:SetVerticalScroll(0)
		changed()
	end, "This run: the dungeon you're in, which bosses are down and what they dropped. Your filters still apply. "
		.. "It pulses while it's on.\n\nTurn it off to browse as usual.")
	liveButton:SetPoint("TOPLEFT", 0, -2)
	liveButton:Hide()
	UI.AttachHookTooltip(scopeDropdown, "Which dungeons' loot to list. \"One dungeon\" follows the one open in the Dungeons tab."
		.. (API.Verdict and " \"Ready to run\": the dungeons Worth Preparing says you're ready to go in." or ""))

	dungeonDropdown = UI.CreateDropdown(pane, function()
		local options = {}
		for _, d in ipairs(API.Dungeons()) do
			options[#options + 1] = { value = d.name, text = d.name .. "  " .. UI.ColorText(tostring(d.levelText or ""), DIM) }
		end
		if #options == 0 then
			options[1] = { value = "", text = "No dungeons" }
		end
		return options
	end, function(v) return v == API.SelectedDungeon() end, function(v)
		if v ~= "" then
			API.SelectDungeon(v)
			changed()
		end
	end, 210, 22, 420)
	dungeonDropdown:SetPoint("LEFT", scopeDropdown, "RIGHT", 4, 0)
	UI.AttachHookTooltip(dungeonDropdown, "Changing it here changes the Dungeons tab too.")

	viewButton = UI.CreateButton(pane, "View", 64, 22, function(self) viewMenu(self) end, "Group, columns and sort order.")
	viewButton:SetPoint("TOPRIGHT", 0, -2)
	iconButton = UI.CreateButton(pane, "Icons", 56, 22, function() setMode("icons") end, "Big icons, boss portraits and dungeon art.", "ButtonTab")
	iconButton:SetPoint("RIGHT", viewButton, "LEFT", -6, 0)
	listButton = UI.CreateButton(pane, "List", 56, 22, function() setMode("list") end, "A table to sort, with columns you can resize.", "ButtonTab")
	listButton:SetPoint("RIGHT", iconButton, "LEFT", -1, 0)

	search = UI.CreateSearchBox(pane, "Search items, bosses, slots, types or stats", function(text)
		searchText = text
		changed()
	end)
	search:SetHeight(22)
	UI.AttachHookTooltip(search, "Item names, bosses, mobs, slots, types and stats. Every word has to match: \"leather hands\", \"neck spirit\", \"cobrahn\". A comma means or: \"5 int, 5 agi\".\n\nA number before or after a stat means at least that much: \"5 spi\", \"spirit5\", \"15 heal\". Short names work too: sp, ap, mp5 and hp5 (mana and health per 5 seconds). Spell power counts for healing and spell damage.\n\nStats show up as the game loads each item, so a search across many dungeons can take a moment to fill in.\n\nEscape or the x clears it.")

	local filters = {
		{ key = "slot", text = "Slot", open = function(self) filterMenu(self, "Slot", D.SLOTS, L.db.hiddenSlots, present.slot) end },
		{ key = "type", text = "Type", open = function(self) filterMenu(self, "Type", D.TYPES, L.db.hiddenTypes, present.type) end },
		{ key = "quality", text = "Quality", open = function(self) filterMenu(self, "Quality", qualityEntries(), L.db.hiddenQualities, present.quality) end },
		{ key = "source", text = "From", open = sourceMenu },
		{ key = "usable", text = "Usable by", open = usableMenu },
	}
	local tips = {
		slot = "Which slots to list. Shift-click one to list only that.",
		type = "Armor, weapon and recipe types. Shift-click one to list only that.",
		quality = "Shift-click one to list only that.",
		source = "Bosses, rares, trash and quest rewards.",
		usable = "Only what a class can learn to use. \"Me\" also counts your level (mail and plate at 40) and only lists recipes for professions you have."
			.. " Pick \"Fade them\" in this menu to keep the rest listed but faded, with what they can't use in red."
			.. (API.ViewingCharacter and " While you view another character, \"Me\" is them." or ""),
	}
	local prev
	for _, f in ipairs(filters) do
		local button = UI.CreateButton(pane, f.text, 70, 22, function(self) f.open(self) end, tips[f.key])
		if prev then
			button:SetPoint("LEFT", prev, "RIGHT", 4, 0)
		else
			button:SetPoint("TOPLEFT", 0, -30)
		end
		menuButtons[f.key] = button
		prev = button
	end

	-- Default draws a plain checkbox at this size; the other themes draw their own switch
	wantedCheck = UI.CreateSmallCheckbox(pane, Skin.Theme() == "default" and 20 or 16, L.db.wantedOnly, function(on)
		L.db.wantedOnly = on
		changed()
	end)
	wantedCheck:SetPoint("LEFT", prev, "RIGHT", 10, 0)
	local wantedLabel = UI.CreateLabel(pane, "Wanted only", "GameFontHighlightSmall")
	wantedLabel:SetPoint("LEFT", wantedCheck, "RIGHT", 4, 0)
	UI.AttachHookTooltip(wantedCheck, "Only items you've starred. Stars are kept per character.")

	resetButton = UI.CreateButton(pane, "Reset filters", 96, 22, function()
		L.ResetFilters()
		changed()
	end, "Show everything again. Keeps your search, groups, columns and sort.")
	resetButton:SetPoint("TOPRIGHT", 0, -30)

	windowButton = UI.CreateButton(pane, "Show Mini Panel", 120, 22, function()
		API.ShowGuideWindow()
		L.Render()
	end, "Brings back the Mini Panel with this dungeon's bosses and loot. You closed it for this visit.")
	windowButton:Hide()

	box = CreateFrame("Frame", nil, pane, "BackdropTemplate")
	UI.ApplyPanelBackdrop(box, 0.4)

	headerBar = CreateFrame("Frame", nil, pane)
	headerBar:SetHeight(18)
	headerBar:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 4, 2)
	headerBar:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", -26, 2)
	headerButtons.item = headerButton("Item", "name", nil, false)
	headerButtons.item:SetPoint("LEFT", headerBar, "LEFT", 44, 0)
	headerButtons.cells = {}
	for _, col in ipairs(COLUMNS) do
		headerButtons.cells[col.key] = headerButton(col.label, col.sort, col.tip, col.right)
		createHandle(col)
	end
	headerBar:SetScript("OnSizeChanged", function()
		layout = layout + 1
		placeHeaders()
	end)

	scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 4, -4)
	scroll:SetPoint("BOTTOMRIGHT", -26, 4)
	UI.SetGentleScroll(scroll)
	Skin.ScrollBar(scroll)
	child = CreateFrame("Frame", nil, scroll)
	child:SetSize(1, 1)
	scroll:SetScrollChild(child)
	scroll:SetScript("OnSizeChanged", function(_, width)
		child:SetWidth(width)
		L.Render()
	end)
	scroll:HookScript("OnVerticalScroll", function() L.Render() end)
	placeBox()

	empty = UI.CreateLabel(box, "", "GameFontDisableSmall")
	empty:SetPoint("TOP", 0, -24)
	empty:Hide()

	footer = UI.CreateLabel(pane, "", "GameFontDisableSmall")
	footer:SetPoint("BOTTOMLEFT", 2, 4)
	-- whose stars: pulses like Worth Preparing's "Viewing" label
	starsNote = UI.CreateLabel(pane, "", "GameFontNormalSmall")
	starsNote:SetPoint("LEFT", footer, "RIGHT", 4, 0)
	local pulse = starsNote:CreateAnimationGroup()
	pulse:SetLooping("BOUNCE")
	local fade = pulse:CreateAnimation("Alpha")
	fade:SetFromAlpha(1)
	fade:SetToAlpha(0.25)
	fade:SetDuration(1)
	fade:SetSmoothing("IN_OUT")
	starsNote.pulse = pulse
	starsNote:Hide()
	hint = UI.CreateLabel(pane, "Hover an icon for its tooltip. Shift-click it to link, Ctrl-click to try on, right-click for more", "GameFontDisableSmall")
	hint:SetPoint("BOTTOMRIGHT", -2, 4)

	pane:SetScript("OnShow", function() L.Render() end)

	if API.RegisterTourTarget then
		API.RegisterTourTarget("loot.list", box)
		API.RegisterTourTarget("loot.filters", { menuButtons.slot, menuButtons.usable })
		API.RegisterTourTarget("loot.usable", menuButtons.usable)
		API.RegisterTourTarget("loot.view", { listButton, viewButton })
		API.RegisterTourTarget("loot.scope", scopeDropdown)
		API.RegisterTourTarget("loot.search", search)
		API.RegisterTourTarget("loot.wanted", { wantedCheck, wantedLabel })
		-- the first star on screen, in either view
		API.RegisterTourTarget("loot.star", function()
			for _, row in ipairs(rows) do
				if row:IsVisible() and row.item and row.star:IsVisible() then
					return row.star
				end
			end
			for _, line in ipairs(lines) do
				for _, card in ipairs(line.cards or {}) do
					if card:IsVisible() and card.item then
						return card.star
					end
				end
			end
		end)
	end
end

local lastReady, lastKey
local function refresh()
	if not pane then
		return
	end
	local db = L.db
	local selected, level, key = API.SelectedDungeon(), select(2, me()), viewKey()
	if (db.scope == "open" and selected ~= lastDungeon) or level ~= lastLevel or key ~= lastKey then
		dirty = true
	end
	lastDungeon, lastLevel, lastKey = selected, level, key
	-- verdicts change with the quest log, not just the level
	if db.scope == "ready" and not liveNow() then
		local names = table.concat(scopeDungeons(), "|")
		if names ~= lastReady then
			dirty = true
		end
		lastReady = names
	end
	L.Render()
end

L.Changed = changed

-- entering turns Live on (an option), leaving turns it off
function L.OnInsideChanged(inside)
	live = inside and L.db.liveOnEnter or false
	dirty = true
end

function L.RunChanged()
	if pane then
		queueRender(true)
	end
	API.RefreshGuideWindow()
end
L.SetMode = setMode
L.Debug = {
	Stats = function() return shownCount, totalCount, #view, dungeonCount end,
	View = function() return view end,
	Handles = handles,
	Rows = rows,
	CardIndent = function() return cardIndent end,
	Lines = lines,
	Search = function() return search end,
	ItemRoom = function() return itemRoom end,
	Faded = function() return faded end,
}

L.registered = API.RegisterTab({
	id = "loot",
	label = "Loot",
	addon = ADDON,
	version = L.Version(),
	build = build,
	refresh = refresh,
	perCharacter = true,
	debug = function()
		local v = viewed()
		return (v and ("Viewing: " .. tostring(v.name) .. " " .. tostring(v.key) .. ", level " .. tostring(v.level) .. ", "
			.. (L.db.professions[v.key] and "professions saved" or "no professions saved") .. "\n") or "")
			.. "Live: " .. tostring(liveNow()) .. " (switch " .. tostring(live) .. ")\n" .. L.Run.DebugText() .. "\n" .. L.WantedDebugText()
	end,
})
