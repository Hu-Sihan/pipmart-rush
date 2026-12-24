extends "res://race.gd"

const Motion = preload("res://maps/map_motion.gd")
const Rules = Motion.Rules
const Navigation = preload("res://maps/map_navigation.gd")

const Delivery = preload("res://maps/exterior/delivery.gd")
const Gadget = preload("res://maps/gadgets/gadget.gd")
var gadgets: Array[Gadget] = []
var conveyors: Array[Gadget] = []
var ice: Array
var surfaces: Dictionary
var delivery: Delivery
var store: Motion
var nav := Navigation.new()
var stacks: Array[Motion.CartZone] = []
var tills: Array[Motion.Checkout] = []
var racks: Array[Motion.Shelf] = []
var sections := []
var _stops := {}
var _starts: Array[Vector2] = []
var _supply := {}
var _rack_start := {}
var _shelf_cells := {}
var _triggers := {}
var _last_triggers := {}
var _exits: Array[PackedVector2Array] = []


func _init(shop, data: Dictionary) -> void:
	super(false)
	time_limit = 0.0
	store = shop
	surfaces = data.get("surfaces",{})
	ice = data.get("ice",[])
	for node in store.find_children("*","Node3D",true,false):
		if node is Gadget:
			node.setup(store)
			if node.kind=="conveyor": conveyors.append(node)
			else:
				gadgets.append(node)
				var center: Vector2 = node.area.get_center()*node.scale.x
				var right: Vector2 = node.forward.orthogonal()
				_index_area(_triggers,node,node.origin+right*center.x+node.forward*center.y,right,node.area.size*node.scale.x*0.5)
	if store.exterior: delivery = Delivery.new(shop,data)
	body_radius = Motion.RADIUS
	wheel_radius = Motion.RADIUS
	pivot = Motion.CART_OFFSET
	handle = Motion.REACH
	speed_factor = Motion.SPEED_FACTOR
	for node in store.get_node("Modules").get_children():
		if node is Motion.CartZone:
			stacks.append(node)
		elif node is Motion.Checkout:
			tills.append(node)
		elif node is Motion.Shelf:
			_rack_start[node] = sections.size()
			racks.append(node)
			if store.free_layout:
				var half := Vector2(node._half_length*node.scale.x,node._half_depth*node.scale.z+Rules.CELL*maxf(1.0,node.scale.z))
				_index_area(_shelf_cells,node,Motion._xz(node.position),Motion._xz(node.basis.x).normalized(),half)
			for zone in node._zones:
				var slot := sections.size()
				sections.append({"node":node,"zone":zone,"item":zone.config.item})
				if store.free_layout:
					continue
				for i in zone.config.width:
					var at := Vector3(node._column_x(zone.start+i),0,zone.side*Rules.CELL)
					var cell := Motion._cell(Motion._xz(node.transform*at))
					_stops[cell] = {"kind":"shelf","index":slot}
	for cell in store.zones:
		var node: Node = store.zones[cell]
		if node is Motion.CartZone:
			_stops[cell] = {"kind":"cart","index":stacks.find(node)}
		elif node is Motion.Checkout:
			_stops[cell] = {"kind":"till","index":tills.find(node)}
	for cell in shop.gates:
		if shop.gates[cell] in ["exit","both"]:
			_stops[cell] = {"kind":"exit","index":0}
	var free := Rules.walkable(data)
	if store.free_layout:
		_project_stops(data,free,shop.gates.keys())
	nav.setup(data,store.walls,shop.entrance,_stops)
	var counted := {}
	for cell in nav.viable:
		var stop: Dictionary = _stops.get(cell,{})
		if stop.get("kind")!="shelf" or counted.has(stop.index): continue
		counted[stop.index] = true
		var part: Dictionary = sections[stop.index].zone.config
		if part.total == 0: continue
		var count := TOTAL*4 if part.total < 0 else mini(TOTAL*4,part.total)
		_supply[part.item] = _supply.get(part.item,0)+count
	# Spawn on adjacent accessible tiles, including when entrance and exit coincide.
	var cells := [shop.entrance]
	for i in 4:
		if i >= cells.size(): break
		var cell: Vector2i = cells[i]
		_starts.append(Motion._xz(Motion.point(cell)))
		for dir: Vector2i in Rules.DIRECTIONS:
			if not (cell+dir) in cells and free.get(cell+dir)==Vector2i.ZERO and Rules.can_step(cell,cell+dir,free,store.walls):
				cells.append(cell+dir)


# 只按静态外接框筛选候选物体，最终命中仍用原旋转触发区。
static func _index_area(index: Dictionary, node: Node3D, center: Vector2, axis: Vector2, half: Vector2) -> void:
	var extent := axis.abs()*half.x+axis.orthogonal().abs()*half.y+Vector2.ONE*0.001
	var lo := Motion._cell(center-extent)
	var hi := Motion._cell(center+extent)
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			index.get_or_add(Vector2i(x,y),[]).append(node)


func _project_stops(data: Dictionary, free: Dictionary, gates: Array) -> void:
	var targets := Rules.Free.project(data,free)
	var nodes := store.get_node("Modules").get_children()
	for i in targets.size():
		var node: Node3D = nodes[i]
		for target in targets[i]:
			var point: Vector2 = target.point*Rules.CELL
			if node is Motion.CartZone:
				_stops[target.cell] = {"kind":"cart","index":stacks.find(node),"point":point,"anchor":Motion._xz(node.position)}
			elif node is Motion.Checkout:
				_stops[target.cell] = {"kind":"till","index":tills.find(node),"point":point}
			elif node is Motion.Shelf:
				var slot := _section(node,point)
				assert(slot >= 0)
				_stops[target.cell] = {"kind":"shelf","index":slot,"point":point}
	var gate := 0
	for mount in data.mounts:
		if mount.kind not in Rules.DOORS:
			continue
		if mount.kind != "entry":
			var region := Rules.Free._landing(Rules.Free.mount_polygon(data,mount),mount)
			_exits.append(region)
			_stops[gates[gate]].point = (region[0]+region[2])*0.5*Rules.CELL
		gate += 1


# 缩小设施时交互深度仍保留一格，按实际朝向换算回预制体局部坐标。
static func _local_zone(node: Node3D, at: Vector2) -> Vector3:
	var local := node.transform.affine_inverse()*Motion._world(at)
	if node.scale.z < 1.0:
		var half: float = node._half_depth if node is Motion.Shelf else node.get_node("Front").position.z-Motion.RADIUS
		local.z = signf(local.z)*(half+(absf(local.z)-half)*node.scale.z)
	return local


func _section(rack: Motion.Shelf, at: Vector2) -> int:
	var zone := rack._at(_local_zone(rack,at))
	return -1 if zone.is_empty() else _rack_start[rack]+rack._zones.find(zone)


func _shelf_at(at: Vector2) -> int:
	if not store.free_layout:
		var stop: Dictionary = _stops.get(Motion._cell(at),{})
		return stop.index if stop.get("kind")=="shelf" else -1
	for rack in _shelf_cells.get(Motion._cell(at),[]):
		var slot := _section(rack,at)
		if slot >= 0:
			return slot
	return -1


func reset(n: int, bots: bool) -> void:
	for stack in stacks:
		if stack.available != stack.capacity:
			stack.capacity = stack.capacity
			stack.stock_changed.emit()
	for rack in racks:
		rack.reset_stock()
	for till in tills:
		if till.owner_id >= 0: till.release(till.owner_id)
	if delivery: delivery.reset(store)
	for gadget in gadgets: gadget.advance(0.0)
	_last_triggers.clear()
	nav._plans.clear()
	nav._observed.clear()
	nav._jams.clear()
	super.reset(n,bots)
	g.restock.resize(sections.size())
	g.restock.fill(0.0)


func deal() -> void:
	var items := _supply.keys()
	items.shuffle()
	var count := maxi(1,g.p.filter(participating).size())
	var hot := items.filter(func(id):return _supply[id]<=HOT_MAX)
	if hot:
		items.erase(hot[0])
		items.push_front(hot[0])
	items = items.slice(0,LIST_SIZE)
	var goals := []
	var caps := []
	var left := TOTAL
	for i in items.size():
		var cap := maxi(1,floori(float(_supply[items[i]])/count))
		caps.append(mini(cap,7 if i==0 else 4))
		var amount := mini(cap,clampi(cap+2,5,7) if i==0 else 2)
		goals.append(amount)
		left -= amount
	var order := range(1,items.size())
	while left>0 and order:
		var i: int = order.pick_random()
		if goals[i]>=caps[i]:
			order.erase(i)
		else:
			goals[i] += 1
			left -= 1
	for p in g.p:
		p.items = items.duplicate()
		p.goals = goals.duplicate()
		_refill(p)


func _start(p: Dictionary) -> void:
	var last := Vector2(p.get("x",0),p.get("z",0))
	super._start(p)
	p.push = Vector2.ZERO
	p.slow = false
	for key in ["frozen","wet","jump","spin"]: p[key] = 0.0
	if delivery:
		p.x = last.x
		p.z = last.y
		delivery.start(p)
		return
	var at := _starts[p.i % _starts.size()]
	p.x = at.x
	p.z = at.y
	p.cx = at.x
	p.cz = at.y-handle


func _constrain(at: Vector2, radius: float) -> Vector2:
	return store._limit(at,radius)


func _respect_lane(p: Dictionary, body: Vector2, cart: Vector2, axle: Vector2) -> void:
	var next := Vector2(p.cx,p.cz)
	if store._allowed(body,Vector2(p.x,p.z)) and (not delivery or delivery.can_cross(p,body,Vector2(p.x,p.z))):
		if p.phase in ["wait","exit"]: return
		if store._allowed(cart,next) and store._allowed(cart+axle,next+_axle(p)): return
	p.x = body.x
	p.z = body.y
	p.cx = cart.x
	p.cz = cart.y
	p.vx = 0.0
	p.vz = 0.0
	p.cvx = 0.0
	p.cvz = 0.0


func belt_velocity(at: Vector2) -> Vector2:
	var flow := Vector2(surfaces.get(Motion._cell(at),Vector2i.ZERO))*1.8
	for belt in conveyors:
		if belt.area.has_point(belt.local_point(at)): flow += belt.forward*belt.speed
	return flow


func move(p: Dictionary, input: Dictionary, dt: float) -> void:
	if delivery and p.phase=="exit":
		delivery.advance(store,p,dt)
		if p.ride>0: return
		if _press(input.get("e"))>p.lastE:
			delivery.action(p)
			if p.ride>0: return
	if p.phase=="docking":
		_approach(p,dt)
		return
	var body := Vector2(p.x,p.z)
	var cart := Vector2(p.cx,p.cz)
	var axle := _axle(p)
	var pace := speed_factor
	var drift := Vector2.ZERO
	if not p.get("outdoors",false) and (gadgets or conveyors or surfaces or ice):
		var cell := Motion._cell(body)
		if preload("res://maps/gadgets/ice_field.gd").contains(ice,body/Rules.CELL): p.wet = g.t+0.08
		p.slow = false
		var nearby_triggers: Array = _triggers.get(cell,[])
		for old in _last_triggers.get(p.i,[]):
			if old not in nearby_triggers:old.touching.erase(p.i)
		_last_triggers[p.i] = nearby_triggers
		for gadget in nearby_triggers:drift += gadget.contact(p,body)
		if surfaces.get(cell)==Vector2i.ZERO: p.wet = g.t+0.08
		var flow := belt_velocity(body)
		drift += flow
		if p.phase=="loose":
			var carry := belt_velocity(cart)
			if not carry.is_zero_approx(): _shift(p,true,carry*dt)
		if _cpu(p) and p.phase=="shop" and not flow.is_zero_approx() and not p.dash:
			# 逆行时普通 AI 车速几乎等于带速，带上允许用到步行速度。
			speed_factor *= 5.8/(2.8+0.14*p.i)
		var slick: bool = p.wet>g.t
		if slick or p.slow or (_cpu(p) and not flow.is_zero_approx()):
			var wish := Vector2(_axis(input.get("x")),_axis(input.get("z"))).limit_length()
			var top := 5.8*speed_factor
			if _cpu(p):
				# 先抵消带速，滑行时提前制动，仍走相同的车轮碰撞与冰面惯性。
				if p.phase=="shop": top = (2.8+0.14*p.i)*speed_factor
				var target := wish*minf(top,2.25)
				if slick: target += (target-Vector2(p.vx,p.vz))*1.35
				wish = ((target-flow)/top).limit_length()
			if slick:
				var glide := Vector2(p.vx,p.vz)/top
				wish = glide.limit_length().lerp(wish,minf(dt*2.45,1.0))
			if p.slow: wish *= 0.42
			input = input.merged({"x":wish.x,"z":wish.y},true)
		if p.frozen>g.t: drift = Vector2.ZERO
		drift += p.push
		p.push = p.push.move_toward(Vector2.ZERO,dt*19.0)
	var lane := store.checkout_at(body)
	if not lane and p.phase=="shop":
		lane = store.checkout_at(cart)
	if lane:
		var dir := Motion._xz(lane.basis.x).normalized()
		var motion := dir*maxf(0,dir.dot(Vector2(_axis(input.get("x")),_axis(input.get("z")))))
		input = input.merged({"x":motion.x,"z":motion.y},true)
		var v := dir*maxf(0,dir.dot(Vector2(p.vx,p.vz)))
		p.vx = v.x
		p.vz = v.y
	if p.phase in ["wait","exit"] and p.stun>0:
		p.stun = maxf(0.0,p.stun-dt)
	else:
		super.move(p,input,dt)
	speed_factor = pace
	if not drift.is_zero_approx(): _shift(p,false,drift*dt)
	_respect_lane(p,body,cart,axle)
	if delivery and p.outdoors:
		delivery.traffic.contact(self,p)
		if p.hit_at==g.t: delivery.routes.erase(p.i)


func _shift(p: Dictionary, wheels: bool, offset: Vector2) -> void:
	var body := Vector2(p.x,p.z)
	var cart := Vector2(p.cx,p.cz)
	var axle := _axle(p)
	super._shift(p,wheels,offset)
	_respect_lane(p,body,cart,axle)


func _lane(at: Vector2) -> int:
	var till := store.checkout_at(at)
	return tills.find(till) if till else -1


func _at_exit(p: Dictionary) -> bool:
	if delivery: return delivery.returned(p)
	var at := Vector2(p.x,p.z)
	if not store.free_layout:
		return _stops.get(Motion._cell(at),{}).get("kind")=="exit"
	for region in _exits:
		if Geometry2D.is_point_in_polygon(at/Rules.CELL,region):
			return true
	return false


func _bot(p: Dictionary) -> Dictionary:
	if delivery and (p.outdoors or p.phase=="exit"):
		var input := delivery.bot(p)
		if p.outdoors or input: return input
	return nav.bot(p,self)


func target(p: Dictionary, preferred := -1) -> Dictionary:
	return nav.find(p,self,preferred)


func nearby(p: Dictionary) -> Dictionary:
	if p.stun or p.phase not in ["wait","shop"]:
		return super.nearby(p)
	var body := Vector2(p.x,p.z)
	if p.phase=="wait":
		for i in stacks.size():
			var local := stacks[i].transform.affine_inverse()*Motion._world(body)
			if store.free_layout:
				var factor := stacks[i].scale.z
				var end := stacks[i].pickup_distance()
				var gap := (local.z-end)*factor+Motion.RADIUS*(factor-1.0)
				local.z = end+gap/maxf(1.0,factor)
			if stacks[i].can_take(local):
				return {"kind":"take","index":i,"local":local}
		return {"kind":"rack"}
	var cart := Vector2(p.cx,p.cz)
	var till := _lane(cart)
	if till >= 0 and not p.bag.is_empty():
		return {"kind":"busy" if busy(till) else "dock","register":till}
	if p.bag.size()>=CAPACITY:
		return {"kind":"full"}
	var available := {"kind":"none"}
	for at: Vector2 in [cart+_axle(p),cart,body]:
		var slot := _shelf_at(at)
		if slot < 0: continue
		var section: Dictionary = sections[slot]
		var found := {"kind":"pick" if stock(slot)>0 else "empty","item":section.item,
			"slot":slot,"sold_out":section.zone.reserve==0}
		if not _cpu(p) or (stock(slot)>0 and _needed(p,section.item)):return found
		if available.kind=="none":available = found
	return available


# 优先保留人的站位，整车向空旷方向拉出，检查通过后才从车栈扣车。
func _pickup_cart(body: Vector2, outward: Vector2) -> Vector2:
	for step in [0,1,-1,2,-2,3,-3,4,-4]:
		var axis := outward.rotated(step*PI/8.0)
		var clear := true
		for d in [handle*0.33,handle-pivot,handle,handle+pivot]:
			var at: Vector2 = body+axis*d
			if not store._allowed(body,at) or at.distance_to(_constrain(at,wheel_radius))>0.001:
				clear = false
				break
		if clear: return body+axis*handle
	return Vector2.INF


func _interact(p: Dictionary) -> void:
	if p.phase!="wait":
		super._interact(p)
		return
	var a := nearby(p)
	if a.kind!="take": return
	var stack := stacks[a.index]
	var parked := stack.get_node("Carts").get_child(stack.available-1) as Node3D
	var pose := stack.transform*parked.transform
	var body := Vector2(p.x,p.z)
	var outward := Motion._xz(stack.basis.z).normalized()
	var cart := _pickup_cart(body,outward)
	if not cart.is_finite():
		# 狭窄的弧墙边，退到该手柄中央再试，不能越过墙或单向通道。
		var grip := Motion._xz(stack.position)+outward*((stack.pickup_distance()-Rules.CELL*0.5)*stack.scale.z+body_radius)
		for i in range(1,5):
			var step := body.lerp(grip,i*0.25)
			if not store._allowed(body,step) or step.distance_to(_constrain(step,body_radius))>0.001:return
		body = grip
		cart = _pickup_cart(body,outward)
	if not cart.is_finite() or not stack.try_take(a.local): return
	p.x = body.x
	p.z = body.y
	p.cx = cart.x
	p.cz = cart.y
	p.phase = "shop"
	p.vx = 0.0
	p.vz = 0.0
	p.shield = 1.2
	_event(p,"take",a.index)
	g.events.back().origin = pose.origin
	g.events.back().yaw = -Motion._xz(pose.basis.x).angle()


func stock(slot: int) -> int:
	return sections[slot].zone.remaining


func _restock(dt := 0.0) -> void:
	for gadget in gadgets: gadget.advance(g.t)
	if delivery: delivery.traffic.tick(g.t)
	store.players = g.p.filter(active)
	for stack in stacks:
		stack.advance(dt)
	for rack in racks:
		rack.advance(dt)
	for i in sections.size():
		var zone: Dictionary = sections[i].zone
		g.restock[i] = g.t+zone.wait if zone.remaining==0 and zone.reserve!=0 else 0.0


func _take_unit(p: Dictionary, slot: int) -> void:
	var section: Dictionary = sections[slot]
	var rack: Motion.Shelf = section.node
	var zone: Dictionary = section.zone
	if rack.take_from_zone(zone)<0: return
	var unit: int = zone.remaining
	var origin: Vector3 = rack.transform*zone.display.get_instance_transform(unit).origin if zone.display else rack.position
	p.bag.append(section.item)
	p.sources.append([slot,unit,origin])
	p.timer = 0.3 if _cpu(p) else 0.06
	_event(p,"pick",section.item)


func _return_unit(source: Array) -> void:
	var zone: Dictionary = sections[source[0]].zone
	if zone.remaining < zone.config.capacity:
		zone.remaining += 1
		if zone.display: zone.display.visible_instance_count = zone.remaining
	elif zone.reserve >= 0:
		zone.reserve += 1


func seat(ids: Array) -> void:
	super.seat(ids)
	for p in g.p:
		if not p.offline or p.phase not in ["docking","locked","scan"]:continue
		var till := tills[p.register]
		p.timer = 0.0
		if p.bag.is_empty():
			_scan(p,0.0)
			continue
		till.release(p.i)
		# 重连时从原收银道的入口继续，保留已扫码的袋子。
		var axis := Motion._xz(till.basis.x).normalized()
		var front := till.get_node("Front") as Area3D
		var width: float = front.get_node("Zone").shape.size.x*till.scale.x
		var entry := Motion._xz(till.transform*front.position)-axis*(width*0.5+wheel_radius)
		var cart := _constrain(entry,wheel_radius)
		var body := _constrain(cart-axis*handle,body_radius)
		p.x = body.x
		p.z = body.y
		p.cx = cart.x
		p.cz = cart.y
		p.vx = 0.0
		p.vz = 0.0
		p.register = -1
		p.phase = "shop"


func busy(lane: int) -> bool:
	return tills[lane].owner_id >= 0


func _movable(p: Dictionary, wheels: bool, local: int) -> bool:
	return not p.get("ride",0.0) and p.phase!="docking" and super._movable(p,wheels,local)


func _lock(p: Dictionary, lane: int) -> void:
	var till := tills[lane]
	var local := _local_zone(till,Vector2(p.cx,p.cz))
	if till.try_lock(p.i,local,p.bag.size()):
		super._lock(p,lane)
		p.phase = "docking"


# 通道入口先占位，人车到达扫码窗后才允许确认结账。
func _approach(p: Dictionary, dt: float) -> void:
	var till := tills[p.register]
	var target := Motion._xz(till.dock_position())
	target += Motion._xz(till.basis.z).normalized()*maxf(0.0,1.0-till.scale.z)*Motion.RADIUS
	var behind := target-Motion._xz(till.basis.x).normalized()*handle
	var cart := Vector2(p.cx,p.cz)
	var body := Vector2(p.x,p.z)
	var distance := maxf(cart.distance_to(target),body.distance_to(behind))
	var step := 6.0*speed_factor*dt
	var weight := step/maxf(step,distance)
	var velocity := (behind-body)*weight/dt
	body = body.lerp(behind,weight)
	cart = cart.lerp(target,weight)
	p.x = body.x
	p.z = body.y
	p.cx = cart.x
	p.cz = cart.y
	p.vx = velocity.x
	p.vz = velocity.y
	if distance<=step:
		p.phase = "locked"
		p.vx = 0.0
		p.vz = 0.0


func _finish(p: Dictionary) -> void:
	if delivery and not p.get("conceded",false):
		if p.left.max()>0 or not delivery.returned(p): return
		super._list_bonus(p)
	if p.register>=0: tills[p.register].release(p.i)
	super._finish(p)


func _list_bonus(p: Dictionary) -> void:
	if not delivery: super._list_bonus(p)


func _list_done(p: Dictionary) -> void:
	for source in p.sources:
		_return_unit(source)
	p.bag.clear()
	p.sources.clear()
	p.timer = tills[p.register].seconds_per_item


func _scan(p: Dictionary, _dt: float) -> void:
	var till := tills[p.register]
	till.remaining = p.timer+maxi(0,p.bag.size()-1)*till.seconds_per_item
	if p.timer>0: return
	if p.bag:
		if delivery and p.left[p.bag[0]]>0:
			if p.cargo.is_empty() or p.cargo.back().size()>=store.items_per_bag:
				p.cargo.append([])
			p.cargo.back().append([p.bag[0],p.sources[0]])
		_scan_unit(p,till.seconds_per_item)
		return
	till.release(p.i)
	p.register = -1
	if delivery: p.parcels = p.cargo.size()
	p.phase = "exit"
	p.cx = p.x
	p.cz = p.z
	p.vx = 0.0
	p.vz = 0.0


func checkout_item(p: Dictionary) -> Dictionary:
	if p.phase!="scan": return {}
	var till := tills[p.register]
	var scanner := till.transform*till.scanner()
	var flight := minf(FLIGHT,till.seconds_per_item*0.6)
	var at := scanner
	var size := 1.0
	var kind := "scan"
	var item: int
	if p.bag and p.timer<=flight:
		item = p.bag[0]
		var u: float = 1.0-p.timer/flight
		at = Vector3(p.cx,0.39,p.cz).lerp(scanner,u)+Vector3.UP*0.24*sin(PI*u)
		size = 0.55+0.45*u
	else:
		for ev in range(g.events.size()-1,-1,-1):
			var e: Dictionary = g.events[ev]
			if e.i!=p.i or e.kind not in ["scan","return"]: continue
			var t := clampf((g.t-e.t)/(till.seconds_per_item-flight),0,1)
			if t>=1: return {}
			kind = "accepted" if e.kind=="scan" else "returned"
			item = e.val
			at += till.basis.x*(1.0 if till.model else Motion.Checkout.MODEL_SCALE)*(0.4 if kind=="accepted" else -0.7)*t+Vector3.UP*0.16*sin(PI*t)
			size = 1.0-t*t
			break
		if kind=="scan": return {}
	return {"kind":kind,"item":item,"scanner":scanner,"x":at.x,"y":at.y,"z":at.z,"scale":size}
