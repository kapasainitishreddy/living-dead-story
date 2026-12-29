extends Node
# Connects Lantern Lane's rules to its street, panels, sound and save. Every
# activity is optional, can be left at any step, and never fails or expires.
const Model = preload("res://core/lane_model.gd")
const Store = preload("res://core/lane_store.gd")
const Foley = preload("res://audio/lane_foley.gd")
const Footprints = preload("res://world/wet_footprints.gd")
const PHOTO_SIZE := Vector2i(480,270)
const ARRIVAL_SECONDS := 5.2
const ITEM_NAMES := {"jar":"a warm jar","parcel":"a parcel","book":"a book","star":"a paper star","letter":"a letter"}
const PLACE_NAMES := {"noor":"Noor's counter","ada":"Ada's cart","jo":"the yellow umbrella","bench":"the bench under the tree","shelter":"the shelter","blue_door":"the blue door","window":"the lit window","canal":"the box by the canal"}
const VISITOR_NAMES := {"rafi":"Rafi","mira":"Mira","conductor":"the conductor"}

var game
var model = Model.new()
var store = Store.new()
var foley: Node
var world: Node3D
var path := Store.DEFAULT_PATH
var active := false
var warning := ""
var status := ""
var notice_left := 0.0
var save_clock := 0.0
var saved_place := Vector3.INF
# Session-only: an activity left half way waits here; nothing is owed.
var cooking := {}
var carrying := {}
var walk := {}
var quest := {}
var viewfinder := false
var arriving := -1.0
var photo_camera: Camera3D
var frame_layer: CanvasLayer
var taking := false
var seated := false
var opened_on := -1 # the press that starts a view must not also act inside it

func initialize(owner_) -> Node:
	game = owner_
	path = game.lane_save_path
	foley = Foley.new()
	add_child(foley)
	var loaded: Dictionary = store.load_snapshot(path)
	if loaded.ok:
		model.restore(loaded.data)
		if loaded.recovered: status = loaded.error
	elif loaded.error != "missing": warning = "Lantern Lane's save could not be read (%s). It has been kept; this evening starts fresh." % loaded.error
	active = model.data.active and not game.journey.active
	return self

func content() -> Dictionary: return Model.content()

func save() -> bool:
	if active and is_instance_valid(game.player) and is_instance_valid(world): model.apply("position",game.player.global_position)
	saved_place = game.player.global_position if is_instance_valid(game.player) else Vector3.INF
	save_clock = 0.0
	var result: Dictionary = store.save_snapshot(model.snapshot(),path)
	warning = "" if result.ok else "Unsaved lane progress: "+str(result.error)+". It is only in memory for now; leaving will retry."
	if not result.ok: say("")
	return result.ok

func say(message: String, seconds: float = 9.0):
	status = message
	notice_left = seconds
	game.hud.show_notice(warning+("\n" if warning != "" and message != "" else "")+message)

func available() -> bool:
	return not active and not game.journey.active and not game.racing and not game.busy

# --- coming and going -----------------------------------------------------
func enter():
	if not available(): return
	active = true
	model.apply("enter")
	game.hud.close_all()
	game.route()
	begin_arrival()

func route():
	var hud = game.hud
	_forget_session()
	game.end_character_conversation()
	game.opening_story = null
	for child in game.world_container.get_children():
		game.world_container.remove_child(child)
		child.queue_free()
	var plan: Dictionary = model.plan()
	world = load("res://world/lane_world.gd").new()
	game.world_container.add_child(world)
	world.build(plan,model.snapshot())
	var player = load("res://player/player.gd").new()
	game.player = player
	world.add_child(player)
	player.global_position = world.get_node("Spawn").global_position
	if model.data.position.size() == 2: player.global_position = model.place()
	saved_place = player.global_position
	if plan.weather != "clear":
		player.footprints = Footprints.new()
		world.add_child(player.footprints)
		# Jo came down from the roof first.
		player.footprints.trail(Vector3(0.7,0,14.4),Vector3(3.2,0,9.1))
	player.interact.connect(game.on_interact)
	var prefs: Dictionary = game.model.snapshot().settings
	player.set_preferences(prefs)
	player.set_touch_mode(game.touch.touch_mode)
	game.configure_characters(world,prefs)
	hud.apply_settings(prefs)
	game.touch.apply_settings(prefs)
	hud.title.text = "LANTERN LANE · Evening %d" % model.data.evening
	hud.set_subtitle(content().weather[plan.weather])
	hud.show_notice("")
	game.audio.apply_settings(prefs)
	game.audio.crossfade_location("lantern_lane_rain" if plan.weather == "drizzle" else "lantern_lane")
	game.apply_graphics(prefs)
	world.get_node("AmbientMotion").apply_preferences(prefs.reduced_motion)
	world.apply_preferences(prefs.reduced_motion)
	apply_settings(prefs)
	_offer_errand()
	refresh()
	game.busy = false
	game.resume_controls()
	say(status)

func _forget_session():
	cooking = {}
	carrying = {}
	walk = {}
	quest = {}
	seated = false
	arriving = -1.0
	put_camera_down(false)

func apply_settings(prefs: Dictionary):
	foley.apply_settings(prefs)
	if active and is_instance_valid(world): world.preferences = prefs
	dress()

func begin_arrival():
	# One slow look down the lane, skippable, and never replayed on resume.
	var first: bool = model.data.evening == 1
	say(content().arrival.first if first else content().arrival.again[model.plan().greeting],14.0)
	save()
	if game.model.snapshot().settings.reduced_motion: return
	arriving = 0.0
	opened_on = Engine.get_process_frames()
	game.player.set_controls_enabled(false)
	world.look(Vector3(2.6,5.4,17.2),Vector3(-0.6,2.0,-10.0),0.0,50.0)
	var goal: Camera3D = game.player.arm.get_child(0)
	world.glide(goal,ARRIVAL_SECONDS)

func end_arrival():
	if arriving < 0.0: return
	arriving = -1.0
	world.stop_glide()
	game.resume_controls()

func leave():
	model.apply("leave")
	if not save():
		model.apply("enter")
		_page("The evening has not been saved",warning+"\n\nYou can try again, stay, or go up without the latest changes.")
		_option("Try again and go up",leave)
		_option("Go up without saving",_depart)
		_close("Stay in the lane")
		return
	_depart()

func _depart():
	active = false
	_forget_session()
	model.data.active = false
	game.hud.close_all()
	world = null
	game.route()

func decorate(room: Node3D):
	# Called for the campaign's own apartment: the way down, and what was brought up.
	if not (room.get_meta("checkpoint_room","") == "apartment"): return
	var marker := Marker3D.new()
	marker.name = "LaneCoat"
	marker.position = Vector3(6.6,0,-7.7)
	marker.set_meta("action_id","lane_enter")
	marker.set_meta("label","Coat · go down to Lantern Lane")
	marker.add_to_group("interactables")
	room.add_child(marker)
	var kit := "res://assets/third_party/kenney_furniture_kit/gltf/"
	var goods := {"home_lamp":["lampRoundFloor.glb",Vector3(-1.9,0,-4.0),2.3],"home_plant":["pottedPlant.glb",Vector3(2.0,0,-10.2),2.6],
		"home_rug":["rugRound.glb",Vector3(1.6,0.02,1.4),3.0],"home_radio":["radio.glb",Vector3(4.9,1.41,-3.3),1.6]}
	for id in goods:
		if not model.owns(id): continue
		var item: Node3D = load(kit+goods[id][0]).instantiate()
		item.name = "Brought_"+id
		item.position = goods[id][1]
		item.scale = Vector3.ONE*float(goods[id][2])
		room.add_child(item)
		if id == "home_plant": item.rotation.z = 0.12
		if id == "home_lamp":
			var glow := OmniLight3D.new()
			glow.position = goods[id][1]+Vector3(0.3,1.6,0.2)
			glow.light_color = Color("ffc98a")
			glow.light_energy = 1.1
			glow.omni_range = 4.5
			glow.set_meta("scenic_fill",true)
			room.add_child(glow)

func dress():
	if not is_instance_valid(game.player) or not is_instance_valid(game.player.visual): return
	var hues := {"scarf":Color("d8cbb0"),"jacket":Color("2f4468")}
	for slot in Model.SLOTS:
		var id: String = model.data.wearing[slot]
		for mesh in game.player.visual.find_children("*","MeshInstance3D",true,false):
			var name_ := str(mesh.name)
			var mine: bool = name_.begins_with("Scarf") if slot == "scarf" else (name_.begins_with("MidnightJacket") or name_.begins_with("JacketSleeve"))
			if not mine: continue
			for i in mesh.mesh.get_surface_count():
				var mat = mesh.get_surface_override_material(i)
				if mat == null: mat = mesh.mesh.surface_get_material(i)
				if not mat is StandardMaterial3D: continue
				if not mesh.has_meta("own_color%d" % i): mesh.set_meta("own_color%d" % i,mat.albedo_color)
				var target_: Color = mesh.get_meta("own_color%d" % i) if id == "" else Color(str(Model.item(id).color))
				if mat.albedo_color.is_equal_approx(target_): continue
				if mat.get_meta("lane_dressed",false): mat.albedo_color = target_
				else:
					var copy: StandardMaterial3D = mat.duplicate()
					copy.set_meta("illustrated_owned",true)
					copy.set_meta("lane_dressed",true)
					copy.albedo_color = target_
					mesh.set_surface_override_material(i,copy)

func refresh():
	if not active: return
	var text := "%d moments" % model.data.moments
	if not carrying.is_empty(): text += "   ·   Carrying %s for %s" % [ITEM_NAMES[carrying.item],PLACE_NAMES[carrying.to]]
	if not walk.is_empty(): text += "   ·   Biscuit: %d of 3 bits of news" % walk.read.size()
	if not quest.is_empty(): text += "   ·   "+("Drains cleared: %d of 3" if quest.id == "flood" else "Lamps remembered: %d of 4") % quest.found.size()
	game.hud.objective.text = text
	game.hud.objective.show()

func earn(activity: String) -> String:
	var paid: bool = not model.done(activity)
	model.apply("complete",activity)
	save()
	refresh()
	if not paid: return ""
	foley.play("coin")
	var amount := int(content().earn[activity])
	return "+%d %s" % [amount,"moment" if amount == 1 else "moments"]

# --- panels ---------------------------------------------------------------
func _page(title: String, prose: String):
	var hud = game.hud
	hud.clear()
	hud.modal.show()
	if notice_left > 0.0:
		notice_left = 0.0
		say("")
	game.touch.cancel_input()
	game.player.set_controls_enabled(false)
	# Beside the picture, not over it: the street keeps acting on the left.
	var wide: float = 500.0 if float(hud.settings.get("text_scale",1.0)) <= 1.25 else 620.0
	hud.layout_mode = "lane"
	hud.modal.custom_minimum_size.x = wide
	hud.content.get_parent().custom_minimum_size.x = wide-60
	if title != "": hud.text(title,26)
	if prose != "": hud.text(prose,21)
	for child in hud.content.get_children(): child.custom_minimum_size.x = wide-76

func _option(label: String, callback: Callable, enabled := true) -> Button:
	var b: Button = game.hud.button(label,callback)
	b.disabled = not enabled
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not game.hud.get_viewport().gui_get_focus_owner() in game.hud.footer.get_children() and enabled: b.grab_focus()
	return b

func _row(label: String, callback: Callable, enabled := true) -> Button:
	# Long lists scroll with the text so large type never pushes choices off screen.
	var b := Button.new()
	b.text = label
	b.disabled = not enabled
	b.custom_minimum_size = Vector2(game.hud.content.get_parent().custom_minimum_size.x-16,48)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.set_meta("base_font_size",19)
	b.add_theme_font_size_override("font_size",int(19*float(game.hud.settings.get("text_scale",1.0))))
	b.pressed.connect(callback)
	game.hud.content.add_child(b)
	return b

func _close(label := "Back to the lane"):
	var b := _option(label+" · Esc / B",func(): game.dispatch("dismiss"))
	for child in game.hud.content.get_children():
		if child is Button and not child.disabled:
			child.grab_focus()
			return
	if game.hud.footer.get_child_count() == 1: b.grab_focus()

func _view(from: Vector3, at: Vector3, fov: float = 44.0):
	# Leave room for the panel: aim slightly right of the subject.
	var side := (at-from).cross(Vector3.UP).normalized()
	world.look(from,at+side*from.distance_to(at)*0.24,0.9,fov)
	game.player.visual.hide()

func _face(who: String):
	var actor: Node3D = world.cast[who]
	var out := actor.global_basis.z.normalized()
	var side := out.cross(Vector3.UP)
	_view(actor.global_position+out*2.35+side*0.35+Vector3(0,1.62,0),actor.global_position+Vector3(0,1.25,0),40.0)
	actor.set_conversation(true,game.player)
	game.conversation_actor = actor

func on_resume():
	# main.gd calls this whenever controls might return to the player.
	if not is_instance_valid(world): return
	world.set_paused(game.hud.pause_active)
	if game.hud.modal_visible(): return
	seated = false
	if arriving >= 0.0: return
	if world.scene_camera.current:
		world.stop_glide()
	game.player.visual.visible = not viewfinder
	(photo_camera if viewfinder else game.player.arm.get_child(0)).current = true
	game.player.set_controls_enabled(true)

func holding_controls() -> bool: return arriving >= 0.0

# --- dispatch -------------------------------------------------------------
func dispatch(action: String, value: Variant = null):
	if action == "lane_enter":
		enter()
		return
	if not active or not is_instance_valid(world) or arriving >= 0.0: return
	match action:
		"lane_cook": show_cooking()
		"lane_talk": show_talk(str(value))
		"lane_shop": show_shop()
		"lane_quest": show_jo()
		"lane_listen": show_listening()
		"lane_camera": lift_camera()
		"lane_water": fill_water()
		"lane_dog": start_walk()
		"lane_sniff": sniff(str(value))
		"lane_gate": end_walk()
		"lane_cat": show_cat(str(value))
		"lane_pick": pick_errand()
		"lane_give": give_errand()
		"lane_drain": clear_drain(int(value))
		"lane_lamp": light_lamp(int(value))
		"lane_stairs": show_ending()
		"lane_notebook": show_notebook()

func handle_input(event: InputEvent) -> bool:
	if not active or game.hud.pause_active or game.hud.modal_visible(): return false
	var back: bool = event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE)
	if opened_on == Engine.get_process_frames(): return event.is_action_pressed("interact")
	if arriving >= 0.0:
		if back or event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
			end_arrival()
			return true
	elif viewfinder:
		if back:
			put_camera_down()
			return true
		if event.is_action_pressed("interact"):
			take_photo()
			return true
	return false

func touch_interact() -> bool:
	if not active or game.hud.modal_visible(): return false
	if arriving >= 0.0: end_arrival()
	elif viewfinder: take_photo()
	else: return false
	return true

func hint() -> Dictionary:
	# {touch label, prompt}; empty when ordinary interaction applies.
	if not active or game.hud.modal_visible(): return {}
	var touch: bool = game.touch.touch_mode
	var pad: bool = game.pad_prompts()
	if arriving >= 0.0: return {"label":"Skip","text":("Tap Skip" if touch else ("A" if pad else "E"))+" · step into the lane"}
	if viewfinder: return {"label":"Photo","text":("Tap Photo · Pause puts it down" if touch else ("A · take it    B · put it down" if pad else "E · take it    Esc · put it down"))}
	return {}

# --- cooking --------------------------------------------------------------
func show_cooking():
	if cooking.is_empty(): cooking = {"step":"choose","count":0}
	if cooking.step == "rinse": world.pose_dish(cooking.dish)
	_draw_cooking("")

func _counter_view(step: String):
	if step in ["rinse","chop"]: _view(Vector3(-3.35,1.92,2.32),Vector3(-4.42,1.02,2.12),46.0)
	elif step in ["heat","stir","taste"]: _view(Vector3(-3.10,2.12,3.05),Vector3(-4.42,1.16,2.78),46.0)
	else: _view(Vector3(-2.35,1.82,3.25),Vector3(-4.75,1.18,2.25),44.0)

func _draw_cooking(prose: String):
	var step: String = cooking.step
	_counter_view(step)
	world.cast.noor.set_conversation(true,game.player)
	game.conversation_actor = world.cast.noor
	var dish: Dictionary = cooking.get("dish",{})
	match step:
		"choose":
			_page("What are we making?","“Pick one,” says Noor. “None of them are difficult. One of them is orange.”")
			for entry in content().dishes: _row(entry.name,func(): _cook("dish",entry))
		"rinse":
			_page(dish.name,prose if prose != "" else dish.intro)
			_option("Rinse the "+dish.chop,func(): _cook("rinse"))
		"chop":
			_page("Chop the "+dish.chop,prose)
			_option("Chop · %d of 4" % (cooking.count+1),func(): _cook("chop"))
			_option("Ask Noor to finish it",func(): _cook("chop","noor"))
		"heat":
			_page("Oil, then "+dish.spice,prose)
			for level in [["low","Low and slow"],["gentle","A gentle crackle"],["high","Properly hot"]]: _option(level[1],func(): _cook("heat",level[0]))
		"stir":
			_page("Everything in",prose)
			_option("Stir · %d of 3" % (cooking.count+1),func(): _cook("stir"))
			_option("Let it look after itself",func(): _cook("stir","rest"))
		"taste":
			_page("Taste it",prose)
			_option("More lemon",func(): _cook("taste","lemon"))
			_option("A pinch of salt",func(): _cook("taste","salt"))
			if model.owns("paprika"): _option("Your smoked paprika",func(): _cook("taste","paprika"))
			_option("Leave it alone",func(): _cook("taste","leave"))
		"serve":
			_page("Who's it for?",prose)
			_option("Take a bowl to "+VISITOR_NAMES[model.plan().visitor],func(): _cook("serve","visitor"))
			_option("Leave one on the shelter step",func(): _cook("serve","shelter"))
			_option("Sit down and eat it",func(): _cook("serve","yourself"))
	_close("Noor will keep an eye on it" if step != "choose" else "Back to the lane")

func _cook(act: String, value: Variant = null):
	var dish: Dictionary = cooking.get("dish",{})
	match act:
		"dish":
			cooking = {"step":"rinse","count":0,"dish":value}
			world.pose_dish(value)
			_draw_cooking("")
		"rinse":
			foley.play("rinse")
			cooking.step = "chop"
			_draw_cooking("Cold water, then the board. Noor moves the radio out of splashing distance.")
		"chop":
			foley.play("chop")
			cooking.count = 4 if value == "noor" else cooking.count+1
			world.cook("chop",7 if cooking.count >= 4 else cooking.count*2)
			var lines := ["Uneven. Noor says uneven is texture.","Your hands have worked out what they're doing. You let them.","Nearly. The knife has a rhythm if you don't listen for it.",""]
			if cooking.count >= 4:
				cooking.step = "heat"
				cooking.count = 0
				_draw_cooking("The board's clear. The pan is waiting, and so is a spoon of %s." % dish.spice)
			else: _draw_cooking(lines[cooking.count-1])
		"heat":
			foley.play("sizzle")
			world.cook("heat",["low","gentle","high"].find(value))
			world.cook("pour")
			cooking.step = "stir"
			_draw_cooking(str(content().heat[value]).format({"spice":dish.spice}))
		"stir":
			foley.play("stir")
			world.cook("stir")
			cooking.count = 3 if value == "rest" else cooking.count+1
			if cooking.count >= 3:
				cooking.step = "taste"
				_draw_cooking("Noor holds out a spoon with a hand under it, the way you do for someone you expect to see again.")
			else: _draw_cooking(["Round the edges first.","It thickens. Somebody across the lane opens a window, about the smell."][cooking.count-1])
		"taste":
			cooking.step = "serve"
			world.cook("serve")
			_draw_cooking(content().taste[value])
		"serve":
			foley.play("serve")
			var again: bool = model.done("cook")
			var paid := earn("cook")
			var visitor: String = model.plan().visitor
			if value == "visitor": _face(visitor)
			elif value == "shelter": _view(Vector3(-6.4,1.7,-8.6),Vector3(-10.0,1.0,-11.2),46.0)
			var text: String = str(content().bowls[value]).format({"name":VISITOR_NAMES[visitor]})
			_page(dish.name,text+("\n\n"+content().cook_again if again else "")+("\n\n"+paid if paid != "" else ""))
			cooking = {}
			_close()

# --- people ---------------------------------------------------------------
func show_talk(who: String):
	if not world.cast.has(who): return
	_face(who)
	_page(who.capitalize(),content().talk[who][model.plan().talk])
	if who == "noor": _option("Cook something",show_cooking)
	if who == "ada": _option("Look at the cart",show_shop)
	_close()

func show_listening():
	var who: String = model.plan().visitor
	var arc: Dictionary = content().listening[who]
	_face(who)
	var beat: int = model.data.heard[who]
	if model.done("listen") or beat >= arc.beats.size():
		_page(arc.name,content().listen_done if beat >= arc.beats.size() else "You've had tonight's conversation. Neither of you is in a hurry to replace it.")
		_option("Sit for a while",func(): sit())
		_close()
		return
	var part: Dictionary = arc.beats[beat]
	_page(arc.name,part.scene+"\n\n“"+part.line+"”")
	for option in part.options:
		_option(option[0],func():
			model.apply("heard",who)
			var paid := earn("listen")
			_page(arc.name,option[1]+("\n\n"+paid if paid != "" else ""))
			_option("Sit for a while",func(): sit())
			_close()
		)
	_close()

func sit():
	# A view with nothing to do in it.
	game.end_character_conversation()
	seated = true
	_page("","The lane goes on being the lane.")
	world.look(Vector3(3.9,1.35,-11.5),Vector3(-2.6,2.7,-25.0),1.8,52.0)
	game.player.visual.hide()
	_close("Get up when you like")

func show_jo():
	_face("jo")
	var id: String = model.plan().quest
	var entry: Dictionary = content().quests[id]
	if not quest.is_empty():
		_page("Jo",entry.start+"\n\n“Take your time,” says Jo. “It's an emergency, not a race.”")
		_option("Let Jo handle the rest",func():
			_finish_quest()
			game.dispatch("dismiss")
			say("“I'll finish up,” says Jo, very seriously, and shuts one eye to do it.")
		)
		_close()
		return
	if model.done("quest"):
		_page("Jo",content().talk.jo[model.plan().talk])
		_option("Imagine it again",start_quest)
	else:
		_page(entry.title,entry.ask)
		_option("I'll help",start_quest)
		_option("Just say hello",func():
			_page("Jo",content().talk.jo[model.plan().talk])
			_close()
		)
	_option("Stand under the umbrella for a bit",func():
		game.end_character_conversation()
		seated = true
		_page("","It isn't raining under here. It may not be raining out there, either. You both check.")
		world.look(Vector3(3.5,1.5,9.6),Vector3(-1.2,2.1,-9.0),1.8,52.0)
		game.player.visual.hide()
		_close("Step out when you like")
	)
	_close()

# --- imagination quests ---------------------------------------------------
func start_quest():
	var id: String = model.plan().quest
	quest = {"id":id,"found":[],"work":{}}
	if id == "flood": world.begin_flood()
	else: world.begin_lamplighter()
	world.style_new()
	foley.play("lamp" if id == "lamplighter" else "drain")
	refresh()
	game.dispatch("dismiss")
	say(content().quests[id].start,14.0)

func clear_drain(index: int):
	if quest.get("id") != "flood" or index in quest.found: return
	quest.work[index] = quest.work.get(index,0)+1
	foley.play("leaves")
	if quest.work[index] < 3:
		world.clear_drain(index,quest.work[index],quest.found.size())
		say(["An armful of leaves. The water notices.","Nearly. Something in there gurgles, politely."][quest.work[index]-1])
		return
	quest.found.append(index)
	world.clear_drain(index,3,quest.found.size())
	foley.play("drain")
	_quest_step(3)

func light_lamp(index: int):
	if quest.get("id") != "lamplighter" or index in quest.found: return
	quest.found.append(index)
	world.set_lamp(index,1.0)
	world.remove_target("lane_lamp",index)
	foley.play("lamp")
	_quest_step(4)

func _quest_step(total: int):
	var entry: Dictionary = content().quests[quest.id]
	refresh()
	if quest.found.size() < total:
		say(entry.steps[quest.found.size()-1])
		return
	var last: String = entry.steps[total-1]
	_finish_quest()
	var paid := earn("quest")
	_page(entry.title,last+"\n\n"+entry.end+("\n\n"+paid if paid != "" else ""))
	_close()

func _finish_quest():
	quest = {}
	world.end_quest()
	refresh()

# --- shelter --------------------------------------------------------------
func fill_water():
	foley.play("rinse")
	world.fill_water()
	var paid := earn("water")
	say(content().water+("  "+paid if paid != "" else ""))

func show_cat(id: String):
	var cat: Node3D = world.animals[id]
	cat.attend(game.player)
	var from: Vector3 = cat.global_position+(game.player.global_position-cat.global_position).normalized()*1.25
	_view(Vector3(from.x,0.72,from.z),cat.global_position+Vector3(0,0.24,0),42.0)
	foley.play("purr")
	var paid := earn("cat")
	_page(id,content().cat[id][model.plan().cat]+("\n\n"+paid if paid != "" else ""))
	_close()

func start_walk():
	if not walk.is_empty(): return
	walk = {"read":[]}
	foley.play("lead")
	world.animals.Biscuit.follow = game.player
	world.remove_target("lane_dog",null)
	for spot in [["lamp",Vector3(-4.6,0,-5.6)],["tree",Vector3(5.9,0,-9.8)],["canal",Vector3(3.9,0,-18.6)]]:
		world.target("lane_sniff",spot[1],"Let Biscuit read the news",spot[0]).add_to_group("lane_walk")
	world.target("lane_gate",Vector3(-6.9,0,-11.9),"Take Biscuit home").add_to_group("lane_walk")
	refresh()
	say(content().dog.ask)

func sniff(id: String):
	if walk.is_empty() or id in walk.read: return
	walk.read.append(id)
	world.remove_target("lane_sniff",id)
	world.animals.Biscuit.eat()
	foley.play("lead")
	refresh()
	say(content().dog.sniffs[id])

func end_walk():
	if walk.is_empty(): return
	var went: bool = not walk.read.is_empty()
	walk = {}
	for node in get_tree().get_nodes_in_group("lane_walk"): node.queue_free()
	var dog: Node3D = world.animals.Biscuit
	dog.follow = null
	dog.goal = dog.perches[0]
	dog.moving = true
	world.target("lane_dog",Vector3(-7.1,0,-11.4),"Biscuit · a walk?")
	foley.play("lead")
	refresh()
	if not went:
		say("Biscuit was only checking you meant it.")
		return
	var paid := earn("dog_walk")
	say(content().dog.home+("  "+paid if paid != "" else ""))

# --- errands --------------------------------------------------------------
func _offer_errand():
	if model.done("errand"): return
	var errand: Dictionary = model.plan().errand
	world.target("lane_pick",world.errand_spot(errand.from),errand.ask).add_to_group("lane_errand")

func pick_errand():
	if not carrying.is_empty() or model.done("errand"): return
	carrying = model.plan().errand
	for node in get_tree().get_nodes_in_group("lane_errand"): node.queue_free()
	foley.play("door" if carrying.from in ["blue_door","window"] else "paper")
	game.player.visual.attach_prop("errand",world.errand_prop(carrying.item),Transform3D(Basis.IDENTITY,Vector3(0,-0.05,0.08)))
	world.target("lane_give",world.errand_spot(carrying.to),"Deliver "+ITEM_NAMES[carrying.item]).add_to_group("lane_errand")
	refresh()
	say(carrying.take)

func give_errand():
	if carrying.is_empty(): return
	var text: String = carrying.give
	foley.play("door" if carrying.to in ["blue_door","window"] else "paper")
	var held = game.player.visual.get_attached_prop("errand")
	if is_instance_valid(held): held.queue_free()
	carrying = {}
	for node in get_tree().get_nodes_in_group("lane_errand"): node.queue_free()
	var paid := earn("errand")
	say(text+("  "+paid if paid != "" else ""),12.0)

# --- shop, notebook, ending -----------------------------------------------
func show_shop(chosen := "", note := ""):
	# After choosing something the cart stays where it was: same row, same focus.
	_face("ada")
	_page("Ada's cart","You have %d moments. Nothing here sells out." % model.data.moments)
	var again: Button
	for entry in content().shop:
		var id: String = entry.id
		if model.owns(id):
			if entry.kind == "wear":
				var worn: bool = model.data.wearing[entry.slot] == id
				_row(entry.name+(" · wearing it (take off)" if worn else " · put it on"),func():
					model.apply("wear",{"slot":entry.slot,"id":"" if worn else id})
					foley.play("paper")
					dress()
					save()
					show_shop(id)
				)
			else: _row(entry.name+" · yours" if entry.kind != "kindness" else entry.name+" · given",func(): pass,false)
			if id == chosen:
				again = game.hud.content.get_child(-1)
				if note != "":
					game.hud.text(note,18)
					game.hud.content.get_child(-1).custom_minimum_size.x = again.custom_minimum_size.x
			continue
		var short: int = int(entry.cost)-model.data.moments
		_row("%s · %d%s" % [entry.name,entry.cost," (%d to go)" % short if short > 0 else ""],func(): buy(id),short <= 0)
	_close()
	if again != null: _return_to(again)

func _return_to(row: Button):
	var rows: Array = game.hud.content.get_children()
	var at := rows.find(row)
	# A given or owned thing cannot be chosen again; rest on its nearest neighbour.
	for step in rows.size():
		for i in [at+step,at-step]:
			if i >= 0 and i < rows.size() and rows[i] is Button and not rows[i].disabled:
				rows[i].grab_focus()
				await get_tree().process_frame
				await get_tree().process_frame
				# Show what was bought, but never leave the highlight out of sight.
				for shown in [row,rows[i]]: if is_instance_valid(shown) and shown.is_inside_tree(): game.hud.content.get_parent().ensure_control_visible(shown)
				return

func buy(id: String):
	if not model.apply("buy",id): return
	foley.play("coin")
	dress()
	save()
	refresh()
	if id == "lamp_bulb": world.note_purchase(model.snapshot())
	show_shop(id,Model.item(id).note)

func show_notebook():
	_page("Notebook","Evening %d · %d moments in your pocket, %d found so far." % [model.data.evening,model.data.moments,model.data.earned])
	var did: Array = []
	for id in model.data.tonight: did.append(content().did[id])
	game.hud.text("Tonight you "+_list(did)+"." if not did.is_empty() else content().quiet_evening,19)
	if model.data.fares > 0: game.hud.text("Bus fares left in the jar: %d" % model.data.fares,19)
	if not model.data.photos.is_empty():
		game.hud.text("Photographs · kept only on this device",22)
		for i in range(model.data.photos.size()-1,-1,-1):
			var photo: Dictionary = model.data.photos[i]
			var file := photo_path(photo.serial)
			if FileAccess.file_exists(file):
				var image := Image.load_from_file(file)
				if image != null:
					var picture := TextureRect.new()
					picture.texture = ImageTexture.create_from_image(image)
					picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					picture.custom_minimum_size = Vector2(400,225)
					game.hud.content.add_child(picture)
			game.hud.text(content().photo_nothing if photo.subject == "nothing" else content().photos[photo.subject],18)
	for child in game.hud.content.get_children(): if child is Label: child.custom_minimum_size.x = game.hud.content.get_parent().custom_minimum_size.x-16
	_close()

func _list(items: Array) -> String:
	if items.size() < 2: return "" if items.is_empty() else str(items[0])
	return ", ".join(items.slice(0,-1))+" and "+str(items[-1])

func show_ending():
	var did: Array = []
	for id in model.data.tonight: did.append(content().did[id])
	_page("Upstairs",("Tonight you "+_list(did)+"." if not did.is_empty() else content().quiet_evening)+"\n\n"+model.plan().line)
	world.look(Vector3(1.8,2.7,15.6),Vector3(-1.2,1.9,-12.0),1.4,54.0)
	game.player.visual.hide()
	_option("Go up, and let the evening end",func():
		model.apply("next_evening")
		leave()
	)
	_option("Sleep, then another evening here",func():
		model.apply("next_evening")
		save()
		game.hud.close_all()
		game.route()
		begin_arrival()
	)
	_close("Stay out a little longer")

# --- photographs ----------------------------------------------------------
func photo_path(serial: int) -> String: return path.get_base_dir()+"/lane_photos/%d.jpg" % serial

func lift_camera():
	if viewfinder: return
	viewfinder = true
	opened_on = Engine.get_process_frames()
	var player = game.player
	photo_camera = Camera3D.new()
	photo_camera.name = "Viewfinder"
	photo_camera.fov = 42.0
	photo_camera.position = Vector3(0,1.58,0)
	player.add_child(photo_camera)
	photo_camera.current = true
	player.visual.hide()
	frame_layer = CanvasLayer.new()
	frame_layer.layer = 1
	var frame := Control.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.draw.connect(func():
		var box := frame.get_rect().grow_individual(-150,-96,-150,-120)
		for corner in [box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)]:
			var inward := Vector2(signf(box.get_center().x-corner.x),signf(box.get_center().y-corner.y))
			for arm in [Vector2(46*inward.x,0),Vector2(0,46*inward.y)]: frame.draw_line(corner,corner+arm,Color(1,0.96,0.86,0.9),3.0)
	)
	frame_layer.add_child(frame)
	add_child(frame_layer)
	say("Mira's spare camera. Walk anywhere with it; it only keeps what you point it at.")

func put_camera_down(restore := true):
	if not viewfinder: return
	viewfinder = false
	if is_instance_valid(frame_layer): frame_layer.queue_free()
	if is_instance_valid(photo_camera): photo_camera.queue_free()
	if restore and is_instance_valid(game.player):
		game.player.visual.show()
		game.player.arm.get_child(0).current = true
		say("")

func seen_subject() -> String:
	# The nearest-to-centre thing that is really in view, not merely in that direction.
	var best := "nothing"
	var best_score := 1.0
	var from := photo_camera.global_position
	var forward := -photo_camera.global_basis.z
	var subjects: Dictionary = world.subjects()
	for id in subjects:
		var to: Vector3 = subjects[id][0]-from
		if to.length() > float(subjects[id][1]): continue
		var small: bool = world.cast.has(id) or world.animals.has(id)
		var score := forward.angle_to(to)/deg_to_rad(15.0 if small else 18.0)-(0.25 if small else 0.0)
		if score >= best_score: continue
		var reach := minf(to.length(),45.0)
		var ray := PhysicsRayQueryParameters3D.create(from,from+to.normalized()*reach)
		# Lane edges are invisible; a photograph should not know about them.
		ray.exclude = [game.player.get_rid()]+world.unseen
		var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty() and hit.position.distance_to(from+to.normalized()*reach) > 1.3: continue
		best = id
		best_score = score
	return best

func take_photo():
	if not viewfinder or taking: return
	taking = true
	var subject := seen_subject()
	foley.play("shutter")
	model.apply("photo",subject)
	var serial: int = model.data.photo_serial
	if DisplayServer.get_name() != "headless":
		# One frame without the interface, kept small and only on this device.
		var layers := [game.hud,game.touch,frame_layer]
		for layer in layers: layer.visible = false
		await RenderingServer.frame_post_draw
		var image: Image = game.get_viewport().get_texture().get_image()
		for layer in layers: if is_instance_valid(layer): layer.visible = true
		image.resize(PHOTO_SIZE.x,PHOTO_SIZE.y,Image.INTERPOLATE_BILINEAR)
		DirAccess.make_dir_recursive_absolute(photo_path(serial).get_base_dir())
		image.save_jpg(photo_path(serial),0.86)
		DirAccess.remove_absolute(photo_path(serial-Model.MAX_PHOTOS))
	taking = false
	if not active: return
	var paid := earn("photo")
	say((content().photo_nothing if subject == "nothing" else content().photos[subject])+("  "+paid if paid != "" else ""))

func _process(delta: float):
	if not active or not is_instance_valid(world) or not is_instance_valid(game.player): return
	if game.hud.pause_active: return
	if arriving >= 0.0:
		arriving += delta
		if arriving >= ARRIVAL_SECONDS: end_arrival()
	if viewfinder and is_instance_valid(photo_camera):
		photo_camera.rotation = Vector3(game.player.arm.rotation.x+0.16,game.player.pivot.rotation.y,0)
	if notice_left > 0.0 and not game.hud.modal_visible():
		notice_left -= delta
		if notice_left <= 0.0: say("")
	# Browser tabs close without asking: keep the player's place as they walk.
	save_clock += delta
	if save_clock > 12.0:
		save_clock = 0.0
		if game.player.global_position.distance_to(saved_place) > 1.5: save()
