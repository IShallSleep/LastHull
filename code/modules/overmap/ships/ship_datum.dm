/**
 * # Overmap ships
 *
 * Basically, any overmap object that is capable of moving by itself. //wouldnt it make more sense for this to be named /datum/overmap/movable
 *
 * Movement is free-flowing, after the CeladonSS13 overmap: a ship has a bow heading it can turn, thrusts relative to it,
 * keeps its momentum and glides smoothly between grid squares (SSovermap_physics moves it every tick).
 * Ships do not collide with each other.
 */

/// One fading mark of a ship's wake on the overmap.
/obj/effect/overmap_trail
	icon = 'icons/misc/overmap.dmi'
	icon_state = "ship_trail"
	alpha = 200
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	anchored = TRUE

/// The ship sprite and velocity arrow drawn on a ship's token. They sit in the token's vis_contents, so they follow it,
/// and fade with it when the ship cloaks.
/obj/effect/overmap_ship_visual
	icon = 'icons/misc/overmap.dmi'
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	vis_flags = VIS_INHERIT_PLANE | VIS_INHERIT_LAYER
	appearance_flags = KEEP_APART | TILE_BOUND | PIXEL_SCALE

/datum/overmap/ship
	name = "overmap vessel"
	char_rep = ">"
	token_icon_state = "ship_point"
	layer = 3.5 // above planets, stars and events, which sit at 3

	///If TRUE stationary_icon_state and moving_icon_state are used instead of an overlay being applied to stationary_icon_state
	var/legacy_rendering_switch = FALSE

	///the icon state used when we are stationary
	var/stationary_icon_state = "ship_point"
	///the icon state used when we are moving
	var/moving_icon_state = "ship_moving"

	///Max possible speed (1 tile per tick / 600 tiles per minute)
	var/static/max_speed = 1
	///Minimum speed. Any lower is rounded down. (0.01 tiles per minute)
	var/static/min_speed = 1/(100 MINUTES)
	///Above this speed, in grid squares per minute, the ship slowly loses speed, which softly caps it.
	var/static/drag_speed = 60

	///The current speed in x direction in grid squares per decisecond
	var/speed_x = 0
	///The current speed in y direction in grid squares per decisecond
	var/speed_y = 0
	///The direction being accelerated in, relative to the bow: NORTH is forward, SOUTH astern, EAST and WEST sideways
	var/burn_direction = BURN_NONE
	///Percentage of thruster power being used
	var/burn_percentage = 50

	///ONLY USED FOR NON-SIMULATED SHIPS. The amount per burn that this ship accelerates
	var/acceleration_speed = 0.02

	var/registered_to_docked = FALSE

	///Where the bow points, in degrees clockwise from north
	var/bow_heading = 0
	///-1 turning to port, 1 turning to starboard, 0 holding the heading
	var/rotating = 0
	///Current turning speed in degrees per physics tick; it builds up while turning
	var/rotation_velocity = 0
	///Position within the current grid square, in pixels from its centre
	var/pixel_offset_x = 0
	var/pixel_offset_y = 0
	///The ship sprite on the token, turned to the bow heading
	var/obj/effect/overmap_ship_visual/ship_image
	///The arrow on the token showing the velocity
	var/obj/effect/overmap_ship_visual/velocity_arrow
	/// Green chevrons by the ship pointing to the safe zone, shown while the game mode says the ship should head there.
	var/obj/effect/overmap_ship_visual/zone_arrow
	///The marks of the ship's wake, newest first
	var/list/obj/effect/overmap_trail/trails = list()
	///Physics ticks until the next wake mark
	var/trail_cooldown = 0

/datum/overmap/ship/Initialize(position, system_spawned_in, ...)
	. = ..()
	SSovermap_physics.ships += src
	setup_token_visuals()
	if(docked_to)
		RegisterSignal(docked_to, COMSIG_OVERMAP_MOVED, PROC_REF(on_docked_to_moved))
		registered_to_docked = TRUE

/datum/overmap/ship/Destroy()
	SSovermap_physics.ships -= src
	clear_trails()
	QDEL_NULL(ship_image)
	QDEL_NULL(velocity_arrow)
	QDEL_NULL(zone_arrow)
	return ..()

/datum/overmap/ship/set_or_create_token(obj/overmap/takeover)
	. = ..()
	setup_token_visuals()

/// Puts the ship sprite and velocity arrow on the token.
/datum/overmap/ship/proc/setup_token_visuals()
	if(!token)
		return
	if(!ship_image)
		ship_image = new
		ship_image.icon_state = "ship"
	if(!velocity_arrow)
		velocity_arrow = new
		velocity_arrow.icon_state = "movement_vector"
		velocity_arrow.layer = ship_image.layer + 0.01
	token.vis_contents |= list(ship_image, velocity_arrow)
	if(zone_arrow)
		token.vis_contents |= zone_arrow
	update_ship_visuals()

/datum/overmap/ship/complete_dock(datum/overmap/dock_target, datum/docking_ticket/ticket)
	. = ..()
	reset_glide()
	if(!registered_to_docked)
		RegisterSignal(dock_target, COMSIG_OVERMAP_MOVED, PROC_REF(on_docked_to_moved))
		registered_to_docked = TRUE

/datum/overmap/ship/complete_undock()
	UnregisterSignal(docked_to, COMSIG_OVERMAP_MOVED)
	registered_to_docked = FALSE
	. = ..()
	reset_glide()

/datum/overmap/ship/Undock(force = FALSE)
	. = ..()
	if(istype(docked_to, /datum/overmap/ship))
		var/datum/overmap/ship/old_dock = docked_to
		adjust_speed(old_dock.speed_x, old_dock.speed_y)

/datum/overmap/ship/proc/on_docked_to_moved()
	x = docked_to.x
	y = docked_to.y
	token.update_screen()

/// Puts the ship back in the centre of its square, with no glide or wake.
/datum/overmap/ship/proc/reset_glide()
	pixel_offset_x = 0
	pixel_offset_y = 0
	clear_trails()
	if(token)
		animate(token)
		token.pixel_w = 0
		token.pixel_z = 0

/**
 * Change the speed in any direction.
 * * n_x - Speed in the X direction to change
 * * n_y - Speed in the Y direction to change
 */
/datum/overmap/ship/proc/adjust_speed(n_x, n_y)
	if(QDELING(src) || docked_to)
		return

	speed_x = clamp(speed_x + n_x, -max_speed, max_speed)
	speed_y = clamp(speed_y + n_y, -max_speed, max_speed)

	if(speed_x < min_speed && speed_x > -min_speed)
		speed_x = 0
	if(speed_y < min_speed && speed_y > -min_speed)
		speed_y = 0

	if(get_speed() >= drag_speed)
		speed_x *= 0.98
		speed_y *= 0.98

	update_visuals()

/**
 * Moves the ship by its speed over the given time, called by SSovermap_physics every tick.
 * The ship glides within its grid square, and steps to the next square when it crosses an edge.
 */
/datum/overmap/ship/proc/tick_move(seconds_per_tick = 1)
	if(QDELING(src) || docked_to || docking || is_still())
		return
	var/tile = world.icon_size
	var/deciseconds = seconds_per_tick * 10
	var/new_offset_x = pixel_offset_x + speed_x * tile * deciseconds
	var/new_offset_y = pixel_offset_y + speed_y * tile * deciseconds
	var/step_x = 0
	var/step_y = 0
	while(new_offset_x >= tile / 2)
		new_offset_x -= tile
		step_x++
	while(new_offset_x < -tile / 2)
		new_offset_x += tile
		step_x--
	while(new_offset_y >= tile / 2)
		new_offset_y -= tile
		step_y++
	while(new_offset_y < -tile / 2)
		new_offset_y += tile
		step_y--

	if(step_x || step_y)
		overmap_move(x + step_x, y + step_y)
		if(token) // keep the token where it was drawn, relative to its new square, so the glide stays smooth
			token.pixel_w -= step_x * tile
			token.pixel_z -= step_y * tile
	pixel_offset_x = new_offset_x
	pixel_offset_y = new_offset_y
	if(token)
		animate(token, pixel_w = round(pixel_offset_x), pixel_z = round(pixel_offset_y), time = deciseconds, flags = ANIMATION_PARALLEL)
	update_trail()
	update_zone_arrow()

/// Turns the bow while the helm holds a turn, building up turning speed.
/datum/overmap/ship/proc/tick_rotation()
	if(!rotating || docked_to)
		return
	rotation_velocity = clamp(rotation_velocity + rotating, -90, 90)
	bow_heading = SIMPLIFY_DEGREES(bow_heading + rotation_velocity)
	update_ship_visuals()

/// Starts turning in the given direction (-1 port, 1 starboard), or stops if already turning that way.
/datum/overmap/ship/proc/toggle_rotation(direction)
	if(rotating == direction)
		rotating = 0
		rotation_velocity = 0
		return
	rotating = direction
	rotation_velocity = 0

/**
 * Returns whether or not the ship is moving in any direction.
 */
/datum/overmap/ship/proc/is_still()
	return !speed_x && !speed_y

/**
 * Returns the total speed in all directions, in grid squares per minute.
 */
/datum/overmap/ship/proc/get_speed()
	if(is_still())
		return 0
	return 60 SECONDS * MAGNITUDE(speed_x, speed_y) //It's per tick, which is 0.1 seconds

/**
 * Returns the direction the ship is moving in terms of dirs
 */
/datum/overmap/ship/proc/get_heading()
	. = NONE
	if(speed_x)
		if(speed_x > 0)
			. |= EAST
		else
			. |= WEST
	if(speed_y)
		if(speed_y > 0)
			. |= NORTH
		else
			. |= SOUTH

/// Returns the direction of travel in degrees clockwise from north.
/datum/overmap/ship/proc/get_course()
	if(is_still())
		return 0
	return round(SIMPLIFY_DEGREES(90 - arctan(speed_x, speed_y)))

/**
 * Returns the estimated time to the next grid square at current speed
 */
/datum/overmap/ship/proc/get_eta()
	if(is_still())
		return "--:--"
	var/half_tile = world.icon_size / 2
	var/deciseconds = INFINITY
	if(speed_x)
		var/distance_x = speed_x > 0 ? half_tile - pixel_offset_x : half_tile + pixel_offset_x
		deciseconds = min(deciseconds, distance_x / (abs(speed_x) * world.icon_size))
	if(speed_y)
		var/distance_y = speed_y > 0 ? half_tile - pixel_offset_y : half_tile + pixel_offset_y
		deciseconds = min(deciseconds, distance_y / (abs(speed_y) * world.icon_size))
	var/seconds = round(deciseconds / 10)
	return "[add_leading(num2text((seconds / 60) % 60), 2, "0")]:[add_leading(num2text(seconds % 60), 2, "0")]"

/datum/overmap/ship/process(seconds_per_tick)
	if((burn_direction == BURN_STOP && is_still()) || docked_to || docking)
		change_heading(BURN_NONE)
		return

	if(burn_direction == BURN_NONE)
		return
	var/thrust = burn_engines(burn_percentage, seconds_per_tick)
	if(burn_direction == BURN_STOP)
		// brake against the current velocity, just enough to come to a full stop
		var/speed = MAGNITUDE(speed_x, speed_y)
		var/braking = min(speed, thrust) / speed
		adjust_speed(-speed_x * braking, -speed_y * braking)
		return

	var/list/added_velocity = calculate_burn(burn_direction, thrust)
	adjust_speed(added_velocity["x"], added_velocity["y"])

/**
 * Calculates the velocity to add for a burn in the given direction, relative to the bow
 * * direction - The direction to accelerate in: NORTH is forward along the bow heading
 * * acceleration - The acceleration to apply
 */
/datum/overmap/ship/proc/calculate_burn(direction, acceleration)
	if(!(direction in GLOB.alldirs))
		return list("x" = 0, "y" = 0)
	var/angle = SIMPLIFY_DEGREES(bow_heading + dir2angle(direction))
	return list("x" = acceleration * sin(angle), "y" = acceleration * cos(angle))

/**
 * Returns the amount of acceleration to apply to the ship based on the percentage of the engines that are burning, and the time since the last burn tick.
 * * percentage - The percentage of the engines that are burning
 * * seconds_per_tick - The time since the last burn tick
 */
/datum/overmap/ship/proc/burn_engines(percentage = 100, seconds_per_tick)
	if(docked_to || docking)
		CRASH("Ship burned engines while docking or docked!")

	return acceleration_speed * (percentage / 100) * seconds_per_tick

/datum/overmap/ship/proc/change_heading(direction)
	burn_direction = direction
	if(burn_direction == BURN_NONE)
		STOP_PROCESSING(SSphysics, src)
	else
		START_PROCESSING(SSphysics, src)

/**
 * Updates the visuals of the ship based on heading and whether or not it's moving.
 */
/datum/overmap/ship/proc/update_visuals()
	var/direction = get_heading()
	if(direction & EAST)
		char_rep = ">"
	else if(direction & WEST)
		char_rep = "<"
	else if(direction & NORTH)
		char_rep = "^"
	else if(direction & SOUTH)
		char_rep = "v"
	update_ship_visuals()

/// Turns the ship sprite to the bow and points and stretches the velocity arrow along the course.
/datum/overmap/ship/proc/update_ship_visuals()
	if(ship_image)
		var/matrix/bow = matrix()
		bow.Turn(bow_heading)
		ship_image.transform = bow
	if(velocity_arrow)
		if(is_still())
			velocity_arrow.alpha = 0
		else
			velocity_arrow.alpha = 255
			var/matrix/arrow = matrix()
			arrow.Scale(1, clamp(get_speed() / 3, 0.2, 4))
			arrow.Turn(get_course())
			velocity_arrow.transform = arrow
	update_zone_arrow()

/// Turns the green chevrons around the ship towards the safe zone, or hides them when the game mode gives no direction.
/// They are a different shape from the velocity arrow, so the two can't be mixed up.
/datum/overmap/ship/proc/update_zone_arrow(datum/game_mode/mode = SSticker?.mode)
	var/list/guide = mode?.zone_guide(src)
	if(!guide)
		if(zone_arrow)
			zone_arrow.alpha = 0
		return
	if(!zone_arrow)
		zone_arrow = new
		zone_arrow.icon = 'icons/misc/br_zone_arrow.dmi'
		zone_arrow.icon_state = "zone_chevron"
		zone_arrow.color = "#3dff6e"
		zone_arrow.layer = (ship_image ? ship_image.layer : layer) + 0.02
		token?.vis_contents |= zone_arrow
	zone_arrow.alpha = guide["danger"] ? 255 : 150
	var/matrix/arrow = matrix()
	arrow.Turn(guide["angle"])
	zone_arrow.transform = arrow

/// Leaves a fading mark of the wake every few ticks while moving.
/datum/overmap/ship/proc/update_trail()
	if(!token || HAS_TRAIT(src, TRAIT_CLOAKED))
		return
	if(trail_cooldown-- > 0)
		return
	trail_cooldown = 4
	var/obj/effect/overmap_trail/mark
	if(length(trails) >= 3)
		mark = trails[length(trails)]
		trails -= mark
		mark.forceMove(token.loc)
	else
		mark = new(token.loc)
	mark.pixel_w = round(pixel_offset_x)
	mark.pixel_z = round(pixel_offset_y)
	var/matrix/bow = matrix()
	bow.Turn(bow_heading)
	mark.transform = bow
	trails.Insert(1, mark)
	var/fade = 200
	for(var/obj/effect/overmap_trail/old_mark as anything in trails)
		old_mark.alpha = fade
		fade = round(fade / 2)

/datum/overmap/ship/proc/clear_trails()
	QDEL_LIST(trails)

/datum/overmap/ship/alter_token_appearance()
	token_icon_state = stationary_icon_state
	var/cloaked = HAS_TRAIT(src, TRAIT_CLOAKED)
	if(!cloaked)
		..() // no need to update while invisible
		token.color = current_overmap.primary_structure_color
	current_overmap.post_edit_token_state(src)

/datum/overmap/ship/activate_cloak()
	. = ..()
	clear_trails()
	animate(token, 0.8 SECONDS, alpha = 0, color = (HAS_TRAIT(src, TRAIT_BLUESPACE_SHIFT) ? COLOR_BLUE : COLOR_RED))
	addtimer(CALLBACK(src, PROC_REF(after_activate_cloak)), 0.8 SECONDS)

/datum/overmap/ship/proc/after_activate_cloak()
	if(!HAS_TRAIT(src, TRAIT_CLOAKED))
		return
	token.name = "???"
	token.desc = "There's no identification of what this is. It's possible to get more information with your radar by getting closer."
	token.icon_state = "unknown"

/datum/overmap/ship/deactivate_cloak()
	if(!token.alpha)
		token.color = HAS_TRAIT(src, TRAIT_BLUESPACE_SHIFT) ? COLOR_BLUE : COLOR_RED
	animate(token, 0.8 SECONDS, alpha = token::alpha, color = current_overmap.primary_structure_color)
	return ..()

// ensures the camera always moves when the ship moves
/datum/overmap/ship/overmap_move(new_x, new_y)
	. = ..()
	token.update_screen()
