/// Deploys two battle royale crews, checks they start apart on equal terms, then kills one crew and checks the other wins.
/datum/unit_test/battle_royale
	var/datum/game_mode/battle_royale/mode

/datum/unit_test/battle_royale/Run()
	mode = new
	var/list/pool = mode.get_ship_pool()
	TEST_ASSERT(length(pool) >= 2, "ship pool needs at least two ships, has [length(pool)]")

	var/list/keys = pool.Copy()
	mode.teams += new /datum/br_team(pool[keys[1]])
	mode.teams += new /datum/br_team(pool[keys[2]])
	mode.choose_spawn_positions()

	var/datum/br_team/team_a = mode.teams[1]
	var/datum/br_team/team_b = mode.teams[2]
	TEST_ASSERT_NOTNULL(team_a.spawn_position, "first team has no spawn position")
	TEST_ASSERT_NOTNULL(team_b.spawn_position, "second team has no spawn position")
	if(team_a.spawn_system == team_b.spawn_system)
		TEST_ASSERT(team_a.spawn_position["x"] != team_b.spawn_position["x"] || team_a.spawn_position["y"] != team_b.spawn_position["y"], "both teams got the same overmap square")

	mode.deploy_team(team_a, 1234)
	mode.deploy_team(team_b, 1234)
	TEST_ASSERT(!QDELETED(team_a.ship) && team_a.ship.shuttle_port, "first ship failed to spawn")
	TEST_ASSERT(!QDELETED(team_b.ship) && team_b.ship.shuttle_port, "second ship failed to spawn")
	TEST_ASSERT_EQUAL(team_a.ship.ship_account.account_balance, 1234, "first ship has the wrong starting funds")
	TEST_ASSERT_EQUAL(team_b.ship.ship_account.account_balance, 1234, "second ship has the wrong starting funds")
	TEST_ASSERT_NULL(team_a.ship.docked_to, "ships should start in open space, not docked")

	var/datum/job/captain = mode.pick_job(team_a)
	TEST_ASSERT_EQUAL(captain, team_a.ship.job_slots[1], "the first crew member should get the first job slot")

	var/mob/living/carbon/human/crew_a = allocate(/mob/living/carbon/human)
	var/mob/living/carbon/human/crew_b = allocate(/mob/living/carbon/human)
	crew_a.mind_initialize()
	crew_b.mind_initialize()
	crew_a.ckey = "brtestcrewa"
	crew_b.ckey = "brtestcrewb"
	mode.admin_add_to_team(crew_a, team_a)
	mode.admin_add_to_team(crew_b, team_b)

	// Trade kit: no outposts, so crews trade through a deployable pad and an uplink.
	TEST_ASSERT(!length(SSovermap.outposts), "battle royale should have no outposts")
	TEST_ASSERT(length(get_trade_market().supply_packs), "the trade market has nothing for sale")
	mode.give_trade_kit(crew_a, team_a)
	mode.give_trade_kit(crew_b, team_b)
	var/obj/item/trade_uplink/uplink_a = team_a.trade_uplink_ref?.resolve()
	var/obj/item/trade_uplink/uplink_b = team_b.trade_uplink_ref?.resolve()
	TEST_ASSERT_NOTNULL(uplink_a, "first crew got no trade uplink")
	TEST_ASSERT_NOTNULL(uplink_b, "second crew got no trade uplink")
	TEST_ASSERT(locate(/obj/item/storage/box/trade_kit) in crew_a.get_all_contents(), "first crew member got no trade kit")
	TEST_ASSERT_EQUAL(uplink_a.ship, team_a.ship, "the uplink should charge its own ship")
	TEST_ASSERT(uplink_a.ui_data(crew_a)["blockade"], "purchases should be disabled until the uplink is linked to a pad")
	var/obj/machinery/trade_pad/pad = allocate(/obj/machinery/trade_pad)
	uplink_a.link_pad(pad, crew_a)
	TEST_ASSERT(!uplink_a.ui_data(crew_a)["blockade"], "purchases should work once the uplink is linked to a pad")
	for(var/area/ship_area as anything in team_a.ship.shuttle_port.shuttle_areas)
		TEST_ASSERT(!(locate(/obj/machinery/computer/cargo) in ship_area), "ships should not carry outpost communications consoles")

	// Missions come from the sector board and are taken through the uplink; their equipment arrives on the pad.
	var/datum/mission_board/board = get_mission_board()
	TEST_ASSERT(length(board.missions), "the sector mission board offers no missions")
	var/datum/mission/mission = (locate(/datum/mission/acquire) in board.missions) || board.missions[1]
	uplink_a.mission_action(mission, crew_a)
	TEST_ASSERT(mission.accepted && mission.servant == team_a.ship, "taking a mission through the uplink failed")
	TEST_ASSERT(!(mission in board.missions), "a taken mission should leave the board")
	for(var/atom/movable/equipment as anything in mission.bound_atoms)
		TEST_ASSERT_EQUAL(get_turf(equipment), get_turf(pad), "mission equipment should arrive on the trade pad")
	mission.give_up()

	mode.deployed_at = world.time - 1 HOURS // past the late join window
	mode.gamemode_ready = TRUE

	mode.check_eliminations()
	TEST_ASSERT(!mode.round_over, "round ended while both crews were alive")
	TEST_ASSERT(mode.allow_ghost_role(crew_a, TRUE) == FALSE, "a crew member should not be allowed ghost roles")

	crew_b.death()
	mode.check_eliminations()
	TEST_ASSERT(team_b.eliminated, "crew with no living members was not eliminated")
	TEST_ASSERT(!QDELETED(uplink_b), "an eliminated crew's trade uplink should stay behind as loot")
	TEST_ASSERT(mode.round_over, "round did not end with one crew left")
	TEST_ASSERT_EQUAL(mode.winner, team_a, "the surviving crew should win")
	TEST_ASSERT(findtext(mode.special_report(), team_a.name), "round end report does not name the winner")

/datum/unit_test/battle_royale/Destroy()
	for(var/datum/br_team/team as anything in mode?.teams)
		if(!QDELETED(team.ship))
			qdel(team.ship)
	QDEL_NULL(mode)
	return ..()

/// One player crew against one bot crew: bots spawn armed on their ship, and the player wins once they are all dead.
/datum/unit_test/battle_royale_bots
	var/datum/game_mode/battle_royale/mode

/datum/unit_test/battle_royale_bots/Run()
	mode = new
	var/list/pool = mode.get_ship_pool()
	TEST_ASSERT(length(pool) >= 2, "ship pool needs at least two ships, has [length(pool)]")
	TEST_ASSERT_EQUAL(mode.count_bot_crews(1, 12), CONFIG_GET(number/br_fill_crews) - 1, "a lone player should get bot crews up to BR_FILL_CREWS")

	var/list/keys = pool.Copy()
	var/datum/br_team/players = new(pool[keys[1]])
	var/datum/br_team/bots = new(pool[keys[2]])
	bots.is_bot = TRUE
	bots.bot_faction = "br_bot_crew_test"
	mode.teams += players
	mode.teams += bots
	mode.choose_spawn_positions()
	mode.deploy_team(players, 0)
	mode.deploy_team(bots, 0)
	TEST_ASSERT(!QDELETED(bots.ship), "bot ship failed to spawn")

	var/crew_size = CONFIG_GET(number/br_bot_crew_size)
	TEST_ASSERT_EQUAL(length(bots.bot_refs), crew_size, "wrong number of bots spawned")
	TEST_ASSERT_EQUAL(bots.count_alive(), crew_size, "bots should start alive")
	for(var/datum/weakref/bot_ref as anything in bots.bot_refs)
		var/mob/living/bot = bot_ref.resolve()
		TEST_ASSERT(bot.faction ~= list("br_bot_crew_test"), "bot has the wrong faction")
		var/area/bot_area = get_area(bot)
		TEST_ASSERT(bot_area in bots.ship.shuttle_port.shuttle_areas, "bot spawned off its ship")

	for(var/datum/weakref/turret_ref as anything in bots.ship.shuttle_port.turret_list)
		var/obj/machinery/porta_turret/turret = turret_ref.resolve()
		if(turret)
			TEST_ASSERT(turret.faction ~= list("br_bot_crew_test"), "a bot ship's turret should share the bots' faction, or it shoots them")

	var/mob/living/carbon/human/survivor = allocate(/mob/living/carbon/human)
	survivor.mind_initialize()
	survivor.ckey = "brtestsurvivor"
	mode.admin_add_to_team(survivor, players)
	mode.deployed_at = world.time - 1 HOURS
	mode.gamemode_ready = TRUE

	TEST_ASSERT(!bots.ship.allow_shipkey, "the helm of a bot ship should not hand out shipkeys")

	// The storm's strike on a ship outside the zone: lightning, ion pulse and meteors must run cleanly.
	mode.setup_zone()
	if(mode.zone_system == players.ship.current_overmap)
		mode.zone_stage = 3
		var/corner_x = players.ship.x > 20 ? 1 : mode.zone_system.size
		var/corner_y = players.ship.y > 20 ? 1 : mode.zone_system.size
		mode.zone_bounds = list(corner_x, corner_x, corner_y, corner_y)
		TEST_ASSERT(mode.outside_zone(players.ship.x, players.ship.y), "test setup: the ship should be outside the zone")
		var/list/guide = mode.zone_guide(players.ship)
		TEST_ASSERT(guide && guide["danger"], "a ship in the storm got no direction to the safe zone")
		var/expected_angle = SIMPLIFY_DEGREES(90 - arctan(corner_x - players.ship.x, corner_y - players.ship.y))
		TEST_ASSERT(abs(guide["angle"] - expected_angle) < 15 || abs(guide["angle"] - expected_angle) > 345, "the safe zone arrow points the wrong way: [guide["angle"]], expected about [expected_angle]")
		mode.update_zone_arrows()
		TEST_ASSERT(players.ship.zone_arrow?.alpha, "the safe zone arrow is not shown")
		mode.storm_hit_ship(players.ship)
		mode.storm_ion_pulse(WEAKREF(players.ship))
		mode.process_planet_weather() // must not runtime; unloaded planets get no storm front

		// No hiding from the storm: a ship docked at a place outside the zone is in it, and people get discharges indoors.
		var/datum/overmap/dynamic/storm_planet
		for(var/datum/overmap/dynamic/encounter in mode.zone_system.dynamic_encounters)
			if(!istype(encounter, /datum/overmap/dynamic/empty) && mode.outside_zone(encounter.x, encounter.y))
				storm_planet = encounter
				break
		if(storm_planet)
			var/datum/overmap/old_dock = players.ship.docked_to
			players.ship.docked_to = storm_planet // pretend to dock, without loading the planet
			TEST_ASSERT(mode.ship_in_storm(players.ship), "a ship docked at a place outside the zone escapes the storm")
			players.ship.docked_to = old_dock
		mode.storm_discharge(survivor, 10) // must not runtime

		// The sector map: planets, the zone, and the ships of the last sweep.
		mode.sensor_sweep()
		var/datum/br_sector_map/sector_map = new(mode)
		var/list/map_data = sector_map.ui_data(survivor)
		TEST_ASSERT_EQUAL(map_data["size"], mode.zone_system.size, "the sector map has the wrong size")
		TEST_ASSERT(length(map_data["planets"]), "the sector map shows no planets")
		var/found_ship = FALSE
		for(var/list/ship_entry as anything in map_data["ships"])
			if(ship_entry["name"] == players.name)
				found_ship = TRUE
		TEST_ASSERT(found_ship, "the sector map does not show the ships of the last sweep")
		qdel(sector_map)
		mode.zone_system = null

	// Planet stay timer: docking starts it, overstaying sets off the planetary storm, leaving banks the time.
	var/datum/overmap/dynamic/planet
	var/datum/overmap/dynamic/other_planet
	for(var/datum/overmap/dynamic/encounter in players.ship.current_overmap.dynamic_encounters)
		if(istype(encounter, /datum/overmap/dynamic/empty))
			continue
		if(!planet)
			planet = encounter
		else if(!other_planet)
			other_planet = encounter
			break
	TEST_ASSERT(planet && other_planet, "the sector needs two planets")
	players.ship.docked_to = planet // pretend to dock, without loading the planet
	mode.process_planet_stays()
	var/datum/br_planet_visit/visit = players.planet_visits[REF(planet)]
	TEST_ASSERT(!isnull(visit?.started_at), "docking at a planet did not start the stay timer")
	visit.started_at -= (CONFIG_GET(number/br_planet_stay) + 1) MINUTES
	mode.process_planet_stays()
	TEST_ASSERT(("storm" in visit.warned), "overstaying did not set off the planetary storm")
	var/damaged = 0
	for(var/area/ship_area as anything in players.ship.shuttle_port.shuttle_areas)
		for(var/obj/machinery/machine in ship_area)
			if(machine.atom_integrity < machine.max_integrity)
				damaged++
	TEST_ASSERT(damaged, "the planetary storm broke no equipment")
	players.ship.docked_to = null
	mode.process_planet_stays()
	TEST_ASSERT(isnull(visit.started_at) && visit.banked > 0, "leaving the planet did not bank the stay time")

	// Hopping to another planet and back does not reset the first planet's timer.
	var/banked_first = visit.banked
	players.ship.docked_to = other_planet
	mode.process_planet_stays()
	players.ship.docked_to = null
	mode.process_planet_stays()
	players.ship.docked_to = planet
	mode.process_planet_stays()
	TEST_ASSERT(visit.banked >= banked_first, "visiting another planet reset the first planet's timer")
	TEST_ASSERT(mode.visit_storm_at(visit) <= world.time, "coming back right away should find the planetary storm still raging")
	players.ship.docked_to = null
	mode.process_planet_stays()

	mode.check_eliminations()
	TEST_ASSERT(!mode.round_over, "round ended while the bots were alive")

	// Bounty: posted on the crew with the most alive, taken by another crew, paid once the target is wiped out.
	mode.post_bounty()
	var/datum/mission/br_bounty/bounty = mode.bounty_on(bots)
	TEST_ASSERT(bounty, "no bounty was posted on the crew with the most people alive")
	TEST_ASSERT((bounty in get_mission_board().missions), "the bounty is not on the sector board")
	TEST_ASSERT(bounty.accept_refusal(bots.ship), "a crew could take the bounty on itself")
	TEST_ASSERT(!bounty.accept_refusal(players.ship), "another crew could not take the bounty")
	mode.post_bounty()
	TEST_ASSERT_EQUAL(length(mode.bounties), 1, "a bounty was posted on the only player crew, which nobody but bots could hunt")
	// A target can't take its own bounty through someone else's uplink.
	var/datum/mission/br_bounty/own_bounty = new(get_mission_board(), players, 1000, mode)
	mode.bounties += own_bounty
	TEST_ASSERT(own_bounty.accept_refusal(bots.ship, survivor), "a target crew member could take the bounty on their own crew through another ship")
	qdel(own_bounty)
	TEST_ASSERT(!(own_bounty in mode.bounties), "a deleted bounty stayed in the mode's list")
	bounty.accept(players.ship, get_turf(players.ship.shuttle_port))
	TEST_ASSERT(!bounty.can_complete(), "the bounty could be turned in while the target was alive")
	var/funds_before = players.ship.ship_account.account_balance

	for(var/datum/weakref/bot_ref as anything in bots.bot_refs)
		var/mob/living/bot = bot_ref.resolve()
		bot?.death()
	mode.check_eliminations()
	TEST_ASSERT(bots.eliminated, "bot crew with every NPC dead was not eliminated")
	TEST_ASSERT_EQUAL(mode.winner, players, "the player crew should win once the bots are dead")

	TEST_ASSERT(bounty.can_complete(), "the bounty could not be turned in after the target was wiped out")
	var/reward = bounty.value
	bounty.turn_in()
	TEST_ASSERT(players.ship.ship_account.account_balance > funds_before, "turning in the bounty paid nothing (expected about [reward])")

/datum/unit_test/battle_royale_bots/Destroy()
	for(var/datum/mission/br_bounty/bounty as anything in mode?.bounties?.Copy())
		qdel(bounty) // also takes it off the global board
	for(var/datum/br_team/team as anything in mode?.teams)
		if(!QDELETED(team.ship))
			qdel(team.ship)
	QDEL_NULL(mode)
	return ..()

/// The safe zone starts over the whole sector, and each shrink keeps the next zone inside the last.
/datum/unit_test/battle_royale_zone
	var/datum/game_mode/battle_royale/mode

/datum/unit_test/battle_royale_zone/Run()
	TEST_ASSERT_EQUAL(length(SSovermap.wild_sectors), 1, "with BR_SECTOR_SIZE set the overmap should be a single sector")
	var/datum/overmap_star_system/sector = SSovermap.wild_sectors[1]
	TEST_ASSERT_EQUAL(sector.size, CONFIG_GET(number/br_sector_size), "the sector has the wrong size")

	mode = new
	mode.deployed_at = world.time
	mode.setup_zone()
	TEST_ASSERT_EQUAL(mode.zone_system, sector, "the zone should cover the sector")
	TEST_ASSERT(!mode.outside_zone(1, 1) && !mode.outside_zone(sector.size, sector.size), "the first zone should cover the whole sector")

	// The next zone is marked ahead: yellow squares outside it, a green frame on its edge, and the Status tab says where.
	mode.plan_next_zone()
	TEST_ASSERT(mode.next_zone_bounds, "no next zone was planned")
	var/doomed = 0
	var/framed = 0
	for(var/turf/square as anything in mode.storm_turfs)
		var/key = mode.storm_turfs[square]
		if(findtextEx(key, "D", 1, 2))
			doomed++
		if(findtextEx(key, "N"))
			framed++
	TEST_ASSERT(doomed, "the squares outside the next zone were not marked yellow")
	TEST_ASSERT_EQUAL(framed, mode.next_zone_bounds[2] - mode.next_zone_bounds[1] + 1, "the next zone's north frame should span its width")
	var/mob/living/carbon/human/viewer = allocate(/mob/living/carbon/human)
	var/list/lines = mode.status_tab_lines(viewer)
	TEST_ASSERT(("BATTLE ROYALE" in lines), "the Status tab has no battle royale block")
	var/found_next = FALSE
	for(var/line in lines)
		if(findtext(line, "Next zone:"))
			found_next = TRUE
	TEST_ASSERT(found_next, "the Status tab does not show the next zone")

	var/first_width = mode.zone_bounds[2] - mode.zone_bounds[1]
	for(var/stage in 1 to 4)
		if(!mode.next_zone_bounds)
			mode.plan_next_zone()
		var/list/before = mode.zone_bounds.Copy()
		var/list/target = mode.next_zone_bounds.Copy()
		TEST_ASSERT(target[1] >= before[1] && target[2] <= before[2] && target[3] >= before[3] && target[4] <= before[4], "the next zone at stage [stage] reaches outside the current one")
		mode.start_closing()
		TEST_ASSERT(mode.zone_closing, "the storm did not start closing in at stage [stage]")
		// The storm creeps: each step moves every side by one square at most.
		var/steps = 0
		while(mode.zone_closing && steps < 100)
			var/list/last = mode.zone_bounds.Copy()
			mode.step_zone()
			steps++
			for(var/side in 1 to 4)
				TEST_ASSERT(abs(mode.zone_bounds[side] - last[side]) <= 1, "the storm jumped more than a square at stage [stage]")
		TEST_ASSERT(!mode.zone_closing, "the storm never reached the next zone at stage [stage]")
		TEST_ASSERT(mode.zone_bounds ~= target, "the storm stopped short of the next zone at stage [stage]")
		TEST_ASSERT(mode.zone_bounds[2] - mode.zone_bounds[1] < before[2] - before[1], "the zone did not shrink at stage [stage]")
	TEST_ASSERT_EQUAL(mode.zone_stage, 4, "wrong zone stage")
	TEST_ASSERT(mode.zone_bounds[2] - mode.zone_bounds[1] < first_width, "the zone never shrank")
	TEST_ASSERT(mode.next_zone_bounds, "the zone after a finished stage should be announced at once")
	var/corner_outside = mode.outside_zone(1, 1) || mode.outside_zone(sector.size, sector.size) || mode.outside_zone(1, sector.size) || mode.outside_zone(sector.size, 1)
	TEST_ASSERT(corner_outside, "after four stages some corner of the sector should be in the storm")

	// An admin pause holds the storm back.
	var/shrink_at = mode.next_zone_shrink_at
	mode.zone_paused_at = world.time - 1 MINUTES
	mode.process_zone()
	TEST_ASSERT_EQUAL(mode.next_zone_shrink_at, shrink_at, "a paused zone timer still moved")
	TEST_ASSERT(!mode.zone_closing, "a paused storm started closing in")

/datum/unit_test/battle_royale_zone/Destroy()
	if(mode)
		mode.clear_storm_turfs()
		QDEL_NULL(mode)
	return ..()

/// Crews picked in the lobby stay together on one ship, and the rest even out the crew sizes.
/datum/unit_test/battle_royale_lobby
	var/datum/game_mode/battle_royale/mode
	var/list/old_crews
	var/list/datum/dummies = list()

/datum/unit_test/battle_royale_lobby/Run()
	old_crews = GLOB.br_lobby_crews.Copy()
	GLOB.br_lobby_crews.Cut()
	mode = new
	var/list/pool = mode.get_ship_pool()
	TEST_ASSERT(length(pool) >= 3, "ship pool needs at least three ships, has [length(pool)]")
	var/list/keys = pool.Copy()
	for(var/i in 1 to 3)
		var/datum/br_team/team = new /datum/br_team(pool[keys[i]])
		var/datum/dummy_ship = new // stand-in ship: late joining only needs it to exist
		team.ship = dummy_ship
		dummies += dummy_ship
		mode.teams += team

	var/datum/br_lobby_crew/crew_a = new
	crew_a.name = "Crew A"
	crew_a.member_ckeys = list("a1", "a2", "a3", "a_absent", "a_late")
	var/datum/br_lobby_crew/crew_b = new
	crew_b.name = "Crew B"
	crew_b.member_ckeys = list("b1", "b2")
	GLOB.br_lobby_crews += list(crew_a, crew_b)

	var/list/ckeys = list("s1", "a1", "b1", "s2", "a2", "s3", "b2", "a3", "s4")
	TEST_ASSERT_EQUAL(mode.count_lobby_crews(ckeys), 2, "wrong number of lobby crews counted")
	TEST_ASSERT_EQUAL(mode.count_lobby_units(ckeys), 6, "two crews and four single players should make six groups")
	TEST_ASSERT_EQUAL(mode.count_lobby_units(list("a1", "a2", "a3")), 1, "a lone premade is one group, so it gets one ship and no empty one")
	mode.assign_crews(ckeys, 3)

	for(var/datum/br_lobby_crew/crew as anything in list(crew_a, crew_b))
		var/datum/br_team/crew_team
		for(var/ckey in crew.member_ckeys)
			if(!(ckey in ckeys))
				continue
			var/datum/br_team/team = mode.team_by_ckey[ckey]
			TEST_ASSERT(team, "[ckey] got no team")
			if(!crew_team)
				crew_team = team
			TEST_ASSERT_EQUAL(team, crew_team, "[crew.name] was split over several ships")
		TEST_ASSERT_EQUAL(crew.team, crew_team, "[crew.name] does not remember its ship")
	TEST_ASSERT(mode.team_by_ckey["a1"] != mode.team_by_ckey["b1"], "two lobby crews were put on one ship though ships were free")
	TEST_ASSERT(!mode.team_by_ckey["a_absent"], "a lobby crew member who is not here got a place")

	var/smallest = INFINITY
	var/largest = 0
	var/total = 0
	for(var/datum/br_team/team as anything in mode.teams)
		smallest = min(smallest, length(team.pending_ckeys))
		largest = max(largest, length(team.pending_ckeys))
		total += length(team.pending_ckeys)
	TEST_ASSERT_EQUAL(total, length(ckeys), "not every player got a place")
	TEST_ASSERT(largest - smallest <= 1, "crew sizes are uneven: [smallest] to [largest]")

	// Late joiners from a lobby crew join their crew's ship only while it isn't the biggest.
	mode.deployed_at = world.time
	var/datum/br_team/crew_ship = crew_a.team
	TEST_ASSERT_EQUAL(mode.pick_latejoin_team("a_absent"), crew_ship, "a late crew member should join the crew's ship while sizes are even")
	crew_ship.pending_ckeys += "a_absent"
	var/datum/br_team/late_pick = mode.pick_latejoin_team("a_late")
	TEST_ASSERT(late_pick != crew_ship, "late crew members stacked their ship beyond the others")

/datum/unit_test/battle_royale_lobby/Destroy()
	for(var/datum/br_team/team as anything in mode?.teams)
		team.ship = null
	QDEL_LIST(dummies)
	GLOB.br_lobby_crews.Cut()
	if(old_crews)
		GLOB.br_lobby_crews += old_crews
	QDEL_NULL(mode)
	return ..()

/// A crew whose players have not spawned yet doesn't win just because every other crew is gone.
/datum/unit_test/battle_royale_pending_win
	var/datum/game_mode/battle_royale/mode
	var/list/datum/dummies = list()

/datum/unit_test/battle_royale_pending_win/Run()
	mode = new
	mode.deployed_at = world.time
	mode.gamemode_ready = TRUE
	var/list/pool = mode.get_ship_pool()
	var/list/keys = pool.Copy()
	var/datum/br_team/waiting = new(pool[keys[1]])
	var/datum/br_team/empty = new(pool[keys[2]])
	waiting.pending_ckeys += "brtestlatecomer"
	// Stand-in ships: the check only needs them to exist.
	var/datum/dummy_ship = new
	waiting.ship = dummy_ship
	dummies += dummy_ship
	mode.teams += list(waiting, empty)

	mode.check_eliminations()
	TEST_ASSERT(empty.eliminated, "a crew with nobody in it should be out")
	TEST_ASSERT(!waiting.eliminated, "a crew still waiting for its players to spawn should be kept during the late join window")
	TEST_ASSERT(!mode.round_over, "a crew with nobody spawned yet won the round")

/datum/unit_test/battle_royale_pending_win/Destroy()
	for(var/datum/br_team/team as anything in mode?.teams)
		team.ship = null
	QDEL_LIST(dummies)
	QDEL_NULL(mode)
	return ..()
