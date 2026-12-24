@tool
extends Node3D

signal checkout_finished(player_id: int)

# 扫码窗略高于传送带，推车在同一横坐标停靠。
const MODEL_SCALE := preload("res://maps/map_rules.gd").CELL / 0.938322
const SOURCE_SCANNER := Vector3(0.323,0.93,0)
const SCANNER := SOURCE_SCANNER * MODEL_SCALE

@export var model := ""
@export_range(0.1, 10.0, 0.1) var seconds_per_item := 0.58
var owner_id := -1
var remaining := 0.0

func _ready() -> void:
	if not model: return
	var zone = preload("res://maps/zone_d.gd")
	var size: Vector3 = zone.size(model)
	$Visual53.hide()
	add_child(zone.visual(model))
	$Collision/HitBox49.shape = BoxShape3D.new()
	$Collision/HitBox49.shape.size = size
	$Collision/HitBox49.position.y = size.y*0.5
	$Front.position.z = (size.z+0.5)*0.5
	$Gate.position.z = $Front.position.z
	$Front/Zone.shape = $Front/Zone.shape.duplicate()
	$Front/Zone.shape.size.x = size.x
	$Gate/Barrier.shape = $Front/Zone.shape


func scanner() -> Vector3:
	return SOURCE_SCANNER if model else SCANNER


func dock_position() -> Vector3:
	return transform*Vector3(scanner().x,0,$Front.position.z)


func can_enter(player_id: int) -> bool:
	return owner_id < 0 or owner_id == player_id

func try_lock(player_id: int, local_pos: Vector3, units: int) -> bool:
	if not local_pos.is_finite() or player_id < 0 or owner_id >= 0 or units <= 0:
		return false
	var offset := local_pos - ($Front as Area3D).position
	var half: Vector3 = $Front/Zone.shape.size * 0.5
	if absf(offset.x) >= half.x or offset.z < -half.z or offset.z >= half.z:
		return false
	owner_id = player_id
	remaining = seconds_per_item * units
	$Gate/Barrier.set_deferred("disabled",false)
	return true

func release(player_id: int) -> void:
	if player_id != owner_id:
		return
	owner_id = -1
	remaining = 0.0
	$Gate/Barrier.set_deferred("disabled",true)

func advance(delta: float) -> void:
	if owner_id < 0 or delta <= 0 or not is_finite(delta):
		return
	remaining -= delta
	if remaining <= 0.0:
		var customer := owner_id
		release(customer)
		checkout_finished.emit(customer)

func _physics_process(delta: float) -> void:
	advance(delta)
