extends Node3D
# Shelter animals. They follow, wander, or ignore you by their own state; no
# player action can trap one, and reduced motion only stops idle decoration.
var species := "cat"
var animal_name := ""
var perches: Array[Vector3] = []
var follow: Node3D
var goal := Vector3.ZERO
var moving := false
var rest_left := 2.0
var animator: AnimationPlayer
var clip := ""
var reduced := false
var paused := false
var perch_index := 0
var clock := 0.0

func configure(kind: String, title: String, places: Array, coat: Color) -> Node3D:
	species = kind
	animal_name = title
	name = title
	for place in places: perches.append(place)
	position = perches[0]
	goal = position
	if kind == "cat":
		_build_cat(coat)
		return self
	var model: Node3D = load("res://assets/third_party/quaternius_animated_animals/ShibaInu.gltf").instantiate()
	model.name = "Model"
	model.scale = Vector3.ONE*0.20
	add_child(model)
	for mesh in model.find_children("*","MeshInstance3D",true,false): mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	animator = model.find_children("*","AnimationPlayer",true,false)[0]
	return self

# --- an original cat: soft rounded forms, posed directly ------------------
var cat: Node3D
var head: Node3D
var legs: Array = []
var tail: Array = []

func _form(parent: Node3D, where: Vector3, size: Vector3, color: Color, cone := false) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	if cone:
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.08
		mesh.bottom_radius = 1.0
		mesh.height = 2.0
		mesh.radial_segments = 6
		mesh.rings = 0
		item.mesh = mesh
	else:
		var mesh := SphereMesh.new()
		mesh.radius = 1.0
		mesh.height = 2.0
		mesh.radial_segments = 14
		mesh.rings = 7
		item.mesh = mesh
	item.scale = size
	item.position = where
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	item.material_override = mat
	parent.add_child(item)
	return item

func _pivot(parent: Node3D, where: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = where
	parent.add_child(node)
	return node

func _build_cat(coat: Color):
	var pale := coat.lerp(Color("f6ead9"),0.72)
	var dark := coat.darkened(0.28)
	cat = _pivot(self,Vector3.ZERO)
	cat.name = "Model"
	_form(cat,Vector3(0,0.205,-0.02),Vector3(0.088,0.092,0.185),coat)
	_form(cat,Vector3(0,0.222,0.10),Vector3(0.076,0.088,0.085),coat)
	_form(cat,Vector3(0,0.185,0.145),Vector3(0.050,0.060,0.042),pale)
	for i in 3: _form(cat,Vector3(0,0.262-i*0.004,-0.02-i*0.062),Vector3(0.062,0.036,0.013),dark)
	head = _pivot(cat,Vector3(0,0.325,0.175))
	_form(head,Vector3.ZERO,Vector3(0.080,0.070,0.072),coat)
	_form(head,Vector3(0,-0.022,0.052),Vector3(0.038,0.028,0.030),pale)
	_form(head,Vector3(0,-0.008,0.082),Vector3(0.010,0.007,0.006),Color("c98b86"))
	for side in [-1.0,1.0]:
		var ear := _form(head,Vector3(side*0.046,0.070,-0.006),Vector3(0.026,0.032,0.015),dark,true)
		ear.rotation.z = -side*0.24
		_form(head,Vector3(side*0.031,0.010,0.063),Vector3(0.013,0.015,0.008),Color("e8cf7a"))
		_form(head,Vector3(side*0.031,0.010,0.0705),Vector3(0.0045,0.012,0.003),Color("1c1a22"))
		for z in [-0.125,0.105]:
			var leg := _pivot(cat,Vector3(side*0.048,0.165,z))
			_form(leg,Vector3(0,-0.072,0),Vector3(0.024,0.082,0.027),coat)
			_form(leg,Vector3(0,-0.146,0.012),Vector3(0.026,0.019,0.036),pale)
			legs.append(leg)
	var parent := cat
	for i in 6:
		var joint := _pivot(parent,Vector3(0,0.235,-0.185) if i == 0 else Vector3(0,0,-0.058))
		_form(joint,Vector3(0,0,-0.028),Vector3(0.020,0.020,0.042),coat if i < 5 else dark)
		tail.append(joint)
		parent = joint

func _pose_cat():
	var walking := clip == "Walk" or clip == "Run"
	var asleep := animal_name == "Lid" and not walking
	var t := 0.0 if reduced else clock
	cat.position.y = -0.085 if asleep else (absf(sin(t*9.0))*0.006 if walking else sin(t*1.7)*0.0025)
	for i in legs.size():
		var phase := PI*float(i in [0,3])
		legs[i].rotation.x = sin(t*9.0+phase)*0.55 if walking else ((-1.35 if i%2 else 1.35) if asleep else 0.0)
	head.rotation = Vector3(0.42,0.5,0.22) if asleep else Vector3(0.7 if clip.ends_with("Eating") else 0.04,0.0 if walking else sin(t*0.37)*0.42,0)
	head.position.y = 0.24 if asleep else (0.20 if clip.ends_with("Eating") else 0.325)
	for i in tail.size():
		# Curled round the body asleep, a question mark when awake.
		tail[i].rotation = Vector3(0,-0.52,0) if asleep else Vector3((0.62 if i == 0 else 0.20) if not walking else (0.9 if i == 0 else -0.05),sin(t*1.1-i*0.45)*0.17,0)

func _play(want: String, pace: float = 1.0):
	if clip == want:
		if animator: animator.speed_scale = pace
		return
	clip = want
	if species == "cat": return
	for id in animator.get_animation_list():
		if str(id).get_slice("|",str(id).get_slice_count("|")-1) == want:
			animator.get_animation(id).loop_mode = Animation.LOOP_LINEAR
			animator.play(id,0.22)
			animator.speed_scale = pace
			return

func attend(who: Node3D):
	# Stop and look at whoever has crouched down.
	moving = false
	goal = global_position
	rest_left = 7.0
	var to := who.global_position-global_position
	rotation.y = atan2(to.x,to.z)

func eat():
	moving = false
	rest_left = 6.0
	_play("Idle_Eating" if species == "cat" else "Eating")

func set_still(value: bool): reduced = value

func _physics_process(delta: float):
	if paused:
		if animator: animator.speed_scale = 0.0
		return
	clock += delta
	var speed := 0.75 if species == "cat" else 1.5
	if is_instance_valid(follow):
		var behind: Vector3 = follow.global_position-follow.visual.global_basis.z*0.35+follow.visual.global_basis.x*0.85
		behind.y = 0
		var gap := global_position.distance_to(behind)
		moving = gap > (0.35 if moving else 0.8)
		goal = behind
		speed = clampf(gap*2.4,0.9,5.2)
		if gap > 14.0: global_position = behind
	elif not moving:
		rest_left -= delta
		if rest_left <= 0.0 and perches.size() > 1 and not reduced:
			perch_index = (perch_index+1)%perches.size()
			goal = perches[perch_index]
			moving = true
	if moving:
		var to := goal-global_position
		to.y = 0
		if to.length() < 0.12:
			moving = false
			rest_left = 5.0+fmod(perch_index*3.7+clock,6.0)
		else:
			rotation.y = lerp_angle(rotation.y,atan2(to.x,to.z),1.0-exp(-9.0*delta))
			global_position += to.normalized()*minf(speed*delta,to.length())
			_play("Walk" if speed < 3.0 else ("Run" if species == "cat" else "Gallop"),clampf(speed/(0.9 if species == "cat" else 1.6),0.7,1.8))
	elif not clip.ends_with("Eating") or rest_left < 1.0:
		_play("Idle",0.0 if reduced else 1.0)
	if species == "cat": _pose_cat()
	if species == "dog" and is_instance_valid(follow) and not moving: rotation.y = lerp_angle(rotation.y,follow.visual.global_rotation.y,1.0-exp(-3.0*delta))
