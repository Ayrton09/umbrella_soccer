# Umbrella Soccer 1.3.0

A new ranking, a freer penalty shootout and a final result that stays on screen.

## Changes

- **Goalkeepers and players are ranked apart.** `!top` now has best players, best goalkeepers, top scorers, assists and saves, and for matches also clean sheets, man of the match and matches won. Pick a player to see all their stats. `!rank` shows your place in both.
- **Fairer goalkeeper points.** Only real shots on goal count as saves, and a save is worth 5 points in all instead of 9.
- **The final result stays up.** The round and the score are no longer reset the moment a match or a shootout ends, but when the round ends by itself, after 15 seconds at least.
- **The kicker waits for the whistle.** They are held still for 5 seconds, then the whistle blows and they have 10 seconds to kick.
- **Players waiting during a shootout can move** around the middle of the pitch, between two walls that keep them away from the kicks.
- **Kicker orders can be corrected.** Take a kicker off the list if you picked the wrong one; nothing counts until the captain confirms.
- **Dropped players can come back.** A drafted player who disconnects during the match can rejoin their team.

The full list is in `CHANGELOG.md`.

## Upgrading from 1.2.1

- **Back up your ranking database first.** It is updated by itself on the first load and keeps everything. Old points count as player points; goalkeeper points, clean sheets and matches won count from this version on. The upgrade was tested on SQLite, not on MySQL.
- Replace the plugin and the translations together.
- If you keep your own `cfg/sourcemod/umbrella_soccer.cfg`, set `sm_soccer_penalty_shot_time` to 10 and add `sm_soccer_penalty_whistle_delay 5` and `sm_soccer_save_min_speed 350`.
- No new map, model or sound: FastDL hosts that already have 1.2.0 or later need nothing new.

## Known issue: crash after the December 15, 2026 CS:S update

SourceMod's `CS_SetTeamScore`, which this plugin uses, crashes the server when a soccer map loads if SourceMod's gamedata is out of date.

- **Linux 32-bit:** fixed in SourceMod. Make sure you have the current `addons/sourcemod/gamedata/sm-cstrike.games/game.css.txt`.
- **Windows and Linux 64-bit:** not fixed in SourceMod yet at the time of this release.

## Assets

- `umbrella_soccer-1.3.0-server.zip`: server package for the `cstrike` folder.
- `umbrella_soccer-1.3.0-fastdl.zip`: web-host package for FastDL (same content as 1.2.0).

## Installation

Extract `umbrella_soccer-1.3.0-server.zip` into the server `cstrike` folder, overwriting, and change the map.

Extract `umbrella_soccer-1.3.0-fastdl.zip` into the root folder used by `sv_downloadurl`.

## Build

- Compiled with SourcePawn 1.12.0.7265, no warnings.
- SHA256 (`umbrella_soccer.smx`): `5776AB6F04E9BEA2FCD60A24BA7E928D88188DA47F0764D7F53930CD246C16EA`
