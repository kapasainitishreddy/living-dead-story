extends SubViewportContainer
signal shot_settled
const PLACEMENT_END := 1.75
const WINDOW_END := 1.55
# A table-sized carriage set inside the optional story shelf. The player's real
# camera, save model, and Journey station are never moved or replaced.
const FLOOR_BAG := Vector3(-0.67,0.1675,-0.40)
const FROM := [Vector3(1.8,1.28,3.3),Vector3(0.65,0.58,1.62),Vector3(1.85,1.54,1.15)]
const LOOK := [Vector3(-0.05,1.0,-0.18),Vector3(-0.38,0.52,-0.35),Vector3(-0.35,1.32,-1.58)]
const LENS := [36.0,35.0,47.0]
const CAPTIONS := ["His application is in. The little ridges on the handle have left stripes across his palm.",
 "Canvas brushes wood. One brass buckle taps the floor. The bag stays there.",
 "A kitchen window slips past. Someone is drying a plate with a red towel. Rafi turns to see the next window."]
const ACTIONS := ["Set the bag under the seat","Look out with Rafi","Sit with the view"]
var camera := Camera3D.new()
var rig
var bag := Node3D.new()
var lamps := Node3D.new()
var chamber := Node3D.new()
var view := SubViewport.new()
var sound := AudioStreamPlayer.new()
var rail := AudioStreamPlayer.new()
var settings_source
var action: Button
var caption: Label
var step := 0
var age := 0.0
var reduced := false
var carry := Vector3.ZERO
var start_eye := Vector3.ZERO
var start_look := Vector3.ZERO
var aim := Vector3.ZERO
var start_lens := 36.0
var clips := {}
var cues := 0
var manage_button := true
var phone_screen: MeshInstance3D
var queued_look := false
var arrival_announced := false

func _ready():
 name = "RafiCarriageMoment"
 stretch = true
 custom_minimum_size.y = 182
 mouse_filter = Control.MOUSE_FILTER_IGNORE
 view.world_3d = World3D.new()
 view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
 view.size = Vector2i(640,182)
 view.handle_input_locally = false
 add_child(view); view.add_child(chamber)
 var environment := Environment.new()
 environment.background_mode = Environment.BG_COLOR
 environment.background_color = Color("#323950")
 environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 environment.ambient_light_color = Color("#e5daee")
 environment.ambient_light_energy = 0.82
 view.world_3d.environment = environment
 var light := DirectionalLight3D.new()
 light.rotation_degrees = Vector3(-44,-24,0)
 light.light_color = Color("#ffdbb0"); light.light_energy = 1.12
 chamber.add_child(light)
 dress_set()
 rig = load("res://characters/character_performer.gd").new()
 rig.configure("rafi"); rig.position = Vector3(-0.04,0,-0.30)
 rig.rotation.y = -0.55
 chamber.add_child(rig)
 rig.set_process(false)
 rig.advance_performance(0.01)
 carry = rig.prop_socket.global_position - Vector3(0,0.25,0)
 chamber.add_child(bag); dress_bag()
 bag.position = carry
 chamber.add_child(camera); camera.current = true
 camera.position = FROM[0]; aim = LOOK[0]; camera.look_at(aim); camera.fov = LENS[0]
 add_child(sound); add_child(rail)
 var foley = load("res://audio/rafi_window_foley.gd")
 clips = {"bag":foley.render("bag"), "rail":foley.render("rail")}
 refresh_settings()
 set_process(true)

func box(parent: Node3D, size_: Vector3, at: Vector3, color: String, glow: float = 0.0) -> MeshInstance3D:
 var node := MeshInstance3D.new()
 var mesh := BoxMesh.new()
 mesh.size = size_
 var mat := StandardMaterial3D.new()
 mat.albedo_color = Color(color)
 if glow > 0:
  mat.emission_enabled = true
  mat.emission = Color(color)
  mat.emission_energy_multiplier = glow
 mesh.material = mat
 node.mesh = mesh; node.position = at
 parent.add_child(node)
 return node

func dress_set():
 box(chamber,Vector3(6,0.09,4.8),Vector3(0,-0.05,0),"#604b42")
 # A few worn seams run through the floor, offset from the brass edge.
 for i in range(-5,6):
  box(chamber,Vector3(0.009,0.005,4.7),Vector3(i*0.46,0,0),"#413734")
 box(chamber,Vector3(6,0.78,0.15),Vector3(0,0.39,-1.48),"#385452")
 box(chamber,Vector3(6,0.12,0.24),Vector3(0,0.81,-1.46),"#996e4e")
 box(chamber,Vector3(6,0.36,0.16),Vector3(0,2.45,-1.48),"#54615e")
 for x in [-2.45,-0.60,1.29,2.97]:
  box(chamber,Vector3(0.07,1.48,0.12),Vector3(x,1.54,-1.47),"#56595e")
 box(chamber,Vector3(1.36,0.13,0.68),Vector3(-1.0,0.53,-0.61),"#59726a")
 box(chamber,Vector3(1.36,0.45,0.13),Vector3(-1.0,0.78,-0.94),"#647f74")
 for x in [-1.55,-0.45]:
  box(chamber,Vector3(0.08,0.46,0.52),Vector3(x,0.23,-0.65),"#5c5551")
 chamber.add_child(lamps)
 # Wrap identical streets in the same period; no visible jump as they pass.
 for i in range(-2,3):
  var x := i*3.8
  box(lamps,Vector3(2.4,2.8,0.13),Vector3(x,0.92,-3.7),"#34364b")
  box(lamps,Vector3(0.72,0.53,0.06),Vector3(x-0.48,1.58,-3.55),"#e3a36f",0.28)
  box(lamps,Vector3(0.03,0.54,0.07),Vector3(x-0.48,1.58,-3.50),"#5f4c50")
  # A far-window cameo, readable as silhouette rather than another talking NPC.
  var head := MeshInstance3D.new()
  var orb := SphereMesh.new()
  orb.radius = 0.073; orb.height = 0.15
  var dark := StandardMaterial3D.new(); dark.albedo_color = Color("#614c4c")
  orb.material = dark; head.mesh = orb
  head.position = Vector3(x-0.41,1.66,-3.46); lamps.add_child(head)
  box(lamps,Vector3(0.15,0.23,0.06),Vector3(x-0.41,1.48,-3.44),"#645355")
  var plate := MeshInstance3D.new()
  var disc := CylinderMesh.new()
  disc.top_radius=0.075; disc.bottom_radius=0.075; disc.height=0.014
  var ceramic := StandardMaterial3D.new(); ceramic.albedo_color=Color("#ecddbb")
  disc.material=ceramic; plate.mesh=disc; plate.rotation.x=1.3
  if i == 0: plate.name = "KitchenPlate"
  plate.position=Vector3(x-0.28,1.53,-3.39); lamps.add_child(plate)
  box(lamps,Vector3(0.095,0.14,0.02),Vector3(x-0.25,1.46,-3.36),"#aa5247")
  box(lamps,Vector3(0.3,0.42,0.06),Vector3(x+0.42,1.72,-3.55),"#78829c",0.10)

func dress_bag():
 box(bag,Vector3(0.40,0.33,0.19),Vector3.ZERO,"#986b47")
 box(bag,Vector3(0.36,0.19,0.028),Vector3(0,0.06,0.105),"#b17e51")
 for x in [-0.12,0.12]:
  box(bag,Vector3(0.036,0.23,0.022),Vector3(x,0.035,0.132),"#6b4937")
  box(bag,Vector3(0.046,0.026,0.024),Vector3(x,0.02,0.145),"#d2a766")
 for x in [-0.074,0.074]:
  box(bag,Vector3(0.026,0.084,0.03),Vector3(x,0.195,0),"#694a3c")
 box(bag,Vector3(0.169,0.026,0.030),Vector3(0,0.232,0),"#78533f")

func show_phone():
 var phone := Node3D.new()
 chamber.add_child(phone)
 phone.position = Vector3(-0.78,0.61,-0.46)
 phone.rotation.y = -0.24
 box(phone,Vector3(0.095,0.018,0.164),Vector3.ZERO,"#272632")
 phone_screen = box(phone,Vector3(0.082,0.008,0.143),Vector3(0,0.011,0),"#9da5bd",0.38)

func dim_phone():
 if not is_instance_valid(phone_screen): return
 var screen: StandardMaterial3D = phone_screen.mesh.material
 screen.emission_enabled = false
 screen.albedo_color = Color("#292b38")

func bind_controls(b: Button, label: Label):
 action = b; caption = label
 sync_text()

func sync_text():
 if not manage_button: return
 caption.text = CAPTIONS[step]
 action.text = ACTIONS[step]
 if step == 2:
  # Leave focus on the next usable action, not on a newly disabled button.
  for sibling in action.get_parent().get_children():
   if sibling is Button and sibling != action:
    sibling.grab_focus()
    break
  action.hide()

func advance():
 if step >= 2 or not is_visible_in_tree(): return
 refresh_settings()
 if step == 1 and not reduced and age < PLACEMENT_END:
  queued_look = true
  return
 queued_look = false
 # Handoff starts at the actual sightline, after the bag and torso settle.
 start_eye = camera.position; start_look = aim; start_lens = camera.fov
 if step == 1: sound.stop()
 if step == 0: carry = bag.position
 step += 1; age = 0.0
 if step == 2: bag.position = FLOOR_BAG
 sync_text(); apply_frame()
 cue("bag" if step == 1 else "rail")
 announce_arrival()

func refresh_settings():
 var prefs: Dictionary = settings_source.levels if is_instance_valid(settings_source) else {}
 reduced = bool(prefs.get("reduced_motion",false))
 var gain := float(prefs.get("master",1.0))*float(prefs.get("effects",1.0))*0.60
 sound.volume_db = linear_to_db(gain) if gain>0.0 else -80.0
 rail.volume_db = sound.volume_db
 if gain <= 0.0:
  sound.stop(); rail.stop()
 if is_instance_valid(rig) and rig.reduced_motion != reduced: rig.apply_preferences(reduced)

func _exit_tree():
 if is_instance_valid(sound):
  sound.stop()
  sound.stream = null
 if is_instance_valid(rail):
  rail.stop()
  rail.stream = null

func _notification(what):
 if what == NOTIFICATION_VISIBILITY_CHANGED and is_inside_tree() and not is_visible_in_tree():
  # The HUD reparents this entire viewport beneath a hidden pause holder.
  # Visibility, not just SceneTree pause, must cancel pending audio playback.
  if is_instance_valid(sound): sound.stop()
  if is_instance_valid(rail): rail.stop()

func _process(delta: float):
 if not is_visible_in_tree(): return
 refresh_settings()
 var dt := minf(delta,0.1)
 age += dt
 if not reduced: rig.advance_performance(dt)
 if step == 0: bag.position = rig.prop_socket.global_position - Vector3(0,0.25,0)
 if not reduced: lamps.position.x = fposmod(lamps.position.x+dt*0.23,3.8)
 apply_frame()
 if step == 1 and queued_look and (reduced or age >= PLACEMENT_END): advance()
 announce_arrival()

func announce_arrival():
 if step != 2 or arrival_announced or (not reduced and age < WINDOW_END): return
 arrival_announced = true
 shot_settled.emit()

func apply_frame():
 if step == 0: return
 if reduced: age = maxf(age,1.75)
 var t := 1.0 if reduced else smoothstep(0.0,1.55,age)
 camera.position = start_eye.lerp(FROM[step],t)
 aim = start_look.lerp(LOOK[step],t)
 camera.look_at(aim)
 camera.fov = lerpf(start_lens,LENS[step],t)
 if step == 1:
  var reach := 0.0 if reduced else smoothstep(0.0,0.75,age)*(1.0-smoothstep(1.09,1.74,age))
  # Hip hinge keeps both shoes planted. Reach toward the handle, then rise.
  rig.rotation.y = lerpf(-0.55,-1.68,reach)
  var spine: int = rig.bones.Spine
  var rest: Quaternion = rig.skeleton.get_bone_rest(spine).basis.get_rotation_quaternion()
  rig.skeleton.set_bone_pose_rotation(spine,rest*Quaternion(Vector3.RIGHT,reach*1.00))
  # Lower first, then tuck under the bench without clipping its cushion.
  var foot := Vector3(carry.x,FLOOR_BAG.y,carry.z+0.07)
  bag.position = carry.lerp(foot,1.0 if reduced else smoothstep(0.08,0.76,age)).lerp(FLOOR_BAG,1.0 if reduced else smoothstep(0.70,1.26,age))
 if step == 2:
  rig.rotation.y = lerpf(-0.55,-2.25,t)
  if reduced:
   var spine: int = rig.bones.Spine
   rig.skeleton.set_bone_pose_rotation(spine,rig.skeleton.get_bone_rest(spine).basis.get_rotation_quaternion())

func cue(id: String):
 if sound.volume_db <= -79.0: return
 var player := sound if id == "bag" else rail
 player.stream = clips[id]
 player.play()
 cues += 1
