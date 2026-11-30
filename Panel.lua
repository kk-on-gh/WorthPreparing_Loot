local ADDON, L = ...
local D = L.Data
local API = L.API()
if not API then
	return
end
local UI, Skin = API.UI, API.UI.Skin

-- Inside a dungeon, Guide Me's small window shows the next boss and what you want from it.
local BIG, SMALL, GAP = 32, 22, 4
local CIRCLE = "Interface\\AddOns\\WorthPreparing\\Media\\Circle.png"
local PORTRAIT_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local ICON_BORDER = "Interface\\Common\\WhiteIconFrame"
local READY = "Interface\\RaidFrame\\ReadyCheck-Ready"
local DIM = { 0.6, 0.6, 0.6 }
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

local ui = {}
local icons = {}
local strip = {}
local HEAD_H, TINY, TINY_GAP = 44, 16, 3
local CROSS = "Interface\\RaidFrame\\ReadyCheck-NotReady"

local function qualityColor(q)
	local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
	if c and c.r then
		return c.r, c.g, c.b
	end
	return 1, 1, 1
end

local function names(who)
	local known = {}
	for _, name in ipairs(who or {}) do
		if name then
			known[#known + 1] = name
		end
	end
	return known
end

local function droppedLine(who)
	local known = names(who)
	return #known > 0 and ("Dropped: " .. table.concat(known, ", ") .. " got it") or "Dropped"
end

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

local function createIcon(i)
	local button = CreateFrame("Button", nil, ui.child)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button.tex = button:CreateTexture(nil, "ARTWORK")
	button.tex:SetAllPoints()
	button.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	button.border = button:CreateTexture(nil, "OVERLAY")
	button.border:SetAllPoints()
	button.border:SetTexture(ICON_BORDER)
	button.tick = button:CreateTexture(nil, "OVERLAY", nil, 2)
	button.tick:SetSize(14, 14)
	button.tick:SetPoint("BOTTOMRIGHT", 3, -3)
	button.tick:SetTexture(READY)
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
	button:SetScript("OnLeave", function()
		if GameTooltip then
			GameTooltip:Hide()
		end
	end)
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
	icons[i] = button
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
		root:CreateDivider()
		root:CreateButton("Start over: a fresh run of this dungeon", function()
			L.Run.StartOver()
		end)
	end)
end

local MARK_ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local targetedByClick, glowIfFresh

-- the macro behind the portrait: clear the target (so nothing else gets marked or pinged if the boss isn't
-- in sight), target the boss by each name it goes by, then mark and ping it. Addons can't mark from their own
-- code here, so the marker is part of the macro; /tm takes it off again if the boss already has it.
local function macroFor(boss)
	if not boss or not L.db.clickTarget then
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

-- Forever hides some values (a target's name in an instance) from addons; those read as nil
local function plain(v)
	if issecretvalue and issecretvalue(v) then
		return nil, true
	end
	return v
end

-- after a portrait click: if it found the boss (you have a target now), show that boss
function targetedByClick(boss)
	if not boss or not L.db.clickTarget then
		return
	end
	C_Timer.After(0.1, function()
		if plain(UnitExists("target")) then
			L.Run.Targeted(boss.key)
		end
	end)
end

-- secure: targeting is protected. Set up and changed only out of combat; mid-fight it keeps the boss it had
local function updateSecure(boss)
	if InCombatLockdown() then
		ui.secureWaiting = true
		return
	end
	if not ui.secure then
		local button = CreateFrame("Button", nil, ui.head, "SecureActionButtonTemplate")
		-- protected frames can only anchor to frames, not textures
		button:SetAllPoints(ui.face)
		button:RegisterForClicks("AnyUp", "AnyDown")
		button:SetScript("PostClick", function(_, mouse, down)
			-- registered for press and release; the action only runs on the one "cast on key down" picks
			local onDown = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") or false
			if (down and true or false) ~= onDown then
				return
			end
			targetedByClick(ui.secureBoss)
			if not L.testTarget then
				return
			end
			-- /wpl test: say what the click did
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
				L.Print("Test details: " .. tostring(mouse) .. " " .. (down and "press" or "release") .. ", acts on "
					.. (onDown and "press" or "release") .. ", type " .. tostring(ui.secure:GetAttribute("type1"))
					.. ", macro: " .. (tostring(ui.secure:GetAttribute("macrotext1")):gsub("\n", " / ")), true)
			end)
		end)
		button:SetScript("OnEnter", function(self)
			-- the boss the click targets: mid-fight that can still be the one shown before the pull
			local target = ui.secureBoss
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
			if ui.boss and ui.boss.key ~= target.key then
				GameTooltip:AddLine("Until this fight ends it still targets " .. target.name .. ", not " .. ui.boss.name
					.. ". The small portraits above always target their own boss.", 1, 0.82, 0, true)
			end
			GameTooltip:Show()
		end)
		button:SetScript("OnLeave", function()
			if GameTooltip then
				GameTooltip:Hide()
			end
		end)
		ui.secure = button
	end
	ui.secureWaiting = false
	local macro = macroFor(boss)
	if macro ~= ui.secureMacro then
		ui.secure:SetAttribute("type1", macro and "macro" or nil)
		ui.secure:SetAttribute("macrotext1", macro)
		ui.secureMacro = macro
	end
	ui.secureBoss = boss
end

-- inside, with the option on, after you closed the window for this visit
function L.LootWindowClosed()
	local window = ui.holder and ui.holder:GetParent()
	return L.db.guidePanel and L.Run.Inside() and window ~= nil and not window:IsShown() or false
end

local function build(holder)
	ui.holder = holder
	-- back on screen: the Loot tab drops its "Show loot window" button
	holder:HookScript("OnShow", function()
		if L.Render then
			L.Render()
		end
	end)
	-- Default's taller title needs a little room under it
	local pad = Skin.Theme() == "default" and 6 or 0
	local head = CreateFrame("Frame", nil, holder)
	head:SetPoint("TOPLEFT", 0, -pad)
	head:SetPoint("TOPRIGHT", 0, -pad)
	head:SetHeight(HEAD_H)
	ui.head = head
	ui.face = CreateFrame("Frame", nil, head)
	ui.face:SetSize(HEAD_H, HEAD_H)
	ui.face:SetPoint("LEFT", 0, 0)
	ui.ring = head:CreateTexture(nil, "BACKGROUND")
	ui.ring:SetAllPoints(ui.face)
	ui.ring:SetTexture(CIRCLE)
	local well = head:CreateTexture(nil, "BORDER")
	well:SetSize(HEAD_H - 4, HEAD_H - 4)
	well:SetPoint("CENTER", ui.ring)
	well:SetTexture(CIRCLE)
	well:SetVertexColor(0.05, 0.05, 0.05, 1)
	ui.portrait = head:CreateTexture(nil, "ARTWORK")
	ui.portrait:SetSize(HEAD_H - 5, HEAD_H - 5)
	ui.portrait:SetPoint("CENTER", ui.ring)
	if head.CreateMaskTexture then
		local mask = head:CreateMaskTexture()
		mask:SetAllPoints(ui.portrait)
		mask:SetTexture(PORTRAIT_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		ui.portrait:AddMaskTexture(mask)
	end
	ui.cross = head:CreateTexture(nil, "OVERLAY")
	ui.cross:SetSize(26, 26)
	ui.cross:SetPoint("CENTER", ui.ring)
	ui.cross:SetTexture(CROSS)

	-- every boss, then the rares, as tiny portraits along the top; name and why under them, level with the portrait's foot
	ui.strip = CreateFrame("Frame", nil, head)
	ui.strip:SetPoint("TOPLEFT", ui.face, "TOPRIGHT", 8, 0)
	ui.strip:SetPoint("RIGHT", 0, 0)
	ui.strip:SetHeight(TINY)
	ui.sub = UI.CreateLabel(head, "", "GameFontHighlightSmall")
	ui.sub:SetPoint("BOTTOMLEFT", ui.face, "BOTTOMRIGHT", 8, 1)
	ui.sub:SetPoint("RIGHT", 0, 0)
	ui.sub:SetWordWrap(false)
	ui.sub:SetTextColor(DIM[1], DIM[2], DIM[3])
	ui.name = UI.CreateLabel(head, "", "GameFontNormal")
	ui.name:SetPoint("BOTTOMLEFT", ui.sub, "TOPLEFT", 0, 2)
	ui.name:SetPoint("RIGHT", 0, 0)
	ui.name:SetWordWrap(false)

	-- along the bottom, like Guide Me's own buttons; clear of the resize corner
	local bar = CreateFrame("Frame", nil, holder)
	bar:SetPoint("BOTTOMLEFT", 0, 0)
	bar:SetPoint("BOTTOMRIGHT", -12, 0)
	bar:SetHeight(18)
	ui.prevBoss = UI.CreateButton(bar, "<", 22, 18, function() L.Run.Step(-1) end, "The boss before.")
	ui.prevBoss:SetPoint("LEFT", 0, 0)
	ui.nextBoss = UI.CreateButton(bar, ">", 22, 18, function() L.Run.Step(1) end, "The next boss.")
	ui.nextBoss:SetPoint("LEFT", ui.prevBoss, "RIGHT", 2, 0)
	ui.open = UI.CreateButton(bar, "Open", 48, 18, function()
		API.ShowTab("loot")
	end, "Opens the Loot tab.")
	ui.open:SetPoint("RIGHT", 0, 0)
	ui.filter = UI.CreateButton(bar, "Filter", 48, 18, function(self) filterMenu(self) end, "What else to show besides what you want.")
	ui.filter:SetPoint("RIGHT", ui.open, "LEFT", -4, 0)

	-- wheel-scrolled, no bar: the window is small
	local scroll = CreateFrame("ScrollFrame", nil, holder)
	scroll:SetPoint("TOPLEFT", 0, -(HEAD_H + 6 + pad))
	scroll:SetPoint("BOTTOMRIGHT", 0, 22)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local range = math.max(0, (ui.child:GetHeight() or 0) - (self:GetHeight() or 0))
		self:SetVerticalScroll(math.max(0, math.min(range, (self:GetVerticalScroll() or 0) - delta * 24)))
	end)
	ui.scroll = scroll
	ui.child = CreateFrame("Frame", nil, scroll)
	ui.child:SetSize(1, 1)
	scroll:SetScrollChild(ui.child)
	ui.wantedLabel = UI.CreateLabel(ui.child, "Wanted", "GameFontNormalSmall")
	Skin.Section(ui.wantedLabel)
	ui.otherLabel = UI.CreateLabel(ui.child, "", "GameFontNormalSmall")
	Skin.Section(ui.otherLabel)
	ui.empty = UI.CreateLabel(ui.child, "", "GameFontHighlightSmall")
	ui.empty:SetWordWrap(true)
	ui.empty:SetTextColor(DIM[1], DIM[2], DIM[3])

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

-- secure, like the big portrait: clicking targets that boss (and marks and pings it, per the options), and
-- the panel follows your target like it always does; the arrows are for looking without targeting
local function createTiny(i)
	local button = CreateFrame("Button", nil, ui.strip, "SecureActionButtonTemplate")
	button:SetSize(TINY, TINY)
	button:RegisterForClicks("AnyUp", "AnyDown")
	button.ring = button:CreateTexture(nil, "BACKGROUND")
	button.ring:SetAllPoints()
	button.ring:SetTexture(CIRCLE)
	local well = button:CreateTexture(nil, "BORDER")
	well:SetSize(TINY - 2, TINY - 2)
	well:SetPoint("CENTER")
	well:SetTexture(CIRCLE)
	well:SetVertexColor(0.05, 0.05, 0.05, 1)
	button.face = button:CreateTexture(nil, "ARTWORK")
	button.face:SetSize(TINY - 3, TINY - 3)
	button.face:SetPoint("CENTER")
	if button.CreateMaskTexture then
		local mask = button:CreateMaskTexture()
		mask:SetAllPoints(button.face)
		mask:SetTexture(PORTRAIT_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		button.face:AddMaskTexture(mask)
	end
	button:SetScript("PostClick", function(self, _, down)
		local onDown = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") or false
		if (down and true or false) == onDown then
			targetedByClick(self.boss)
		end
	end)
	button.cross = button:CreateTexture(nil, "OVERLAY")
	button.cross:SetSize(TINY, TINY)
	button.cross:SetPoint("CENTER")
	button.cross:SetTexture(CROSS)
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
		if L.db.clickTarget then
			GameTooltip:AddLine("Click to target it.", DIM[1], DIM[2], DIM[3])
		end
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function()
		if GameTooltip then
			GameTooltip:Hide()
		end
	end)
	strip[i] = button
	return button
end

-- the one shown wears the accent, rares silver, the rest a dim ring; killed ones greyed under a red X.
-- Which boss sits where (and its macro) only changes out of combat; mid-fight just the marks update
local function fillStrip(shown)
	local ar, ag, ab = Skin.AccentColor()
	local function paint(button, boss)
		local killed = L.Run.Killed(boss.key)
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
	if InCombatLockdown() then
		ui.secureWaiting = true
		for _, button in ipairs(strip) do
			if button.boss and button:IsShown() then
				paint(button, button.boss)
			end
		end
		return
	end
	local order = (L.testTarget and {}) or L.Run.Order()
	local width = tonumber(ui.strip:GetWidth()) or 200
	local fits = math.max(1, math.floor((width + TINY_GAP) / (TINY + TINY_GAP)))
	for i, boss in ipairs(order) do
		if i > fits then
			break
		end
		local button = strip[i] or createTiny(i)
		button.boss = boss
		button:ClearAllPoints()
		button:SetPoint("LEFT", (i - 1) * (TINY + TINY_GAP), 0)
		local macro = macroFor(boss)
		if macro ~= button.macro then
			button:SetAttribute("type1", macro and "macro" or nil)
			button:SetAttribute("macrotext1", macro)
			button.macro = macro
		end
		paintFace(button.face, boss)
		paint(button, boss)
		button:Show()
	end
	for i = math.min(#order, fits) + 1, #strip do
		strip[i]:Hide()
		strip[i].boss = nil
	end
end

local FRESH_SECONDS = 6

local function stopGlow(button)
	button.glowKey = nil
	button.glow.pulse:Stop()
	button.glow:Hide()
end

-- dropped in the last few seconds: pulse its border, once per drop
function glowIfFresh(button, item, key, size)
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
local function grid(list, size, y, used, width, killed, key)
	local across = math.max(1, math.floor((width + GAP) / (size + GAP)))
	for n, item in ipairs(list) do
		used = used + 1
		local button = icons[used] or createIcon(used)
		local col, row = (n - 1) % across, math.floor((n - 1) / across)
		button:ClearAllPoints()
		button:SetPoint("TOPLEFT", col * (size + GAP), y - row * (size + GAP))
		button:SetSize(size, size)
		button.item = item
		button.tex:SetTexture(D.Icon(item.id))
		local r, g, b = qualityColor(item.quality)
		button.border:SetShown(item.quality >= 2)
		button.border:SetVertexColor(r, g, b)
		button.who = killed and L.Run.Dropped(item.id, key) or nil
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
		glowIfFresh(button, item, key, size)
		button:Show()
	end
	local rows = math.ceil(#list / across)
	return y - rows * (size + GAP), used
end

local function refresh()
	if not ui.holder then
		return
	end
	local boss, why = L.Run.Shown()
	if L.testTarget then
		boss, why = { name = L.testTarget, aliases = {}, key = "test", kind = "boss", icon = 134400 }, "test"
	end
	ui.boss = boss
	local f = L.db.panelFilter
	for _, button in ipairs(icons) do
		button:Hide()
		button.item = nil
	end
	-- (glows on reused icons are re-decided in grid)
	ui.wantedLabel:Hide()
	ui.otherLabel:Hide()
	ui.empty:Hide()
	local down, total = L.Run.KilledCount()
	updateSecure(boss)
	fillStrip(boss)
	if not boss then
		ui.name:SetText(total > 0 and "Every boss here is down" or "No bosses listed here")
		ui.sub:SetText(total > 0 and (down .. " of " .. total .. " bosses") or "")
		ui.cross:Hide()
		-- all down: a green tick in a green ring, not an empty circle
		ui.ring:SetShown(total > 0)
		ui.portrait:SetShown(total > 0)
		if total > 0 then
			ui.ring:SetVertexColor(0.35, 0.9, 0.45, 1)
			ui.portrait.faceID = nil
			ui.portrait:SetTexture(READY)
			ui.portrait:SetTexCoord(0, 1, 0, 1)
			ui.portrait:SetDesaturated(false)
		end
		ui.child:SetHeight(1)
		return
	end
	ui.ring:Show()
	ui.portrait:Show()
	ui.ring:SetVertexColor(Skin.AccentColor())
	paintFace(ui.portrait, boss)
	local killed = L.Run.Killed(boss.key)
	ui.cross:SetShown(killed)
	ui.portrait:SetDesaturated(killed)
	ui.name:SetText(boss.name .. (boss.kind == "rare" and " (rare)" or ""))
	local bits = { killed and "Killed" or (WHY[why] or "") }
	if total > 0 then
		bits[#bits + 1] = down .. " of " .. total .. " down"
	end
	ui.sub:SetText(table.concat(bits, "  \194\183  "))
	if why == "test" then
		ui.sub:SetText("Test: the portrait click")
		ui.empty:ClearAllPoints()
		ui.empty:SetPoint("TOPLEFT", 0, 0)
		ui.empty:SetPoint("RIGHT", ui.child, "RIGHT", 0, 0)
		ui.empty:SetText("Get close to one, click the portrait, then check your chat. /wpl test on its own stops the test.")
		ui.empty:Show()
		ui.child:SetHeight(40)
		return
	end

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
	local width = math.max(60, tonumber(ui.scroll:GetWidth()) or 260)
	ui.child:SetWidth(width)
	local y, used = 0, 0
	if #wanted > 0 then
		ui.wantedLabel:ClearAllPoints()
		ui.wantedLabel:SetPoint("TOPLEFT", 0, y)
		ui.wantedLabel:Show()
		y, used = grid(wanted, BIG, y - 14, used, width, killed, boss.key)
		y = y - 4
	end
	if #other > 0 then
		ui.otherLabel:ClearAllPoints()
		ui.otherLabel:SetPoint("TOPLEFT", 0, y)
		ui.otherLabel:SetText(#wanted > 0 and "Also drops" or "Drops")
		ui.otherLabel:Show()
		y, used = grid(other, SMALL, y - 14, used, width, killed, boss.key)
	end
	if #wanted == 0 and #other == 0 then
		ui.empty:ClearAllPoints()
		ui.empty:SetPoint("TOPLEFT", 0, y)
		ui.empty:SetPoint("RIGHT", ui.child, "RIGHT", 0, 0)
		if killed and L.db.hideGone then
			ui.empty:SetText("Nothing it dropped has shown up yet. Drops show here once they're rolled on, looted or seen in loot chat.")
		else
			ui.empty:SetText(f.other and "Nothing here matches the filter." or "Nothing you want from this boss. Filter can show its other drops.")
		end
		ui.empty:Show()
		y = y - 30
	end
	ui.child:SetHeight(math.max(1, -y))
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
			.. (L.CanPing() and (L.db.clickPing and "on" or "off") or "not on this client") .. ". Click the portrait in the small window.", true)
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
	if ui.secureWaiting then
		API.RefreshGuideWindow()
	end
end)

API.RegisterGuidePanel({
	id = "loot",
	label = "loot",
	addon = ADDON,
	wants = function() return L.testTarget ~= nil or (L.db.guidePanel and L.Run.Inside() and D.Available()) end,
	title = function() return L.testTarget and "Test" or L.Run.Dungeon() end,
	build = build,
	refresh = refresh,
})
