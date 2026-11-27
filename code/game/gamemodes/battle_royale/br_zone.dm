/*
 * The shrinking safe zone.
 *
 * With BR_SECTOR_SIZE set, the overmap is one big sector, and a square safe zone shrinks over it in stages.
 * Before each stage the next zone is announced, so crews have time to move. Outside the zone a storm rages:
 * radiation hits every living thing (aboard ships and on planets alike), and ships are struck by lightning,
 * ion pulses (EMPs) and meteors. Everything gets stronger and more frequent with each stage.
 * Distance is counted in grid squares on both axes, so the zone is a square, as overmap movement is.
 *
 * On the overmap, squares in the storm are tinted red, and squares the next shrink will leave outside are tinted yellow.
 */

/// The red tint over overmap squares outside the safe zone.
GLOBAL_DATUM_INIT(br_storm_overlay, /mutable_appearance, make_br_zone_overlay("red", 70))
/// The yellow tint over squares that are still safe, but will be outside the next zone.
GLOBAL_DATUM_INIT(br_doomed_overlay, /mutable_appearance, make_br_zone_overlay("yellow", 40))

/proc/make_br_zone_overlay(colour, alpha)
	var/mutable_appearance/tint = mutable_appearance('icons/effects/alphacolors.dmi', colour)
	tint.alpha = alpha
	tint.appearance_flags = RESET_COLOR | RESET_ALPHA | KEEP_APART
	return tint

/datum/game_mode/battle_royale
	/// Sector the safe zone is in. Null when the overmap is not one big sector.
	var/datum/overmap_star_system/zone_system
	/// Centre of the safe zone: list("x" = x, "y" = y).
	var/list/zone_center
	/// Squares from the centre, on either axis, that are still safe.
	var/zone_radius
	/// Centre and radius of the next zone, once announced.
	var/list/next_zone_center
	var/next_zone_radius
	/// world.time of the next shrink.
	var/next_zone_shrink_at
	/// Shrinks so far; the storm gets stronger with each.
	var/zone_stage = 0
	/// world.time of the last storm strike.
	var/last_storm_at = 0
	/// Tinted overmap squares: turf = the overlay on it.
	var/list/storm_turfs = list()
	/// world.time when admins paused the zone timer, or null while it runs.
	var/zone_paused_at
	/// When FALSE (an admin switch) the storm does no harm.
	var/storm_enabled = TRUE

/// Sets up the zone over the whole sector, if the overmap is one big sector.
/datum/game_mode/battle_royale/proc/setup_zone()
	if(!CONFIG_GET(number/br_sector_size) || length(SSovermap.wild_sectors) != 1)
		return
	zone_system = SSovermap.wild_sectors[1]
	var/half = round(zone_system.size / 2)
	zone_center = list("x" = half + 1, "y" = half + 1)
	zone_radius = half + 1 // covers everything
	next_zone_shrink_at = deployed_at + CONFIG_GET(number/br_zone_start) MINUTES

/// TRUE if the grid square lies outside the given zone; by default the current one.
/datum/game_mode/battle_royale/proc/outside_zone(x, y, list/center = zone_center, radius = zone_radius)
	if(!zone_system || !center || !isnum(x) || !isnum(y))
		return FALSE
	return max(abs(x - center["x"]), abs(y - center["y"])) > radius

/// TRUE if the square is safe now, but the announced next zone leaves it outside.
/datum/game_mode/battle_royale/proc/outside_next_zone(x, y)
	return next_zone_center && !outside_zone(x, y) && outside_zone(x, y, next_zone_center, next_zone_radius)

/// world.time when the next zone gets announced.
/datum/game_mode/battle_royale/proc/next_zone_announce_at()
	return next_zone_shrink_at - CONFIG_GET(number/br_zone_warning) MINUTES

/// Direction to the nearest safe square for a ship in the storm, or outside the announced next zone. See /datum/game_mode/proc/zone_guide.
/datum/game_mode/battle_royale/zone_guide(datum/overmap/ship/ship)
	if(!zone_system || round_over || ship.docked_to || ship.current_overmap != zone_system || !isnum(ship.x))
		return null
	var/list/center
	var/radius
	var/danger = FALSE
	if(outside_zone(ship.x, ship.y))
		center = zone_center
		radius = zone_radius
		danger = TRUE
	else if(outside_next_zone(ship.x, ship.y))
		center = next_zone_center
		radius = next_zone_radius
	else
		return null
	// Exact position, the glide within the square included.
	var/ship_x = ship.x + ship.pixel_offset_x / world.icon_size
	var/ship_y = ship.y + ship.pixel_offset_y / world.icon_size
	var/target_x = clamp(ship_x, max(1, center["x"] - radius), min(zone_system.size, center["x"] + radius))
	var/target_y = clamp(ship_y, max(1, center["y"] - radius), min(zone_system.size, center["y"] + radius))
	var/delta_x = target_x - ship_x
	var/delta_y = target_y - ship_y
	if(!delta_x && !delta_y) // already on the edge square, but not past it yet: point at the zone's centre
		delta_x = center["x"] - ship_x
		delta_y = center["y"] - ship_y
	return list(
		"angle" = SIMPLIFY_DEGREES(90 - arctan(delta_x, delta_y)),
		"distance" = sqrt(delta_x ** 2 + delta_y ** 2),
		"danger" = danger,
	)

/// Refreshes the safe zone arrow on every ship in the sector, after the zone changes.
/datum/game_mode/battle_royale/proc/update_zone_arrows()
	for(var/datum/overmap/ship/controlled/ship as anything in zone_system?.controlled_ships)
		if(!QDELETED(ship))
			ship.update_zone_arrow(src)

/// TRUE once the zone can't shrink any further.
/datum/game_mode/battle_royale/proc/zone_closed()
	return !next_zone_center && zone_radius <= CONFIG_GET(number/br_zone_min_radius)

/// Handles announcing and shrinking the zone, and the storm outside it. Called from process().
/datum/game_mode/battle_royale/proc/process_zone()
	if(!zone_system)
		return
	if(!zone_paused_at)
		if(!next_zone_center && !zone_closed() && world.time >= next_zone_announce_at())
			plan_next_zone(CONFIG_GET(number/br_zone_min_radius))
		if(next_zone_center && world.time >= next_zone_shrink_at)
			shrink_zone()
	update_zone_arrows() // catches ships that undocked or stopped since the last check
	if(zone_stage && world.time >= last_storm_at + 10 SECONDS)
		last_storm_at = world.time
		storm_strike()

/// Picks and announces the next, smaller zone, inside the current one.
/datum/game_mode/battle_royale/proc/plan_next_zone(min_radius)
	next_zone_radius = max(min_radius, round(zone_radius * CONFIG_GET(number/br_zone_shrink_percent) / 100))
	var/slack = zone_radius - next_zone_radius
	next_zone_center = list(
		"x" = clamp(zone_center["x"] + rand(-slack, slack), 1, zone_system.size),
		"y" = clamp(zone_center["y"] + rand(-slack, slack), 1, zone_system.size),
	)
	next_zone_shrink_at = max(next_zone_shrink_at, world.time)
	var/minutes = max(1, round((next_zone_shrink_at - world.time) / (1 MINUTES)))
	priority_announce("The storm closes in in [minutes] minute\s. The safe zone will shrink to [describe_zone(next_zone_center, next_zone_radius)]. Anything left outside will be caught in the storm. Squares about to be lost are marked yellow on the overmap.", "Storm Warning", 'sound/misc/notice1.ogg', sender_override = "Sector Sensor Network")
	update_storm_turfs()
	update_zone_arrows()
	// Tell the crews who have to move.
	for(var/datum/br_team/team as anything in teams)
		if(team.eliminated || team.is_bot || QDELETED(team.ship) || team.ship.current_overmap != zone_system)
			continue
		var/list/position = team.get_position()
		if(position && outside_next_zone(position[1], position[2]))
			team_message(team, span_userdanger("Your ship at ([position[1]], [position[2]]) will be outside the next safe zone! Move into [describe_zone(next_zone_center, next_zone_radius)] within [minutes] minute\s."))

/datum/game_mode/battle_royale/proc/shrink_zone()
	zone_center = next_zone_center
	zone_radius = next_zone_radius
	next_zone_center = null
	next_zone_radius = null
	zone_stage++
	next_zone_shrink_at = world.time + CONFIG_GET(number/br_zone_interval) MINUTES
	update_storm_turfs()
	update_zone_arrows()
	var/next_text = zone_closed() ? "The zone will shrink no further." : "The next zone will be announced in [max(0, CONFIG_GET(number/br_zone_interval) - CONFIG_GET(number/br_zone_warning))] minute\s."
	priority_announce("The storm has closed in. Safe zone: [describe_zone(zone_center, zone_radius)]. [next_text]", "Storm", 'sound/misc/notice2.ogg', sender_override = "Sector Sensor Network")
	log_game("Battle royale: zone stage [zone_stage], [describe_zone(zone_center, zone_radius)].")

/// The zone as a span of overmap coordinates.
/datum/game_mode/battle_royale/proc/describe_zone(list/center, radius)
	var/low_x = max(1, center["x"] - radius)
	var/high_x = min(zone_system.size, center["x"] + radius)
	var/low_y = max(1, center["y"] - radius)
	var/high_y = min(zone_system.size, center["y"] + radius)
	return "X [low_x]-[high_x], Y [low_y]-[high_y]"

/// Tints the overmap squares: red outside the zone, yellow outside the announced next zone.
/datum/game_mode/battle_royale/proc/update_storm_turfs()
	for(var/x in 1 to zone_system.size)
		for(var/y in 1 to zone_system.size)
			var/turf/square = OVERMAP_TOKEN_TURF(x, y, zone_system)
			if(!square)
				continue
			var/mutable_appearance/wanted
			if(outside_zone(x, y))
				wanted = GLOB.br_storm_overlay
			else if(outside_next_zone(x, y))
				wanted = GLOB.br_doomed_overlay
			var/mutable_appearance/current = storm_turfs[square]
			if(current == wanted)
				continue
			if(current)
				square.cut_overlay(current)
			if(wanted)
				square.add_overlay(wanted)
				storm_turfs[square] = wanted
			else
				storm_turfs -= square
		CHECK_TICK

/// Removes every tint, for tests.
/datum/game_mode/battle_royale/proc/clear_storm_turfs()
	for(var/turf/square as anything in storm_turfs)
		square.cut_overlay(storm_turfs[square])
	storm_turfs.Cut()

/// One strike of the storm: radiation on every living thing outside the zone, meteors on ships outside it.
/datum/game_mode/battle_royale/proc/storm_strike()
	// Crews hear when their ship enters or leaves the storm.
	for(var/datum/br_team/team as anything in teams)
		if(team.eliminated || team.is_bot)
			continue
		var/list/position = team.get_position()
		var/in_storm = position && team.ship.current_overmap == zone_system && outside_zone(position[1], position[2])
		if(in_storm && !team.in_storm)
			team_message(team, span_userdanger("Your ship has entered the storm! Radiation and meteors will hit it until you get back into [describe_zone(zone_center, zone_radius)]."))
		else if(!in_storm && team.in_storm)
			team_message(team, span_boldnotice("Your ship is out of the storm."))
		team.in_storm = in_storm

	if(!storm_enabled)
		return
	var/radiation = min(60 * zone_stage, 400)
	var/list/mob/living/victims = list()
	for(var/mob/living/player in GLOB.player_list)
		victims += player
	for(var/datum/br_team/team as anything in teams)
		for(var/datum/weakref/bot_ref as anything in team.bot_refs)
			var/mob/living/bot = bot_ref.resolve()
			if(bot)
				victims += bot
	for(var/mob/living/victim as anything in victims)
		if(victim.stat == DEAD)
			continue
		var/datum/overmap/location = SSovermap.get_overmap_object_by_location(victim)
		if(!location || location.current_overmap != zone_system || !outside_zone(location.x, location.y))
			continue
		victim.rad_act(radiation)
		if(prob(25))
			to_chat(victim, span_userdanger("The storm outside the safe zone is tearing at you. Get inside the zone!"))

	for(var/datum/overmap/ship/controlled/ship as anything in zone_system.controlled_ships)
		if(QDELETED(ship) || !ship.shuttle_port || !outside_zone(ship.x, ship.y))
			continue
		storm_hit_ship(ship)

/// The storm's strike on one ship outside the zone: lightning, an ion pulse, meteors.
/datum/game_mode/battle_royale/proc/storm_hit_ship(datum/overmap/ship/controlled/ship)
	var/datum/virtual_level/vlevel = ship.shuttle_port.get_virtual_level()
	if(!vlevel)
		return
	var/list/mob/crew = list()
	for(var/mob/listener as anything in GLOB.player_list)
		if(ship.shuttle_port.is_in_shuttle_bounds(listener))
			crew += listener

	// Lightning, from the edge of space into the hull.
	if(prob(min(50 + 10 * zone_stage, 90)))
		var/bolts = 1 + round(zone_stage / 3)
		for(var/i in 1 to bolts)
			var/turf/source = vlevel.get_side_turf(pick(GLOB.cardinals))
			if(source)
				tesla_zap(source, 32, 2500 + 2500 * zone_stage, ZAP_STORM_FLAGS)
		for(var/mob/listener as anything in crew)
			listener.playsound_local(listener, THUNDER_SOUND, 100)

	// Ion pulse: a short warning, then an EMP somewhere aboard.
	if(prob(min(25 + 10 * zone_stage, 75)))
		for(var/mob/listener as anything in crew)
			listener.playsound_local(listener, 'sound/effects/overmap/telegraph.ogg', 80)
			to_chat(listener, span_warning("The hull hums: an ion pulse is building up!"))
		addtimer(CALLBACK(src, PROC_REF(storm_ion_pulse), WEAKREF(ship)), 2 SECONDS)

	// Meteors.
	var/list/meteors = list(/obj/effect/meteor/dust = 4, /obj/effect/meteor/medium = 3 + zone_stage, /obj/effect/meteor/big = 1 + zone_stage)
	for(var/i in 1 to 1 + round(zone_stage / 2))
		if(prob(min(60 + 5 * zone_stage, 95)))
			spawn_meteor(meteors, vlevel, 0, ship.shuttle_port)

	// A cloak doesn't survive the storm.
	var/obj/machinery/power/cloak/cloaking_system = ship.ship_modules[SHIPMODULE_CLOAKING]
	if(cloaking_system?.cloak_active)
		cloaking_system.set_cloak(FALSE)
		cloaking_system.visible_message(span_warning("[cloaking_system] is overloaded by the storm and shuts off!"))

/datum/game_mode/battle_royale/proc/storm_ion_pulse(datum/weakref/ship_ref)
	var/datum/overmap/ship/controlled/ship = ship_ref.resolve()
	if(QDELETED(ship) || !ship.shuttle_port || !outside_zone(ship.x, ship.y))
		return
	var/list/turfs = list()
	for(var/area/ship_area as anything in ship.shuttle_port.shuttle_areas)
		for(var/turf/open/floor in ship_area)
			turfs += floor
			if(length(turfs) > 300)
				break
	if(!length(turfs))
		return
	var/turf/epicenter = pick(turfs)
	var/strength = min(2 + zone_stage, 8)
	empulse(epicenter, rand(1, max(1, round(strength / 2))), rand(strength, strength * 2))
	for(var/mob/living/carbon/witness in range(strength, epicenter))
		witness.flash_act(1, 1)
	for(var/mob/listener as anything in GLOB.player_list)
		if(ship.shuttle_port.is_in_shuttle_bounds(listener))
			listener.playsound_local(listener, 'sound/effects/overmap/neutron_pulse.ogg', 100)
