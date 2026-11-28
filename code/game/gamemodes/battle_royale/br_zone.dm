/*
 * The shrinking safe zone.
 *
 * With BR_SECTOR_SIZE set, the overmap is one big sector, and a square safe zone shrinks over it in stages.
 * The next zone is always known ahead: the first one is announced BR_ZONE_WARNING minutes before the storm moves,
 * every later one as soon as the storm stops. On the overmap the next zone has a green frame, and the squares
 * it leaves out are tinted yellow; squares in the storm are red.
 *
 * The storm doesn't jump. Every BR_ZONE_INTERVAL minutes it starts closing in: every BR_ZONE_STEP seconds
 * each side of the zone creeps one square towards the next zone's frame.
 *
 * Outside the zone ships are struck by lightning, ion pulses (EMPs) and meteors, and planets get a burning storm
 * front (see br_planet.dm). Everything gets stronger and more frequent with each stage.
 *
 * A zone is a rectangle of overmap squares: list(low x, high x, low y, high y), all inclusive.
 */

/// The red tint over overmap squares outside the safe zone.
GLOBAL_DATUM_INIT(br_storm_overlay, /mutable_appearance, make_br_zone_overlay("red", 70))
/// The yellow tint over squares that are still safe, but will be outside the next zone.
GLOBAL_DATUM_INIT(br_doomed_overlay, /mutable_appearance, make_br_zone_overlay("yellow", 55))
/// Green lines along the edge of the next zone, by direction (NORTH, SOUTH, EAST, WEST as text).
GLOBAL_LIST_INIT(br_frame_overlays, make_br_frame_overlays())

/proc/make_br_zone_overlay(colour, alpha)
	var/mutable_appearance/tint = mutable_appearance('icons/effects/alphacolors.dmi', colour)
	tint.alpha = alpha
	tint.appearance_flags = RESET_COLOR | RESET_ALPHA | KEEP_APART
	return tint

/proc/make_br_frame_overlays()
	. = list()
	// A 2 pixel wide line along one side of the square.
	var/list/shapes = list(
		"[NORTH]" = matrix(1, 0, 0, 0, 0.0625, 15),
		"[SOUTH]" = matrix(1, 0, 0, 0, 0.0625, -15),
		"[EAST]" = matrix(0.0625, 0, 15, 0, 1, 0),
		"[WEST]" = matrix(0.0625, 0, -15, 0, 1, 0),
	)
	for(var/side in shapes)
		var/mutable_appearance/line = mutable_appearance('icons/effects/alphacolors.dmi', "white")
		line.color = "#3dff6e"
		line.alpha = 230
		line.transform = shapes[side]
		line.appearance_flags = RESET_COLOR | RESET_ALPHA | KEEP_APART
		.[side] = line

/datum/game_mode/battle_royale
	/// Sector the safe zone is in. Null when the overmap is not one big sector.
	var/datum/overmap_star_system/zone_system
	/// The safe zone: list(low x, high x, low y, high y).
	var/list/zone_bounds
	/// The next zone, once announced.
	var/list/next_zone_bounds
	/// world.time the storm starts closing in on the next zone.
	var/next_zone_shrink_at
	/// TRUE while the storm creeps towards the next zone.
	var/zone_closing = FALSE
	/// While closing: world.time of the next one-square step, and the time between steps.
	var/next_zone_step_at
	var/zone_step_time
	/// world.time the storm last started closing in.
	var/zone_closing_started_at
	/// Stages so far; the storm gets stronger with each.
	var/zone_stage = 0
	/// world.time of the last storm strike.
	var/last_storm_at = 0
	/// Marked overmap squares: turf = the key of its marks (see zone_marks_for).
	var/list/storm_turfs = list()
	/// world.time when admins paused the zone, or null while it runs.
	var/zone_paused_at
	/// When FALSE (an admin switch) the storm does no harm.
	var/storm_enabled = TRUE

/// Sets up the zone over the whole sector, if the overmap is one big sector.
/datum/game_mode/battle_royale/proc/setup_zone()
	if(!CONFIG_GET(number/br_sector_size) || length(SSovermap.wild_sectors) != 1)
		return
	zone_system = SSovermap.wild_sectors[1]
	zone_bounds = list(1, zone_system.size, 1, zone_system.size)
	next_zone_shrink_at = deployed_at + CONFIG_GET(number/br_zone_start) MINUTES

/// TRUE if the grid square lies outside the given zone; by default the current one.
/datum/game_mode/battle_royale/proc/outside_zone(x, y, list/bounds = zone_bounds)
	if(!zone_system || !bounds || !isnum(x) || !isnum(y))
		return FALSE
	return x < bounds[1] || x > bounds[2] || y < bounds[3] || y > bounds[4]

/// TRUE if the square is safe now, but the next zone leaves it outside.
/datum/game_mode/battle_royale/proc/outside_next_zone(x, y)
	return next_zone_bounds && !outside_zone(x, y) && outside_zone(x, y, next_zone_bounds)

/// Side of the smallest square the zone can shrink to.
/datum/game_mode/battle_royale/proc/zone_min_width()
	return CONFIG_GET(number/br_zone_min_radius) * 2 + 1

/// TRUE once the zone can't shrink any further.
/datum/game_mode/battle_royale/proc/zone_closed()
	if(next_zone_bounds || zone_closing)
		return FALSE
	return min(zone_bounds[2] - zone_bounds[1], zone_bounds[4] - zone_bounds[3]) + 1 <= zone_min_width()

/// world.time the first zone gets announced. Later zones are announced as soon as the storm stops.
/datum/game_mode/battle_royale/proc/next_zone_announce_at()
	return next_zone_shrink_at - CONFIG_GET(number/br_zone_warning) MINUTES

/// Direction to the nearest safe square for a ship in the storm, or outside the next zone. See /datum/game_mode/proc/zone_guide.
/datum/game_mode/battle_royale/zone_guide(datum/overmap/ship/ship)
	if(!zone_system || round_over || ship.docked_to || ship.current_overmap != zone_system || !isnum(ship.x))
		return null
	var/list/bounds
	var/danger = FALSE
	if(outside_zone(ship.x, ship.y))
		bounds = zone_bounds
		danger = TRUE
	else if(outside_next_zone(ship.x, ship.y))
		bounds = next_zone_bounds
	else
		return null
	// Exact position, the glide within the square included.
	var/ship_x = ship.x + ship.pixel_offset_x / world.icon_size
	var/ship_y = ship.y + ship.pixel_offset_y / world.icon_size
	var/delta_x = clamp(ship_x, bounds[1], bounds[2]) - ship_x
	var/delta_y = clamp(ship_y, bounds[3], bounds[4]) - ship_y
	if(!delta_x && !delta_y) // on the edge square, but not past it yet: point at the zone's centre
		delta_x = (bounds[1] + bounds[2]) / 2 - ship_x
		delta_y = (bounds[3] + bounds[4]) / 2 - ship_y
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

/// Handles announcing, closing in and the storm outside the zone. Called from process().
/datum/game_mode/battle_royale/proc/process_zone()
	if(!zone_system)
		return
	if(!zone_paused_at)
		if(!next_zone_bounds && !zone_closing && !zone_closed() && world.time >= next_zone_announce_at())
			plan_next_zone()
		if(next_zone_bounds && !zone_closing && world.time >= next_zone_shrink_at)
			start_closing()
		if(zone_closing && world.time >= next_zone_step_at)
			step_zone()
	update_zone_arrows() // catches ships that undocked or stopped since the last check
	if(zone_stage && world.time >= last_storm_at + 10 SECONDS)
		last_storm_at = world.time
		storm_strike()

/// Picks and announces the next, smaller zone, inside the current one.
/datum/game_mode/battle_royale/proc/plan_next_zone()
	var/width = min(zone_bounds[2] - zone_bounds[1], zone_bounds[4] - zone_bounds[3]) + 1
	var/new_width = max(zone_min_width(), round(width * CONFIG_GET(number/br_zone_shrink_percent) / 100))
	new_width = min(new_width, width - 1) // always shrink by at least a square
	if(new_width < 1)
		return
	var/low_x = rand(zone_bounds[1], zone_bounds[2] - new_width + 1)
	var/low_y = rand(zone_bounds[3], zone_bounds[4] - new_width + 1)
	next_zone_bounds = list(low_x, low_x + new_width - 1, low_y, low_y + new_width - 1)
	next_zone_shrink_at = max(next_zone_shrink_at, world.time)
	var/wait = br_duration(next_zone_shrink_at - world.time)
	priority_announce("Next safe zone: [describe_zone(next_zone_bounds)], framed green on the overmap; squares it leaves out are yellow. In [wait] the storm starts closing in, one square every [CONFIG_GET(number/br_zone_step)] seconds, up to the frame.", "Storm Warning", 'sound/misc/notice1.ogg', sender_override = "Sector Sensor Network")
	update_storm_turfs()
	update_zone_arrows()
	// Tell the crews who have to move.
	for(var/datum/br_team/team as anything in teams)
		if(team.eliminated || team.is_bot || QDELETED(team.ship) || team.ship.current_overmap != zone_system)
			continue
		var/list/position = team.get_position()
		if(position && outside_next_zone(position[1], position[2]))
			team_message(team, span_userdanger("Your ship at ([position[1]], [position[2]]) is outside the next safe zone! Get inside the green frame, [describe_zone(next_zone_bounds)], before the storm reaches you. It starts moving in [wait]."))

/// The storm starts creeping towards the next zone.
/datum/game_mode/battle_royale/proc/start_closing()
	zone_stage++
	zone_closing = TRUE
	zone_closing_started_at = world.time
	zone_step_time = CONFIG_GET(number/br_zone_step) SECONDS
	next_zone_step_at = world.time + zone_step_time
	var/closing_text = zone_step_time ? "Its edge moves one square every [CONFIG_GET(number/br_zone_step)] seconds" : "It closes in at once"
	priority_announce("The storm is closing in. [closing_text], until the safe zone is [describe_zone(next_zone_bounds)].", "Storm", 'sound/misc/notice2.ogg', sender_override = "Sector Sensor Network")
	log_game("Battle royale: zone stage [zone_stage] closing in on [describe_zone(next_zone_bounds)].")
	if(!zone_step_time)
		while(zone_closing)
			step_zone()

/// Squares the storm still has to cover on its longest side.
/datum/game_mode/battle_royale/proc/zone_steps_left()
	. = 0
	for(var/side in 1 to 4)
		. = max(., abs(next_zone_bounds[side] - zone_bounds[side]))

/// Moves each side of the zone one square towards the next zone.
/datum/game_mode/battle_royale/proc/step_zone()
	var/list/moved = zone_bounds.Copy()
	for(var/side in 1 to 4)
		if(moved[side] != next_zone_bounds[side])
			moved[side] += moved[side] < next_zone_bounds[side] ? 1 : -1
	zone_bounds = moved
	next_zone_step_at = world.time + zone_step_time
	if(zone_steps_left())
		update_storm_turfs()
		update_zone_arrows()
		return
	finish_closing()

/// The storm has reached the next zone: it stops, and the zone after that is announced.
/datum/game_mode/battle_royale/proc/finish_closing()
	zone_bounds = next_zone_bounds.Copy()
	next_zone_bounds = null
	zone_closing = FALSE
	var/started = isnull(zone_closing_started_at) ? world.time : zone_closing_started_at
	next_zone_shrink_at = max(world.time + 1 MINUTES, started + CONFIG_GET(number/br_zone_interval) MINUTES)
	update_storm_turfs()
	update_zone_arrows()
	var/next_text = zone_closed() ? "The zone will shrink no further." : "The next zone follows."
	priority_announce("The storm has stopped. Safe zone: [describe_zone(zone_bounds)]. [next_text]", "Storm", 'sound/misc/notice1.ogg', sender_override = "Sector Sensor Network")
	log_game("Battle royale: zone stage [zone_stage] done, [describe_zone(zone_bounds)].")
	if(!zone_closed())
		plan_next_zone()

/// The zone as a span of overmap coordinates.
/datum/game_mode/battle_royale/proc/describe_zone(list/bounds)
	return "X [bounds[1]]-[bounds[2]], Y [bounds[3]]-[bounds[4]]"

/// The marks a square should carry, as a key: tint letter, then the sides of the next zone's frame it has.
/datum/game_mode/battle_royale/proc/zone_marks_for(x, y)
	var/key = outside_zone(x, y) ? "S" : (outside_next_zone(x, y) ? "D" : "")
	if(next_zone_bounds && !outside_zone(x, y, next_zone_bounds))
		if(y == next_zone_bounds[4])
			key += "N"
		if(y == next_zone_bounds[3])
			key += "s"
		if(x == next_zone_bounds[2])
			key += "E"
		if(x == next_zone_bounds[1])
			key += "W"
	return key

/// The overlays a marks key stands for.
/proc/br_zone_overlays(key)
	. = list()
	if(findtextEx(key, "S", 1, 2))
		. += GLOB.br_storm_overlay
	else if(findtextEx(key, "D", 1, 2))
		. += GLOB.br_doomed_overlay
	if(findtextEx(key, "N"))
		. += GLOB.br_frame_overlays["[NORTH]"]
	if(findtextEx(key, "s"))
		. += GLOB.br_frame_overlays["[SOUTH]"]
	if(findtextEx(key, "E"))
		. += GLOB.br_frame_overlays["[EAST]"]
	if(findtextEx(key, "W"))
		. += GLOB.br_frame_overlays["[WEST]"]

/// Marks the overmap squares: red in the storm, yellow outside the next zone, and the next zone's green frame.
/datum/game_mode/battle_royale/proc/update_storm_turfs()
	for(var/x in 1 to zone_system.size)
		for(var/y in 1 to zone_system.size)
			var/turf/square = OVERMAP_TOKEN_TURF(x, y, zone_system)
			if(!square)
				continue
			var/wanted = zone_marks_for(x, y)
			var/current = storm_turfs[square] || ""
			if(wanted == current)
				continue
			if(current)
				square.cut_overlay(br_zone_overlays(current))
			if(wanted)
				square.add_overlay(br_zone_overlays(wanted))
				storm_turfs[square] = wanted
			else
				storm_turfs -= square
		CHECK_TICK

/// Removes every mark, for tests.
/datum/game_mode/battle_royale/proc/clear_storm_turfs()
	for(var/turf/square as anything in storm_turfs)
		square.cut_overlay(br_zone_overlays(storm_turfs[square]))
	storm_turfs.Cut()

/// One strike of the storm on every ship outside the zone. Planets get their storm front from process_planet_weather().
/datum/game_mode/battle_royale/proc/storm_strike()
	// Crews hear when their ship enters or leaves the storm.
	for(var/datum/br_team/team as anything in teams)
		if(team.eliminated || team.is_bot)
			continue
		var/list/position = team.get_position()
		var/in_storm = position && team.ship.current_overmap == zone_system && outside_zone(position[1], position[2])
		if(in_storm && !team.in_storm)
			team_message(team, span_userdanger("Your ship has entered the storm! Lightning, ion pulses and meteors will hit it until you get back into [describe_zone(zone_bounds)]."))
		else if(!in_storm && team.in_storm)
			team_message(team, span_boldnotice("Your ship is out of the storm."))
		team.in_storm = in_storm

	if(!storm_enabled)
		return
	// Ships, docked ones included: a ship docked at a planet or signal is where that place is.
	for(var/datum/br_team/team as anything in teams)
		var/datum/overmap/ship/controlled/ship = team.ship
		if(QDELETED(ship) || !ship.shuttle_port || !ship_in_storm(ship))
			continue
		storm_hit_ship(ship)

	// People at a planet or signal outside the zone, off their ship: walls don't keep the storm out.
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
		var/datum/overmap/dynamic/place = SSovermap.get_overmap_object_by_location(victim)
		if(!istype(place) || place.current_overmap != zone_system || !outside_zone(place.x, place.y))
			continue
		storm_discharge(victim, zone_stage)

/// TRUE if the ship, or the place it is docked at, is outside the zone.
/datum/game_mode/battle_royale/proc/ship_in_storm(datum/overmap/ship/controlled/ship)
	if(ship.current_overmap != zone_system)
		return FALSE
	var/list/position = br_overmap_position(ship)
	return position && outside_zone(position[1], position[2])

/// A storm discharge right next to someone: lightning and sometimes an ion pulse, through any walls.
/// It stops crews from sitting out the storm inside a base, an asteroid or a cave.
/datum/game_mode/battle_royale/proc/storm_discharge(mob/living/victim, power)
	if(!prob(min(30 + 10 * power, 80)))
		return
	var/list/turf/spots = list()
	for(var/turf/open/spot in range(4, victim))
		spots += spot
	var/turf/source = length(spots) ? pick(spots) : get_turf(victim)
	if(!source)
		return
	playsound(source, THUNDER_SOUND, 70, TRUE)
	tesla_zap(source, 4, 2000 + 1000 * power, ZAP_STORM_FLAGS)
	if(prob(25 + 5 * power))
		empulse(source, 0, 2 + round(power / 2))
	if(prob(40))
		to_chat(victim, span_userdanger("Storm discharges crackle through the walls around you! Nowhere here is safe: leave!"))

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
	if(!storm_enabled || QDELETED(ship) || !ship.shuttle_port || !ship_in_storm(ship))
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
