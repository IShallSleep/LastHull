/*
 * Sector mission board, for battle royale, which has no outposts.
 *
 * Missions normally belong to the outpost that issued them. Here one board issues them for the whole sector,
 * and crews take and turn them in through their trade uplink, so every crew competes for the same contracts.
 *
 * Missions only use their issuer's name, `missions` list, get_mission_sector() and QDELETING signal,
 * so the board provides exactly those, under the same names as /datum/overmap/outpost.
 */

/// The one sector mission board.
GLOBAL_DATUM(mission_board, /datum/mission_board)

/proc/get_mission_board()
	if(!GLOB.mission_board)
		GLOB.mission_board = new
	return GLOB.mission_board

/datum/mission_board
	var/name = "Sector Contract Exchange"
	/// Used by mission announcements in place of an outpost's administrator.
	var/outpost_administrator = "The Sector Contract Exchange"
	/// Missions on offer. Accepted missions move to the accepting ship's list.
	var/list/datum/mission/missions
	/// Most missions on offer at once.
	var/max_missions = 30
	/// Sector the mission being generated right now is set in.
	var/datum/overmap_star_system/mission_system

/datum/mission_board/New()
	fill_missions()
	addtimer(CALLBACK(src, PROC_REF(cycle_missions)), 30 MINUTES, TIMER_STOPPABLE|TIMER_LOOP|TIMER_DELETE_ME)

/datum/mission_board/Destroy()
	QDEL_LIST(missions)
	return ..()

/datum/mission_board/proc/get_mission_sector()
	if(!mission_system)
		mission_system = pick(length(SSovermap.wild_sectors) ? SSovermap.wild_sectors : SSovermap.tracked_star_systems)
	return mission_system

/datum/mission_board/proc/fill_missions()
	max_missions = min(20 + (length(SSovermap.controlled_ships) * 2), 40)
	var/attempts = max_missions * 2
	while(LAZYLEN(missions) < max_missions && attempts-- > 0)
		// spread missions over every sector
		mission_system = pick(length(SSovermap.wild_sectors) ? SSovermap.wild_sectors : SSovermap.tracked_star_systems)
		var/mission_type = SSmissions.get_weighted_mission_type(mission_system)
		if(!mission_type)
			continue
		var/datum/mission/new_mission = new mission_type(src)
		if(QDELETED(new_mission))
			continue
		LAZYADD(missions, new_mission)

/// Replaces the missions nobody took. Accepted and high priority missions stay.
/datum/mission_board/proc/cycle_missions()
	for(var/datum/mission/target_mission as anything in missions)
		if(!target_mission.accepted && !target_mission.high_priority && !target_mission.keep_on_board)
			LAZYREMOVE(missions, target_mission)
			qdel(target_mission)
	fill_missions()

/// Drops offered missions whose required planet no longer exists anywhere, then refills.
/datum/mission_board/proc/update_mission_list()
	for(var/datum/mission/target_mission as anything in missions)
		if(!length(target_mission.required_locations))
			continue
		var/found = FALSE
		for(var/datum/overmap/dynamic/encounter as anything in SSovermap.dynamic_encounters)
			if(QDELETED(encounter) || !encounter.planet)
				continue
			if(encounter.planet.planet in target_mission.required_locations)
				found = TRUE
				break
		if(!found)
			qdel(target_mission)
	fill_missions()
