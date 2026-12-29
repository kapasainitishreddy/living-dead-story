extends SceneTree
# Panels, headings, prompts and thumbs share one screen at every supported size;
# every choice and setting can be reached with a pad; repeated evenings leave
# nothing behind.
const UiScale = preload("res://ui/ui_scale.gd")
const SoftwareRenderer = preload("res://core/software_renderer.gd")
var checks := 0
var failures := 0
var game
func check(ok: bool, message: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: "+message)
func _initialize(): call_deferred("run")
func frames(count: int):
	for i in count: await process_frame

func pad(button: int):
	for down in [true,false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		root.push_input(event)
		await frames(1)

func words(label: Label) -> Rect2:
	var box := label.get_global_rect()
	if label.get_line_count() == 1:
		var width := label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
		if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER: box.position.x = box.get_center().x-width*0.5
		box.size.x = width
	return box.grow(-3)

func inspect(where: String, touch: bool):
	await frames(4)
	var hud = game.hud
	var view := root.get_visible_rect().grow(1)
	var solid := {}
	if hud.modal.visible:
		solid.panel = hud.modal.get_global_rect()
		check(view.encloses(solid.panel),where+": panel stays on screen")
	if touch:
		for id in ["interact_button","pause_button","reset_button","stick"]:
			var control: Control = game.touch.get(id)
			if control.is_visible_in_tree(): solid[id] = control.get_global_rect()
		if hud.modal.visible: check(not solid.panel.intersects(solid.pause_button),where+": Pause stays uncovered")
	var shown := {}
	for id in ["title","controls","subtitle","objective","notice","prompt"]:
		var label: Label = hud.get(id)
		if label.is_visible_in_tree() and label.modulate.a > 0.01 and label.text != "": shown[id] = words(label)
	for id in shown:
		check(view.encloses(shown[id]),where+": "+id+" stays on screen")
		for other in solid: check(not shown[id].intersects(solid[other]),where+": "+id+" is clear of "+other)
		for other in shown: if other > id: check(not shown[id].intersects(shown[other]),where+": "+id+" is clear of "+other)
	var pixels := root.get_final_transform().get_scale().x
	for item in root.find_children("*","Control",true,false):
		if not (item is Label or item is Button) or not item.is_visible_in_tree() or item.modulate.a < 0.01 or item.text == "": continue
		check(item.get_theme_font_size("font_size")*pixels >= 11.9,where+": '"+item.text.left(20)+"' is at least 12 px")
		if touch and item is Button: check(item.size.y*pixels >= 43.9,where+": '"+item.text.left(20)+"' is a full touch target")

func reach(where: String):
	# Every enabled control gets focus, and focus is never somewhere unseen.
	await frames(3)
	var visited := {}
	for direction in [JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_UP]:
		for i in 22:
			var held := root.gui_get_focus_owner()
			check(held is BaseButton or held is Slider,where+": focus rests on something usable")
			if held != null:
				visited[held] = true
				var clip: Control = held.get_parent()
				while clip != null and not clip is ScrollContainer: clip = clip.get_parent()
				check(clip == null or clip.get_global_rect().grow(2).encloses(held.get_global_rect()),where+": focused choice is scrolled into view")
			await pad(direction)
	for item in game.hud.panel_choices(): check(visited.has(item),where+": pad reaches "+(item.text if item is Button else "slider"))

func choose(label: String):
	for section in [game.hud.footer,game.hud.content]:
		for item in section.get_children():
			if item is Button and item.text.begins_with(label) and not item.disabled:
				item.pressed.emit()
				return
	check(false,"missing choice "+label)

func setting(key: String, value: Variant):
	var prefs: Dictionary = game.model.snapshot().settings
	prefs[key] = value
	game.change_settings(prefs)

func run():
	check(UiScale.factor(Vector2(1280,720),1.0,1.0,false) == 1.0 and UiScale.factor(Vector2(2560,1440),1.0,1.0,true) == 1.0,"large screens keep the authored size")
	check(UiScale.factor(Vector2(844,390),1.0,1.0,true) > 1.4,"a phone gets a larger interface")
	check(is_equal_approx(UiScale.factor(Vector2(2532,1170),3.0,1.0,true),UiScale.factor(Vector2(844,390),1.0,1.0,true)),"a dense screen is judged by its physical size")
	check(SoftwareRenderer.matches("ANGLE (Google, Vulkan 1.3.0 (SwiftShader Device (Subzero)))") and SoftwareRenderer.matches("llvmpipe (LLVM 20.1.2, 256 bits)"),"software renderers are recognised")
	for card in ["ANGLE (Apple, ANGLE Metal Renderer: Apple M2)","Adreno (TM) 740","NVIDIA GeForce RTX 3060","Mali-G78","Intel(R) Iris(R) Xe Graphics","AMD Radeon RX 6600"]: check(not SoftwareRenderer.matches(card),card+" keeps multisampling")

	root.size = Vector2i(1280,720)
	var folder := "user://interface_fit_%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	game = load("res://main.tscn").instantiate()
	game.save_path = folder+"save_v1.json"
	game.journey_save_path = folder+"journey_v1.json"
	game.lane_save_path = folder+"lane_v1.json"
	root.add_child(game)
	var lane = game.lane
	setting("reduced_motion",true)
	for shape in [[Vector2i(1280,720),2.0,false],[Vector2i(800,450),1.0,false],[Vector2i(844,390),1.0,true],[Vector2i(844,390),2.0,true],[Vector2i(1024,768),1.25,true]]:
		var tag := "%dx%d at %s" % [shape[0].x,shape[0].y,shape[1]]
		root.size = shape[0]
		game.touch.set_touch_mode(shape[2])
		setting("text_scale",shape[1])
		await inspect(tag+" apartment",shape[2])
		lane.enter()
		await inspect(tag+" arrival",shape[2])
		for action in ["lane_listen","lane_quest","lane_shop","lane_stairs","lane_notebook","lane_cook"]:
			lane.dispatch(action)
			await inspect(tag+" "+action,shape[2])
			if action != "lane_cook": game.dispatch("dismiss")
		choose("Tomato")
		choose("Rinse")
		choose("Ask")
		await inspect(tag+" heat",shape[2])
		choose("Low")
		choose("Let")
		choose("Leave")
		await inspect(tag+" serve",shape[2])
		game.dispatch("dismiss")
		lane.start_quest()
		lane.start_walk()
		lane.pick_errand()
		game.player.global_position = Vector3(-2.7,0.05,6.0)
		for i in 3: await physics_frame
		await inspect(tag+" three things at once",shape[2])
		game.show_pause()
		await inspect(tag+" pause",shape[2])
		choose("Settings")
		await inspect(tag+" settings",shape[2])
		choose("Back")
		await frames(2)
		var texts: Array = game.hud.footer.get_children().map(func(item): return item.text)
		check("Go upstairs" in texts and "Notebook and photographs" in texts,tag+": the lane's choices are still there after Settings")
		check(game.hud.footer.get_children().any(func(item): return item.text.begins_with("Start a new journey") and item.disabled),tag+": and a new journey still can't be started from the lane")
		check(root.gui_get_focus_owner().text == "Settings",tag+": focus returns to where it left")
		game.hud.resume_pause()
		lane._depart()
		await frames(2)

	# Gamepad reach, at the text size with the least room.
	root.size = Vector2i(1280,720)
	game.touch.set_touch_mode(false)
	setting("text_scale",2.0)
	for i in 3:
		lane.model.apply("complete","cook")
		lane.model.apply("complete","quest")
		lane.model.apply("next_evening")
	lane.enter()
	for action in ["lane_cook","lane_listen","lane_quest","lane_shop","lane_notebook"]:
		lane.dispatch(action)
		await reach(action)
		if action == "lane_shop":
			lane.show_shop()
			await frames(2)
			for i in 3: await pad(JOY_BUTTON_DPAD_DOWN)
			check(root.gui_get_focus_owner().text.begins_with("Moss jacket"),"the pad picks the third row")
			await pad(JOY_BUTTON_A)
			await frames(3)
			check(lane.model.owns("jacket_moss") and root.gui_get_focus_owner().text.begins_with("Moss jacket"),"buying keeps your place in the cart")
			# Too little left for the neighbours: the highlight moves, and stays in sight.
			lane.model.apply("buy","jacket_plum")
			lane.show_shop()
			lane.buy("home_lamp")
			await frames(4)
			var rest := root.gui_get_focus_owner()
			check(lane.model.owns("home_lamp") and rest.get_parent() == game.hud.content and game.hud.content.get_parent().get_global_rect().grow(2).encloses(rest.get_global_rect()),"the highlight is visible after the last affordable thing")
			root.gui_get_focus_owner().release_focus()
			await pad(JOY_BUTTON_DPAD_DOWN)
			check(root.gui_get_focus_owner() != null,"lost focus is picked up by the next direction")
		game.dispatch("dismiss")
	game.show_pause()
	await reach("pause")
	choose("Settings")
	await reach("settings")
	var slider: HSlider = game.hud.content.find_children("*","HSlider",true,false)[5]
	slider.grab_focus()
	var before: float = game.model.snapshot().settings.ambience
	await pad(JOY_BUTTON_DPAD_LEFT)
	check(is_equal_approx(game.model.snapshot().settings.ambience,before-0.1),"the D-pad turns ambience down")
	game.hud.resume_pause()
	check(game.pad_prompts() or game.last_device == "pad","prompts name the pad after it is used")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_R
	key.pressed = true
	root.push_input(key)
	check(not game.pad_prompts(),"and the keyboard after that")
	lane._depart()

	# Animals never rest where another greeting would answer first.
	lane.enter()
	lane.end_arrival()
	for id in ["Pepper","Lid"]:
		for perch in lane.world.animals[id].perches:
			for marker in lane.world.find_children("*","Marker3D",true,false):
				if marker.has_meta("label") and not str(marker.get_meta("label")).begins_with(id) and not (marker in lane.world.cat_targets.values()):
					check(Vector2(marker.global_position.x-perch.x,marker.global_position.z-perch.z).length() > 1.8,id+" has room beside "+str(marker.get_meta("label")))
	lane._depart()

	# Evenings come and go without leaving anything behind.
	var counts: Array = []
	for i in 8:
		lane.enter()
		await frames(2)
		lane.start_quest()
		lane._finish_quest()
		lane.lift_camera()
		lane.put_camera_down()
		lane.show_shop()
		game.show_pause()
		game.hud.show_settings(game.model.snapshot().settings)
		game.hud.resume_pause()
		game.dispatch("dismiss")
		lane.model.apply("next_evening")
		lane._depart()
		await frames(3)
		counts.append([Performance.get_monitor(Performance.OBJECT_COUNT),Performance.get_monitor(Performance.OBJECT_NODE_COUNT),Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)])
	check(counts[7][1] == counts[3][1] and counts[7][2] == counts[3][2] and counts[7][0]-counts[3][0] < 6,"nodes, resources and objects are level across evenings: "+str(counts))
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0,"no orphaned nodes")
	print("interface_fit: %d checks, %d failures" % [checks,failures])
	game.free()
	quit(1 if failures else 0)
