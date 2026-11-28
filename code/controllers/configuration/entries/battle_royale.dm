// Battle Royale settings. See the BATTLE ROYALE section of config/game_options.txt.

/// Ships allowed in the round. Each line is the file name of a ship map (without .dmm), e.g. "independent_rhode".
/datum/config_entry/str_list/br_ship_pool

/// Fewest ships (teams) a round can start with. With fewer ready players than this the round stays in the lobby.
/datum/config_entry/number/br_min_ships
	config_entry_value = 2
	integer = TRUE
	min_val = 1

/// Most ships a round can have.
/datum/config_entry/number/br_max_ships
	config_entry_value = 8
	integer = TRUE
	min_val = 1

/// Crew size the mode aims for when it decides how many ships to spawn.
/datum/config_entry/number/br_target_crew
	config_entry_value = 4
	integer = TRUE
	min_val = 1

/// Credits on every ship's account at roundstart, so every team starts with the same budget.
/datum/config_entry/number/br_starting_funds
	config_entry_value = 5000
	integer = TRUE
	min_val = 0

/// Minutes after roundstart before the first sensor sweep reveals ship positions.
/datum/config_entry/number/br_grace_period
	config_entry_value = 30
	min_val = 0

/// Minutes after roundstart during which new players may still join a ship. 0 forbids late joining.
/datum/config_entry/number/br_latejoin_window
	config_entry_value = 15
	min_val = 0

/// Minutes between sensor sweeps once the grace period ends.
/datum/config_entry/number/br_sweep_interval
	config_entry_value = 15
	min_val = 1

/// Each sweep shortens the gap to the next one by this many minutes...
/datum/config_entry/number/br_sweep_interval_step
	config_entry_value = 2
	min_val = 0

/// ...but never below this many minutes.
/datum/config_entry/number/br_sweep_interval_min
	config_entry_value = 3
	min_val = 1

/// Minutes until the round ends regardless; the team with the most living crew wins. 0 disables the limit.
/datum/config_entry/number/br_time_limit
	config_entry_value = 180
	min_val = 0

/// Bot crews are added until the round has this many crews, players included. 0 disables bots.
/datum/config_entry/number/br_fill_crews
	config_entry_value = 4
	integer = TRUE
	min_val = 0

/// NPCs on each bot crew's ship.
/datum/config_entry/number/br_bot_crew_size
	config_entry_value = 4
	integer = TRUE
	min_val = 1

/// Side of the single overmap sector, in grid squares. 0 keeps the normal several-sector overmap.
/datum/config_entry/number/br_sector_size
	config_entry_value = 40
	integer = TRUE
	min_val = 0
	max_val = 100

/// Minutes after roundstart before the safe zone first shrinks.
/datum/config_entry/number/br_zone_start
	config_entry_value = 30
	min_val = 0

/// Minutes between the starts of the storm's advances.
/datum/config_entry/number/br_zone_interval
	config_entry_value = 10
	min_val = 1

/// Seconds between the storm's one-square steps while it closes in on the next zone. 0 closes in at once.
/datum/config_entry/number/br_zone_step
	config_entry_value = 5
	min_val = 0

/// Minutes of notice before the storm first moves, when the first zone is announced. Later zones are announced as soon as the storm stops.
/datum/config_entry/number/br_zone_warning
	config_entry_value = 5
	min_val = 0

/// Each shrink keeps this percentage of the zone's radius.
/datum/config_entry/number/br_zone_shrink_percent
	config_entry_value = 70
	integer = TRUE
	min_val = 10
	max_val = 95

/// The zone never shrinks below this radius, in grid squares.
/datum/config_entry/number/br_zone_min_radius
	config_entry_value = 1
	integer = TRUE
	min_val = 0

/// Planets and other points of interest in the single big sector. 0 scales the sector's normal count by area.
/datum/config_entry/number/br_sector_planets
	config_entry_value = 14
	integer = TRUE
	min_val = 0
	max_val = 40

/// Weight of weak energy signals (space ruins, the richest points of interest), as a percentage of the sector's normal weight.
/datum/config_entry/number/br_signal_weight_percent
	config_entry_value = 25
	integer = TRUE
	min_val = 0
	max_val = 100

/// Minutes a ship may stay docked at a planet before a planetary storm starts wrecking it. 0 disables the limit.
/datum/config_entry/number/br_planet_stay
	config_entry_value = 15
	min_val = 0

/// Minutes after leaving a planet during which coming back to it continues the old timer instead of starting a new one.
/datum/config_entry/number/br_planet_memory
	config_entry_value = 15
	min_val = 0

/// Minutes the ships found by a sensor sweep stay on the sector map.
/datum/config_entry/number/br_map_ship_time
	config_entry_value = 3
	min_val = 0

/// Most players in a crew picked in the lobby. 1 or less turns lobby crews off.
/datum/config_entry/number/br_lobby_crew_max
	config_entry_value = 4
	integer = TRUE
	min_val = 0

/// Most bounties on crews open at once; one is posted at every sensor sweep. 0 turns bounties off.
/datum/config_entry/number/br_bounty_max
	config_entry_value = 2
	integer = TRUE
	min_val = 0

/// Credits a bounty pays...
/datum/config_entry/number/br_bounty_reward
	config_entry_value = 3000
	integer = TRUE
	min_val = 0

/// ...plus this many for each target crew member alive when it was posted.
/datum/config_entry/number/br_bounty_per_head
	config_entry_value = 1000
	integer = TRUE
	min_val = 0
