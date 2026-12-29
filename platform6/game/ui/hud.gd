extends CanvasLayer
const SoftTheme = preload("res://ui/soft_theme.gd")
const UiScale = preload("res://ui/ui_scale.gd")
signal choice(action, value)
signal dismissed
signal settings_changed(settings)
signal pause_requested
signal quit_requested
var root: Control
var modal: PanelContainer
var story_scrim: ColorRect
var content: VBoxContainer
var footer: VBoxContainer
var prompt: Label
var title: Label
var notice: Label
var controls: Label
var subtitle: Label
var objective: Label
var settings = {}
var authored = {}
var fair_authored = {}
var paper_authored = {}
var orchard_authored = {}
var home_authored = {}
var return_authored = {}
var kitchen_authored = {}
var pause_active := false
var paused_context = {}
var holding: Control
const HEADING_SIZES := [22,15,16]
const HEADING_TOPS := [24.0,60.0,88.0,116.0]
const PAUSE_BUTTON_ROOM := 94.0 # the touch Pause button stays reachable above a side panel
var layout_mode := "center"
var footer_scroll: ScrollContainer
var prompt_sides := Vector2(120,120) # room kept for the touch circle and buttons
var pause_width := 108.0
var heading_floor := INF # top of the touch circle
var pause_choice := "" # where the pause menu's focus returns after a sub-page
var panel_shown := false
var panel_fade: Tween
var touch_layout := false
var touch_choices: Dictionary = {}
var touch_read_finger := -1
var touch_scroll: ScrollContainer
var touch_mouse_guard := 0
func _ready():
	authored = JSON.parse_string(FileAccess.get_file_as_string("res://data/chapter.json"))
	if FileAccess.file_exists("res://data/fair.json"):
		fair_authored = JSON.parse_string(FileAccess.get_file_as_string("res://data/fair.json"))
	if FileAccess.file_exists("res://data/paper.json"):
		paper_authored = JSON.parse_string(FileAccess.get_file_as_string("res://data/paper.json"))
	if FileAccess.file_exists("res://data/orchard.json"):
		orchard_authored = JSON.parse_string(FileAccess.get_file_as_string("res://data/orchard.json"))
	if FileAccess.file_exists("res://data/kitchen.json"):
		kitchen_authored = JSON.parse_string(FileAccess.get_file_as_string("res://data/kitchen.json"))
	if FileAccess.file_exists("res://data/home.json"):
		home_authored = JSON.parse_string(FileAccess.get_file_as_string("res://data/home.json"))
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = SoftTheme.build()
	add_child(root)
	title = Label.new()
	title.position = Vector2(38,24)
	title.add_theme_font_size_override("font_size",22)
	root.add_child(title)
	controls = Label.new()
	controls.position = Vector2(38,60)
	controls.text = "WASD / left stick · Move    Mouse / right stick · Look    E / A · Interact    R · Reset view    Esc / P / Menu · Pause"
	controls.add_theme_font_size_override("font_size",15)
	root.add_child(controls)
	prompt = Label.new()
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.position = Vector2(-330,-90)
	prompt.size = Vector2(660,45)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(prompt)
	notice = Label.new()
	notice.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	notice.offset_left = 38
	notice.offset_right = -38
	notice.offset_top = -48
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(notice)
	subtitle = Label.new()
	subtitle.position = Vector2(38,88)
	subtitle.add_theme_font_size_override("font_size",16)
	root.add_child(subtitle)
	objective = Label.new()
	objective.name = "StoryObjective"
	objective.position = Vector2(38, 116)
	objective.size = Vector2(930, 62)
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective.set_meta("base_font_size", 17)
	objective.add_theme_font_size_override("font_size", 17)
	root.add_child(objective)
	story_scrim = ColorRect.new()
	story_scrim.color = Color(0.026,0.039,0.061,0.81)
	story_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	story_scrim.hide()
	root.add_child(story_scrim)
	story_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal = PanelContainer.new()
	modal.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	modal.position = Vector2(-360,-245)
	modal.custom_minimum_size = Vector2(720,0)
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.055,0.085,0.13,0.97)
	style.corner_radius_top_left = 18
	style.corner_radius_top_right = 18
	style.corner_radius_bottom_left = 18
	style.corner_radius_bottom_right = 18
	style.content_margin_left = 30
	style.content_margin_right = 30
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	modal.add_theme_stylebox_override("panel",style)
	root.add_child(modal)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",12)
	var scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(680,250)
	# Never a focus stop: it would swallow the D-pad between choices and settings.
	scroll.focus_mode = Control.FOCUS_NONE
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var layout = VBoxContainer.new()
	layout.add_theme_constant_override("separation",12)
	modal.add_child(layout)
	layout.add_child(scroll)
	footer = VBoxContainer.new()
	footer.add_theme_constant_override("separation",10)
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Many choices at large text on a small screen scroll; they never leave it.
	footer_scroll = ScrollContainer.new()
	footer_scroll.focus_mode = Control.FOCUS_NONE
	footer_scroll.follow_focus = true
	footer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(footer_scroll)
	footer_scroll.add_child(footer)
	scroll.add_child(content)
	for overlay_label in [title, controls, subtitle, objective, notice, prompt]:
		overlay_label.add_theme_color_override("font_outline_color", Color(0.025,0.045,0.065,0.96))
		overlay_label.add_theme_constant_override("outline_size", 5)
	modal.hide()
func clear():
	cancel_touch_choices()
	layout_mode = "center"
	modal.position.x = -360
	modal.custom_minimum_size.x = 720
	content.custom_minimum_size.x = 0
	content.get_parent().custom_minimum_size.x = 680
	modal.position.y = -245
	content.get_parent().custom_minimum_size.y = 250
	content.get_parent().scroll_vertical = 0
	footer_scroll.scroll_vertical = 0
	for child in footer.get_children():
		footer.remove_child(child)
		child.queue_free()
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
func text(value: String, size_: int = 23):
	var label = Label.new()
	label.text = value
	label.custom_minimum_size.x = 650
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.set_meta("base_font_size",size_)
	label.add_theme_font_size_override("font_size",int(size_*settings.get("text_scale",1.0)))
	content.add_child(label)
func button(label: String, callback: Callable):
	var b = Button.new()
	b.text = label.replace(" · Esc / B","").replace(" · Enter / A","") if touch_layout else label
	b.custom_minimum_size.y = 52
	b.set_meta("base_font_size",19)
	b.add_theme_font_size_override("font_size",int(19*settings.get("text_scale",1.0)))
	b.pressed.connect(callback)
	footer.add_child(b)
	return b
func opening_prose(id: String, snapshot: Dictionary) -> String:
	var entry = authored.dialogues.get(id, authored.get("local_dialogues", {}).get(id, {}))
	var prose: String = entry.get("text", "")
	if snapshot.is_empty(): return prose
	for callback in authored.get("callbacks", {}).get(id, []):
		if callback.choice_id in snapshot.choice_history: prose += "\n\n" + callback.text
	return prose
func show_dialogue(id: String, snapshot: Dictionary = {}):
	var data = authored.dialogues.get(id,authored.get("local_dialogues",{}).get(id,{}))
	if data.is_empty(): return
	clear()
	modal.show()
	layout_mode = "cinematic"
	modal.custom_minimum_size.x = max(720.0, get_viewport().get_visible_rect().size.x - 76)
	content.get_parent().custom_minimum_size.x = modal.custom_minimum_size.x - 60
	text(data.title,28)
	text(opening_prose(id, snapshot))
	var first
	for option in data.choices:
		var b = button(option.label,func(): choice.emit(option.action,option.get("value",null)))
		if first == null: first = b
	button("Back · Esc / B",func(): close_modal(); dismissed.emit())
	if id in ["train_window", "breakfast_postcard"] and settings.get("text_scale",1.0) <= 1.25:
		layout_mode = "everyday"
		modal.custom_minimum_size.x = 520
		content.get_parent().custom_minimum_size.x = 460
		for child in content.get_children(): child.custom_minimum_size.x = 460
	first.grab_focus()
func close_modal():
	if pause_active:
		resume_pause()
	else: modal.hide()
func close_all():
	cancel_touch_choices()
	pause_active = false
	paused_context = {}
	if is_instance_valid(holding): holding.queue_free()
	modal.hide()
func resume_pause():
	clear()
	pause_active = false
	if not paused_context.is_empty():
		for item in paused_context.body:
			holding.remove_child(item)
			content.add_child(item)
		for item in paused_context.buttons:
			holding.remove_child(item)
			footer.add_child(item)
		modal.show()
		var focus = paused_context.focus
		if is_instance_valid(focus): call_deferred("restore_focus",focus)
		content.get_parent().scroll_vertical = paused_context.scroll
		modal.position.y = paused_context.get("modal_y", -245)
		content.get_parent().custom_minimum_size.y = paused_context.get("body_height", 250)
		layout_mode = paused_context.get("layout_mode", "center")
		modal.custom_minimum_size.x = paused_context.get("panel_width", 720)
		content.get_parent().custom_minimum_size.x = paused_context.get("body_width", 680)
		paused_context = {}
		if is_instance_valid(holding): holding.queue_free()
	else: modal.hide()
	dismissed.emit()

func modal_visible() -> bool: return modal.visible
func set_prompt(value: String): prompt.text = value
func set_control_mode(touch_mode: bool):
	touch_layout = touch_mode
	controls.text = "Touch circle · Walk    Drag right side · Look    Interact · Nearby object    Pause · Choices and settings" if touch_mode else "WASD / left stick · Move    Mouse / right stick · Look    E / A · Interact    R · Reset view    Esc / P / Menu · Pause"
func set_chapter(data: Dictionary):
	objective.visible = data.get("campaign_chapter", "platform_six") == "platform_six"
	if objective.visible:
		objective.text = authored.get("objectives", {}).get(data.checkpoint_id, "")
		if data.checkpoint_id == "overlook": objective.text += " · %d / 3 noticed" % data.inspected_landmark_ids.size()
	title.text = "STILL HERE / PLATFORM 6 · " + str(data.checkpoint_id).replace("_"," ").capitalize()
	if data.get("campaign_chapter","") == "the_small_fair":
		title.text = "THE UNFINISHED FAIR · " + str(data.fair_checkpoint).replace("_"," ").capitalize()
	if data.get("campaign_chapter", "") == "paper_sky":
		title.text = "A SKY THAT FITS THROUGH THE DOOR · " + str(data.paper_checkpoint).capitalize()
	if data.get("campaign_chapter", "") == "night_kitchen":
		title.text = "A PLACE BEFORE A TASK · " + str(data.kitchen_checkpoint).capitalize()
	if data.get("campaign_chapter", "") == "quiet_orchard":
		title.text = "THE QUIET ORCHARD · " + str(data.orchard_checkpoint).capitalize()
	if data.get("campaign_chapter", "") == "return_platform":
		title.text = "THE RETURN PLATFORM · " + str(data.return_checkpoint).capitalize()
	if data.get("campaign_chapter", "") == "still_here":
		title.text = "STILL HERE · " + str(data.home_checkpoint).capitalize()
func show_notice(message: String): notice.text = message
func apply_settings(value: Dictionary):
	settings = value.duplicate(true)
	for node in root.find_children("*","Control",true,false):
		if node.has_meta("base_font_size"):
			node.add_theme_font_size_override("font_size",int(node.get_meta("base_font_size")*settings.text_scale))
			if node is OptionButton: node.get_popup().add_theme_font_size_override("font_size",int(node.get_meta("base_font_size")*settings.text_scale))
	if subtitle: subtitle.visible = settings.subtitles
	_stack_heading()
	prompt.add_theme_font_size_override("font_size",int(23*settings.text_scale))
	notice.add_theme_font_size_override("font_size",int(17*settings.text_scale))
func _stack_heading():
	# Title, controls, sound caption and objective follow the chosen text size
	# too, each starting where the previous one ends. At 1x nothing moves.
	var scale_: float = settings.get("text_scale",1.0)
	title.add_theme_font_size_override("font_size",int(HEADING_SIZES[0]*minf(scale_,1.4)))
	controls.add_theme_font_size_override("font_size",int(HEADING_SIZES[1]*minf(scale_,1.4)))
	subtitle.add_theme_font_size_override("font_size",int(HEADING_SIZES[2]*scale_))
	_place_heading()
func tight() -> bool:
	# A phone held sideways: little height, so nothing may stack that need not.
	return touch_layout and get_viewport().get_visible_rect().size.y < 600.0
func _place_heading():
	# The heading keeps to the picture: it narrows beside a panel and steps aside
	# when there is no room, instead of running on underneath.
	if root == null or not is_inside_tree(): return
	var view := get_viewport().get_visible_rect().size
	var scale_: float = settings.get("text_scale",1.0)
	var width := view.x-76.0-(PAUSE_BUTTON_ROOM+72.0 if touch_layout else 0.0)
	var shown := true
	if modal.visible:
		var beside := modal.position.x-38.0-24.0
		if tight() and layout_mode == "lane": beside -= pause_width+12.0
		if beside >= 300.0: width = minf(width,beside)
		else: shown = modal.position.y >= 60.0+HEADING_TOPS[3]*scale_
	# At large text on a phone the walking hints give way; Pause > Controls has them.
	controls.visible = not modal.visible and not (tight() and scale_ > 1.25)
	var quiet_caption: bool = modal.visible and tight()
	var y: float = HEADING_TOPS[0]
	var labels := [title,controls,subtitle,objective]
	for i in labels.size():
		var label: Label = labels[i]
		label.modulate.a = 1.0 if shown and not (quiet_caption and label == subtitle) else 0.0
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.position.y = y
		label.size = Vector2(minf(width,930.0*maxf(1.0,scale_*0.8)) if label == objective else width,0)
		if not label.visible or label.text.is_empty():
			if i > 1: continue
		var step: float = (HEADING_TOPS[i+1]-HEADING_TOPS[i])*minf(scale_,1.4) if i < 3 else 0.0
		if label == controls and not label.visible: continue
		if label == subtitle and quiet_caption: continue
		y += maxf(step,label.get_minimum_size().y+(2.0 if label.get_line_count() > 1 else 0.0))
	# Two tasks at once at the largest text: the sound caption waits its turn.
	if tight() and shown and not quiet_caption and subtitle.visible and y > heading_floor:
		subtitle.modulate.a = 0.0
		objective.position.y = subtitle.position.y
func show_puzzle(data: Dictionary):
	clear()
	modal.show()
	layout_mode = "shore"
	# Leave the actual shore visible to the left of the choice panel.
	modal.position = Vector2(220, -245)
	modal.custom_minimum_size.x = 385
	content.get_parent().custom_minimum_size.x = 340
	content.get_parent().custom_minimum_size.y = 150
	text("Frame the shore", 26)
	text("Keep the lighthouse, arch and stars in one picture. Change the view and look at what fits.", 20)
	text("Noticed %d / 3" % data.inspected_landmark_ids.size(), 17)
	for child in content.get_children(): child.custom_minimum_size.x = 330
	var first
	var labels = ["Closer to the lighthouse", "Closer to the arch", "Step back"]
	for i in range(3):
		var b = button(("• " if i == int(data.overlook_alignment) else "") + labels[i],func(): choice.emit("preview_alignment",i))
		if i == int(data.overlook_alignment): first = b
	button("Keep this framing", func(): choice.emit("align", int(data.overlook_alignment)))
	button("Assist · frame for me",func(): choice.emit("assist",null))
	button("Back · Esc / B",func(): close_modal(); dismissed.emit())
	first.grab_focus()
func show_pause(value: Dictionary):
	if not pause_active:
		if modal.visible:
			paused_context = {"body":content.get_children(),"buttons":footer.get_children(),"focus":get_viewport().gui_get_focus_owner(),"scroll":content.get_parent().scroll_vertical,"modal_y":modal.position.y,"body_height":content.get_parent().custom_minimum_size.y,"layout_mode":layout_mode,"panel_width":modal.custom_minimum_size.x,"body_width":content.get_parent().custom_minimum_size.x}
			holding = Control.new()
			holding.hide()
			root.add_child(holding)
			for item in paused_context.body:
				content.remove_child(item)
				holding.add_child(item)
			for item in paused_context.buttons:
				footer.remove_child(item)
				holding.add_child(item)
		pause_active = true
	clear()
	modal.show()
	layout_mode = "tall" # only as tall as its choices
	text("Take your time",28)
	var first = button("Resume · Esc / B",func(): resume_pause())
	button("Controls · keyboard and controller",show_controls)
	button("Settings",func(): show_settings(value))
	button("Start a new journey · keeps a backup",func(): choice.emit("reset",null))
	button("Quit to desktop",func(): quit_requested.emit())
	for item in footer.get_children():
		if pause_choice != "" and item.text.begins_with(pause_choice): first = item
	pause_choice = ""
	first.grab_focus()
func back_to_pause(value: Dictionary, from: String):
	pause_choice = from
	# The game adds this place's own choices to the menu; ask it, when it is there.
	if pause_requested.get_connections().is_empty(): show_pause(value)
	else: pause_requested.emit()
	pause_choice = ""
func show_settings(value: Dictionary):
	clear()
	modal.show()
	layout_mode = "tall"
	var edited = value.duplicate(true)
	text("Settings",26)
	for key in ["text_scale","sensitivity","master","music","effects","ambience"]:
		var row = HBoxContainer.new()
		content.add_child(row)
		var label = Label.new()
		label.text = key.replace("_"," ").capitalize()
		label.custom_minimum_size.x = 230
		label.set_meta("base_font_size",19)
		label.add_theme_font_size_override("font_size",int(19*settings.get("text_scale",1.0)))
		row.add_child(label)
		var slider = HSlider.new()
		slider.custom_minimum_size.x = 250
		slider.min_value = 0 if key in ["master","music","effects","ambience"] else 0.5
		slider.max_value = 1 if key in ["master","music","effects","ambience"] else 2
		slider.step = 0.05
		slider.value = edited.get(key,edited.effects)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.custom_minimum_size.y = 52 if touch_layout else 34
		row.add_child(slider)
		var amount = Label.new()
		amount.custom_minimum_size.x = 60+34*settings.get("text_scale",1.0)
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		amount.text = "%d%%" % roundi(slider.value*100)
		amount.set_meta("base_font_size",19)
		amount.add_theme_font_size_override("font_size",int(19*settings.get("text_scale",1.0)))
		row.add_child(amount)
		slider.value_changed.connect(func(v): edited[key] = v; amount.text = "%d%%" % roundi(v*100); settings_changed.emit(edited))
		slider.focus_entered.connect(func(): label.modulate = SoftTheme.AMBER; amount.modulate = SoftTheme.AMBER)
		slider.focus_exited.connect(func(): label.modulate = Color.WHITE; amount.modulate = Color.WHITE)
		slider.draw.connect(func(): if slider.has_focus(): slider.draw_style_box(slider.get_theme_stylebox("focus","Button"),Rect2(Vector2(-6,0),slider.size+Vector2(12,0))))
		slider.gui_input.connect(func(event):
			# One press of the D-pad is a step you can hear; keys keep fine steps.
			if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT]:
				slider.value += 0.1 if event.button_index == JOY_BUTTON_DPAD_RIGHT else -0.1
				slider.accept_event()
		)
	for key in ["subtitles","reduced_motion"]:
		var toggle = CheckButton.new()
		toggle.text = key.replace("_"," ").capitalize()
		toggle.set_meta("base_font_size",19)
		toggle.add_theme_font_size_override("font_size",int(19*settings.get("text_scale",1.0)))
		toggle.button_pressed = edited[key]
		toggle.toggled.connect(func(v): edited[key] = v; settings_changed.emit(edited))
		content.add_child(toggle)
	var graphics = OptionButton.new()
	graphics.set_meta("base_font_size",19)
	graphics.add_theme_font_size_override("font_size",int(19*settings.get("text_scale",1.0)))
	graphics.get_popup().add_theme_font_size_override("font_size",int(19*settings.get("text_scale",1.0)))
	for tier in ["low","medium","high"]: graphics.add_item(tier.capitalize())
	graphics.selected = ["low","medium","high"].find(edited.graphics)
	graphics.item_selected.connect(func(i): edited.graphics = ["low","medium","high"][i]; settings_changed.emit(edited))
	content.add_child(graphics)
	var back = button("Back",func(): back_to_pause(edited,"Settings"))
	var first_setting = content.find_children("*","HSlider",true,false)[0]
	# A pad or keyboard lands on the first setting; a finger has no use for it.
	if touch_layout: back.grab_focus()
	else: first_setting.grab_focus()

func show_arrival(checkpoint: String):
	clear()
	modal.show()
	layout_mode = "cinematic"
	modal.custom_minimum_size.x = max(720.0, get_viewport().get_visible_rect().size.x - 76)
	content.get_parent().custom_minimum_size.x = modal.custom_minimum_size.x - 60
	var descriptions = {"platform":"Central Station. Amber light pools beneath the roof. Platform 6 waits.","passenger":"The city slips past the carriage windows. Someone has left room beside them.","overlook":"Moonlight opens a path across the sea. You can explore at your own pace.","return_train":"The warm carriage waits where you left it. There is toast on the table."}
	text(checkpoint.replace("_"," ").capitalize(),28)
	text(descriptions.get(checkpoint,"A new moment is waiting."))
	var continue_button = button("Continue · Enter / A",func(): close_modal(); dismissed.emit())
	continue_button.grab_focus()

func set_subtitle(value: String):
	subtitle.text = value
	subtitle.visible = settings.get("subtitles",true)

func _process(delta):
	touch_mouse_guard = maxi(0,touch_mouse_guard - 1)
	var viewport_size = get_viewport().get_visible_rect().size
	var notice_height = max(48,notice.get_minimum_size().y + 12)
	notice.offset_top = -notice_height
	notice.offset_bottom = -12
	# Centred on the screen when it can be, always clear of the touch controls.
	var wing: float = maxf(prompt_sides.x,prompt_sides.y)
	if viewport_size.x-wing*2.0 < 420.0: prompt.position.x = prompt_sides.x
	else: prompt.position.x = wing
	prompt.size = Vector2(viewport_size.x-prompt.position.x-(prompt_sides.y if prompt.position.x < wing else wing),0)
	prompt.position.y = viewport_size.y - notice_height - prompt.size.y - 20
	story_scrim.visible = modal.visible and layout_mode == "story"
	if modal.visible: _fit_panel(viewport_size,delta)
	# A notice waits behind a panel that would cover it, and is there afterwards.
	notice.modulate.a = 0.0 if modal.visible and modal.get_global_rect().intersects(notice.get_global_rect()) else 1.0
	_place_heading()
	if modal.visible and not panel_shown and not settings.get("reduced_motion",false):
		if panel_fade: panel_fade.kill()
		modal.modulate.a = 0.0
		panel_fade = create_tween()
		panel_fade.tween_property(modal,"modulate:a",1.0,0.16)
	elif modal.visible and settings.get("reduced_motion",false): modal.modulate.a = 1.0
	panel_shown = modal.visible

func _fit_panel(viewport_size: Vector2, delta: float):
	var scroll = content.get_parent()
	var widest := viewport_size.x-24.0
	if modal.custom_minimum_size.x > widest:
		modal.custom_minimum_size.x = widest
		scroll.custom_minimum_size.x = widest-60.0
		for child in content.get_children(): child.custom_minimum_size.x = minf(child.custom_minimum_size.x,widest-76.0)
	if touch_layout:
		for item in footer.get_children()+content.get_children():
			if item is BaseButton: item.custom_minimum_size.y = maxf(item.custom_minimum_size.y,UiScale.TOUCH_HEIGHT)
	var room: float = viewport_size.y-85.0
	var under_pause: bool = layout_mode == "lane" and touch_layout and not tight()
	if under_pause: room -= PAUSE_BUTTON_ROOM-10.0
	# Words keep at least a readable strip; choices take what they need of the rest.
	var words: float = content.get_combined_minimum_size().y+4.0
	# A list of choices in the body, such as destinations, gets half the panel.
	var list: bool = content.get_children().any(func(item): return item is BaseButton)
	var strip: float = 90.0 if layout_mode in ["story","shore","cinematic"] else maxf(90.0,room*(0.5 if list else 0.34))
	if layout_mode in ["lane","tall"]: strip = minf(strip,words)
	var choices: float = footer.get_combined_minimum_size().y
	footer_scroll.custom_minimum_size.y = ceilf(minf(choices,maxf(120.0,room-strip)))
	var available: float = room-footer_scroll.custom_minimum_size.y
	var maximum_body = 450 if layout_mode in ["story","lane","tall"] else (320 if layout_mode == "shelf" else (150 if layout_mode in ["shore", "cinematic"] else 250))
	# These panels are only as tall as their words, so the picture stays in view.
	if layout_mode in ["lane","tall"]: available = minf(available,words)
	scroll.custom_minimum_size.y = clamp(available,0 if layout_mode in ["lane","tall"] else 90,maximum_body)
	# Containers grow for long choices, but don't shrink when a previous panel
	# was wider/taller. Refit after the content and scrolling budget changes.
	modal.reset_size()
	if layout_mode == "cinematic":
		modal.position = Vector2((viewport_size.x - modal.size.x) * 0.5, max(12.0, viewport_size.y - modal.size.y - 38))
	elif layout_mode in ["shore", "everyday", "lane"]:
		modal.position = Vector2(max(12.0, viewport_size.x - modal.size.x - 28), (viewport_size.y - modal.size.y) * 0.5)
		if under_pause: modal.position.y = maxf(modal.position.y,PAUSE_BUTTON_ROOM)
	else: modal.position = (viewport_size - modal.size) * 0.5
	var stick = Input.get_axis("look_up","look_down")
	if abs(stick) > 0.2: scroll.scroll_vertical += int(stick * delta * 600)

func panel_choices() -> Array:
	var found := []
	for section in [content,footer]:
		for item in section.find_children("*","Control",true,false):
			if (item is BaseButton and not item.disabled or item is Slider) and item.is_visible_in_tree(): found.append(item)
	return found

func recover_focus() -> bool:
	# A click on empty space or a rebuilt panel can leave nothing focused; the
	# next direction pressed picks the panel up again instead of doing nothing.
	# Confirm never does, and authored scenes hold focus back on purpose.
	if layout_mode == "story": return false
	var held := get_viewport().gui_get_focus_owner()
	if held != null and modal.is_ancestor_of(held): return false
	var choices := panel_choices()
	if choices.is_empty(): return false
	choices[0].grab_focus()
	return true

func touch_choice_at(point: Vector2) -> Button:
	for section in [footer,content]:
		if not section.get_parent().get_global_rect().has_point(point): continue
		for item in section.get_children():
			if item is Button and not item.disabled and item.is_visible_in_tree() and item.get_global_rect().has_point(point): return item
	return null

func _input(event):
	# Godot's mouse emulation follows only the primary touch. Handle authored
	# choices directly so a second finger can choose while the first is held.
	if event is InputEventMouseButton and event.device < 0 and touch_mouse_guard > 0:
		get_viewport().set_input_as_handled()
		return
	if not modal.visible: return
	for action in ["ui_up","ui_down","ui_left","ui_right","ui_focus_next"]:
		if event.is_action_pressed(action) and recover_focus():
			get_viewport().set_input_as_handled()
			return
	if event is InputEventScreenTouch:
		if event.pressed:
			var button_ := touch_choice_at(event.position)
			if button_ != null:
				touch_choices[event.index] = {"button":button_,"origin":event.position}
				button_.modulate = Color("e5c58c")
				button_.grab_focus()
				touch_mouse_guard = 2
				get_viewport().set_input_as_handled()
				return
			if touch_read_finger < 0 and content.get_parent().get_global_rect().has_point(event.position):
				touch_read_finger = event.index
				touch_scroll = content.get_parent()
				touch_mouse_guard = 2
				get_viewport().set_input_as_handled()
		elif touch_choices.has(event.index):
			var button_: Button = touch_choices[event.index].button
			touch_choices.erase(event.index)
			touch_mouse_guard = 2
			get_viewport().set_input_as_handled()
			if is_instance_valid(button_):
				button_.modulate = Color.WHITE
				if not event.canceled and touch_choice_at(event.position) == button_: button_.pressed.emit()
		elif event.index == touch_read_finger:
			touch_read_finger = -1
			touch_mouse_guard = 2
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if touch_choices.has(event.index):
			var contact: Dictionary = touch_choices[event.index]
			var button_: Button = contact.button
			if is_instance_valid(button_) and (button_.get_parent() == content or footer_scroll.size.y < footer.size.y-1.0) and touch_read_finger < 0 and absf(event.position.y-contact.origin.y) > 14.0:
				button_.modulate = Color.WHITE
				touch_choices.erase(event.index)
				touch_read_finger = event.index
				touch_scroll = button_.get_parent().get_parent()
			else:
				touch_mouse_guard = 2
				get_viewport().set_input_as_handled()
				return
		if event.index == touch_read_finger:
			touch_scroll.scroll_vertical -= int(event.relative.y)
			touch_mouse_guard = 2
			get_viewport().set_input_as_handled()
	if event.is_action_pressed("ui_page_down") or event.is_action_pressed("ui_page_up"):
		content.get_parent().scroll_vertical += 180 if event.is_action_pressed("ui_page_down") else -180
		get_viewport().set_input_as_handled()

func cancel_touch_choices():
	for contact in touch_choices.values():
		var button_: Button = contact.button
		if is_instance_valid(button_): button_.modulate = Color.WHITE
	touch_choices.clear()
	touch_read_finger = -1

func _notification(what):
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: cancel_touch_choices()

func show_controls():
	clear()
	modal.show()
	layout_mode = "tall"
	text("Controls",28)
	var by_hand := func(): text("WASD / arrows or left stick: walk\nMouse or right stick: look around\nE / A: interact with the labelled nearby object\nEnter / A: choose; arrows / D-pad: change choice\nR / right-stick click: reset your view\nEsc / B: back; P / Menu: pause even during a conversation\nPageUp / PageDown, wheel or right stick: read long text\nIn Settings: up / down picks a setting, left / right changes it",20)
	var by_touch := func(): text("Touch: use the left circle to walk and drag the right side to look. Tap Interact near an object; Pause and Reset view stay within reach. Tap dialogue choices to continue or Back to leave.",18)
	# Whichever the player is using comes first.
	for part in ([by_touch,by_hand] if touch_layout else [by_hand,by_touch]): part.call()
	text("Walk toward a label until the interaction prompt appears. There is no timer. The viewing marker also offers Assist. In Settings, Reduced motion keeps your chosen camera angle and quiets decorative movement.",18)
	var back = button("Back to pause",func(): back_to_pause(settings,"Controls"))
	back.grab_focus()

func restore_focus(focus: Control):
	# A player can back out again before deferred focus restoration runs.
	if is_instance_valid(focus) and focus.is_inside_tree() and focus.is_visible_in_tree() and modal.visible:
		focus.grab_focus()

func show_fair_dialogue(id: String, snapshot: Dictionary):
	var entry = fair_authored.get("dialogues",{}).get(id,{})
	if entry.is_empty(): return
	clear()
	modal.show()
	text(entry.title,28)
	var prose: String = entry.text
	if id == "fair_arrival": prose += "\n\n" + fair_authored.get("camera_callbacks",{}).get(snapshot.camera_choice,"")
	if id == "fair_result": prose = fair_authored.get("outcomes",{}).get(snapshot.fair.outcome,"") + "\n\n" + prose
	if id == "fair_complete": prose = fair_authored.get("departures",{}).get(snapshot.fair.departure,"") + "\n\n" + prose
	text(prose)
	var first
	for option in entry.choices:
		var b = button(option.label,func(): choice.emit(option.action,option.get("value",null)))
		if first == null: first = b
	button("Back to exploring · Esc / B",func(): close_modal(); dismissed.emit())
	if id == "fair_complete": button("Continue through the conservatory door", func(): choice.emit("begin_paper", null))
	if first != null: first.grab_focus()

func show_fair_config(snapshot: Dictionary, page: String = "main"):
	clear()
	modal.show()
	text("Boats with opinions",28)
	text("Rudder: %s · Sail: %s · Route: %s\nOne winding press. No timer, tapping or rank advantage." % [snapshot.fair.rudder,snapshot.fair.sail,snapshot.fair.mode],18)
	var first
	if page == "main":
		first = button("Set rudder",func(): choice.emit("fair_config","rudder"))
		button("Fold a paper sail",func(): choice.emit("fair_config","sail"))
		button("Operate, watch or work together",func(): choice.emit("fair_config","mode"))
		button("Wind and release",func(): choice.emit("release_boat",null))
	else:
		var values = {"rudder":["left","straight","right"],"sail":["triangle","square","folded"],"mode":["operate","watch","cooperate"]}
		var captions = {"left":"Left ←","straight":"Straight ↑","right":"Right →","triangle":"Triangle · catches the current","square":"Square · steady and broad","folded":"Folded · quick small sail","operate":"I'll release the boat","watch":"Mira releases; I'll watch","cooperate":"Mira and I set it together"}
		for value in values.get(page,[]):
			var b = button(captions[value],func(): choice.emit("set_" + ("race_mode" if page == "mode" else page),value))
			if first == null: first = b
		button("Back to boat setup",func(): choice.emit("fair_config","main"))
	button("Back to exploring · Esc / B",func(): close_modal(); dismissed.emit())
	if first != null: first.grab_focus()

func show_campaign_handoff():
	show_dialogue("ending")
	button("Continue to the Unfinished Fair",func(): choice.emit("begin_fair",null))
	button("Save and leave",func(): close_modal(); dismissed.emit())

func show_paper_dialogue(id: String, snapshot: Dictionary, shadow_available: bool = true):
	var entry = paper_authored.get("dialogues", {}).get(id, {})
	if entry.is_empty(): return
	clear()
	modal.show()
	text(entry.title, 28)
	var prose: String = entry.text
	if id == "paper_arrival": prose += "\n\n" + paper_authored.get("camera_callbacks", {}).get(snapshot.camera_choice, "")
	if id == "paper_raised":
		var mode_line = {"assemble":"You set the pieces on the rail; Noor holds the string while you raise it.", "direct":"Noor follows the arrangement you chose, setting each piece in its place before raising the rail.", "watch":"Mira and Noor set your chosen pieces on the rail. There is a clear spot beside the lamp to watch."}.get(snapshot.paper.mode, "")
		var fold_line = {"keep":"Mira: ‘Paper has fewer moving parts and is winning.’ Noor keeps the folded boat: ‘It casts a fine shadow.’", "wider":"Mira follows Noor’s wider fold: ‘Now it resembles a boat that has seen a boat.’", "enough":"Mira leaves her folded boat beside the drying rack: ‘A shore career, then.’"}.get(snapshot.paper.fold, "")
		prose = mode_line + "\n\n" + fold_line + "\n\n" + paper_authored.get("star_callbacks", {}).get(snapshot.paper.star, "") + "\n\n" + prose
	if id in ["paper_complete", "paper_inspect"]: prose += "\n\nYour sign: " + str(snapshot.paper.star) + " star · " + str(snapshot.paper.layout).replace("_", " / ") + " · " + str(snapshot.paper.length) + " strings."
	text(prose)
	var first
	for option in entry.choices:
		var b = button(option.label, func(): choice.emit(option.action, option.get("value", null)))
		if first == null: first = b
	if id == "paper_inspect":
		button("Close view of the physical sign", func(): choice.emit("paper_close_view", null))
		if shadow_available: button("Look at its shadow", func(): choice.emit("paper_shadow_view", null))
	button("Back to exploring · Esc / B", func(): close_modal(); dismissed.emit())
	if first != null: first.grab_focus()

func show_paper_config(snapshot: Dictionary, page: String = "main"):
	clear()
	modal.show()
	text("The hanging rail", 28)
	text("Your preview is on the worktable. Every arrangement fits the measured doorway.\n" + str(snapshot.paper.star).capitalize() + " star · " + str(snapshot.paper.length) + " strings · " + str(snapshot.paper.mode), 18)
	var first
	if page == "main":
		first = button("Arrange the shapes", func(): choice.emit("set_paper_mode", "assemble"))
		button("Choose pieces; direct Noor", func(): choice.emit("set_paper_mode", "direct"))
		button("Watch Mira and Noor make it", func(): choice.emit("set_paper_mode", "watch"))
	elif page == "watch":
		text("Name one shape to keep, or leave this preview to Mira and Noor.", 18)
		first = button("Keep the crooked star", func(): choice.emit("set_paper_star", "crooked"))
		button("Keep the clean-cut star", func(): choice.emit("set_paper_star", "clean"))
		button("Keep the empty space", func(): choice.emit("set_paper_star", "empty"))
		button("Their choice · keep the preview", func(): choice.emit("dismiss", null))
	else:
		var values = {"star":["crooked","clean","empty"], "layout":["leaf_boat_star","boat_star_leaf","star_leaf_boat"], "layout_other":["leaf_star_boat","boat_leaf_star","star_boat_leaf"], "length":["short","medium","long"], "fold":["keep","wider","enough"]}
		var labels = {"crooked":"Use Rafi’s crooked star", "clean":"Use Noor’s clean-cut star", "empty":"Leave a space for the rain", "leaf_boat_star":"Leaf · Boat · Star", "boat_star_leaf":"Boat · Star · Leaf", "star_leaf_boat":"Star · Leaf · Boat", "leaf_star_boat":"Leaf · Star · Boat", "boat_leaf_star":"Boat · Leaf · Star", "star_boat_leaf":"Star · Boat · Leaf", "short":"Short strings · a compact sky", "medium":"Medium strings · room to move", "long":"Long strings · a low horizon", "keep":"Keep Mira’s folded boat", "wider":"Try a wider fold", "enough":"We have enough pieces"}
		for value in values.get(page, []):
			var b = button(labels[value], func(): choice.emit("set_paper_" + ("layout" if page == "layout_other" else page), value))
			if first == null: first = b
		if page in ["layout", "layout_other"]: button("Other three arrangements", func(): choice.emit("paper_config", "layout_other" if page == "layout" else "layout"))
	button("Back to the room · Esc / B", func(): close_modal(); dismissed.emit())
	if first != null: first.grab_focus()

func show_kitchen_dialogue(id: String, snapshot: Dictionary):
	var entry = kitchen_authored.get("dialogues", {}).get(id, {})
	if entry.is_empty(): return
	clear()
	modal.show()
	text(entry.title, 28)
	var prose: String = entry.text
	if id in ["kitchen_arrival", "kitchen_camera"]:
		prose += "\n\n" + kitchen_authored.get("camera_callbacks", {}).get(snapshot.camera_choice, "")
	if id == "kitchen_supper":
		prose = kitchen_authored.get("mode_callbacks", {}).get(snapshot.kitchen.mode, "") + "\n\n" + prose
	if id == "kitchen_conversation":
		prose = kitchen_authored.get("exchange_callbacks", {}).get(snapshot.kitchen.exchange, "") + "\n\n" + prose
	if id == "kitchen_complete":
		prose = kitchen_authored.get("departure_callbacks", {}).get(snapshot.kitchen.departure, "") + "\n\n" + prose
	if id == "kitchen_sign":
		prose += "\n\n" + str(snapshot.paper.star).capitalize() + " star · " + str(snapshot.paper.layout).replace("_", " / ") + " · " + str(snapshot.paper.length) + " strings"
	text(prose)
	var first
	for option in entry.choices:
		var b = button(option.label, func(): choice.emit(option.action, option.get("value", null)))
		if first == null: first = b
	button("Back to exploring · Esc / B", func(): close_modal(); dismissed.emit())
	if first != null: first.grab_focus()

func show_orchard_dialogue(snapshot: Dictionary):
	var id = "orchard_arrival" if snapshot.orchard_checkpoint == "arrival" else ("orchard_complete" if snapshot.orchard_checkpoint == "complete" else "orchard_rest_" + str(snapshot.orchard.beat))
	var entry = orchard_authored.get("dialogues", {}).get(id, {})
	if entry.is_empty(): return
	clear()
	modal.show()
	text(entry.title, 28)
	var prose: String = entry.text
	if snapshot.orchard_checkpoint == "arrival":
		prose += "\n\n" + orchard_authored.get("camera_callbacks", {}).get(snapshot.camera_choice, "")
	elif snapshot.orchard_checkpoint == "rest":
		prose += "\n\n" + orchard_authored.get("route_callbacks", {}).get(snapshot.orchard.route, "")
	elif snapshot.orchard_checkpoint == "complete":
		prose += "\n\nChapter Five is complete."
	text(prose)
	var first
	for option in entry.choices:
		var b = button(option.label, func(): choice.emit(option.action, option.get("value", null)))
		if first == null: first = b
	if snapshot.orchard_checkpoint != "arrival":
		button("Look across the orchard", func(): choice.emit("orchard_view", null))
	if snapshot.orchard_checkpoint == "complete":
		button("Continue to the Return Platform", func(): choice.emit("begin_return", null))
		button("Save and leave", func(): choice.emit("orchard_leave", null))
	button("Back to exploring · Esc / B", func(): close_modal(); dismissed.emit())
	if first != null: first.grab_focus()

func show_return_dialogue(snapshot: Dictionary, id: String = ""):
	if return_authored.is_empty() and FileAccess.file_exists("res://data/return.json"):
		return_authored = JSON.parse_string(FileAccess.get_file_as_string("res://data/return.json"))
	if id.is_empty():
		id = "return_selected" if snapshot.return_checkpoint == "farewell" and snapshot.return_state.farewell != "unselected" else "return_" + snapshot.return_checkpoint
	var entry = return_authored.get("dialogues", {}).get(id, {})
	if entry.is_empty(): return
	clear()
	modal.show()
	text(entry.title, 28)
	var prose: String = entry.text
	if id == "return_arrival":
		prose += "\n\n" + return_authored.get("arrival_camera_callbacks", {}).get(snapshot.camera_choice, "")
	if snapshot.return_checkpoint in ["departed", "complete"] and id not in ["return_conductor", "return_jo"]:
		prose = return_authored.get("farewell_callbacks", {}).get(snapshot.return_state.farewell, "") + "\n\n" + prose
		prose += "\n\n" + return_authored.get("camera_callbacks", {}).get(snapshot.camera_choice, "")
	if id == "return_jo":
		var jo_history = "unselected"
		for previous in snapshot.choice_history:
			if previous == "platform_six.dialogue.umbrella_question": jo_history = "umbrella_question"
			elif previous == "platform_six.dialogue.umbrella_quiet": jo_history = "umbrella_quiet"
		prose += "\n\n" + return_authored.get("jo_history_callbacks", {}).get(jo_history, "")
	text(prose)
	# Five equal farewell choices stay visible even at 2x; long prose remains scrollable.
	modal.position.y = -285
	content.get_parent().custom_minimum_size.y = 140
	var first
	for option in entry.get("choices", []):
		var b = button(option.label, func(): choice.emit(option.action, option.get("value", null)))
		if first == null: first = b
	if snapshot.return_checkpoint == "complete":
		button("Continue home", func(): choice.emit("begin_home", null))
		button("Save and leave", func(): choice.emit("return_leave", null))
	button("Back to the platform · Esc / B", func(): close_modal(); dismissed.emit())
	if first != null: first.grab_focus()

func show_home_dialogue(snapshot: Dictionary, id: String = ""):
	if home_authored.is_empty(): return
	clear()
	modal.show()
	if snapshot.home_checkpoint == "complete":
		text("Still Here", 28)
		text(home_authored.get("endings", {}).get(snapshot.home.ending, ""))
		text(home_authored.get("credits", ""), 20)
		text(home_authored.get("availability", ""), 18)
		var first = button("Return to the apartment", func(): choice.emit("dismiss", null))
		button("Look at the room", func(): choice.emit("home_view", null))
		var unavailable = button("Journey Mode · unavailable", func(): pass)
		unavailable.disabled = true
		button("Save and leave", func(): choice.emit("home_leave", null))
		first.grab_focus()
		return
	if id.is_empty():
		id = "home_settled" if snapshot.home_checkpoint == "settled" else ("home_ritual" if snapshot.home.ticket != "unselected" else "home_arrival")
	var entry = home_authored.get("dialogues", {}).get(id, {})
	if entry.is_empty():
		modal.hide()
		return
	text(entry.title, 28)
	var prose: String = entry.text
	if id == "home_arrival": prose += "\n\n" + home_authored.get("camera_callbacks", {}).get(snapshot.camera_choice, "")
	if id == "home_ritual": prose = home_authored.get("ticket_callbacks", {}).get(snapshot.home.ticket, "") + "\n\n" + prose
	if id == "home_settled": prose = home_authored.get("ritual_callbacks", {}).get(snapshot.home.ritual, "") + "\n\n" + prose
	text(prose)
	var first
	for option in entry.get("choices", []):
		var b = button(option.label, func(): choice.emit(option.action, option.get("value", null)))
		if first == null: first = b
	button("Back to the room · Esc / B", func(): choice.emit("dismiss", null))
	button("Save and leave", func(): choice.emit("home_leave", null))
	if first != null: first.grab_focus()

func show_journey_available():
	for child in footer.get_children():
		if child is Button and child.text == "Journey Mode · unavailable":
			child.text = "PLATFORM 6 CONTINUES · Journey Mode"
			child.disabled = false
			for connection in child.pressed.get_connections(): child.pressed.disconnect(connection.callable)
			child.pressed.connect(func(): choice.emit("journey_enter",null))
