# Worth Preparing: Loot

Know what's in there before you go in, and know when it drops.

<iframe src="https://www.youtube.com/embed/JcfuLiwfil8" width="840" height="471" allowfullscreen="allowfullscreen"></iframe>

**Worth Preparing: Loot** adds a Loot tab to Worth Preparing: everything every dungeon gives, to search and filter, plus **a wish list that keeps watch for you while you run.**

Worth Preparing gets me ready to go in. Once I was ready, the next question was always "what's in there for me?", and then, halfway through the run, "wait, was that the boss with the bracers?" So this plugin answers that. Star the things you want, and it takes care of the rest: it shows you which boss has them as you go, tells you when one drops, and clears the star once it's in your bags.

_**<span style="color:#E67E23;">[Worth Preparing](https://www.curseforge.com/wow/addons/worth-preparing) and [Dungeon Journal](https://www.curseforge.com/wow/addons/dungeonjournal) are both required.</span>**_

## Installation

Drop the `WorthPreparing_Loot` folder into your `Interface/AddOns` directory, or install it with CurseForge or any CurseForge-compatible addon manager. You'll need Worth Preparing and DungeonJournal installed too (see "What you need" below).

See [CHANGELOG.md](CHANGELOG.md) for release notes.

## License

GPL-3.0. See [LICENSE](LICENSE).

## The short version

* **Browse:** every boss, rare spawn and trash drop, plus quest rewards, for one dungeon, the ones around your level, the ones you're ready to run, or all of them.
* **Want it? Star it.** Your stars are your wish list, kept per character.
* **Inside:** Worth Preparing's Mini Panel shows the next boss and what it drops, your wanted items first.
* **When it drops,** you'll know. Once it's in your bags, the star clears itself.

## What it does

**The Loot tab**

![image](https://cdn.jsdelivr.net/gh/kk-on-gh/WorthPreparing_Loot-Media@master/gifs/loot-tab.gif)

* A new tab in Worth Preparing's window, so there's no extra window to keep track of.
* Pick which dungeons to list: the one open in the Dungeons tab, the ones around your level, the ones Worth Preparing says you're ready to run, or all of them.
* A search box that takes item names, bosses, mobs, slots, types and stats. Every word has to match, so "leather hands" finds leather gloves and "neck spirit" finds necklaces with Spirit. Put a number before or after a stat for at least that much: "5 spi", "spirit5", "7 agi", or "2mp5" for 2 or more mana per 5 seconds. Short names work too: "15 heal", "5 sp", "ap", "hp5". A comma means or: "5 int, 5 agi" lists items with either.

![image](https://cdn.jsdelivr.net/gh/kk-on-gh/WorthPreparing_Loot-Media@master/gifs/search.gif)

* Filters for slot, type, quality, where it drops (bosses, rares, trash, quest rewards) and who can use it. "Usable by: Me" also counts your level for mail and plate, and only lists recipes for professions you have. Shift-click a filter entry to show only that one.
* Two views: **Icons**, big item cards under each boss's portrait with each dungeon's art as a banner, and **List**, a table you can sort, with columns you can resize and hide.

![image](https://cdn.jsdelivr.net/gh/kk-on-gh/WorthPreparing_Loot-Media@master/gifs/list.gif)

* Group by boss or by dungeon, or not at all. With several dungeons listed, each one folds away like a boss does.
* Hover an item's icon for the full tooltip, Shift-click to link it, Ctrl-click to try it on. Right-click anywhere on it for more: want it, link it, show only that dungeon, or open the dungeon in the Dungeons tab.

**The wish list**

![image](https://cdn.jsdelivr.net/gh/kk-on-gh/WorthPreparing_Loot-Media@master/gifs/stars.gif)

* Click an item's star to want it. Stars are kept per character: pick another one at the top right of Worth Preparing's window to star items for them.
* Tick "Wanted only" to list just your stars. Pick All dungeons too, and you can see at a glance which runs have something for you, and from which boss.

![image](https://cdn.jsdelivr.net/gh/kk-on-gh/WorthPreparing_Loot-Media@master/Screenshots/wanted.png)

* When something you want drops, you're told once: a sound (five to pick from), a chat line, and a pulse on the item in the Mini Panel. A message in the middle of the screen can join them. Each one can be turned on or off.
* It counts the drop when the item is up for a roll, on a corpse you open, or, if you missed both, when someone gets it.
* Once a wanted item lands in your bags (looted, a quest reward, bought or made), its star clears itself, with a line in chat saying so.

**Inside a dungeon**

![image](https://cdn.jsdelivr.net/gh/kk-on-gh/WorthPreparing_Loot-Media@master/gifs/inside.gif)

* Worth Preparing's Mini Panel (Guide Me's small window, which pauses while you're inside) shows the next boss and what it drops, your wanted items first. The bosses and their loot are two pieces you can hide or move on their own, and you pick how big the loot icons are and whether the bosses row is compact. Its Filter button picks what else shows. Closed it? "Show Mini Panel" on the Loot tab brings it back.
* It follows the boss you target, then Forever Dungeon Routes' route if you have it, then the journal's order.
* A row of tiny portraits shows every boss and rare, crossed off as they fall, with a green check once they're all down. Click one to see its loot (or set it to target that boss, with arrows to step through the loot).
* A boss you just killed stays up for a bit, so you can see what it dropped.
* Click the boss's portrait to target it, and if you like, mark it and ping it for your group.
* **Live** turns the Loot tab to the dungeon you're in, with the bosses you've killed and what they dropped (and who got it). It turns on as you go in, and a click turns it off.
* A new run starts on its own: when you reset the dungeon, when someone in your group who also has Loot does, when you come back more than 30 minutes after leaving, or when you pull a boss that was already down. The arrow at the top left of the Mini Panel's title bar starts over by hand.

**Everything else**

* Its settings live on their own page under Worth Preparing's Options, with a Danger Zone to reset the Loot tab or the options on their own.
* Its patch notes sit with Worth Preparing's on the About tab, along with its own short tour.
* `/wprep debug` includes Loot's part of the report, for bug reports.

![image](https://cdn.jsdelivr.net/gh/kk-on-gh/WorthPreparing_Loot-Media@master/Screenshots/options.png)

## What you need

* **Required:** Worth Preparing 0.3 or newer, and DungeonJournal by Exehn. All of the loot comes from DungeonJournal while you play, so keep it up to date.
* **Optional:** Forever Dungeon Routes, for the boss order inside dungeons.

## A few words

Loot is brand new, so there will be rough edges. If an item shows up under the wrong boss, a drop doesn't get noticed, or you've got an idea, please tell me. Bug reports, suggestions, and pull requests are all welcome.

Huge thanks to Exehn again: every item here comes from DungeonJournal's loot data.

AI assistance helped me build this. Every part of this one was designed, played with, and reworked by me, until it did exactly what I wanted on my own runs. Hope it helps you too.
