# Modding

Players can retune or add rooms with mods (#627). A mod is data only: no scripts run. The game never ships or
downloads third-party mods; you put them in the folder yourself.

## Clean room

A mod must not contain the original game's art, text or data. This repository never takes mod content, and the
shipped data files hold only our own designs.

## Where mods live

`user://mods/<folder>/` (on Windows `%APPDATA%\Godot\app_userdata\<project>\mods\<folder>\`). Each folder holds:

| File | Needed | What it is |
|---|---|---|
| `mod.cfg` | yes | `[mod]` with `name`, `version`, `author` (all non-empty strings) |
| `rooms.cfg` | no | rooms to override or add, in the format of `data/rooms.cfg` |
| `recipes.cfg` | no | drawing recipes, in the format of `data/recipes.cfg` |

`name` is 1 to 32 letters, digits, `_` or `-`, and unique among the mods found. Mods load in name order, so a later
mod overrides an earlier one and new kinds are appended in that order.

Settings has a Mods page: each mod found, an on/off box, and its validation errors. A mod with any error is not
loaded. Changes apply to the next new game or load, never to a tower already running.

## rooms.cfg

One `[kind]` section per room, with the keys of `data/rooms.cfg`:
`width`, `height`, `cost`, `per_unit`, `star`, `removable`, `placement`, `limit`, `limit_group`, `limit_scope`,
`people`, `rent`, `upkeep`, `upkeep_summer`, `staff`, `capacity`, `needs`, `suite`, `needs_parking`.
Types must match the shipped file (whole numbers, true/false, strings, arrays). No floats.

**Override an existing kind.** Name it and give only the keys to change; every other key keeps its value, and no
syntax removes a key, so a required key can never go missing.

```
[office]
cost=30000
```

`placement` and `limit_scope` cannot be changed on an existing kind: the sim's placement rules depend on them.

**Add a kind.** Use a new id (lower case letters, digits and `_`, starting with a letter) and `behaves_like`, which must
name a built-in kind. The new kind starts as a copy of that kind's row; your keys replace its values.

```
[noodle_bar]
behaves_like="fast_food"
display_name="Noodle Bar"
cost=60000
star=2
```

- `behaves_like` takes that kind's sim behaviour: every rule keyed on a kind name (customers, income, mood,
  synergies, fires, ...) treats the room as that kind. The mod kind has its own numbers (cost, width, star, rent,
  upkeep, people, ...), its own name and its own recipe.
- `display_name` is the name shown to the player (1 to 40 characters); without it the id is capitalised.
- `behaves_like` is only for new kinds, and cannot name another mod's kind.

**Bounds.** `cost` 0 to 100,000,000; `width` 1 to 64; `star` 1 to 5. The shipped checks apply too: known keys and types,
valid placement names, `needs` entries naming real kinds with a valid scope.

New kinds appear in the build toolbar under Mods.

## recipes.cfg

A section per kind (a built-in kind, which replaces its drawing, or a kind your mod added): `hue`, `fixed`, `repeats`,
`variants`, `suite` and the other keys described in `scripts/view/room_recipes.gd`, checked by `RoomRecipes.validate`
against the kind's width. A kind added without a recipe is drawn with its `behaves_like` kind's recipe.

## Saves

The catalogue a tower runs on is part of its input. A save records the enabled mods' names, an integer fingerprint
(a hash of the canonical loaded rows and recipes) and the kind ids the mods appended. Loading a save whose
fingerprint differs from the mods now switched on is refused, and the message names the mods it needs. A save made
without mods needs the mods off. Saves from before mods (version 74 and older) count as built-in.

A tower on mods is marked, like one that used cheats: the HUD says "Modded" and its top rank is recorded as modded.

## Limits

- A mod kind's recipe draws it in the simple graphics style; the detailed style has no scene for a new kind and falls back to the simple drawing.
- Mod kinds cannot be targeted by scenarios, which name built-in kinds.
