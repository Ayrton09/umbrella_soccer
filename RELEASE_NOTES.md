# Umbrella Soccer 1.4.0

New versions of both maps, balls that stay above the pitch, and a cleaner draft.

## Changes

- **Players nobody picked go to spectator.** When the draft ends, only the drafted teams stay on the pitch.
- **Balls sink far less.** The Trionda and the Argentum have a new collision shape: in the same test the Trionda went under the pitch 3 times in 4,868 kicks, against 25 in 4,627 before.
- **`ka_soccer_maradona_v2`:** the corrected Argentum, a working radar, a photo of Diego on the screen, and a round centre circle and penalty arcs.
- **`ka_soccer_world_cup_2026_v2`:** the corrected Trionda, a working radar, round pitch lines without the dark edge, artificial turf instead of the strip of dirt, an "Umbrella Soccer" wall sign, and no tournament posters on the walls.

The pitch, goals and boundaries of both maps keep the same measures. The full list is in `CHANGELOG.md`.

## Upgrading from 1.3.0

- **Upload the new maps to the server and to FastDL**, and change the map names in your map cycle and menus. The old maps still work and can stay, but they keep the old ball.
- **Saved marks go by map name.** Mark the goalkeeper areas, penalty spots and waiting spots again on the new maps, or copy the old map's section under the new name in `addons/sourcemod/configs/umbrella_soccer_gk_areas.cfg` and `umbrella_soccer_penalty_spots.cfg`.
- **Restart the server** so it loads the new ball collision.
- The settings, the translations and the ranking database do not change.

## Known issue: crash after the December 15, 2026 CS:S update

SourceMod's `CS_SetTeamScore`, which this plugin uses, crashes the server when a soccer map loads if SourceMod's gamedata is out of date.

- **32-bit, Linux and Windows:** fixed in SourceMod 1.12 build 7268. On an older build, update `addons/sourcemod/gamedata/sm-cstrike.games/game.css.txt`.
- **64-bit:** not fixed in SourceMod yet at the time of this release.

## Assets

- `umbrella_soccer-1.4.0-server.zip`: server package for the `cstrike` folder.
- `umbrella_soccer-1.4.0-fastdl.zip`: web-host package for FastDL.

## Installation

Extract `umbrella_soccer-1.4.0-server.zip` into the server `cstrike` folder, overwriting, and restart the server.

Extract `umbrella_soccer-1.4.0-fastdl.zip` into the root folder used by `sv_downloadurl`.

## Build

- Compiled with SourcePawn 1.12.0.7265, no warnings.
- SHA256 (`umbrella_soccer.smx`): `94B109F86CBE2761F799EC96F4748AD258615F226D394DA90434C7D358FCC655`
