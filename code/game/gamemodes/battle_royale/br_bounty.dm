/*
 * Bounty hunting: contracts on rival crews.
 *
 * At every sensor sweep the Sector Contract Exchange posts a bounty on a crew: the one with the most people alive
 * among those without an open bounty, up to BR_BOUNTY_MAX open at once. Bot crews can be targets too. Any other crew
 * can take the contract through its trade uplink; it pays BR_BOUNTY_REWARD plus BR_BOUNTY_PER_HEAD for every target
 * crew member alive when it was posted, once the target crew is out of the round, to whoever holds the contract then.
 * A dead crew's uplink still holds its contracts, so whoever loots it can turn them in.
 *
 * The board's cycling never drops a bounty, and a ship holds one bounty at a time. That limit is separate from
 * the one on high priority event missions, so the two don't block each other.
 */

/datum/mission/br_bounty
	name = "Bounty"
	weight = 0
	keep_on_board = TRUE
	val_mod_range = 0
	/// The crew the bounty is on.
	var/datum/br_team/target
	/// The mode that posted it.
	var/datum/game_mode/battle_royale/mode

/datum/mission/br_bounty/New(datum/mission_board/board, datum/br_team/_target, reward, datum/game_mode/battle_royale/_mode)
	target = _target
	mode = _mode
	author = "The Sector Contract Exchange"
	name = "Bounty: [target.name]"
	// A cloaked crew's position stays hidden: the bounty only says what a sensor sweep would.
	var/cloaked = !QDELETED(target.ship) && HAS_TRAIT(target.ship, TRAIT_CLOAKED)
	desc = "Wipe out the crew of [target.name][target.is_bot ? " (an NPC crew)" : ""]. Paid in full once every one of them is out of the round, to whichever crew holds this contract then. Last seen: [cloaked ? "no signal (cloaked)" : target.describe_location()]."
	. = ..(board)
	value = reward // set after the base constructor, which rounds values to 50

/datum/mission/br_bounty/Destroy()
	mode?.bounties -= src
	mode = null
	target = null
	return ..()

/datum/mission/br_bounty/accept_refusal(datum/overmap/ship/controlled/ship, mob/user)
	if(!target)
		return "The target of this bounty is gone."
	if(ship == target.ship || (user?.ckey && (user.ckey in target.member_ckeys)))
		return "You can't take a bounty on your own crew."
	for(var/datum/mission/br_bounty/held in ship.missions)
		return "Your ship already holds a bounty."
	return null

/datum/mission/br_bounty/can_complete()
	return !failed && target?.eliminated

/datum/mission/br_bounty/get_progress_string()
	if(!target)
		return "target lost"
	return target.eliminated ? "crew eliminated: turn it in" : "[target.count_alive()] of them alive"

/// Why this ship (and the player taking it) may not take the mission, or null if it may.
/datum/mission/proc/accept_refusal(datum/overmap/ship/controlled/ship, mob/user)
	return null

/datum/game_mode/battle_royale
	/// Bounties posted this round, open or taken.
	var/list/datum/mission/br_bounty/bounties = list()

/// The open or taken bounty on a crew, if any.
/datum/game_mode/battle_royale/proc/bounty_on(datum/br_team/team)
	for(var/datum/mission/br_bounty/bounty as anything in bounties)
		if(!QDELETED(bounty) && bounty.target == team)
			return bounty

/// Posts a bounty on the crew with the most people alive that has none yet. Called at every sensor sweep.
/datum/game_mode/battle_royale/proc/post_bounty()
	var/max_open = CONFIG_GET(number/br_bounty_max)
	if(!max_open)
		return
	var/open = 0
	for(var/datum/mission/br_bounty/bounty as anything in bounties.Copy())
		if(QDELETED(bounty))
			bounties -= bounty
			continue
		if(!bounty.target.eliminated)
			open++
	if(open >= max_open)
		return
	// The target is the crew with the most people alive that has no bounty yet and someone to hunt it.
	var/datum/br_team/target
	var/most_alive = 0
	for(var/datum/br_team/team as anything in shuffle(teams.Copy()))
		if(team.eliminated || QDELETED(team.ship) || bounty_on(team) || !has_bounty_hunter(team))
			continue
		var/alive = team.count_alive()
		if(alive > most_alive)
			target = team
			most_alive = alive
	if(!target)
		return
	var/reward = CONFIG_GET(number/br_bounty_reward) + CONFIG_GET(number/br_bounty_per_head) * most_alive
	var/datum/mission_board/board = get_mission_board()
	var/datum/mission/br_bounty/bounty = new(board, target, reward, src)
	if(QDELETED(bounty))
		return
	LAZYADD(board.missions, bounty)
	bounties += bounty
	priority_announce("A bounty of [bounty.value] credits is posted on [target.name] ([most_alive] crew alive). Any other crew can take the contract on its trade uplink; it pays once [target.name] is wiped out.", "Bounty Posted", 'sound/misc/notice1.ogg', sender_override = "Sector Contract Exchange")
	log_game("Battle royale: bounty of [bounty.value] posted on [target.name].")

/// TRUE if a player crew other than the target, with someone alive in the game, could hunt it. Bots never take
/// contracts, and a crew whose players are all still waiting to spawn can't either.
/datum/game_mode/battle_royale/proc/has_bounty_hunter(datum/br_team/target)
	for(var/datum/br_team/team as anything in teams)
		if(team != target && !team.is_bot && !team.eliminated && !QDELETED(team.ship) && team.count_alive())
			return TRUE
	return FALSE

/// A crew is out: its bounty can be turned in, or is withdrawn if nobody took it.
/datum/game_mode/battle_royale/proc/settle_bounty(datum/br_team/team)
	var/datum/mission/br_bounty/bounty = bounty_on(team)
	if(!bounty)
		return
	if(!bounty.accepted)
		bounties -= bounty
		qdel(bounty)
		return
	priority_announce("The crew of [team.name] is out. [bounty.servant ? bounty.servant.name : "The holder"] can turn in the bounty for [bounty.value] credits.", "Bounty Fulfilled", 'sound/misc/notice2.ogg', sender_override = "Sector Contract Exchange")

/// Status tab lines about open bounties.
/datum/game_mode/battle_royale/proc/bounty_status_lines()
	. = list()
	for(var/datum/mission/br_bounty/bounty as anything in bounties)
		if(QDELETED(bounty) || bounty.target.eliminated)
			continue
		. += "Bounty: [bounty.target.name], [bounty.value] cr, [bounty.accepted ? "taken by [bounty.servant?.name]" : "open"]"
