extends Node3D
# Lantern Lane: one continuous street with a counter, a cart, a shelter yard, a
# tree and a canal. This file owns geometry and motion; core/lane_runtime.gd owns
# what anything means. Large surfaces are single draws and repeated things are
# batched, because this scene also has to run in a phone browser.
const Factory = preload("res://world/world_factory.gd")
const Performer = preload("res://characters/character_performer.gd")
const Animal = preload("res://world/lane_animal.gd")
const Footprints = preload("res://world/wet_footprints.gd")
const THIRD := "res://assets/third_party/"
const MOON := Vector3(-0.20,0.36,-0.91)
const PLACES := {"noor":Vector3(-3.1,0,2.2),"ada":Vector3(3.5,0,-3.0),"jo":Vector3(3.1,0,8.6),"bench":Vector3(4.0,0,-12.2),"shelter":Vector3(-6.7,0,-10.4),
	"blue_door":Vector3(-5.0,0,10.6),"window":Vector3(5.0,0,1.9),"canal":Vector3(-1.6,0,-18.6)}
const LAMPS := [Vector3(-4.9,3.3,6.6),Vector3(4.9,3.3,4.4),Vector3(-4.9,3.3,-5.6),Vector3(4.9,3.3,-8.3),Vector3(2.6,3.3,-18.6),Vector3(-9.0,2.7,-11.6),Vector3(-4.4,2.4,2.2),Vector3(4.4,2.4,-3.0)]
const CANAL_LAMP := 4
const DRAINS := [Vector3(-2.7,0,6.0),Vector3(2.7,0,-0.6),Vector3(-2.7,0,-7.6)]
const TRAIN_PERIOD := 46.0

var factory = Factory.new()
var plan := {}
var state := {}
var cast := {}
var animals := {}
var ground: ShaderMaterial
var canal: ShaderMaterial
var environment: Environment
var lamp_nodes: Array = []
var lamp_level: Array = [1.0,1.0,1.0,1.0,0.0,1.0,1.0,1.0]
var train: Node3D
var train_clock := 6.0
var flood: Node3D
var flood_level := 1.0
var flood_target := 1.0
var leaf_piles: Array = []
var boats: Array = []
var pot: Node3D
var soup: MeshInstance3D
var ladle: Node3D
var knife: Node3D
var chopped: Array = []
var steam: CPUParticles3D
var flame: MeshInstance3D
var bowl: Node3D
var petals: CPUParticles3D
var rain: CPUParticles3D
var scene_camera: Camera3D
var camera_tween: Tween
var reduced := false
var paused := false
var elapsed := 0.0
var gesture := ""
var gesture_time := 0.0
var unseen: Array[RID] = []
var cat_targets := {}
var preferences := {"graphics":"medium"}

func build(evening_plan: Dictionary, snapshot: Dictionary) -> Node3D:
	plan = evening_plan
	state = snapshot
	name = "LanternLane"
	set_meta("time_state","night")
	set_meta("graphics_profile","lantern_lane")
	set_meta("scene_kind","lane")
	var spawn := Marker3D.new()
	spawn.name = "Spawn"
	spawn.position = Vector3(-0.6,0.05,12.7)
	add_child(spawn)
	_ground()
	_sky()
	_street()
	_counter()
	_cart()
	_umbrella()
	_shelter()
	_garden()
	_canal()
	_people()
	_targets()
	_weather()
	scene_camera = Camera3D.new()
	scene_camera.name = "SceneCamera"
	scene_camera.fov = 46
	add_child(scene_camera)
	# main.gd expects this node on every world.
	var motion = load("res://world/ambient_motion.gd").new()
	motion.name = "AmbientMotion"
	add_child(motion)
	_sync_lamps()
	_thin_out()
	return self

# --- small builders -------------------------------------------------------
func _node(id: String, where: Vector3, parent: Node3D = self) -> Node3D:
	var node := Node3D.new()
	node.name = id
	node.position = where
	parent.add_child(node)
	return node

func _box(parent: Node3D, id: String, where: Vector3, size: Vector3, color: Color, solid := false) -> Node3D:
	return factory.box(parent,id,where,size,color,solid)

func _wall(where: Vector3, size: Vector3):
	var body := StaticBody3D.new()
	body.name = "Boundary"
	body.position = where
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	add_child(body)
	unseen.append(body.get_rid())

func _prop(parent: Node3D, file: String, where: Vector3, scale_: float, yaw := 0.0) -> Node3D:
	var prop: Node3D = load(THIRD+file).instantiate()
	prop.position = where
	prop.rotation.y = yaw
	prop.scale = Vector3.ONE*scale_
	parent.add_child(prop)
	return prop

func _bench(parent: Node3D, where: Vector3):
	# Slatted, facing the lane, long enough for two people and a silence.
	var bench := _node("Bench",where,parent)
	for i in 3: _box(bench,"Seat",Vector3(-0.17+i*0.17,0.44,0),Vector3(0.14,0.05,1.7),Color("a9805c"))
	for i in 2: _box(bench,"Back",Vector3(0.27,0.66+i*0.19,0),Vector3(0.05,0.13,1.7),Color("a9805c"))
	for z in [-0.68,0.68]:
		_box(bench,"Leg",Vector3(-0.15,0.21,z),Vector3(0.07,0.42,0.07),Color("2f3b4e"))
		_box(bench,"BackLeg",Vector3(0.25,0.45,z),Vector3(0.07,0.90,0.07),Color("2f3b4e"))

func _glow(parent: Node3D, where: Vector3, radius: float, color := Color("ffcf87"), energy := 1.5) -> MeshInstance3D:
	var orb := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius*2
	mesh.radial_segments = 12
	mesh.rings = 6
	orb.mesh = mesh
	orb.position = where
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color*energy
	mat.albedo_color.a = 1.0
	orb.material_override = mat
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(orb)
	return orb

func _batch(id: String, mesh: Mesh, transforms: Array, colors: Array, unlit := false, parent: Node3D = self) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i in transforms.size():
		multi.set_instance_transform(i,transforms[i])
		multi.set_instance_color(i,colors[i%colors.size()])
	var node := MultiMeshInstance3D.new()
	node.name = id
	node.multimesh = multi
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	if unlit: mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func _ball(segments := 10) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = segments
	mesh.rings = segments/2
	return mesh

func _sign(parent: Node3D, text: String, where: Vector3, yaw: float, size := 40, color := Color("f3e3bf")) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.0055
	label.modulate = color
	label.outline_size = 0
	label.position = where
	label.rotation.y = yaw
	parent.add_child(label)
	return label

func _shade(where: Vector3, size: float):
	# Soft contact shadow: characters and props stand on the lane, not over it.
	var plane := PlaneMesh.new()
	plane.size = Vector2(size,size)
	var mesh := MeshInstance3D.new()
	mesh.mesh = plane
	mesh.position = where+Vector3(0,0.02,0)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.material_override = _shade_material()
	add_child(mesh)

static var _shade_shared: ShaderMaterial
func _shade_material() -> ShaderMaterial:
	if _shade_shared == null:
		_shade_shared = ShaderMaterial.new()
		_shade_shared.shader = Shader.new()
		_shade_shared.shader.code = "shader_type spatial; render_mode unshaded, depth_draw_never; void fragment(){ vec2 p=UV*2.-1.; ALBEDO=vec3(.03,.04,.08); ALPHA=(1.-smoothstep(.1,1.,dot(p,p)))*.42; }"
	return _shade_shared

# --- places ---------------------------------------------------------------
func _surface(id: String, center: Vector3, size: Vector2, kind: String, material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = id
	body.position = center
	body.set_meta("footstep_surface",kind)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(size.x,1.0,size.y)
	shape.position.y = -0.5
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.name = "Surface"
	var plane := PlaneMesh.new()
	plane.size = size
	mesh.mesh = plane
	mesh.material_override = material
	body.add_child(mesh)
	add_child(body)
	return body

func _ground():
	ground = ShaderMaterial.new()
	ground.shader = load("res://art/lane/wet_ground.gdshader")
	ground.set_shader_parameter("wetness",{"after_rain":0.9,"drizzle":1.0,"clear":0.45,"mist":0.7}[plan.weather])
	ground.set_shader_parameter("moon_direction",MOON)
	# Split along the lane so each piece stays within the per-mesh light budget.
	for i in 3: _surface("LanePaving%d" % i,Vector3(0,0,12.7-i*13.0),Vector2(13.0,13.0),"stone",ground)
	# Beyond the paving there is still a town, just an unlit one.
	var beyond := MeshInstance3D.new()
	beyond.name = "TownFloor"
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(90,46)
	beyond.mesh = floor_mesh
	beyond.position = Vector3(0,-0.04,3.2)
	beyond.material_override = factory.shared_material(Color("3f4152"),1.0)
	add_child(beyond)
	var soil := factory.shared_material(Color("56604f"),1.0)
	_surface("YardGround",Vector3(-9.6,0.012,-12.2),Vector2(6.4,8.6),"soft",soil)
	_surface("GardenMeadow",Vector3(7.6,0.012,-12.0),Vector2(6.0,7.6),"soft",soil)
	var deck := factory.shared_material(Color("6f5a4c"),0.9)
	_surface("CanalDeck",Vector3(0,0.03,-18.5),Vector2(13.0,2.6),"wood",deck)
	var planks: Array = []
	for i in 21: planks.append(Transform3D(Basis.IDENTITY,Vector3(-6.0+i*0.6,0.036,-18.5)))
	var plank := BoxMesh.new()
	plank.size = Vector3(0.03,0.006,2.6)
	_batch("DeckSeams",plank,planks,[Color("45372f")])
	for side in [-1.0,1.0]:
		_box(self,"Kerb",Vector3(side*5.72,0.05,4.0),Vector3(0.24,0.10,24.0),Color("6b6d78"))
	# Lane edges, closed where a house, fence or railing already closes the view.
	_wall(Vector3(-6.05,1.5,5.9),Vector3(0.5,3,27.6))
	_wall(Vector3(6.05,1.5,5.6),Vector3(0.5,3,27.0))
	_wall(Vector3(0,1.5,17.6),Vector3(14,3,0.5))
	_wall(Vector3(0,1.5,-19.8),Vector3(14,3,0.4))
	_wall(Vector3(-12.6,1.5,-12.2),Vector3(0.4,3,9))
	_wall(Vector3(-9.6,1.5,-7.9),Vector3(6.6,3,0.3))
	_wall(Vector3(-9.6,1.5,-16.5),Vector3(6.6,3,0.3))
	_wall(Vector3(10.4,1.5,-12.0),Vector3(0.4,3,8))
	_wall(Vector3(8.0,1.5,-8.0),Vector3(4.4,3,0.3))
	_wall(Vector3(8.0,1.5,-16.0),Vector3(4.4,3,0.3))
	for side in [-1.0,1.0]: _wall(Vector3(side*6.3,1.5,-18.0),Vector3(0.4,3,3.6))

func _sky():
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.radiance_size = Sky.RADIANCE_SIZE_32
	var mat := ShaderMaterial.new()
	mat.shader = load("res://art/lane/night_sky.gdshader")
	mat.set_shader_parameter("moon_direction",MOON)
	mat.set_shader_parameter("cloud",{"after_rain":0.7,"drizzle":1.0,"clear":0.2,"mist":0.9}[plan.weather])
	environment.sky.sky_material = mat
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("8f96c4")
	environment.ambient_light_energy = 0.62
	environment.fog_enabled = true
	environment.fog_light_color = Color("5d5f80")
	environment.fog_density = {"after_rain":0.009,"drizzle":0.014,"clear":0.005,"mist":0.030}[plan.weather]
	environment.fog_sky_affect = 0.25
	var holder := WorldEnvironment.new()
	holder.environment = environment
	add_child(holder)
	var moon := DirectionalLight3D.new()
	moon.name = "Moonlight"
	moon.look_at_from_position(MOON*10.0,Vector3.ZERO)
	moon.light_color = Color("a9b9e8")
	moon.light_energy = 0.55
	add_child(moon)

func _house(file: String, where: Vector3, yaw: float, scale_: float, wall: Color, roof: Color, seed_: float):
	var house := _prop(self,"kenney_city_kit_suburban/glb/building-type-%s.glb" % file,where,scale_,yaw)
	house.name = "House_"+file+str(int(seed_))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://art/lane/house.gdshader")
	mat.set_shader_parameter("colormap",load(THIRD+"kenney_city_kit_suburban/glb/Textures/colormap.png"))
	mat.set_shader_parameter("wall",wall)
	mat.set_shader_parameter("roof",roof)
	mat.set_shader_parameter("seed",seed_)
	for mesh in house.find_children("*","MeshInstance3D",true,false): mesh.material_override = mat

func _street():
	var west := PI/2
	var east := -PI/2
	_house("e",Vector3(-9.4,0,11.4),west,6.6,Color("d9b9a2"),Color("6a5566"),1)
	_house("r",Vector3(-9.5,0,3.0),west,6.8,Color("b9c6bd"),Color("4d5a72"),2)
	_house("k",Vector3(-9.5,0,-4.2),west,6.6,Color("d4c3ad"),Color("74586a"),3)
	_house("t",Vector3(10.7,0,11.2),east,6.4,Color("c7b9cf"),Color("4b5d6d"),4)
	_house("d",Vector3(9.6,0,0.2),east,6.6,Color("dcc6a8"),Color("66566f"),5)
	_house("e",Vector3(-13.6,0,-24.5),PI*0.75,6.6,Color("a9adc4"),Color("4a4c69"),6)
	_house("b",Vector3(12.8,0,-24.0),-PI*0.75,6.6,Color("b0a8bf"),Color("50506c"),7)
	_house("e",Vector3(0.5,0,23.0),PI,7.4,Color("cbb6a6"),Color("5a5468"),8)
	# Hedges close the gaps the houses leave.
	var hedge: Array = []
	for run in [[Vector3(10.9,0,-8.2),Vector3(10.9,0,-16.4),13],[Vector3(6.4,0,-16.5),Vector3(10.8,0,-16.5),7],[Vector3(-12.7,0,-16.7),Vector3(-6.6,0,-16.7),9],[Vector3(8.0,0,5.0),Vector3(8.0,0,7.6),4],[Vector3(-7.6,0,6.6),Vector3(-7.6,0,8.2),3],[Vector3(7.4,0,-5.0),Vector3(10.6,0,-7.6),6]]:
		for i in run[2]:
			var at: Vector3 = run[0].lerp(run[1],float(i)/(run[2]-1))
			hedge.append(Transform3D(Basis(Vector3.UP,i*1.1).scaled(Vector3(0.62,0.72+0.16*sin(i*2.3),0.56)),at+Vector3(0,0.5,0)))
	_batch("Hedges",_ball(8),hedge,[Color("4c6358"),Color("5a7262"),Color("435850")])
	_house("k",Vector3(17.5,0,-13.0),-PI/2,6.6,Color("b9b0c4"),Color("50506c"),9)
	_house("r",Vector3(-18.0,0,-11.0),PI/2,6.6,Color("aab4c2"),Color("4a4c69"),10)
	# The blue door and the letter window, brought forward from the house fronts.
	var door := _node("BlueDoor",Vector3(-5.92,0,10.6))
	_box(door,"Frame",Vector3(0,1.12,0),Vector3(0.10,2.32,1.22),Color("cdbda8"))
	_box(door,"Leaf",Vector3(0.05,1.06,0),Vector3(0.08,2.10,0.98),Color("4a76a0"))
	_box(door,"Step",Vector3(0.28,0.09,0),Vector3(0.60,0.18,1.3),Color("7d7f8a"))
	_glow(door,Vector3(0.12,1.08,0.36),0.035,Color("e9c88b"),1.0)
	_glow(door,Vector3(0.18,2.52,0),0.11)
	var window := _node("LetterWindow",Vector3(5.93,0,1.9))
	_box(window,"Frame",Vector3(0,1.62,0),Vector3(0.10,1.30,1.50),Color("cdbda8"))
	_box(window,"Sill",Vector3(-0.12,0.95,0),Vector3(0.34,0.08,1.66),Color("cdbda8"))
	var pane := StandardMaterial3D.new()
	pane.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pane.albedo_color = Color("ffc67c")
	var glass := _box(window,"Pane",Vector3(-0.055,1.62,0),Vector3(0.02,1.12,1.32),Color.WHITE)
	glass.get_child(0).material_override = pane
	_box(window,"Mullion",Vector3(-0.075,1.62,0),Vector3(0.02,1.12,0.05),Color("cdbda8"))
	# Street lamps share two meshes; only their light and glow are individual.
	var posts: Array = []
	var arms: Array = []
	for i in 5:
		var at: Vector3 = LAMPS[i]
		var inward := -signf(at.x)
		posts.append(Transform3D(Basis.IDENTITY,Vector3(at.x-inward*0.55,1.75,at.z)))
		arms.append(Transform3D(Basis.IDENTITY,Vector3(at.x-inward*0.27,3.50,at.z)))
		_wall(Vector3(at.x-inward*0.55,1.0,at.z),Vector3(0.26,2,0.26))
		_shade(Vector3(at.x-inward*0.55,0,at.z),0.9)
	var post := CylinderMesh.new()
	post.top_radius = 0.045
	post.bottom_radius = 0.085
	post.height = 3.5
	post.radial_segments = 8
	_batch("LampPosts",post,posts,[Color("2f3b4e")])
	var arm := BoxMesh.new()
	arm.size = Vector3(0.62,0.05,0.05)
	_batch("LampArms",arm,arms,[Color("2f3b4e")])
	for i in LAMPS.size():
		var glow := _glow(self,LAMPS[i],0.17 if i < 5 else 0.10)
		glow.name = "LampGlow%d" % i
		var light := OmniLight3D.new()
		light.name = "LampLight%d" % i
		light.position = LAMPS[i]-Vector3(0,0.25,0)
		light.light_color = Color("ffb668")
		light.omni_range = 8.5 if i < 5 else 6.5
		light.omni_attenuation = 1.1
		light.set_meta("scenic_fill",true)
		add_child(light)
		lamp_nodes.append({"glow":glow,"light":light})
	# Two sagging strands across the lane: one draw for all the bulbs.
	var bulbs: Array = []
	var cord: Array = []
	for z in [6.4,-1.0]:
		for i in 17:
			var t := i/16.0
			bulbs.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*0.055),Vector3(lerpf(-5.8,5.8,t),4.7-sin(t*PI)*0.75,z+t*1.6)))
			cord.append(Transform3D(Basis.IDENTITY,bulbs[-1].origin+Vector3(0,0.07,0)))
	_batch("StringLights",_ball(8),bulbs,[Color("ffd98e"),Color("ffc070"),Color("ffe7bd")],true)
	var link := BoxMesh.new()
	link.size = Vector3(0.75,0.012,0.012)
	_batch("StringCord",link,cord,[Color("2a2f3f")])
	# Planters, crates and bicycles' worth of clutter along the fronts.
	for spot in [Vector3(-5.35,0,8.3),Vector3(5.35,0,6.9),Vector3(-5.35,0,-2.6),Vector3(5.35,0,-6.4)]:
		_prop(self,"kenney_city_kit_suburban/glb/planter.glb",spot,1.9,PI/2)
		_wall(spot+Vector3(0,0.4,0),Vector3(0.6,0.8,0.8))
	_prop(self,"kenney_furniture_kit/gltf/cardboardBoxOpen.glb",Vector3(5.1,0,-0.5),1.7,0.4)
	# Fallen leaves, all in one batch.
	var leaves: Array = []
	for i in 90:
		var r := fmod(i*0.618034,1.0)
		leaves.append(Transform3D(Basis(Vector3.UP,i*2.4).scaled(Vector3(1,1,0.6)),Vector3((-5.4+r*10.8),0.018,14.0-i*0.355)))
	var leaf := PlaneMesh.new()
	leaf.size = Vector2(0.13,0.13)
	_batch("Leaves",leaf,leaves,[Color("a8705a"),Color("c39367"),Color("d9b3a8"),Color("87695f")])

func _counter():
	var root := _node("NightCounter",Vector3(-4.35,0,2.2))
	_box(root,"Base",Vector3(0,0.45,0),Vector3(0.72,0.90,3.4),Color("4f6a68"),true)
	_box(root,"Top",Vector3(0.02,0.93,0),Vector3(0.92,0.07,3.6),Color("a8754f"))
	for z in [-1.2,-0.4,0.4,1.2]: _box(root,"Panel",Vector3(0.37,0.46,z),Vector3(0.02,0.66,0.66),Color("5d7d78"))
	_shade(Vector3(-4.3,0,2.2),4.4)
	# A real kitchen behind it, small enough to reach everything from one spot.
	for i in 3:
		var file: String = ["kitchenCabinet","kitchenStove","kitchenSink"][i]
		_prop(root,"kenney_furniture_kit/gltf/%s.glb" % file,Vector3(-1.45,0,-0.05-i*0.92+1.4),2.05,PI/2)
	_prop(root,"kenney_furniture_kit/gltf/radio.glb",Vector3(-0.02,0.965,-1.45),1.0,PI/2)
	for x in [-1.35,0.45]: for z in [-1.85,1.85]: _box(root,"AwningPost",Vector3(x,1.3,z),Vector3(0.07,2.6,0.07),Color("3b4c58"))
	var stripes: Array = []
	for i in 12: stripes.append(Transform3D(Basis(Vector3.FORWARD,0.20),Vector3(-0.35,2.72,-1.87+i*0.34)))
	var stripe := BoxMesh.new()
	stripe.size = Vector3(2.3,0.05,0.335)
	_batch("Awning",stripe,stripes,[Color("d9a35c"),Color("ecdcc0")],false,root)
	var valance := BoxMesh.new()
	valance.size = Vector3(0.03,0.22,0.335)
	var hems: Array = []
	for i in 12: hems.append(Transform3D(Basis.IDENTITY,Vector3(0.78,2.42,-1.87+i*0.34)))
	_batch("Valance",valance,hems,[Color("d9a35c"),Color("ecdcc0")],false,root)
	var board := _node("MenuBoard",Vector3(0.40,1.72,1.9),root)
	_box(board,"Slate",Vector3.ZERO,Vector3(0.04,0.72,0.62),Color("2c3a3c"))
	_sign(board,"TONIGHT\nsoup,\nprobably",Vector3(0.03,0,0),PI/2,13)
	for z in [-1.05,1.05]:
		_prop(self,"kenney_furniture_kit/gltf/stoolBar.glb",Vector3(-3.62,0,2.2+z),1.55,PI/2)
	# Working things.
	pot = _node("Pot",Vector3(0.02,0.97,0.62),root)
	factory.rounded(pot,"Burner",Vector3(0,0.015,0),0.20,0.22,0.03,Color("2a2d35"))
	flame = _glow(pot,Vector3(0,0.035,0),0.17,Color("7fb0ff"),1.2)
	flame.scale.y = 0.16
	flame.hide()
	factory.rounded(pot,"Body",Vector3(0,0.15,0),0.235,0.205,0.22,Color("8e5548"))
	factory.rounded(pot,"Inside",Vector3(0,0.262,0),0.215,0.215,0.006,Color("35292a"))
	for z in [-0.26,0.26]: _box(pot,"Handle",Vector3(0,0.22,z),Vector3(0.12,0.03,0.07),Color("6e4138"))
	soup = factory.rounded(pot,"Soup",Vector3(0,0.272,0),0.205,0.205,0.010,Color("d07a3c")).get_child(0)
	soup.material_override = soup.material_override.duplicate()
	soup.get_parent().hide()
	ladle = _node("Ladle",Vector3(0,0.28,0),pot)
	var handle := factory.rounded(ladle,"LadleHandle",Vector3(0.10,0.22,0),0.012,0.012,0.46,Color("c9ced6"))
	handle.rotation.z = -0.35
	ladle.hide()
	var cutting := _node("Board",Vector3(0.02,0.97,-0.30),root)
	_box(cutting,"Wood",Vector3(0,0.015,0),Vector3(0.40,0.03,0.62),Color("cfa574"))
	for i in 7:
		var piece := MeshInstance3D.new()
		piece.mesh = _ball(8)
		piece.scale = Vector3(0.075,0.06,0.030)
		piece.position = Vector3(0,0.085,-0.21+i*0.066)
		piece.material_override = factory.shared_material(Color("d9c9b5"),0.8,true).duplicate()
		cutting.add_child(piece)
		chopped.append(piece)
	knife = _node("Knife",Vector3(0.03,0.30,-0.24),cutting)
	_box(knife,"Blade",Vector3(-0.02,0,0),Vector3(0.24,0.055,0.008),Color("dfe5ee"))
	_box(knife,"Grip",Vector3(0.17,0.01,0),Vector3(0.14,0.032,0.024),Color("5a4038"))
	knife.hide()
	bowl = _node("Bowl",Vector3(0.10,0.97,1.18),root)
	factory.rounded(bowl,"Glaze",Vector3(0,0.05,0),0.135,0.075,0.10,Color("7fa3b8"))
	factory.rounded(bowl,"Broth",Vector3(0,0.098,0),0.118,0.118,0.008,Color("d07a3c")).hide()
	for i in 3: factory.rounded(root,"Spice",Vector3(-0.16,1.03,-0.85-i*0.13),0.042,0.042,0.12,[Color("b9603f"),Color("d9a441"),Color("6d7f4c")][i])
	steam = CPUParticles3D.new()
	steam.name = "Steam"
	steam.position = Vector3(0,0.34,0)
	steam.amount = 14
	steam.lifetime = 2.4
	steam.preprocess = 2.4
	steam.direction = Vector3.UP
	steam.gravity = Vector3.ZERO
	steam.spread = 14
	steam.initial_velocity_min = 0.16
	steam.initial_velocity_max = 0.30
	steam.scale_amount_min = 0.5
	steam.scale_amount_max = 1.2
	steam.color = Color(0.95,0.93,0.95,0.09)
	var puff := _ball(8)
	puff.radius = 0.075
	puff.height = 0.15
	var mist := StandardMaterial3D.new()
	mist.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist.vertex_color_use_as_albedo = true
	puff.material = mist
	steam.mesh = puff
	pot.add_child(steam)

func _cart():
	var root := _node("AdaCart",Vector3(4.55,0,-3.0))
	_box(root,"Bed",Vector3(0,0.62,0),Vector3(0.95,0.42,2.3),Color("a5604f"),true)
	_wall(Vector3(4.55,0.4,-3.0),Vector3(1.0,0.8,2.3))
	_box(root,"Rail",Vector3(-0.49,0.86,0),Vector3(0.05,0.08,2.4),Color("dcb57a"))
	_shade(Vector3(4.55,0,-3.0),3.0)
	for x in [-0.48,0.48]:
		for z in [-0.72,0.72]:
			var wheel := factory.rounded(root,"Wheel",Vector3(x,0.32,z),0.32,0.32,0.07,Color("4a3a37"))
			wheel.rotation.z = PI/2
			var hub := factory.rounded(root,"Hub",Vector3(x+signf(x)*0.01,0.32,z),0.09,0.09,0.09,Color("dcb57a"))
			hub.rotation.z = PI/2
	for z in [-1.08,1.08]: _box(root,"CanopyPost",Vector3(0.1,1.6,z),Vector3(0.05,1.7,0.05),Color("6d4a40"))
	_box(root,"Canopy",Vector3(-0.05,2.46,0),Vector3(1.35,0.07,2.6),Color("6f86a3"))
	_box(root,"ScarfRail",Vector3(-0.30,2.10,0),Vector3(0.03,0.03,2.2),Color("6d4a40"))
	var colors := [Color("e0a43c"),Color("5fa79c"),Color("70435e"),Color("ece0c0"),Color("55694a"),Color("b8604f")]
	for i in colors.size(): _box(root,"HangingScarf",Vector3(-0.30,1.77-0.05*(i%2),-0.90+i*0.36),Vector3(0.035,0.62,0.20),colors[i])
	var jar := _node("FareJar",Vector3(-0.22,0.92,0.85),root)
	factory.rounded(jar,"Glass",Vector3(0,0.10,0),0.10,0.10,0.20,Color("b8ccd2"))
	_sign(jar,"TAKE IF\nNEEDED",Vector3(-0.108,0.10,0),-PI/2,9,Color("3a3230"))
	_prop(root,"kenney_furniture_kit/gltf/pottedPlant.glb",Vector3(0.1,0.83,-0.75),0.9)
	_prop(root,"kenney_furniture_kit/gltf/radio.glb",Vector3(-0.05,0.83,-0.05),0.9,-PI/2)
	_sign(root,"SMALL THINGS",Vector3(-0.69,2.46,0),-PI/2,17)

func _umbrella():
	var root := _node("JoUmbrella",Vector3(4.05,0,8.8))
	var canopy := MeshInstance3D.new()
	canopy.name = "UmbrellaCanopy"
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.05
	mesh.bottom_radius = 1.45
	mesh.height = 0.48
	mesh.radial_segments = 8
	mesh.rings = 0
	canopy.mesh = mesh
	canopy.position.y = 2.55
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("f3ce58")
	mat.emission_enabled = true
	mat.emission = Color("6a4a12")
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	canopy.material_override = mat
	root.add_child(canopy)
	factory.rounded(root,"Pole",Vector3(0,1.35,0),0.025,0.03,2.6,Color("8d7a64"))
	factory.rounded(root,"Foot",Vector3(0,0.09,0),0.26,0.30,0.18,Color("6b6d78"),true)
	_bench(root,Vector3(1.15,0,1.1))
	var star := _sign(root,"★",Vector3(-0.75,2.12,0.55),-PI/2,60,Color("fff0c4"))
	star.double_sided = true
	_shade(Vector3(4.05,0,8.8),3.2)

func _shelter():
	var root := _node("Shelter",Vector3(-10.9,0,-12.2))
	_box(root,"Hut",Vector3(-0.5,1.25,0),Vector3(2.2,2.5,5.0),Color("7f93a0"),true)
	for i in 6: _box(root,"Board",Vector3(0.62,1.25,-2.1+i*0.84),Vector3(0.03,2.4,0.04),Color("6c808d"))
	var roof := _box(root,"Roof",Vector3(0.1,2.72,0),Vector3(3.4,0.12,5.6),Color("5d4f68"))
	roof.rotation.z = -0.13
	_box(root,"Door",Vector3(0.63,1.0,1.4),Vector3(0.06,2.0,0.95),Color("c98f5a"))
	var pane := _box(root,"Window",Vector3(0.63,1.45,-0.7),Vector3(0.05,0.8,1.5),Color.WHITE)
	_glow(root,Vector3(0.72,2.28,1.4),0.09)
	var warm := StandardMaterial3D.new()
	warm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	warm.albedo_color = Color("f0b56c")
	pane.get_child(0).material_override = warm
	_box(root,"Mullion",Vector3(0.665,1.45,-0.7),Vector3(0.02,0.8,0.05),Color("6c808d"))
	_box(root,"MullionAcross",Vector3(0.665,1.45,-0.7),Vector3(0.02,0.05,1.5),Color("6c808d"))
	_sign(root,"THE SHELTER\nopen, mostly",Vector3(0.66,2.18,-0.7),PI/2,24)
	var shelf := _box(root,"Shelf",Vector3(0.75,0.62,2.25),Vector3(0.35,0.05,0.7),Color("a8754f"))
	shelf.get_child(0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	factory.rounded(self,"WaterBowl",Vector3(-7.5,0.06,-9.6),0.21,0.16,0.10,Color("d8dde4"))
	factory.rounded(self,"BowlWater",Vector3(-7.5,0.105,-9.6),0.185,0.185,0.008,Color("6e93b0")).visible = "water" in state.tonight
	factory.rounded(self,"Basket",Vector3(-8.7,0.11,-14.6),0.48,0.40,0.20,Color("a8754f"))
	if "blanket" in state.owned:
		var blanket := factory.rounded(self,"GivenBlanket",Vector3(-8.7,0.22,-14.6),0.42,0.44,0.10,Color("c9655a"))
		blanket.set_meta("kindness",true)
	# Low rails with a gate you can walk through.
	var rails: Array = []
	var uprights: Array = []
	for z in [-8.6,-14.4,-15.7]:
		for y in [0.34,0.66]: rails.append(Transform3D(Basis.IDENTITY,Vector3(-6.35,y,z)))
	for i in 7: uprights.append(Transform3D(Basis.IDENTITY,Vector3(-6.35,0.42,-8.0-i*1.4 if i < 2 else -13.4-(i-2)*0.6)))
	var rail := BoxMesh.new()
	rail.size = Vector3(0.05,0.07,1.3)
	_batch("YardRails",rail,rails,[Color("b9a184")])
	var upright := BoxMesh.new()
	upright.size = Vector3(0.08,0.84,0.08)
	_batch("YardPosts",upright,uprights,[Color("a48c70")])
	_wall(Vector3(-6.35,0.5,-8.55),Vector3(0.12,1,1.4))
	_wall(Vector3(-6.35,0.5,-15.0),Vector3(0.12,1,2.8))
	_grass(Vector3(-9.0,0,-9.0),2.4,34)
	_grass(Vector3(-9.2,0,-15.4),2.2,30)
	# Resting places leave room between greetings, so the nearest one is never in doubt.
	animals.Pepper = Animal.new().configure("cat","Pepper",[Vector3(-8.9,0.02,-11.9),Vector3(-9.2,0.02,-10.2),Vector3(-9.5,0.02,-13.1)],Color("8d8fa0"))
	animals.Lid = Animal.new().configure("cat","Lid",[Vector3(-8.7,0.24 if "blanket" in state.owned else 0.18,-14.6)],Color("e8b27a"))
	animals.Biscuit = Animal.new().configure("dog","Biscuit",[Vector3(-7.1,0.02,-11.4),Vector3(-7.9,0.02,-13.6)],Color.WHITE)
	for id in animals:
		add_child(animals[id])
	animals.Pepper.rotation.y = PI/2
	animals.Lid.rotation.y = 1.1
	animals.Biscuit.rotation.y = PI/2

func _grass(where: Vector3, spread: float, count: int):
	var blades: Array = []
	for i in count:
		var a := i*2.39996
		var r := sqrt(float(i)/count)*spread
		blades.append(Transform3D(Basis(Vector3.FORWARD,sin(i*1.7)*0.35).scaled(Vector3(0.03,0.16+0.08*(i%3),0.05)),where+Vector3(cos(a)*r,0.13,sin(a)*r*0.4)))
	_batch("Grass",_ball(6),blades,[Color("6f8a72"),Color("8fa583"),Color("5f7a6c")])

func _garden():
	# The blossom tree and its bench. Crown is one batch, unlit like the campaign's.
	var tree := _node("BlossomTree",Vector3(7.4,0,-11.4))
	factory.rounded(tree,"Trunk",Vector3(0,1.7,0),0.16,0.30,3.4,Color("5f4c58"),true)
	for i in 5:
		var branch := factory.rounded(tree,"Branch",Vector3(sin(i*1.26)*0.55,3.3,cos(i*1.26)*0.55),0.05,0.11,1.9,Color("5f4c58"))
		branch.rotation = Vector3(cos(i*1.26)*0.62,0,-sin(i*1.26)*0.62)
	var puffs: Array = []
	for i in 46:
		var y := 1.0-2.0*(i+0.5)/46.0
		var r := sqrt(1.0-y*y)
		var a := i*2.39996
		var spread := 0.72+0.30*fmod(i*0.618,1.0)
		var size := 0.52+0.30*fmod(i*0.37,1.0)
		puffs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(size,size*0.74,size)),Vector3(cos(a)*r*2.3*spread,4.55+y*1.15*spread,sin(a)*r*2.2*spread)))
	var crown := _batch("Blossom",_ball(10),puffs,[Color("b98a9d"),Color("d3a7b3"),Color("e6c3c8"),Color("a87b92")],false,tree)
	crown.material_override.emission_enabled = true
	crown.material_override.emission = Color("3a2436")
	_bench(self,Vector3(5.75,0,-11.9))
	_wall(Vector3(5.8,0.4,-11.9),Vector3(0.6,0.8,1.8))
	_shade(Vector3(5.6,0,-11.8),1.8)
	_grass(Vector3(8.2,0,-9.4),2.0,30)
	_grass(Vector3(8.0,0,-14.6),2.2,36)
	petals = CPUParticles3D.new()
	petals.name = "Petals"
	petals.position = Vector3(6.6,4.4,-11.4)
	petals.amount = 26
	petals.lifetime = 8.0
	petals.preprocess = 8.0
	petals.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	petals.emission_box_extents = Vector3(2.6,0.6,2.6)
	petals.direction = Vector3(-1,-0.4,0.2)
	petals.gravity = Vector3(0,-0.10,0)
	petals.initial_velocity_min = 0.25
	petals.initial_velocity_max = 0.55
	petals.angular_velocity_min = -60
	petals.angular_velocity_max = 60
	var petal := PlaneMesh.new()
	petal.size = Vector2(0.07,0.05)
	var pink := StandardMaterial3D.new()
	pink.albedo_color = Color("e9c6cc")
	pink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pink.cull_mode = BaseMaterial3D.CULL_DISABLED
	petal.material = pink
	petals.mesh = petal
	add_child(petals)

func _canal():
	canal = ShaderMaterial.new()
	canal.shader = ground.shader
	canal.set_shader_parameter("water",1.0)
	canal.set_shader_parameter("moon_direction",MOON)
	var water := MeshInstance3D.new()
	water.name = "CanalWater"
	var plane := PlaneMesh.new()
	plane.size = Vector2(80,26)
	water.mesh = plane
	water.position = Vector3(0,-0.75,-33.0)
	water.material_override = canal
	add_child(water)
	_box(self,"CanalWall",Vector3(0,-0.5,-19.95),Vector3(26,1.1,0.3),Color("565968"))
	_box(self,"FarBank",Vector3(0,-0.2,-46.5),Vector3(90,1.6,2.0),Color("343a50"))
	var bars: Array = []
	for i in 27: bars.append(Transform3D(Basis.IDENTITY,Vector3(-6.2+i*0.477,0.55,-19.55)))
	var bar := BoxMesh.new()
	bar.size = Vector3(0.035,0.95,0.035)
	_batch("RailingBars",bar,bars,[Color("2f3b4e")])
	for y in [0.18,1.06]: _box(self,"Railing",Vector3(0,y,-19.55),Vector3(12.6,0.06,0.07),Color("2f3b4e"))
	var post := _node("CanalPost",Vector3(-2.4,0,-19.2))
	_box(post,"Letterbox",Vector3(0,1.1,0),Vector3(0.42,0.5,0.28),Color("b8503f"))
	_box(post,"Stand",Vector3(0,0.45,0),Vector3(0.10,0.9,0.10),Color("2f3b4e"))
	_box(post,"Slot",Vector3(0,1.22,0.145),Vector3(0.26,0.03,0.01),Color("241c22"))
	# Mira's spare camera, hung where the view is.
	var hook := _node("SpareCamera",Vector3(1.2,1.02,-19.45))
	_box(hook,"Body",Vector3.ZERO,Vector3(0.22,0.15,0.10),Color("4a3c3a"))
	var lens := factory.rounded(hook,"Lens",Vector3(0,0,0.08),0.05,0.055,0.07,Color("22242c"))
	lens.rotation.x = PI/2
	_box(hook,"Strap",Vector3(0,0.12,0),Vector3(0.02,0.12,0.02),Color("a8754f"))
	# Far bank silhouettes and the viaduct, batched.
	var blocks: Array = []
	var lights: Array = []
	for i in 22:
		var h := 3.0+fmod(i*2.37,5.0)
		var x := -44.0+i*4.2
		blocks.append(Transform3D(Basis.IDENTITY.scaled(Vector3(3.6,h,3.0)),Vector3(x,h*0.5,-49.0-(i%3)*2.0)))
		for w in 4:
			if (i*3+w*5)%4 != 0: lights.append(Transform3D(Basis.IDENTITY,Vector3(x-1.1+(w%2)*1.7,1.2+(w/2)*1.5,-47.3-(i%3)*2.0)))
	var unit := BoxMesh.new()
	_batch("FarHouses",unit,blocks,[Color("2f3550"),Color("363b58"),Color("2b3049")])
	var pane := BoxMesh.new()
	pane.size = Vector3(0.5,0.7,0.05)
	_batch("FarWindows",pane,lights,[Color("eab877"),Color("d49d62"),Color("f3d09a")],true)
	var piers: Array = [Transform3D(Basis.IDENTITY.scaled(Vector3(100,0.9,2.6)),Vector3(0,6.0,-41.0))]
	for i in 13: piers.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.1,6.6,2.0)),Vector3(-42.0+i*7.0,2.5,-41.0)))
	_batch("Viaduct",unit,piers,[Color("454862")])
	train = _node("NightTrain",Vector3(-70,6.45,-41.0))
	var cars: Array = []
	var windows: Array = []
	for i in 6:
		cars.append(Transform3D(Basis.IDENTITY.scaled(Vector3(7.4,2.1,2.0)),Vector3(-i*7.8,1.25,0)))
		for w in 6: windows.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.5,1.1,1.0)),Vector3(-i*7.8-2.9+w*1.16,1.55,1.03)))
	_batch("Carriages",unit,cars,[Color("26395a")],false,train)
	_batch("CarriageWindows",pane,windows,[Color("ffd48c"),Color("ffc674")],true,train)

func _people():
	_person("noor",Vector3(-5.25,0,2.35),PI/2)
	_person("ada",Vector3(4.7,0,-4.75),-PI/2-0.3)
	_person("jo",Vector3(4.05,0,8.45),-PI/2-0.25)
	_person(plan.visitor,Vector3(5.0,0,-13.3),-PI/2+0.35)

func _person(id: String, where: Vector3, yaw: float):
	var actor := Performer.new()
	actor.name = id.capitalize()
	actor.configure(id)
	actor.position = where
	actor.rotation.y = yaw
	add_child(actor)
	cast[id] = actor
	_wall(where+Vector3(0,0.8,0),Vector3(0.5,1.6,0.5))
	_shade(where,1.1)

func target(id: String, where: Vector3, label: String, value: Variant = null) -> Marker3D:
	var marker := Marker3D.new()
	marker.name = "Target_"+id.replace("lane_","")
	marker.position = where
	marker.set_meta("action_id",id)
	marker.set_meta("label",label)
	if value != null: marker.set_meta("value",value)
	marker.add_to_group("interactables")
	add_child(marker)
	return marker

func _targets():
	var names := {"rafi":"Rafi","mira":"Mira","conductor":"The conductor"}
	target("lane_stairs",Vector3(0,0,16.4),"Go upstairs · let the evening end")
	target("lane_cook",PLACES.noor+Vector3(0,0,0.5),"Cook something with Noor")
	target("lane_talk",PLACES.noor+Vector3(-0.2,0,-1.6),"Noor","noor")
	target("lane_shop",PLACES.ada+Vector3(0,0,0.6),"Ada's cart · small things")
	target("lane_talk",PLACES.ada+Vector3(0.2,0,-1.6),"Ada","ada")
	target("lane_quest",PLACES.jo,"Jo · yellow umbrella")
	target("lane_listen",PLACES.bench+Vector3(0.1,0,-1.0),names[plan.visitor]+" · by the bench")
	target("lane_camera",Vector3(1.2,0,-18.6),"Mira's spare camera · borrow it")
	target("lane_water",Vector3(-7.4,0,-9.7),"Water bowl")
	target("lane_dog",Vector3(-7.1,0,-11.4),"Biscuit · a walk?")
	for id in ["Pepper","Lid"]: cat_targets[id] = target("lane_cat",animals[id].position,id+" · say hello",id)

func _weather():
	if plan.weather not in ["drizzle"]: return
	rain = CPUParticles3D.new()
	rain.name = "Rain"
	rain.amount = 190
	rain.lifetime = 1.5
	rain.preprocess = 1.5
	rain.position = Vector3(0,7.0,-2)
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(7,1,17)
	rain.direction = Vector3(0.05,-1,0)
	rain.spread = 2
	rain.initial_velocity_min = 5
	rain.initial_velocity_max = 6.5
	var drop := BoxMesh.new()
	drop.size = Vector3(0.007,0.20,0.007)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.7,0.8,1.0,0.28)
	drop.material = mat
	rain.mesh = drop
	add_child(rain)

# --- live state -----------------------------------------------------------
func set_lamp(index: int, level: float):
	lamp_level[index] = level
	_sync_lamps()

func _sync_lamps():
	if "lamp_bulb" in state.get("owned",[]) and not has_meta("lamps_forgot"): lamp_level[CANAL_LAMP] = 1.0
	var uniform: Array = []
	for i in LAMPS.size():
		var level: float = lamp_level[i]
		lamp_nodes[i].light.light_energy = level*(2.6 if i < 5 else 1.9)
		lamp_nodes[i].light.visible = level > 0.01
		lamp_nodes[i].glow.material_override.albedo_color = Color("3b4052").lerp(Color("ffd694"),level)
		uniform.append(Vector4(LAMPS[i].x,LAMPS[i].y,LAMPS[i].z,level*(1.0 if i < 5 else 0.65)))
	for mat in [ground,canal]: mat.set_shader_parameter("lamps",uniform)

func pose_dish(dish: Dictionary):
	var tint := Color(str(dish.liquid))
	soup.material_override.albedo_color = tint
	var glaze: MeshInstance3D = bowl.get_node("Broth").get_child(0)
	glaze.material_override = soup.material_override
	var raw: Color = {"onion":Color("d9c0c6"),"tomatoes":Color("cf4f3e"),"ginger":Color("dcb878")}[dish.chop]
	for i in chopped.size():
		chopped[i].visible = true
		chopped[i].material_override.albedo_color = raw
		chopped[i].position = Vector3(0,0.085,-0.09+i*0.030)
	soup.get_parent().hide()
	bowl.get_node("Broth").hide()
	flame.hide()
	ladle.hide()
	knife.hide()

func cook(step: String, amount: int = 0):
	# Everything the panel says also happens on the counter.
	gesture = step
	gesture_time = 0.0
	match step:
		"chop":
			knife.show()
			knife.position.z = -0.24+amount*0.075
			for i in chopped.size():
				if i <= amount: chopped[i].position = Vector3(0.03*sin(i*2.1),0.058,-0.24+i*0.075)
		"heat":
			knife.hide()
			flame.show()
			flame.scale = Vector3(0.7,0.10,0.7) if amount == 0 else (Vector3(1.0,0.18,1.0) if amount == 1 else Vector3(1.25,0.34,1.25))
		"pour":
			for piece in chopped: piece.hide()
			soup.get_parent().show()
			ladle.show()
		"stir": ladle.show()
		"serve":
			bowl.get_node("Broth").show()
			ladle.hide()
			flame.hide()
	if reduced: _settle_gesture()

func _settle_gesture():
	knife.position.y = 0.12
	ladle.rotation.y = 0.0
	gesture = ""

func begin_flood():
	flood = _node("ImaginedFlood",Vector3.ZERO)
	var water := MeshInstance3D.new()
	water.name = "Water"
	var plane := PlaneMesh.new()
	plane.size = Vector2(11.4,32)
	water.mesh = plane
	water.position = Vector3(0,0,-1.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.20,0.46,0.62,0.52)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color("173a55")
	# _illustrated styling only touches opaque materials, so this stays water.
	water.add_child(Node3D.new())
	water.material_override = mat
	flood.add_child(water)
	for i in 11:
		var boat := _node("PaperBoat",Vector3(-4.2+fmod(i*3.7,8.4),0,12.0-i*2.55),flood)
		var hull := _box(boat,"Hull",Vector3(0,0.05,0),Vector3(0.20,0.10,0.46),[Color("f4ead2"),Color("e3d0b4"),Color("d7dfe6")][i%3])
		hull.scale.x = 0.8
		var sail := _box(boat,"Sail",Vector3(0,0.24,0),Vector3(0.02,0.30,0.24),Color("fbf3df"))
		sail.rotation.x = 0.35
		_glow(boat,Vector3(0,0.17,0.16),0.035)
		boats.append({"node":boat,"home":boat.position,"phase":i*0.9})
	leaf_piles.clear()
	for i in DRAINS.size():
		var pile := _node("LeafPile%d" % i,DRAINS[i],flood)
		var heap: Array = []
		for k in 34:
			var a := k*2.39996
			var r := sqrt(k/34.0)*0.62
			heap.append(Transform3D(Basis(Vector3(sin(k),1,cos(k)).normalized(),k*1.3).scaled(Vector3(0.13,0.018,0.09)),Vector3(cos(a)*r,0.16+0.12*(1.0-r),sin(a)*r)))
		_batch("Heap",_ball(6),heap,[Color("b5764f"),Color("d79a58"),Color("8a5a4b"),Color("e0b98a")],false,pile)
		_box(pile,"Grate",Vector3(0,0.02,0),Vector3(0.72,0.03,0.52),Color("23262f"))
		for k in 5: _box(pile,"Slot",Vector3(-0.24+k*0.12,0.037,0),Vector3(0.05,0.005,0.40),Color("0d0f15"))
		var marker := _glow(pile,Vector3(0,1.1,0),0.07,Color("bfe6ff"),1.2)
		marker.name = "Beacon"
		leaf_piles.append(pile)
		target("lane_drain",DRAINS[i],"Clear the leaves · one more handful",i).add_to_group("lane_quest")
	flood_level = 0.0 if not reduced else 1.0
	flood_target = 1.0
	_pose_flood()

func clear_drain(index: int, handfuls: int, cleared: int):
	var heap: Node3D = leaf_piles[index].get_node("Heap")
	heap.scale = Vector3.ONE*maxf(0.01,1.0-handfuls/3.0)
	if handfuls >= 3:
		heap.hide()
		leaf_piles[index].get_node("Beacon").hide()
		remove_target("lane_drain",index)
		flood_target = 1.0-cleared/3.0
		if reduced:
			flood_level = flood_target
			_pose_flood()

func end_quest():
	for node in get_tree().get_nodes_in_group("lane_quest"): node.queue_free()
	if is_instance_valid(flood): flood.queue_free()
	flood = null
	boats.clear()
	if has_meta("lamps_forgot"): remove_meta("lamps_forgot")
	for i in LAMPS.size(): if i != CANAL_LAMP: lamp_level[i] = 1.0
	lamp_level[CANAL_LAMP] = 0.0
	_sync_lamps()

func begin_lamplighter():
	set_meta("lamps_forgot",true)
	for i in 4:
		lamp_level[i] = 0.0
		var at: Vector3 = LAMPS[i]
		target("lane_lamp",Vector3(at.x*0.82,0,at.z),"Pass the light to the lamp",i).add_to_group("lane_quest")
	_sync_lamps()

func remove_target(action: String, value: Variant):
	for node in get_children():
		if node is Marker3D and node.get_meta("action_id","") == action and (value == null or node.get_meta("value") == value):
			node.remove_from_group("interactables")
			node.queue_free()

func _pose_flood():
	if not is_instance_valid(flood): return
	flood.get_node("Water").position.y = lerpf(-0.05,0.20,flood_level)
	for boat in boats:
		var drift := Vector3.ZERO if reduced else Vector3(sin(elapsed*0.31+boat.phase)*0.5,sin(elapsed*1.4+boat.phase)*0.018,cos(elapsed*0.23+boat.phase)*0.6)
		boat.node.position = boat.home+drift+Vector3(0,lerpf(0.02,0.20,flood_level),0)
		if not reduced: boat.node.rotation = Vector3(0,sin(elapsed*0.2+boat.phase)*1.2+boat.phase,sin(elapsed*1.1+boat.phase)*0.07)

func fill_water():
	get_node("BowlWater").show()
	animals.Biscuit.eat()

func subjects() -> Dictionary:
	# What Mira's camera can recognise: position and how far away still counts.
	var found := {"moon":[global_position+MOON.normalized()*400.0,900.0],"umbrella":[Vector3(4.05,2.4,8.8),16.0],"tree":[Vector3(7.4,4.2,-11.4),22.0],
		"counter":[Vector3(-4.3,1.4,2.2),12.0],"lights":[Vector3(0,4.1,6.9),14.0],"canal":[Vector3(0,-0.6,-27.0),18.0]}
	if absf(train.position.x) < 34.0: found.train = [train.global_position+Vector3(-14,1,0),80.0]
	for id in cast: found[id] = [cast[id].global_position+Vector3(0,1.35,0),9.0]
	for id in animals: found[id] = [animals[id].global_position+Vector3(0,0.25,0),7.0]
	return found

func look(from: Vector3, at: Vector3, seconds: float = 0.9, fov: float = 46.0):
	# Cinematic views glide from wherever the player was looking; reduced motion cuts.
	if camera_tween and camera_tween.is_valid(): camera_tween.kill()
	var goal := Transform3D(Basis.IDENTITY,from).looking_at(at,Vector3.UP)
	var current := get_viewport().get_camera_3d() if is_inside_tree() else null
	if reduced or seconds <= 0.0 or current == null:
		scene_camera.global_transform = goal
		scene_camera.fov = fov
	else:
		if current != scene_camera:
			scene_camera.global_transform = current.global_transform
			scene_camera.fov = current.fov
		camera_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		camera_tween.tween_property(scene_camera,"global_transform",goal,seconds)
		camera_tween.tween_property(scene_camera,"fov",fov,seconds)
	scene_camera.current = true

var glide_goal: Camera3D
var glide_from: Transform3D
var glide_time := 0.0
var glide_seconds := 0.0
func glide(goal: Camera3D, seconds: float):
	# Hand the picture back to the player's own camera, wherever it is by then.
	glide_goal = goal
	glide_from = scene_camera.global_transform
	glide_time = 0.0
	glide_seconds = seconds

func stop_glide():
	glide_goal = null
	if camera_tween and camera_tween.is_valid(): camera_tween.kill()

func _thin_out():
	# Eyelashes, buttons and paws stop costing draws once they are under a pixel
	# or two; silhouettes, faces and clothes always stay.
	for owner_ in cast.values()+animals.values():
		for mesh in owner_.find_children("*","MeshInstance3D",true,false):
			var size: Vector3 = mesh.mesh.get_aabb().size*mesh.global_basis.get_scale()
			var longest := maxf(size.x,maxf(size.y,size.z))
			if longest < 0.13: mesh.visibility_range_end = 7.5 if longest < 0.07 else 12.0

func style_new():
	var art := get_node_or_null("IllustratedWorld")
	if art != null: art.apply_settings(preferences)

func note_purchase(snapshot: Dictionary):
	state = snapshot
	_sync_lamps()

func errand_spot(id: String) -> Vector3:
	# Beside, not on top of, the person or thing that already has a use.
	var nudge := {"noor":Vector3(0.1,0,-3.0),"ada":Vector3(-0.3,0,2.1),"jo":Vector3(-0.4,0,-1.7),"bench":Vector3(0.5,0,1.5),"shelter":Vector3(-0.5,0,2.6)}
	return PLACES[id]+nudge.get(id,Vector3.ZERO)

func errand_prop(kind: String) -> Node3D:
	var prop := Node3D.new()
	prop.name = "ErrandProp"
	match kind:
		"jar":
			factory.rounded(prop,"Jar",Vector3.ZERO,0.065,0.06,0.13,Color("d08a4c"))
			factory.rounded(prop,"Lid",Vector3(0,0.075,0),0.068,0.068,0.03,Color("e9dcc4"))
		"parcel":
			_box(prop,"Parcel",Vector3.ZERO,Vector3(0.24,0.15,0.17),Color("b98f63"))
			_box(prop,"String",Vector3.ZERO,Vector3(0.246,0.156,0.02),Color("ead9b5"))
		"book":
			_box(prop,"Cover",Vector3.ZERO,Vector3(0.15,0.035,0.20),Color("6d4a68"))
			_box(prop,"Pages",Vector3(0.004,0,0.004),Vector3(0.146,0.025,0.198),Color("efe4cc"))
		"letter": _box(prop,"Letter",Vector3.ZERO,Vector3(0.18,0.006,0.12),Color("f1e7d0"))
		"star": _sign(prop,"★",Vector3.ZERO,0.0,48,Color("fff0c4")).double_sided = true
	return prop

func apply_preferences(value: bool):
	reduced = value
	for node in [petals,rain,steam]: if is_instance_valid(node): node.visible = not value
	for mat in [ground,canal]: mat.set_shader_parameter("motion",0.0 if value else 1.0)
	for id in animals: animals[id].set_still(value)
	if value:
		if camera_tween and camera_tween.is_valid(): camera_tween.custom_step(10.0)
		_settle_gesture()
		flood_level = flood_target
		_pose_flood()
		train.position.x = 12.0 # A resting train is still part of the view.
	else: train_clock = 0.0

func set_paused(value: bool):
	paused = value
	for id in animals: animals[id].paused = value
	for node in [petals,rain,steam]: if is_instance_valid(node): node.speed_scale = 0.0 if value else 1.0
	if camera_tween and camera_tween.is_valid():
		if value: camera_tween.pause()
		else: camera_tween.play()

func _process(delta: float):
	if paused: return
	elapsed += delta
	for id in cat_targets: cat_targets[id].position = Vector3(animals[id].position.x,0,animals[id].position.z)
	if is_instance_valid(glide_goal) and scene_camera.current:
		glide_time += delta
		var t := smoothstep(0.0,1.0,clampf(glide_time/glide_seconds,0.0,1.0))
		scene_camera.global_transform = glide_from.interpolate_with(glide_goal.global_transform,t)
		scene_camera.fov = lerpf(50.0,glide_goal.fov,t)
	if reduced: return
	train_clock = fmod(train_clock+delta,TRAIN_PERIOD)
	train.position.x = -62.0+train_clock*8.4
	train.visible = train.position.x < 112.0
	if not is_equal_approx(flood_level,flood_target): flood_level = move_toward(flood_level,flood_target,delta*0.30)
	_pose_flood()
	if gesture.is_empty(): return
	gesture_time += delta
	match gesture:
		"chop": knife.position.y = 0.12+0.16*absf(cos(minf(gesture_time/0.18,1.0)*PI*0.5+PI*0.5)-1.0)*(1.0 if gesture_time > 0.18 else gesture_time/0.18)
		"stir": ladle.rotation.y += delta*5.0*maxf(0.0,1.0-gesture_time/1.3)
	if gesture_time > 1.4: gesture = ""

func _exit_tree():
	if environment != null: environment.sky = null
