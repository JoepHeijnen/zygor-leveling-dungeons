# Zygor Leveling Dungeons

A small add-on for **WoW Forever** that adds optional dungeon steps to Zygor's leveling guides, and makes the route follow your level.

At the end of a leveling guide it offers the dungeons that fit your level, preferably in a guide for the zone where the dungeon is. It can also add steps to pick up dungeon quests along the way.

Zygor's own guide files are not changed: the add-on adjusts the guide text in memory before Zygor reads it, so a Zygor update does not undo it. With the add-on disabled, Zygor runs exactly as shipped.

## Skipping quests that are too low

Dungeons and rested XP make you level faster than the guide expects. The add-on then skips, automatically, the quests that are too low for your level, together with the steps that only lead to them:

- A quest is skipped when your level is 6 or more above the quest level (you would get 80% or less of its XP; up to 5 levels you get full XP). Change this with `/zld skip <number>`.
- The highest level in the quest chain that follows counts: a low quest that unlocks a quest that is still worth doing is kept. Follow-up quests that no leveling guide does are not counted.
- Zygor has no chain data for WoW Forever's own quests, so the add-on also reads chains from the guides: a `turnin A` directly followed by `accept B` in the same step means B follows A.
- A WoW Forever quest whose start of the chain you never did (skipped, or not done and not in your log) is skipped too, so the guide does not send you to an NPC who has nothing for you. Example: when *Return the Statuette* in Wetlands was skipped, the steps for *A Friend of the Family* and *The Shamed Lieutenant* are skipped as well.
- Quests in your quest log are always shown.
- Steps with something else that matters (flight path, inn, training, buying, hearthstone, level-up) stay.
- Your place in the guide does not change. Nothing is skipped until Zygor has finished loading.
- After a level-up the route is checked again.
- When a leveling guide skips something, the chat says so once per guide (and again after a level-up), for example: "14 steps (6 quests) skipped in Ashenvale & Stonetalon Mountains (22-24) because they are too low for your level." Quests you have already done do not count.

Quest levels come from QuestieDB (GPL-3.0): the WoW Forever quest XP data, Classic plus in-game traces. They are baked into `ZLD_QuestLevels.lua`, so QuestieDB is not needed.

## Commands

| Command | Effect |
|---|---|
| `/zld` | Show the status and the commands |
| `/zld on` / `/zld off` | Show or hide all dungeon steps |
| `/zld skip on` / `/zld skip off` | Skip quests that are too low for your level, or not |
| `/zld skip <number>` | How many levels above a quest before it is skipped (3-15, default 6) |
| `/zld skipped` | Which quests the current guide skips for your level |
| `/zld q <questID>` | Why a quest is shown or skipped (level, chain, quest log) |
| `/zld pickups on` / `/zld pickups off` | Pick up dungeon quests along the way, or not |
| `/zld list` | Where each dungeon is offered |
| `/zld pickups` | Where you can pick up dungeon quests along the way |

Endgame dungeons (minimum level 58 and up) are not offered.

Dungeons that make no sense for your faction are skipped: Ruins of Lordaeron, Wailing Caverns and Ragefire Chasm for Alliance; Hall of Thanes and The Stockade for Horde. Hall of Thanes is offered at the end of Darkshore (15-18), since the route then passes through Ironforge.

## Requirements

- Zygor Guides Viewer (Forever): `ZygorGuidesViewerForever`

## Install

Copy the `ZygorLevelingDungeons` folder into `World of Warcraft\_forever_\Interface\AddOns\`, then restart the game.
