extends MultiMeshInstance3D
# Shoe prints left on a wet floor. One pooled draw call; the oldest print is
# reused. Prints dry slowly instead of vanishing, and stay still in reduced motion.
const CAPACITY := 56
const SHADER = preload("res://world/wet_footprint.gdshader")
var drying_seconds := 16.0
var next_slot := 0
var ages: PackedFloat32Array
var kept: PackedByteArray

func _init():
	name = "WetFootprints"
	var quad = PlaneMesh.new()
	quad.size = Vector2(0.17,0.36)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = CAPACITY
	ages.resize(CAPACITY)
	kept.resize(CAPACITY)
	for i in CAPACITY: _clear(i)
	var mat = ShaderMaterial.new()
	mat.shader = SHADER
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Instances move after culling bounds are first computed.
	custom_aabb = AABB(Vector3(-60,-1,-60),Vector3(120,4,120))

func _clear(i: int):
	ages[i] = -1.0
	multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*0.0001),Vector3(0,-5,0)))
	multimesh.set_instance_custom_data(i,Color(0,0,0,0))

func press(where: Vector3, yaw: float, side: int, keep: bool = false):
	# `keep` prints are authored scenery and never dry or get recycled.
	var slot := -1
	for attempt in CAPACITY:
		var candidate := (next_slot+attempt)%CAPACITY
		if kept[candidate] == 0:
			slot = candidate
			break
	if slot < 0: return
	next_slot = (slot+1)%CAPACITY
	ages[slot] = 0.0
	kept[slot] = 1 if keep else 0
	var local := to_local(where) if is_inside_tree() else where
	local.y = 0.031
	multimesh.set_instance_transform(slot,Transform3D(Basis(Vector3.UP,yaw+(0.07 if side == 0 else -0.07)),local))
	multimesh.set_instance_custom_data(slot,Color(1.0,float(side),0,0))

func visible_prints() -> int:
	var count := 0
	for age in ages: if age >= 0.0: count += 1
	return count

func _process(delta: float):
	for i in CAPACITY:
		if ages[i] < 0.0 or kept[i] == 1: continue
		ages[i] += delta
		if ages[i] >= drying_seconds: _clear(i)
		else: multimesh.set_instance_custom_data(i,Color(1.0-ages[i]/drying_seconds,multimesh.get_instance_custom_data(i).g,0,0))

func trail(from: Vector3, to: Vector3, stride: float = 0.62):
	# A finished walk somebody else already took, e.g. Jo crossing the roof.
	var path := to-from
	path.y = 0
	var forward := path.normalized()
	var across := Vector3(-forward.z,0,forward.x)
	var yaw := atan2(forward.x,forward.z)
	for i in int(path.length()/stride):
		var side := i%2
		press(from+forward*(i+0.5)*stride+across*(0.1 if side == 1 else -0.1)+across*sin(i*0.8)*0.06,yaw,side,true)
