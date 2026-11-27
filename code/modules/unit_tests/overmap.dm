/datum/unit_test/overmap_move/Run()
	var/datum/overmap/ship/S = new(list("x" = 1, "y" = 1), SSovermap.tracked_star_systems[1])

	// Thrust goes along the bow: point it north-east and burn forward.
	S.bow_heading = 45
	S.change_heading(NORTH)
	S.process(1)
	TEST_ASSERT(abs(S.acceleration_speed * (S.burn_percentage / 100) - MAGNITUDE(S.speed_x, S.speed_y)) < 0.001, "Ship did not increase to proper speed after burning engines")
	TEST_ASSERT_EQUAL(S.get_heading(), NORTHEAST, "Ship went [dir2text(S.get_heading())] instead of northeast after burning forward with the bow at 45 degrees")
	TEST_ASSERT_EQUAL(S.get_course(), 45, "Ship's course should follow the bow")

	// The ship glides within its square, then steps to the next one once it crosses an edge.
	S.tick_move(0.1)
	TEST_ASSERT(S.x == 1 && S.y == 1, "Ship left its square after a short glide (position: [S.x]x, [S.y]y)")
	TEST_ASSERT(S.pixel_offset_x > 0 && S.pixel_offset_y > 0, "Ship did not glide north-east within its square")
	S.tick_move(10)
	TEST_ASSERT(S.x > 1 && S.y > 1, "Ship did not move north-east (position: [S.x]x, [S.y]y)")

	// Turning
	S.toggle_rotation(1)
	S.tick_rotation()
	TEST_ASSERT(S.bow_heading > 45, "Ship did not turn to starboard")
	S.toggle_rotation(1)
	TEST_ASSERT_EQUAL(S.rotating, 0, "Toggling the same turn again should stop turning")

	S.change_heading(BURN_NONE)
	S.process(1)
	TEST_ASSERT(abs(S.acceleration_speed * (S.burn_percentage / 100) - MAGNITUDE(S.speed_x, S.speed_y)) < 0.001, "Ship did not keep its speed after stopping engines")

	S.change_heading(BURN_STOP)
	S.process(1)
	TEST_ASSERT(S.is_still(), "Ship did not stop after braking")

/datum/unit_test/overmap_dock/Run()
	var/datum/overmap/ship/controlled/docker = new(list("x" = 1, "y" = 1), SSovermap.tracked_star_systems[1], SSmapping.ship_purchase_list[pick(SSmapping.ship_purchase_list)]) //TODO: debug ship instead of picking random ship
	var/datum/overmap/dynamic/empty/dockee = new(list("x" = 1, "y" = 1), SSovermap.tracked_star_systems[1])

	docker.dock_time = 0

	// DOCKING
	docker.Dock(dockee)

	TEST_ASSERT_EQUAL(docker.docked_to, dockee, "Ship did not dock to dockee (Value: [docker.docked_to])")
	TEST_ASSERT(!(docker in docker.current_overmap.overmap_container[1][1]), "Ship did not remove itself from overmap container after docking")
	TEST_ASSERT(docker in dockee.contents, "Ship did not add itself to dockee after docking")
	TEST_ASSERT_EQUAL(docker.docking, FALSE, "Ship did not set var/docking to false after docking (Value: [docker.docking])")

	TEST_ASSERT(docker.x == dockee.x, "Ship did match x to dockee after docking (Value: [docker.x])")
	TEST_ASSERT(docker.y == dockee.y, "Ship did match y to dockee after docking (Value: [docker.y])")

	TEST_ASSERT_EQUAL(docker.shuttle_port.virtual_z(), dockee.mapzone.id, "Ship did not move shuttle port to dockee's mapzone (Ship [docker.shuttle_port.virtual_z()] vs Mapzone [dockee.mapzone.id])")

	// UNDOCKING
	dockee.overmap_move(3, 3) //So we can make sure it actually goes to the right position after undocking instead of 1, 1

	docker.Undock()

	TEST_ASSERT(!docker.docked_to, "Ship did not undock from dockee (Value: [docker.docked_to])")
	TEST_ASSERT(docker in docker.current_overmap.overmap_container[3][3], "Ship did not add itself to overmap container in correct position after undocking")
	TEST_ASSERT(!(docker in dockee.contents), "Ship did not remove itself from dockee after undocking")
	TEST_ASSERT_EQUAL(docker.docking, FALSE, "Ship did not set var/docking to false after undocking (Value: [docker.docking])")

	TEST_ASSERT_EQUAL(docker.x, 3, "Ship did not set x to position of dockee after undocking (Value: [docker.x], should be 3)")
	TEST_ASSERT_EQUAL(docker.y, 3, "Ship did not set y to position of dockee after undocking (Value: [docker.y], should be 3)")

	TEST_ASSERT_EQUAL(docker.shuttle_port.virtual_z(), docker.shuttle_port.assigned_transit.reserved_mapzone.id, "Ship did not move shuttle port to their assigned transit mapzone (Ship [docker.shuttle_port.virtual_z()] vs Mapzone [docker.shuttle_port.assigned_transit.reserved_mapzone.id])")

/// Grappling pulls two ships into shared empty space whatever their docking ports, and the held ship survives the grappler leaving.
/datum/unit_test/overmap_grapple/Run()
	var/list/templates = list()
	for(var/name in SSmapping.ship_purchase_list)
		var/datum/map_template/shuttle/template = SSmapping.ship_purchase_list[name]
		if(template.enabled)
			templates += template
	var/datum/overmap/ship/controlled/grappler = new(list("x" = 2, "y" = 2), SSovermap.tracked_star_systems[1], templates[1])
	var/datum/overmap/ship/controlled/target = new(list("x" = 2, "y" = 2), SSovermap.tracked_star_systems[1], templates[2])
	grappler.dock_time = 0

	var/result = grappler.grapple(target)
	TEST_ASSERT(istype(target.docked_to, /datum/overmap/dynamic/empty), "Grapple did not pull the target into empty space: [result]")
	TEST_ASSERT_EQUAL(grappler.docked_to, target.docked_to, "Grappler did not join the target: [result]")

	// A boarding telepad aboard the grappler can reach the grappled ship.
	var/turf/open/pad_spot
	for(var/area/ship_area as anything in grappler.shuttle_port.shuttle_areas)
		for(var/turf/open/floor in ship_area)
			if(!floor.is_blocked_turf(TRUE))
				pad_spot = floor
				break
		if(pad_spot)
			break
	var/obj/machinery/boarding_pad/pad = new(pad_spot)
	TEST_ASSERT_EQUAL(pad.get_ship(), grappler, "The boarding telepad did not recognise its ship")
	TEST_ASSERT(target in pad.get_targets(grappler), "The boarding telepad cannot reach the grappled ship")
	qdel(pad)

	var/datum/overmap/dynamic/empty/space = target.docked_to
	grappler.Undock(TRUE)
	TEST_ASSERT(!QDELETED(space), "The empty space unloaded while the grappled ship was still in it")
	TEST_ASSERT(!QDELETED(target) && target.docked_to == space, "The grappled ship was lost when the grappler left")

	target.Undock(TRUE)
	qdel(grappler)
	qdel(target)
