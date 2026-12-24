@tool
extends RefCounted

const LIMIT := 20000


# 旧图仍使用根字典作为第 0 区。额外轮廓只存自身的墙段信息。
static func regions(data: Dictionary) -> Array:
	var result := [data]
	if data.get("islands") is Array:
		result.append_array(data.islands)
	return result


static func polygon(data: Dictionary, index: int) -> PackedVector2Array:
	var region := data
	if index != 0:
		if index < 1 or not data.get("islands") is Array or index > data.islands.size() or not data.islands[index-1] is Dictionary:
			return PackedVector2Array()
		region = data.islands[index-1]
	return region.outline if region.get("outline") is PackedVector2Array else PackedVector2Array()


static func closest(data: Dictionary, p: Vector2) -> Dictionary:
	var best := INF
	var result := {}
	for index in regions(data).size():
		var poly := polygon(data,index)
		if poly.size() < 3: continue
		var hit := nearest(poly,p)
		if hit.is_empty(): continue
		var dist := p.distance_squared_to(hit.point)
		if dist < best:
			best = dist
			result = hit
			result.region = index
	return result


static func region_at(data: Dictionary, p: Vector2) -> int:
	var count: int = data.islands.size()+1 if data.get("islands") is Array else 1
	for index in count:
		var poly := polygon(data,index)
		if poly.size()>=3 and Geometry2D.is_point_in_polygon(p,poly):
			return index
	return -1


# 只带 region 的辅助线是内部隔墙。poly 按相邻采样点依次连接，不闭合。
static func partitions(data: Dictionary) -> Array:
	var result := []
	var lines = data.get("extra_lines",[])
	if not lines is Array: return result
	for index in lines.size():
		var line = lines[index]
		if not line is Dictionary or not line.get("region") is int: continue
		if polygon(data,line.region).size()<3: continue
		if not line.get("path") is PackedVector2Array or line.path.size()<2: continue
		result.append({"index":index,"poly":line.path,"style":line.get("style","wall"),"region":line.region})
	return result


static func error(poly: PackedVector2Array) -> String:
	var count := poly.size()
	if count < 3:
		return "至少需要三个点才能闭合"
	if count > LIMIT:
		return "轮廓超过地图上限"
	for p in poly:
		if not p.is_finite():
			return "轮廓坐标无效"
	for i in count:
		var a := poly[i]
		var b := poly[(i+1)%count]
		if a.distance_squared_to(b) < 0.000001:
			return "轮廓有重合的端点"
		if (a-poly[i-1]).normalized().dot((b-a).normalized()) < -0.999999:
			return "轮廓不能原路折返"
		for j in range(i+2,count):
			if i==0 and j==count-1:
				continue
			var near := Geometry2D.get_closest_points_between_segments(a,b,poly[j],poly[(j+1)%count])
			if near[0].distance_squared_to(near[1]) < 0.00000001:
				return "轮廓不能自交或重叠"
	if Geometry2D.triangulate_polygon(poly).is_empty():
		return "轮廓没有围出有效面积"
	if tiles(poly).is_empty():
		return "地面无效或超过 20,000 格"
	return ""


static func _box(a: Vector2, b: Vector2) -> PackedVector2Array:
	return PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)])


static func clip(poly: PackedVector2Array, cell: Vector2i, inset := 0.0) -> Array:
	var pad := Vector2.ONE * inset
	return Geometry2D.intersect_polygons(poly,_box(Vector2(cell)+pad,Vector2(cell+Vector2i.ONE)-pad))


static func tiles(poly: PackedVector2Array) -> Dictionary:
	if poly.size()<3:
		return {}
	var lo := poly[0].floor()
	var hi := poly[0].ceil()
	for p in poly:
		lo = lo.min(p.floor())
		hi = hi.max(p.ceil())
	if hi.x-lo.x > LIMIT or hi.y-lo.y > LIMIT:
		return {}
	# 按行求交，凹形房间在同一行可能有多个互不相连的区间。
	var floor_cells := {}
	for y in range(int(lo.y),int(hi.y)):
		var strip := _box(Vector2(lo.x,y),Vector2(hi.x,y+1))
		for part in Geometry2D.intersect_polygons(poly,strip):
			var left := hi.x
			var right := lo.x
			for p in part:
				left = minf(left,p.x)
				right = maxf(right,p.x)
			for x in range(floori(left),ceili(right)):
				floor_cells[Vector2i(x,y)] = true
				if floor_cells.size() > LIMIT:
					return {}
	return floor_cells


static func perimeter(poly: PackedVector2Array) -> float:
	var total := 0.0
	for i in poly.size():
		total += poly[i-1].distance_to(poly[i])
	return total


static func joint(poly: PackedVector2Array, i: int) -> Vector2:
	var prev := poly[i-1].direction_to(poly[i])
	var next := poly[i].direction_to(poly[(i+1)%poly.size()])
	var bisector := (prev+next) / maxf(0.0001,1.0+prev.dot(next))
	return Vector2(-bisector.y,bisector.x).limit_length(3.0)


# 沿周长取一段连续折线。门窗和墙板共用分割点，包括跨越起点的情况。
static func span(poly: PackedVector2Array, start: float, width: float) -> Array:
	var total := perimeter(poly)
	var low := fposmod(start,total)
	var high := low+minf(width,total)
	var walked := 0.0
	var result := []
	for index in poly.size()*2:
		var i := index%poly.size()
		var j := (i+1)%poly.size()
		var a := poly[i]
		var b := poly[j]
		var length := a.distance_to(b)
		var begin := maxf(low-walked,0.0)
		var end := minf(high-walked,length)
		if end > begin+0.00001:
			var dir := a.direction_to(b)
			var n := Vector2(-dir.y,dir.x)
			var u := joint(poly,i) if begin<0.00001 else n
			var v := joint(poly,j) if end>length-0.00001 else n
			result.append({"edge":i,"a":a if begin<0.00001 else a+dir*begin,"b":b if end>length-0.00001 else a+dir*end,"u":u,"v":v})
		walked += length
		if walked >= high:
			break
	return result


static func nearest(poly: PackedVector2Array, p: Vector2) -> Dictionary:
	var best := INF
	var hit := {}
	var walked := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i+1)%poly.size()]
		var q := Geometry2D.get_closest_point_to_segment(p,a,b)
		var dist := p.distance_squared_to(q)
		if dist < best:
			best = dist
			hit = {"point":q,"at":walked+a.distance_to(q),"edge":i}
		walked += a.distance_to(b)
	return hit


static func sample(poly: PackedVector2Array, at: float) -> Dictionary:
	var total := perimeter(poly)
	if total <= 0.0:
		return {}
	var s := fposmod(at,total)
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i+1)%poly.size()]
		var length := a.distance_to(b)
		if s < length or i==poly.size()-1:
			var dir := a.direction_to(b)
			var inside := Vector2(-dir.y,dir.x)
			if Geometry2D.is_polygon_clockwise(poly):
				inside = -inside
			return {"point":a+dir*s,"dir":dir,"inside":inside,"edge":i}
		s -= length
	return {}
