extends SceneTree
# Lantern Lane through the real game: enter, walk, do every activity, spend,
# save, reload in the lane, go home. Uses actual input routing and collision.
var checks := 0
var failures := 0
var game
var lane
var folder := ""
func check(ok: bool, message: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: "+message)
func _initialize(): call_deferred("run")

func open_game():
	game = load("res://main.tscn").instantiate()
	game.save_path = folder+"save_v1.json"
	game.journey_save_path = folder+"journey_v1.json"
	game.lane_save_path = folder+"lane_v1.json"
	root.add_child(game)
	lane = game.lane
	game.touch.set_touch_mode(false)
	await process_frame

func press(prefix: String) -> bool:
	for section in [game.hud.content,game.hud.footer]:
		for item in section.get_children():
			if item is Button and not item.disabled and item.text.begins_with(prefix):
				item.pressed.emit()
				return true
	printerr("no enabled button: ",prefix)
	return false

func act(id: String, value: Variant = null) -> bool:
	# Stand where a player would, let real focus choose, then press the real key.
	for node in get_nodes_in_group("interactables"):
		if node.is_queued_for_deletion() or node.get_meta("action_id","") != id: continue
		if value != null and node.get_meta("value",null) != value: continue
		game.player.global_position = node.global_position+Vector3(0.05,0.05,0.05)
		game.player.velocity = Vector3.ZERO
		game.player.nearest = null
		await physics_frame
		await physics_frame
		if game.player.nearest != node:
			printerr("focus is ",game.player.nearest.get_meta("action_id") if game.player.nearest else "nothing"," not ",id)
			return false
		key(KEY_E)
		for i in 3: await process_frame
		return true
	printerr("no target: ",id," ",value)
	return false

func key(code: int):
	for down in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		root.push_input(event)

func close():
	key(KEY_ESCAPE)
	await process_frame

func run():
	folder = "user://lane_flow_%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	root.size = Vector2i(1280,720)
	await open_game()
	var campaign: Dictionary = game.model.snapshot()
	check(await act("lane_enter"),"the apartment coat leads to the lane")
	check(lane.active and game.world_container.get_child(0) == lane.world,"the lane is the only loaded world")
	check(lane.arriving >= 0.0 and not game.player.enabled,"arrival opens on the street")
	key(KEY_E)
	await process_frame
	check(lane.arriving < 0.0 and game.player.enabled and game.player.arm.get_child(0).current,"one press skips arrival and returns the camera")
	check(game.model.snapshot() == campaign,"the campaign's own save data is untouched")
	check(game.audio.music.volume_db <= -79.0 and game.audio.music_secondary.volume_db <= -79.0,"the lane has no music")

	# Walking: held key, real floor, real wall.
	await physics_frame
	var start: Vector3 = game.player.global_position
	Input.action_press("move_forward")
	for i in 60: await physics_frame
	Input.action_release("move_forward")
	check(start.z-game.player.global_position.z > 2.5,"holding forward walks up the lane")
	check(absf(game.player.global_position.y) < 0.12,"feet stay on the paving")
	game.player.global_position = Vector3(5.2,0.05,5.8)
	Input.action_press("move_right")
	for i in 60: await physics_frame
	Input.action_release("move_right")
	check(game.player.global_position.x < 5.9,"house fronts are solid")

	# Cooking, including leaving half way.
	check(await act("lane_cook"),"cook at Noor's counter")
	check(game.hud.modal_visible() and not game.player.enabled and lane.world.scene_camera.current,"cooking has its own view")
	check(press("Red lentils"),"choose a dish")
	check(press("Rinse"),"rinse")
	check(press("Chop · 1"),"first cut")
	await close()
	check(game.player.enabled and not game.hud.modal_visible() and game.player.visual.visible,"Esc steps away mid-recipe")
	check(await act("lane_cook"),"return to the counter")
	check(press("Chop · 2") and press("Chop · 3") and press("Chop · 4"),"the board is as you left it")
	check(press("A gentle"),"heat")
	check(press("Stir · 1") and press("Stir · 2") and press("Stir · 3"),"stir")
	check(press("More lemon"),"taste")
	check(press("Sit down"),"serve")
	check(lane.model.done("cook") and lane.model.data.moments == 3,"supper earns three moments")
	await close()
	check(lane.cooking.is_empty(),"the counter is clear afterwards")

	check(await act("lane_water") and lane.model.done("water") and lane.world.get_node("BowlWater").visible,"the bowl fills")
	check(await act("lane_cat","Lid") and lane.model.done("cat"),"meet a cat")
	check(lane.foley.player.stream == lane.foley.stream("purr") and lane.foley.purse.stream == lane.foley.stream("coin"),"the coin joins the purr that earned it instead of replacing it")
	await close()

	# Walk Biscuit.
	check(await act("lane_dog") and lane.world.animals.Biscuit.follow == game.player,"Biscuit follows")
	game.player.global_position = Vector3(0,0.05,0)
	for i in 240: await physics_frame
	check(lane.world.animals.Biscuit.global_position.distance_to(game.player.global_position) < 1.6,"and keeps up")
	for stop in ["lamp","tree","canal"]: check(await act("lane_sniff",stop),"news at the "+stop)
	check(await act("lane_gate") and lane.model.done("dog_walk") and lane.walk.is_empty(),"home again")

	# Errand: every evening's route has to exist.
	check(await act("lane_pick") and not lane.carrying.is_empty(),"accept the errand")
	check(is_instance_valid(game.player.visual.get_attached_prop("errand")),"the item is in your hand")
	check(await act("lane_give") and lane.model.done("errand"),"deliver it")

	# Listening.
	check(await act("lane_listen"),"sit with tonight's visitor")
	var beats: Array = lane.content().listening.rafi.beats
	check(press(beats[0].options[0][0]) and lane.model.data.heard.rafi == 1 and lane.model.done("listen"),"a reply is heard once")
	check(press("Sit for a while"),"and sitting is allowed")
	await close()

	# Imagination quest.
	check(await act("lane_quest") and press("I'll help"),"help Jo")
	check(lane.quest.get("id") == "flood" and is_instance_valid(lane.world.flood),"the imagined flood appears")
	for i in 3:
		for handful in 3: check(await act("lane_drain",i),"drain %d handful %d" % [i,handful])
	check(lane.model.done("quest") and lane.quest.is_empty() and lane.world.flood == null,"the lane is only wet stone again")
	await close()

	# Photograph.
	check(await act("lane_camera") and lane.viewfinder and lane.photo_camera.current,"raise the camera")
	game.player.global_position = Vector3(0.4,0.05,-17.4)
	game.player.pivot.rotation.y = 0.2
	game.player.arm.rotation.x = 0.14
	await process_frame
	await physics_frame
	check(lane.seen_subject() == "moon","the moon is recognised in the frame")
	game.player.pivot.rotation.y = PI
	game.player.arm.rotation.x = -0.64
	await process_frame
	await physics_frame
	check(lane.seen_subject() == "nothing","cobbles are cobbles")
	key(KEY_E)
	await process_frame
	check(lane.model.data.photos.size() == 1 and lane.model.done("photo"),"one press takes one picture")
	await close()
	check(not lane.viewfinder and game.player.arm.get_child(0).current and game.player.visual.visible,"Esc lowers the camera without pausing")
	check(not game.hud.pause_active,"and does not open the menu")
	var all := 0
	for id in lane.content().earn: all += int(lane.content().earn[id])
	check(lane.model.data.moments == all,"a full evening earns %d" % all)

	# Spending.
	check(await act("lane_shop") and press("Marigold scarf"),"buy the scarf")
	var scarf = game.player.visual.find_child("ScarfWrap*",true,false)
	check(scarf != null and scarf.get_surface_override_material(0).albedo_color.is_equal_approx(Color("e0a43c")),"and wear it")
	check(press("Round rug"),"buy a rug")
	check(lane.model.data.moments == all-11,"prices are what they said")
	await close()

	# Reload in place.
	game.player.global_position = Vector3(1.5,0.05,-6.0)
	check(lane.save(),"save: "+lane.warning)
	var kept: Dictionary = lane.model.snapshot()
	root.remove_child(game)
	game.free()
	await open_game()
	check(lane.active and lane.model.snapshot() == kept,"everything returns after a restart")
	check(game.player.global_position.distance_to(Vector3(1.5,0.05,-6.0)) < 0.2,"in the same spot")
	check(lane.arriving < 0.0 and game.player.enabled,"with no replayed arrival")
	scarf = game.player.visual.find_child("ScarfWrap*",true,false)
	check(scarf.get_surface_override_material(0).albedo_color.is_equal_approx(Color("e0a43c")),"still wearing the scarf")

	# Settings and pause.
	var calm: Dictionary = game.model.snapshot().settings
	calm.reduced_motion = true
	calm.text_scale = 2.0
	calm.ambience = 0.0
	game.change_settings(calm)
	check(not lane.world.petals.visible and lane.world.reduced,"reduced motion stills the petals")
	check(game.audio.effects.volume_db <= -79.0 and game.audio.effects_secondary.volume_db <= -79.0 and lane.foley.player.volume_db > -30.0 and lane.foley.purse.volume_db > -30.0,"ambience can be silent while touch sounds stay")
	game.show_pause()
	await process_frame
	check(game.hud.pause_active and lane.world.paused,"pause holds the street")
	game.hud.resume_pause()
	await process_frame
	check(not lane.world.paused and game.player.enabled,"resume releases it")

	# Home.
	check(await act("lane_stairs") and press("Go up"),"end the evening")
	await process_frame
	check(not lane.active and game.model.snapshot().checkpoint_id == "apartment","back in the apartment")
	check(lane.model.data.evening == 2 and lane.model.data.tonight.is_empty() and lane.model.data.moments == all-11,"a new evening waits, moments kept")
	check(game.world_container.get_child(0).get_node_or_null("Brought_home_rug") != null,"the rug is on the floor")
	check(game.world_container.get_child(0).get_node_or_null("Brought_home_lamp") == null,"the lamp nobody bought is not")

	# Reduced motion skips the arrival shot; every evening's errand and quest is reachable.
	for n in 8:
		lane.enter()
		await physics_frame
		await physics_frame
		check(lane.arriving < 0.0 and game.player.enabled,"no moving shot in reduced motion")
		var errand: Dictionary = lane.model.plan().errand
		check(await act("lane_pick") and await act("lane_give") and lane.model.done("errand"),"errand "+errand.id)
		if lane.model.plan().quest == "lamplighter":
			await act("lane_quest")
			press("I'll help")
			for i in 4: check(await act("lane_lamp",i),"lamp %d" % i)
			check(lane.model.done("quest") and lane.world.lamp_level[0] == 1.0,"the lamps remember")
			await close()
		lane.model.apply("next_evening")
		lane.leave()
		await process_frame
	check(lane.model.data.evening == 10 and not lane.active,"eight more evenings, no deadline")
	print("lane_flow: %d checks, %d failures" % [checks,failures])
	game.free()
	quit(1 if failures else 0)
