extends RefCounted
## Photo mode (#585): the tiling and stitching arithmetic, the 8192 px cap, a render-only time of day that never touches the
## sim clock, a state hash that is the same before and after, and the pause, speed and camera put back on exit.

const Plan := preload("res://scripts/view/photo_plan.gd")
const PhotoTime := preload("res://scripts/view/photo_time.gd")
const TestEvaluation := preload("res://tests/test_evaluation.gd")


static func run(check: Callable) -> void:
	_plan(check)
	_stitching(check)
	_time(check)
	_mode(check)


static func _plan(check: Callable) -> void:
	check.call(Plan.capped(Vector2i(4000, 3000)) == Vector2i(4000, 3000), "photo: a picture within the cap is left alone")
	check.call(Plan.capped(Vector2i(16384, 8192)) == Vector2i(8192, 4096), "photo: a wide picture past the cap is scaled down, keeping its shape")
	check.call(Plan.capped(Vector2i(6000, 12000)) == Vector2i(4096, 8192), "photo: a tall picture past the cap is capped on its long side")
	check.call(Plan.fit_zoom(Vector2i(3200, 3520), 6) == 2, "photo: the zoom drops until the long side fits 8192 (3520 x 2 = 7040)")
	check.call(Plan.fit_zoom(Vector2i(800, 600), 4) == 4, "photo: a small tower keeps the wanted zoom")
	check.call(Plan.fit_zoom(Vector2i(9000, 100), 6) == 1, "photo: never below zoom 1")
	var tiles := Plan.tiles(Vector2i(5000, 2500), Vector2i(1920, 1080))
	var area := 0
	var inside := true
	for t: Rect2i in tiles:
		area += t.size.x * t.size.y
		inside = inside and Rect2i(0, 0, 5000, 2500).encloses(t) and t.size.x <= 1920 and t.size.y <= 1080
	check.call(tiles.size() == 9 and area == 5000 * 2500 and inside, "photo: 9 tiles cover a 5000 x 2500 picture exactly, none beyond the screen size")
	check.call(Plan.tiles(Vector2i(100, 100), Vector2i(0, 0)).is_empty(), "photo: a zero-size tile gives no tiles and does not loop")
	var region := Rect2i(40, 80, 500, 400)
	check.call(Plan.camera_for(region, Rect2i(0, 0, 100, 100), Vector2i(100, 100), 2) == Vector2(65, 105), "photo: the first tile's camera centre puts the region's corner at the screen's corner")
	check.call(Plan.camera_for(region, Rect2i(200, 0, 100, 100), Vector2i(100, 100), 2) == Vector2(165, 105), "photo: the next tile moves the camera by its width over the zoom")
	var tower := TestEvaluation._pair("office")
	var found := Plan.region_of(tower)
	check.call(found.size.x > 0 and found.size.y > 0 and Rect2i(Plan.VC.world_rect()).encloses(found), "photo: the region is inside the world")
	var wide := TestEvaluation._pair("office")  # floors 100 to 160 on floor 3, the office at 108
	wide.floors.fill_span(3, 90, 200)  # 20+ columns past the rooms on each side
	var wide_region := Plan.region_of(wide)
	check.call(wide_region.position.x <= 90 * Plan.VC.CELL_W - Plan.MARGIN_SIDE and wide_region.end.x >= 201 * Plan.VC.CELL_W + Plan.MARGIN_SIDE, "photo: the region covers built floors past the rooms, with the side margin on both edges")
	var tall := TestEvaluation._pair("office")
	tall.floors.fill_span(9, 100, 160)  # a bare floor above the rooms
	check.call(Plan.region_of(tall).position.y <= Plan.VC.floor_to_row(9) * Plan.VC.CELL_H - Plan.MARGIN_TOP, "photo: the region reaches the tallest built floor")
	check.call(found.end.y >= Plan.VC.GridScript.FLOOR_MAX * Plan.VC.CELL_H, "photo: the region reaches the ground")


static func _stitching(check: Callable) -> void:
	var out := Vector2i(5, 3)
	var parts: Array = []
	var colours: Array[Color] = [Color.RED, Color.GREEN, Color.BLUE, Color.WHITE]
	var i := 0
	for rect: Rect2i in Plan.tiles(out, Vector2i(3, 2)):
		var piece := Image.create(rect.size.x, rect.size.y, false, Image.FORMAT_RGBA8)
		piece.fill(colours[i])
		parts.append({"rect": rect, "image": piece})
		i += 1
	var whole := Plan.stitch(out, parts)
	check.call(whole.get_size() == out, "photo: the stitched picture has the full size")
	check.call(whole.get_pixel(0, 0) == Color.RED and whole.get_pixel(2, 1) == Color.RED, "photo: the first tile lands top-left")
	check.call(whole.get_pixel(3, 0) == Color.GREEN and whole.get_pixel(4, 1) == Color.GREEN, "photo: the next tile lands to its right")
	check.call(whole.get_pixel(0, 2) == Color.BLUE and whole.get_pixel(2, 2) == Color.BLUE, "photo: the second row lands below")
	check.call(whole.get_pixel(4, 2) == Color.WHITE, "photo: the last, clipped tile lands in the corner")
	var big := Plan.stitch(Vector2i(9000, 20), [])
	check.call(big.get_size() == Vector2i(8192, 18), "photo: a stitched picture past the cap is scaled down to 8192 on the long side")


static func _time(check: Callable) -> void:
	var tower := TestEvaluation._pair("office")
	var tick := tower.tick
	var clock_minute := tower.clock.minute_of_day()
	var hash_before := tower.state_hash()
	PhotoTime.override_minute = -1
	check.call(PhotoTime.minute(tower) == clock_minute, "photo time: with no override the view reads the sim clock")
	for preset: int in PhotoTime.PRESETS:
		PhotoTime.override_minute = preset
		check.call(PhotoTime.minute(tower) == preset, "photo time: the %s preset is what the view draws" % PhotoTime.label(preset))
	check.call(PhotoTime.PRESETS == ([360, 720, 1080, 1320] as Array[int]), "photo time: presets are 6:00, 12:00, 18:00 and 22:00")
	check.call(tower.tick == tick and tower.clock.minute_of_day() == clock_minute and tower.state_hash() == hash_before, "photo time: the override leaves the sim clock and state alone")
	PhotoTime.override_minute = -1


static func _mode(check: Callable) -> void:
	var tower := TestEvaluation._pair("office")
	var driver := SimDriver.new()
	driver.tower = tower
	driver.set_speed(2)
	var camera := TowerCamera.new()
	camera.position = Vector2(123, 456)
	camera.zoom = Vector2(4, 4)
	var mode := PhotoMode.new()
	mode.bind(tower, driver, camera, null)
	var hash_start := tower.state_hash()
	var tick := tower.tick
	var minute := tower.clock.minute_of_day()
	check.call(mode.enter() and mode.active and driver.paused, "photo mode: entering pauses the sim")
	mode.set_time(PhotoTime.PRESETS[3])
	check.call(PhotoTime.minute(tower) == 1320, "photo mode: a time button sets the render-only time")
	check.call(not PhotoMode.photo_dir().begins_with(ProjectSettings.globalize_path("res://")) and PhotoMode.photo_dir() != "", "photo mode: pictures are saved outside the project")
	mode.exit()
	check.call(not mode.active and PhotoTime.override_minute == -1, "photo mode: leaving drops the time override")
	check.call(not driver.paused and driver.speed_index == 2, "photo mode: pause and speed come back exactly")
	check.call(camera.position == Vector2(123, 456) and camera.zoom == Vector2(4, 4), "photo mode: the camera comes back")
	check.call(tower.tick == tick and tower.clock.minute_of_day() == minute, "photo mode: the sim clock did not move")
	check.call(mode.hash_before == hash_start and mode.hash_after == hash_start and tower.state_hash() == hash_start, "photo mode: the state hash is identical before and after a photo")
	driver.set_paused(true)
	mode.enter()
	mode.exit()
	check.call(driver.paused, "photo mode: a game that was already paused stays paused")
	mode.free()
	camera.free()
	driver.free()
