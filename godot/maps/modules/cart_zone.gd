@tool
extends Node3D

signal stock_changed

const CART := preload("res://maps/modules/cart.tscn")
const Rules := preload("res://maps/map_rules.gd")

@export var model := ""
@export_range(1, 8, 1) var capacity := 3:
	set(value):
		capacity = clampi(value, 1, 8)
		available = capacity
		_elapsed = 0.0
		if is_node_ready():
			# 重开对局只恢复库存，复用现有车体。
			if $Carts.get_child_count() == capacity:
				_sync()
			else:
				_build_row()
@export_range(0.1, 300.0, 0.1, "or_greater", "suffix:s") var refill_seconds := 3.0:
	set(value):
		refill_seconds = value if is_finite(value) and value > 0.0 else 3.0

var available := capacity
var can_refill: Callable
var _elapsed := 0.0
var _extent := Vector3.ZERO

func _ready() -> void:
	_build_row()
	set_physics_process(not Engine.is_editor_hint())

static func make_cart() -> Node3D:
	var cart := CART.instantiate() as Node3D
	var mesh := cart.get_node("Visual60/Cart") as MeshInstance3D
	var size := mesh.get_aabb().size * (mesh.get_parent() as Node3D).scale
	cart.scale = Vector3.ONE * (Rules.CELL / size.z)
	cart.get_node("Collision").free()
	mesh.material_override = preload("res://maps/modules/cart_finish.tres")
	return cart

func pickup_step() -> int:
	return ceili(Rules.cart_length(maxi(1,available)))

func pickup_distance() -> float:
	return span(maxi(1,available))


func span(count: int) -> float:
	if model: return Rules.Free.Zone.size(model).x+(count-1)*Rules.PITCH*Rules.CELL
	return Rules.cart_length(count)*Rules.CELL

func _build_row() -> void:
	for child in $Carts.get_children():
		if not child.owner:
			child.free()
	for i in capacity:
		var cart := make_cart() if not model else Node3D.new()
		if model:
			cart.add_child(Rules.Free.Zone.visual(model))
			var size := Rules.Free.Zone.size(model)
			_extent = Vector3(size.z,size.y,size.x)
		cart.name = "Cart_%02d" % (i+1)
		# 模型手柄在 -X，旋转后朝队尾 +Z。
		cart.rotation.y = PI * 0.5
		$Carts.add_child(cart)
		if i == 0 and not model:
			var mesh := cart.get_node("Visual60/Cart") as MeshInstance3D
			var size := mesh.get_aabb().size * (mesh.get_parent() as Node3D).scale * cart.scale
			_extent = Vector3(size.z,size.y,size.x)
		# 每个车位从固定的最内端开始计算，取车和补车都不挪动其他车。
		cart.position.z = (_extent.z - Rules.CELL)*0.5 + i*Rules.PITCH*Rules.CELL
	_sync()

func _sync() -> void:
	if $Carts.get_child_count() != capacity:
		return
	for i in capacity:
		$Carts.get_child(i).visible = i < available
	var hit := $Collision/Row as CollisionShape3D
	hit.disabled = available == 0
	var span := pickup_distance()
	var box := hit.shape as BoxShape3D
	box.size = Vector3(_extent.x,_extent.y,span)
	hit.position = Vector3(0,_extent.y*0.5,(span-Rules.CELL)*0.5)
	$Front.position.z = span
	if model:
		if not $Front/Zone.shape.resource_local_to_scene:
			$Front/Zone.shape = $Front/Zone.shape.duplicate()
			$Front/Zone.shape.resource_local_to_scene = true
		$Front/Zone.shape.size.x = _extent.x
	$Front/Zone.disabled = available == 0

func can_take(local_pos: Vector3) -> bool:
	if available == 0 or not local_pos.is_finite():
		return false
	var gap := local_pos.z - pickup_distance()
	return absf(local_pos.x) <= (_extent.x if model else Rules.CELL)*0.5 and gap >= -0.001 and gap < Rules.CELL

func try_take(local_pos: Vector3) -> bool:
	if not can_take(local_pos):
		return false
	available -= 1
	_sync()
	stock_changed.emit()
	return true

func advance(delta: float) -> void:
	if available >= capacity or delta <= 0 or not is_finite(delta):
		return
	_elapsed += delta
	if _elapsed < refill_seconds:
		return
	var before := available
	while _elapsed >= refill_seconds and available < capacity:
		if can_refill.is_valid() and not can_refill.call(available+1):
			_elapsed = refill_seconds
			break
		_elapsed -= refill_seconds
		available += 1
	if available == capacity:
		_elapsed = 0.0
	if available != before:
		_sync()
		stock_changed.emit()

func _physics_process(delta: float) -> void:
	advance(delta)
