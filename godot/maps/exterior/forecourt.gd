@tool
extends RefCounted

const Rules = preload("res://maps/map_rules.gd")
const SIGNAL = preload("signal.tscn")
const PARALLEL = preload("parallel.tscn")
const BLOCK = preload("block.tscn")
const PLAZA = preload("plaza.tscn")
const BAY = preload("bay.tscn")
const CORNER = preload("island.tscn")
const CENTER := 11.055
const INSET := 4.18
const ROAD_Z := 7.01
const CARS = [preload("sedan.tscn"),preload("pickup.tscn"),preload("compact.tscn"),preload("sedan.tscn")]
const SIDES := ["前","右","后","左"]

static func valid(data: Dictionary) -> bool:
	if not data.has("outside"): return true
	var config = data.outside
	if not data.has("outline") or not config is Dictionary or config.get("kind")!="plaza": return false
	var removed = config.get("removed",{})
	if not removed is Dictionary or removed.size()>1024: return false
	for key in removed:
		if not key is String or key.length()>24 or removed[key]!=true: return false
	var ids = config.get("spaces")
	if not ids is Array or ids.size()!=4: return false
	for i in 4:
		if not ids[i] is String or ids[i].length()>24 or ids.find(ids[i])!=i: return false
	return frame(data).labels.size()>=4

static func frame(data: Dictionary) -> Dictionary:
	var yaw := 0.0
	for gate in data.mounts:
		if gate.kind in ["entry","both"]:
			var hit := Rules.Free.Room.sample(Rules.Free.mount_polygon(data,gate),gate.at)
			if hit:
				yaw = snappedf(Vector2.DOWN.angle_to(-hit.inside)*-1.0,PI*0.5)
				break
	var points := PackedVector2Array()
	for region in Rules.Free.Room.regions(data):
		for point: Vector2 in region.outline:
			points.append(point.rotated(yaw)*Rules.CELL)
	var box := Rect2(points[0],Vector2.ZERO)
	for point in points: box = box.expand(point)
	var half := box.size*0.5
	var center := box.get_center()
	var labels := PackedStringArray()
	var slots := []
	var roads := []
	var removed: Dictionary = data.outside.get("removed",{})
	half = (half+Vector2.ONE*2.05).max(Vector2(7.15,7.15))
	var edge := half+Vector2.ONE*(CENTER+ROAD_Z)
	for side in 4:
		var phi := side*PI*.5
		var width := half[side%2]
		var depth := half[1-side%2]
		var n := clampi(floori((width-1.23)/3.34),1,32)
		for k in range(-n,n):
			var pos := Vector2((k+0.5)*3.34+signi(2*k+1)*1.22,depth+2.78)
			var label := "%s排 %02d"%[SIDES[side],k+n+1]
			slots.append({"id":label,"side":side,"bit":(-k-1 if k<0 else k+32),"p":pos.rotated(-phi),"angle":phi,"curb":false,"size":Vector2(3.34,4.65)})
		var road := {"id":"road%d"%side,"p":Vector2(0,depth+CENTER).rotated(-phi),"angle":phi,"size":Vector2(2*(width+CENTER),4.4),"active":not removed.has("road%d"%side)}
		roads.append(road)
	var local_count := slots.size()
	for side in 4:
		var phi := side*PI*.5
		for j in 4:
			var pos := Vector2((j-1.5)*5.54,edge[1-side%2]-3.48)
			slots.append({"id":"%s街 %02d"%[SIDES[side],j+1],"side":side,"bit":j,"p":pos.rotated(-phi),"angle":phi+PI*.5,"curb":true,"size":Vector2(2.22,5.54)})
	for slot in slots:
		slot.active = not removed.has(slot.id)
		if slot.active: labels.append(slot.id)
	var ids := []
	for i in 4:
		var id := labels.find(data.outside.spaces[i])
		if id<0 or ids.has(id):
			id = 0
			while id<labels.size() and ids.has(id): id+=1
		ids.append(id)
	return {"origin":center.rotated(-yaw),"yaw":yaw,"half":half,"labels":labels,"spaces":ids,"slots":slots,"roads":roads,"local_count":local_count}

static func hit(f: Dictionary, world: Vector2, road: bool) -> Dictionary:
	var at := (world-Vector2(f.origin)).rotated(f.yaw)
	for part in (f.roads if road else f.slots):
		var p := (at-Vector2(part.p)).rotated(part.angle)
		if Rect2(-part.size*.5,part.size).has_point(p): return part
	return {}

static func corners(f: Dictionary, part: Dictionary) -> PackedVector2Array:
	var points := PackedVector2Array()
	for sign_pair in [Vector2.ONE,Vector2(-1,1),-Vector2.ONE,Vector2(1,-1)]:
		var local: Vector2 = part.p+(part.size*sign_pair*.5).rotated(-part.angle)
		points.append(local.rotated(-f.yaw)+f.origin)
	return points

static func _place(parent: Node3D, scene: PackedScene, owner: Node, at: Vector2, yaw: float, label: String) -> Node3D:
	var inst := scene.instantiate() as Node3D
	inst.name = label
	parent.add_child(inst)
	inst.owner = owner
	inst.position = Vector3(at.x,0,at.y)
	inst.rotation.y = yaw
	return inst

static func build(root: Node3D, data: Dictionary) -> void:
	if not data.has("outside"): return
	var f := frame(data)
	var outside := _place(root,PLAZA,root,f.origin,f.yaw,"Exterior")
	root.set_editable_instance(outside,true)
	var half: Vector2 = f.half
	var obstacles := []
	var pavement: Node3D = outside.get_node("Pavement")
	var bays: Node3D = outside.get_node("Bays")
	var outer := half+Vector2.ONE*CENTER
	var edge := outer+Vector2.ONE*ROAD_Z
	var bounds := Rect2(-edge,edge*2)
	pavement.scale = Vector3(half.x*2,1,half.y*2)
	var roadbed: MeshInstance3D = outside.get_node("Visual")
	# 最外圈只延伸布景，步行区域和寻路仍以街区外沿为界。
	var extent := edge+Vector2.ONE*maxf(50.0,edge.length())
	roadbed.scale = Vector3(extent.x*2,1,extent.y*2)
	var ink := roadbed.mesh.surface_get_material(0).duplicate() as ShaderMaterial
	roadbed.material_override = ink
	ink.set_shader_parameter("plaza",half)
	ink.set_shader_parameter("extent",extent)
	ink.set_shader_parameter("inset",INSET)
	var mask := PackedVector4Array([Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO])
	var kerb := Vector4.ZERO
	var enabled_sides := Vector4.ZERO
	for side in 4:
		var yaw := side*PI*.5
		var corner: Vector2 = (half+Vector2.ONE*2.72)*[Vector2.ONE,Vector2(1,-1),-Vector2.ONE,Vector2(-1,1)][side]
		_place(outside.get_node("Corners"),CORNER,root,corner,yaw,"Island%d"%side)
		obstacles.append(Rect2(corner-Vector2.ONE*1.3,Vector2.ONE*2.6))
		enabled_sides[side] = 1.0 if f.roads[side].active else 0.0
	var markers := []
	for slot in f.slots:
		if not slot.active: continue
		if slot.curb:
			kerb[slot.side] += 1 << slot.bit
		else:
			mask[slot.side][slot.bit >> 4] += 1 << (slot.bit % 16)
		var marker := _place(bays,PARALLEL if slot.curb else BAY,root,slot.p,slot.angle if not slot.curb else slot.angle-PI*.5,"Space%d"%(bays.get_child_count()+1))
		markers.append(marker)
	ink.set_shader_parameter("bays",mask)
	ink.set_shader_parameter("kerb",kerb)
	ink.set_shader_parameter("open_roads",enabled_sides)
	for side in 4:
		var yaw := side*PI*.5
		var depth := edge[1-side%2]
		var street := _place(outside,BLOCK,root,Vector2(0,depth).rotated(-yaw),yaw+PI,"Street%d"%side)
		root.set_editable_instance(street,true)
		# 四个街角各铺一段对街建筑，退到人行道外，给两条街留出视线。
		for t in [-1,1]:
			var row := Vector2(t*(edge[side%2]+18.1),depth-2*ROAD_Z).rotated(-yaw)
			_place(outside,BLOCK,root,row,yaw,"Shops%d_%s"%[side,"A" if t<0 else "B"])
		var enabled: bool = f.roads[side].active
		street.set_meta("traffic",enabled)
		street.set_meta("span",outer[side%2])
		if enabled:
			for t in [-1,1]:
				var x: float = t*(outer[side%2]-INSET-1.11)
				for z in [ROAD_Z-2.5,ROAD_Z+2.5]:
					_place(street.get_node("Signals"),SIGNAL,root,Vector2(x,z),0,"Post%d"%street.get_node("Signals").get_child_count())
		for t in [-1,1]:
			var at := Vector2(t*12.47,depth-1.7).rotated(-yaw)
			var size := Vector2(2.73,.99) if side%2==0 else Vector2(.99,2.73)
			obstacles.append(Rect2(at-size/2,size))
	outside.set_meta("limits",bounds)
	outside.set_meta("extent",extent)
	outside.set_meta("obstacles",obstacles)
	for i in 4:
		if f.spaces[i]>=markers.size(): continue
		var marker: Node3D = markers[f.spaces[i]]
		var curb := marker.scene_file_path==PARALLEL.resource_path
		var car := _place(outside,CARS[i],root,Vector2(marker.position.x,marker.position.z),marker.rotation.y+(PI*.5 if curb else 0.0),"Car%d"%i)
		car.set_meta("curb",curb)
		car.set_meta("parking",f.labels[f.spaces[i]])

static func bounds(outside: Node3D) -> Rect2:
	var box: Rect2 = outside.get_meta("limits")
	var result := Rect2(Vector2(outside.position.x,outside.position.z),Vector2.ZERO)
	for p in [box.position,box.end,Vector2(box.end.x,box.position.y),Vector2(box.position.x,box.end.y)]:
		var v: Vector3 = outside.transform * Vector3(p.x,0,p.y)
		result = result.expand(Vector2(v.x,v.z))
	return result
