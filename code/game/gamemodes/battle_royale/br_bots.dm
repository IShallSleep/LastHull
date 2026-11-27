/*
 * Bot crews: ships crewed by armed NPCs, added so a round has at least BR_FILL_CREWS crews.
 *
 * The NPCs guard their ship and fight anyone who is not their crew. They don't fly, mine or trade,
 * so their ship stays where it spawned and shows up on sensor sweeps like any other.
 * A bot crew is eliminated once all its NPCs are dead.
 */

/// NPC squads a bot crew can be. Each entry is the list of NPC types the squad cycles through, the first being its leader.
/// Space-capable types, so a breach during boarding doesn't kill them for you.
GLOBAL_LIST_INIT(br_bot_squads, list(
	list(
		/mob/living/basic/human/frontier/ranged/officer/internals,
		/mob/living/basic/human/frontier/ranged/trooper/space,
		/mob/living/basic/human/frontier/ranged/trooper/heavy/space,
		/mob/living/basic/human/frontier/ranged/mosin/space,
		/mob/living/basic/human/frontier/ranged/pounder/space,
	),
	list(
		/mob/living/basic/human/ramzi/melee/space/stormtrooper/commander,
		/mob/living/basic/human/ramzi/space/stormtrooper,
		/mob/living/basic/human/ramzi/space,
		/mob/living/basic/human/ramzi/melee/space/machete,
		/mob/living/basic/human/ramzi/melee/space/stormtrooper/sledge,
	),
	list(
		/mob/living/basic/human/warra/ranged/trooper/rifle/space,
		/mob/living/basic/human/warra/ranged/trooper/smg/space,
		/mob/living/basic/human/warra/ranged/trooper/shotgun/space,
		/mob/living/basic/human/warra/ranged/laser/space,
	),
))

/// Puts BR_BOT_CREW_SIZE NPCs from a random squad on the team's ship, spread over its open floor.
/datum/game_mode/battle_royale/proc/spawn_bot_crew(datum/br_team/team)
	team.ship.allow_shipkey = FALSE // boarders don't get a free key from the helm
	var/list/turfs = list()
	for(var/area/ship_area as anything in team.ship.shuttle_port.shuttle_areas)
		for(var/turf/open/floor in ship_area)
			if(isspaceturf(floor) || floor.is_blocked_turf(TRUE))
				continue
			turfs += floor
	if(!length(turfs))
		message_admins("Battle royale: no room for the bot crew on [team.name]; it will be eliminated.")
		return

	var/list/squad = pick(GLOB.br_bot_squads)
	var/crew_size = CONFIG_GET(number/br_bot_crew_size)
	turfs = shuffle(turfs)
	for(var/i in 1 to crew_size)
		var/mob_type = squad[(i - 1) % length(squad) + 1]
		var/turf/spot = turfs[(i - 1) % length(turfs) + 1]
		var/mob/living/bot = new mob_type(spot)
		bot.faction = list(team.bot_faction) // fights everyone else, bots of other crews included
		team.bot_refs += WEAKREF(bot)
	arm_bot_turrets(team)
	log_game("Battle royale: bot crew of [crew_size] spawned on [team.name].")

/// Turrets count NPCs as fauna and shoot any outside their faction, so a bot ship's turrets join the bots' faction
/// and shoot every outsider, players included.
/datum/game_mode/battle_royale/proc/arm_bot_turrets(datum/br_team/team)
	for(var/datum/weakref/turret_ref as anything in team.ship.shuttle_port.turret_list)
		var/obj/machinery/porta_turret/turret = turret_ref.resolve()
		if(QDELETED(turret))
			continue
		turret.faction = list(team.bot_faction)
		turret.turret_flags = TURRET_FLAG_SHOOT_ALLMOBS | TURRET_FLAG_SHOOT_NONFACTION
