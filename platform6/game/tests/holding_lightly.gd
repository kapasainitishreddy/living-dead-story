extends SceneTree
var passed := 0
var failed := 0

func check(ok: bool, note: String):
 if ok: passed += 1
 else: failed += 1; printerr("FAIL: " + note)

func find_button(game, label: String) -> Button:
 for section in [game.hud.footer, game.hud.content]:
  for item in section.get_children():
   if item is Button and item.text == label: return item
 return null

func tap(game, label: String) -> bool:
 var key := find_button(game,label)
 check(key != null and not key.disabled,"available: "+label)
 if key == null or key.disabled: return false
 key.pressed.emit()
 return true

func _initialize(): call_deferred("run")

func run():
 var game = load("res://main.tscn").instantiate()
 game.save_path = "user://holding_lightly_test_campaign.json"
 game.journey_save_path = "user://holding_lightly_test_journey.json"
 root.add_child(game)
 await process_frame
 var before = [game.model.snapshot(),game.journey.model.snapshot()]
 check(not game.journey.eligible(),"disposable fresh save, campaign not complete")
 game.show_pause()
 if not tap(game,"Play Holding Lightly"): quit(1); return
 check(game.hud.modal_visible() and not game.hud.pause_active and not game.player.enabled,"direct fresh-save preview owns input")
 if not tap(game,"Notice the urge to refresh"): quit(1); return
 if not tap(game,"Put one follow-up on tomorrow's list"): quit(1); return
 if not tap(game,"Set the bag under the seat"): quit(1); return
 var view = game.hud.content.get_node_or_null("RafiCarriageMoment")
 check(view != null and view.step == 1 and view.camera.current,"actual viewport follows the bag")
 view._process(0.1)
 var bag_position: Vector3 = view.bag.position
 if not tap(game,"Look out with Rafi"): quit(1); return
 check(view.step == 1 and view.bag.position == bag_position and view.cues == 1,"fast second input waits without snapping or triggering Foley")
 for tick in 22: view._process(0.1)
 check(view.step == 2 and view.cues == 2 and view.bag.position.is_equal_approx(view.FLOOR_BAG),"queued input runs after placement")
 for tick in 19: view._process(0.1)
 if not tap(game,"Watch the kitchen window"): quit(1); return
 var story = game.journey.holding_episode
 check(story.prose.text.contains("red towel") and story.prose.text.contains("follow-up") and story.prose.text.contains("no job reply"),"window and follow-up choices have authored consequences")
 if not tap(game,"Read the sources and story lessons"): quit(1); return
 if not tap(game,"Return to the game"): quit(1); return
 check(not game.hud.modal_visible() and game.player.enabled,"return restores normal controls")
 check(before == [game.model.snapshot(),game.journey.model.snapshot()],"campaign and Journey state unchanged")
 check(not FileAccess.file_exists(game.save_path) and not FileAccess.file_exists(game.journey_save_path),"no save written")
 game.show_pause()
 if not tap(game,"Play Holding Lightly"): quit(1); return
 var quiet: Dictionary = game.audio.levels.duplicate(true)
 quiet["reduced_motion"] = true
 quiet["effects"] = 0.0
 game.audio.apply_settings(quiet)
 if not tap(game,"Notice the urge to refresh"): quit(1); return
 if not tap(game,"Ask a friend to walk to the station with him"): quit(1); return
 if not tap(game,"Set the bag under the seat"): quit(1); return
 if not tap(game,"Look out with Rafi"): quit(1); return
 if not tap(game,"Listen to the wheels"): quit(1); return
 story = game.journey.holding_episode
 check(story.scene.arrival_announced and story.scene.cues == 0,"instant compositions and no Foley with reduced motion and effects off")
 check(story.prose.text.contains("Inez is waiting") and story.prose.text.contains("sound twice"),"alternate ending honors company and the rail")
 if not tap(game,"Read the sources and story lessons"): quit(1); return
 if not tap(game,"Play again"): quit(1); return
 check(find_button(game,"Notice the urge to refresh") != null,"replay resets the optional story")
 var esc := InputEventKey.new()
 esc.physical_keycode = KEY_ESCAPE
 esc.pressed = true
 game._unhandled_input(esc)
 check(not game.hud.modal_visible(),"Escape leaves the replay without writing")
 game.journey.show_passenger_stories()
 if not tap(game,"Play Holding Lightly"): quit(1); return
 if not tap(game,"Return to the game"): quit(1); return
 check(find_button(game,"Read the featured story") != null,"shelf entry returns to the shelf")
 await create_timer(0.35).timeout
 game.queue_free()
 await process_frame
 print("HOLDING LIGHTLY: %d passed, %d failed" % [passed,failed])
 quit(1 if failed else 0)
