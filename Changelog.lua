local _, L = ...

-- mirrors CHANGELOG.md, newest first. the game can't read that file
L.CHANGELOG = {
	{
		version = "0.2.3", date = "2026-12-12", shipped = true,
		sections = {
			{ heading = "Fixed", items = {
				"In Scarlet Monastery, entering a wing by a door you hadn't used before could keep the last wing's run (its kills and drops), even once the right bosses showed. It now starts a new run as soon as it knows the wing. Needs Worth Preparing 0.5.3 or newer.",
			}},
		},
	},
	{
		version = "0.2.2", date = "2026-12-12", shipped = true,
		sections = {
			{ heading = "Fixed", items = {
				"In Scarlet Monastery, the Mini Panel could show the bosses of the last wing you were in (the Graveyard's while you were in the Library) until you pulled a boss. Going into another wing now starts a new run there. Needs Worth Preparing 0.5.2 or newer.",
			}},
		},
	},
	{
		version = "0.2.1", date = "2026-12-06", shipped = true,
		sections = {
			{ heading = "Added", items = {
				"Star items for your other characters: the Loot tab follows the character picked at the top right of Worth Preparing's window (or a Roster cell you click). Their stars, \"Wanted only\", \"Usable by: Me\", \"Around my level\" and \"Ready to run\" all answer for them. Live, the Mini Panel and drop alerts stay with the character you're playing. Needs Worth Preparing 0.5.1 or newer.",
			}},
			{ heading = "Changed", items = {
				"Usable by can fade what the class can't use instead of hiding it, with the reason (an armor or weapon type, or a recipe's profession) in red: \"Fade them\" in its menu. Starred items never fade.",
				"Trash items in Icons view show their slot and type like everything else, then the mob that drops them when the journal names one, or how rarely they drop (\"very rare drop\") when it says.",
				"Slot, Type, Quality, From, Usable by, View and the Mini Panel's Filter open their menu below the button, like a dropdown, and a second click closes it. Usable by stays open while you change several things in it.",
			}},
			{ heading = "Fixed", items = {
				"A boss could show as killed when something on its loot list dropped elsewhere, recipes most of all (they drop more widely than listed). Loot now only counts a drop as a kill for an item no other boss lists, in any dungeon, and never for a recipe.",
				"A wanted item that several bosses list now gets its drop alert even before any of them is down.",
				"Boss kills are noticed more often: Loot now reads the experience line in chat when a boss dies.",
				"Pulling a boss Loot had only guessed was dead (from its loot) no longer starts the run over and loses your real kills. The guess is dropped instead.",
				"A boss you just killed, the last one most of all, could move on right away instead of staying up to show what dropped.",
			}},
		},
	},
	{
		version = "0.2", date = "2026-12-05", shipped = true,
		sections = {
			{ heading = "Highlights", items = {
				"Inside a dungeon, the bosses and their loot are two pieces of Worth Preparing's new Mini Panel, with their settings right where you arrange them.",
				"Bigger boss portraits, and every boss fits: the small portraits wrap instead of dropping off the end.",
				"Start over now restarts every add-on that tracks your run, from the Mini Panel's title bar.",
				"A star marks the quest rewards you want.",
			}},
			{ heading = "Added", items = {
				"A star marks the quest rewards you want, when you accept or hand in a quest and in your quest log and map, so you know which one to pick. If you already had Loot, it starts off: turn it on under Options, Loot, Wanted items.",
				"List view's item icons have a border in the item's quality color, like the cards in Icons view.",
				"The bosses row has bigger portraits, with a Compact checkbox for the smaller one from before: in Worth Preparing's Options, Mini Panel, click the bosses. If you already had Loot, you keep Compact.",
				"Pick what clicking a small boss portrait does: show that boss's loot, or target it (Worth Preparing's Options, Mini Panel, click the bosses). Showing the loot hides the arrows, since the portraits do the same job. New installs show the loot; if you already had Loot, it keeps doing what it did.",
				"Turn off the bosses row's count of bosses killed (\"1 of 10 down\"): Bosses killed, in the same place.",
				"Worth Preparing: Runs can see which drops you had starred, so it can mark the ones you wanted (for add-on authors: API.md).",
				"Pick how big the Mini Panel's loot icons are, wanted items and other drops each on their own: in Worth Preparing's Options, Mini Panel, click the loot.",
			}},
			{ heading = "Changed", items = {
				"Guide Me's small window is now called the Mini Panel, and Loot shows two pieces in it: the bosses, and the boss's loot. Each can be hidden on its own, and Worth Preparing's Options, Mini Panel, moves them around among other add-ons' pieces.",
				"The arrows that step through the bosses sit in the bosses' row, and the loot has its own heading with Filter and Open, so the button bar along the bottom is gone.",
				"The loot has room for a row of wanted items and a row of other drops at the icon sizes you pick, so the Mini Panel grows to fit them.",
				"While the bosses row shows, the loot drops its \"Loot from\" line, so the list starts one line higher.",
				"The boss's portrait click, marker and ping moved to Worth Preparing's Options, Mini Panel: click the bosses to see them.",
				"If you had turned off \"Show loot in the Guide Me window\", Loot's pieces start hidden.",
				"Start over moved to the Mini Panel's title bar (the arrow, top left), and it now restarts every add-on that tracks your run at once.",
				"Loot inside dungeons needs Worth Preparing 0.5 or newer. With an older one, the Loot tab still works and Loot asks you to update.",
			}},
			{ heading = "Fixed", items = {
				"Item icons have a clean, sharp border in their quality color, and the icon no longer pokes out past it.",
				"Small boss portraits that didn't fit across the bosses row were left out. They now wrap onto more lines, and the row grows to fit.",
			}},
		},
	},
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
