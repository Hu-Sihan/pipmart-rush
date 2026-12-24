extends Node3D

const Model = preload("res://shopper_model.gd")
const Race = preload("res://race.gd")
# Stock names in the GLB, indexed by the product IDs used in race snapshots.
const STOCK := [
	"Strawberry", "Loaf", "Milk", "肉盒_切片", "Chips", "包装_paper_ff9bb0",
	"Green", "Pear", "Apple", "Orange", "鲜冻_0_68b9ca", "鲜冻_1_aa90e0",
	"MintChip", "Sundae", "Cola", "Cookies", "Donut", "Baguette", "Croissant",
	"菜心_青菜", "冰鲜鲈鱼", "包装_soap_7bdbb5", "包装_jug_41c6e3", "包装_basin_acd94e",
	"包装_tin_15948a", "包装_bottle_ffdc54",
]

var _products: Array[Mesh] = []
var _scales := PackedFloat32Array()
var _offsets := PackedVector3Array()
var _marker: Node3D
var _groups := []
var _hidden := []
var _positions: Array[PackedVector3Array]


func setup(store: Node3D, race: Race) -> void:
	_positions = race.positions
	for shelf in Race.shelves:
		_groups.append([])
		_hidden.append([])
		_positions[shelf.slot].clear()
	var stock := {}
	for display in store.find_children("Stock_*", "MultiMeshInstance3D", true, false):
		var key := String(display.name).trim_prefix("Stock_")
		stock[key] = display.multimesh.mesh
		_bind(display,key)
	for shelf in Race.shelves:
		assert(_positions[shelf.slot].size()==shelf.capacity,
			"Stock mismatch at %s: %d vs %d" % [shelf.center,_positions[shelf.slot].size(),shelf.capacity])
	setup_products(stock)
	_marker = Node3D.new()
	add_child(_marker)
	_marker.hide()
	for border in [true, false]:
		var torus := TorusMesh.new()
		torus.inner_radius = 0.20 if border else 0.23
		torus.outer_radius = 0.40 if border else 0.37
		torus.rings = 24
		torus.ring_segments = 8
		Model.mark(_marker, torus, Model.INK if border else Color("7effbd"), Vector3.ZERO if border else Vector3.UP * 0.045)


func setup_products(stock: Dictionary) -> void:
	for key in STOCK:
		assert(stock.has(key), "Missing product mesh for %s" % key)
		var mesh: Mesh = stock[key]
		var bounds := mesh.get_aabb()
		var factor := 0.265 / maxf(bounds.size.x, bounds.size.z)
		var bottom := bounds.get_center()
		bottom.y = bounds.position.y
		_products.append(mesh)
		_scales.append(factor)
		_offsets.append(-bottom * factor)


func _bind(display: MultiMeshInstance3D, key: String) -> void:
	var poses: Array = display.get_meta("poses")
	var points := PackedVector3Array()
	var center := Vector3.ZERO
	for pose: Transform3D in poses:
		var point := display.global_transform * pose.origin
		points.append(point)
		center += point
	center /= points.size()
	var slot := -1
	var best := INF
	for shelf in Race.shelves:
		# The two bakery products share a cabinet but have separate hitboxes.
		if key in ["Baguette","Croissant"] and STOCK[shelf.item] != key: continue
		var d := shelf.center.distance_squared_to(Vector2(center.x,center.z))
		if d < best:
			slot = shelf.slot
			best = d
	# Keep imported transforms intact for refunds, a new round and other scene instances.
	var active := MultiMesh.new()
	active.transform_format = MultiMesh.TRANSFORM_3D
	active.mesh = display.multimesh.mesh
	active.instance_count = poses.size()
	display.multimesh = active
	_groups[slot].append({"poses":poses,"active":active,"first":_positions[slot].size()})
	_hidden[slot] = null
	_positions[slot].append_array(points)


func sync(taken: Array) -> void:
	for slot in taken.size():
		var missing: Array = taken[slot]
		if _hidden[slot] == missing: continue
		_hidden[slot] = missing.duplicate()
		for group in _groups[slot]:
			var active: MultiMesh = group.active
			var count := 0
			for i in active.instance_count:
				if group.first+i in missing: continue
				active.set_instance_transform(count,group.poses[i])
				count += 1
			active.visible_instance_count = count


func origin(source: Array) -> Vector3:
	# Refillable shelves capture the actual pickup point before stock changes.
	return source[2] if source.size() > 2 else _positions[source[0]][source[1]]


func show_item(node: MeshInstance3D, id: int, at: Vector3, size := 1.0) -> void:
	if node.mesh != _products[id]:
		node.mesh = _products[id]
	node.scale = Vector3.ONE * _scales[id] * size
	node.position = at + _offsets[id] * size


func highlight(stall: Dictionary) -> void:
	_marker.visible = stall.get("kind") == "pick"
	if _marker.visible:
		_marker.position = Vector3(stall.x, 1.48, stall.z)
