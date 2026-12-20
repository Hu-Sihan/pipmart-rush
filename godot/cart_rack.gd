extends Node3D

const SCALE := 1.55
const ROW_DISTANCE := 2.091
const TRAVEL := 0.30

var mesh: Mesh
var _slots: Array[MeshInstance3D] = []
var _fronts: Array[Vector3] = []


func setup(store: Node3D) -> void:
	var entrance := store.get_node("C09_入口_购物车_服务")
	var old := entrance.find_children("入口取车_*", "Node3D", false, false)
	assert(old.size() == 6)
	old.sort_custom(func(a, b): return a.position.x < b.position.x if a.position.x != b.position.x else a.position.z > b.position.z)
	mesh = old[0].find_children("*", "MeshInstance3D", true, false)[0].mesh
	for i in old.size():
		if i % 2 == 0:
			_fronts.append(old[i].global_position)
		var slot := MeshInstance3D.new()
		slot.mesh = mesh
		slot.rotation.y = PI * 0.5
		add_child(slot)
		_slots.append(slot)
		old[i].queue_free()


func front(column: int) -> Vector3:
	return _fronts[column]


func draw(g: Dictionary) -> void:
	# Reconstruct the moving queue from host events, even after a late join.
	for column in 3:
		var refill := 1.0
		for i in range(g.events.size()-1, -1, -1):
			var ev: Dictionary = g.events[i]
			if ev.kind == "take" and ev.val == column:
				refill = smoothstep(0.0, 0.385, g.t - ev.t)
				break
		for row in 2:
			var slot := _slots[2*column+row]
			slot.position = front(column) + Vector3.FORWARD * ROW_DISTANCE * (row + 1.0 - refill)
			slot.scale = Vector3.ONE * SCALE * (maxf(0.01, refill) if row else 1.0)
