/**
 * Overmap ship physics, after the CeladonSS13 overmap.
 *
 * Every tick, every ship turns by its turning speed, then moves by its velocity: it glides within its grid square
 * and steps to the next one when it crosses an edge. Ships pass through each other: there is no collision or ramming.
 */
SUBSYSTEM_DEF(overmap_physics)
	name = "Overmap Physics"
	wait = 4
	priority = FIRE_PRIORITY_OVERMAP_MOVEMENT
	flags = SS_KEEP_TIMING | SS_NO_INIT
	runlevels = RUNLEVEL_SETUP | RUNLEVEL_GAME | RUNLEVEL_POSTGAME

	/// Every overmap ship.
	var/list/datum/overmap/ship/ships = list()
	/// Ships still to process this tick.
	var/list/datum/overmap/ship/currentrun = list()

/datum/controller/subsystem/overmap_physics/stat_entry(msg)
	msg = "Ships: [length(ships)]"
	return ..()

/datum/controller/subsystem/overmap_physics/fire(resumed)
	if(!resumed)
		currentrun = ships.Copy()
	var/seconds = wait / 10
	while(length(currentrun))
		var/datum/overmap/ship/ship = currentrun[length(currentrun)]
		currentrun.len--
		if(QDELETED(ship))
			ships -= ship
			continue
		ship.tick_rotation()
		ship.tick_move(seconds)
		if(MC_TICK_CHECK)
			return
