/*
 * Grappling: ship-to-ship boarding for any pair of ships.
 *
 * A whole ship rarely fits another ship's docking ports, so normal docking between ships mostly fails.
 * Grappling instead pulls both ships into the same patch of empty space, side by side: the boarders cross over
 * in space suits or cut their way in. The grappled ship can undock from the empty space to break free.
 */

/datum/overmap/ship/controlled/handle_interaction_on_target(mob/living/user, datum/overmap/interactor, choice)
	if(choice != INTERACTION_OVERMAP_GRAPPLE)
		return ..()
	var/datum/overmap/ship/controlled/grappler = interactor
	if(!istype(grappler))
		return INTERACTION_OVERMAP_SELECTED
	var/result = grappler.grapple(src)
	if(result && user)
		to_chat(user, span_notice("[result]"))
	return INTERACTION_OVERMAP_SELECTED

/**
 * Pulls the target ship and this one into a shared patch of empty space at our position.
 * Returns a message for the helm.
 */
/datum/overmap/ship/controlled/proc/grapple(datum/overmap/ship/controlled/target)
	if(target == src)
		return "ERROR: Cannot grapple your own vessel."
	if(docked_to || docking)
		return "ERROR: Undock before grappling."
	if(target.docked_to || target.docking)
		return "ERROR: [target] is docked or docking, and cannot be grappled."
	if(!(target in get_nearby_overmap_objects()))
		return "ERROR: [target] is out of grappling range. Close to the same position first."

	var/datum/overmap/dynamic/empty/space = locate() in current_overmap.overmap_container[x][y]
	if(!space)
		space = new(list("x" = x, "y" = y), current_overmap)

	// The target is caught first, so it can't slip away while we close in.
	target.adjust_speed(-target.speed_x, -target.speed_y)
	target.change_heading(BURN_NONE)
	var/target_result = target.Dock(space, force = TRUE)
	if(target.docked_to != space)
		return "ERROR: Grapple failed: [target_result || "no room for [target] here"]."

	adjust_speed(-speed_x, -speed_y)
	change_heading(BURN_NONE)
	var/our_result = Dock(space)
	if(!docking && docked_to != space)
		return "ERROR: [target] is caught, but we could not close in: [our_result || "no room for us here"]."

	priority_announce("[name] has grappled your vessel and is closing in to board. Undock to break free.", "Grapple Alert", 'sound/misc/notice1.ogg', sender_override = target.name, zlevel = target.shuttle_port.virtual_z())
	log_shuttle("[src] [REF(src)] GRAPPLED [target] [REF(target)] into [space] [REF(space)]")
	return "Grapple successful: [target] is held in [space]. Closing in."
