# Zygor Leveling Dungeons

A small add-on for **WoW Forever** that adds optional dungeon steps to Zygor's leveling guides.

At the end of a leveling guide it offers the dungeons that fit your level, preferably in a guide for the zone where the dungeon is. It can also add steps to pick up dungeon quests along the way.

Zygor's own guide files are not changed: the add-on adjusts the guide text in memory before Zygor reads it, so a Zygor update does not undo it. With the add-on disabled, Zygor runs exactly as shipped.

## Commands

| Command | Effect |
|---|---|
| `/zld` | Show the status and the commands |
| `/zld on` / `/zld off` | Show or hide all dungeon steps |
| `/zld pickups on` / `/zld pickups off` | Pick up dungeon quests along the way, or not |
| `/zld list` | Where each dungeon is offered |
| `/zld pickups` | Where you can pick up dungeon quests along the way |

Endgame dungeons (minimum level 58 and up) are not offered.

Dungeons that make no sense for your faction are skipped: Ruins of Lordaeron, Wailing Caverns and Ragefire Chasm for Alliance; Hall of Thanes and The Stockade for Horde. Hall of Thanes is offered at the end of Darkshore (15-18), since the route then passes through Ironforge.

## Requirements

- Zygor Guides Viewer (Forever): `ZygorGuidesViewerForever`

## Install

Copy the `ZygorLevelingDungeons` folder into `World of Warcraft\_forever_\Interface\AddOns\`, then restart the game.
