/*
 * The sector map: the whole sector at a glance, for finding your way.
 *
 * It shows only what everyone knows: the planets, the safe zone, the next zone, your own ship, and for
 * BR_MAP_SHIP_TIME minutes after a sensor sweep, the uncloaked ships it found.
 * Open it from the helm console or with Sector Map in the OOC tab.
 */

/// Map colours for planet types.
GLOBAL_LIST_INIT(br_planet_colors, list(
	DYNAMIC_WORLD_LAVA = "#ff6a2b",
	DYNAMIC_WORLD_ICE = "#9fe3ff",
	DYNAMIC_WORLD_SAND = "#e8c96a",
	DYNAMIC_WORLD_JUNGLE = "#4fc35a",
	DYNAMIC_WORLD_ROCKPLANET = "#a8927a",
	DYNAMIC_WORLD_BEACHPLANET = "#4fd1c5",
	DYNAMIC_WORLD_WASTEPLANET = "#9aa83c",
	DYNAMIC_WORLD_MOON = "#c9c9d6",
	DYNAMIC_WORLD_SPACERUIN = "#c77dff",
))

/datum/game_mode/battle_royale
	/// The sector map window everyone shares.
	var/datum/br_sector_map/sector_map

/datum/game_mode/battle_royale/has_sector_map()
	return !!zone_system

/datum/game_mode/battle_royale/open_sector_map(mob/user)
	if(!zone_system || !user)
		return
	if(!sector_map)
		sector_map = new(src)
	sector_map.ui_interact(user)

/datum/br_sector_map
	var/datum/game_mode/battle_royale/mode

/datum/br_sector_map/New(datum/game_mode/battle_royale/_mode)
	mode = _mode

/datum/br_sector_map/Destroy()
	mode = null
	return ..()

/datum/br_sector_map/ui_state(mob/user)
	return GLOB.always_state

/datum/br_sector_map/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "BattleRoyaleSectorMap")
		ui.open()

/datum/br_sector_map/ui_data(mob/user)
	var/datum/overmap_star_system/sector = mode.zone_system
	if(!sector)
		return list()
	. = list(
		"size" = sector.size,
		"zone" = mode.zone_bounds,
		"next" = mode.next_zone_bounds,
		"closing" = mode.zone_closing,
		"status" = mode.zone_status_lines(null),
	)

	var/list/planets = list()
	for(var/datum/overmap/dynamic/planet in sector.dynamic_encounters)
		if(istype(planet, /datum/overmap/dynamic/empty) || !planet.x)
			continue
		var/kind = planet.planet?.planet
		planets += list(list(
			"name" = planet.name,
			"x" = planet.x,
			"y" = planet.y,
			"color" = GLOB.br_planet_colors[kind] || "#d0d0d0",
			"signal" = kind == DYNAMIC_WORLD_SPACERUIN,
		))
	.["planets"] = planets

	var/show_for = CONFIG_GET(number/br_map_ship_time) MINUTES
	if(mode.last_sweep_at && world.time < mode.last_sweep_at + show_for)
		.["ships"] = mode.last_sweep_ships
		.["sweepLeft"] = round((mode.last_sweep_at + show_for - world.time) / 10)
	else
		.["ships"] = list()

	// Your own ship, or where you are.
	var/datum/br_team/team = user?.ckey && mode.team_by_ckey[user.ckey]
	var/list/own_position
	var/own_name
	if(team && !team.eliminated && !QDELETED(team.ship) && team.ship.current_overmap == sector)
		own_position = team.get_position()
		own_name = team.name
	else if(isliving(user))
		var/datum/overmap/location = SSovermap.get_overmap_object_by_location(user)
		if(location?.current_overmap == sector)
			own_position = br_overmap_position(location)
			own_name = location.name
	if(own_position)
		.["you"] = list("name" = own_name, "x" = own_position[1], "y" = own_position[2])

/client/verb/battle_royale_sector_map()
	set name = "Sector Map"
	set category = "OOC"
	if(!SSticker.mode?.has_sector_map())
		to_chat(src, span_notice("There is no sector map this round."))
		return
	SSticker.mode.open_sector_map(mob)
