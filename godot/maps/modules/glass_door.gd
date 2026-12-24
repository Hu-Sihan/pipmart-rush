@tool
extends Area3D

@export_range(0.1, 5.0, 0.05, "suffix:m") var approach := 1.85
@export_range(0.05, 2.0, 0.05, "suffix:s") var open_time := 0.35
@export_range(0.0, 3.0, 0.05, "suffix:s") var hold_time := 0.7
@export_range(0.05, 2.0, 0.05, "suffix:s") var close_time := 0.55
var opening := 0.0
var _hold := 0.0


# 人物与推车是对局渲染的模型，检测店内坐标，保持原门槛的通行判定。
func senses(point: Vector3) -> bool:
	var local := transform.affine_inverse()*point
	if absf(local.x)>$Threshold.shape.size.x*0.5+approach: return false
	for leaf: Node3D in [$Left,$Right]:
		if not leaf.visible: continue
		var at := leaf.transform.affine_inverse()*local
		for section: Node3D in leaf.get_node("Track").get_children():
			var offset := at-section.position
			if absf(offset.dot(section.basis.z))>approach: continue
			var axis := section.basis.x
			var along := offset.dot(axis.normalized())
			if along>=-0.25 and along<=axis.length()+0.25: return true
	return false


func advance(delta: float, occupied: bool) -> void:
	if occupied:
		_hold = hold_time
	elif _hold > 0.0:
		_hold = maxf(0.0,_hold-delta)
	var active := occupied or _hold > 0.0
	var target := 1.0 if active else 0.0
	if opening != target:
		set_opening(move_toward(opening,target,delta/(open_time if active else close_time)))


func set_opening(value: float) -> void:
	opening = value
	var travel: float = $Threshold.shape.size.x * smoothstep(0.0,1.0,opening)
	if $Left.visible:
		travel *= 0.5
		_slide($Left,travel)
	_slide($Right,travel)


# 门边沿轨道平移，逐段裁掉收入门框的玻璃，避免穿进相邻门洞。
func _slide(leaf: Node3D, distance: float) -> void:
	var edge: Node3D = leaf.get_node("Edge")
	edge.hide()
	for section: Node3D in leaf.get_node("Track").get_children():
		var pane: Node3D = section.get_node("Pane")
		var length := section.basis.x.length()
		var cut := clampf(distance/length,0.0,1.0)
		pane.visible = opening<1.0 and cut<0.99999
		if pane.visible:
			pane.scale.x = 1.0-cut
			pane.position.x = (1.0+cut)*0.5
			if not edge.visible:
				edge.show()
				edge.basis = section.basis.orthonormalized()
				edge.position = section.position + section.basis.x*cut + edge.basis.x*0.022 + Vector3.UP*0.9
		distance -= length
