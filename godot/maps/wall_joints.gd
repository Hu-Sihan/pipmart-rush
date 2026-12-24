@tool
extends RefCounted

const CELL = preload("res://maps/map_rules.gd").CELL

# 端点偏移，以半个墙厚为单位。直通墙优先，L 角和十字交点由横墙占满。
static func offset(edges: Dictionary, point: Vector3i) -> int:
	var x := Vector3i(point.x,point.y,0)
	var z := Vector3i(point.x,point.y,1)
	var horizontal := int(edges.has(x)) + int(edges.has(x-Vector3i.RIGHT))
	var vertical := int(edges.has(z)) + int(edges.has(z-Vector3i.UP))
	if horizontal == 0 or vertical == 0:
		return 0
	if point.z == 0:
		return 2-horizontal if horizontal >= vertical else -1
	return 2-vertical if vertical > horizontal else -1


# 新地图在保存前拼接，旧场景仅调整当前实例，保留共享网格和原地图。
static func apply(group: Node3D, edges: Dictionary) -> void:
	if group.has_meta(&"joined"):
		return
	for body: StaticBody3D in group.get_children():
		var shape: BoxShape3D = body.get_node("Collision").shape
		var axis := int(absf(body.basis.x.z)>0.5)
		var origin := body.position - body.basis.x * (shape.size.x*0.5)
		var start := Vector3i(roundi(origin.x/CELL),roundi(origin.z/CELL),axis)
		var step := Vector3i.RIGHT if axis==0 else Vector3i.UP
		var end := start + step*roundi(shape.size.x/CELL)
		# 仅在十字交点拆开连续的竖墙，避免玻璃叠色。
		if axis==1:
			for y in range(start.y+1,end.y):
				var cut := Vector3i(start.x,y,1)
				if offset(edges,cut) < 0:
					var piece := body.duplicate() as StaticBody3D
					piece.name = "%s_%03d" % [group.name,group.get_child_count()+1]
					group.add_child(piece)
					_fit(piece,edges,start,cut)
					start = cut
		_fit(body,edges,start,end)
	group.set_meta(&"joined",true)


static func _fit(body: StaticBody3D, edges: Dictionary, start: Vector3i, end: Vector3i) -> void:
	var left := offset(edges,start)
	var right := offset(edges,end)
	var length := (end-start).length()*CELL
	body.position.x = (start.x+end.x)*CELL*0.5
	body.position.z = (start.y+end.y)*CELL*0.5
	for part in body.get_children():
		var box: Vector3 = part.shape.size if part is CollisionShape3D else part.mesh.size
		var width := length + (left+right)*box.z*0.5
		part.position.x = (right-left)*box.z*0.25
		if part is CollisionShape3D:
			part.shape = part.shape.duplicate()
			part.shape.size.x = width
		else:
			part.scale.x = width/box.x
