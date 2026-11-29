extends SceneTree
var passed := 0
var failed := 0

func expect(ok: bool, note: String):
 if ok: passed += 1
 else: failed += 1; printerr("FAIL: "+note)

func button(container, label: String):
 for n in container.get_children():
  if n is Button and n.text == label: return n
 return null

func _initialize(): call_deferred("run")

func run():
 var game = load("res://main.tscn").instantiate()
 game.save_path="user://rafi_window_only_campaign.json"
 game.journey_save_path="user://rafi_window_only_journey.json"
 root.add_child(game)
 await process_frame
 var helper=load("res://tests/journey_runtime.gd").new()
 var seed=helper.completed_campaign("sleep")
 helper.free()
 expect(game.model.restore(seed),"disposable completed campaign")
 game.route(); game.dispatch("journey_enter")
 var before = [game.model.snapshot(),game.journey.model.snapshot()]
 var world_camera = root.get_camera_3d()
 var nominal: Dictionary = game.audio.levels.duplicate(true)
 nominal["reduced_motion"]=false; nominal["master"]=0.8; nominal["effects"]=0.75
 game.audio.apply_settings(nominal)
 game.journey.show_passenger_episode("rafi",1,1)
 var enter = button(game.hud.content,"Step into the carriage with Rafi")
 expect(enter!=null,"Rafi's second episode includes the optional playable moment")
 if not enter: quit(1); return
 enter.pressed.emit()
 var v = game.hud.content.get_child(0)
 expect(v is SubViewportContainer and v.camera.current and v.view.world_3d != root.world_3d,"own world and dedicated camera")
 expect(root.get_camera_3d() == world_camera,"gameplay camera unchanged")
 expect(v.rig.character_id == "rafi" and is_instance_valid(v.rig.skeleton),"canonical Rafi rig")
 expect(v.carry.is_finite() and v.carry.y > 0.28 and v.carry.y < 1.45,"bag carried by a standing person's real hand")
 expect(v.action.has_focus() and v.step == 0,"starts on gesture, never autoplay")
 for key in v.clips:
  var stream: AudioStreamWAV = v.clips[key]
  var data := stream.data
  var peak := 0
  for i in range(0,data.size(),2): peak = maxi(peak,absi(data.decode_s16(i)))
  expect(peak>500 and peak<12000 and data.decode_s16(0)==0 and data.decode_s16(data.size()-2)==0,"quiet nonempty PCM, silent edges: "+str(key))
 var button1 = v.action
 var initial: Vector3 = v.camera.position
 button1.pressed.emit()
 expect(v.step == 1 and v.camera.position.is_equal_approx(initial) and v.cues == 1,"gesture cues canvas and starts camera without jump")
 v._process(0.1); v._process(0.1)
 var moving: Vector3 = v.camera.position
 expect(moving != initial and moving != v.FROM[1],"camera eases rather than cuts")
 game.hud.show_pause(game.model.snapshot().settings)
 var paused_age: float = v.age
 v._process(0.1)
 expect(v.age == paused_age and not v.is_visible_in_tree() and not v.sound.playing,"pause freezes shot and silences Foley")
 game.hud.resume_pause()
 for i in 20: v._process(0.1)
 expect(v.bag.position.is_equal_approx(v.FLOOR_BAG) and v.camera.position.is_equal_approx(v.FROM[1]),"bag rests under seat in its own insert shot")
 expect(not v.camera.is_position_behind(v.bag.global_position) and v.camera.position.distance_to(v.bag.global_position)<3.1,"bag insert faces its subject")
 button1.pressed.emit()
 for i in 18: v._process(0.1)
 await process_frame
 await process_frame
 var kitchen = v.lamps.get_node("KitchenPlate")
 var ray: Vector3 = kitchen.global_position-v.camera.global_position
 var at_glass: Vector3 = v.camera.global_position + ray*((-1.48-v.camera.global_position.z)/ray.z)
 expect(v.view.size.x>200 and v.view.size.y>=160 and v.camera.is_position_in_frustum(kitchen.global_position),"kitchen detail fits the final viewport")
 expect(at_glass.y>0.87 and at_glass.y<2.27 and at_glass.x>-0.56 and at_glass.x<1.25 and v.rig.rotation.y < -2.0,"sightline crosses a real opening while Rafi turns toward the kitchen")
 expect(v.step == 2 and v.cues == 2 and v.camera.position.is_equal_approx(v.FROM[2]) and not button1.visible,"choice opens distinct final window shot with soft rail cue")
 expect(v.caption.text.contains("red towel") and not v.caption.text.contains("offer"),"small ordinary observation; no result awarded")
 var back = button(game.hud.footer,"Back to Tuesday's part")
 expect(back != null and back.has_focus(),"ending leaves focus on Back")
 back.pressed.emit()
 expect(button(game.hud.footer,"Read the other reply")!=null,"Back restores the exact selected reading branch")
 await process_frame
 expect(not is_instance_valid(v),"story navigation disposes private viewport and audio")
 var prefs: Dictionary = game.audio.levels.duplicate(true)
 var quiet: Dictionary = prefs.duplicate(true)
 quiet["reduced_motion"]=true; quiet["master"]=0.0
 game.audio.apply_settings(quiet)
 game.journey.show_rafi_window(1,-1)
 var still=game.hud.content.get_child(0)
 var street: float = still.lamps.position.x
 still.action.pressed.emit()
 expect(still.bag.position.is_equal_approx(still.FLOOR_BAG) and still.camera.position.is_equal_approx(still.FROM[1]),"reduced motion sets instantaneous static composition")
 still._process(0.1)
 expect(still.lamps.position.x == street and still.cues == 0 and still.sound.volume_db <= -79.0,"no street drift and master mute")
 quiet["master"]=0.7; quiet["effects"]=0.0
 game.audio.apply_settings(quiet)
 still.action.pressed.emit()
 expect(not still.rail.playing and still.cues==0,"effects mute prevents rail cue")
 game.audio.apply_settings(prefs)
 game.dispatch("dismiss")
 expect(not game.hud.modal_visible() and root.get_camera_3d()==world_camera,"dismiss returns directly to carriage")
 expect(before == [game.model.snapshot(),game.journey.model.snapshot()],"no campaign, Journey, journal or visit mutation")
 game.queue_free()
 await process_frame
 print("RAFI WINDOW: %d passed, %d failed" % [passed,failed])
 quit(1 if failed else 0)
