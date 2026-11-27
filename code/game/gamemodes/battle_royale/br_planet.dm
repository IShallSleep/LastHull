/*
 * Planet stay timer.
 *
 * A crew can't camp one planet all round: once its ship docks at a planet (or any other point of interest),
 * it has BR_PLANET_STAY minutes to loot and leave. Then a planetary storm sets in. Every 15 seconds it breaks
 * some of the ship's equipment and irradiates the crew out on the surface, harder the longer they stay.
 * The helm, the engines and the APCs are spared, so there is always a chance to get away, but not for free.
 * Leaving and coming back soon after continues the old timer instead of starting a new one.
 */

/datum/br_team
	/// Weakref to the planet the ship is docked at, or last left.
	var/datum/weakref/stay_planet_ref
	/// Time spent at that planet so far, in deciseconds, not counting the current visit.
	var/stay_banked = 0
	/// world.time the current visit started, or null when the ship is not at a planet.
	var/stay_started_at
	/// world.time the ship last left the planet.
	var/stay_left_at
	/// Warnings already given this visit: "5", "1", "storm".
	var/list/stay_warned = list()
	/// world.time of the last planetary storm strike.
	var/last_planet_strike_at = 0

/// The planet (point of interest) the team's ship is docked at, or null.
/datum/br_team/proc/get_docked_planet()
	if(QDELETED(ship))
		return null
	var/datum/overmap/dynamic/place = ship.docked_to
	if(!istype(place) || istype(place, /datum/overmap/dynamic/empty))
		return null
	return place

/// Deciseconds spent at the current planet, this visit included.
/datum/br_team/proc/get_stay_time()
	if(isnull(stay_started_at))
		return stay_banked
	return stay_banked + world.time - stay_started_at

/// world.time the planetary storm starts for the current visit, or null.
/datum/game_mode/battle_royale/proc/planet_storm_at(datum/br_team/team)
	var/limit = CONFIG_GET(number/br_planet_stay)
	if(!limit || isnull(team.stay_started_at))
		return null
	return team.stay_started_at + limit MINUTES - team.stay_banked

/// Tracks docking for every player crew, warns them, and runs the planetary storm. Called from process().
/datum/game_mode/battle_royale/proc/process_planet_stays()
	if(!CONFIG_GET(number/br_planet_stay))
		return
	for(var/datum/br_team/team as anything in teams)
		if(team.eliminated || team.is_bot)
			continue
		var/datum/overmap/dynamic/planet = team.get_docked_planet()
		var/datum/overmap/dynamic/last_planet = team.stay_planet_ref?.resolve()

		if(!planet)
			if(!isnull(team.stay_started_at)) // just left
				team.stay_banked = team.get_stay_time()
				team.stay_started_at = null
				team.stay_left_at = world.time
				team.stay_warned.Cut()
			continue

		if(isnull(team.stay_started_at)) // just arrived
			var/memory = CONFIG_GET(number/br_planet_memory) MINUTES
			if(planet != last_planet || isnull(team.stay_left_at) || world.time > team.stay_left_at + memory)
				team.stay_banked = 0
			team.stay_planet_ref = WEAKREF(planet)
			team.stay_started_at = world.time
			var/left = planet_storm_at(team) - world.time
			if(left > 0)
				team_message(team, span_boldwarning("Landed at [planet.name]. A planetary storm will set in in [br_duration(left)]: loot what you can and leave before it breaks your ship."))
			else
				team_message(team, span_userdanger("You came back to [planet.name] too soon: the planetary storm is still raging here!"))

		var/storm_at = planet_storm_at(team)
		var/left = storm_at - world.time
		if(left <= 5 MINUTES && left > 1 MINUTES && !("5" in team.stay_warned))
			team.stay_warned += "5"
			team_message(team, span_boldwarning("Planetary storm at [planet.name] in 5 minutes. Start heading back to the ship."))
		else if(left <= 1 MINUTES && left > 0 && !("1" in team.stay_warned))
			team.stay_warned += "1"
			team_message(team, span_userdanger("Planetary storm at [planet.name] in 1 minute! Get back aboard and undock."))
		else if(left <= 0)
			if(!("storm" in team.stay_warned))
				team.stay_warned += "storm"
				team_message(team, span_userdanger("The planetary storm has hit [planet.name]! It will wreck your ship's equipment until you leave."))
			if(world.time >= team.last_planet_strike_at + 15 SECONDS)
				team.last_planet_strike_at = world.time
				planet_storm_strike(team, planet, 1 + round(-left / (5 MINUTES)))

/// One strike of the planetary storm on a ship that overstayed: broken equipment, and radiation on the surface.
/datum/game_mode/battle_royale/proc/planet_storm_strike(datum/br_team/team, datum/overmap/dynamic/planet, severity)
	var/list/obj/machinery/machines = list()
	for(var/area/ship_area as anything in team.ship.shuttle_port.shuttle_areas)
		for(var/obj/machinery/machine in ship_area)
			if(machine.resistance_flags & INDESTRUCTIBLE || machine.machine_stat & BROKEN)
				continue
			// Spared so the crew can always get away.
			if(istype(machine, /obj/machinery/computer/helm) || istype(machine, /obj/machinery/power/shuttle) || istype(machine, /obj/machinery/power/apc))
				continue
			machines += machine
	for(var/i in 1 to min(severity, length(machines)))
		var/obj/machinery/victim = pick_n_take(machines)
		do_sparks(3, TRUE, victim)
		victim.take_damage(victim.max_integrity * rand(30, 60) / 100, BRUTE, "", FALSE)

	for(var/datum/mind/member as anything in team.members)
		var/mob/living/body = member.current
		if(!istype(body) || body.stat == DEAD)
			continue
		if(SSovermap.get_overmap_object_by_location(body) == planet)
			body.rad_act(40 * severity)
			if(prob(30))
				to_chat(body, span_userdanger("The planetary storm is tearing at you. Get off this planet!"))
		else if(SSshuttle.get_containing_shuttle(body) == team.ship.shuttle_port && prob(30))
			to_chat(body, span_warning("The planetary storm batters the hull. Sparks fly from the ship's equipment."))

/// The planet timer as a status line for the team, or null.
/datum/game_mode/battle_royale/proc/planet_status_line(datum/br_team/team)
	if(!team || team.is_bot || !CONFIG_GET(number/br_planet_stay))
		return null
	var/storm_at = planet_storm_at(team)
	if(isnull(storm_at))
		return null
	var/datum/overmap/dynamic/planet = team.stay_planet_ref?.resolve()
	if(world.time >= storm_at)
		return "Planet: PLANETARY STORM at [planet?.name], leave now!"
	return "Planet: storm at [planet?.name] in [br_countdown(storm_at)]"
