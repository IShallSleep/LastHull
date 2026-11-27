/*
 * Phasic boarding telepad, after the CeladonSS13 boarding pad.
 *
 * Stand on it next to another ship (same overmap position, or docked to the same place), pick the ship and an area,
 * and after a short charge you are teleported aboard. One person at a time, with a long recharge.
 * It only works on a ship, and it is deployed from a beacon in the captain's kit.
 */

/obj/effect/temp_visual/boarding_alert
	name = "phasing energy"
	icon = 'icons/obj/machines/boarding_pad.dmi'
	icon_state = "teleporting_alert"
	randomdir = FALSE
	duration = 55

/obj/effect/temp_visual/boarding_out
	name = "phasing person"
	icon = 'icons/obj/machines/boarding_pad.dmi'
	icon_state = "teleporting_out"
	randomdir = FALSE
	duration = 8

/obj/effect/temp_visual/boarding_in
	name = "phasing person"
	icon = 'icons/obj/machines/boarding_pad.dmi'
	icon_state = "teleporting_in"
	randomdir = FALSE
	duration = 8

/obj/machinery/boarding_pad
	name = "phasic boarding telepad"
	desc = "Teleports one boarder onto a nearby ship. Bring your ship right up to the target, stand on the pad and activate it. Pack it up with a wrench."
	icon = 'icons/obj/machines/boarding_pad.dmi'
	icon_state = "boarding_pad_off"
	use_power = NO_POWER_USE
	idle_power_usage = 0
	anchored = TRUE
	density = FALSE
	max_integrity = 200
	interaction_flags_machine = INTERACT_MACHINE_UNPOWERED | INTERACT_MACHINE_ALLOW_SILICON
	/// How long the pad needs to recharge after a jump.
	var/recharge_time = 2 MINUTES
	/// How long the pad needs to recharge after an aborted jump.
	var/abort_recharge_time = 20 SECONDS
	/// When the pad can be used again.
	COOLDOWN_DECLARE(recharge)
	/// TRUE while someone is being teleported.
	var/busy = FALSE

/obj/machinery/boarding_pad/Initialize(mapload)
	. = ..()
	START_PROCESSING(SSmachines, src)

/obj/machinery/boarding_pad/Destroy()
	STOP_PROCESSING(SSmachines, src)
	return ..()

/obj/machinery/boarding_pad/process(seconds_per_tick)
	var/ready = COOLDOWN_FINISHED(src, recharge)
	var/wanted_state = ready ? "boarding_pad" : "boarding_pad_off"
	if(icon_state == wanted_state)
		return
	icon_state = wanted_state
	if(ready)
		playsound(src, 'sound/weapons/flash.ogg', 40, TRUE, frequency = 1.5)
		visible_message(span_notice("[src] is charged."))

/obj/machinery/boarding_pad/emp_act(severity)
	. = ..()
	COOLDOWN_START(src, recharge, rand(1 MINUTES, 2 MINUTES))

/obj/machinery/boarding_pad/examine(mob/user)
	. = ..()
	if(!COOLDOWN_FINISHED(src, recharge))
		. += span_notice("It is recharging: [DisplayTimeText(COOLDOWN_TIMELEFT(src, recharge))] left.")

/obj/machinery/boarding_pad/wrench_act(mob/living/user, obj/item/tool)
	if(busy)
		return TRUE
	user.visible_message(span_notice("[user] starts packing up [src]..."), span_notice("You start packing up [src]..."))
	if(!tool.use_tool(src, user, 5 SECONDS, volume = 50))
		return TRUE
	var/obj/item/boarding_pad_beacon/beacon = new(drop_location())
	beacon.recharge_left = COOLDOWN_TIMELEFT(src, recharge) // no skipping the recharge by packing it up
	qdel(src)
	return TRUE

/// The ship the pad is on, if any.
/obj/machinery/boarding_pad/proc/get_ship()
	var/obj/docking_port/mobile/port = SSshuttle.get_containing_shuttle(src)
	return port?.current_ship

/// Ships close enough to board: at our position, docked to the same place, or docked to us.
/obj/machinery/boarding_pad/proc/get_targets(datum/overmap/ship/controlled/our_ship)
	. = list()
	var/list/nearby = our_ship.get_nearby_overmap_objects(include_docked = TRUE, empty_if_src_docked = FALSE)
	if(our_ship.docked_to)
		nearby |= our_ship.docked_to
		nearby |= our_ship.docked_to.contents
	nearby |= our_ship.contents
	for(var/datum/overmap/ship/controlled/ship in nearby)
		if(ship != our_ship && ship.shuttle_port)
			. += ship

/obj/machinery/boarding_pad/attack_hand(mob/living/user)
	. = ..()
	if(.)
		return
	if(busy)
		return
	var/datum/overmap/ship/controlled/our_ship = get_ship()
	if(!our_ship)
		say("Error: the pad must be installed on a ship.")
		return
	if(!COOLDOWN_FINISHED(src, recharge))
		say("Recharging: [DisplayTimeText(COOLDOWN_TIMELEFT(src, recharge))] left.")
		return
	if(get_turf(user) != get_turf(src))
		to_chat(user, span_warning("Stand on [src] to activate it."))
		return

	var/list/targets = get_targets(our_ship)
	if(!length(targets))
		say("No ships in range. Bring your ship right up to the target.")
		return
	var/datum/overmap/ship/controlled/target_ship = tgui_input_list(user, "Which ship do you want to board?", "Boarding", targets)
	if(!target_ship || QDELETED(target_ship) || !(target_ship in get_targets(our_ship)))
		return
	var/area/target_area = tgui_input_list(user, "Where aboard [target_ship]?", "Boarding", target_ship.shuttle_port.shuttle_areas)
	if(!target_area)
		return

	var/list/spots = list()
	for(var/turf/open/floor in target_area)
		if(!floor.is_blocked_turf(TRUE))
			spots += floor
	if(!length(spots))
		say("No room to arrive in [target_area]. Pick another area.")
		return

	busy = TRUE
	var/turf/destination = pick(spots)
	balloon_alert(user, "charging, hold still...")
	playsound(src, 'sound/weapons/flash.ogg', 40, TRUE, frequency = 0.5)
	new /obj/effect/temp_visual/boarding_alert(destination)
	COOLDOWN_START(src, recharge, abort_recharge_time) // a feint still costs a little recharge
	if(!do_after(user, 5 SECONDS, src) || get_turf(user) != get_turf(src) || !(target_ship in get_targets(our_ship)))
		busy = FALSE
		return

	new /obj/effect/temp_visual/boarding_out(get_turf(src))
	new /obj/effect/temp_visual/boarding_in(destination)
	playsound(src, 'sound/machines/boarding_pad.ogg', 60, TRUE)
	playsound(destination, 'sound/machines/boarding_pad.ogg', 60, TRUE)
	user.forceMove(destination)
	log_game("[key_name(user)] boarded [target_ship] from [our_ship] with a boarding telepad.")
	COOLDOWN_START(src, recharge, recharge_time)
	busy = FALSE

/// Deploys a boarding telepad.
/obj/item/boarding_pad_beacon
	name = "boarding telepad beacon"
	desc = "Use it in hand aboard your ship to deploy a phasic boarding telepad where you stand."
	icon = 'icons/obj/device.dmi'
	icon_state = "beacon"
	lefthand_file = 'icons/mob/inhands/misc/devices_lefthand.dmi'
	righthand_file = 'icons/mob/inhands/misc/devices_righthand.dmi'
	w_class = WEIGHT_CLASS_SMALL
	color = "#ff9a9a"
	/// Recharge carried over from the pad this was packed from.
	var/recharge_left = 0

/obj/item/boarding_pad_beacon/attack_self(mob/user)
	var/turf/target = get_turf(user)
	if(!isopenturf(target) || isspaceturf(target) || target.is_blocked_turf(TRUE))
		to_chat(user, span_warning("You need clear floor to deploy the pad."))
		return
	if(!SSshuttle.get_containing_shuttle(user))
		to_chat(user, span_warning("The pad only works aboard a ship."))
		return
	if(locate(/obj/machinery/boarding_pad) in target)
		to_chat(user, span_warning("There is already a boarding telepad here."))
		return
	user.visible_message(span_notice("[user] starts deploying [src]..."), span_notice("You start deploying [src]..."))
	if(!do_after(user, 5 SECONDS, target))
		return
	if(QDELETED(src) || (locate(/obj/machinery/boarding_pad) in target))
		return
	var/obj/machinery/boarding_pad/pad = new(target)
	if(recharge_left)
		COOLDOWN_START(pad, recharge, recharge_left)
	playsound(target, 'sound/machines/click.ogg', 50, TRUE)
	qdel(src)
