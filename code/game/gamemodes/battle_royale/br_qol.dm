/*
 * What players and admins can see and do about the round.
 *
 * Players: a roundstart briefing window, a Battle Royale block in the Status tab (timers, the last sweep, the zone and
 * where you stand against it), and the Round Status verb in the OOC tab.
 * Admins: the Battle Royale Panel (Admin.Game) to see every crew and push the round's timers around.
 */

/// Time from now until world.time `at`, as m:ss.
/proc/br_countdown(at)
	return br_duration(at - world.time)

/// A duration in deciseconds as m:ss.
/proc/br_duration(deciseconds)
	var/seconds = max(0, round(deciseconds / 10))
	var/rest = seconds % 60
	return "[round(seconds / 60)]:[rest < 10 ? "0" : ""][rest]"

/// world.time the round ends by time limit, or null with no limit.
/datum/game_mode/battle_royale/proc/time_limit_at()
	var/limit = CONFIG_GET(number/br_time_limit)
	if(!limit)
		return null
	return deployed_at + limit MINUTES + time_limit_bonus

/datum/game_mode/battle_royale
	/// Extra time admins added to the time limit.
	var/time_limit_bonus = 0

/// Tells every member of a team something.
/datum/game_mode/battle_royale/proc/team_message(datum/br_team/team, message)
	for(var/datum/mind/member as anything in team.members)
		if(member.current)
			to_chat(member.current, message)

/// The briefing's sections: list(list("title" = text, "lines" = list(text))).
/datum/game_mode/battle_royale/proc/briefing_sections()
	. = list()
	. += list(list("title" = "Goal", "lines" = list(
		"Every crew is hostile. The last crew with a living member wins.",
		"Crews formed in the lobby before the start stay together on one ship.",
		"Research, mine, salvage and land on planets as usual, and arm up for the fight.",
		"Ghosting out or leaving your body counts as being out.",
	)))
	. += list(list("title" = "Sensor sweeps", "lines" = list(
		"In [CONFIG_GET(number/br_grace_period)] minutes the first sweep broadcasts every surviving ship's position to everyone.",
		"Then a sweep every [CONFIG_GET(number/br_sweep_interval)] minutes, [CONFIG_GET(number/br_sweep_interval_step)] minutes sooner each time, down to every [CONFIG_GET(number/br_sweep_interval_min)] minutes.",
		"A warning comes 1 minute before each sweep. The last sweep's positions stay in the Status tab.",
	)))
	if(zone_system)
		. += list(list("title" = "Storm", "lines" = list(
			"The whole [zone_system.size]x[zone_system.size] sector is safe for the first [CONFIG_GET(number/br_zone_start)] minutes.",
			"Then every [CONFIG_GET(number/br_zone_interval)] minutes the storm closes in: it creeps one square every [CONFIG_GET(number/br_zone_step)] seconds, until the zone is [CONFIG_GET(number/br_zone_shrink_percent)]% of its size.",
			"The next zone is always shown ahead: a green frame on the overmap, with the squares it leaves out tinted yellow. The storm is red.",
			"The first zone is announced [CONFIG_GET(number/br_zone_warning)] minutes before the storm moves, every later one as soon as the storm stops.",
			"In the storm, lightning, ion pulses and meteors hit ships, and a burning storm front sweeps planets (shelter indoors). It gets harder with every stage. Green chevrons by your ship point to safety.",
		)))
	if(CONFIG_GET(number/br_planet_stay))
		. += list(list("title" = "Planets", "lines" = list(
			"Once your ship docks at a planet or signal, you have [CONFIG_GET(number/br_planet_stay)] minutes there.",
			"Then a planetary storm sets in: it breaks your ship's equipment, and a burning storm front sweeps the surface, until you leave.",
			"Warnings come 5 minutes and 1 minute ahead. Coming back to the same planet soon after continues the old timer.",
		)))
	if(CONFIG_GET(number/br_bounty_max))
		. += list(list("title" = "Bounties", "lines" = list(
			"At every sensor sweep the Sector Contract Exchange posts a bounty on the crew with the most people alive, up to [CONFIG_GET(number/br_bounty_max)] open at once.",
			"Any other crew can take it on its trade uplink. It pays once the target crew is wiped out, to whoever holds the contract then; a ship holds one bounty at a time.",
			"A dead crew's uplink keeps its contracts: loot it to turn them in. Bounty targets show gold on the sector map.",
		)))
	. += list(list("title" = "Trade and boarding", "lines" = list(
		"There are no outposts. The captain starts with a trade uplink and a kit: a trade telepad beacon and a boarding telepad beacon.",
		"Deploy the trade telepad on your ship to sell goods; link the uplink to it to buy goods and take missions. The uplink survives its crew, as loot.",
		"To board a ship, fly onto its square and pick Grapple (Boarding) at the helm, or use the boarding telepad next to it.",
	)))
	if(time_limit_at())
		. += list(list("title" = "Time limit", "lines" = list(
			"After [CONFIG_GET(number/br_time_limit)] minutes the round ends and the crew with the most survivors wins.",
		)))
	. += list(list("title" = "Where to look", "lines" = list(
		"Status tab: every timer, the last sweep, the zone and your position against it.",
		"The Sector map button on the helm console shows the whole sector: planets, the zone, and ships found by the last sweep.",
		"OOC tab: Round Briefing reopens this window, Round Status prints the timers to chat.",
	)))

/// Opens the briefing window for everyone at roundstart.
/datum/game_mode/battle_royale/proc/announce_briefing()
	briefing = new(src)
	for(var/mob/player as anything in GLOB.player_list)
		if(!isnewplayer(player))
			briefing.ui_interact(player)
	to_chat(world, span_boldannounce("The round briefing is open. Reopen it any time from the OOC tab: Round Briefing."))

/datum/game_mode/battle_royale
	/// The briefing window everyone shares.
	var/datum/br_briefing/briefing

/// The round briefing window: the rules, and the live timers.
/datum/br_briefing
	var/datum/game_mode/battle_royale/mode

/datum/br_briefing/New(datum/game_mode/battle_royale/_mode)
	mode = _mode

/datum/br_briefing/Destroy()
	mode = null
	return ..()

/datum/br_briefing/ui_state(mob/user)
	return GLOB.always_state

/datum/br_briefing/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "BattleRoyaleBriefing")
		ui.open()

/datum/br_briefing/ui_static_data(mob/user)
	return list("sections" = mode.briefing_sections())

/datum/br_briefing/ui_data(mob/user)
	var/list/status = list()
	for(var/line in mode.status_tab_lines(user))
		if(line != "" && line != "BATTLE ROYALE")
			status += line
	return list("status" = status)

/client/verb/battle_royale_briefing()
	set name = "Round Briefing"
	set category = "OOC"
	var/datum/game_mode/battle_royale/mode = SSticker.mode
	if(!istype(mode) || !mode.briefing)
		to_chat(src, span_notice("The round has not started yet."))
		return
	mode.briefing.ui_interact(mob)

/// Overmap square of an overmap object, counting a docked one as where it is docked.
/proc/br_overmap_position(datum/overmap/place)
	while(place && !place.x && place.docked_to)
		place = place.docked_to
	if(!place?.x)
		return null
	return list(place.x, place.y)

/// The zone's state, as lines; `position` (list(x, y)) adds where that square stands, under `label`.
/datum/game_mode/battle_royale/proc/zone_status_lines(list/position, label = "Your position")
	. = list()
	if(!zone_system)
		return
	if(zone_closed())
		. += "Safe zone: [describe_zone(zone_bounds)] (final)"
	else if(!zone_stage)
		. += "Safe zone: the whole sector"
	else
		. += "Safe zone: [describe_zone(zone_bounds)] (stage [zone_stage])"
	if(zone_paused_at)
		. += "Storm: paused by the admins"
	if(zone_closing)
		. += "STORM CLOSING IN: one square every [round(zone_step_time / 10)]s, stops at [describe_zone(next_zone_bounds)]"
	else if(next_zone_bounds)
		. += "Next zone: [describe_zone(next_zone_bounds)] (green frame), storm moves in [br_countdown(next_zone_shrink_at)]"
	else if(!zone_closed())
		. += "Next zone announced in [br_countdown(next_zone_announce_at())] (storm moves in [br_countdown(next_zone_shrink_at)])"
	if(!storm_enabled)
		. += "Storm damage: off (admins)"
	if(position)
		var/state = "inside the safe zone"
		if(outside_zone(position[1], position[2]))
			state = "IN THE STORM, get to the safe zone!"
		else if(outside_next_zone(position[1], position[2]))
			state = "outside the next zone, move!"
		. += "[label]: ([position[1]], [position[2]]), [state]"

/// Lines for the Status tab of `user`.
/datum/game_mode/battle_royale/status_tab_lines(mob/user)
	if(!deployed_at)
		return null
	. = list("", "BATTLE ROYALE")
	if(round_over)
		. += winner ? "Round over: [winner.name] won" : "Round over: draw"
		return
	var/crews_left = 0
	for(var/datum/br_team/team as anything in teams)
		if(!team.eliminated)
			crews_left++
	. += "Round time: [br_duration(world.time - deployed_at)]"
	. += "Crews left: [crews_left] of [length(teams)]"
	var/datum/br_team/own_team = user.ckey && team_by_ckey[user.ckey]
	if(own_team)
		. += "Your crew: [own_team.name], [own_team.eliminated ? "eliminated" : "[own_team.count_alive()] alive"]"
		var/planet_line = planet_status_line(own_team)
		if(planet_line)
			. += planet_line
	. += "Next sensor sweep in [br_countdown(next_sweep_at)]"
	. += bounty_status_lines()
	if(last_sweep_lines)
		. += "Sweep #[sweep_count], [br_duration(world.time - last_sweep_at)] ago:"
		for(var/line in last_sweep_lines)
			. += "- [line]"
	var/list/position
	if(isliving(user) && user.stat != DEAD)
		var/datum/overmap/location = SSovermap.get_overmap_object_by_location(user)
		if(location?.current_overmap == zone_system)
			position = br_overmap_position(location)
	. += zone_status_lines(position)
	var/limit_at = time_limit_at()
	if(limit_at)
		. += "Time limit in [br_countdown(limit_at)]"

/// The round's state in chat, for anyone.
/client/verb/battle_royale_status()
	set name = "Round Status"
	set category = "OOC"
	var/list/lines = SSticker.mode?.status_tab_lines(mob)
	if(!length(lines))
		to_chat(src, span_notice("The round has not started yet."))
		return
	to_chat(src, span_notice(jointext(lines, "<br>")))

// --- Admin panel ---

/client/proc/battle_royale_panel()
	set name = "Battle Royale Panel"
	set category = "Admin.Game"
	if(!check_rights(R_ADMIN))
		return
	var/datum/game_mode/battle_royale/mode = SSticker.mode
	if(!istype(mode) || !mode.deployed_at)
		to_chat(src, span_warning("The battle royale has not started yet."))
		return
	mode.show_admin_panel(mob)

/datum/game_mode/battle_royale/proc/admin_link(text, action, datum/br_team/team)
	return "<a href='byond://?src=[REF(src)];br_action=[action][team ? ";br_team=[REF(team)]" : ""]'>[text]</a>"

/datum/game_mode/battle_royale/proc/show_admin_panel(mob/user)
	var/list/dat = list()
	dat += "<b>Round time:</b> [br_duration(world.time - deployed_at)] [admin_link("(refresh)", "refresh")]<br>"
	if(round_over)
		dat += "<b>Round over:</b> [winner ? "[winner.name] won" : "draw"]. [end_reason]<br>"
	var/limit_at = time_limit_at()
	dat += "<b>Time limit:</b> [limit_at ? "in [br_countdown(limit_at)]" : "none"] [admin_link("+10 min", "limit_delay")]<br><br>"

	dat += "<b>Sensor sweeps:</b> #[sweep_count] done, next in [br_countdown(next_sweep_at)] "
	dat += "[admin_link("Sweep now", "sweep")] [admin_link("+5 min", "sweep_delay")]<br><br>"

	if(zone_system)
		dat += "<b>Storm:</b><br>[jointext(zone_status_lines(null), "<br>")]<br>"
		dat += "[admin_link("Announce next zone now", "zone_announce")] "
		dat += "[admin_link("Start closing in", "zone_move")] "
		dat += "[admin_link("Close in at once", "zone_now")] "
		dat += "[admin_link("+5 min", "zone_delay")] "
		dat += "[admin_link(zone_paused_at ? "Resume timer" : "Pause timer", "zone_pause")] "
		dat += "[admin_link(storm_enabled ? "Disable storm damage" : "Enable storm damage", "storm_toggle")]<br><br>"
	else
		dat += "<b>Storm:</b> off (BR_SECTOR_SIZE is 0)<br><br>"

	dat += "<table border='1' cellpadding='3' style='border-collapse: collapse; width: 100%'>"
	dat += "<tr><th>Crew</th><th>Alive</th><th>Location</th><th>Actions</th></tr>"
	for(var/datum/br_team/team as anything in teams)
		var/list/crew = list()
		if(team.is_bot)
			crew += "NPC bots"
		else
			for(var/datum/mind/member as anything in team.members)
				crew += "[member.key][team.is_member_alive(member) ? "" : " (out)"]"
			for(var/ckey in team.pending_ckeys)
				crew += "[ckey] (lobby)"
		var/status = team.eliminated ? "<font color='red'>eliminated</font>" : "[team.count_alive()]"
		var/location = team.describe_location()
		if(team.in_storm)
			location += " <font color='red'>(in storm)</font>"
		var/list/actions = list()
		if(!QDELETED(team.ship))
			actions += admin_link("Jump", "jump", team)
		if(!round_over)
			if(!team.eliminated)
				actions += admin_link("Eliminate", "eliminate", team)
			actions += admin_link("Declare winner", "winner", team)
		dat += "<tr><td><b>[team.name]</b> ([team.template.short_name])<br><small>[jointext(crew, ", ")]</small></td><td>[status]</td><td>[location]</td><td>[jointext(actions, " ")]</td></tr>"
	dat += "</table><br>"
	if(!round_over)
		dat += admin_link("End round as a draw", "draw")

	var/datum/browser/popup = new(user, "br_admin_panel", "Battle Royale Panel", 720, 620)
	popup.set_content(dat.Join())
	popup.open()

/datum/game_mode/battle_royale/Topic(href, list/href_list)
	. = ..()
	var/action = href_list["br_action"]
	if(!action || !check_rights(R_ADMIN))
		return
	var/datum/br_team/team = locate(href_list["br_team"]) in teams
	var/done
	switch(action)
		if("sweep")
			sensor_sweep()
			done = "forced a sensor sweep"
		if("sweep_delay")
			next_sweep_at += 5 MINUTES
			sweep_warned = FALSE
			done = "delayed the next sensor sweep by 5 minutes"
		if("limit_delay")
			if(time_limit_at())
				time_limit_bonus += 10 MINUTES
				done = "extended the time limit by 10 minutes"
		if("zone_announce")
			if(zone_system && !next_zone_bounds && !zone_closing && !zone_closed())
				next_zone_shrink_at = world.time + CONFIG_GET(number/br_zone_warning) MINUTES
				plan_next_zone()
				done = "announced the next zone early"
		if("zone_move")
			if(zone_system && !zone_closing && !zone_closed())
				if(!next_zone_bounds)
					plan_next_zone()
				start_closing()
				done = "started the storm closing in"
		if("zone_now")
			if(zone_system && !zone_closed())
				if(!next_zone_bounds)
					plan_next_zone()
				if(!zone_closing)
					zone_stage++
					zone_closing_started_at = world.time // the next stage is timed from now
				finish_closing()
				done = "closed the storm in at once"
		if("zone_delay")
			if(zone_system)
				next_zone_shrink_at += 5 MINUTES
				if(zone_closing)
					next_zone_step_at += 5 MINUTES
				if(next_zone_bounds)
					priority_announce("The storm has slowed: it [zone_closing ? "holds still for 5 minutes" : "starts closing in in [br_countdown(next_zone_shrink_at)]"].", "Storm", 'sound/misc/notice1.ogg', sender_override = "Sector Sensor Network")
				done = "delayed the zone by 5 minutes"
		if("zone_pause")
			if(zone_system)
				if(zone_paused_at)
					next_zone_shrink_at += world.time - zone_paused_at
					if(zone_closing)
						next_zone_step_at += world.time - zone_paused_at
					zone_paused_at = null
					done = "resumed the zone timer"
				else
					zone_paused_at = world.time
					done = "paused the zone timer"
		if("storm_toggle")
			storm_enabled = !storm_enabled
			done = "[storm_enabled ? "enabled" : "disabled"] storm damage (the zone storm and the planet timer storm)"
		if("jump")
			if(team && !QDELETED(team.ship))
				var/turf/target = get_turf(team.ship.shuttle_port)
				if(target)
					usr.client.jumptoturf(target)
		if("eliminate")
			if(team && !team.eliminated && !round_over && tgui_alert(usr, "Eliminate [team.name]?", "Battle Royale", list("Eliminate", "Cancel")) == "Eliminate")
				eliminate(team)
				done = "eliminated [team.name]"
		if("winner")
			if(team && !round_over && tgui_alert(usr, "End the round with [team.name] as the winner?", "Battle Royale", list("End round", "Cancel")) == "End round")
				finish(team, "Declared the winner by the admins.")
				done = "declared [team.name] the winner"
		if("draw")
			if(!round_over && tgui_alert(usr, "End the round as a draw?", "Battle Royale", list("End round", "Cancel")) == "End round")
				finish(null, "The admins ended the round in a draw.")
				done = "ended the round in a draw"
	if(done)
		message_admins("[key_name_admin(usr)] [done] (battle royale).")
		log_admin("[key_name(usr)] [done] (battle royale).")
	show_admin_panel(usr)
