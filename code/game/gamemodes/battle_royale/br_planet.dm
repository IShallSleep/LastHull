/*
 * Planet stay timer.
 *
 * A crew can't camp one planet all round: once its ship docks at a planet (or any other point of interest),
 * it has BR_PLANET_STAY minutes to loot and leave. Then a planetary storm sets in. Every 15 seconds it breaks
 * some of the ship's equipment, harder the longer they stay, a burning storm front sweeps the surface,
 * and storm discharges strike right next to the crew still there, indoors as well.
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

/// The planet (point of interest) the team is at: where its ship is docked, or else where any of its living
/// members are. Leaving the crew behind and flying the ship off doesn't stop the planet timer.
/datum/br_team/proc/get_current_planet()
	. = get_docked_planet()
	if(.)
		return
	for(var/datum/mind/member as anything in members)
		if(!is_member_alive(member))
			continue
		var/datum/overmap/dynamic/place = SSovermap.get_overmap_object_by_location(member.current)
		if(istype(place) && !istype(place, /datum/overmap/dynamic/empty))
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
		var/datum/overmap/dynamic/planet = team.get_current_planet()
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

/// One strike of the planetary storm on a crew that overstayed: broken equipment if the ship is docked there,
/// and storm discharges next to every member still on the planet.
/datum/game_mode/battle_royale/proc/planet_storm_strike(datum/br_team/team, datum/overmap/dynamic/planet, severity)
	var/list/obj/machinery/machines = list()
	var/list/area/ship_areas = team.get_docked_planet() == planet ? team.ship.shuttle_port.shuttle_areas : list()
	for(var/area/ship_area as anything in ship_areas)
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
			storm_discharge(body, severity) // indoors too: no sitting it out in a base
			if(prob(30))
				to_chat(body, span_userdanger("The planetary storm is tearing at your ship. Get back aboard and leave!"))
		else if(length(ship_areas) && SSshuttle.get_containing_shuttle(body) == team.ship?.shuttle_port && prob(30))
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

/*
 * The storm front: a burning storm on a planet's surface, like an ash storm. Shelter indoors keeps you safe.
 * It sweeps every planet outside the safe zone, and every planet a crew has overstayed. Space ruins don't get it.
 */
/datum/weather/ash_storm/br_storm
	name = "storm front"
	desc = "The sector's storm, reaching down to the surface. Burning debris rides the wind; anyone caught outside is scorched."
	telegraph_message = span_boldwarning("The sky darkens and the wind starts to howl: a storm front is coming. Seek shelter indoors!")
	telegraph_duration = 15 SECONDS
	weather_message = span_userdanger("<i>The storm front hits! Burning debris whips across the surface. Get inside!</i>")
	weather_duration_lower = 3 HOURS // it lasts until the planet is safe again
	weather_duration_upper = 3 HOURS
	end_message = span_boldannounce("The storm front passes. It is safe to go outside again.")
	barometer_predictable = FALSE

/datum/game_mode/battle_royale
	/// Planets the storm front is sweeping: planet = TRUE.
	var/list/storming_planets = list()

/// Starts or ends the storm front on each loaded planet. Called from process().
/datum/game_mode/battle_royale/proc/process_planet_weather()
	var/list/wanted = list()
	if(zone_system && zone_stage)
		for(var/datum/overmap/dynamic/planet in zone_system.dynamic_encounters)
			if(planet.mapzone && outside_zone(planet.x, planet.y))
				wanted[planet] = TRUE
	for(var/datum/br_team/team as anything in teams)
		if(team.eliminated || team.is_bot)
			continue
		var/storm_at = planet_storm_at(team)
		var/datum/overmap/dynamic/planet = team.get_current_planet()
		if(planet && storm_at && world.time >= storm_at)
			wanted[planet] = TRUE
	for(var/datum/overmap/dynamic/planet as anything in wanted)
		if(!storming_planets[planet] && start_planet_storm(planet))
			storming_planets[planet] = TRUE
	for(var/datum/overmap/dynamic/planet as anything in storming_planets.Copy())
		if(QDELETED(planet) || !wanted[planet])
			stop_planet_storm(planet)
			storming_planets -= planet

/// Sets the storm front on a planet. FALSE if it can't have one: not loaded, or open space.
/datum/game_mode/battle_royale/proc/start_planet_storm(datum/overmap/dynamic/planet)
	if(QDELETED(planet) || !planet.mapzone || istype(planet, /datum/overmap/dynamic/empty))
		return FALSE
	if(planet.planet && ispath(planet.planet.default_baseturf, /turf/open/space))
		return FALSE // no weather in space
	var/datum/weather_controller/controller = planet.mapzone.weather_controller
	if(!controller)
		controller = new /datum/weather_controller(planet.mapzone)
	if(LAZYACCESS(controller.current_weathers, /datum/weather/ash_storm/br_storm))
		return TRUE
	controller.run_weather(/datum/weather/ash_storm/br_storm)
	return TRUE

/datum/game_mode/battle_royale/proc/stop_planet_storm(datum/overmap/dynamic/planet)
	var/datum/weather_controller/controller = planet?.mapzone?.weather_controller
	var/datum/weather/storm = LAZYACCESS(controller?.current_weathers, /datum/weather/ash_storm/br_storm)
	if(storm && storm.stage != END_STAGE && storm.stage != WIND_DOWN_STAGE)
		storm.wind_down()
