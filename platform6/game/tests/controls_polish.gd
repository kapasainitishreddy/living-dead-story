extends SceneTree
var game
var passed := 0
var failed := 0
func _initialize(): call_deferred("run")

func check(ok: bool, message: String):
 if ok: passed += 1
 else: failed += 1; printerr("FAIL: "+message)

func key(code: Key, down: bool):
 var event := InputEventKey.new()
 event.keycode = code
 event.physical_keycode = code
 event.pressed = down
 root.push_input(event,true)

func tap(code: Key):
 key(code,true)
 key(code,false)

func accept_controller():
 for down in [true,false]:
  var e := InputEventJoypadButton.new()
  e.button_index = JOY_BUTTON_A
  e.pressed = down
  root.push_input(e,true)

func choose(label: String):
 for item in game.hud.footer.get_children():
  if item is Button and item.visible and item.text == label: item.pressed.emit(); return
 check(false,"Button missing: "+label)

func finger(button: Control, down: bool, index: int):
 var e := InputEventScreenTouch.new()
 e.index = index
 e.pressed = down
 e.position = button.get_global_rect().get_center()
 root.push_input(e,true)

func run():
 root.size = Vector2i(1280,720)
 game = load("res://main.tscn").instantiate()
 game.save_path = "user://controls_polish_campaign.json"
 game.journey_save_path = "user://controls_polish_journey.json"
 root.add_child(game)
 await process_frame
 game.show_pause()
 choose("Play Holding Lightly")
 choose("Notice the urge to refresh")
 choose("Put one follow-up on tomorrow's list")
 choose("Set the bag under the seat")
 choose("Look out with Rafi")
 tap(KEY_ENTER)
 accept_controller()
 check(game.hud.modal_visible() and not game.journey.holding_episode.is_queued_for_deletion(),"fast repeated keyboard and controller accept cannot exit the carriage")
 if game.hud.modal_visible():
  await create_timer(3.5).timeout
  var active := root.gui_get_focus_owner() as Button
  check(active != null and active.text == "Watch the kitchen window","first narrative action owns focus after arrival")
  tap(KEY_ESCAPE)
  check(not game.hud.modal_visible(),"deliberate Escape still exits")
 game.journey.show_passenger_stories()
 await process_frame
 await process_frame
 var first = game.hud.content.get_child(2)
 check(first is Button and first.text=="Play Holding Lightly","real in-body story button")
 var scroll = game.hud.content.get_parent()
 var point: Vector2 = first.get_global_rect().get_center()
 finger(first,true,4)
 var drag := InputEventScreenDrag.new()
 drag.index = 4
 drag.position = point - Vector2(0,65)
 drag.relative = Vector2(0,-65)
 root.push_input(drag,true)
 finger(first,false,4)
 await process_frame
 check(scroll.scroll_vertical>0 and not is_instance_valid(game.journey.holding_episode),"swiping over a shelf choice scrolls instead of activating it")
 scroll.scroll_vertical = 0
 await process_frame
 finger(first,true,3)
 finger(first,false,3)
 check(is_instance_valid(game.journey.holding_episode) and not game.journey.holding_episode.is_queued_for_deletion(),"secondary touch activates a visible, scroll-clipped story button")
 if game.hud.modal_visible(): game.dispatch("dismiss")
 if game.hud.modal_visible(): game.dispatch("dismiss")
 var player = game.player
 player.pivot.rotation.y = TAU-0.45
 player.arm.rotation.x = 0.43
 player.reset_view()
 check(absf(angle_difference(player.pivot.rotation.y,0))>0.3,"reset begins without snapping")
 player.orbit_reset.pause()
 player.orbit_reset.custom_step(0.12)
 check(absf(angle_difference(player.pivot.rotation.y,0)) < 0.43 and not is_zero_approx(angle_difference(player.pivot.rotation.y,0)),"reset eases along the shortest angle")
 player.orbit_reset.play()
 player.look_by(Vector2(24,0))
 var after: float = player.pivot.rotation.y
 await create_timer(0.45).timeout
 check(is_equal_approx(player.pivot.rotation.y,after),"new look input cancels reset tween")
 player.set_preferences({"reduced_motion": true,"sensitivity":1.0})
 player.reset_view()
 check(absf(angle_difference(player.pivot.rotation.y,0)) < 0.001 and is_equal_approx(player.arm.rotation.x,-0.22),"reduced motion keeps reset immediate")
 game.audio.shutdown()
 game.queue_free()
 await process_frame
 print("CONTROLS POLISH: %d passed, %d failed" % [passed,failed])
 quit(0 if failed==0 else 1)
