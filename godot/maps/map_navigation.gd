extends RefCounted

const Rules = preload("res://maps/map_rules.gd")
const Race = preload("res://race.gd")
const DASH_RANGE := 1.8 * Rules.CELL / (2.0 * Race.WHEEL)

# 满载时的通道图。车栈缩短后只向内接近手柄，不把腾出的车位当作捷径。
var viable := {}
var cart_cells := {}
var _next := {}
var _prev := {}
var _stops := {}
var _parking := {}
var _free_layout := false
var _tills := {}
var _plans := {}
var _observed := {}
var _jams := {}


static func _flood(graph: Dictionary, starts: Array) -> Dictionary:
	var seen := {}
	var queue := []
	for cell: Vector2i in starts:
		if graph.has(cell):
			seen[cell] = true
			queue.append(cell)
	var i := 0
	while i < queue.size():
		for neighbor: Vector2i in graph[queue[i]]:
			if not seen.has(neighbor):
				seen[neighbor] = true
				queue.append(neighbor)
		i += 1
	return seen


func setup(data: Dictionary, walls: Dictionary, entrance: Vector2i, stops: Dictionary) -> void:
	_stops = stops
	_free_layout = data.has("outline")
	for table: Dictionary in [viable,cart_cells,_next,_prev,_parking,_tills,_plans,_observed,_jams]:
		table.clear()
	var free := Rules.walkable(data)
	for cell: Vector2i in free:
		_next[cell] = []
		_prev[cell] = []
	for cell: Vector2i in free:
		for step: Vector2i in Rules.DIRECTIONS:
			var neighbor := cell + step
			if Rules.can_step(cell,neighbor,free,walls):
				_next[cell].append(neighbor)
				_prev[neighbor].append(cell)

	var supplied := {}
	if _free_layout:
		for cell: Vector2i in stops:
			var stop: Dictionary = stops[cell]
			if stop.kind == "shelf":
				supplied[cell] = 2
			elif stop.kind == "cart":
				# 空出的栈位沿实际朝向回到原先的取车点。
				var length: float = stop.anchor.distance_to(stop.point)/Rules.CELL
				var count := maxi(1,ceili(length*2))
				for i in count:
					var pos: Vector2 = stop.anchor.lerp(stop.point,float(i)/count)
					var slot := Vector2i((pos/Rules.CELL).floor())
					if not free.has(slot):
						_parking[slot] = cell
	else:
		for obj: Dictionary in data.items:
			if obj.kind in ["shelf","single"]:
				Rules._stops(obj,supplied)
			elif obj.kind == "cart":
				var pickup: Vector2i = Rules.zones(obj)[0].rect.position
				var anchor := Rules.anchor(obj)
				var direction: Vector2i = Rules.DIRECTIONS[obj.turn]
				for i in obj.rect.get_area():
					_parking[anchor+direction*i] = pickup

	# 正向找入口能到的车栈，逆向找结账后仍可离店的通道。
	var entries := _flood(_next,[entrance])
	var carts := []
	var exits := []
	for cell: Vector2i in stops:
		match stops[cell].kind:
			"cart":
				if entries.has(cell):
					carts.append(cell)
			"exit":
				exits.append(cell)
	var to_exit := _flood(_prev,exits)
	for cell: Vector2i in stops:
		if stops[cell].kind == "till" and to_exit.has(cell):
			_tills[cell] = stops[cell].index
	var from_cart := _flood(_next,carts)
	var to_till := _flood(_prev,_tills.keys())
	var goods := []
	for cell: Vector2i in from_cart:
		if to_till.has(cell):
			viable[cell] = true
			if supplied.has(cell):
				goods.append(cell)
	var to_goods := _flood(_prev,goods)
	for cell: Vector2i in carts:
		if to_goods.has(cell):
			cart_cells[cell] = stops[cell].index


static func _center(cell: Vector2i) -> Vector2:
	return (Vector2(cell)+Vector2.ONE*0.5)*Rules.CELL


func _cell(at: Vector2) -> Vector2i:
	var cell := Vector2i((at/Rules.CELL).floor())
	if _free_layout and not _next.has(cell) and not _parking.has(cell):
		# 斜边上可站立的部分可能不包含该格中心。
		var best := cell
		var distance := INF
		for x in range(cell.x-1,cell.x+2):
			for z in range(cell.y-1,cell.y+2):
				var other := Vector2i(x,z)
				var d := at.distance_squared_to(_center(other))
				if d < distance and _next.has(other):
					distance = d
					best = other
		return best
	return _parking.get(cell,cell)


func _handle(cell: Vector2i, race) -> Vector2:
	var stack = race.stacks[cart_cells[cell]]
	var dist: float = (stack.pickup_distance()-Rules.CELL*0.5)*stack.scale.z+Rules.CELL*0.5
	var pos: Vector3 = stack.position+stack.basis.z.normalized()*dist
	return Vector2(pos.x,pos.z)


# 手提篮转身时会瞬间换边，用脚下位置寻路，避免来回跳过目标格。
static func _steering_point(p: Dictionary) -> Vector2:
	if p.phase=="shop" and not p.get("basket",false):return Vector2(p.cx,p.cz)
	return Vector2(p.x,p.z)


# 只沿可走通路感知四周六格。记录走过的区域，不预读远处商品与库存。
func _observe(p: Dictionary) -> Dictionary:
	var at := _cell(_steering_point(p))
	var nearby := {at:true}
	var edge := [at]
	for distance in 6:
		var fresh := []
		for cell in edge:
			for other in _next.get(cell,[]):
				if not nearby.has(other):
					nearby[other] = true
					fresh.append(other)
		edge = fresh
	var visited: Dictionary = p.get_or_add("explored",{})
	visited.merge(nearby)
	return nearby


func _choices(p: Dictionary, race, preferred: int) -> Dictionary:
	if p.has("basket"):return _explore_choices(p,race,preferred)
	var choices := {}
	if p.phase not in ["wait","shop","exit","loose"]:
		return choices
	if p.phase == "loose":
		choices[_cell(Vector2(p.cx,p.cz))] = 0
		return choices
	var shop: bool = p.phase == "shop" and p.bag.size() < Race.CAPACITY
	if shop and not p.bag.is_empty() and race._cpu(p) and race.g.t > Race.DURATION-8.0:
		shop = false
	for cell: Vector2i in _stops:
		var stop: Dictionary = _stops[cell]
		match stop.kind:
			"exit":
				if p.phase == "exit":
					choices[cell] = 0
			"till":
				if p.phase == "shop" and not p.bag.is_empty() and _tills.has(cell):
					choices[cell] = 3 if race.busy(stop.index) else (2 if shop else 0)
			"shelf":
				if (shop or p.phase == "wait") and viable.has(cell):
					var item: int = race.sections[stop.index].item
					if race._needed(p,item) and race.stock(stop.index) > 0:
						choices[cell] = 0 if preferred < 0 or item == preferred else 1
	if p.phase == "wait":
		var useful := _flood(_prev,choices.keys())
		choices.clear()
		for cell: Vector2i in cart_cells:
			var available: bool = race.stacks[cart_cells[cell]].available > 0
			choices[cell] = (0 if useful.has(cell) else 2) + (0 if available else 1)
	return choices


func _explore_choices(p: Dictionary, race, preferred: int) -> Dictionary:
	var choices := {}
	if p.phase=="loose":
		choices[_cell(Vector2(p.cx,p.cz))] = 0
		return choices
	if p.phase=="wait":
		for cell in cart_cells:
			choices[cell] = 0 if race.stacks[cart_cells[cell]].available>0 else 1
		return choices
	if p.phase not in ["shop","exit"]:return choices
	var cpu: bool = race._cpu(p)
	var shop: bool = p.phase=="shop" and p.bag.size() < (5 if p.get("basket",false) else Race.CAPACITY)
	var exploring := cpu and shop and preferred<0
	var visible := _observe(p) if exploring else {}
	var remembered: Dictionary = _observed.get_or_add(p.i,{})
	var seek := false
	var leave := false
	var nearby_bonus := {}
	var here := _cell(_steering_point(p))
	if exploring:
		var useful := false
		for item in p.items:
			if race._needed(p,item): seek = true
			if p.left[item]>0 and p.bag.has(item): useful = true
		# 手里有必选品且连续一段时间没收获，先结这一趟。
		leave = useful and (not seek or race.g.t-p.get("last_pick",race.g.t)>=10.0)
		if leave: seek = false
	for cell: Vector2i in _stops:
		var stop: Dictionary = _stops[cell]
		match stop.kind:
			"exit":
				if p.phase=="exit" and (not stop.get("side",false) or p.left.max()==0):
					choices[cell] = 0
			"till":
				if p.phase=="shop" and p.bag and _tills.has(cell):
					choices[cell] = 3 if race.busy(stop.index) else 2
			"shelf":
				if not shop or not viable.has(cell):continue
				# 只记自己亲眼看到的在售货位。离开后不预读补货或售罄状态。
				if exploring and not visible.has(cell):
					if not leave and remembered.has(cell) and race._needed(p,remembered[cell]):choices[cell] = 0
					continue
				var item: int = race.sections[stop.index].item
				if exploring:
					if race.stock(stop.index)>0:remembered[cell] = item
					else:remembered.erase(cell)
				if preferred>=0 and item!=preferred: continue
				if race.stock(stop.index)<=0 or leave:continue
				if race._needed(p,item):
					choices[cell] = 0
				elif p.get("extra",{}).get(item,0)>p.bag.count(item):
					if not exploring or here.distance_squared_to(cell)<=16: nearby_bonus[cell] = 0
	if not choices.values().has(0): choices.merge(nearby_bonus)
	if seek and not choices.values().has(0):
		var visited: Dictionary = p.explored
		var frontier := false
		for cell: Vector2i in viable:
			if not visited.has(cell) and not _tills.has(cell):
				choices[cell] = 1
				frontier = true
		if not frontier: visited.clear()
	return choices


# 按优先级、步数选目标。带货进入收银道就会被锁定，不能把它当作去下一面货架的捷径。
func _plan(start: Vector2i, p: Dictionary, race, preferred: int, avoid := true) -> Dictionary:
	var choices := _choices(p,race,preferred)
	if choices.is_empty() or not _next.has(start):
		return {}
	var occupied := {}
	if avoid and (race._cpu(p) or (preferred<0 and p.has("basket"))):
		for q in race.g.p:
			if q.i==p.i or not race.active(q): continue
			occupied[_cell(Vector2(q.x,q.z))] = true
			if q.phase not in ["wait","exit"]:
				occupied[_cell(Vector2(q.cx,q.cz))] = true
		# 只绕开附近看得见的弹片和正在喷射的枪。封死通道时沿用无避让重算。
		if p.has("basket"):
			var jam: Dictionary = _jams.get(p.i,{})
			if jam.get("until",0)>race.g.t:occupied[jam.cell] = true
			for hazard in race.gadgets:
				var danger: bool = hazard.active or hazard.kind.begins_with("spring")
				if hazard.jet and race.g.t+0.65>=hazard.initial_delay:
					var t := fposmod(race.g.t+0.65-hazard.initial_delay,hazard.interval)
					danger = danger or t<hazard.burst
				if not danger:continue
				if hazard.origin.distance_squared_to(_center(start))>9.0:continue
				var base := _cell(hazard.origin)
				var area: Rect2 = hazard.area.grow(0.22/hazard.scale.x)
				for dx in range(-1,2):
					for dy in range(-1,2):
						var cell: Vector2i = base+Vector2i(dx,dy)
						if area.has_point(hazard.local_point(_center(cell))): occupied[cell] = true
	var queue := [start]
	var previous := {start:start}
	var goal := start
	var rank := 4
	var i := 0
	var loaded: bool = p.phase == "shop" and not p.bag.is_empty()
	while i < queue.size():
		var cell: Vector2i = queue[i]
		i += 1
		if choices.get(cell,4) < rank:
			rank = choices[cell]
			goal = cell
			if rank == 0:
				break
		if loaded and _tills.has(cell):
			continue
		for neighbor: Vector2i in _next[cell]:
			if previous.has(neighbor) or occupied.has(neighbor):
				continue
			if not loaded and _tills.has(neighbor) and race.busy(_tills[neighbor]) and _tills.get(cell,-1)!=_tills[neighbor]:
				continue
			queue.append(neighbor)
			previous[neighbor] = cell
	if rank == 4:
		# A shopper in the only doorway can move. Retain the route and retry shortly.
		return {} if occupied.is_empty() else _plan(start,p,race,preferred,false)
	# 只剩忙碌的通道时，等在正向入口前；空闲后再向前进。
	var waiting := loaded and rank == 3
	var target := goal
	if waiting:
		goal = previous[goal]
	var path := {goal:goal}
	var cursor := goal
	while cursor != start:
		path[previous[cursor]] = cursor
		cursor = previous[cursor]
	var at: Vector2 = _center(goal) if waiting or (rank==1 and p.has("basket")) else _stops.get(goal,{}).get("point",_center(goal))
	var dest := {"x":at.x,"z":at.y}
	if p.phase == "loose":
		dest = {"x":p.cx,"z":p.cz}
	elif rank!=1 or not p.has("basket"):
		var stop: Dictionary = _stops[target]
		if stop.kind == "shelf":
			dest.item = race.sections[stop.index].item
		elif stop.kind == "till":
			dest.register = stop.index
	return {"goal":goal,"path":path,"dest":dest,"waiting":waiting}


func _route(p: Dictionary, race, preferred: int) -> Dictionary:
	var at := _steering_point(p)
	var start := _cell(at)
	var cached: Dictionary = _plans.get(p.i,{})
	var key := [p.phase,p.bag.size(),preferred]
	if cached and cached.key == key and race.g.t >= cached.time and race.g.t < cached.time+0.45:
		var old: Dictionary = cached.plan
		if old and old.path.has(start):
			if old.dest.has("item"):
				if (start.distance_squared_to(old.goal)>36 or race.stock(_stops[old.goal].index)>0) and (race._needed(p,old.dest.item) or p.get("extra",{}).get(old.dest.item,0)>p.bag.count(old.dest.item)):
					return old
			elif old.dest.has("register"):
				if race.busy(old.dest.register) == old.waiting:
					return old
			elif p.phase != "loose" or old.goal == _cell(Vector2(p.cx,p.cz)):
				return old
		elif not old and cached.start == start:
			return {}
	var plan := _plan(start,p,race,preferred)
	_plans[p.i] = {"key":key,"start":start,"time":race.g.t,"plan":plan}
	return plan


func find(p: Dictionary, race, preferred := -1) -> Dictionary:
	var plan := _route(p,race,preferred)
	if not plan:
		return {"empty":true}
	if p.phase == "wait":
		var handle := _handle(plan.goal,race)
		return {"x":handle.x,"z":handle.y}
	return plan.dest


# 推车转弯时如果前轮抵住柜角，先顺带留出转身距离，再重新寻路。
func _clear_belt_turn(p: Dictionary, race, heading: Vector2) -> Vector2:
	var body := Vector2(p.x,p.z)
	var flow: Vector2 = race.belt_velocity(body)
	if flow.is_zero_approx():
		p.erase("belt_turn")
		return heading
	var turn: Dictionary = p.get_or_add("belt_turn",{"at":body,"since":race.g.t})
	if turn.has("until"):
		if race.g.t<turn.until:return flow.normalized()
		p.erase("belt_turn")
		_plans.erase(p.i)
	elif body.distance_to(turn.at)>0.24:
		turn.at = body
		turn.since = race.g.t
	elif race.g.t-turn.since>0.85:
		turn.until = race.g.t+0.68
		return flow.normalized()
	return heading


func bot(p: Dictionary, race, near: Dictionary = {}) -> Dictionary:
	if p.timer > 0.0 or p.stun:
		return {}
	if p.phase == "locked":
		return {"e":p.lastE+1}
	if p.phase not in ["wait","loose","shop","exit"]:
		return {}
	if p.phase == "wait" and race.g.t < 0.35 + p.i*0.55:
		return {}
	if not near:near = race.nearby(p)
	if near.kind in ["recover","take"] or (near.kind == "pick" and race._needed(p,near.item)):
		return {"e":p.lastE+1}
	var plan := _route(p,race,-1)
	var at := _steering_point(p)
	var cell := _cell(at)
	if not plan:
		# 弹片和漂移会把车推到轮廓边缘的孤立格。沿最近的可通行方向退出来。
		if not _free_layout or viable.has(cell) or p.phase not in ["shop","loose"]:return {}
		var body := Vector2(p.x,p.z)
		var best := INF
		var goal := body
		for x in range(cell.x-5,cell.x+6):
			for y in range(cell.y-5,cell.y+6):
				var key := Vector2i(x,y)
				if not viable.has(key):continue
				var pos := _center(key)
				var d := body.distance_squared_to(pos)
				if d < best:
					best = d
					goal = pos
		var retreat := at.direction_to(goal)
		return {"x":retreat.x,"z":retreat.y}
	var next: Vector2i = plan.path[cell]
	var aim := _center(next)
	if cell == plan.goal:
		aim = Vector2(plan.dest.x,plan.dest.z)
		if plan.waiting and at.distance_to(aim) < Rules.CELL*0.25:
			return {}
		if p.phase == "wait":
			aim = _handle(cell,race)
		elif p.phase == "loose":
			aim = Vector2(p.cx,p.cz)
	elif _parking.has(Vector2i((at/Rules.CELL).floor())):
		aim = _center(cell)
	if _free_layout and not plan.waiting and _tills.has(next):
		# 斜收银道先对准入口再推进，避免朝最近格心横穿侧栏。
		var till: Node3D = race.tills[_tills[next]]
		var lane: Race.Fixture = race.store._aisles[till]
		var axis := Vector2(till.basis.x.x,till.basis.x.z).normalized()
		if lane.edge(at).z < 0.0:
			aim = at+axis
		elif absf((at-lane.center).cross(axis)) > Rules.CELL*0.15:
			aim = lane.center-axis*(lane.half.x+Rules.CELL*0.6)
		else:
			aim = _stops[next].point
	var heading := (aim-at).normalized()
	if p.phase=="shop" and not p.get("basket",false) and not plan.waiting and not _tills.has(next):
		heading = _clear_belt_turn(p,race,heading)
	# 推车顶住斜柜或人被拐角挡住时，短暂退开并绕过刚才的目标格。
	if p.has("basket") and not plan.waiting and not _tills.has(cell):
		var jam: Dictionary = _jams.get_or_add(p.i,{"at":at,"since":race.g.t})
		if race.g.t<jam.get("back",0):
			heading = jam.direction
		elif at.distance_to(jam.at)>.23:
			jam.at = at
			jam.since = race.g.t
		elif race.g.t-jam.since>1.35:
			jam.cell = next
			jam.since = race.g.t
			jam.back = race.g.t+.42
			jam.until = race.g.t+2.0
			jam.direction = -heading if not heading.is_zero_approx() else Vector2.UP
			heading = jam.direction
			_plans.erase(p.i)
	var input := {"x":heading.x,"z":heading.y}
	if p.phase == "shop" and not p.cd and not plan.waiting and not _tills.has(next):
		for other in race.g.p:
			if other.i == p.i or not race.active(other) or other.phase != "shop" or other.bag.is_empty():
				continue
			var delta := Vector2(other.cx,other.cz)-at
			if delta.length() < DASH_RANGE and heading.dot(delta)>0:
				input.d = p.lastD+1
				break
	return input
