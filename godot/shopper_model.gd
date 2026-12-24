extends Node3D

const Race = preload("res://race.gd")
const MODELS := [
	preload("res://characters/character-female-b.glb"),
	preload("res://characters/character-male-a.glb"),
	preload("res://characters/character-female-c.glb"),
	preload("res://characters/character-male-d.glb"),
]
const SCALES := [2.54, 2.65, 2.37, 2.56]
const COLORS := [Color("ed5442"), Color("37a4fc"), Color("ffb32b"), Color("985ce4")]
const FOOT_RADIUS := 0.59
const INK := Color("143f47")
const GOLD := Color("ffcf42")

var pointer := Node3D.new()
var stars := Node3D.new()
var _model: Node3D
var _anim: AnimationPlayer
var _rig: Skeleton3D
var _torso: int
var _head: int
var _left: int
var _right: int
var _grip := 0.0
var _speed := 0.0
var _bag: BoneAttachment3D
var skin := -1


static func character(index: int) -> Node3D:
	var actor: Node3D = MODELS[index].instantiate()
	actor.scale = Vector3.ONE * SCALES[index]
	return actor


func dress(index: int) -> void:
	if index==skin: return
	if _model: _model.free()
	skin = index
	_grip = 0.0
	_speed = 0.0
	_model = character(index)
	add_child(_model)
	_anim = _model.find_children("*", "AnimationPlayer")[0]
	_rig = _model.find_children("*", "Skeleton3D")[0]
	_torso = _rig.find_bone("torso")
	_head = _rig.find_bone("head")
	_left = _rig.find_bone("arm-left")
	_right = _rig.find_bone("arm-right")
	assert(mini(_torso, mini(_left, _right)) >= 0)
	assert(_head >= 0 and _anim.has_animation(&"die"))
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_anim.deterministic = true
	for clip in [&"idle", &"walk"]:
		_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_anim.play(&"idle")
	_anim.advance(0.0)
	_make_bag()
	# 第 20 层绘制角色及随身物品，车和脚圈不参与。
	for part: MeshInstance3D in _model.find_children("*","MeshInstance3D",true,false):
		part.set_layer_mask_value(20,true)


func setup(index: int) -> void:
	dress(index)
	add_child(stars)
	stars.hide()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.49
	ring.outer_radius = FOOT_RADIUS
	ring.rings = 28
	ring.ring_segments = 6
	mark(self, ring, COLORS[index], Vector3.UP * 0.073)
	add_child(pointer)
	for border in [true, false]:
		var arrow := PrismMesh.new()
		arrow.size = Vector3(0.55, 0.42, 0.075) if border else Vector3(0.39, 0.29, 0.10)
		var tip := mark(pointer, arrow, INK if border else GOLD, Vector3.ZERO)
		# 保持头顶箭头覆盖角色，不让头发穿过箭头。
		tip.set_layer_mask_value(20,true)
		tip.rotation = Vector3(-0.83, 0.275, PI)


func head_position() -> Vector3:
	return _rig.to_global(_rig.get_bone_global_pose(_head).origin)


func move(direction: Vector3, speed: float, pushing: bool, carrying: bool, delta: float, stun: float) -> void:
	_bag.visible = carrying
	stars.visible = stun > 0.0
	if stars.visible:
		_grip = 0.0
		_speed = 0.0
		# Sample the rig's fall in both directions so a late snapshot also recovers on time.
		var down := smoothstep(0.0,0.28,Race.STUN_TIME-stun)*smoothstep(0.0,0.37,stun)
		if _anim.current_animation != &"die": _anim.play(&"die")
		# The exact end of this one-shot clip clears the active animation.
		_anim.seek(minf(down,0.9999)*_anim.current_animation_length,true)
		stars.position = to_local(head_position()) + Vector3.UP*1.02
		stars.rotation.y = Time.get_ticks_msec()*0.006
		stars.scale = Vector3.ONE*maxf(0.01,smoothstep(0.0,0.2,stun))
		return
	if not direction.is_zero_approx():
		# The Kenney models face +Z.
		_model.rotation.y = lerp_angle(_model.rotation.y, atan2(direction.x, direction.z), 1.0 - exp(-20.0 * delta))
	_speed = lerpf(_speed, speed, 1.0 - exp(-12.5 * delta))
	var walking := _speed > 0.12
	var clip := &"walk" if walking else &"idle"
	if _anim.current_animation != clip:
		_anim.play(clip, 0.12)
	_anim.advance(delta * clampf(_speed / 2.1, 0.6, 2.4) if walking else delta)

	# Stabilize the shoulders against the handle while retaining the animated stride.
	_grip = move_toward(_grip, float(pushing), delta * 7.0)
	if _grip > 0.0:
		var lift := Quaternion(Vector3.RIGHT, -0.53)
		_pose(_torso, Quaternion.IDENTITY)
		_pose(_left, lift * Quaternion(Vector3.UP, -PI / 2))
		_pose(_right, lift * Quaternion(Vector3.UP, PI / 2))
	if carrying:
		_rig.set_bone_pose_rotation(_right, Quaternion.from_euler(Vector3(0.0, 0.87, 0.15)))


func _pose(bone: int, target: Quaternion) -> void:
	_rig.set_bone_pose_rotation(bone, _rig.get_bone_pose_rotation(bone).slerp(target, _grip))


func _make_bag() -> void:
	_bag = BoneAttachment3D.new()
	_rig.add_child(_bag)
	_bag.bone_name = &"torso"
	_bag.hide()
	var hand := Vector3(-0.25, 0.075, 0.19)
	var loop := TorusMesh.new()
	loop.inner_radius = 0.035
	loop.outer_radius = 0.053
	loop.rings = 16
	loop.ring_segments = 6
	mark(_bag, loop, INK, hand + Vector3.DOWN * 0.044).rotation.x = PI / 2
	block(_bag, GOLD, hand + Vector3.DOWN * 0.122, Vector3(0.19, 0.158, 0.12))
	block(_bag, Color("fff1cd"), hand + Vector3.DOWN * 0.066, Vector3(0.2, 0.044, 0.13))
	block(_bag, INK, hand + Vector3(0, -0.14, 0.061), Vector3(0.064, 0.041, 0.005))


static func mark(parent: Node3D, mesh: PrimitiveMesh, color: Color, at: Vector3) -> MeshInstance3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = color
	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.material_override = paint
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.position = at
	parent.add_child(model)
	return model


static func block(parent: Node3D, color: Color, at: Vector3, size: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mark(parent, mesh, color, at)
