/*
 * Crews picked in the lobby, before the round starts.
 *
 * A player can start a crew in the lobby panel, and others can join it, up to BR_LOBBY_CREW_MAX players.
 * At roundstart the mode keeps every lobby crew together on one ship (see assign_crews()). A crew member who
 * joins late goes to the ship their crew got, if it is still in the game.
 *
 * The game mode doesn't exist yet while players sit in the lobby, so the crews live in a global list.
 */

GLOBAL_LIST_EMPTY(br_lobby_crews)

/datum/br_lobby_crew
	var/name
	/// ckeys of the members, the founder first.
	var/list/member_ckeys = list()
	/// Keys (display names) of the members, by ckey.
	var/list/member_keys = list()
	/// The team this crew became at roundstart.
	var/datum/br_team/team

/datum/br_lobby_crew/New(mob/founder)
	if(founder)
		name = "[founder.key]'s crew"
		add(founder)

/datum/br_lobby_crew/proc/add(mob/member)
	member_ckeys |= member.ckey
	member_keys[member.ckey] = member.key

/datum/br_lobby_crew/proc/remove(ckey)
	member_ckeys -= ckey
	member_keys -= ckey
	if(!length(member_ckeys))
		GLOB.br_lobby_crews -= src
		qdel(src)
		return
	if(findtext(name, "'s crew")) // the founder left: the crew is named after whoever leads it now
		name = "[member_keys[member_ckeys[1]]]'s crew"

/// The lobby crew a player is in, or null.
/proc/br_lobby_crew_of(ckey)
	for(var/datum/br_lobby_crew/crew as anything in GLOB.br_lobby_crews)
		if(ckey in crew.member_ckeys)
			return crew

/proc/br_lobby_crew_max()
	return CONFIG_GET(number/br_lobby_crew_max)

/// TRUE while lobby crews can be changed: before the round starts.
/proc/br_lobby_open()
	return SSticker.current_state <= GAME_STATE_PREGAME && CONFIG_GET(number/br_lobby_crew_max) > 1

/// Drops crew members who are no longer in the lobby: disconnected, or gone to observe. Their places free up.
/proc/br_lobby_prune()
	var/list/here = list()
	for(var/mob/dead/new_player/player as anything in GLOB.new_player_list)
		if(player.client && player.ready != PLAYER_READY_TO_OBSERVE)
			here += player.ckey
	for(var/datum/br_lobby_crew/crew as anything in GLOB.br_lobby_crews.Copy())
		for(var/ckey in crew.member_ckeys.Copy())
			if(!(ckey in here))
				crew.remove(ckey)

/// The crew part of the lobby panel.
/proc/br_lobby_panel(mob/dead/new_player/player)
	if(!br_lobby_open())
		return ""
	br_lobby_prune()
	var/link = "byond://?src=[REF(player)];br_crew="
	var/datum/br_lobby_crew/crew = br_lobby_crew_of(player.ckey)
	if(!crew)
		var/joinable = 0
		for(var/datum/br_lobby_crew/other as anything in GLOB.br_lobby_crews)
			if(length(other.member_ckeys) < br_lobby_crew_max())
				joinable++
		return "<p>Crew: random<br>\[ <a href='[link]create'>Start a crew</a> | <a href='[link]join'>Join a crew ([joinable])</a> \]</p>"
	var/list/names = list()
	for(var/ckey in crew.member_ckeys)
		names += crew.member_keys[ckey]
	return "<p>Crew: <b>[html_encode(crew.name)]</b> ([length(crew.member_ckeys)]/[br_lobby_crew_max()])<br>[html_encode(jointext(names, ", "))]<br>\[ <a href='[link]leave'>Leave the crew</a> \]</p>"

/// Handles the crew links of the lobby panel.
/proc/br_lobby_topic(mob/dead/new_player/player, action)
	if(!br_lobby_open() || !player.ckey)
		return
	br_lobby_prune()
	var/datum/br_lobby_crew/current = br_lobby_crew_of(player.ckey)
	switch(action)
		if("create")
			if(current)
				return
			GLOB.br_lobby_crews += new /datum/br_lobby_crew(player)
		if("join")
			if(current)
				return
			var/list/choices = list()
			for(var/datum/br_lobby_crew/crew as anything in GLOB.br_lobby_crews)
				if(length(crew.member_ckeys) < br_lobby_crew_max())
					choices["[crew.name] ([length(crew.member_ckeys)]/[br_lobby_crew_max()])"] = crew
			if(!length(choices))
				to_chat(player, span_warning("There is no crew with room to join. Start your own!"))
				return
			var/picked = tgui_input_list(player, "Which crew do you want to join?", "Join a crew", choices)
			var/datum/br_lobby_crew/crew = choices[picked]
			// Things may have changed while the list was open.
			if(!crew || QDELETED(crew) || !br_lobby_open() || br_lobby_crew_of(player.ckey) || length(crew.member_ckeys) >= br_lobby_crew_max())
				return
			crew.add(player)
			for(var/mob/dead/new_player/member as anything in GLOB.new_player_list)
				if(member != player && (member.ckey in crew.member_ckeys))
					to_chat(member, span_notice("[player.key] joined your crew."))
		if("leave")
			current?.remove(player.ckey)
	br_lobby_refresh_panels()

/// Redraws the lobby panel of everyone still in the lobby, so crew changes show up.
/proc/br_lobby_refresh_panels()
	for(var/mob/dead/new_player/player as anything in GLOB.new_player_list)
		if(player.client)
			player.new_player_panel()

/// Lobby status tab lines: the crews formed so far.
/proc/br_lobby_status_lines()
	. = list()
	if(!br_lobby_open() || !length(GLOB.br_lobby_crews))
		return
	br_lobby_prune()
	if(!length(GLOB.br_lobby_crews))
		return
	. += "Lobby crews:"
	for(var/datum/br_lobby_crew/crew as anything in GLOB.br_lobby_crews)
		var/list/names = list()
		for(var/ckey in crew.member_ckeys)
			names += crew.member_keys[ckey]
		. += "- [crew.name] ([length(crew.member_ckeys)]/[br_lobby_crew_max()]): [jointext(names, ", ")]"

/*
 * Assigning players to teams at roundstart.
 */

/// Splits the given ckeys over the first team_count teams. Lobby crews stay together; everyone else fills the
/// smallest teams, so team sizes stay as even as the crews allow.
/datum/game_mode/battle_royale/proc/assign_crews(list/ckeys, team_count)
	// Units to place: each lobby crew (only its members who are here), then single players.
	var/list/units = list()
	var/list/placed = list()
	for(var/datum/br_lobby_crew/crew as anything in GLOB.br_lobby_crews)
		var/list/present = list()
		for(var/ckey in crew.member_ckeys)
			if(ckey in ckeys)
				present += ckey
		if(!length(present))
			continue
		units += list(present)
		placed += present
	// Biggest crews first, so they get the emptiest ships.
	units = sortTim(units, GLOBAL_PROC_REF(cmp_list_length_dsc))
	for(var/ckey in shuffle(ckeys - placed))
		units += list(list(ckey))

	for(var/list/unit as anything in units)
		var/datum/br_team/smallest
		for(var/i in 1 to team_count)
			var/datum/br_team/team = teams[i]
			if(!smallest || length(team.pending_ckeys) < length(smallest.pending_ckeys))
				smallest = team
		for(var/ckey in unit)
			smallest.pending_ckeys += ckey
			team_by_ckey[ckey] = smallest
		var/datum/br_lobby_crew/crew = br_lobby_crew_of(unit[1])
		if(crew)
			crew.team = smallest

/// How many groups the given players make: each lobby crew with at least one of them counts once, everyone else
/// counts alone. There can't be more player ships than this.
/datum/game_mode/battle_royale/proc/count_lobby_units(list/ckeys)
	var/list/in_crews = list()
	. = 0
	for(var/datum/br_lobby_crew/crew as anything in GLOB.br_lobby_crews)
		var/found = FALSE
		for(var/ckey in crew.member_ckeys)
			if(ckey in ckeys)
				in_crews |= ckey
				found = TRUE
		if(found)
			.++
	. += length(ckeys - in_crews)

/// How many lobby crews have at least one of the given players.
/datum/game_mode/battle_royale/proc/count_lobby_crews(list/ckeys)
	. = 0
	for(var/datum/br_lobby_crew/crew as anything in GLOB.br_lobby_crews)
		for(var/ckey in crew.member_ckeys)
			if(ckey in ckeys)
				.++
				break

/proc/cmp_list_length_dsc(list/a, list/b)
	return length(b) - length(a)
