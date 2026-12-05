# Worth Preparing: Loot add-on API

Other add-ons can ask Worth Preparing: Loot things through `WorthPreparingLoot.API`. Anything else Loot keeps, its saved variables included, is internal and can change in any release.

- Loot is optional for you: check that it's there before using it, and keep working without it.
- `API.version` changes only on a breaking change. New functions are added without bumping it, so check for what you need (`if api and api.IsWanted then`) instead of comparing versions.
- Every function is read-only, never errors, and is safe to call in combat.

```lua
local api = WorthPreparingLoot and WorthPreparingLoot.API
if api and api.IsWanted and api.IsWanted(itemID, 10) then
	-- this character wanted it
end
```

## Functions

| Function | What it does |
|---|---|
| `API.IsWanted(itemID, grace)` | `true` if the logged-in character has the item starred (wanted) right now, else `false`. `grace` is optional, in seconds: it also returns `true` if Loot took the item off the wanted list within the last `grace` seconds because the character got it. Before Loot has loaded its settings, it returns `false`. |

### Why grace

When a wanted item lands in the character's bags, Loot unstars it (if the player has "Unstar items when you get them" on). That happens on the bag update, which can come just before the loot chat line for the same item. An add-on that asks on the loot chat line would then see "not wanted" for an item that was wanted a moment ago. Asking with a few seconds of grace (`IsWanted(id, 10)`) covers that race. Loot keeps these times for the current session only.
