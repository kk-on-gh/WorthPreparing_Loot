local ADDON, L = ...
local API = L.API()
if not API or not API.RegisterTour then
	return
end

-- Worth Preparing's tour engine: tab, target (registered in LootTab.lua), page/box for Options.
-- A target that isn't on screen (no star with an empty list) centers the box, so each text stands alone.

local LOOT = {
	tab = "loot", target = "loot.list", side = "center",
	title = "Loot",
	text = "Everything a dungeon gives: what its bosses, rare spawns and trash drop, and its quests' rewards, "
		.. "from DungeonJournal.\n\nHover an item for its full tooltip, Shift-click to link it, Ctrl-click to try it on, "
		.. "right-click for more.",
}

local WHICH = {
	tab = "loot", target = "loot.scope", side = "below",
	title = "Which dungeons",
	text = "One dungeon (the one open in the Dungeons tab), the ones around your level, the ones Worth Preparing says "
		.. "you're ready to run, or all of them at once.",
}

local SEARCH = {
	tab = "loot", target = "loot.search", side = "below",
	title = "Search",
	text = "Type item names, bosses, mobs, slots, types or stats. Every word has to match, and part of a word is enough:\n\n"
		.. "- \"leather hands\": leather gloves\n"
		.. "- \"neck spirit\": necklaces with Spirit\n"
		.. "- \"5 spi\" or \"spirit5\": a number before or after a stat means at least that much\n"
		.. "- \"15 heal\", \"5 sp\", \"2mp5\": healing, spell power, mana per 5 seconds\n"
		.. "- \"5 int, 5 agi\": a comma means or\n"
		.. "- \"cobrahn\": everything that boss drops",
}

local FIND = {
	tab = "loot", target = "loot.filters", side = "below",
	title = "Narrow it down",
	text = "Filter by slot, type, quality, where it drops and who can use it. Shift-click a filter entry to show only that one.\n\n"
		.. "\"Usable by: Me\" also counts your level and your professions.",
}

local WANT = {
	tab = "loot", target = "loot.star", side = "right", also = "loot.wanted", alsoSide = "below",
	title = "Want it? Star it",
	text = "Click an item's star (or right-click it, Want this) and Loot keeps watch for you:\n\n"
		.. "- Inside that dungeon, the Guide Me window puts it first under its boss.\n"
		.. "- When it drops, you're told: a sound, a chat line, and it pulses in the Guide Me window.\n"
		.. "- Once it's in your bags, its star clears itself.\n\n"
		.. "\"Wanted only\" lists just your stars: your wish list. Stars are kept per character.",
}

local WISHLIST = {
	tab = "loot", target = "loot.wanted", side = "below",
	title = "Your wish list",
	text = "Tick \"Wanted only\" with All dungeons picked and you can see at a glance which runs have something "
		.. "for you, and from which boss.",
}

local VIEW = {
	tab = "loot", target = "loot.view", side = "below",
	title = "List or Icons",
	text = "Big item cards under each boss's portrait, or a table to sort with columns you can resize. "
		.. "View picks the groups, columns and sort order.",
}

local INSIDE = {
	tab = "options", page = "loot", box = "In dungeons", side = "below",
	title = "Inside a dungeon",
	text = "Guide Me's small window shows the next boss and what it drops, your wanted items first. Its portraits "
		.. "cross off each boss as it falls; click one to target that boss, and the arrows step through their loot.\n\n"
		.. "Live turns the Loot tab to the dungeon you're in, with the bosses you've killed and what they dropped.",
}

local TOLD = {
	tab = "options", page = "loot", box = "Wanted items", side = "below",
	title = "When it drops",
	text = "Pick how you're told: a sound (five to choose from), a chat line, a pulse in the Guide Me window, and a "
		.. "message in the middle of the screen if you like.\n\n"
		.. "It tells you once per drop: when it's up for a roll or on a corpse you open, or when someone gets it.",
}

-- inside Worth Preparing's own tour, for newcomers
local BASICS = { LOOT, WHICH, SEARCH, FIND, WANT, INSIDE }

-- offered once to people who had Worth Preparing before Loot, and the v0.1 button in About
local INTRO = {
	{
		title = "Worth Preparing: Loot",
		text = "A quick look at what Loot adds to Worth Preparing: every dungeon's loot, and a wish list that keeps "
			.. "watch while you run.\n\nLeave any time with the X or Escape.",
	},
	LOOT, WHICH, SEARCH, FIND, WANT, WISHLIST, VIEW, INSIDE, TOLD,
	{
		tab = "loot",
		title = "That's Loot",
		text = "Its patch notes sit with Worth Preparing's on the About tab, and this tour is there too.\n\nGood hunting!",
	},
}

API.RegisterChangelog({ id = "loot", label = "Loot", addon = ADDON, entries = L.CHANGELOG })
API.AddTourSteps("basics", BASICS, "about.tours")
API.RegisterTour("loot:intro", INTRO, true)
API.RegisterTour("loot:v0.1", INTRO)
