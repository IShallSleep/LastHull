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

	// The target is caught first, so it can't slip away while we close in. If the grapple fails, it gets its
	// speed and heading back, and is let go.
	var/old_speed_x = target.speed_x
	var/old_speed_y = target.speed_y
	var/old_heading = target.burn_direction
	target.adjust_speed(-target.speed_x, -target.speed_y)
	target.change_heading(BURN_NONE)
	var/target_result = target.Dock(space, force = TRUE)
	if(target.docked_to != space)
		target.adjust_speed(old_speed_x, old_speed_y)
		target.change_heading(old_heading)
		return "ERROR: Grapple failed: [target_result || "no room for [target] here"]."

	var/our_speed_x = speed_x
	var/our_speed_y = speed_y
	var/our_heading = burn_direction
	adjust_speed(-speed_x, -speed_y)
	change_heading(BURN_NONE)
	var/our_result = Dock(space)
	if(!docking && docked_to != space)
		target.Undock(force = TRUE)
		target.adjust_speed(old_speed_x, old_speed_y)
		target.change_heading(old_heading)
		adjust_speed(our_speed_x, our_speed_y)
		change_heading(our_heading)
		return "ERROR: Grapple failed: we could not close in on [target]: [our_result || "no room for us here"]."

	priority_announce("[name] has grappled your vessel and is closing in to board. Undock to break free.", "Grapple Alert", 'sound/misc/notice1.ogg', sender_override = target.name, zlevel = target.shuttle_port.virtual_z())
	log_shuttle("[src] [REF(src)] GRAPPLED [target] [REF(target)] into [space] [REF(space)]")
	return "Grapple successful: [target] is held in [space]. Closing in."
