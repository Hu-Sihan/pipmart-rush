extends Node3D

const Rules = preload("res://maps/map_rules.gd")
const Shopper = preload("res://shopper_model.gd")
const Race = Shopper.Race
const CartZone = preload("res://maps/modules/cart_zone.gd")
const Checkout = preload("res://maps/modules/checkout.gd")
const Shelf = preload("res://maps/modules/shelf_stock.gd")
const RADIUS := Rules.CELL*0.5
const CART_OFFSET := (Rules.CART_LENGTH-1.0)*RADIUS
const SCALE_FACTOR := RADIUS/Shopper.FOOT_RADIUS
const REACH := CART_OFFSET+RADIUS+(Race.REACH-Race.AXLE-Race.WHEEL)*SCALE_FACTOR
const SPEED_FACTOR := RADIUS/Race.WHEEL

var players := []
var zones := {}
var walls := {}
var lanes := {}
var _blocks := {}
var _rows := {}
var free_layout := false
var _aisles := {}


@export_range(1,10,1) var items_per_bag := 4
var exterior: Node3D
var gates_out: Array[Dictionary] = []
var car_hits := {}

func _street_contacts(data: Dictionary) -> void:
	const Outside = preload("res://maps/exterior/forecourt.gd")
	var rect: Rect2 = Outside.bounds(exterior)
	for side in [rect.position,rect.end]:
		_block(Rect2(Vector2(side.x,rect.position.y),Vector2(0.01,rect.size.y)))
		_block(Rect2(Vector2(rect.position.x,side.y),Vector2(rect.size.x,0.01)))
	for box: Rect2 in exterior.get_meta("obstacles"):
		var center := _xz(exterior.transform*_world(box.get_center()))
		_block(Rect2(center-box.size*.5,box.size),-exterior.rotation.y)
	for i in 4:
		var car := exterior.get_node("Car%d"%i) as Node3D
		var t := exterior.transform*car.transform
		var half: Vector3 = car.get_node("Body/Shape").shape.size*.5
		car_hits[i] = Race.Fixture.new([t.origin.x,t.origin.z,half.x,half.z,atan2(t.basis.z.x,t.basis.z.z)])
	var regions := Rules.Free.Room.regions(data)
	var gate_ids: Array = Rules.doors(data).keys()
	for m in data.mounts:
		if m.kind not in Rules.DOORS: continue
		var hit := Rules.Free.Room.sample(Rules.Free.mount_polygon(data,m),m.at)
		gates_out.append({"center":hit.point*Rules.CELL,"inward":hit.inside,"half":Rules.Free.half_width(m)*Rules.CELL,"kind":m.kind,"cell":gate_ids[gates_out.size()]})
	for idx in regions.size():
		var poly: PackedVector2Array = regions[idx].outline
		var length := Rules.Free.Room.perimeter(poly)
		var gaps: Array[Vector2] = []
		for m in data.mounts:
			if m.kind not in Rules.DOORS or m.get("region",0)!=idx: continue
			var width := Rules.Free.half_width(m)
			for pos in [m.at-length,m.at,m.at+length]:
				if pos+width>0 and pos-width<length: gaps.append(Vector2(pos-width,pos+width))
		gaps.sort()
		gaps.append(Vector2(length,length))
		var cursor := 0.0
		for gap in gaps:
			if gap.x>cursor:
				for span in Rules.Free.Room.span(poly,cursor,gap.x-cursor):
					_wall_contacts(PackedVector2Array([span.a,span.b]),false)
			cursor = maxf(cursor,gap.y)

static func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x,v.z)


static func _world(v: Vector2) -> Vector3:
	return Vector3(v.x,0,v.y)


static func point(cell: Vector2i) -> Vector3:
	return _world((Vector2(cell)+Vector2.ONE*0.5)*Rules.CELL)


static func _cell(v: Vector2) -> Vector2i:
	return Vector2i((v/Rules.CELL).floor())


func _block(rect: Rect2, angle := 0.0) -> void:
	var center := rect.get_center()
	var half := rect.size*0.5
	# 零厚度的墙沿格线碰撞，保留一格通道的净宽。
	var box := Race.Fixture.new([center.x,center.y,half.x,maxf(half.y,0.00001),-angle])
	if angle != 0.0:
		var axis := Vector2.from_angle(angle).abs()
		var extent := axis*half.x + Vector2(axis.y,axis.x)*half.y
		rect = Rect2(center-extent,extent*2.0)
	var lo := _cell(rect.position)-Vector2i.ONE
	var hi := _cell(rect.end)+Vector2i.ONE
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			_blocks.get_or_add(Vector2i(x,y),[]).append(box)


func _wall_contacts(poly: PackedVector2Array, closed: bool) -> void:
	for i in range(0 if closed else 1,poly.size()):
		var a := poly[i-1]*Rules.CELL
		var b := poly[i]*Rules.CELL
		var span := Vector2(a.distance_to(b),0)
		_block(Rect2((a+b-span)*0.5,span),(b-a).angle())


func _outline_contacts(data: Dictionary) -> void:
	# 裁切地砖不参与阻挡，直接沿绘制轮廓建立连续碰撞边。
	exterior = get_node_or_null("Exterior")
	if exterior:
		_street_contacts(data)
	else:
		for region in Rules.Free.Room.regions(data):
			_wall_contacts(region.outline,true)
	for wall in Rules.Free.Room.partitions(data):
		_wall_contacts(wall.poly,false)
	for i in data.items.size():
		var node := $Modules.get_child(i) as Node3D
		var obj: Dictionary = data.items[i]
		if node is CartZone or Rules.Free.Zone.floor_detail(obj):
			continue
		var size: Vector2 = Rules.Free.size(obj)*Rules.CELL
		var center := _xz(node.position)
		_block(Rect2(center-size*0.5,size),obj.angle)
		if node is Checkout:
			var depth := maxf(1.0,obj.factor)*Rules.CELL
			var normal := _xz(node.basis.z).normalized()
			var edge := center+normal*(size.y*0.5+depth)
			_block(Rect2(edge-Vector2(size.x*0.5,0),Vector2(size.x,0)),obj.angle)
			var at := edge-normal*depth*0.5
			_aisles[node] = Race.Fixture.new([at.x,at.y,size.x*0.5,depth*0.5,-obj.angle])


func checkout_at(at: Vector2) -> Checkout:
	if not free_layout:
		var cell := _cell(at)
		return zones.get(cell) if lanes.has(cell) else null
	for till in _aisles:
		if _aisles[till].edge(at).z < 0.0:
			return till
	return null


func _build_contacts(data: Dictionary) -> void:
	if free_layout:
		_outline_contacts(data)
		return
	# 门格仍可离店，身体不能从开口走出地图。
	var edges := walls.duplicate()
	for cell: Vector2i in data.floor:
		for edge in Rules.borders(cell):
			var sides := Rules.sides(edge)
			if not data.floor.has(sides[0]) or not data.floor.has(sides[1]):
				edges[edge] = true
	for edge: Vector3i in edges:
		var extent := Vector2.RIGHT if edge.z==0 else Vector2.DOWN
		_block(Rect2(Vector2(edge.x,edge.y)*Rules.CELL,extent*Rules.CELL))
	for i in data.items.size():
		var obj: Dictionary = data.items[i]
		var node := $Modules.get_child(i)
		if node is CartZone:
			continue
		var rect := Rect2(obj.rect)
		_block(Rect2(rect.position*Rules.CELL,rect.size*Rules.CELL))
		if node is Checkout:
			var r: Rect2i = Rules.zones(obj)[0].rect
			var normal: Vector2i = Rules.DIRECTIONS[obj.turn]
			var start := r.position + normal.max(Vector2i.ZERO)
			_block(Rect2(Vector2(start)*Rules.CELL,Vector2(r.size-normal.abs())*Rules.CELL))
			for x in range(r.position.x,r.end.x):
				for y in range(r.position.y,r.end.y):
					lanes[Vector2i(x,y)] = Rules.along(obj)


func _sync_row(stack: CartZone) -> void:
	if stack.available == 0:
		_rows.erase(stack)
		return
	var hit := stack.get_node("Collision/Row") as CollisionShape3D
	var half: Vector3 = hit.shape.size * stack.scale * 0.5
	var center := stack.transform*hit.position
	_rows[stack] = Race.Fixture.new([center.x,center.z,half.x,half.z,stack.rotation.y])


func _limit(at: Vector2, radius: float) -> Vector2:
	for iteration in 2:
		var start := at
		for shape: Race.Fixture in _blocks.get(_cell(at),[]):
			var hit := shape.edge(at)
			if hit.z < radius:
				at += Vector2(hit.x,hit.y)*(radius-hit.z)
		for index in car_hits:
			var car_hit: Vector3 = car_hits[index].edge(at)
			if car_hit.z<radius: at += Vector2(car_hit.x,car_hit.y)*(radius-car_hit.z)
		for stack in _rows:
			var hit: Vector3 = _rows[stack].edge(at)
			if hit.z < radius:
				at += Vector2(hit.x,hit.y)*(radius-hit.z)
		if start.is_equal_approx(at):
			break
	return at


func _cart_clear(count: int, stack: CartZone, _anchor := Vector2i.ZERO, _dir := Vector2i.ZERO) -> bool:
	var unit := Rules.CELL*stack.scale.z
	var row := stack.get_node("Collision/Row") as CollisionShape3D
	var half_width: float = row.shape.size.x*stack.scale.x*0.5
	var span := stack.span(count)*stack.scale.z
	var origin := _xz(stack.position)
	var forward := _xz(stack.basis.z).normalized()
	var old_end := stack.span(stack.available)*stack.scale.z-unit*0.5 if stack.available else -unit
	var shifts := {}
	for p: Dictionary in players:
		if p.phase == "done":
			continue
		var body := Vector2(p.x,p.z)
		var points := [body]
		if p.phase not in ["wait","exit"]:
			var center := Vector2(p.cx,p.cz)
			var axis := Vector2.from_angle(-p.cart_yaw) if p.phase=="loose" else (center-body).normalized()
			var axle := axis*CART_OFFSET
			points.append_array([center-axle,center+axle])
		var push := 0.0
		for pos: Vector2 in points:
			var offset := pos-origin
			var side := maxf(0,absf(offset.cross(forward))-half_width)
			var along := offset.dot(forward)
			if side >= RADIUS-0.0001 or along <= old_end+0.0001:
				continue
			push = maxf(push,span-unit*0.5+sqrt(RADIUS*RADIUS-side*side)-along)
		if push < 0.0001:
			continue
		# 一次只补最外侧的车。贴边的人车一起外移，不能被推过墙或闸机。
		if p.phase in ["scan","locked","docking"] or (stack.available == 0 and push > unit):
			return false
		var shift := forward*push
		for pos: Vector2 in points:
			if _limit(pos+shift,RADIUS).distance_to(pos+shift)>0.001 or not _allowed(pos,pos+shift):
				return false
		shifts[p.i] = shift
	for p: Dictionary in players:
		if shifts.has(p.i):
			var shift: Vector2 = shifts[p.i]
			p.x += shift.x
			p.z += shift.y
			p.cx += shift.x
			p.cz += shift.y
	return true


func _allowed(from: Vector2, to: Vector2) -> bool:
	if free_layout:
		var prev := checkout_at(from)
		var next := checkout_at(to)
		var aisle := next if next else prev
		if not aisle:
			return true
		var along := _xz(aisle.basis.x).normalized()
		if next and next != prev:
			var box: Race.Fixture = _aisles[next]
			if next.owner_id >= 0 or (from-box.center).dot(along) > -box.half.x+0.001:
				return false
		return (to-from).dot(along) >= -0.001
	var a := _cell(from)
	var b := _cell(to)
	if a == b:
		return true
	if not Rules.linked(a,b,walls) and (a-b).length_squared()==1:
		return false
	if not lanes.has(a) and not lanes.has(b):
		return true
	if lanes.has(b) and zones[b].owner_id >= 0 and zones.get(a)!=zones[b]:
		return false
	return lanes.get(a,b-a)==b-a and lanes.get(b,b-a)==b-a
