/*
 * Trade kit for battle royale, which has no outposts.
 *
 * Every crew's first member (the captain) starts with:
 * - a trade pad beacon, which deploys a trade pad: put resources on it and sell them, like an outpost bounty pad;
 * - a trade uplink, with the outpost communications console interface. It buys from the sector market
 *   with the ship's account, but only once it is linked to a trade pad (hit the pad with the uplink),
 *   and deliveries arrive on that pad.
 * The uplink also takes and turns in missions from the sector mission board (there are no outpost mission boards).
 * It outlives its crew: whoever loots it gets the dead crew's account and missions.
 */

/// The one market every trade uplink buys from.
GLOBAL_DATUM(trade_market, /datum/cargo_market/outpost)

/proc/get_trade_market()
	if(!GLOB.trade_market)
		GLOB.trade_market = new
		GLOB.trade_market.name = "sector trade network"
	return GLOB.trade_market

// ---------------------------------------------------------------- the box

/obj/item/storage/box/trade_kit
	name = "trade kit"
	desc = "Holds a trade pad beacon and a boarding telepad beacon. Deploy the trade pad somewhere safe: it is how your crew sells resources and receives purchases."

/obj/item/storage/box/trade_kit/PopulateContents()
	new /obj/item/trade_pad_beacon(src)
	new /obj/item/boarding_pad_beacon(src)

// ---------------------------------------------------------------- the beacon

/obj/item/trade_pad_beacon
	name = "trade pad beacon"
	desc = "Use it in hand to deploy a trade pad where you stand. A deployed pad can be packed up again with a wrench."
	icon = 'icons/obj/device.dmi'
	icon_state = "beacon"
	lefthand_file = 'icons/mob/inhands/misc/devices_lefthand.dmi'
	righthand_file = 'icons/mob/inhands/misc/devices_righthand.dmi'
	w_class = WEIGHT_CLASS_SMALL

/obj/item/trade_pad_beacon/attack_self(mob/user)
	var/turf/target = get_turf(user)
	if(!isopenturf(target) || isspaceturf(target) || target.is_blocked_turf(TRUE))
		to_chat(user, span_warning("You need clear floor to deploy the pad."))
		return
	if(locate(/obj/machinery/trade_pad) in target)
		to_chat(user, span_warning("There is already a trade pad here."))
		return
	user.visible_message(span_notice("[user] starts deploying [src]..."), span_notice("You start deploying [src]..."))
	if(!do_after(user, 5 SECONDS, target))
		return
	if(QDELETED(src) || (locate(/obj/machinery/trade_pad) in target))
		return
	new /obj/machinery/trade_pad(target)
	playsound(target, 'sound/machines/click.ogg', 50, TRUE)
	user.visible_message(span_notice("[user] deploys a trade pad."), span_notice("You deploy the trade pad."))
	qdel(src)

// ---------------------------------------------------------------- the pad

/obj/machinery/trade_pad
	name = "trade pad"
	desc = "A deployable bluespace pad wired into the sector trade network. Put goods on it to sell them; purchases from a linked trade uplink arrive here. Pack it up with a wrench."
	icon = 'icons/obj/telescience.dmi'
	icon_state = "lpad-idle"
	use_power = NO_POWER_USE
	idle_power_usage = 0
	density = FALSE
	anchored = TRUE
	max_integrity = 200
	interaction_flags_machine = INTERACT_MACHINE_UNPOWERED | INTERACT_MACHINE_ALLOW_SILICON
	/// export datum -> list of atoms on the pad it applies to
	var/list/cached_valid_exports = list()

/obj/machinery/trade_pad/Destroy()
	// Paid orders still on their way land where the pad stood, instead of vanishing with it.
	var/turf/spot = get_turf(src)
	for(var/datum/supply_order/order as anything in SScargo.queued_purchases)
		if(order.landing_zone == src)
			order.landing_zone = spot
	return ..()

/obj/machinery/trade_pad/examine(mob/user)
	. = ..()
	. += span_notice("Hit it with a trade uplink to link the uplink to this pad.")

/obj/machinery/trade_pad/wrench_act(mob/living/user, obj/item/tool)
	user.visible_message(span_notice("[user] starts packing up [src]..."), span_notice("You start packing up [src]..."))
	if(!tool.use_tool(src, user, 5 SECONDS, volume = 50))
		return TRUE
	new /obj/item/trade_pad_beacon(drop_location())
	qdel(src)
	return TRUE

/obj/machinery/trade_pad/attackby(obj/item/I, mob/living/user, params)
	if(istype(I, /obj/item/trade_uplink))
		var/obj/item/trade_uplink/uplink = I
		uplink.link_pad(src, user)
		return TRUE
	return ..()

/// Goods on the pad that could be sold.
/obj/machinery/trade_pad/proc/get_goods()
	. = list()
	for(var/atom/movable/thing in get_turf(src))
		if(thing == src || thing.anchored)
			continue
		. += thing

/obj/machinery/trade_pad/proc/cache_valid_exports()
	cached_valid_exports = list()
	var/list/goods = get_goods()
	for(var/datum/export/exp as anything in GLOB.outpost_exports)
		for(var/atom/thing as anything in goods)
			if(exp.applies_to(thing))
				LAZYADD(cached_valid_exports[exp], thing)

/obj/machinery/trade_pad/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "OutpostExport", name)
		ui.open()

/obj/machinery/trade_pad/ui_data(mob/user)
	var/list/data = list()
	cache_valid_exports()
	data["redeemExports"] = list()
	for(var/datum/export/exp as anything in cached_valid_exports)
		var/list/atoms_list = cached_valid_exports[exp]
		var/list/names = list()
		for(var/atom/thing as anything in atoms_list)
			names += thing.name
		data["redeemExports"] += list(list(
			"type" = exp.type,
			"name" = exp.unit_name,
			"desc" = exp.desc,
			"value" = exp.calc_total_payout(atoms_list),
			"exportAtoms" = names,
		))
	return data

/obj/machinery/trade_pad/ui_static_data(mob/user)
	var/list/data = list()
	data["allExports"] = list()
	for(var/datum/export/exp as anything in GLOB.outpost_exports)
		data["allExports"] += list(list(
			"type" = exp.type,
			"name" = exp.unit_name,
			"value" = exp.get_payout_text(),
			"desc" = exp.desc,
			"exportAtoms" = list(),
		))
	return data

/obj/machinery/trade_pad/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	switch(action)
		if("recalc")
			update_static_data(usr, ui)
		if("redeem")
			cache_valid_exports()
			var/datum/export/exp = locate(text2path(params["redeem_type"])) in cached_valid_exports
			if(!exp)
				return
			sell(exp)
			update_static_data(usr, ui)
			return TRUE

/// Sells everything on the pad that the export applies to and pays out in cash on the pad.
/obj/machinery/trade_pad/proc/sell(datum/export/exp)
	var/total_payout = 0
	for(var/atom/movable/thing as anything in cached_valid_exports[exp])
		if(QDELETED(thing) || get_turf(thing) != get_turf(src) || !exp.applies_to(thing))
			continue
		total_payout += exp.sell_object(thing, dry_run = FALSE)
		qdel(thing)
	cached_valid_exports -= exp
	if(total_payout <= 0)
		return
	do_sparks(5, FALSE, src)
	new /obj/item/spacecash/bundle(drop_location(), total_payout)
	playsound(src, pick('sound/machines/coindrop.ogg', 'sound/machines/coindrop2.ogg'), 40, TRUE)

// ---------------------------------------------------------------- the uplink

/obj/item/trade_uplink
	name = "trade uplink"
	desc = "Orders supplies and takes contracts from the sector trade network, paid from and to your ship's account. Deliveries and mission equipment go to the trade pad it is linked to: hit a pad with it to link. Insert cash to top up the account."
	icon = 'icons/obj/blackmarket.dmi'
	icon_state = "uplink"
	w_class = WEIGHT_CLASS_SMALL
	/// Ship whose account pays for purchases.
	var/datum/overmap/ship/controlled/ship
	/// Pad deliveries arrive on.
	var/datum/weakref/pad_ref

/obj/item/trade_uplink/Initialize(mapload, datum/overmap/ship/controlled/_ship)
	. = ..()
	if(_ship)
		set_ship(_ship)

/obj/item/trade_uplink/Destroy()
	if(ship)
		UnregisterSignal(ship, COMSIG_QDELETING)
	ship = null
	pad_ref = null
	return ..()

/obj/item/trade_uplink/proc/set_ship(datum/overmap/ship/controlled/_ship)
	if(ship)
		UnregisterSignal(ship, COMSIG_QDELETING)
	ship = _ship
	name = "[initial(name)] ([ship.name])"
	RegisterSignal(ship, COMSIG_QDELETING, PROC_REF(on_ship_deleted))

/obj/item/trade_uplink/proc/on_ship_deleted()
	SIGNAL_HANDLER
	ship = null

/obj/item/trade_uplink/proc/get_pad()
	var/obj/machinery/trade_pad/pad = pad_ref?.resolve()
	if(QDELETED(pad))
		pad_ref = null
		return null
	return pad

/obj/item/trade_uplink/proc/link_pad(obj/machinery/trade_pad/pad, mob/user)
	pad_ref = WEAKREF(pad)
	playsound(src, 'sound/machines/twobeep.ogg', 50, TRUE)
	to_chat(user, span_notice("You link [src] to [pad]. Purchases will be delivered there."))
	SStgui.update_uis(src)

/obj/item/trade_uplink/examine(mob/user)
	. = ..()
	. += get_pad() ? span_notice("It is linked to a trade pad.") : span_warning("It is not linked to a trade pad: purchases are disabled.")

/obj/item/trade_uplink/attackby(obj/item/I, mob/living/user, params)
	var/value = I.get_item_credit_value()
	if(value && ship?.ship_account)
		ship.ship_account.adjust_money(value, CREDIT_LOG_DEPOSIT)
		to_chat(user, span_notice("You deposit [I]. The ship's account now holds [ship.ship_account.account_balance] cr."))
		qdel(I)
		return TRUE
	return ..()

/obj/item/trade_uplink/attack_self(mob/user)
	ui_interact(user)

/obj/item/trade_uplink/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "OutpostCommunications", name)
		ui.open()

/obj/item/trade_uplink/ui_static_data(mob/user)
	var/list/categories = list()
	var/list/all_packs = list()
	var/datum/faction/our_faction = ship?.source_template.faction
	for(var/datum/supply_pack/pack as anything in get_trade_market().supply_packs)
		if(!pack.available)
			continue
		var/same_faction = (pack.faction && our_faction) ? pack.faction.allowed_faction(our_faction) : FALSE
		if(pack.faction_locked && !same_faction)
			continue
		var/discounted = (same_faction && pack.faction_discount) ? pack.cost - (pack.cost * (pack.faction_discount * 0.01)) : null
		if(!categories[pack.category])
			categories[pack.category] = list("name" = pack.category, "packs" = list())
		categories[pack.category]["packs"] += list(REF(pack))
		all_packs[REF(pack)] = list(
			"name" = pack.name,
			"cost" = pack.cost,
			"discountedcost" = discounted,
			"discountpercent" = pack.faction_discount,
			"faction_locked" = pack.faction_locked,
			"ref" = REF(pack),
			"desc" = (pack.desc || pack.name) + (discounted ? "\n[-pack.faction_discount]% [pack.faction_discount > 0 ? "off" : "upcharge"] due to your faction affiliation.\nWas [pack.cost]" : ""),
			"no_bundle" = pack.no_bundle,
		)
	return list("categories" = categories, "all_packs" = all_packs)

/obj/item/trade_uplink/ui_data(mob/user)
	var/list/data = list()
	var/linked = !!get_pad()
	data["onShip"] = !!ship // shows the ship's current missions
	data["shipFaction"] = ship?.source_template.faction.name
	data["numMissions"] = ship ? LAZYLEN(ship.missions) : 0
	data["maxMissions"] = ship ? ship.max_missions : 0
	data["outpostDocked"] = TRUE // shows the cargo and mission board tabs; purchases are gated by "blockade" below
	data["points"] = ship?.ship_account ? ship.ship_account.account_balance : 0
	data["siliconUser"] = FALSE
	data["blockade"] = !linked || !ship
	if(!ship)
		data["message"] = "This uplink has no ship account."
	else if(!linked)
		data["message"] = "Not linked to a trade pad. Hit a trade pad with this uplink to enable purchases and accepting missions."
	else
		data["message"] = "Purchases and mission equipment will be delivered to your linked trade pad."
	data["shipMissions"] = list()
	data["outpostMissions"] = list()
	data["highPriorityAssigned"] = ship ? ship.check_for_high_priority_mission() : FALSE
	if(ship)
		for(var/datum/mission/mission as anything in ship.missions)
			data["shipMissions"] += list(mission.get_tgui_info())
	for(var/datum/mission/mission as anything in get_mission_board().missions)
		data["outpostMissions"] += list(mission.get_tgui_info())
	return data

/obj/item/trade_uplink/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	var/datum/bank_account/account = ship?.ship_account
	switch(action)
		if("withdrawCash")
			var/value = text2num(params["value"])
			if(!account || !value || value <= 0)
				return
			if(account.adjust_money(-value, CREDIT_LOG_WITHDRAW))
				var/obj/item/holochip/chip = new(drop_location(), value)
				usr.put_in_hands(chip)
				playsound(src, 'sound/machines/twobeep_high.ogg', 50, TRUE)
			return TRUE

		if("purchase")
			var/obj/machinery/trade_pad/pad = get_pad()
			var/list/cart = params["cart"]
			if(!pad || !account || !length(cart))
				return
			var/datum/cargo_market/market = get_trade_market()
			var/datum/faction/our_faction = ship.source_template.faction
			// Price the cart ourselves rather than trusting the client's total.
			var/list/packs = list()
			var/total = 0
			for(var/pack_ref in cart)
				var/datum/supply_pack/pack = locate(pack_ref) in market.supply_packs
				var/amount = text2num(cart[pack_ref])
				if(!pack || !pack.available || !amount || amount <= 0)
					return
				var/same_faction = (pack.faction && our_faction) ? pack.faction.allowed_faction(our_faction) : FALSE
				if(pack.faction_locked && !same_faction)
					return
				var/cost = (same_faction && pack.faction_discount) ? pack.cost - (pack.cost * (pack.faction_discount * 0.01)) : pack.cost
				for(var/i in 1 to min(amount, 50))
					packs += pack
					total += cost
			if(!account.adjust_money(-total, CREDIT_LOG_CARGO))
				to_chat(usr, span_warning("Insufficient funds!"))
				return
			playsound(src, 'sound/machines/twobeep_high.ogg', 50, TRUE)
			to_chat(usr, span_notice("Order placed. It will arrive on your trade pad."))
			market.make_order(usr, packs, pad, our_faction)
			return TRUE

		if("mission-act")
			var/datum/mission/mission = locate(params["ref"])
			if(istype(mission))
				return mission_action(mission, usr)

/// Takes a mission from the sector board, or turns in or gives up one of the ship's missions. Returns TRUE if something happened.
/obj/item/trade_uplink/proc/mission_action(datum/mission/mission, mob/user)
	if(!ship)
		return FALSE
	if(!mission.accepted)
		var/datum/mission_board/board = get_mission_board()
		if(!(mission in board.missions))
			return FALSE
		var/obj/machinery/trade_pad/pad = get_pad()
		if(!pad)
			to_chat(user, span_warning("Link [src] to a trade pad first: mission equipment is delivered there."))
			return FALSE
		if(LAZYLEN(ship.missions) >= ship.max_missions)
			return FALSE
		if(mission.high_priority && ship.check_for_high_priority_mission())
			to_chat(user, span_warning("Your ship already holds a priority contract or bounty."))
			return FALSE
		var/refusal = mission.accept_refusal(ship, user)
		if(refusal)
			to_chat(user, span_warning(refusal))
			return FALSE
		mission.accept(ship, get_turf(pad), pad)
		return TRUE
	if(mission.servant != ship)
		return FALSE
	if(mission.can_complete())
		mission.turn_in()
	else if(tgui_alert(user, "Give up on [mission]?", name, list("Yes", "No")) == "Yes")
		mission.give_up()
	return TRUE
