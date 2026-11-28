/*
 * Planet stay timer.
 *
 * A crew can't camp one planet all round: once it is at a planet (or any other point of interest), docked there
 * or with living members on the ground, it has BR_PLANET_STAY minutes to loot and leave. Then a planetary storm
 * sets in. Every 15 seconds it breaks some of the ship's equipment if the ship is docked there, harder the longer
 * they stay, a burning storm front sweeps the surface, and storm discharges strike right next to the crew still
 * there, indoors as well. The helm, the engines and the APCs are spared, so there is always a chance to get away,
 * but not for free.
 *
 * Each planet keeps its own timer per crew. Leaving and coming back within BR_PLANET_MEMORY minutes continues the
 * old timer, and visiting another planet in between doesn't reset it. A crew split over two planets runs both timers.
 */

/// One crew's time at one planet.
/datum/br_planet_visit
	var/datum/weakref/planet_ref
	var/planet_name
	/// Time spent here before the current visit, in deciseconds.
	var/banked = 0
	/// world.time the current visit started, or null while the crew is away.
	var/started_at
	/// world.time the crew last left.
	var/left_at
	/// Warnings already given this visit: "5", "1", "storm".
	var/list/warned = list()
	/// world.time of the last planetary storm strike.
	var/last_strike_at = 0

/datum/br_planet_visit/New(datum/overmap/dynamic/planet)
	planet_ref = WEAKREF(planet)
	planet_name = planet.name

/// Deciseconds spent at the planet, the current visit included.
/datum/br_planet_visit/proc/stay_time()
	if(isnull(started_at))
		return banked
	return banked + world.time - started_at

/datum/br_team
	/// The team's visits: REF(planet) = /datum/br_planet_visit.
	var/list/planet_visits = list()

/// The planet (point of interest) the team's ship is docked at, or null.
/datum/br_team/proc/get_docked_planet()
	if(QDELETED(ship))
		return null
	var/datum/overmap/dynamic/place = ship.docked_to
	if(!istype(place) || istype(place, /datum/overmap/dynamic/empty))
		return null
	return place

/// Every planet the team is at: where its ship is docked, and wherever its living members are.
/// Leaving the crew behind and flying the ship off doesn't stop that planet's timer.
/datum/br_team/proc/get_present_planets()
	. = list()
	var/datum/overmap/dynamic/docked = get_docked_planet()
	if(docked)
		. |= docked
	for(var/datum/mind/member as anything in members)
		if(!is_member_alive(member))
			continue
		var/datum/overmap/place = SSovermap.get_overmap_object_by_location(member.current)
		// Aboard any ship docked at a planet, someone else's included, counts as at that planet.
		while(istype(place, /datum/overmap/ship) && place.docked_to)
			place = place.docked_to
		if(istype(place, /datum/overmap/dynamic) && !istype(place, /datum/overmap/dynamic/empty))
			. |= place

/// The team's record for a planet, made on first visit.
/datum/br_team/proc/visit_for(datum/overmap/dynamic/planet)
	var/key = REF(planet)
	. = planet_visits[key]
	if(!.)
		. = new /datum/br_planet_visit(planet)
		planet_visits[key] = .

/// world.time the planetary storm starts for a visit in progress, or null.
/datum/game_mode/battle_royale/proc/visit_storm_at(datum/br_planet_visit/visit)
	var/limit = CONFIG_GET(number/br_planet_stay)
	if(!limit || isnull(visit?.started_at))
		return null
	return visit.started_at + limit MINUTES - visit.banked

/// Tracks every player crew's planet visits, warns them, and runs the planetary storm. Called from process().
/datum/game_mode/battle_royale/proc/process_planet_stays()
	if(!CONFIG_GET(number/br_planet_stay))
		return
	var/memory = CONFIG_GET(number/br_planet_memory) MINUTES
	for(var/datum/br_team/team as anything in teams)
		if(team.eliminated || team.is_bot)
			continue
		var/list/present = team.get_present_planets()

		// Leaving: bank the time. Forget planets that are gone.
		for(var/key in team.planet_visits.Copy())
			var/datum/br_planet_visit/visit = team.planet_visits[key]
			var/datum/overmap/dynamic/planet = visit.planet_ref.resolve()
			if(QDELETED(planet))
				team.planet_visits -= key
				continue
			if(!isnull(visit.started_at) && !(planet in present))
				visit.banked = visit.stay_time()
				visit.started_at = null
				visit.left_at = world.time
				visit.warned.Cut()

		// Arriving, warnings, and the storm.
		for(var/datum/overmap/dynamic/planet as anything in present)
			var/datum/br_planet_visit/visit = team.visit_for(planet)
			if(isnull(visit.started_at))
				if(!isnull(visit.left_at) && world.time > visit.left_at + memory)
					visit.banked = 0 // long enough away: a fresh visit
				visit.started_at = world.time
				var/time_left = visit_storm_at(visit) - world.time
				if(time_left > 0)
					team_message(team, span_boldwarning("Landed at [planet.name]. A planetary storm will set in in [br_duration(time_left)]: loot what you can and leave before it breaks your ship."))
				else
					team_message(team, span_userdanger("You came back to [planet.name] too soon: the planetary storm is still raging here!"))

			var/left = visit_storm_at(visit) - world.time
			if(left <= 5 MINUTES && left > 1 MINUTES && !("5" in visit.warned))
				visit.warned += "5"
				team_message(team, span_boldwarning("Planetary storm at [planet.name] in 5 minutes. Start heading back to the ship."))
			else if(left <= 1 MINUTES && left > 0 && !("1" in visit.warned))
				visit.warned += "1"
				team_message(team, span_userdanger("Planetary storm at [planet.name] in 1 minute! Get back aboard and undock."))
			else if(left <= 0)
				if(!("storm" in visit.warned))
					visit.warned += "storm"
					team_message(team, span_userdanger("The planetary storm has hit [planet.name]! It will wreck your ship's equipment until you leave."))
				if(storm_enabled && world.time >= visit.last_strike_at + 15 SECONDS)
					visit.last_strike_at = world.time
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
				to_chat(body, span_userdanger("The planetary storm is tearing at you. Get off this planet!"))
		else if(length(ship_areas) && SSshuttle.get_containing_shuttle(body) == team.ship?.shuttle_port && prob(30))
			to_chat(body, span_warning("The planetary storm batters the hull. Sparks fly from the ship's equipment."))

/// The most urgent planet timer as a status line for the team, or null.
/datum/game_mode/battle_royale/proc/planet_status_line(datum/br_team/team)
	if(!team || team.is_bot || !CONFIG_GET(number/br_planet_stay))
		return null
	var/datum/br_planet_visit/urgent
	var/urgent_at
	for(var/key in team.planet_visits)
		var/datum/br_planet_visit/visit = team.planet_visits[key]
		var/storm_at = visit_storm_at(visit)
		if(!isnull(storm_at) && (isnull(urgent_at) || storm_at < urgent_at))
			urgent = visit
			urgent_at = storm_at
	if(!urgent)
		return null
	if(world.time >= urgent_at)
		return "Planet: PLANETARY STORM at [urgent.planet_name], leave now!"
	return "Planet: storm at [urgent.planet_name] in [br_countdown(urgent_at)]"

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
	/// Planets the storm front was started on: planet = TRUE. Used to stop it once a planet is safe.
	var/list/storming_planets = list()

/// Starts or ends the storm front on each loaded planet. Called from process().
/datum/game_mode/battle_royale/proc/process_planet_weather()
	var/list/wanted = list()
	// The sector storm reaches planets outside the zone, unless admins turned storm damage off.
	if(zone_system && zone_stage && storm_enabled)
		for(var/datum/overmap/dynamic/planet in zone_system.dynamic_encounters)
			if(planet.mapzone && outside_zone(planet.x, planet.y))
				wanted[planet] = TRUE
	// The planet timer's storm: every planet a crew has overstayed.
	for(var/datum/br_team/team as anything in teams)
		if(!storm_enabled || team.eliminated || team.is_bot)
			continue
		for(var/key in team.planet_visits)
			var/datum/br_planet_visit/visit = team.planet_visits[key]
			var/storm_at = visit_storm_at(visit)
			var/datum/overmap/dynamic/planet = visit.planet_ref.resolve()
			if(planet && storm_at && world.time >= storm_at)
				wanted[planet] = TRUE
	// Checked against the weather itself every time, so a storm that ended or wound down comes back.
	for(var/datum/overmap/dynamic/planet as anything in wanted)
		if(planet_storm_running(planet) || start_planet_storm(planet))
			storming_planets[planet] = TRUE
	for(var/datum/overmap/dynamic/planet as anything in storming_planets.Copy())
		if(QDELETED(planet) || !wanted[planet])
			stop_planet_storm(planet)
			storming_planets -= planet

/// The storm front weather on a planet, if any, in whatever stage.
/datum/game_mode/battle_royale/proc/planet_storm_weather(datum/overmap/dynamic/planet)
	var/datum/weather_controller/controller = planet?.mapzone?.weather_controller
	return LAZYACCESS(controller?.current_weathers, /datum/weather/ash_storm/br_storm)

/// TRUE if the storm front is on, and not winding down.
/datum/game_mode/battle_royale/proc/planet_storm_running(datum/overmap/dynamic/planet)
	var/datum/weather/storm = planet_storm_weather(planet)
	return storm && storm.stage != END_STAGE && storm.stage != WIND_DOWN_STAGE

/// Sets the storm front on a planet. FALSE if it can't now: not loaded, open space, or the last one still winding down.
/datum/game_mode/battle_royale/proc/start_planet_storm(datum/overmap/dynamic/planet)
	if(QDELETED(planet) || !planet.mapzone || istype(planet, /datum/overmap/dynamic/empty))
		return FALSE
	if(planet.planet && ispath(planet.planet.default_baseturf, /turf/open/space))
		return FALSE // no weather in space
	if(planet_storm_weather(planet))
		return planet_storm_running(planet) // a winding down storm must end first; try again next time
	var/datum/weather_controller/controller = planet.mapzone.weather_controller
	if(!controller)
		controller = new /datum/weather_controller(planet.mapzone)
	controller.run_weather(/datum/weather/ash_storm/br_storm)
	return TRUE

/datum/game_mode/battle_royale/proc/stop_planet_storm(datum/overmap/dynamic/planet)
	if(planet_storm_running(planet))
		var/datum/weather/storm = planet_storm_weather(planet)
		storm.wind_down()
