# Last Hull

**Last Hull** is a battle royale fork of [Shiptest](https://github.com/shiptest-ss13/Shiptest), a ship-based Space Station 13 server.

Every crew gets its own ship, and every ship is hostile. Crews start with the same budget, far apart in one big sector.
They research, mine, salvage and land on planets as in Shiptest, while arming up for the fight.
A storm closes in on the sector, and sensor sweeps give away every ship's position.
Sooner or later the crews have to meet. Only one ship flies home: the last hull standing.

> Документация на русском: [BATTLE_ROYALE.md](BATTLE_ROYALE.md).

## How a round plays

- **One mode only.** Ready players are split evenly into crews. Each crew gets a different ship from a balanced pool,
  and the ships spawn as far from each other as possible. The last crew with a living member wins.
- **One big sector.** The round takes place in a single 40×40 sector with no jump points. Ships fly freely on the
  overmap, with inertia, a bow heading and turning.
- **Shrinking storm.** The safe zone shrinks in stages. The next zone is always framed on the overmap ahead of time,
  and the storm creeps towards it square by square. Outside the zone, lightning, ion pulses and meteors tear ships
  apart and a burning storm front sweeps planets, harder with every stage. Green chevrons point back to safety.
- **Sector map.** One window shows the whole sector: planets, the storm, the next zone, your ship, and for a few
  minutes after a sensor sweep, every uncloaked ship it found.
- **Sensor sweeps.** After a grace period every surviving ship's position is broadcast, more and more often.
- **Planet timer.** A crew can't camp one planet. After 15 minutes docked, a planetary storm starts breaking the
  ship's equipment until it leaves.
- **No outposts.** There is no neutral ground. The captain carries a trade uplink and a deployable trade telepad
  to sell goods, buy supplies and take missions. The uplink survives its crew, as loot.
- **Boarding.** Grapple a ship on the same overmap square from the helm, or teleport aboard with a boarding telepad.
- **Bot crews.** Small rounds are filled up with NPC crews on their own ships, so even one player gets a fight.
- **Clear information.** A briefing window at roundstart, timers in the Status tab and on the helm, warnings before
  every sweep and shrink. Admins get a Battle Royale Panel to watch crews and move the round's timers.

Every timer and number is set in the BATTLE ROYALE section of [config/game_options.txt](config/game_options.txt).

## Running a server

Build with `BUILD.cmd` in the root folder, then start the server. To play alone on your machine, run `run_local.bat`:
it starts DreamDaemon on port 1337 and connects DreamSeeker to it. One ready player gets a round against bot crews.

General setup is unchanged from Shiptest:

- [Downloading](.github/DOWNLOADING.md)
- [Running a server](.github/RUNNING_A_SERVER.md)
- [Maps and away missions](.github/MAPS_AND_AWAY_MISSIONS.md)

## Contributing

- [Guidelines for contributors](.github/CONTRIBUTING.md)
- [Documenting your code](.github/AUTODOC_GUIDE.md)

The mode lives in [code/game/gamemodes/battle_royale/](code/game/gamemodes/battle_royale/). Its unit tests are in
[code/modules/unit_tests/battle_royale.dm](code/modules/unit_tests/battle_royale.dm).

## Credits

- [Shiptest](https://github.com/shiptest-ss13/Shiptest), the codebase this fork is built on, and everyone it credits:
  Whitesands, /tg/station, BeeStation, Oracle, Interstation, YogStation and Baystation.
- [CeladonSS13](https://github.com/CeladonSS13/Shiptest), for the free-movement overmap, its icons and the boarding telepad.

## License

All code after [commit 333c566b88108de218d882840e61928a9b759d8f on 2014/31/12 at 4:38 PM PST](https://github.com/tgstation/tgstation/commit/333c566b88108de218d882840e61928a9b759d8f) is licensed under [GNU AGPL v3](https://www.gnu.org/licenses/agpl-3.0.html).

All code before [commit 333c566b88108de218d882840e61928a9b759d8f on 2014/31/12 at 4:38 PM PST](https://github.com/tgstation/tgstation/commit/333c566b88108de218d882840e61928a9b759d8f) is licensed under [GNU GPL v3](https://www.gnu.org/licenses/gpl-3.0.html).
(Including tools unless their readme specifies otherwise.)

See LICENSE and GPLv3.txt for more details.

The TGS DMAPI API is licensed as a subproject under the MIT license.

See the footer of [code/\_\_DEFINES/tgs.dm](./code/__DEFINES/tgs.dm) and [code/modules/tgs/LICENSE](./code/modules/tgs/LICENSE) for the MIT license.

All assets including icons and sound are under a [Creative Commons 3.0 BY-SA license](https://creativecommons.org/licenses/by-sa/3.0/) unless otherwise indicated.
