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
		.. "- Inside that dungeon, the Mini Panel puts it first in its boss's loot.\n"
		.. "- When it drops, you're told: a sound, a chat line, and it pulses in the Mini Panel.\n"
		.. "- Once it's in your bags, its star clears itself.\n\n"
		.. "\"Wanted only\" lists just your stars: your wish list. Stars are kept per character"
		.. (API.ViewingCharacter and ": pick another one at the top right to star items for them." or "."),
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

local PIECES = "Inside a dungeon, Loot adds two pieces to the Mini Panel: the bosses, crossed off as they fall, and "
	.. "what the one shown drops, your wanted items first. It shows the boss you target, else the next one along.\n\n"
	.. "Click a small portrait to see that boss's loot, or the big one to target it."
local LIVE = "\n\nOn the Loot tab, Live shows the dungeon you're in, with what's dropped so far."

local function hasPieces()
	return L.panelPieces == true
end

-- in Worth Preparing's tour, right after its own Mini Panel step (arranging, Start over)
local INSIDE = {
	tab = "options", box = "Mini Panel", side = "below", also = "loot.pieces", alsoSide = "left", when = hasPieces,
	title = "Loot in the Mini Panel",
	text = PIECES .. " Click either piece here for its settings." .. LIVE,
}

-- Loot's own tour has no Mini Panel step before it
local INSIDE_INTRO = {
	tab = "options", box = "Mini Panel", side = "below", also = "loot.pieces", alsoSide = "left", when = hasPieces,
	title = "Inside a dungeon",
	text = PIECES .. " Here, drag the pieces into the order you like and click one for its settings."
		.. (API.startOver and " The arrow at the panel's top left starts the run over, for a reset Loot didn't notice." or "")
		.. LIVE,
}

local TOLD = {
	tab = "options", page = "loot", box = "Wanted items", side = "below",
	title = "When it drops",
	text = "Pick how you're told: a sound (five to choose from), a chat line, a pulse in the Mini Panel, and a "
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
	LOOT, WHICH, SEARCH, FIND, WANT, WISHLIST, VIEW, INSIDE_INTRO, TOLD,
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

-- what's new, from 0.2.1's patch notes in About
API.RegisterTour("loot:v0.2.1", {
	{
		tab = "loot", target = "viewing", side = "below",
		when = function() return API.ViewingCharacter ~= nil end,
		title = "What's new in Loot 0.2.1",
		text = "Stars go to the character you're viewing. Pick another one here, or click their cell on the Roster tab, "
			.. "and the Loot tab answers for them: their stars, \"Wanted only\", \"Usable by: Me\", the dungeons around "
			.. "their level and the ones they're ready to run.\n\nThe footer says whose stars you're setting. Live, the Mini Panel "
			.. "and drop alerts stay with the character you're playing.",
	},
	{
		tab = "loot", target = "loot.usable", side = "below",
		title = "Fade instead of hide",
		text = "Usable by can keep what they can't use on the list, faded, with the reason in red: an armor or weapon type, "
			.. "or a profession they don't have.\n\nPick Me or a class, then \"Fade them\" in the same menu. "
			.. "Starred items never fade.",
	},
})
