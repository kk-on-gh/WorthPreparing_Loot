local _, L = ...

-- mirrors CHANGELOG.md, newest first. the game can't read that file
L.CHANGELOG = {
	{
		version = "0.1.2", date = "2026-12-01", shipped = true,
		sections = {
			{ heading = "Added", items = {
				"Boss and rare levels, from Dungeon Journal, show beside each boss's item count in both views.",
			}},
			{ heading = "Changed", items = {
				"Dungeon and boss rows spell out their item count, \"(17 items)\", instead of a bare number.",
				"Text cut off with \"...\" (a card's name or the line under it, a list column) shows in full when you hover it.",
			}},
		},
	},
	{
		version = "0.1.1", date = "2026-11-30", shipped = true,
		sections = {
			{ heading = "Changed", items = {
				"Stat search also takes the number first, with or without a space: \"5 spi\", \"10mp5\", \"7 ag\". A stat now matches from the start of its name, so \"ag\" finds Agility and not weapon damage.",
				"Stat search knows short names: \"sp\" (spell power), \"ap\", \"mp5\" and \"hp5\". Spell power also counts when you search for healing or spell damage, so \"5 heal\" finds items that say \"damage and healing\".",
				"A comma in the search means or: \"5 int, 5 agi\" lists items with either, \"leather hands, mail feet\" lists both kinds.",
			}},
		},
	},
	{
		version = "0.1", date = "2026-11-29", shipped = true,
		sections = {
			{ heading = "Added", items = {
				"A Loot tab in Worth Preparing's window: everything each dungeon's bosses, rare spawns and trash drop, plus its quests' rewards, from DungeonJournal's loot data.",
				"One dungeon (the one open in the Dungeons tab), the dungeons around your level, the ones Worth Preparing says you're ready to run, or all of them at once.",
				"Search across item names, bosses, mobs, slots, types and stats. Every word has to match, so \"neck spirit\" finds necklaces with Spirit. Add a number for at least that much: \"spirit5\", \"int3\", \"mp52\" (mana per 5 seconds).",
				"Filters for slot, type, quality, where it's from, and which class can use it. \"Me\" also counts your level for mail and plate, and only lists recipes for professions you have. Shift-click a filter entry to show only that one.",
				"Two views: List, a table you can sort with columns you can resize and hide, and Icons (the default), big item cards under each boss's portrait, with each dungeon's art as a banner. With several dungeons listed, each one folds away like a boss does, in both.",
				"Group by boss or dungeon, or not at all, and sort by anything.",
				"Star items you want, kept per character, and list only those. When one lands in your bags, it comes off the list (a setting).",
				"When something you want drops, a sound and a chat line say so, once per drop, and what dropped pulses in the Guide Me window. Pick from five sounds. A message in the middle of the screen can join them. Each can be turned on or off.",
				"Inside a dungeon, Guide Me's small window shows the next boss and what it drops, your wanted items first, with a Filter for the rest. It goes by the boss you target, then Forever Dungeon Routes' route if you have it, then the journal's order; a row of tiny portraits shows every boss and rare, crossed out once they're down, with a green check when they all are (a boss you just killed stays up for 30 seconds, or as long as you like, to show what dropped); click one to target it, and step through their loot with the arrows. Click the boss's portrait to target it, and optionally mark and ping it. Open takes you to the Loot tab. Closed the window? \"Show loot window\" on the Loot tab brings it back.",
				"Live: inside a dungeon, the Loot tab shows that dungeon with the bosses you've killed marked and what they dropped (and who got it). On as you enter, a click to turn off, and it pulses while it's on.",
				"A dungeon reset starts the run over: when you reset it, when someone in your group who also has Loot does, when you come back more than 30 minutes after leaving, or when you pull a boss that was already down. \"Start over\" in the Filter menu does it by hand.",
				"Settings under Options, Loot, with a Danger Zone to reset the Loot tab or the options.",
				"A short tour of what Loot adds, offered once (and part of Worth Preparing's own tour for newcomers). Loot's patch notes sit with Worth Preparing's on the About tab.",
				"Hover an item's icon for the full tooltip, Shift-click it to link it, Ctrl-click to try it on. Right-click anywhere on an item for more.",
			}},
		},
	},
}
