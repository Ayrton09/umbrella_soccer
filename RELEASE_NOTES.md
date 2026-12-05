# Umbrella Soccer 1.2.1

Penalties closer to the house rules.

## Changes

- **The kicker starts just outside the penalty area** and runs up to the ball, instead of standing right behind it. Where a wall or a smaller pitch leaves no room, the kicker is placed closer.
- **12 seconds to kick** instead of 20. The whistle no longer opens each kick: it blows once, with 5 seconds left.
- **No penalties during a match.** They are only taken in the shootout after overtime, and outside a match for practice.
- **A failed fake is a miss:** a knife swing by the kicker near the ball (`sm_soccer_penalty_fake_distance`, 128 units) that does not touch it ends the kick.
- **Goalkeeper saves:** the goalkeeper touching the kicked ball is a save and the kick is a miss right away, even if the ball rolls in afterwards. Penalty saves and goals stay out of the points and the ranking.
- **3 seconds for the ball to go in** after the kick, instead of 5.
- The players waiting during a shootout stand farther apart. A ball knocked off the spot before the kick by anyone but the kicker is put back.

The full list is in `CHANGELOG.md`.

## Upgrading from 1.2.0

- The plugin, its sources, the translations and the cfg changed. The cfg has new penalty times and the new `sm_soccer_penalty_fake_distance`. If you edited your `cfg/sourcemod/umbrella_soccer.cfg`, keep a copy before overwriting and copy your values back, or just change `sm_soccer_penalty_shot_time` to 12, `sm_soccer_penalty_warning_time` to 5 and `sm_soccer_penalty_result_time` to 3.
- No new map, model or sound: FastDL hosts that already have 1.2.0 need nothing new.

## Assets

- `umbrella_soccer-1.2.1-server.zip`: server package for the `cstrike` folder.
- `umbrella_soccer-1.2.1-fastdl.zip`: web-host package for FastDL (same content as 1.2.0).

## Installation

Extract `umbrella_soccer-1.2.1-server.zip` into the server `cstrike` folder, overwriting, and change the map.

Extract `umbrella_soccer-1.2.1-fastdl.zip` into the root folder used by `sv_downloadurl`.

## Build

- Compiled with SourcePawn 1.12.0.7260, no warnings.
- SHA256 (`umbrella_soccer.smx`): `06E2AC9693A67C35B46A7C150659ED36473AE2635ECA76D9BC1ABF1F3099FA91`
