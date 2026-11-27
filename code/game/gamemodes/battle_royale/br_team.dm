/**
 * One Battle Royale team: a ship and the players assigned to it.
 *
 * Membership is tracked by ckey, so a player keeps their team through disconnects and body changes.
 */
/datum/br_team
	/// Display name, the ship's name once it exists.
	var/name = "Unnamed crew"
	/// Template the ship is spawned from.
	var/datum/map_template/shuttle/template
	/// The team's ship. Null before it spawns, or after it has been deleted.
	var/datum/overmap/ship/controlled/ship
	/// Star system the ship is spawned in.
	var/datum/overmap_star_system/spawn_system
	/// Overmap coordinates the ship is spawned at: list("x" = x, "y" = y).
	var/list/spawn_position
	/// ckeys assigned to the team at roundstart who have not spawned yet.
	var/list/pending_ckeys = list()
	/// ckeys of every player who has spawned as part of the team.
	var/list/member_ckeys = list()
	/// Minds of every player who has spawned as part of the team.
	var/list/datum/mind/members = list()
	/// TRUE once the ship has spawned and roundstart players have been placed on it.
	var/deployed = FALSE
	/// TRUE once the team is out of the round.
	var/eliminated = FALSE
	/// world.time of elimination.
	var/eliminated_at
	/// Order of elimination: 1 is the first team out.
	var/elimination_place
	/// TRUE once the trade kit has been handed out, to the first member who spawned.
	var/trade_kit_given = FALSE
	/// TRUE for a crew of NPCs rather than players.
	var/is_bot = FALSE
	/// Faction the crew's NPCs share, so they only fight outsiders.
	var/bot_faction
	/// Weakrefs to the crew's NPCs.
	var/list/datum/weakref/bot_refs = list()
	/// Weakref to the crew's trade uplink. It outlives the crew, as loot.
	var/datum/weakref/trade_uplink_ref
	/// TRUE while the ship sits in the storm outside the safe zone, so the crew hears when that changes.
	var/in_storm = FALSE

/datum/br_team/New(datum/map_template/shuttle/_template)
	template = _template
	name = template.name

/datum/br_team/Destroy()
	ship = null
	members.Cut()
	return ..()

/// Adds a spawned player to the team.
/datum/br_team/proc/add_member(mob/living/body)
	if(!body?.mind)
		return
	members |= body.mind
	if(body.ckey)
		member_ckeys |= body.ckey
		pending_ckeys -= body.ckey

/// TRUE if the given mind still counts as a living member: alive, not a lone brain, and still controlled by its player (ghosting out forfeits).
/datum/br_team/proc/is_member_alive(datum/mind/member)
	var/mob/living/body = member?.current
	if(!istype(body) || QDELETED(body))
		return FALSE
	if(body.stat == DEAD || isbrain(body))
		return FALSE
	if(!body.ckey)
		return FALSE
	return TRUE

/// Number of living members.
/datum/br_team/proc/count_alive()
	. = 0
	if(is_bot)
		for(var/datum/weakref/bot_ref as anything in bot_refs)
			var/mob/living/bot = bot_ref.resolve()
			if(!QDELETED(bot) && bot.stat != DEAD)
				.++
		return
	for(var/datum/mind/member as anything in members)
		if(is_member_alive(member))
			.++

/// Number of players who have spawned, plus those still waiting to.
/datum/br_team/proc/count_assigned()
	return length(member_ckeys) + length(pending_ckeys)

/// The ship's overmap square as list(x, y), counting a docked ship as where it is docked. Null without a ship.
/datum/br_team/proc/get_position()
	if(QDELETED(ship))
		return null
	var/datum/overmap/place = ship
	while(place && !place.x && place.docked_to)
		place = place.docked_to
	if(!place?.x)
		return null
	return list(place.x, place.y)

/// Where the ship is, as a sentence for sensor sweeps.
/datum/br_team/proc/describe_location()
	if(QDELETED(ship))
		return "signal lost, ship destroyed"
	var/system_name = ship.current_overmap?.name || "unknown system"
	var/list/position = get_position()
	var/coords = position ? "([position[1]], [position[2]])" : "(unknown)"
	if(ship.docked_to)
		return "[system_name], docked at [ship.docked_to.name] [coords]"
	return "[system_name], sector [coords]"
