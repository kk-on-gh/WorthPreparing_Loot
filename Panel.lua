local ADDON, L = ...
local D = L.Data
local API = L.API()
if not API then
	return
end
-- an older Worth Preparing lends its window to one add-on piece only
if not (API.guideKinds and API.guideKinds.strip and API.SetGuidePanelShown) then
	return
end
local UI, Skin = API.UI, API.UI.Skin

-- Inside a dungeon, two Mini Panel pieces: the bosses (who's shown, and why), normal or compact, and what that
-- boss drops.
-- Each stands alone: the player can hide any of them or put anything between them.
local GAP = 4
local CIRCLE = "Interface\\AddOns\\WorthPreparing\\Media\\Circle.png"
local PORTRAIT_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local READY = "Interface\\RaidFrame\\ReadyCheck-Ready"
local CROSS = "Interface\\RaidFrame\\ReadyCheck-NotReady"
local MARK_ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local DIM = { 0.6, 0.6, 0.6 }
local TINY_GAP = 3
-- the bosses row's two sizes (db.bossCompact). compact: small portraits above the name; normal: under it.
-- head: the big portrait; text: the name and why lines. The small portraits wrap, and the row grows to fit
local SIZES = {
	compact = { head = 44, tiny = 16, cross = 26, text = 28 },
	normal = { head = 58, tiny = 22, cross = 34, text = 36 },
}
-- Worth Preparing's tallest strip
local MAX_STRIP_H = 120
local LIST_HEAD_H = 18
local keepInRange
local WHY = {
	target = "Targeted",
	fight = "Fighting it",
	killed = "Just killed",
	picked = "Picked",
	route = "Next on your route",
	journal = "Next in the journal",
}
local CATEGORY = {
	head = "armor", shoulder = "armor", chest = "armor", wrist = "armor", hands = "armor", waist = "armor",
	legs = "armor", feet = "armor", offhand = "armor",
	neck = "jewelry", finger = "jewelry", trinket = "jewelry", back = "jewelry",
	onehand = "weapons", twohand = "weapons", ranged = "weapons", relic = "weapons",
	recipe = "recipes",
}
local CATEGORIES = {
	{ key = "armor", label = "Armor" },
	{ key = "weapons", label = "Weapons" },
	{ key = "jewelry", label = "Jewelry and cloaks" },
	{ key = "recipes", label = "Recipes" },
	{ key = "rest", label = "Everything else" },
}

-- the live pieces; previews (Worth Preparing's Options) are views of their own, without secure frames
local bossViews = {
	compact = { live = true, tinies = {}, size = "compact" },
	normal = { live = true, tinies = {}, size = "normal" },
}
local listView = { live = true, icons = {} }
local previews = {}
-- the arranger's previews of the two pieces, for the tour
local previewHolders = {}

local function qualityColor(q)
	local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
	if c and c.r then
		return c.r, c.g, c.b
	end
	return 1, 1, 1
end

local function droppedLine(who)
	local known = {}
	for _, name in ipairs(who or {}) do
		if name then
			known[#known + 1] = name
		end
	end
	return #known > 0 and ("Dropped: " .. table.concat(known, ", ") .. " got it") or "Dropped"
end

local function hideTooltip()
	if GameTooltip then
		GameTooltip:Hide()
	end
end

-- Forever hides some values (a target's name in an instance) from addons; those read as nil
local function plain(v)
	if issecretvalue and issecretvalue(v) then
		return nil, true
	end
	return v
end

-- the boss's own face (Blizzard's renderer), else its journal icon. A face drawn before its model loads
-- comes out blank, so each texture asks again once, a few seconds later
local function paintFace(tex, boss)
	if L.db.portraits and boss.displayID and SetPortraitTextureFromCreatureDisplayID then
		if tex.faceID ~= boss.displayID then
			tex.faceID = boss.displayID
			tex:SetTexCoord(0, 1, 0, 1)
			pcall(SetPortraitTextureFromCreatureDisplayID, tex, boss.displayID)
			local id = boss.displayID
			C_Timer.After(3, function()
				if tex.faceID == id then
					pcall(SetPortraitTextureFromCreatureDisplayID, tex, id)
				end
			end)
		end
		return
	end
	tex.faceID = nil
	tex:SetTexture(boss.icon or 134400)
	tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
end

local function roundFace(parent, size, inset)
	local ring = parent:CreateTexture(nil, "BACKGROUND")
	ring:SetSize(size, size)
	ring:SetTexture(CIRCLE)
	local well = parent:CreateTexture(nil, "BORDER")
	well:SetSize(size - inset + 1, size - inset + 1)
	well:SetPoint("CENTER", ring)
	well:SetTexture(CIRCLE)
	well:SetVertexColor(0.05, 0.05, 0.05, 1)
	local face = parent:CreateTexture(nil, "ARTWORK")
	face:SetSize(size - inset, size - inset)
	face:SetPoint("CENTER", ring)
	if parent.CreateMaskTexture then
		local mask = parent:CreateMaskTexture()
		mask:SetAllPoints(face)
		mask:SetTexture(PORTRAIT_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		face:AddMaskTexture(mask)
	end
	return ring, face
end

-- Bosses ---------------------------------------------------------------------------------------------------

-- the macro behind a portrait: clear the target (so nothing else gets marked or pinged if the boss isn't
-- in sight), target the boss by each name it goes by, then mark and ping it. Addons can't mark from their own
-- code here, so the marker is part of the macro; /tm takes it off again if the boss already has it.
local function macroFor(boss)
	if not boss then
		return nil
	end
	local lines, seen = { "/cleartarget" }, {}
	for _, name in ipairs({ boss.name, unpack(boss.aliases) }) do
		if not seen[name] and #lines < 4 then
			seen[name] = true
			lines[#lines + 1] = "/targetexact " .. name
		end
	end
	local mark = L.db.clickMark or 0
	if mark > 0 then
		lines[#lines + 1] = "/tm [@target,exists] " .. mark
	end
	if L.db.clickPing and L.CanPing() then
		lines[#lines + 1] = "/ping [@target,exists] attack"
	end
	return table.concat(lines, "\n")
end

-- after a portrait click: if it found the boss (you have a target now), show that boss
local function targetedByClick(boss)
	if not boss then
		return
	end
	C_Timer.After(0.1, function()
		if plain(UnitExists("target")) then
			L.Run.Targeted(boss.key)
		end
	end)
end

local function clickActs(down)
	local onDown = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") or false
	return (down and true or false) == onDown, onDown
end

-- /wpl test: say what the big portrait's click did
local function reportTest(view, mouse, down, onDown)
	local mark = L.db.clickMark or 0
	C_Timer.After(0.3, function()
		local exists = plain(UnitExists("target"))
		local name, hidden = plain(UnitName("target"))
		local target
		if not exists then
			target = "none (" .. L.testTarget .. " not in sight?)"
		elseif hidden then
			target = "set (the game hides its name in here)"
		else
			target = tostring(name) .. ((name == L.testTarget) and "" or (", not " .. L.testTarget))
		end
		local index, indexHidden = plain(GetRaidTargetIndex("target"))
		L.Print("Test: target " .. target
			.. ", marker " .. (indexHidden and "hidden" or (index and ("|T" .. MARK_ICON .. index .. ":0|t") or "none"))
			.. (mark > 0 and (" (asked for |T" .. MARK_ICON .. mark .. ":0|t)") or " (none asked for)")
			.. ", ping " .. ((L.db.clickTarget and L.db.clickPing and L.CanPing()) and "sent, look for it on the mob" or "off") .. ".")
		L.Print("Test: can Worth Preparing: Loot tell who you targeted in here? "
			.. (L.Run.TargetReadable() and "yes, so targeting a boss any way switches the panel"
				or "no, the game hides it, so only clicks on these portraits switch the panel"), true)
		local secure = view.secure
		L.Print("Test details: " .. tostring(mouse) .. " " .. (down and "press" or "release") .. ", acts on "
			.. (onDown and "press" or "release") .. ", type " .. tostring(secure:GetAttribute("type1"))
			.. ", macro: " .. (tostring(secure:GetAttribute("macrotext1")):gsub("\n", " / ")), true)
	end)
end

-- secure: targeting is protected. Set up and changed only out of combat; mid-fight it keeps the boss it had
local function updateSecure(view, boss)
	if InCombatLockdown() then
		view.secureWaiting = true
		return
	end
	if not view.secure then
		local button = CreateFrame("Button", nil, view.head, "SecureActionButtonTemplate")
		-- protected frames can only anchor to frames, not textures
		button:SetAllPoints(view.face)
		button:RegisterForClicks("AnyUp", "AnyDown")
		button:SetScript("PostClick", function(_, mouse, down)
			-- registered for press and release; the action only runs on the one "cast on key down" picks
			local acts, onDown = clickActs(down)
			if not acts then
				return
			end
			targetedByClick(view.secureBoss)
			if L.testTarget then
				reportTest(view, mouse, down, onDown)
			end
		end)
		button:SetScript("OnEnter", function(self)
			-- the boss the click targets: mid-fight that can still be the one shown before the pull
			local target = view.secureBoss
			if not (GameTooltip and target and L.db.clickTarget) then
				return
			end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(target.name)
			local mark = L.db.clickMark or 0
			local also = {}
			if mark > 0 then
				also[#also + 1] = "mark it |T" .. MARK_ICON .. mark .. ":0|t (again takes it off)"
			end
			if L.db.clickPing and L.CanPing() then
				also[#also + 1] = "ping it"
			end
			GameTooltip:AddLine("Click to target it" .. (#also > 0 and (", " .. table.concat(also, " and ")) or "") .. ".", 1, 1, 1, true)
			if view.boss and view.boss.key ~= target.key then
				GameTooltip:AddLine("Until this fight ends it still targets " .. target.name .. ", not " .. view.boss.name .. ".",
					1, 0.82, 0, true)
			end
			GameTooltip:Show()
		end)
		button:SetScript("OnLeave", hideTooltip)
		view.secure = button
	end
	view.secureWaiting = false
	local macro = L.db.clickTarget and macroFor(boss) or nil
	if macro ~= view.secureMacro then
		view.secure:SetAttribute("type1", macro and "macro" or nil)
		view.secure:SetAttribute("macrotext1", macro)
		view.secureMacro = macro
	end
	view.secureBoss = boss
end

-- live, secure like the big portrait. A click either targets that boss (and marks and pings it, per the
-- options; the panel follows your target) or just shows its loot (db.tinyClick)
local function createTiny(view, i)
	local size = SIZES[view.size].tiny
	local button = CreateFrame("Button", nil, view.strip, view.live and "SecureActionButtonTemplate" or nil)
	button:SetSize(size, size)
	button.ring, button.face = roundFace(button, size, 3)
	button.ring:SetAllPoints()
	button.cross = button:CreateTexture(nil, "OVERLAY")
	button.cross:SetSize(size, size)
	button.cross:SetPoint("CENTER")
	button.cross:SetTexture(CROSS)
	view.tinies[i] = button
	if not view.live then
		button:EnableMouse(false)
		return button
	end
	button:RegisterForClicks("AnyUp", "AnyDown")
	button:SetScript("PostClick", function(self, _, down)
		if not (self.boss and clickActs(down)) then
			return
		end
		if L.db.tinyClick == "target" then
			targetedByClick(self.boss)
		else
			L.Run.Pick(self.boss.key)
		end
	end)
	local glow = button:CreateTexture(nil, "HIGHLIGHT")
	glow:SetAllPoints()
	glow:SetTexture(CIRCLE)
	glow:SetVertexColor(1, 1, 1, 0.3)
	button:SetScript("OnEnter", function(self)
		local boss = self.boss
		if not (boss and GameTooltip) then
			return
		end
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:AddLine(boss.name .. (boss.kind == "rare" and " (rare)" or ""))
		if L.Run.Killed(boss.key) then
			GameTooltip:AddLine("Killed", 1, 0.35, 0.3)
		end
		GameTooltip:AddLine(L.db.tinyClick == "target" and "Click to target it." or "Click to see its loot.", DIM[1], DIM[2], DIM[3])
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", hideTooltip)
	return button
end

-- the big portrait at the left, the arrows at the right. Compact: the small portraits along the top, name and
-- why under them. Normal: name and why at the top, bigger small portraits along the foot
local function buildBossRow(view, holder)
	view.holder = holder
	local dims = SIZES[view.size]
	local normal = view.size == "normal"
	local head = CreateFrame("Frame", nil, holder)
	head:SetPoint("TOPLEFT")
	head:SetPoint("TOPRIGHT")
	head:SetHeight(dims.head)
	view.head = head
	view.face = CreateFrame("Frame", nil, head)
	view.face:SetSize(dims.head, dims.head)
	view.face:SetPoint("TOPLEFT", 0, 0)
	view.ring, view.portrait = roundFace(head, dims.head, 5)
	view.ring:SetAllPoints(view.face)
	view.cross = head:CreateTexture(nil, "OVERLAY")
	view.cross:SetSize(dims.cross, dims.cross)
	view.cross:SetPoint("CENTER", view.ring)
	view.cross:SetTexture(CROSS)

	local step = view.live and function(direction) L.Run.Step(direction) end or function() end
	view.nextBoss = UI.CreateButton(head, ">", 22, 18, function() step(1) end, "The next boss.")
	view.nextBoss:SetPoint(normal and "TOPRIGHT" or "BOTTOMRIGHT", 0, 0)
	view.prevBoss = UI.CreateButton(head, "<", 22, 18, function() step(-1) end, "The boss before.")
	view.prevBoss:SetPoint("RIGHT", view.nextBoss, "LEFT", -2, 0)

	view.strip = CreateFrame("Frame", nil, head)
	view.strip:SetPoint("TOPLEFT", view.face, "TOPRIGHT", 8, normal and -dims.text or 0)
	view.strip:SetPoint("RIGHT", 0, 0)
	view.strip:SetHeight(dims.tiny)
	view.more = UI.CreateLabel(view.strip, "", "GameFontHighlightSmall")
	view.more:SetTextColor(DIM[1], DIM[2], DIM[3])
	view.name = UI.CreateLabel(head, "", normal and "GameFontNormalLarge" or "GameFontNormal")
	view.name:SetWordWrap(false)
	view.sub = UI.CreateLabel(head, "", "GameFontHighlightSmall")
	view.sub:SetWordWrap(false)
	view.sub:SetTextColor(DIM[1], DIM[2], DIM[3])
	if normal then
		view.name:SetPoint("TOPLEFT", view.face, "TOPRIGHT", 8, -2)
		view.sub:SetPoint("TOPLEFT", view.name, "BOTTOMLEFT", 0, -2)
	else
		view.sub:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", dims.head + 8, 1)
		view.name:SetPoint("BOTTOMLEFT", view.sub, "TOPLEFT", 0, 2)
	end
end

-- with "Show its loot" the small portraits do the arrows' job; they stay for "Target it", and for bosses past "+N"
local function placeArrows(view)
	local arrows = L.db.tinyClick == "target" or view.overflow or false
	if view.arrows == arrows then
		return
	end
	view.arrows = arrows
	view.prevBoss:SetShown(arrows)
	view.nextBoss:SetShown(arrows)
	local right, point, x = view.prevBoss, "LEFT", -4
	if not arrows then
		right, point, x = view.head, "RIGHT", 0
	end
	for _, fs in ipairs({ view.name, view.sub }) do
		fs:SetPoint("RIGHT", right, point, x, 0)
	end
end

-- small portraits per line in a row `width` wide, and how many lines fit under Worth Preparing's tallest strip
local function across(size, width)
	local dims = SIZES[size]
	return math.max(1, math.floor((width - dims.head - 8 + TINY_GAP) / (dims.tiny + TINY_GAP)))
end

local function maxLines(size)
	local dims = SIZES[size]
	return math.max(1, math.floor((MAX_STRIP_H - dims.text + TINY_GAP) / (dims.tiny + TINY_GAP)))
end

-- what the row has to hold: { count, width }, measured by the live row inside a dungeon, else the arranger's
local need
local function liveOwns()
	return L.testTarget ~= nil or L.Run.Inside()
end

local function linesFor(size)
	if not need then
		return 1
	end
	return math.min(maxLines(size), math.max(1, math.ceil(need.count / across(size, need.width))))
end

local function bossHeight(size)
	local dims = SIZES[size]
	return math.max(dims.head, dims.text + linesFor(size) * (dims.tiny + TINY_GAP) - TINY_GAP)
end

local function measure(view, count, width)
	if (view.live or false) ~= liveOwns() or width <= 0 or (need and need.count == count and need.width == width) then
		return
	end
	need = { count = count, width = width }
	L.ApplyPanelSizes()
end

-- the one shown wears the accent, rares silver, the rest a dim ring; killed ones greyed under a red X.
-- They wrap onto as many lines as the row can hold; past that, the last spot says how many more.
-- Live, which boss sits where (and its macro) only changes out of combat; mid-fight just the marks update
local function fillStrip(view, src, shown)
	local ar, ag, ab = Skin.AccentColor()
	local function paint(button, boss)
		local killed = src.Killed(boss.key)
		button.cross:SetShown(killed)
		button.face:SetDesaturated(killed)
		if shown and boss.key == shown.key then
			button.ring:SetVertexColor(ar, ag, ab, 1)
		elseif boss.kind == "rare" then
			button.ring:SetVertexColor(0.75, 0.75, 0.8, 1)
		else
			button.ring:SetVertexColor(0.35, 0.35, 0.35, 1)
		end
	end
	if view.live and InCombatLockdown() then
		view.secureWaiting = true
		for _, button in ipairs(view.tinies) do
			if button.boss and button:IsShown() then
				paint(button, button.boss)
			end
		end
		return
	end
	local order = src.Order()
	local width = tonumber(view.holder:GetWidth()) or 0
	measure(view, #order, width)
	local tiny, step = SIZES[view.size].tiny, SIZES[view.size].tiny + TINY_GAP
	local per, lines = across(view.size, width > 0 and width or 320), linesFor(view.size)
	view.head:SetHeight(bossHeight(view.size))
	view.strip:SetHeight(lines * step - TINY_GAP)
	local room = per * lines
	local count = #order > room and room - 1 or #order
	for i = 1, count do
		local boss = order[i]
		local button = view.tinies[i] or createTiny(view, i)
		button.boss = boss
		button:ClearAllPoints()
		button:SetPoint("TOPLEFT", ((i - 1) % per) * step, -math.floor((i - 1) / per) * step)
		if view.live then
			local macro = L.db.tinyClick == "target" and macroFor(boss) or nil
			if macro ~= button.macro then
				button:SetAttribute("type1", macro and "macro" or nil)
				button:SetAttribute("macrotext1", macro)
				button.macro = macro
			end
		end
		paintFace(button.face, boss)
		paint(button, boss)
		button:Show()
	end
	for i = count + 1, #view.tinies do
		view.tinies[i]:Hide()
		view.tinies[i].boss = nil
	end
	view.overflow = count < #order
	view.more:SetShown(view.overflow)
	if count < #order then
		view.more:ClearAllPoints()
		view.more:SetPoint("CENTER", view.strip, "TOPLEFT", (count % per) * step + tiny / 2, -math.floor(count / per) * step - tiny / 2)
		view.more:SetText("+" .. (#order - count))
	end
end

-- src: Order(), Killed(key), KilledCount(); test: the /wpl test line
local function paintBossRow(view, src, boss, why, test)
	view.boss = boss
	local down, total = src.KilledCount()
	if view.live then
		updateSecure(view, boss)
	end
	fillStrip(view, src, boss)
	placeArrows(view)
	if not boss then
		view.name:SetText(total > 0 and "Every boss here is down" or "No bosses listed here")
		view.sub:SetText((total > 0 and L.db.bossCount) and (down .. " of " .. total .. " bosses") or "")
		view.cross:Hide()
		-- all down: a green tick in a green ring, not an empty circle
		view.ring:SetShown(total > 0)
		view.portrait:SetShown(total > 0)
		if total > 0 then
			view.ring:SetVertexColor(0.35, 0.9, 0.45, 1)
			view.portrait.faceID = nil
			view.portrait:SetTexture(READY)
			view.portrait:SetTexCoord(0, 1, 0, 1)
			view.portrait:SetDesaturated(false)
		end
		return
	end
	view.ring:Show()
	view.portrait:Show()
	view.ring:SetVertexColor(Skin.AccentColor())
	paintFace(view.portrait, boss)
	local killed = src.Killed(boss.key)
	view.cross:SetShown(killed)
	view.portrait:SetDesaturated(killed)
	view.name:SetText(boss.name .. (boss.kind == "rare" and " (rare)" or ""))
	if test then
		view.sub:SetText("Test: the portrait click")
		return
	end
	local bits = { killed and "Killed" or (WHY[why] or "") }
	if total > 0 and L.db.bossCount then
		bits[#bits + 1] = down .. " of " .. total .. " down"
	end
	view.sub:SetText(table.concat(bits, "  \194\183  "))
end

-- Loot -----------------------------------------------------------------------------------------------------

local function showTooltip(button)
	local item = button.item
	if not item or not GameTooltip then
		return
	end
	GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	GameTooltip:SetItemByID(item.id)
	GameTooltip:AddLine(" ")
	if button.who then
		GameTooltip:AddLine(droppedLine(button.who), 0.35, 0.9, 0.45, true)
	end
	GameTooltip:AddLine(L.IsWanted(item.id) and "Right-click to stop wanting it" or "Right-click to want it", DIM[1], DIM[2], DIM[3])
	GameTooltip:Show()
end

local function createIcon(view, i)
	local button = CreateFrame("Button", nil, view.child)
	button.tex = button:CreateTexture(nil, "ARTWORK")
	button.tex:SetAllPoints()
	button.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	button.border = L.IconEdge(button, button.tex)
	button.tick = button:CreateTexture(nil, "OVERLAY", nil, 2)
	button.tick:SetSize(14, 14)
	button.tick:SetPoint("BOTTOMRIGHT", 3, -3)
	button.tick:SetTexture(READY)
	view.icons[i] = button
	if not view.live then
		button:EnableMouse(false)
		return button
	end
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	-- a fresh drop: its border pulses for a few seconds (the "flash" option)
	button.glow = button:CreateTexture(nil, "OVERLAY", nil, 3)
	button.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	button.glow:SetBlendMode("ADD")
	button.glow:SetPoint("CENTER")
	button.glow:Hide()
	local pulse = button.glow:CreateAnimationGroup()
	pulse:SetLooping("BOUNCE")
	local fade = pulse:CreateAnimation("Alpha")
	fade:SetFromAlpha(1)
	fade:SetToAlpha(0.15)
	fade:SetDuration(0.35)
	button.glow.pulse = pulse
	button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	button:SetScript("OnEnter", showTooltip)
	button:SetScript("OnLeave", hideTooltip)
	button:SetScript("OnClick", function(self, mouse)
		local item = self.item
		if not item then
			return
		end
		if mouse == "RightButton" then
			L.SetWanted(item.id, not L.IsWanted(item.id))
			if L.Changed then
				L.Changed()
			end
			if L.RefreshOptions then
				L.RefreshOptions()
			end
			API.RefreshGuideWindow()
		elseif IsModifiedClick and IsModifiedClick() and HandleModifiedItemClick then
			local info = D.Details(item.id)
			HandleModifiedItemClick(info and info.link or ("item:" .. item.id))
		end
	end)
	return button
end

local function filterMenu(owner)
	local f = L.db.panelFilter
	Skin.ContextMenu(owner, function(_, root)
		root:CreateTitle("Show")
		root:CreateCheckbox("Other drops, not just wanted ones", function() return f.other end, function()
			f.other = not f.other
			API.RefreshGuideWindow()
		end)
		root:CreateTitle("Other drops")
		for _, c in ipairs(CATEGORIES) do
			root:CreateCheckbox(c.label, function() return f[c.key] end, function()
				f[c.key] = not f[c.key]
				API.RefreshGuideWindow()
			end)
		end
		root:CreateDivider()
		root:CreateCheckbox("Only what I can use", function() return f.usable end, function()
			f.usable = not f.usable
			API.RefreshGuideWindow()
		end)
		-- a newer Worth Preparing has its own Start over, for every add-on at once
		if not API.startOver then
			root:CreateDivider()
			root:CreateButton("Start over: a fresh run of this dungeon", function()
				L.Run.StartOver()
			end)
		end
	end)
end

-- a shorter list, or a taller view, can leave it scrolled past the end
function keepInRange(view)
	local range = math.max(0, (tonumber(view.child:GetHeight()) or 0) - (tonumber(view.scroll:GetHeight()) or 0))
	if (view.scroll:GetVerticalScroll() or 0) > range then
		view.scroll:SetVerticalScroll(range)
	end
end

-- its own heading with Filter and Open, then the icons, wheel-scrolled
local function buildLootList(view, holder)
	view.holder = holder
	local live = view.live
	view.open = UI.CreateButton(holder, "Open", 48, LIST_HEAD_H, function()
		if live then
			API.ShowTab("loot")
		end
	end, "Opens the Loot tab.")
	view.open:SetPoint("TOPRIGHT", 0, 0)
	view.filter = UI.CreateButton(holder, "Filter", 48, LIST_HEAD_H, function(self)
		if live then
			filterMenu(self)
		end
	end, "What else to show besides what you want.")
	view.filter:SetPoint("RIGHT", view.open, "LEFT", -4, 0)
	view.title = UI.CreateLabel(holder, "", "GameFontNormal")
	view.title:SetPoint("LEFT", holder, "TOPLEFT", 0, -LIST_HEAD_H / 2)
	view.title:SetPoint("RIGHT", view.filter, "LEFT", -6, 0)
	view.title:SetWordWrap(false)
	view.headLabel = UI.CreateLabel(holder, "", "GameFontNormalSmall")
	Skin.Section(view.headLabel)
	view.headLabel:SetPoint("LEFT", holder, "TOPLEFT", 0, -LIST_HEAD_H / 2)

	local scroll = CreateFrame("ScrollFrame", nil, holder)
	scroll:SetPoint("TOPLEFT", 0, -(LIST_HEAD_H + 6))
	scroll:SetPoint("BOTTOMRIGHT", 0, 0)
	view.scroll = scroll
	scroll:SetScript("OnSizeChanged", function()
		keepInRange(view)
	end)
	if live then
		scroll:EnableMouseWheel(true)
		scroll:SetScript("OnMouseWheel", function(self, delta)
			local range = math.max(0, (view.child:GetHeight() or 0) - (self:GetHeight() or 0))
			self:SetVerticalScroll(math.max(0, math.min(range, (self:GetVerticalScroll() or 0) - delta * 24)))
		end)
	end
	view.child = CreateFrame("Frame", nil, scroll)
	view.child:SetSize(1, 1)
	scroll:SetScrollChild(view.child)
	view.wantedLabel = UI.CreateLabel(view.child, "Wanted", "GameFontNormalSmall")
	Skin.Section(view.wantedLabel)
	view.otherLabel = UI.CreateLabel(view.child, "", "GameFontNormalSmall")
	Skin.Section(view.otherLabel)
	view.empty = UI.CreateLabel(view.child, "", "GameFontHighlightSmall")
	view.empty:SetWordWrap(true)
	view.empty:SetTextColor(DIM[1], DIM[2], DIM[3])
end

local FRESH_SECONDS = 6

local function stopGlow(button)
	button.glowKey = nil
	button.glow.pulse:Stop()
	button.glow:Hide()
end

-- dropped in the last few seconds: pulse its border, once per drop
local function glowIfFresh(button, item, key, size)
	local at = button.who and L.db.notifyWanted and L.db.notifyFlash and L.Run.DropTime(item.id, key)
	local age = at and (time() - at)
	if not age or age > FRESH_SECONDS then
		stopGlow(button)
		return
	end
	local glowKey = item.id .. "|" .. key .. "|" .. at
	if button.glowKey == glowKey then
		return
	end
	button.glowKey = glowKey
	local r, g, b = Skin.AccentColor()
	button.glow:SetVertexColor(r, g, b)
	button.glow:SetSize(size * 1.9, size * 1.9)
	button.glow:Show()
	button.glow.pulse:Play()
	C_Timer.After(FRESH_SECONDS - age + 0.1, function()
		if button.glowKey == glowKey then
			stopGlow(button)
		end
	end)
end

-- lays icons out left to right, wrapping; returns the y under the last row
local function grid(view, list, size, y, used, width, killed, key)
	local across = math.max(1, math.floor((width + GAP) / (size + GAP)))
	for n, item in ipairs(list) do
		used = used + 1
		local button = view.icons[used] or createIcon(view, used)
		local col, row = (n - 1) % across, math.floor((n - 1) / across)
		button:ClearAllPoints()
		button:SetPoint("TOPLEFT", col * (size + GAP), y - row * (size + GAP))
		button:SetSize(size, size)
		button.item = item
		button.tex:SetTexture(D.Icon(item.id))
		local r, g, b = qualityColor(item.quality)
		button.border:SetShown(item.quality >= 2)
		button.border:SetVertexColor(r, g, b)
		button.who = view.live and killed and L.Run.Dropped(item.id, key) or nil
		-- the tick is for what you won; fading already sets apart what dropped
		local mine = false
		for _, name in ipairs(button.who or {}) do
			if name == UnitName("player") then
				mine = true
			end
		end
		button.tick:SetShown(mine)
		local gone = killed and not button.who
		button:SetAlpha(gone and 0.25 or 1)
		button.tex:SetDesaturated(gone)
		button.border:SetDesaturated(gone)
		if view.live then
			glowIfFresh(button, item, key, size)
		end
		button:Show()
	end
	local rows = math.ceil(#list / across)
	return y - rows * (size + GAP), used
end

local function showEmpty(view, y, text)
	view.empty:ClearAllPoints()
	view.empty:SetPoint("TOPLEFT", 0, y)
	view.empty:SetPoint("RIGHT", view.child, "RIGHT", 0, 0)
	view.empty:SetText(text)
	view.empty:Show()
end

-- d: { boss, killed, wanted, other, empty (text when there's nothing to list), title, untitled }.
-- untitled (a boss row already names the boss): no "Loot from" line, the first label moves up into the heading
local function paintLootList(view, d)
	for _, button in ipairs(view.icons) do
		button:Hide()
		button.item = nil
	end
	view.wantedLabel:Hide()
	view.otherLabel:Hide()
	view.empty:Hide()
	view.headLabel:Hide()
	view.title:SetText(d.title)
	view.title:SetShown(not d.untitled)
	local width = math.max(60, tonumber(view.scroll:GetWidth()) or 260)
	view.child:SetWidth(width)
	local y, used = 0, 0
	local wanted, other = d.wanted or {}, d.other or {}
	local key = d.boss and d.boss.key
	local function label(fs, text)
		if d.untitled and y == 0 then
			view.headLabel:SetText(text)
			view.headLabel:Show()
			return 0
		end
		fs:ClearAllPoints()
		fs:SetPoint("TOPLEFT", 0, y)
		fs:SetText(text)
		fs:Show()
		return 14
	end
	if #wanted > 0 then
		y, used = grid(view, wanted, L.db.panelWantedSize, y - label(view.wantedLabel, "Wanted"), used, width, d.killed, key)
		y = y - 4
	end
	if #other > 0 then
		y, used = grid(view, other, L.db.panelOtherSize, y - label(view.otherLabel, #wanted > 0 and "Also drops" or "Drops"), used, width,
			d.killed, key)
	end
	if #wanted == 0 and #other == 0 and d.empty then
		showEmpty(view, y, d.empty)
		y = y - 30
	end
	view.child:SetHeight(math.max(1, -y))
	keepInRange(view)
end

-- Live -----------------------------------------------------------------------------------------------------

local function shown()
	if L.testTarget then
		return { name = L.testTarget, aliases = {}, key = "test", kind = "boss", icon = 134400 }, "test"
	end
	return L.Run.Shown()
end

local liveSource = {
	Order = function() return L.testTarget and {} or L.Run.Order() end,
	Killed = function(key) return L.Run.Killed(key) end,
	KilledCount = function() return L.Run.KilledCount() end,
}

local function lootFor(boss)
	local f = L.db.panelFilter
	local killed = L.Run.Killed(boss.key)
	local class, level = select(2, UnitClass("player")), API.PlayerLevel()
	local professions = f.usable and D.MyProfessions() or nil
	local wanted, other = {}, {}
	for _, item in ipairs(D.Items(boss.dungeon)) do
		if item.group == boss.key and not (killed and L.db.hideGone and not L.Run.Dropped(item.id, boss.key)) then
			if L.IsWanted(item.id) then
				wanted[#wanted + 1] = item
			elseif f.other and f[CATEGORY[item.slot] or "rest"]
				and (not f.usable or D.Usable(item, class, level, professions)) then
				other[#other + 1] = item
			end
		end
	end
	local empty
	if killed and L.db.hideGone then
		empty = "Nothing it dropped has shown up yet. Drops show here once they're rolled on, looted or seen in loot chat."
	else
		empty = f.other and "Nothing here matches the filter." or "Nothing you want from this boss. Filter can show its other drops."
	end
	return { boss = boss, killed = killed, wanted = wanted, other = other, empty = empty,
		title = "Loot from " .. boss.name .. (boss.kind == "rare" and " (rare)" or "") }
end

local function sizeOf()
	return L.db.bossCompact and "compact" or "normal"
end

-- the live bosses piece: one holder, each size's row built the first time it's used. The rows hold secure
-- frames, so switching size waits out combat
local bossHolder, bossSize
local function liveBossView()
	local want = sizeOf()
	if bossSize ~= want and (bossSize == nil or not InCombatLockdown()) then
		local view = bossViews[want]
		if not view.holder then
			buildBossRow(view, bossHolder)
		end
		if bossSize then
			bossViews[bossSize].head:Hide()
		end
		view.head:Show()
		bossSize = want
	elseif bossSize ~= want then
		bossViews[bossSize].secureWaiting = true
	end
	return bossViews[bossSize]
end

local function refreshBosses()
	if not bossHolder then
		return
	end
	local boss, why = shown()
	paintBossRow(liveBossView(), liveSource, boss, why, why == "test")
end

local function bossRowShown()
	return API.GuidePanelShown(L.BOSS_PIECE)
end

local function refreshLoot()
	if not listView.holder then
		return
	end
	local boss, why = shown()
	local d
	if why == "test" then
		d = { title = "Test", empty = "Get close to one, click the portrait, then check your chat. /wpl test on its own stops the test." }
	elseif not boss then
		local _, total = L.Run.KilledCount()
		d = { title = "Loot", empty = total > 0 and "Every boss here is down." or "No bosses listed here." }
	else
		d = lootFor(boss)
		d.untitled = bossRowShown()
	end
	paintLootList(listView, d)
end

-- inside, with a piece shown, after you closed the window for this visit
function L.LootWindowClosed()
	local holder = bossHolder or listView.holder
	local window = holder and holder:GetParent()
	local wanted = bossRowShown() or API.GuidePanelShown(L.LOOT_PIECE)
	return wanted and L.Run.Inside() and window ~= nil and not window:IsShown() or false
end

-- back on screen: the Loot tab drops its "Show Mini Panel" button
local function tabNotices(holder)
	holder:HookScript("OnShow", function()
		if L.Render then
			L.Render()
		end
	end)
end

local function wants()
	return L.testTarget ~= nil or (L.Run.Inside() and D.Available())
end

local function title()
	return L.testTarget and "Test" or L.Run.Dungeon()
end

-- Previews -------------------------------------------------------------------------------------------------

-- a real boss and its loot from the dungeon you're in, else the one picked in Worth Preparing (else the
-- Deadmines), like the sample
-- panel's title: the first boss down, the second shown, its blues wanted
local sample
local function sampleRun()
	local picked = L.Run.Inside() and L.Run.Dungeon() or API.SelectedDungeon()
	if sample and sample.picked == picked then
		return sample
	end
	local dungeon
	for _, name in ipairs({ picked or "", "The Deadmines" }) do
		if not dungeon and #D.Bosses(name) > 1 then
			dungeon = name
		end
	end
	local bosses = dungeon and D.Bosses(dungeon) or {}
	local order = {}
	for _, kind in ipairs({ "boss", "rare" }) do
		for _, boss in ipairs(bosses) do
			if boss.kind == kind then
				order[#order + 1] = boss
			end
		end
	end
	local first, boss = order[1], order[2] or order[1]
	local wanted, other = {}, {}
	for _, item in ipairs(boss and D.Items(dungeon) or {}) do
		if item.group == boss.key then
			if item.quality >= 3 and #wanted < 2 then
				wanted[#wanted + 1] = item
			elseif #other < 6 then
				other[#other + 1] = item
			end
		end
	end
	local total = 0
	for _, b in ipairs(order) do
		total = total + (b.kind == "boss" and 1 or 0)
	end
	sample = {
		picked = picked,
		boss = boss,
		source = {
			Order = function() return order end,
			Killed = function(key) return first ~= nil and key == first.key and first ~= boss end,
			KilledCount = function() return (first and first ~= boss) and 1 or 0, total end,
		},
		loot = boss and { boss = boss, wanted = wanted, other = other, empty = "Nothing listed for this boss.",
			title = "Loot from " .. boss.name } or { title = "Loot", empty = "Dungeon Journal's loot shows here." },
	}
	return sample
end

-- a bosses preview holds a row per size, built when first shown
local function paintPreview(view)
	local s = sampleRun()
	if view.rows then
		local size = sizeOf()
		if not view.rows[size] then
			view.rows[size] = { tinies = {}, size = size }
			buildBossRow(view.rows[size], view.holder)
		end
		for other, row in pairs(view.rows) do
			row.head:SetShown(other == size)
		end
		paintBossRow(view.rows[size], s.source, s.boss, s.boss and "journal")
	else
		s.loot.untitled = s.boss ~= nil and bossRowShown()
		paintLootList(view, s.loot)
	end
end

-- bosses, else the loot list
local function preview(bosses)
	return function(holder)
		previewHolders[bosses and 1 or 2] = holder
		local view = bosses and { rows = {}, holder = holder } or { icons = {} }
		if not bosses then
			buildLootList(view, holder)
		end
		previews[#previews + 1] = view
		paintPreview(view)
		holder:HookScript("OnSizeChanged", function()
			paintPreview(view)
		end)
		holder:HookScript("OnShow", function()
			paintPreview(view)
		end)
	end
end

-- after a size or option change, so the previews in Worth Preparing's Options match
function L.RepaintPreviews()
	for _, view in ipairs(previews) do
		paintPreview(view)
	end
end
if Skin.OnChanged then
	Skin.OnChanged(L.RepaintPreviews)
end

-- the bosses row's height for its size and lines, and room in the loot for its heading plus a row of each icon size
function L.ApplyPanelSizes()
	if not API.SetGuidePanelSize then
		return
	end
	API.SetGuidePanelSize(L.BOSS_PIECE, { height = bossHeight(sizeOf()) })
	API.SetGuidePanelSize(L.LOOT_PIECE, { minHeight = 60 + L.db.panelWantedSize + L.db.panelOtherSize })
end

-- Settings (Worth Preparing's Options, Mini Panel: click a piece) ----------------------------------------

-- rows top to bottom in a settings pane; a row whose shown() is false hides and the rest close up
local function stacker(pane)
	local rows = {}
	local function add(anchor, x, h, when, parts, dy)
		rows[#rows + 1] = { anchor = anchor, x = x, h = h, shown = when, parts = parts or { anchor, anchor.label }, dy = dy or 0 }
	end
	local function stack()
		local top = 0
		for _, r in ipairs(rows) do
			local on = not r.shown or r.shown() and true or false
			for _, part in ipairs(r.parts) do
				part:SetShown(on)
			end
			if on then
				r.anchor:ClearAllPoints()
				r.anchor:SetPoint("TOPLEFT", r.x, top - r.dy)
				top = top - r.h
			end
		end
		pane:SetHeight(-top + 4)
	end
	return add, stack
end

local function bossSettings(pane)
	local db = L.db
	local add, stack = stacker(pane)
	local function targets()
		return db.clickTarget or db.tinyClick == "target"
	end
	if API.SetGuidePanelSize then
		local compact = UI.CreateOptionCheckbox(pane, -2, 0, "Compact", db.bossCompact, function(checked)
			db.bossCompact = checked
			L.ApplyPanelSizes()
			API.RefreshGuideWindow()
			L.RepaintPreviews()
		end, "A shorter row: a smaller portrait, with the small ones above the boss's name. In a fight, a change waits until it ends.")
		add(compact, -2, 24)
	end
	local count = UI.CreateOptionCheckbox(pane, -2, 0, "Bosses killed", db.bossCount, function(checked)
		db.bossCount = checked
		API.RefreshGuideWindow()
		L.RepaintPreviews()
	end, "How many of the bosses here are down, like \"1 of 10 down\", after why that boss is shown.")
	add(count, -2, 24)
	local click = UI.CreateOptionCheckbox(pane, -2, 0, "Click the big portrait to target the boss", db.clickTarget, function(checked)
		db.clickTarget = checked
		API.RefreshGuideWindow()
		stack()
	end, "Targets the boss when it's in sight. Changes wait until you're out of combat; mid-fight it keeps the boss it had.")
	add(click, -2, 24)
	local tinyLabel = UI.CreateLabel(pane, "Click a small portrait to", "GameFontHighlightSmall")
	local tinyDropdown = UI.CreateDropdown(pane, {
		{ value = "show", text = "Show its loot" },
		{ value = "target", text = "Target it" },
	}, function(v) return db.tinyClick == v end, function(v)
		db.tinyClick = v
		API.RefreshGuideWindow()
		L.RepaintPreviews()
		stack()
	end, 120, 20)
	tinyDropdown:SetPoint("LEFT", tinyLabel, "RIGHT", 8, 0)
	UI.AttachHookTooltip(tinyDropdown, "Show its loot: the panel switches to that boss, so the row needs no arrows.\n\n"
		.. "Target it: targets that boss when it's in sight, and the panel follows your target. "
		.. "The arrows step through the bosses' loot. Changes wait until you're out of combat.")
	add(tinyLabel, 2, 28, nil, { tinyLabel, tinyDropdown }, 8)
	-- marking and pinging serve both clicks, so they sit under their own heading, not under either click
	local when = UI.CreateLabel(pane, "When a portrait click targets a boss:", "GameFontNormalSmall")
	add(when, 28, 18, targets, { when }, 6)
	local markLabel = UI.CreateLabel(pane, "Mark it with", "GameFontHighlightSmall")
	local marks = { { value = 0, text = "No marker" } }
	for i, name in ipairs({ "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }) do
		marks[#marks + 1] = { value = i, text = "|T" .. MARK_ICON .. i .. ":14|t " .. name }
	end
	local markDropdown = UI.CreateDropdown(pane, marks, function(v) return (db.clickMark or 0) == v end, function(v)
		db.clickMark = v
		API.RefreshGuideWindow()
	end, 130, 20)
	markDropdown:SetPoint("LEFT", markLabel, "RIGHT", 8, 0)
	UI.AttachHookTooltip(markDropdown, "Puts this marker on the boss when a portrait click targets it. "
		.. "If the boss already has it, the click takes it off, the way the game's own /tm does.")
	add(markLabel, 28, 28, targets, { markLabel, markDropdown }, 8)
	if L.CanPing() then
		local ping = UI.CreateOptionCheckbox(pane, 46, 0, "And ping it", db.clickPing, function(checked)
			db.clickPing = checked
			API.RefreshGuideWindow()
		end, "An attack ping on the boss for your group, when a portrait click targets it.")
		add(ping, 46, 24, targets)
	end
	stack()
end

local function lootSettings(pane)
	local db = L.db
	local add, stack = stacker(pane)
	local function sizeRow(text, key, min, max, tooltip)
		local label = UI.CreateLabel(pane, text, "GameFontHighlightSmall")
		local value = UI.CreateLabel(pane, tostring(db[key]), "GameFontHighlightSmall")
		local slider = UI.CreateSmallSlider(pane, 180, min, max, 2, function() return db[key] end, function(v)
			v = math.floor(v + 0.5)
			if db[key] ~= v then
				db[key] = v
				value:SetText(tostring(v))
				L.ApplyPanelSizes()
				API.RefreshGuideWindow()
				L.RepaintPreviews()
			end
		end)
		slider:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 2, -8)
		value:SetPoint("LEFT", slider, "RIGHT", 8, 0)
		local low = UI.CreateLabel(pane, tostring(min), "GameFontDisableSmall")
		low:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", 0, -2)
		local high = UI.CreateLabel(pane, tostring(max), "GameFontDisableSmall")
		high:SetPoint("TOPRIGHT", slider, "BOTTOMRIGHT", 0, -2)
		UI.AttachHookTooltip(slider, tooltip)
		add(label, 2, 54, nil, { label, slider, value, low, high }, 4)
	end
	sizeRow("Size of wanted items", "panelWantedSize", 20, 48, "How big the icons of the items you want are. Starts at 32.")
	sizeRow("Size of other drops", "panelOtherSize", 14, 40, "How big the icons of everything else it drops are. Starts at 22.")
	stack()
end

-- /wpl test <name> (internal, not in any help): aim the portrait at any mob to try targeting, marking and pinging
SLASH_WPREPLOOT1 = "/wpl"
SlashCmdList.WPREPLOOT = function(msg)
	local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
	if (cmd or ""):lower() ~= "test" then
		return
	end
	if InCombatLockdown() then
		L.Print("Out of combat first: the portrait can't change mid-fight.", true)
		return
	end
	L.testTarget = rest ~= "" and rest or nil
	if L.testTarget then
		local mark = L.db.clickMark or 0
		L.Print("Testing on " .. L.testTarget .. ". Target " .. (L.db.clickTarget and "on" or "OFF (turn it on in Options, Loot)")
			.. ", marker " .. (mark > 0 and ("|T" .. MARK_ICON .. mark .. ":0|t") or "none") .. ", ping "
			.. (L.CanPing() and (L.db.clickPing and "on" or "off") or "not on this client") .. ". Click the portrait in the Mini Panel.", true)
	else
		L.Print("Test over.", true)
	end
	if L.testTarget and API.ShowGuideWindow then
		API.ShowGuideWindow()
	else
		API.RefreshGuideWindow()
	end
end

-- secure changes waited for the fight to end
local afterFight = CreateFrame("Frame")
afterFight:RegisterEvent("PLAYER_REGEN_ENABLED")
afterFight:SetScript("OnEvent", function()
	if bossViews.normal.secureWaiting or bossViews.compact.secureWaiting then
		API.RefreshGuideWindow()
	end
end)

API.RegisterGuidePanel({
	id = L.BOSS_PIECE,
	label = "bosses",
	addon = ADDON,
	kind = "strip",
	-- L.ApplyPanelSizes sets it for the saved size once settings load
	height = SIZES.normal.head,
	order = 400,
	wants = wants,
	title = title,
	build = function(holder)
		bossHolder = holder
		tabNotices(holder)
		-- a wider or narrower panel fits more or fewer small portraits on a line
		holder:HookScript("OnSizeChanged", function()
			if wants() and not InCombatLockdown() then
				refreshBosses()
			end
		end)
	end,
	refresh = refreshBosses,
	preview = preview(true),
	settings = bossSettings,
})

API.RegisterGuidePanel({
	id = L.LOOT_PIECE,
	label = "loot",
	addon = ADDON,
	kind = "section",
	-- the heading, then a row of wanted items and a row of other drops at the default sizes
	minHeight = 114,
	order = 500,
	wants = wants,
	title = title,
	build = function(holder)
		buildLootList(listView, holder)
		tabNotices(holder)
	end,
	refresh = refreshLoot,
	preview = preview(),
	settings = lootSettings,
})
L.panelPieces = true

-- Loot's pieces in the arranger's preview, top to bottom (the player may have reordered or hidden one)
if API.RegisterTourTarget then
	API.RegisterTourTarget("loot.pieces", function()
		local shown = {}
		for _, holder in pairs(previewHolders) do
			if holder:IsVisible() and holder:GetTop() then
				shown[#shown + 1] = holder
			end
		end
		table.sort(shown, function(a, b) return a:GetTop() > b:GetTop() end)
		if #shown < 2 then
			return shown[1]
		end
		return { shown[1], shown[2] }
	end)
end
