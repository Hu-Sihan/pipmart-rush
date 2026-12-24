@tool
extends RefCounted

const Shape = preload("res://maps/room_shape.gd")


static func contour(path: PackedVector2Array) -> PackedVector2Array:
	if path.is_empty(): return path
	if path.size()<2 or path[0].distance_to(path[-1])<0.04 and path.size()<4:
		var disk := PackedVector2Array()
		for i in 20: disk.append(path[0]+Vector2.from_angle(i*TAU/20)*0.5)
		return disk
	# 单点和没有围出面积的短划保留画笔手感。
	var area := 0.0
	for i in path.size(): area += (path[i]-path[0]).cross(path[i-1]-path[0])
	if absf(area)<0.18:
		var strip := Geometry2D.offset_polyline(path,0.43,Geometry2D.JOIN_ROUND,Geometry2D.END_ROUND)
		return strip[0] if strip else PackedVector2Array()
	var line := path.duplicate()
	if line.size()>3 and line[0].distance_to(line[-1])<0.16: line.resize(line.size()-1)
	var smooth := PackedVector2Array()
	for i in line.size():
		var a := line[i]
		var b := line[(i+1)%line.size()]
		var cut := minf(0.25,0.18/maxf(0.001,a.distance_to(b)))
		smooth.append(a.lerp(b,cut))
		smooth.append(b.lerp(a,cut))
	return smooth


static func contains(fields: Array, point: Vector2) -> bool:
	for poly in fields:
		if Geometry2D.is_point_in_polygon(point,poly): return true
	return false


static func clipped(fields: Array, data: Dictionary) -> Array:
	var output := []
	for poly in fields:
		for region in Shape.regions(data):
			output.append_array(Geometry2D.intersect_polygons(poly,region.outline))
	return output


# 三角化需要简单多边形。擦出内孔时沿孔内一点拆成两个半区。
static func subtract(poly: PackedVector2Array, cut: PackedVector2Array) -> Array:
	var parts := Geometry2D.clip_polygons(poly,cut)
	for hole in parts:
		if not Geometry2D.is_polygon_clockwise(hole): continue
		var ids := Geometry2D.triangulate_polygon(hole)
		if ids.size()<3: return [poly]
		var y: float = (hole[ids[0]].y+hole[ids[1]].y+hole[ids[2]].y)/3.0
		var bounds := Rect2(poly[0],Vector2.ZERO)
		for p in poly: bounds = bounds.expand(p)
		var result := []
		for edge in [bounds.position.y-1,bounds.end.y+1]:
			var half := Shape._box(Vector2(bounds.position.x-1,minf(y,edge)),Vector2(bounds.end.x+1,maxf(y,edge)))
			for piece in Geometry2D.intersect_polygons(poly,half):
				result.append_array(Geometry2D.clip_polygons(piece,cut))
		return result
	return parts


static func paint(data: Dictionary, poly: PackedVector2Array, erase: bool) -> void:
	if poly.size()<3: return
	var fields: Array = data.get("ice",[])
	var tiles: Dictionary = data.get("surfaces",{})
	for cell in tiles.keys():
		if tiles[cell]!=Vector2i.ZERO: continue
		for region in Shape.regions(data):
			fields.append_array(Shape.clip(region.outline,cell))
		tiles.erase(cell)
	for cut in clipped([poly],data):
		var kept := []
		for old in fields:
			if erase:
				kept.append_array(subtract(old,cut))
			else:
				var union := Geometry2D.merge_polygons(old,cut)
				if union.size()==1: cut = union[0]
				else: kept.append_array(subtract(old,cut))
		if not erase:
			kept.append(cut)
			for cell in Shape.tiles(cut): tiles.erase(cell)
		fields = kept
	if fields: data.ice = fields
	else: data.erase("ice")
	if tiles.is_empty(): data.erase("surfaces")


static func valid(data: Dictionary) -> bool:
	if not data.ice is Array: return false
	var total := 0
	for poly in data.ice:
		if not poly is PackedVector2Array or poly.size()<3: return false
		total += poly.size()
		if total>Shape.LIMIT: return false
		for p in poly:
			if not p.is_finite() or maxf(absf(p.x),absf(p.y))>1000000.0: return false
		var ids := Geometry2D.triangulate_polygon(poly)
		if ids.is_empty(): return false
		var inside: Vector2 = (poly[ids[0]]+poly[ids[1]]+poly[ids[2]])/3.0
		var index := Shape.region_at(data,inside)
		if index<0 or not Geometry2D.clip_polygons(poly,Shape.polygon(data,index)).is_empty(): return false
	return true
