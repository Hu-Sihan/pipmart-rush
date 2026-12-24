@tool
extends RefCounted

const Room = preload("res://maps/room_shape.gd")
const Zone = preload("res://maps/zone_d.gd")
const DOORS := ["entry","exit","both"]
const WIDE_DOORS := {"gate_mint":4.0,"gate_sun":6.0,"gate_lake":8.0}
const GLASS_DOORS := {"slide_2":2.0,"slide_4":4.0,"slide_5":5.0,"slide_6":6.0}
const MOUNTS := DOORS + ["window","wallprop","pillar","gap"]
const WALL_STYLES := ["wall","glass","wood","frame","high","short","lake","lakeside","cool","wafer","oak"]
const EPS := 0.0001

# pos 始终是占地中心，rect 仅保留预制体原始规格和旧版设置。
static func size(obj: Dictionary) -> Vector2:
	if obj.has("model"):
		var metres := Zone.size(obj.model)
		var rules = load("res://maps/map_rules.gd")
		if obj.kind=="cart":
			return Vector2(metres.z/rules.CELL,metres.x/rules.CELL+(obj.capacity-1)*rules.PITCH)*obj.factor
		return Vector2(metres.x,metres.z)*obj.factor/rules.CELL
	var extent := Vector2(obj.rect.size)
	if obj.turn%2:
		extent = Vector2(extent.y,extent.x)
	if obj.kind == "cart":
		extent.y = load("res://maps/map_rules.gd").cart_length(obj.get("capacity",3))
	return extent*obj.factor


static func anchor(obj: Dictionary) -> Vector2:
	if obj.kind == "cart":
		return obj.pos - Vector2.DOWN.rotated(obj.angle)*(size(obj).y-obj.factor)*0.5
	return obj.pos


static func _box(center: Vector2, x: Vector2, y: Vector2) -> PackedVector2Array:
	return PackedVector2Array([center-x-y,center+x-y,center+x+y,center-x+y])


static func parts(obj: Dictionary) -> Array[Dictionary]:
	var half := size(obj)*0.5
	var x := Vector2.RIGHT.rotated(obj.angle)*half.x
	var front := Vector2.DOWN.rotated(obj.angle)
	var result: Array[Dictionary] = [{"side":"body","poly":_box(obj.pos,x,front*half.y)}]
	if obj.kind not in ["counter","decor"]:
		var depth := maxf(1.0,obj.factor)*0.5
		for side in ["front","back"]:
			var p: Vector2 = obj.pos + front*(half.y+depth)
			result.append({"side":side,"poly":_box(p,x,front*depth)})
			if obj.kind != "shelf":
				break
			front = -front
	return result


static func doorway(obj: Dictionary) -> bool:
	return obj.get("kind") in DOORS and not obj.has("model")


static func preset_width(id: String) -> float:
	return GLASS_DOORS.get(id,WIDE_DOORS.get(id,0.0))


static func half_width(obj: Dictionary) -> float:
	var scale: float = obj.get("factor",1.0)
	if obj.has("model"): return scale*Zone.size(obj.model).x/(2.0*load("res://maps/map_rules.gd").CELL)
	return scale*obj.get("door_width",2.0)*0.5


# 两端用沿墙弧长匹配，跨轮廓起点时同样有效。尖角两侧不共用门框。
static func beside(data: Dictionary, obj: Dictionary, side: int, skip := -1, tolerance := EPS) -> int:
	# 自动门各自保留收门轨道和边框。
	if not doorway(obj) or obj.get("door_style") in GLASS_DOORS: return -1
	var poly := mount_polygon(data,obj)
	var length := Room.perimeter(poly)
	if length<=EPS: return -1
	var end: float = obj.at+side*half_width(obj)
	var found := -1
	var best := tolerance
	var mounts: Array = data.get("mounts",[])
	for i in mounts.size():
		var other: Dictionary = mounts[i]
		if i==skip or is_same(obj,other) or not doorway(other) or obj.get("region",0)!=other.get("region",0): continue
		if other.get("door_style") in GLASS_DOORS: continue
		var edge: float = other.at-side*half_width(other)
		var gap := absf(wrapf(edge-end,-length*0.5,length*0.5))
		if gap>best: continue
		var a := Room.sample(poly,edge-0.01)
		var b := Room.sample(poly,edge+0.01)
		if a.dir.dot(b.dir)<0.9999: continue
		found = i
		best = gap
	return found


static func _landing(poly: PackedVector2Array, obj: Dictionary) -> PackedVector2Array:
	var hit := Room.sample(poly,obj.at)
	return _box(hit.point+hit.inside*0.5,hit.dir*half_width(obj),hit.inside*0.5)


static func _overlap(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	return not Geometry2D.intersect_polygons(a,b).is_empty()


static func _crosses_corner(poly: PackedVector2Array, obj: Dictionary, length: float) -> bool:
	var s := 0.0
	for i in poly.size():
		var incoming := poly[i]-poly[i-1]
		var outgoing := poly[(i+1)%poly.size()]-poly[i]
		var d := absf(obj.at-s)
		if minf(d,length-d) < half_width(obj)-EPS and incoming.normalized().dot(outgoing.normalized()) < 0.707:
			return true
		s += outgoing.length()
	return false


static func _finite(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)


static func _pose(obj: Dictionary, length: float) -> String:
	if not _finite(obj.get("factor")) or obj.factor < 0.5 or obj.factor > 3.0:
		return "缩放须在 0.5 到 3 倍之间"
	if obj.has("door_width") or obj.has("door_style"):
		if not doorway(obj) or not _finite(obj.get("door_width")) or obj.door_width<1.0 or obj.door_width>Room.LIMIT:
			return "大门宽度无效"
		if obj.has("door_style"):
			if not obj.door_style is String or preset_width(obj.door_style)<=0.0: return "大门样式无效"
			if obj.door_style in GLASS_DOORS and obj.door_width!=GLASS_DOORS[obj.door_style]: return "玻璃门规格无效"
	if obj.has("model"):
		if not obj.model is String or not Zone.has_model(obj.model): return "物品库中找不到这个模型"
		if obj.model in Zone.JETS:
			for key in Zone.TIMING:
				var spec: Array = Zone.TIMING[key]
				var value: Variant = obj.get(key,spec[0])
				if not _finite(value) or value<spec[1] or value>spec[2]:return "喷射周期参数超出范围"
		var type := Zone.kind(obj.model)
		if type!=obj.get("kind") and not (type in ["entry","exit"] and obj.get("kind") in ["entry","exit","both"]):
			return "模型与物体类型不匹配"
	elif obj.get("kind") in ["decor","wallprop","pillar"]:
		return "缺少物品库模型"
	if obj.get("kind") in MOUNTS:
		if not _finite(obj.get("at")) or obj.at < 0.0 or obj.at > length+EPS or not obj.get("flip",false) is bool:
			return "门窗位置无效"
	else:
		if not obj.get("pos") is Vector2 or not obj.pos.is_finite() or not _finite(obj.get("angle")):
			return "地物位置或旋转无效"
		var rules = load("res://maps/map_rules.gd")
		var reason: String = rules._shape(obj)
		if not reason.is_empty():
			return reason
		return rules.settings_error(obj)
	return ""


static func mount_polygon(data: Dictionary, obj: Dictionary) -> PackedVector2Array:
	var index = obj.get("region",0)
	return Room.polygon(data,index) if index is int else PackedVector2Array()


# 留出浮点误差，允许货架与隔墙贴边，禁止隔墙进入占地或交互区内部。
static func _cuts_zone(zone: PackedVector2Array, wall: PackedVector2Array) -> bool:
	var inner := zone.duplicate()
	for i in 4:
		inner[i] += (zone[i].direction_to(zone[i-1])+zone[i].direction_to(zone[(i+1)%4]))*0.001
	return not Geometry2D.intersect_polyline_with_polygon(wall,inner).is_empty()


# 购物篮架和道具台四面都能交互，整圈留出一格。
static func _interaction_parts(data: Dictionary, obj: Dictionary) -> Array:
	if obj.get("model") in ["d_baskets","tasting"] and data.get("shopping_rules",{}).get("自由采购",false):
		var extent := size(obj)*0.5+Vector2.ONE
		return [{"poly":_box(obj.pos,Vector2.RIGHT.rotated(obj.angle)*extent.x,Vector2.DOWN.rotated(obj.angle)*extent.y)}]
	return parts(obj)


static func conflict(data: Dictionary, obj: Dictionary, skip := -1) -> String:
	if Room.polygon(data,0).size()<3:
		return "请先闭合超市轮廓"
	var mounted: bool = obj.get("kind") in MOUNTS
	var poly := mount_polygon(data,obj) if mounted else Room.polygon(data,0)
	if poly.is_empty(): return "门窗所属区域无效"
	var length := Room.perimeter(poly) if mounted else 0.0
	var reason := _pose(obj,length)
	if not reason.is_empty():
		return reason
	var regions := []
	if mounted:
		if length <= half_width(obj)*2.0 or (obj.kind!="pillar" and _crosses_corner(poly,obj,length)):
			return "门窗不能跨越墙角"
		if obj.kind in DOORS:
			var hit := Room.sample(poly,obj.at)
			if not Geometry2D.is_point_in_polygon(hit.point+hit.inside*0.5,poly):
				return "门内侧没有落脚空间"
			regions.append(_landing(poly,obj))
		elif Zone.gadget(obj):
			regions.append(_landing(poly,obj))
	else:
		if data.get("islands"):
			poly = Room.polygon(data,Room.region_at(data,obj.pos))
			if poly.is_empty(): return "地物或触发区超出墙体范围"
		for part in _interaction_parts(data,obj):
			if not Geometry2D.clip_polygons(part.poly,poly).is_empty():
				return "地物或触发区超出墙体范围"
			regions.append(part.poly)
	for wall in Room.partitions(data):
		for region in regions:
			if _cuts_zone(region,wall.poly):
				return "隔墙不能穿过地物或交互区"
	for i in data.mounts.size():
		if mounted and i==skip:
			continue
		var other: Dictionary = data.mounts[i]
		if mounted and obj.get("region",0)==other.get("region",0):
			var d := absf(obj.at-other.at)
			if minf(d,length-d) < half_width(obj)+half_width(other)-EPS:
				return "门窗范围重叠"
		if (other.kind in DOORS or Zone.gadget(other)) and (not Zone.floor_detail(obj) or Zone.gadget(obj)):
			var other_poly := mount_polygon(data,other)
			if other_poly.size()<3: return "门窗所属区域无效"
			var landing := _landing(other_poly,other)
			for region in regions:
				if _overlap(region,landing):
					return "墙面机关前须保留空间" if Zone.gadget(other) else "门内侧须保留通行空间"
	if not regions.is_empty():
		for i in data.items.size():
			if (not mounted and i==skip) or (mounted and Zone.floor_detail(data.items[i]) and not Zone.gadget(data.items[i])):
				continue
			# 单段传送带与画笔同属地面层，允许伸到设施下方。两条独立传送带仍需避开。
			if (obj.get("model")=="conveyor") != (data.items[i].get("model")=="conveyor"):
				continue
			for part in _interaction_parts(data,data.items[i]):
				for region in regions:
					if _overlap(region,part.poly):
						return "地物或触发区重叠"
	return ""


static func _region_error(data: Dictionary) -> String:
	if not data.get("outline") is PackedVector2Array: return "房间数据无效"
	var poly: PackedVector2Array = data.outline
	var reason := Room.error(poly)
	if not reason.is_empty():
		return reason
	if data.has("runs") and (not data.runs is PackedInt32Array or data.runs.size()!=poly.size()):
		return "墙段分组无效"
	if not (data.get("styles") is Array or data.get("styles") is PackedStringArray) or data.styles.size()!=poly.size():
		return "墙段样式数量无效"
	for style in data.styles:
		if style not in WALL_STYLES:
			return "墙段样式无效"
	if data.has("arcs"):
		if not data.arcs is Dictionary or not data.has("runs") or data.arcs.size()>poly.size():
			return "弧线分组无效"
		for index in data.arcs:
			var angle = data.arcs[index]
			if not index is int or index<0 or index>=poly.size() or not (angle is float or angle is int) or not is_finite(angle) or absf(angle)>=TAU:
				return "弧线角度无效"
	return ""


static func _partition_error(data: Dictionary) -> String:
	var lines = data.get("extra_lines",[])
	if not lines is Array or lines.size()>Room.LIMIT: return "墙线数据无效"
	for line in lines:
		if not line is Dictionary: return "墙线数据无效"
		if not line.has("region"): continue
		if not line.region is int or line.get("style") not in WALL_STYLES:
			return "隔墙所属区域或样式无效"
		var poly := Room.polygon(data,line.region)
		if poly.size()<3: return "隔墙所属区域无效"
		if not line.get("path") is PackedVector2Array or line.path.size()<2 or line.path.size()>Room.LIMIT:
			return "隔墙路径无效"
		var path: PackedVector2Array = line.path
		if path[0]!=line.get("a") or path[-1]!=line.get("b"): return "隔墙端点不匹配"
		for i in path.size():
			if not path[i].is_finite() or (i>0 and path[i]==path[i-1]): return "隔墙采样点无效"
		# 外墙圆弧用短弦显示，交界处允许采样产生的微小偏差。
		for outside in Geometry2D.clip_polyline_with_polygon(path,poly):
			for i in range(1,outside.size()):
				for p: Vector2 in [outside[i-1],outside[i],outside[i-1].lerp(outside[i],0.5)]:
					if p.distance_to(Room.nearest(poly,p).point)>0.03:
						return "隔墙超出所属区域"
	return ""


static func error(data: Dictionary) -> String:
	if not data.get("islands",[]) is Array or not data.get("mounts") is Array or not data.get("items") is Array or not data.get("floor") is Dictionary or data.get("edges") != {}:
		return "房间数据无效"
	var cells := {}
	var regions := Room.regions(data)
	for i in regions.size():
		var region = regions[i]
		if not region is Dictionary: return "房间数据无效"
		var reason := _region_error(region)
		if not reason.is_empty(): return reason
		for j in i:
			if _overlap(region.outline,regions[j].outline):
				return "独立区域的地面不能重叠"
		cells.merge(Room.tiles(region.outline))
		if cells.size()>Room.LIMIT: return "地面超过 20,000 格"
	var partition_error := _partition_error(data)
	if partition_error: return partition_error
	if cells.size()!=data.floor.size() or data.items.size()>cells.size() or data.mounts.size()>Room.LIMIT:
		return "地面或物件数量无效"
	var rules = load("res://maps/map_rules.gd")
	if data.has("ice") and not preload("res://maps/gadgets/ice_field.gd").valid(data): return "冰面轮廓超出门店或形状无效"
	var surfaces: Variant = data.get("surfaces",{})
	if not surfaces is Dictionary or surfaces.size()>cells.size(): return "地面区域无效"
	for cell in surfaces:
		var direction: Variant = surfaces[cell]
		if not cell is Vector2i or not cells.has(cell) or not direction is Vector2i or (direction!=Vector2i.ZERO and direction not in rules.DIRECTIONS):
			return "冰面或传送带方向、位置无效"
	for cell in cells:
		if not rules.valid_tile(data.floor.get(cell)):
			return "地砖与房间轮廓不匹配"
	for list in [data.items,data.mounts]:
		for obj in list:
			if not obj is Dictionary or (obj.get("kind") in MOUNTS) != is_same(list,data.mounts):
				return "物件类型无效"
			var length := 0.0
			if is_same(list,data.mounts):
				var poly := mount_polygon(data,obj)
				if poly.is_empty(): return "门窗所属区域无效"
				length = Room.perimeter(poly)
			var reason := _pose(obj,length)
			if not reason.is_empty():
				return reason
	for list in [data.items,data.mounts]:
		for i in list.size():
			var reason := conflict(data,list[i],i)
			if not reason.is_empty():
				return reason
	return ""


static func valid(data: Dictionary) -> bool:
	return error(data).is_empty()


# 收银道即使偏离格线也只有一格净宽。按中心线穿过网格的顺序建立单向链。
static func _lane(obj: Dictionary) -> Array[Dictionary]:
	var strip: PackedVector2Array = parts(obj)[1].poly
	var a := (strip[0]+strip[3])*0.5
	var b := (strip[1]+strip[2])*0.5
	var dir := a.direction_to(b)
	a += dir*EPS
	b -= dir*EPS
	var cell := Vector2i(a.floor())
	var cuts := []
	for axis in 2:
		var diff := b[axis]-a[axis]
		if is_zero_approx(diff):
			continue
		var move := Vector2i.ZERO
		move[axis] = 1 if diff>0.0 else -1
		for line in range(floori(minf(a[axis],b[axis]))+1,floori(maxf(a[axis],b[axis]))+1):
			cuts.append({"t":(line-a[axis])/diff,"step":move})
	cuts.sort_custom(func(x,y): return x.t<y.t)
	cuts.append({"t":1.0,"step":Vector2i.ZERO})
	var path: Array[Dictionary] = []
	var start := 0.0
	for cut in cuts:
		var point := a.lerp(b,(start+cut.t)*0.5)
		path.append({"cell":cell,"point":point,"side":"front","col":path.size()})
		cell += cut.step
		start = cut.t
	return path


# 相邻房间即使共用一条格线，两侧格心也不能直接互通。
static func _separate(data: Dictionary, walls: Dictionary) -> void:
	if not data.get("islands") or not data.get("floor") is Dictionary: return
	var owners := {}
	for cell in data.floor:
		if not cell is Vector2i: continue
		var index := Room.region_at(data,Vector2(cell)+Vector2.ONE*0.5)
		if index<0: continue
		owners[cell] = index
		for step: Vector2i in [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP]:
			var other: Vector2i = cell+step
			if owners.get(other,index)!=index:
				walls[Vector3i(maxi(cell.x,other.x),maxi(cell.y,other.y),absi(step.x))] = "wall"


# 角色半径半格。墙恰好沿格线时，两侧都能站立，但连通两侧的步进仍要切断。
static func _partition_grid(data: Dictionary, table: Dictionary, links: bool) -> void:
	if not data.get("floor") is Dictionary: return
	var radius := 0.5-EPS
	for wall in Room.partitions(data):
		var path: PackedVector2Array = wall.poly
		for i in range(1,path.size()):
			var a := path[i-1]
			var b := path[i]
			var span := a.distance_to(b)
			if not is_finite(span) or span>Room.LIMIT*2 or span==0.0: continue
			# 按一格以内的小段枚举相邻格，长斜墙不必扫描整个包围盒。
			var count := ceili(span)
			var last := Vector2i.ZERO
			for k in count:
				var mid := Vector2i(a.lerp(b,(k+0.5)/count).floor())
				if k>0 and last==mid: continue
				last = mid
				for x in range(mid.x-1,mid.x+2):
					for y in range(mid.y-1,mid.y+2):
						var cell := Vector2i(x,y)
						if not data.floor.has(cell): continue
						var p := Vector2(cell)+Vector2.ONE*0.5
						if not links:
							if p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))<radius:
								table.erase(cell)
							continue
						for step: Vector2i in [Vector2i.DOWN,Vector2i.RIGHT]:
							var other := cell+step
							if not data.floor.has(other): continue
							var pair := Geometry2D.get_closest_points_between_segments(a,b,p,p+Vector2(step))
							if pair[0].distance_to(pair[1])<radius:
								table[Vector3i(other.x,other.y,step.x)] = "wall"


static func barriers(data: Dictionary) -> Dictionary:
	var result := {}
	_separate(data,result)
	_partition_grid(data,result,true)
	if not data.get("items") is Array:
		return result
	for obj in data.items:
		if not obj is Dictionary or obj.get("kind")!="till" or not _pose(obj,0.0).is_empty():
			continue
		var path := _lane(obj)
		var dir := Vector2.RIGHT.rotated(obj.angle)
		for i in path.size():
			var a: Vector2i = path[i].cell
			for step: Vector2i in [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]:
				var b := a+step
				if (i>0 and b==path[i-1].cell) or (i+1<path.size() and b==path[i+1].cell):
					continue
				var along := dir.dot(Vector2(step))
				if (i==0 and along < -EPS) or (i==path.size()-1 and along > EPS):
					continue
				result[Vector3i(maxi(a.x,b.x),maxi(a.y,b.y),absi(step.x))] = "wall"
	return result


# 地砖用于绘制。导航图另按人物半径收缩轮廓，剔除斜墙外的残格。
static func walkable(data: Dictionary) -> Dictionary:
	var free := {}
	var clearance := 0.5-EPS
	var paths := []
	for region in Room.regions(data):
		paths.append_array(Geometry2D.offset_polygon(region.outline,-clearance))
	for cell: Vector2i in data.floor:
		var center := Vector2(cell)+Vector2.ONE*0.5
		for path in paths:
			if Geometry2D.is_point_in_polygon(center,path):
				free[cell] = Vector2i.ZERO
				break
	_partition_grid(data,free,false)
	for obj in data.items:
		if Zone.floor_detail(obj): continue
		var half := size(obj)*0.5
		var angle: float = obj.angle
		var lane := {}
		if obj.kind=="till":
			var direction := Vector2i(Vector2.RIGHT.rotated(angle).snapped(Vector2.ONE*EPS).sign())
			for p in _lane(obj):
				lane[p.cell] = direction
		var margin := maxf(1.0,obj.factor) + 0.5 if obj.kind=="till" else 0.5
		var bounds := Vector2.RIGHT.rotated(angle).abs()*half.x+Vector2.DOWN.rotated(angle).abs()*half.y+Vector2.ONE*margin
		var lo := Vector2i((obj.pos-bounds).floor())
		var hi := Vector2i((obj.pos+bounds).ceil())
		for x in range(lo.x,hi.x):
			for y in range(lo.y,hi.y):
				var cell := Vector2i(x,y)
				if not free.has(cell):
					continue
				if lane.has(cell):
					free[cell] = lane[cell]
					continue
				var p := (Vector2(cell)+Vector2.ONE*0.5-Vector2(obj.pos)).rotated(-angle)
				# 通道口按实际中心线进出，格心偏向台角时仍保留衔接点。
				if obj.kind=="till" and absf(p.x)>half.x and p.y>half.y-0.5 and p.y<=half.y+margin:
					continue
				if (p.abs()-half).max(Vector2.ZERO).length_squared()<clearance*clearance:
					free.erase(cell)
				elif obj.kind=="till" and absf(p.x)<=half.x and p.y>half.y and p.y<half.y+margin-EPS:
					free.erase(cell)
	return free


# 只有导航需要投影到格心；交互、碰撞和模型仍沿用连续坐标。
static func _crosses_wall(a: Vector2, b: Vector2, walls: Array) -> bool:
	for wall in walls:
		var path: PackedVector2Array = wall.poly
		for i in range(1,path.size()):
			if Geometry2D.segment_intersects_segment(a,b,path[i-1],path[i])!=null:
				return true
	return false


static func _nearest(point: Vector2, normal: Vector2, free: Dictionary, used: Dictionary, poly: PackedVector2Array, walls: Array) -> Vector2i:
	var origin := Vector2i(point.floor())
	if free.is_empty():
		return origin
	var result := Vector2i(2147483647,2147483647)
	var best := 2.25
	for x in range(origin.x-1,origin.x+2):
		for y in range(origin.y-1,origin.y+2):
			var cell := Vector2i(x,y)
			if not free.has(cell) or used.has(cell) or free[cell]!=Vector2i.ZERO:
				continue
			var center := Vector2(cell)+Vector2.ONE*0.5
			if not poly.is_empty() and not Geometry2D.is_point_in_polygon(center,poly):
				continue
			var delta := center-point
			var distance := delta.length_squared()
			if delta.dot(normal)>=-0.5 and distance<best and not _crosses_wall(point,center,walls):
				result = cell
				best = distance
	return result


static func gates(data: Dictionary, free: Dictionary) -> Dictionary:
	var result := {}
	var walls := Room.partitions(data)
	for gate in data.mounts:
		if gate.kind not in DOORS:
			continue
		var poly := mount_polygon(data,gate)
		var hit := Room.sample(poly,gate.at)
		if hit.is_empty(): continue
		var cell := _nearest(hit.point+hit.inside*0.5,hit.inside,free,result,poly,walls)
		if free.has(cell):
			result[cell] = gate.kind
	return result


static func targets(obj: Dictionary, free: Dictionary = {}, used: Dictionary = {}, poly := PackedVector2Array(), walls := []) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if obj.kind=="till":
		var lane := _lane(obj)
		for p in lane:
			if not poly.is_empty() and not Geometry2D.is_point_in_polygon(Vector2(p.cell)+Vector2.ONE*0.5,poly):
				return result
			if used.has(p.cell) or (not free.is_empty() and not free.has(p.cell)):
				return result
		for p in lane:
			used[p.cell] = true
		return lane
	for side in parts(obj):
		if side.side=="body":
			continue
		var width: int = obj.rect.size[obj.turn%2]
		var strip: PackedVector2Array = side.poly
		var left := (strip[0]+strip[3])*0.5
		var right := (strip[1]+strip[2])*0.5
		var normal := strip[0].direction_to(strip[3])
		var col := 0
		for part in obj.get(side.side,[{"width":width}]):
			for i in part.width:
				var point := left.lerp(right,(col+0.5)/width)
				var cell := _nearest(point,normal,free,used,poly,walls)
				if part.get("total",-1)!=0 and (free.is_empty() or free.has(cell)):
					result.append({"cell":cell,"side":side.side,"col":col,"point":point})
					used[cell] = true
				col += 1
	return result


static func _project_item(data: Dictionary, obj: Dictionary, free: Dictionary, used: Dictionary, walls: Array) -> Array:
	var poly := PackedVector2Array()
	if data.get("islands"):
		poly = Room.polygon(data,Room.region_at(data,obj.pos))
		if poly.is_empty(): return []
	return targets(obj,free,used,poly,walls)


static func project(data: Dictionary, free: Dictionary) -> Array:
	var result := []
	var used := gates(data,free)
	var walls := Room.partitions(data)
	for obj in data.items:
		result.append(_project_item(data,obj,free,used,walls) if obj.kind in ["till","cart"] else [])
	for i in result.size():
		var obj: Dictionary = data.items[i]
		if obj.kind in ["shelf","single"]:
			result[i] = _project_item(data,obj,free,used,walls)
	return result
