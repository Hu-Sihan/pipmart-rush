@tool
extends RefCounted

const Free = preload("res://maps/free_layout.gd")
const Displays = Free.Zone.Displays
const Goods = preload("res://map_data.gd")
const CELL := 0.5
const DIAMETER := CELL
# 原车模型的长宽比，展示和推行都按车宽缩放。
const CART_LENGTH := 0.861 / 0.5124
const MIN_LENGTH := 2
const LEVELS := 4
const LIMIT := 20000
const PITCH := 0.5
const SIZE := {"cart":Vector2i(1,3), "shelf":Vector2i(MIN_LENGTH,1), "single":Vector2i(MIN_LENGTH,1), "till":Vector2i(3,1), "counter":Vector2i(5,3), "decor":Vector2i.ONE}
const TITLES := {"cart":"取车区", "shelf":"双面货架", "single":"单面货架", "till":"收银台", "counter":"打包台", "decor":"地物"}
const DOORS := Free.DOORS
const OPENINGS := ["gap","entry","exit","both"]
const DIRECTIONS := [Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT]
const TILES := {
	"vanilla":[Color("fff3ce"),Color("e6cfae")],
	"garden":[Color("d0eaa1"),Color("8ac750")],
	"biscuit":[Color("ffe296"),Color("ffe9b0")],
	"bakery":[Color("ffce8b"),Color("d38848")],
	"lilac":[Color("e6d3fb"),Color("ab7cd1")],
	"frost":[Color("bfeafc"),Color("4dbade")],
	"rink":[Color("9ce3fc"),Color("82d2f5")],
	"harvest":[Color("ffe499"),Color("e7af44")],
	"coral":[Color("ffc4b4"),Color("e77777")],
	"cash":[Color("ffd1ad"),Color("ec8865")],
	"aqua":[Color("b7e0df"),Color("5fbcc2")],
	"welcome":[Color("b6e8ce"),Color("15948a")],
	"cream":[Color("ffe4ab"),Color("f3cd88")],
	"peach":[Color("ffbc8c"),Color("ee956e")],
	"mint":[Color("a5e4ce"),Color("74c8b7")],
	"blue":[Color("b2def7"),Color("87bfeb")]
}


const BORDERED := ["garden","bakery","lilac","frost","harvest","coral","cash","aqua","welcome"]


static func tile_color(key: String, cell: Vector2i) -> Color:
	return TILES[key][0 if key in BORDERED or key=="vanilla" else (cell.x + cell.y) & 1]


# 分区地坪只有最外缘使用第二种颜色，内部相邻格连成一片。
static func trim_edges(cut: PackedVector2Array, tiles: Dictionary, cell: Vector2i, style: Variant) -> Array:
	var result := []
	if style is String and style not in BORDERED: return result
	for i in cut.size():
		var a := cut[i-1]
		var b := cut[i]
		var mid := (a+b)*0.5
		var next := cell
		for axis in 2:
			if absf(a[axis]-b[axis])>0.0001: continue
			if is_equal_approx(mid[axis],cell[axis]): next[axis]-=1
			elif is_equal_approx(mid[axis],cell[axis]+1): next[axis]+=1
		if next==cell or not is_same(tiles.get(next),style): result.append(PackedVector2Array([a,b]))
	return result


static func valid_tile(value: Variant) -> bool:
	return (value is bool and value) or (value is String and TILES.has(value))


static func cart_length(count: int) -> float:
	return CART_LENGTH + (count - 1) * PITCH


static func cart_rect(start: Vector2i, turn: int, count: int) -> Rect2i:
	var last: Vector2i = start + DIRECTIONS[turn] * (ceili(cart_length(count)) - 1)
	return Rect2i(start.min(last),(last-start).abs()+Vector2i.ONE)


static func anchor(obj: Dictionary) -> Vector2i:
	if obj.kind == "cart" and obj.turn in [1,2]:
		return obj.rect.end - Vector2i.ONE
	return obj.rect.position


static func shelf_length(obj: Dictionary) -> int:
	return obj.rect.size[obj.turn % 2]


static func legacy_size(obj: Dictionary) -> bool:
	var size: Vector2i = obj.rect.size
	if obj.turn % 2:
		size = Vector2i(size.y,size.x)
	match obj.kind:
		"cart":
			if not settings_error(obj).is_empty():
				return false
			var cells := ceili(1.5 + (obj.get("capacity",3)-1) * PITCH)
			return size == Vector2i.ONE or size == Vector2i(1,cells)
		"shelf": return size == Vector2i(13,3)
		"single": return size == Vector2i(13,2)
		"till": return size == Vector2i(5,2)
	return false


# 旧双面架保留中线，单面架和收银台保留交互边，推车保留原起点。
static func upgrade_layout(data: Dictionary) -> void:
	if data.has("outline"):
		return
	for obj in data.items:
		if not obj is Dictionary or not obj.get("rect") is Rect2i or not obj.get("turn") is int or obj.turn not in [0,1,2,3]:
			continue
		if not obj.has("kind") or not legacy_size(obj):
			continue
		if obj.kind == "cart":
			obj.rect = cart_rect(anchor(obj),obj.turn,obj.get("capacity",3))
		else:
			var axis: int = 1 - obj.turn % 2
			if obj.kind == "shelf" or obj.turn in [0,3]:
				obj.rect.position[axis] += 1
			obj.rect.size[axis] = 1
			if obj.kind == "till":
				# 两端各收一格，通道中心不动。
				var trim := along(obj).abs()
				obj.rect.position += trim
				obj.rect.size -= trim*2


static func sides(e: Vector3i) -> Array:
	var p := Vector2i(e.x,e.y)
	return [p,p - (Vector2i.DOWN if e.z == 0 else Vector2i.RIGHT)]


static func borders(p: Vector2i) -> Array:
	return [Vector3i(p.x,p.y,0), Vector3i(p.x,p.y+1,0), Vector3i(p.x,p.y,1), Vector3i(p.x+1,p.y,1)]


static func walls_for(data: Dictionary) -> Dictionary:
	if data.has("outline"):
		return Free.barriers(data)
	var walls := {}
	for p in data.floor:
		for e in borders(p):
			if not walls.erase(e):
				walls[e] = "wall"
	for e in data.edges:
		if data.edges[e] in OPENINGS:
			walls.erase(e)
		else:
			walls[e] = data.edges[e]
	return walls


static func doors(data: Dictionary) -> Dictionary:
	if data.has("outline"):
		return Free.gates(data,walkable(data))
	var landings := {}
	for edge in data.edges:
		if data.edges[edge] in DOORS:
			var pair := sides(edge)
			if data.floor.has(pair[0]) != data.floor.has(pair[1]):
				var inside: Vector2i = pair[0] if data.floor.has(pair[0]) else pair[1]
				landings[inside] = data.edges[edge]
	return landings


static func linked(a: Vector2i, b: Vector2i, walls: Dictionary) -> bool:
	var delta := (b-a).abs()
	if delta.x + delta.y != 1:
		return false
	return not walls.has(Vector3i(maxi(a.x,b.x),maxi(a.y,b.y),delta.x))


static func along(obj: Dictionary) -> Vector2i:
	return DIRECTIONS[(obj.turn+3)%4]


# 角色和车各宽一格。普通格可自由行走，收银通道只能沿指定方向进出。
static func walkable(data: Dictionary) -> Dictionary:
	if data.has("outline"):
		return Free.walkable(data)
	var free := {}
	for cell in data.floor:
		free[cell] = Vector2i.ZERO
	for obj in data.items:
		var rect: Rect2i = obj.rect
		for x in range(rect.position.x,rect.end.x):
			for y in range(rect.position.y,rect.end.y):
				free.erase(Vector2i(x,y))
		if obj.kind == "till":
			var strip: Rect2i = zones(obj)[0].rect
			for x in range(strip.position.x,strip.end.x):
				for y in range(strip.position.y,strip.end.y):
					var cell := Vector2i(x,y)
					if free.has(cell):
						free[cell] = along(obj)
	return free


static func can_step(a: Vector2i, b: Vector2i, free: Dictionary, walls: Dictionary) -> bool:
	if not free.has(a) or not free.has(b) or not linked(a,b,walls):
		return false
	var step := b-a
	# 斜向收银道在网格导航中允许沿两个正向分量前进。
	var dir := Vector2(step)
	return (free[a] == Vector2i.ZERO or dir.dot(Vector2(free[a]))>0) and (free[b] == Vector2i.ZERO or dir.dot(Vector2(free[b]))>0)


static func zones(obj: Dictionary) -> Array:
	if obj.kind in ["counter","decor"]:
		return []
	var rect: Rect2i = obj.rect
	var result := []
	var dir: Vector2i = DIRECTIONS[obj.turn]
	for face in ["front","back"]:
		var strip := rect
		var axis := absi(dir.y)
		strip.position[axis] += rect.size[axis] if dir[axis] > 0 else -1
		strip.size[axis] = 1
		result.append({"side":face, "rect":strip})
		if obj.kind != "shelf":
			break
		dir = -dir
	return result


static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)


static func display_limit(model: String, item: int, width: int) -> int:
	return Displays.capacity(model,item,width) if Displays.MODELS.has(model) else width*LEVELS


static func valid_length(model: String, length: int) -> bool:
	if Displays.MODELS.has(model): return length == Displays.columns(model)
	return length >= MIN_LENGTH and length <= LIMIT


static func valid_face(parts: Array, length: int, model := "") -> bool:
	if not valid_length(model,length):
		return false
	var width := 0
	for p in parts:
		if not p is Dictionary:
			return false
		for key in ["width","item","capacity","initial","total","batch"]:
			if not p.get(key) is int:
				return false
		if p.item < 0 or p.item >= Goods.CN.size() or p.width < 1 or p.width > length:
			return false
		if p.capacity < 1 or p.capacity > display_limit(model,p.item,p.width) or p.initial < 0 or p.initial > p.capacity:
			return false
		if (p.total != -1 and p.total < p.initial) or p.batch < 1:
			return false
		if not _number(p.get("delay")) or p.delay < 0 or not _number(p.get("interval")) or p.interval <= 0:
			return false
		width += p.width
	return width == length

static func _shape(obj: Dictionary) -> String:
	if (obj.has("model") or obj.get("kind")=="decor") and (not obj.has("pos") or not Free.Zone.has_model(obj.get("model")) or Free.Zone.kind(obj.model)!=obj.kind):
		return "物品库模型规格无效"
	if not SIZE.has(obj.get("kind")) or not obj.get("rect") is Rect2i or not obj.get("turn") is int or obj.turn not in [0,1,2,3]:
		return "设施类型、位置或朝向无效"
	if obj.kind == "cart":
		var error := settings_error(obj)
		if not error.is_empty():
			return error
		if obj.rect != cart_rect(anchor(obj),obj.turn,obj.get("capacity",3)):
			return "取车区占地与满载长度不符"
		return ""
	if obj.kind in ["shelf","single"]:
		var length := shelf_length(obj)
		if not valid_length(obj.get("model",""),length) or obj.rect.size[1-obj.turn%2] != 1:
			return "请保持预制柜原有列数" if obj.has("model") else "货架宽度须为 1 格，长度至少 2 格且不能超过地图上限"
		return ""
	var extent: Vector2i = SIZE[obj.kind]
	if obj.turn % 2:
		extent = Vector2i(extent.y,extent.x)
	if obj.rect.size != extent:
		return "%s 占地与朝向不符" % TITLES[obj.kind]
	return ""


static func settings_error(obj: Dictionary) -> String:
	if obj.kind == "cart":
		var cap: Variant = obj.get("capacity",3)
		var seconds: Variant = obj.get("refill_seconds",3.0)
		if not cap is int or cap < 1 or cap > 8 or not _number(seconds) or seconds < 0.1:
			return "推车上限须为 1 至 8 辆，补车间隔至少 0.1 秒"
	if obj.kind == "till":
		var scan: Variant = obj.get("seconds_per_item",0.58)
		if not _number(scan) or scan < 0.1 or scan > 10.0:
			return "每件扫码时间须在 0.1 至 10 秒之间"
	if obj.kind in ["shelf","single"]:
		if obj.kind == "single" and obj.get("back",[]) != []:
			return "单面货架不能配置背面商品"
		for zone in zones(obj):
			var parts: Variant = obj.get(zone.side)
			if not parts is Array or not valid_face(parts,shelf_length(obj),obj.get("model","")):
				return "%s陈列无效，请检查 %d 格分区、库存和补货设置" % ["正面" if zone.side=="front" else "背面",shelf_length(obj)]
	return ""


static func _parts(obj: Dictionary) -> Array:
	var parts := zones(obj)
	parts.append({"side":"body","rect":obj.rect})
	return parts


static func _reserve(data: Dictionary, walls: Dictionary, obj: Dictionary, occupied: Dictionary) -> String:
	for part in _parts(obj):
		var rect: Rect2i = part.rect
		var trigger: bool = part.side != "body"
		var name: String = TITLES[obj.kind] + ("触发区" if trigger else "")
		var dir: Vector2i = DIRECTIONS[obj.turn] * (-1 if part.side == "back" else 1)
		for x in range(rect.position.x,rect.end.x):
			for y in range(rect.position.y,rect.end.y):
				var p := Vector2i(x,y)
				if not data.floor.has(p):
					return "%s%s 地板不足" % [name,p]
				if occupied.has(p):
					return "%s%s 与%s重叠" % [name,p,occupied[p]]
				if trigger and not linked(p,p-dir,walls):
					return "%s%s 被墙隔断" % [name,p]
				if not trigger and ((x>rect.position.x and walls.has(Vector3i(x,y,1))) or (y>rect.position.y and walls.has(Vector3i(x,y,0)))):
					return "%s%s 跨越墙体" % [name,p]
				occupied[p] = name
	return ""


static func conflict(data: Dictionary, walls: Dictionary, obj: Dictionary, skip: int = -1) -> String:
	if data.has("outline"):
		return Free.conflict(data,obj,skip)
	var reason := _shape(obj)
	if not reason.is_empty():
		return reason
	var occupied := {}
	for p in doors(data):
		occupied[p] = "出入口"
	reason = _reserve(data,walls,obj,occupied)
	if not reason.is_empty():
		return reason
	var near: Rect2i = obj.rect.grow(2)
	for i in data.items.size():
		if i == skip or not near.intersects(data.items[i].rect):
			continue
		for a in _parts(obj):
			for b in _parts(data.items[i]):
				if a.rect.intersects(b.rect):
					return "与%s%s重叠" % [TITLES[data.items[i].kind],"触发区" if b.side!="body" else ""]
	return ""


static func _stops(obj: Dictionary, stops: Dictionary, free := {}) -> void:
	if obj.has("pos"):
		for target in Free.targets(obj,free):
			stops[target.cell] = 1 if obj.kind=="cart" else (3 if obj.kind=="till" else 2)
		return
	var tangent := along(obj)
	for zone in zones(obj):
		var rect: Rect2i = zone.rect
		var cell := rect.position if obj.turn < 2 else rect.end - Vector2i.ONE
		if obj.kind in ["shelf","single"]:
			for part in obj[zone.side]:
				for i in part.width:
					if part.total != 0:
						stops[cell] = 2
					cell += tangent
		else:
			for i in rect.get_area():
				stops[cell] = 1 if obj.kind=="cart" else 3
				cell += tangent


# 同一格在取车、取货和结账后都可能再次经过，共用门尤其如此。
static func _route(free: Dictionary, walls: Dictionary, gates: Dictionary, stops: Dictionary) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	var queue: Array[Vector3i] = []
	var previous := {}
	for cell: Vector2i in gates:
		if gates[cell] != "exit":
			var start := Vector3i(cell.x,cell.y,0)
			queue.append(start)
			previous[start] = start
	var index := 0
	while index < queue.size():
		var state := queue[index]
		index += 1
		var p := Vector2i(state.x,state.y)
		if state.z == 3 and gates.get(p) in ["exit","both"]:
			while true:
				path.append(Vector2i(state.x,state.y))
				if previous[state] == state:
					break
				state = previous[state]
			path.reverse()
			break
		for offset: Vector2i in DIRECTIONS:
			var q := p + offset
			if not can_step(p,q,free,walls):
				continue
			var next := Vector3i(q.x,q.y,state.z)
			if stops.get(q) == state.z + 1:
				next.z += 1
			if not previous.has(next):
				previous[next] = state
				queue.append(next)
	return path


static func check(data: Dictionary, walls: Dictionary) -> Dictionary:
	var errors := PackedStringArray()
	var path: Array[Vector2i] = []
	if not data.get("floor") is Dictionary or not data.get("edges") is Dictionary or not data.get("items") is Array:
		errors.append("地图布局数据无效")
		return {"errors":errors,"path":path}
	for p in data.floor:
		if not p is Vector2i or not valid_tile(data.floor[p]):
			errors.append("地板格数据无效")
			return {"errors":errors,"path":path}
	var room := data.has("outline")
	var door_count := 0
	var free := {}
	if room:
		var error := Free.error(data)
		if not error.is_empty():
			errors.append(error)
			return {"errors":errors,"path":path}
		# 缺少预计算的墙时，仍要隔开独立区域并阻断内部墙段。
		if walls.is_empty() and (data.get("islands") or data.get("extra_lines")):
			walls = walls_for(data)
		free = walkable(data)
		for mount in data.mounts:
			if mount.kind in DOORS:
				door_count += 1
	for e in data.edges:
		if not e is Vector3i or e.z not in [0,1] or (data.edges[e] not in OPENINGS and data.edges[e] not in ["wall","glass"]):
			errors.append("墙段或门的类型无效")
			return {"errors":errors,"path":path}
		if data.edges[e] in DOORS:
			door_count += 1
			if walls.has(e):
				errors.append("出入口%s 被墙挡住" % e)
	var gates := Free.gates(data,free) if room else doors(data)
	if door_count != gates.size():
		errors.append("门须位于外墙，各门内侧落脚格不能重叠。共用时请使用双向门。")
	if not gates.values().has("both"):
		if not gates.values().has("entry"):
			errors.append("缺少入口")
		if not gates.values().has("exit"):
			errors.append("缺少出口")
	var occupied := {}
	for p in gates:
		occupied[p] = "出入口"
	var kinds := {}
	var stops := {}
	var targets := Free.project(data,free) if room else []
	for i in data.items.size():
		var obj: Variant = data.items[i]
		if room:
			kinds[obj.kind] = true
			for target in targets[i]:
				stops[target.cell] = 1 if obj.kind=="cart" else (3 if obj.kind=="till" else 2)
			continue
		if not obj is Dictionary:
			errors.append("设施数据无效")
			continue
		var reason := _shape(obj)
		if not reason.is_empty():
			errors.append(reason)
			continue
		kinds[obj.kind] = true
		reason = settings_error(obj)
		if not reason.is_empty():
			errors.append("%s%s %s" % [TITLES[obj.kind],obj.rect.position,reason])
			continue
		reason = _reserve(data,walls,obj,occupied)
		if not reason.is_empty():
			errors.append(reason)
			continue
		_stops(obj,stops)
	if not kinds.has("cart"):
		errors.append("缺少取车区")
	if not kinds.has("till"):
		errors.append("缺少收银台")
	if not kinds.has("shelf") and not kinds.has("single"):
		errors.append("缺少货架")
	if errors.is_empty():
		path = _route(free if room else walkable(data),walls,gates,stops)
		if path.is_empty():
			errors.append("无法完成进门 → 取车 → 取有货商品 → 结账 → 出门，请检查收银单向箭头、通路和库存")
	return {"errors":errors,"path":path}
