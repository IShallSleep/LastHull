# Last Hull

Last Hull is a battle royale fork of [Shiptest](https://github.com/shiptest-ss13/Shiptest), the ship-based Space Station 13 server.

Every crew gets its own ship, and every other ship is an enemy. Crews start far apart in one big sector with the same
budget, then research, mine, salvage and land on planets as in Shiptest while they arm up. A storm closes in on the
sector and sensor sweeps give away where everyone is, so the crews meet sooner or later. Only the last ship with
someone alive on board wins.

> Документация на русском: [BATTLE_ROYALE.md](BATTLE_ROYALE.md).

## How a round plays

Friends can form a crew in the lobby before the round starts and get a ship together; the game splits everyone else
evenly into crews. Each crew gets a different ship from a balanced pool. Ships spawn
as far from each other as the sector allows. If there are too few players, NPC crews fill the round on their own ships,
so even a single player gets a fight.

The whole round takes place in one 40×40 sector with no jump points. Ships fly freely on the overmap with inertia and
a bow that turns. Grappling a ship on the same square from the helm pulls both ships into the same patch of space
for boarding, and the captain also carries a boarding telepad.

The safe zone shrinks in stages. The next zone is framed on the overmap well before the storm moves, and the storm
creeps towards that frame one square at a time. Outside the zone, ships get lightning, ion pulses and meteors, planets
get a burning storm front, and discharges strike next to anyone who tries to wait it out indoors. Green chevrons next
to your ship point back to safety.

After the first half hour, sensor sweeps broadcast the position of every ship that isn't cloaked, and they come more
often as the round goes on. Staying at one planet doesn't work either: after 15 minutes there, a planetary storm starts
breaking the ship's equipment.

Every sweep also posts a bounty on the strongest crew; another crew can take it and gets paid once the target is wiped
out.

There are no outposts. The captain starts with a trade uplink and a deployable trade telepad for selling goods, buying
supplies and taking missions from a contract board shared by the whole sector. The uplink stays on the captain's body
after the crew dies, so it is worth looting.

A briefing window opens at roundstart, the Status tab keeps every timer, and the helm has a sector map with the planets,
the zone and the ships the last sweep found. Admins get a Battle Royale Panel to watch the crews and move the timers.

Every timer and number is set in the BATTLE ROYALE section of [config/game_options.txt](config/game_options.txt).

## Running a server

Build with `BUILD.cmd` in the root folder, then start the server. To play alone, run `run_local.bat`. It starts
DreamDaemon on port 1337 and connects DreamSeeker to it, and a single ready player gets a round against bot crews.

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
