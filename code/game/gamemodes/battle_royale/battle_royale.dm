/**
 * BATTLE ROYALE
 *
 * The only game mode. Ready players are split evenly into crews, every crew gets a different ship
 * from the configured pool, and the ships start far apart in the wilderness sectors with the same budget.
 * Crews research, mine, salvage and land on planets as usual, but only one crew can win:
 * the last one with a living member.
 *
 * Pressure against hiding: after a grace period, sensor sweeps announce every surviving ship's position,
 * more often as the round goes on. An optional time limit ends the round in favour of the largest surviving crew.
 */
/datum/game_mode/battle_royale
	name = "battle royale"
	config_tag = "battle_royale"
	report_type = "battle_royale"
	votable = FALSE
	required_players = 2
	allow_persistence_save = FALSE

	announce_span = "danger"
	announce_text = "Every crew starts on its own ship with the same budget. Research, mine, explore and arm up: the last crew standing wins."

	title_icon = "shiptest"

	/// Every team in the round.
	var/list/datum/br_team/teams = list()
	/// ckey -> team, for everyone who was assigned to or joined a team.
	var/list/team_by_ckey = list()
	/// Set when the round is decided.
	var/round_over = FALSE
	/// The winning team, if any.
	var/datum/br_team/winner
	/// Why the round ended, for the report.
	var/end_reason
	/// How many teams have been eliminated so far.
	var/eliminated_count = 0
	/// world.time at which all ships were deployed.
	var/deployed_at
	/// world.time of the next sensor sweep.
	var/next_sweep_at
	/// Gap before the sweep after next.
	var/sweep_interval
	/// Number of sweeps so far.
	var/sweep_count = 0
	/// TRUE once the one-minute warning for the coming sweep has gone out.
	var/sweep_warned = FALSE
	/// What the last sweep found, one line per ship, and when.
	var/list/last_sweep_lines
	var/last_sweep_at
	/// Ships the last sweep found, for the sector map: list(list("name", "x", "y")). Cloaked ships are not found.
	var/list/last_sweep_ships = list()
	/// TRUE once the late join warning has been sent.
	var/latejoin_closed_announced = FALSE
	/// world.time of the last elimination check.
	var/last_check_at = 0

/datum/game_mode/battle_royale/announce()
	to_chat(world, "<b>The gamemode is: <span class='[announce_span]'>[name]</span>!</b>")
	to_chat(world, "<b>[announce_text]</b>")

/// Ship templates allowed by the config, as map file names without extension -> template.
/datum/game_mode/battle_royale/proc/get_ship_pool()
	. = list()
	var/list/wanted = CONFIG_GET(str_list/br_ship_pool)
	for(var/template_name in SSmapping.ship_purchase_list)
		var/datum/map_template/shuttle/template = SSmapping.ship_purchase_list[template_name]
		if(!template.enabled)
			continue
		var/file_id = splittext(template.file_name, "/")
		file_id = file_id[length(file_id)]
		file_id = replacetext(file_id, ".dmm", "")
		if(length(wanted) && !(file_id in wanted))
			continue
		.[file_id] = template

/datum/game_mode/battle_royale/proc/get_ready_players()
	. = list()
	for(var/mob/dead/new_player/player as anything in GLOB.new_player_list)
		if(player.client && player.ready == PLAYER_READY_TO_PLAY)
			. += player

/// How many player crews the ready players make, within the configured limits and the ship pool.
/datum/game_mode/battle_royale/proc/count_player_crews(players, pool)
	var/crews = clamp(round(players / CONFIG_GET(number/br_target_crew), 1), CONFIG_GET(number/br_min_ships), CONFIG_GET(number/br_max_ships))
	return min(crews, pool, players)

/// How many bot crews to add so the round has at least BR_FILL_CREWS crews.
/datum/game_mode/battle_royale/proc/count_bot_crews(player_crews, pool)
	var/wanted = max(0, min(CONFIG_GET(number/br_fill_crews), CONFIG_GET(number/br_max_ships)) - player_crews)
	return min(wanted, pool - player_crews)

/datum/game_mode/battle_royale/can_start()
#ifdef UNIT_TESTS
	return TRUE // unit tests run without players; pre_setup creates no teams
#endif
	var/min_ships = CONFIG_GET(number/br_min_ships)
	var/ready = length(get_ready_players())
	var/pool = length(get_ship_pool())
	if(GLOB.Debug2)
		message_admins(span_notice("DEBUG: battle royale starting without player number checks."))
		return pool > 0
	if(!ready)
		to_chat(world, span_boldwarning("Battle royale needs at least one ready player."))
		return FALSE
	var/player_crews = count_player_crews(ready, pool)
	var/total = player_crews + count_bot_crews(player_crews, pool)
	if(total < min_ships)
		to_chat(world, span_boldwarning("Battle royale needs at least [min_ships] crews, players and bots together, but can only make [total] ([ready] ready, [pool] ships in BR_SHIP_POOL)."))
		return FALSE
	return TRUE

/// Splits ready players into crews, adds bot crews up to BR_FILL_CREWS, and picks a ship for each. Ships are spawned later, in post_setup.
/datum/game_mode/battle_royale/pre_setup()
	var/list/players = shuffle(get_ready_players())
	var/list/pool = get_ship_pool()
	if(!length(players))
		return TRUE // nobody to play (unit tests, or an admin forcing the start): an empty round with no teams
	var/list/ckeys = list()
	for(var/mob/dead/new_player/player as anything in players)
		ckeys += player.ckey
	var/team_count = count_player_crews(length(players), length(pool))
	// Every lobby crew gets a ship of its own, if there are ships enough...
	team_count = max(team_count, min(count_lobby_crews(ckeys), CONFIG_GET(number/br_max_ships), length(pool)))
	// ...but there are never more player ships than groups to put on them, or a ship would start empty and a premade
	// would win unopposed. Bots fill the rest.
	team_count = min(team_count, count_lobby_units(ckeys))
	if(team_count < 1)
		setup_error = "no ships available"
		return FALSE
	var/bot_count = count_bot_crews(team_count, length(pool))

	var/list/templates = shuffle(pool.Copy())
	for(var/i in 1 to team_count)
		teams += new /datum/br_team(pool[templates[i]])
	for(var/i in 1 to bot_count)
		var/datum/br_team/bot_team = new /datum/br_team(pool[templates[team_count + i]])
		bot_team.is_bot = TRUE
		bot_team.bot_faction = "br_bot_crew_[i]"
		teams += bot_team

	// Lobby crews stay together; everyone else evens out the crew sizes.
	assign_crews(ckeys, team_count)

	choose_spawn_positions()
	return TRUE

/// Spreads the teams over the wilderness sectors, as far from each other as the sector allows.
/datum/game_mode/battle_royale/proc/choose_spawn_positions()
	var/list/systems = length(SSovermap.wild_sectors) ? SSovermap.wild_sectors.Copy() : SSovermap.tracked_star_systems.Copy()
	systems = shuffle(systems)
	var/list/taken_by_system = list()
	var/index = 0
	for(var/datum/br_team/team as anything in teams)
		var/datum/overmap_star_system/system = systems[index % length(systems) + 1]
		index++
		var/list/taken = taken_by_system[system] || list()
		var/list/best
		var/best_distance = -1
		for(var/attempt in 1 to 40)
			var/list/candidate = system.get_unused_overmap_square()
			if(!candidate)
				continue
			var/nearest = INFINITY
			for(var/list/other as anything in taken)
				nearest = min(nearest, max(abs(other["x"] - candidate["x"]), abs(other["y"] - candidate["y"])))
			if(nearest > best_distance)
				best_distance = nearest
				best = candidate
		if(!best)
			best = system.get_unused_overmap_square(force = TRUE)
		taken += list(best)
		taken_by_system[system] = taken
		team.spawn_system = system
		team.spawn_position = best

/datum/game_mode/battle_royale/post_setup(report)
	GLOB.ship_spawn_enabled = FALSE // no buying ships in this mode
	to_chat(world, span_boldannounce("[length(teams)] crews are taking the field. Ships are being prepared, please wait..."))

	var/funds = CONFIG_GET(number/br_starting_funds)
	for(var/datum/br_team/team as anything in teams)
		deploy_team(team, funds)
		CHECK_TICK

	get_mission_board() // the sector's missions, taken through trade uplinks
	deployed_at = world.time
	setup_zone()
	sweep_interval = CONFIG_GET(number/br_sweep_interval) MINUTES
	next_sweep_at = world.time + CONFIG_GET(number/br_grace_period) MINUTES
	announce_roster()
	announce_briefing()
	return ..(FALSE)

/// Spawns one team's ship and places its roundstart players on it.
/datum/game_mode/battle_royale/proc/deploy_team(datum/br_team/team, funds)
	UNTIL(!SSovermap.ship_spawning)
	SSovermap.ship_spawning = TRUE
	var/datum/overmap/ship/controlled/ship = new(team.spawn_position, team.spawn_system, team.template, TRUE)
	SSovermap.ship_spawning = FALSE

	if(QDELETED(ship) || !ship.shuttle_port)
		message_admins("Battle royale: failed to spawn [team.template.name]. Its crew will be eliminated.")
		log_game("Battle royale: failed to spawn [team.template.name].")
		team.deployed = TRUE
		return

	team.ship = ship
	team.name = ship.name
	ship.ship_account.account_balance = funds
	ship.join_mode = SHIP_JOIN_MODE_CLOSED
	team.deployed = TRUE

	if(team.is_bot)
		spawn_bot_crew(team)
		return

	for(var/ckey in team.pending_ckeys.Copy())
		var/mob/dead/new_player/player = find_player_mob(ckey)
		if(!istype(player) || !player.client)
			continue // they keep their place and can use Join Game when they're back
		INVOKE_ASYNC(src, PROC_REF(spawn_member), player, team)

/// Picks the job a new member gets: the first slot (the captain) for the first member, then the roomiest crew job.
/// Picks a job on the team's ship for the player: captain for the first member, then the crew job with the most
/// open slots. Jobs the player can't take (job bans, account age) are skipped, so nobody is locked out of the round.
/datum/game_mode/battle_royale/proc/pick_job(datum/br_team/team, mob/dead/new_player/player)
	var/datum/overmap/ship/controlled/ship = team.ship
	var/list/slots = ship.job_slots
	if(!length(slots))
		return null

	// Jobs in order of preference.
	var/list/datum/job/ordered = list()
	if(!length(team.members))
		ordered += slots[1]
	var/list/datum/job/crew_jobs = list()
	for(var/datum/job/job as anything in slots)
		if(!job.officer)
			crew_jobs += job
	// Most open slots first.
	var/list/datum/job/by_slots = list()
	while(length(crew_jobs))
		var/datum/job/most = crew_jobs[1]
		for(var/datum/job/job as anything in crew_jobs)
			if(slots[job] > slots[most])
				most = job
		by_slots += most
		crew_jobs -= most
	crew_jobs = by_slots
	ordered |= crew_jobs
	for(var/datum/job/job as anything in slots)
		ordered |= job

	for(var/datum/job/job as anything in ordered)
		if(slots[job] > 0 && can_take_job(player, job, ship))
			return job

	// Ship is full: open one more slot in a crew job the player can take, so nobody is left behind.
	for(var/datum/job/job as anything in (crew_jobs.Copy() + ordered))
		slots[job]++
		if(can_take_job(player, job, ship))
			return job
		slots[job]--
	return null

/// TRUE if the player may spawn as this job on the ship. Without a player (tests) every job is fine.
/datum/game_mode/battle_royale/proc/can_take_job(mob/dead/new_player/player, datum/job/job, datum/overmap/ship/controlled/ship)
	if(!player)
		return TRUE
	return player.IsJobUnavailable(job, ship, FALSE) == JOB_AVAILABLE

/// Spawns a lobby player as a member of the team.
/datum/game_mode/battle_royale/proc/spawn_member(mob/dead/new_player/player, datum/br_team/team)
	if(QDELETED(player) || !player.client || team.eliminated || QDELETED(team.ship))
		return FALSE
	var/datum/job/job = pick_job(team, player)
	if(!job)
		to_chat(player, span_danger("There is no job on your ship you can take (job bans or account age). Please contact an admin."))
		return FALSE
	var/ckey = player.ckey
	if(!player.AttemptLateSpawn(job, team.ship, FALSE))
		to_chat(player, span_danger("Could not spawn you on [team.name]. Fix the problem (for example a duplicate character name) and press Join Game to try again."))
		player.new_player_panel()
		return FALSE
	var/mob/living/body = find_player_mob(ckey)
	if(!istype(body))
		stack_trace("Battle royale: [ckey] spawned on [team.name] but their mob could not be found.")
	else
		team.add_member(body)
		to_chat(body, span_boldannounce("You are part of the crew of [team.name]. Only one crew will survive this round: yours must be it."))
		if(!team.trade_kit_given)
			give_trade_kit(body, team)
		if(briefing) // late joiners get the briefing the roundstart crews saw
			briefing.ui_interact(body)
	return TRUE

/// The mob a connected player controls. get_mob_by_ckey() searches points of interest, which a freshly spawned mob isn't yet.
/datum/game_mode/battle_royale/proc/find_player_mob(ckey)
	for(var/mob/player_mob as anything in GLOB.player_list)
		if(player_mob.ckey == ckey)
			return player_mob

/// Gives the crew's trade kit and trade uplink to a member. There are no outposts: this is how the crew trades.
/datum/game_mode/battle_royale/proc/give_trade_kit(mob/living/body, datum/br_team/team)
	team.trade_kit_given = TRUE
	var/obj/item/trade_uplink/uplink = new(body.drop_location(), team.ship)
	team.trade_uplink_ref = WEAKREF(uplink)
	var/obj/item/storage/box/trade_kit/kit = new(body.drop_location())
	for(var/obj/item/thing as anything in list(uplink, kit))
		if(!body.equip_to_slot_if_possible(thing, ITEM_SLOT_BACKPACK, disable_warning = TRUE))
			body.put_in_hands(thing)
	to_chat(body, span_notice("You carry your crew's trade kit and trade uplink. There are no outposts: deploy the trade pad from the kit to sell resources, and link the uplink to the pad to buy supplies and take missions. Guard the uplink: it spends your ship's money, and anyone can loot it from your corpse."))

/// Handles Join Game for every dead mob. Returns TRUE when the mode took care of it.
/datum/game_mode/battle_royale/handle_latejoin(mob/dead/user)
	var/ckey = user.ckey
	var/datum/br_team/team = team_by_ckey[ckey]

	if(team && (ckey in team.member_ckeys))
		to_chat(user, span_warning("You have already played this round. Battle royale has no respawns: observe until the round ends."))
		return TRUE
	if(team && !team.deployed)
		to_chat(user, span_notice("Your ship is still being prepared. You will be placed on it shortly."))
		return TRUE

	if(!team)
		if(!deployed_at)
			to_chat(user, span_notice("The ships are still being prepared. Try again in a moment."))
			return TRUE
		if(!latejoin_open())
			to_chat(user, span_warning("Late joining has closed for this round. You can observe until the next one."))
			return TRUE
		team = pick_latejoin_team(ckey)
		if(!team)
			to_chat(user, span_warning("No crew is left to join."))
			return TRUE

	if(team.eliminated || QDELETED(team.ship))
		to_chat(user, span_warning("Your crew has been eliminated."))
		return TRUE

	var/mob/dead/new_player/player = isnewplayer(user) ? user : user.return_to_lobby()
	if(!istype(player))
		return TRUE
	team_by_ckey[ckey] = team
	team.pending_ckeys |= ckey
	spawn_member(player, team)
	return TRUE

/// Whether players assigned to a team but not yet spawned still keep it alive: during the late join window, and for two minutes after deployment so roundstart spawns can finish.
/datum/game_mode/battle_royale/proc/pending_protected()
	return deployed_at && world.time < deployed_at + max(CONFIG_GET(number/br_latejoin_window) MINUTES, 2 MINUTES)

/// Roundstart players wait in the lobby while the ships load; tell them they will be placed automatically.
/datum/game_mode/battle_royale/lobby_waiting_text(mob/dead/new_player/player)
	var/datum/br_team/team = team_by_ckey[player.ckey]
	if(!team || !(player.ckey in team.pending_ckeys) || team.eliminated)
		return null
	if(!team.deployed)
		return "Your ship is being prepared.<br>You will be placed on it automatically, please wait."
	return null

/// Players who have spawned on a crew cannot come back as ghost roles: that would be a respawn, and could help their old crew.
/datum/game_mode/battle_royale/allow_ghost_role(mob/user, silent = FALSE)
	var/datum/br_team/team = team_by_ckey[user?.ckey]
	if(!team || !(user.ckey in team.member_ckeys) || round_over)
		return TRUE
	if(!silent)
		to_chat(user, span_warning("You already played this round. Battle royale has no respawns, ghost roles included."))
	return FALSE

/datum/game_mode/battle_royale/proc/latejoin_open()
	return !round_over && deployed_at && world.time < deployed_at + CONFIG_GET(number/br_latejoin_window) MINUTES

/// The surviving team with the fewest living plus pending members, so late joiners even out the crews.
/datum/game_mode/battle_royale/proc/get_smallest_team()
	var/datum/br_team/smallest
	var/smallest_size
	for(var/datum/br_team/team as anything in teams)
		if(team.eliminated || team.is_bot || QDELETED(team.ship))
			continue
		var/size = team_size(team)
		if(!smallest || size < smallest_size)
			smallest = team
			smallest_size = size
	return smallest

/// Living members plus players still waiting to spawn.
/datum/game_mode/battle_royale/proc/team_size(datum/br_team/team)
	return team.count_alive() + length(team.pending_ckeys)

/// The team a late joiner goes to. A member of a lobby crew joins the crew's ship, but only while that doesn't make
/// it the biggest: staying unready at roundstart and joining later can't stack a ship. The first of a crew to arrive
/// picks the ship the rest of the crew follows.
/datum/game_mode/battle_royale/proc/pick_latejoin_team(ckey)
	var/datum/br_team/smallest = get_smallest_team()
	var/datum/br_lobby_crew/lobby_crew = br_lobby_crew_of(ckey)
	if(!lobby_crew)
		return smallest
	var/datum/br_team/crew_team = lobby_crew.team
	if(crew_team && (crew_team.eliminated || crew_team.is_bot || QDELETED(crew_team.ship)))
		crew_team = null
	if(!crew_team)
		lobby_crew.team = smallest
		return smallest
	if(smallest && team_size(crew_team) > team_size(smallest))
		return smallest
	return crew_team

/datum/game_mode/battle_royale/process(seconds_per_tick)
	if(!gamemode_ready || round_over)
		return
	if(world.time < last_check_at + 5 SECONDS)
		return
	last_check_at = world.time

	if(!latejoin_closed_announced && deployed_at && !latejoin_open())
		latejoin_closed_announced = TRUE
		if(CONFIG_GET(number/br_latejoin_window) > 0)
			to_chat(world, span_boldannounce("Late joining is now closed. The crews are final."))

	check_eliminations()
	if(round_over)
		return

	process_zone()
	process_planet_stays()
	process_planet_weather()

	if(!sweep_warned && world.time >= next_sweep_at - 1 MINUTES)
		sweep_warned = TRUE
		to_chat(world, span_boldannounce("Sensor sweep in 1 minute: the position of every surviving ship will be broadcast."))
	if(world.time >= next_sweep_at)
		sensor_sweep()

	var/limit_at = time_limit_at()
	if(limit_at && world.time >= limit_at)
		end_by_time_limit()

/// Eliminates every team with no living members, then checks for a winner.
/datum/game_mode/battle_royale/proc/check_eliminations()
	if(!length(teams))
		return
	var/list/datum/br_team/alive = list()
	for(var/datum/br_team/team as anything in teams)
		if(team.eliminated)
			continue
		// Players still in the lobby with a place on the team keep it alive during the late join window.
		if(team.count_alive() || (length(team.pending_ckeys) && pending_protected() && !QDELETED(team.ship)))
			alive += team
			continue
		eliminate(team)

	// Bot crews can't leave their ships, so once every player crew is out the round can't go anywhere.
	var/had_players = FALSE
	var/players_alive = FALSE
	for(var/datum/br_team/team as anything in teams)
		if(team.is_bot)
			continue
		had_players = TRUE
		if(team in alive)
			players_alive = TRUE
	if(had_players && !players_alive)
		var/datum/br_team/last_bot = length(alive) == 1 ? alive[1] : null
		finish(last_bot, "Every player crew was eliminated.")
		return

	if(length(teams) < 2)
		if(!length(alive))
			finish(null, "Every crew was lost.")
		return
	if(length(alive) == 1)
		var/datum/br_team/last_crew = alive[1]
		if(!last_crew.count_alive())
			return // only players still waiting to spawn: no winner until one of them is in the game
		finish(last_crew, "Last crew standing.")
	else if(!length(alive))
		finish(null, "The last crews destroyed each other.")

/datum/game_mode/battle_royale/proc/eliminate(datum/br_team/team)
	team.eliminated = TRUE
	team.eliminated_at = world.time
	team.elimination_place = ++eliminated_count
	team.pending_ckeys.Cut()
	var/remaining = 0
	for(var/datum/br_team/other as anything in teams)
		if(!other.eliminated)
			remaining++
	priority_announce("The crew of [team.name] has been eliminated. Crews remaining: [remaining].", "Crew Eliminated", 'sound/misc/notice1.ogg', sender_override = "Battle Royale")
	log_game("Battle royale: [team.name] eliminated, [remaining] remaining.")
	settle_bounty(team)

/// Announces the position of every surviving ship, then schedules the next sweep sooner than the last.
/datum/game_mode/battle_royale/proc/sensor_sweep()
	sweep_count++
	post_bounty()
	var/list/lines = list()
	last_sweep_ships = list()
	for(var/datum/br_team/team as anything in teams)
		if(team.eliminated)
			continue
		if(!QDELETED(team.ship) && HAS_TRAIT(team.ship, TRAIT_CLOAKED))
			lines += "<b>[team.name]</b>: no signal (cloaked)"
			continue
		lines += "<b>[team.name]</b>: [team.describe_location()]"
		var/list/position = team.get_position()
		if(position && team.ship.current_overmap == zone_system)
			last_sweep_ships += list(list("name" = team.name, "x" = position[1], "y" = position[2], "bounty" = !!bounty_on(team)))
	last_sweep_lines = list()
	for(var/line in lines)
		last_sweep_lines += replacetext(replacetext(line, "<b>", ""), "</b>", "")
	last_sweep_at = world.time
	priority_announce("Long-range sensor sweep #[sweep_count] complete. The position of every surviving uncloaked ship has been broadcast. They stay in the Status tab until the next sweep, and on the Sector Map for [CONFIG_GET(number/br_map_ship_time)] minute\s.", "Sensor Sweep", 'sound/ai/attention.ogg', sender_override = "Sector Sensor Network")
	to_chat(world, span_boldannounce("Sensor sweep #[sweep_count]:<br>[jointext(lines, "<br>")]"))

	sweep_warned = FALSE
	next_sweep_at = world.time + sweep_interval
	sweep_interval = max(sweep_interval - CONFIG_GET(number/br_sweep_interval_step) MINUTES, CONFIG_GET(number/br_sweep_interval_min) MINUTES)

/// Time is up: the crew with the most living members wins, a tie is a draw.
/datum/game_mode/battle_royale/proc/end_by_time_limit()
	var/datum/br_team/best
	var/best_alive = 0
	var/tied = FALSE
	for(var/datum/br_team/team as anything in teams)
		if(team.eliminated)
			continue
		var/alive = team.count_alive()
		if(alive > best_alive)
			best = team
			best_alive = alive
			tied = FALSE
		else if(alive == best_alive)
			tied = TRUE
	if(tied || !best)
		finish(null, "Time ran out with no crew ahead.")
	else
		finish(best, "Time ran out; this crew had the most survivors ([best_alive]).")

/datum/game_mode/battle_royale/proc/finish(datum/br_team/_winner, reason)
	if(round_over)
		return
	round_over = TRUE
	winner = _winner
	end_reason = reason
	if(winner)
		priority_announce("[winner.name] is the last crew standing. [reason]", "Victory", 'sound/misc/notice2.ogg', sender_override = "Battle Royale")
	else
		priority_announce("No crew won this round. [reason]", "Draw", 'sound/misc/notice2.ogg', sender_override = "Battle Royale")
	log_game("Battle royale over: [winner ? winner.name : "draw"]. [reason]")

/// Places a living player on a team after the fact, for admins.
/datum/game_mode/battle_royale/proc/admin_add_to_team(mob/living/body, datum/br_team/team)
	if(!body?.ckey)
		return
	var/datum/br_team/old_team = team_by_ckey[body.ckey]
	if(old_team && old_team != team)
		old_team.members -= body.mind
		old_team.member_ckeys -= body.ckey
	team_by_ckey[body.ckey] = team
	team.add_member(body)

/datum/game_mode/battle_royale/proc/announce_roster()
	var/list/lines = list()
	for(var/datum/br_team/team as anything in teams)
		if(QDELETED(team.ship))
			continue
		var/crew_text = team.is_bot ? "[length(team.bot_refs)] NPC crew (bots)" : "[length(team.member_ckeys) + length(team.pending_ckeys)] crew"
		lines += "<b>[team.name]</b> ([team.template.short_name], [team.template.faction.name]): [crew_text]"
	to_chat(world, span_boldannounce("The crews:"))
	to_chat(world, span_notice(jointext(lines, "<br>")))

/datum/game_mode/battle_royale/check_finished(force_ending)
	if(!SSticker.setup_done || !gamemode_ready)
		return FALSE
	if(SSshuttle.jump_mode == BS_JUMP_COMPLETED) // admins can still end the round with a bluespace jump
		return TRUE
	return round_over

/datum/game_mode/battle_royale/send_intercept(report = 0)
	return

/datum/game_mode/battle_royale/generate_report()
	return "Every crew in the sector is hostile. Only one ship will leave."

/datum/game_mode/battle_royale/set_round_result()
	SSticker.mode_result = winner ? "win - [winner.name]" : "draw"

/datum/game_mode/battle_royale/special_report()
	var/list/parts = list()
	parts += "<div class='panel stationborder'>"
	if(winner)
		parts += "<span class='greentext big'>[winner.name] wins!</span><br>[end_reason]<br>"
	else if(round_over)
		parts += "<span class='redtext big'>Draw.</span><br>[end_reason]<br>"
	else
		parts += "<span class='big'>The round ended before a crew won.</span><br>"

	// Winner first, then by how long each crew lasted.
	var/list/datum/br_team/ordered = list()
	if(winner)
		ordered += winner
	var/list/datum/br_team/rest = teams - winner
	for(var/datum/br_team/team as anything in rest)
		if(!team.eliminated)
			ordered += team
	for(var/place in eliminated_count to 1 step -1)
		for(var/datum/br_team/team as anything in rest)
			if(team.elimination_place == place)
				ordered += team

	parts += "<ul>"
	var/place = 0
	for(var/datum/br_team/team as anything in ordered)
		place++
		var/status = team.eliminated ? "eliminated after [DisplayTimeText(team.eliminated_at - deployed_at)]" : "[team.count_alive()] alive"
		var/list/crew_names = list()
		for(var/datum/mind/member as anything in team.members)
			crew_names += "[member.name] ([member.key])"
		parts += "<li><b>#[place] [team.name]</b> ([team.template.short_name]): [status]<br>[team.is_bot ? "NPC crew (bots)" : (length(crew_names) ? jointext(crew_names, ", ") : "no crew")]</li>"
	parts += "</ul></div>"
	return parts.Join()
