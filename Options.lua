local ADDON, L = ...
local API = L.API()
if not API then
	return
end
local UI = API.UI

StaticPopupDialogs["WPREPLOOT_CLEAR_WANTED"] = {
	text = "Clear every item this character wants?",
	button1 = "Clear",
	button2 = "Cancel",
	OnAccept = function()
		L.ClearWanted()
		L.Changed()
		if L.RefreshOptions then
			L.RefreshOptions()
		end
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

StaticPopupDialogs["WPREPLOOT_RESET_TAB"] = {
	text = "Reset the Loot tab's filters, view, columns, groups and sort? Wanted items stay.",
	button1 = "Reset",
	button2 = "Cancel",
	OnAccept = function()
		L.ResetTab()
		L.Changed()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

StaticPopupDialogs["WPREPLOOT_RESET_OPTIONS"] = {
	text = "Put every option on this page, and the Guide Me window's loot filter, back to its default? Reloads your UI.",
	button1 = "Reset",
	button2 = "Cancel",
	OnAccept = function()
		L.ResetOptions()
		ReloadUI()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

local function build(page)
	local db = L.db
	local y = -2

	local canPing = L.CanPing()
	local layout
	local dungeons = UI.CreateSectionBox(page, y, 102, "In dungeons")
	UI.CreateOptionCheckbox(dungeons, 10, -30, "Show loot in the Guide Me window", db.guidePanel, function(checked)
		db.guidePanel = checked
		API.RefreshGuideWindow()
	end, "Inside a dungeon, Worth Preparing's small Guide Me window shows the next boss and what it drops, "
		.. "your wanted items first. Its Filter button picks what else shows. Closed it? \"Show loot window\" on the Loot tab brings it back.")
	UI.CreateOptionCheckbox(dungeons, 10, -54, "Turn on Live when I enter a dungeon", db.liveOnEnter, function(checked)
		db.liveOnEnter = checked
	end, "Live switches the Loot tab to the dungeon you're in, marks the bosses you've killed and shows what dropped. "
		.. "Off, it waits for you to press Live on the Loot tab.")
	UI.CreateOptionCheckbox(dungeons, 10, -78, "Hide what a killed boss didn't drop", db.hideGone, function(checked)
		db.hideGone = checked
		L.Changed()
		API.RefreshGuideWindow()
	end, "Once a boss is down, Live and the Guide Me window show only what it dropped. Off, the rest stays, faded.\n\n"
		.. "A drop counts once it's seen in a roll, a loot window or loot chat, so the list can fill in a moment after the kill.")
	UI.CreateOptionCheckbox(dungeons, 10, -102, "Tell my group when I reset a dungeon", db.shareResets, function(checked)
		db.shareResets = checked
	end, "Only whoever resets a dungeon is told it's reset. With this on, when that's you, the others in your group "
		.. "who use Worth Preparing: Loot hear it too, so their runs start over. It sends the dungeon's name, nothing else.\n\n"
		.. "Hearing it from others is always on: it only starts your own run over.")
	local holdLabel = UI.CreateLabel(dungeons, "After a kill, stay on that boss for", "GameFontHighlightSmall")
	holdLabel:SetPoint("TOPLEFT", 14, -134)
	local holds = {}
	for _, seconds in ipairs({ 0, 5, 10, 15, 30, 60, -1 }) do
		holds[#holds + 1] = { value = seconds, text = (seconds == 0 and "No time (move on)") or (seconds < 0 and "Until I move on")
			or (seconds .. " seconds") }
	end
	local holdDropdown = UI.CreateDropdown(dungeons, holds, function(v) return (db.holdKilled or 0) == v end, function(v)
		db.holdKilled = v
	end, 140, 20)
	holdDropdown:SetPoint("LEFT", holdLabel, "RIGHT", 8, 0)
	UI.AttachHookTooltip(holdDropdown, "How long the Guide Me window keeps a boss you just killed up, with what it dropped, "
		.. "before moving on to the next one. Targeting or pulling another boss moves on sooner.\n\n"
		.. "Until I move on: it stays until you use the arrows, target a boss or pull one.")
	UI.CreateOptionCheckbox(dungeons, 10, -154, "Click a boss's portrait to target it", db.clickTarget, function(checked)
		db.clickTarget = checked
		API.RefreshGuideWindow()
		layout()
	end, "The portrait in the Guide Me window targets that boss when it's in sight. "
		.. "Changes wait until you're out of combat; mid-fight it keeps the boss it had.")
	local markLabel = UI.CreateLabel(dungeons, "And mark it with", "GameFontHighlightSmall")
	markLabel:SetPoint("TOPLEFT", 40, -186)
	local marks = { { value = 0, text = "No marker" } }
	for i, name in ipairs({ "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }) do
		marks[#marks + 1] = { value = i, text = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i .. ":14|t " .. name }
	end
	local markDropdown = UI.CreateDropdown(dungeons, marks, function(v) return (db.clickMark or 0) == v end, function(v)
		db.clickMark = v
		API.RefreshGuideWindow()
	end, 140, 20)
	markDropdown:SetPoint("LEFT", markLabel, "RIGHT", 8, 0)
	UI.AttachHookTooltip(markDropdown, "Puts this marker on the boss when you click its portrait. "
		.. "If the boss already has it, the click takes it off, the way the game's own /tm does.")
	local ping
	if canPing then
		ping = UI.CreateOptionCheckbox(dungeons, 34, -206, "And ping it", db.clickPing, function(checked)
			db.clickPing = checked
			API.RefreshGuideWindow()
		end, "An attack ping on the boss for your group, when you click its portrait.")
	end
	-- the marker and ping only matter while clicking targets
	local function clickParts(shown)
		markLabel:SetShown(shown)
		markDropdown:SetShown(shown)
		if ping then
			ping:SetShown(shown)
			ping.label:SetShown(shown)
		end
	end
	dungeons.height = function()
		if not db.clickTarget then
			return 178
		end
		return canPing and 242 or 218
	end

	local look = UI.CreateSectionBox(page, y, 92, "Icons view")
	look.height = 92
	UI.CreateOptionCheckbox(look, 10, -30, "Show boss portraits", db.portraits, function(checked)
		db.portraits = checked
		L.Changed()
	end, "Each boss's own face over its loot. Off, they show the journal's icon instead.")
	UI.CreateOptionCheckbox(look, 10, -54, "Show dungeon banners", db.banners, function(checked)
		db.banners = checked
		L.Changed()
	end, "Each dungeon's loading screen art above its bosses, when listing several dungeons. "
		.. "Worth Preparing's own \"dungeon art\" option turns these off too.")

	local wanted = UI.CreateSectionBox(page, y, 88, "Wanted items")
	local count = UI.CreateLabel(wanted, "", "GameFontHighlightSmall")
	count:SetPoint("TOPLEFT", 12, -36)
	UI.CreateOptionCheckbox(wanted, 10, -56, "Unstar items when you get them", db.unwantOnLoot, function(checked)
		db.unwantOnLoot = checked
		L.ApplyUnwant()
	end, "When a wanted item lands in your bags (looted, a quest reward, bought or made), it comes off your wanted list, "
		.. "with a line in your own chat window saying so.")
	UI.CreateOptionCheckbox(wanted, 10, -80, "Tell me when something I want drops", db.notifyWanted, function(checked)
		db.notifyWanted = checked
		layout()
	end, "Once per drop: when a wanted item is up for a roll or on a corpse you open, "
		.. "or, if you missed both, when someone gets it.")
	local tellParts = {
		UI.CreateOptionCheckbox(wanted, 34, -104, "With a message in the middle of the screen", db.notifyScreen, function(checked)
			db.notifyScreen = checked
		end, "Like a raid warning."),
		UI.CreateOptionCheckbox(wanted, 34, -128, "With a sound", db.notifySound, function(checked)
			db.notifySound = checked
			layout()
		end, "Pick which one beside it."),
		UI.CreateOptionCheckbox(wanted, 34, -152, "With a line in chat", db.notifyChat, function(checked)
			db.notifyChat = checked
		end, "In your own chat window, as a record. Worth Preparing's \"Show messages in chat\" option turns this off too."),
		UI.CreateOptionCheckbox(wanted, 34, -176, "By pulsing what drops in the Guide Me window", db.notifyFlash, function(checked)
			db.notifyFlash = checked
		end, "Every item that drops gets a pulsing border in the Guide Me window for a few seconds, so you can see what fell. "
			.. "Not while the window is folded or closed."),
	}
	local soundOptions = {}
	for _, sound in ipairs(L.SOUNDS) do
		soundOptions[#soundOptions + 1] = { value = sound.key, text = sound.label }
	end
	local soundDropdown = UI.CreateDropdown(wanted, soundOptions, function(v) return db.notifySoundKey == v end, function(v)
		db.notifySoundKey = v
		L.PlayWantedSound(v)
	end, 130, 20)
	soundDropdown:SetPoint("LEFT", tellParts[2].label, "RIGHT", 10, 0)
	UI.AttachHookTooltip(soundDropdown, "Plays it when you pick one, so you can hear it.")
	wanted.height = function()
		return db.notifyWanted and 206 or 108
	end
	local clear = UI.CreateButton(wanted, "Clear", 80, 22, function() StaticPopup_Show("WPREPLOOT_CLEAR_WANTED") end,
		"Unstar everything this character wants. Other characters keep theirs.")
	clear:SetPoint("TOPRIGHT", -10, -30)
	function L.RefreshOptions()
		local n = L.WantedCount()
		count:SetText(n == 0 and "This character doesn't want anything yet. Star items in the Loot tab."
			or (n == 1 and "This character wants 1 item." or ("This character wants " .. n .. " items.")))
		clear:SetEnabled(n > 0)
	end
	wanted:SetScript("OnShow", L.RefreshOptions)
	L.RefreshOptions()

	local reset = UI.CreateSectionBox(page, y, 64, "Danger Zone")
	reset.height = 64
	if reset.titleText then
		reset.titleText:SetTextColor(1, 0.4, 0.4)
	end
	local resetButton = UI.CreateButton(reset, "Reset the Loot tab", 150, 22, function() StaticPopup_Show("WPREPLOOT_RESET_TAB") end,
		"Filters, view, columns and their widths, groups and sort go back to how they started. Wanted items stay.")
	resetButton:SetPoint("TOPLEFT", 10, -30)
	local resetOptions = UI.CreateButton(reset, "Reset options", 120, 22, function() StaticPopup_Show("WPREPLOOT_RESET_OPTIONS") end,
		"Every option on this page and the Guide Me window's loot filter go back to their defaults. "
			.. "Wanted items and the Loot tab stay. Reloads your UI.")
	resetOptions:SetPoint("LEFT", resetButton, "RIGHT", 8, 0)

	local about = UI.CreateLabel(page, "Worth Preparing: Loot " .. L.Version() .. ". Loot comes live from ForeverDungeonJournal.", "GameFontDisableSmall")

	-- stacked top to bottom; reruns when a section grows or shrinks
	function layout()
		clickParts(db.clickTarget)
		for _, check in ipairs(tellParts) do
			check:SetShown(db.notifyWanted)
			check.label:SetShown(db.notifyWanted)
		end
		soundDropdown:SetShown(db.notifyWanted and db.notifySound)
		local top = -2
		for _, box in ipairs({ dungeons, look, wanted, reset }) do
			local height = type(box.height) == "function" and box.height() or box.height
			box:ClearAllPoints()
			box:SetPoint("TOPLEFT", 12, top)
			box:SetPoint("TOPRIGHT", -12, top)
			box:SetHeight(height)
			top = top - height - 6
		end
		about:ClearAllPoints()
		about:SetPoint("TOPLEFT", 14, top - 6)
		about:SetPoint("RIGHT", -14, 0)
		page:SetHeight(-top + 40)
		return -top + 40
	end
	return layout()
end

API.RegisterOptions({ id = "loot", label = "Loot", addon = ADDON, build = build })
