@tool
extends Node3D

const Rules = preload("res://maps/map_rules.gd")
const PRODUCTS = preload("res://stalls.gd").STOCK
const LEVELS := [1.025, 0.725, 0.425, 0.125]
const MAX_HEIGHT := 0.236
static var _meshes := {}

@export var model := ""
@export_range(1,20000,1) var length := 13
@export var front: Array = [{"item":4,"width":13,"capacity":20,"initial":20,"total":-1,"delay":3.0,"interval":1.0,"batch":1}]
@export var back: Array = []

var _door_motion: Tween
var _zones := []
var _half_length := 0.0
var _half_depth := Rules.CELL*0.5


func _ready() -> void:
	_reset()
	set_physics_process(not Engine.is_editor_hint())


func _reset() -> void:
	_half_length = length * Rules.CELL * 0.5
	if model:
		var size := Rules.Free.Zone.size(model)
		_half_length = size.x*0.5
		_half_depth = size.z*0.5
		if has_node("Visual"):
			Rules.Displays.configure($Visual)
		else:
			for node in [$LeftEnd,$RightEnd,$Beams,$Uprights,$Tickets,$Trays]: node.hide()
			if not has_node(model): add_child(Rules.Free.Zone.visual(model))
		$Collision/HitBox37.shape.size = size
		$Collision/HitBox37.position.y = size.y*0.5
		$Front.position.z = _half_depth+Rules.CELL*0.5
		if has_node("Back"): $Back.position.z = -$Front.position.z
	else:
		_build_frame()
	$Collision/HitBox37.shape.size.x = _half_length * 2.0
	$Front/Shape.shape.size.x = _half_length * 2.0
	if has_node("Back"):
		$Back/Shape.shape.size.x = _half_length * 2.0
	_zones.clear()
	_face(front, 1)
	if has_node("Back"):
		_face(back, -1)


func _column_x(column: int) -> float:
	return (column+0.5)*(_half_length*2.0/length) - _half_length


func _build_frame() -> void:
	# 只有通长梁和背板随长度伸缩，端板、每格托盘和价签各自定位。
	$LeftEnd.position.x = -_half_length
	$RightEnd.position.x = _half_length
	$Beams.scale.x = length*Rules.CELL - 0.06
	var double_sided := has_node("Back")
	var spine := 0.0 if double_sided else -0.221
	$Beams/Backboard.position.z = spine
	$Beams/Cap.position.z = spine
	var supports: MultiMesh = $Uprights.multimesh
	supports.instance_count = length-1
	for i in supports.instance_count:
		supports.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3((i+1)*Rules.CELL-_half_length,0.55,spine)))
	var trays: MultiMesh = $Trays.multimesh
	var tags: MultiMesh = $Tickets.multimesh
	trays.instance_count = length * LEVELS.size()
	tags.instance_count = trays.instance_count * (2 if double_sided else 1)
	var rear := Basis(Vector3.UP,PI)
	for column in length:
		var x := _column_x(column)
		# 最外两格给侧板让出 4 厘米，商品和价签仍对齐格心。
		var end := 1 if column == 0 else -1 if column == length-1 else 0
		var tray := Basis.from_scale(Vector3(0.92 if end else 1.0,1,1))
		for layer in LEVELS.size():
			var i := column*LEVELS.size() + layer
			var y: float = LEVELS[layer]
			trays.set_instance_transform(i,Transform3D(tray,Vector3(x+end*0.02,y-0.006,0)))
			tags.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3(x,y-0.031,0.244)))
			if double_sided:
				tags.set_instance_transform(i+trays.instance_count,Transform3D(rear,Vector3(x,y-0.031,-0.244)))


func _face(parts: Array, side: int) -> void:
	if not Rules.valid_face(parts,length,model):
		push_error("货架 %s 的%s面分区或库存配置无效" % [name, "正" if side == 1 else "背"])
		return
	var start := 0
	for part: Dictionary in parts:
		var stock := {
			"config":part, "side":side, "start":start, "remaining":part.initial,
			"reserve":-1 if part.total == -1 else part.total - part.initial,
			"wait":float(part.delay), "display":null
		}
		if is_inside_tree():
			stock.display = _display(part, start, side)
		_zones.append(stock)
		start += part.width
	assert(start == length)


func _display(part: Dictionary, start: int, side: int) -> MultiMesh:
	if _meshes.is_empty():
		var store := (load("res://pipmart.glb") as PackedScene).instantiate()
		for group in store.find_children("Stock_*","MultiMeshInstance3D",true,false):
			_meshes[String(group.name).trim_prefix("Stock_")] = group.multimesh.mesh
		store.free()
	var mesh: Mesh = _meshes[PRODUCTS[part.item]]
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = part.capacity
	if Rules.Displays.MODELS.has(model):
		Rules.Displays.arrange(batch,model,part.item,start,part.width,side)
	else:
		_arrange_basic(batch,part,start,side)
	batch.visible_instance_count = part.initial
	var display := MultiMeshInstance3D.new()
	display.name = "Goods_%s_%02d" % ["Front" if side == 1 else "Back", start]
	display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	display.multimesh = batch
	add_child(display)
	return batch


func _arrange_basic(batch: MultiMesh, part: Dictionary, start: int, side: int) -> void:
	var bounds := batch.mesh.get_aabb()
	var double_sided := has_node("Back")
	var depth := 0.20 if double_sided else 0.32
	var factor := minf(0.40 / bounds.size.x, minf(MAX_HEIGHT / bounds.size.y, depth / bounds.size.z))
	var levels: Array = Rules.Free.Zone.LEVELS[model] if model else LEVELS
	var rows := ceili(float(Rules.LEVELS)/levels.size())
	if model:
		depth = (_half_depth-0.08)/rows
		factor = minf(0.84*_half_length*2.0/length/bounds.size.x,minf(0.38/bounds.size.y,depth*0.88/bounds.size.z))
	var base := bounds.get_center()
	base.y = bounds.position.y
	var basis3 := Basis(Vector3.UP, 0.0 if side == 1 else PI).scaled(Vector3.ONE*factor)
	for i in part.capacity:
		var column: int = i % part.width
		var layer := floori(float(i) / part.width)
		var x := _column_x(start + column)
		var z := side*0.13 if double_sided else 0.067
		if model: z = side*(_half_depth-0.05-depth*(0.5+floori(float(layer)/levels.size())))
		var p := Vector3(x,levels[layer%levels.size()],z)
		batch.set_instance_transform(i, Transform3D(basis3, p - basis3*base))


func _at(local_pos: Vector3) -> Dictionary:
	if _half_length == 0.0:
		_reset()
	if not local_pos.is_finite() or local_pos.x < -_half_length or local_pos.x >= _half_length:
		return {}
	var depth := absf(local_pos.z)
	if depth < _half_depth or depth >= _half_depth+Rules.CELL:
		return {}
	var column := floori((local_pos.x + _half_length)*length/(_half_length*2.0))
	for zone in _zones:
		if zone.side * local_pos.z > 0 and column >= zone.start and column < zone.start + zone.config.width:
			return zone
	return {}


func peek(local_pos: Vector3) -> Dictionary:
	var zone := _at(local_pos)
	if zone.is_empty():
		return {}
	return {"item":zone.config.item, "remaining":zone.remaining}


func try_take(local_pos: Vector3) -> int:
	return take_from_zone(_at(local_pos))


func reset_stock() -> void:
	for zone in _zones:
		var part: Dictionary = zone.config
		zone.remaining = part.initial
		zone.reserve = -1 if part.total == -1 else part.total-part.initial
		zone.wait = float(part.delay)
		if zone.display:
			zone.display.visible_instance_count = zone.remaining


func take_from_zone(zone: Dictionary) -> int:
	if zone.is_empty() or zone.remaining == 0:
		return -1
	if zone.remaining == zone.config.capacity:
		zone.wait = float(zone.config.delay)
	zone.remaining -= 1
	if zone.display:
		zone.display.visible_instance_count = zone.remaining
	if model in ["soda_case","chest_case"] and is_inside_tree() and not Engine.is_editor_hint():
		_open_case()
	return zone.config.item


func _open_case() -> void:
	var hinge := get_node_or_null("Visual/PMHinge") as Node3D
	if not hinge: return
	if _door_motion: _door_motion.kill()
	var target := Vector3(-78,0,0) if model=="chest_case" else Vector3(0,88,0)
	_door_motion = create_tween().set_trans(Tween.TRANS_SINE)
	_door_motion.tween_property(hinge,"rotation_degrees",target,0.24)
	_door_motion.tween_interval(0.48)
	_door_motion.tween_property(hinge,"rotation_degrees",Vector3.ZERO,0.32)


func advance(delta: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	if _half_length == 0.0:
		_reset()
	for zone in _zones:
		var config: Dictionary = zone.config
		if zone.remaining >= config.capacity or zone.reserve == 0:
			continue
		zone.wait -= delta
		while zone.wait <= 0.0 and zone.remaining < config.capacity and zone.reserve != 0:
			var count := mini(config.batch, config.capacity - zone.remaining)
			if zone.reserve > 0:
				count = mini(count, zone.reserve)
				zone.reserve -= count
			zone.remaining += count
			zone.wait += config.interval
			if zone.display:
				zone.display.visible_instance_count = zone.remaining


func _physics_process(delta: float) -> void:
	advance(delta)
