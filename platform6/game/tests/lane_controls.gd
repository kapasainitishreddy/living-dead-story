extends SceneTree
# Lantern Lane by finger and by gamepad, using real input events throughout.
var checks := 0
var failures := 0
var game
var lane
func check(ok: bool, message: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: "+message)
func _initialize(): call_deferred("run")
func frames(count: int):
	for i in count: await process_frame

func touch(at: Vector2, down: bool, finger := 0):
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = down
	root.push_input(event,true)

func tap(control: Control):
	var at := control.get_global_rect().get_center()
	touch(at,true)
	await frames(2)
	touch(at,false)
	await frames(3)

func pad(button: int):
	for down in [true,false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		root.push_input(event)
		await frames(2)

func stand_at(action: String):
	for node in get_nodes_in_group("interactables"):
		if node.get_meta("action_id","") == action:
			game.player.global_position = node.global_position+Vector3(0.05,0.05,0.05)
			game.player.nearest = null
			break
	for i in 3: await physics_frame
	await frames(2)

func run():
	root.size = Vector2i(1280,720)
	var folder := "user://lane_controls_%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	game = load("res://main.tscn").instantiate()
	game.save_path = folder+"save_v1.json"
	game.journey_save_path = folder+"journey_v1.json"
	game.lane_save_path = folder+"lane_v1.json"
	root.add_child(game)
	lane = game.lane
	await frames(2)

	# Fingers only.
	game.touch.set_touch_mode(true)
	lane.enter()
	await frames(3)
	check(lane.arriving >= 0.0 and game.touch.interact_button.visible and game.touch.interact_button.text == "Skip","touch offers Skip during arrival")
	await tap(game.touch.interact_button)
	check(lane.arriving < 0.0 and game.player.enabled,"Skip works")
	await frames(2)
	check(game.touch.interact_button.text == "Interact","and becomes Interact again")
	var start: Vector3 = game.player.global_position
	var centre: Vector2 = game.touch.stick.position+Vector2(76,76)
	touch(centre,true,1)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.position = centre+Vector2(0,-60)
	drag.relative = Vector2(0,-60)
	root.push_input(drag,true)
	for i in 60: await physics_frame
	touch(centre,false,1)
	check(start.z-game.player.global_position.z > 2.0,"the thumb circle walks up the lane")
	await stand_at("lane_shop")
	await tap(game.touch.interact_button)
	check(game.hud.modal_visible(),"tapping Interact opens the cart")
	await frames(3)
	check(not game.hud.modal.get_global_rect().intersects(game.touch.pause_button.get_global_rect()),"the panel leaves Pause uncovered")
	var back: Button = game.hud.footer.get_child(game.hud.footer.get_child_count()-1)
	await tap(back)
	check(not game.hud.modal_visible() and game.player.enabled,"Back is tappable")
	await stand_at("lane_camera")
	await tap(game.touch.interact_button)
	check(lane.viewfinder and lane.model.data.photos.is_empty(),"one tap raises the camera without firing it")
	await frames(2)
	check(game.touch.interact_button.text == "Photo","the button says Photo")
	await tap(game.touch.interact_button)
	check(lane.model.data.photos.size() == 1,"a second tap takes one picture")
	await tap(game.touch.pause_button)
	check(not lane.viewfinder and not game.hud.pause_active,"Pause first puts the camera down")
	await tap(game.touch.pause_button)
	check(game.hud.pause_active,"then pauses")
	await tap(game.touch.pause_button)
	check(not game.hud.pause_active and game.player.enabled,"and resumes")

	# Gamepad only.
	game.touch.set_touch_mode(false)
	await stand_at("lane_cook")
	await pad(JOY_BUTTON_A)
	check(game.hud.modal_visible(),"A opens the counter")
	var focus := root.gui_get_focus_owner()
	check(focus is Button and focus.text.begins_with("Red lentils"),"the first dish has focus")
	await pad(JOY_BUTTON_DPAD_DOWN)
	focus = root.gui_get_focus_owner()
	check(focus is Button and focus.text.begins_with("Tomato"),"the D-pad moves the choice")
	await pad(JOY_BUTTON_A)
	for i in 5: await pad(JOY_BUTTON_A)
	check(lane.cooking.get("step","") == "heat","A alone rinses and chops")
	for i in 6: await pad(JOY_BUTTON_A)
	check(lane.model.done("cook") and lane.cooking.is_empty(),"and finishes supper")
	await pad(JOY_BUTTON_B)
	check(not game.hud.modal_visible() and game.player.enabled,"B goes back to the lane")
	await pad(JOY_BUTTON_START)
	check(game.hud.pause_active,"Menu pauses")
	await pad(JOY_BUTTON_B)
	check(not game.hud.pause_active and game.player.enabled,"B resumes")
	print("lane_controls: %d checks, %d failures" % [checks,failures])
	game.free()
	quit(1 if failures else 0)
