extends RefCounted

const DURATION := 90.0
const LIST_SIZE := 6
const TOTAL := 18
const HOT_MAX := 16
const PLENTIFUL := 100
const FIND_TIME := 6.0
const FIND_COOLDOWN := 15.0
const CAPACITY := 10
const REACH := 1.13
const BODY := 0.38
const WHEEL := 0.40
const AXLE := 0.265
const KICK_SPEED := 8.5
const STUN_TIME := 1.35
const RECOVER_DISTANCE := 0.94
const RACK := Vector2(-13.85, 13.65)
const CHECKOUT_Z := 12.79
const OUT := Vector2(11.0, 21.4)
const SCAN_INTERVAL := 0.58
const FLIGHT := 0.31
const MAP := preload("res://map_data.gd")
const PRODUCT_COUNT := len(MAP.CN)
const W := 151
const H := 111
const CELL := 0.4
const BLOCKED := 30000
const NEIGHBORS := [1, -1, W, -W, W + 1, W - 1, 1 - W, -1 - W]

# Only g travels over the network. Fixed store geometry and routing are shared across rounds.
var g: Dictionary
var fixed_store: bool
var time_limit := DURATION
var marathon := false
var body_radius := BODY
var wheel_radius := WHEEL
var pivot := AXLE
var handle := REACH
var speed_factor := 1.0
static var _bins := {}
static var shelves: Array[Fixture] = []
static var supply := PackedInt32Array()
static var contested: Array[int] = []
var positions: Array[PackedVector3Array] = []
static var _routes: Array[PackedInt32Array] = []


class Fixture:
	var center: Vector2
	var half: Vector2
	var c: float
	var s: float
	var item: int
	var slot := -1
	var capacity := 0

	func _init(row: Array) -> void:
		center = Vector2(row[0], row[1])
		half = Vector2(row[2], row[3])
		c = cos(row[4])
		s = sin(row[4])
		item = row[5] if row.size() > 5 else -1
		if item >= 0: capacity = row[6]

	# Unit normal in world XZ, followed by signed distance. Zero depth denotes a circle.
	func edge(at: Vector2) -> Vector3:
		var d := at - center
		if half.y == 0.0:
			var r := maxf(0.0000001, d.length())
			return Vector3(d.x / r, d.y / r, r - half.x)
		var local := Vector2(d.x*c - d.y*s, d.x*s + d.y*c)
		var normal := local - local.clamp(-half, half)
		var distance := normal.length()
		if distance > 0.0:
			normal /= distance
		else:
			var depth := local.abs() - half
			distance = maxf(depth.x, depth.y)
			if depth.x > depth.y:
				normal.x = -1.0 if local.x < 0 else 1.0
			else:
				normal.y = -1.0 if local.y < 0 else 1.0
		return Vector3(normal.x*c + normal.y*s, normal.y*c - normal.x*s, distance)


func _init(fixed := true) -> void:
	fixed_store = fixed
	if not fixed: return
	if _bins.is_empty():
		supply.resize(PRODUCT_COUNT)
		for row in MAP.COLLIDERS:
			var shape := Fixture.new(row)
			if shape.item >= 0:
				shape.slot = shelves.size()
				shelves.append(shape)
				supply[shape.item] += shape.capacity
			var radius := Vector2.ONE * (shape.half.length() + 1.55)
			var lo := ((shape.center - radius) / 3).floor()
			var hi := ((shape.center + radius) / 3).floor()
			for x in range(int(lo.x), int(hi.x) + 1):
				for z in range(int(lo.y), int(hi.y) + 1):
					_bins.get_or_add(x + 64*z, []).append(shape)
		for id in PRODUCT_COUNT:
			if supply[id] > 0 and supply[id] <= HOT_MAX:
				contested.append(id)
		_build_routes()
	positions.resize(shelves.size())
	reset(1, false)


func reset(n: int, bots: bool) -> void:
	g = { "n": n, "bots": bots, "t": 0.0, "p": [], "events": [], "seq": 0, "column": 0, "taken": [], "restock": [] }
	if fixed_store:
		for shelf in shelves:
			g.taken.append([])
			g.restock.append(0.0)
	for i in 4:
		g.p.append(_racer(i))


func deal() -> void:
	var hot: int = contested.pick_random()
	var players := maxi(1,g.p.filter(participating).size())
	var demand := clampi(floori(float(supply[hot])/players)+2,5,7)
	# A small party still competes for the opening batch. The reserve arrives later.
	var reserve := maxi(0,supply[hot]-(demand-1)*players) if players>1 else 0
	for shelf in shelves:
		g.taken[shelf.slot] = []
		g.restock[shelf.slot] = 0.0
		if shelf.item==hot and reserve>0:
			var held := mini(reserve,shelf.capacity)
			g.taken[shelf.slot] = range(held)
			g.restock[shelf.slot] = 18.0
			reserve -= held
	var zones := range(MAP.BY_ZONE.size())
	zones.erase(MAP.zone_of(hot))
	zones.shuffle()
	for p in g.p:
		_new_list(p,hot,demand,zones)


func _new_list(p: Dictionary, hot: int, demand: int, zones: Array) -> void:
	p.items = [hot]
	p.goals = [demand]
	for j in LIST_SIZE-1:
		var zone: int = zones[(2*p.i+j)%zones.size()]
		var choices: Array = MAP.BY_ZONE[zone].filter(func(id):return id not in contested)
		p.items.append(choices.pick_random())
		p.goals.append(2)
	var extra := TOTAL-demand-2*(LIST_SIZE-1)
	while extra>0:
		var index := randi_range(1,LIST_SIZE-1)
		if p.goals[index]<4:
			p.goals[index] += 1
			extra -= 1
	_refill(p)


func _refill(p: Dictionary) -> void:
	p.left.resize(PRODUCT_COUNT)
	p.left.fill(0)
	for i in p.items.size():
		p.left[p.items[i]] = p.goals[i]


func _start(p: Dictionary) -> void:
	p.x = -13.62 + (int(p.i) % 2)*1.24
	p.z = 15.22 + (int(p.i) >> 1)*1.84
	p.cx = p.x
	p.cz = p.z - REACH
	p.phase = "wait"
	p.register = -1
	p.total = 0
	p.bag = []
	p.sources = []
	p.find_item = -1
	p.dash_hit = false
	for key in ["dash", "cd", "stun", "shield", "timer", "vx", "vz", "cart_yaw", "cvx", "cvz"]:
		p[key] = 0.0


func _racer(i: int, id := "", items := [], goals := []) -> Dictionary:
	var p := {"i": i, "skin": i, "id": id if id else "cpu%d" % i, "offline":false, "score": 0, "lastD": 0, "lastE": 0,
		"lastF":0, "find_at":-FIND_COOLDOWN, "items":items, "goals":goals, "left":[], "finished_at":0.0}
	_refill(p)
	_start(p)
	return p


func _cpu(p: Dictionary) -> bool:
	return p.id == "cpu%d" % p.i


func participating(p: Dictionary) -> bool:
	return g.bots or not _cpu(p)


func active(p: Dictionary) -> bool:
	return not p.offline and p.phase!="done" and participating(p)


func over() -> bool:
	if time_limit>0.0 and g.t>=time_limit: return true
	if g.t<=0: return false
	if g.bots and g.p.any(func(p):return p.offline):
		return not g.p.any(func(p):return active(p) and not _cpu(p))
	return not g.p.any(active)


func seat(ids: Array) -> void:
	if over(): return
	var humans := []
	for id in ids:
		if id is String and id and not id in ["cpu0", "cpu1", "cpu2", "cpu3"] and not id in humans:
			humans.append(id)
			if humans.size() == 4:
				break
	for p in g.p:
		if p.phase=="done" or _cpu(p): continue
		if g.get("countdown") != null:
			# Keep a disconnected shopper's list and cart, but release their register.
			if fixed_store and p.offline and p.id in humans and p.phase in ["locked","scan"] and busy(p.register):
				p.register = _open_lane(p.cx)
				p.x = _lane_x(p.register)
				p.z = CHECKOUT_Z-REACH
				p.cx = p.x
				p.cz = CHECKOUT_Z
			p.offline = p.id not in humans
		elif p.id not in humans:
			for source in p.sources:
				_return_unit(source)
			g.p[p.i] = _racer(p.i,"",p.items,p.goals)
	for id in humans:
		if g.p.any(func(p): return p.id == id):
			continue
		var slot: int = g.p.find_custom(_cpu)
		if slot >= 0:
			g.p[slot] = _racer(slot, id, g.p[slot].items,g.p[slot].goals)


func _cell(at: Vector2) -> int:
	return floori(at.x / 3.0) + 64*floori(at.y / 3.0)


func _constrain(at: Vector2, radius: float) -> Vector2:
	for pass_index in 2:
		var start := at
		for b: Fixture in _bins.get(_cell(at), []):
			var hit := b.edge(at)
			if hit.z < radius:
				at += Vector2(hit.x, hit.y) * (radius - hit.z)
		if start.is_equal_approx(at): break
	return at


func _axle(p: Dictionary) -> Vector2:
	if p.phase == "loose":
		return Vector2.from_angle(-p.cart_yaw)*pivot
	return Vector2(p.cx-p.x,p.cz-p.z).normalized()*pivot


func _cart_limit(at: Vector2, axle: Vector2) -> Vector2:
	# The cart is 1.33 m long and 0.80 m wide, including its handle.
	return limit_cart(at,axle,_constrain,wheel_radius)


static func limit_cart(at: Vector2, axle: Vector2, constrain: Callable, radius: float) -> Vector2:
	at = constrain.call(at+axle,radius)-axle
	return constrain.call(at-axle,radius)+axle


func _cart_edge(p: Dictionary, at: Vector2) -> Vector2:
	var c := Vector2(p.cx,p.cz)
	var axle := _axle(p)
	return Geometry2D.get_closest_point_to_segment(at,c-axle,c+axle)


func _roll(p: Dictionary, dt: float) -> void:
	var velocity := Vector2(p.cvx,p.cvz)
	var next := Vector2(p.cx,p.cz)+velocity*dt
	var cart := _cart_limit(next,_axle(p))
	velocity = velocity.move_toward(Vector2.ZERO,16.0*speed_factor*dt) if next.is_equal_approx(cart) else Vector2.ZERO
	p.cx = cart.x
	p.cz = cart.y
	p.cvx = velocity.x
	p.cvz = velocity.y


func _shift(p: Dictionary, wheels: bool, offset: Vector2) -> void:
	var cart := Vector2(p.cx,p.cz)
	if wheels and p.phase=="loose":
		var stop := _cart_limit(cart+offset,_axle(p))
		p.cx = stop.x
		p.cz = stop.y
		p.cvx = 0.0
		p.cvz = 0.0
		return
	var body := Vector2(p.x,p.z)
	var next := body+offset
	if fixed_store and p.phase=="wait":
		next = next.clamp(Vector2(-14.08,13.3),Vector2(-11.92,17.6))
	else:
		next = _constrain(next,body_radius)
		if p.phase=="shop":
			next = body + (_cart_limit(cart+(next-body),_axle(p))-cart)
			next = _constrain(next,body_radius)
	if p.phase!="loose":
		p.cx += next.x-body.x
		p.cz += next.y-body.y
	p.x = next.x
	p.z = next.y


func _contact(p: Dictionary, q: Dictionary, pc: bool, qc: bool, local: int) -> bool:
	var a := Vector2(p.cx,p.cz) if pc else Vector2(p.x,p.z)
	var b := Vector2(q.cx,q.cz) if qc else Vector2(q.x,q.z)
	if a.distance_squared_to(b)>4.0*(pivot+wheel_radius)*(pivot+wheel_radius): return false
	if pc and qc:
		var u := _axle(p)
		var v := _axle(q)
		var points := Geometry2D.get_closest_points_between_segments(a-u,a+u,b-v,b+v)
		a = points[0]
		b = points[1]
	elif pc:
		a = _cart_edge(p,b)
	elif qc:
		b = _cart_edge(q,a)
	var gap := (wheel_radius if pc else body_radius)+(wheel_radius if qc else body_radius)
	var d := a.distance_to(b)
	if d >= gap-0.0005: return false
	var move_p := _movable(p,pc,local)
	var move_q := _movable(q,qc,local)
	if not move_p and not move_q: return false
	var normal := (a-b)/d if d>0.0001 else Vector2.RIGHT
	# Never resolve a deep overlap by jumping across a thin railing.
	var offset := normal*minf(0.29*speed_factor,(gap-d)*(0.5 if move_p and move_q else 1.0))
	if move_p: _shift(p,pc,offset)
	if move_q: _shift(q,qc,-offset)
	return true


func _movable(p: Dictionary, wheels: bool, local: int) -> bool:
	if local>=0 and local!=p.i: return false
	if wheels and p.phase=="loose": return p.cvx!=0 or p.cvz!=0
	return not p.stun and p.phase not in ["locked","scan"]


# Only the host moves both sides of a contact. A guest predicts its own poses.
func separate(local := -1) -> void:
	for iteration in 4:
		var changed := false
		for p in g.p:
			if not active(p) or p.dash: continue
			if p.phase=="loose" and (local<0 or p.i==local):
				if _contact(p,p,false,true,local): changed=true
			for j in range(p.i+1,g.p.size()):
				var q: Dictionary = g.p[j]
				if not active(q) or q.dash: continue
				if local>=0 and p.i!=local and q.i!=local: continue
				if p.phase!="loose" and q.phase!="loose" and Vector2(p.x-q.x,p.z-q.z).length_squared()>16: continue
				if _contact(p,q,false,false,local): changed=true
				var pc: bool = p.phase not in ["wait","exit"]
				var qc: bool = q.phase not in ["wait","exit"]
				if pc and _contact(p,q,true,false,local): changed=true
				if qc and _contact(p,q,false,true,local): changed=true
				if pc and qc and _contact(p,q,true,true,local): changed=true
		if not changed: break


func stock(slot: int) -> int:
	return remaining(shelves[slot])


func remaining(shelf: Fixture) -> int:
	return shelf.capacity - g.taken[shelf.slot].size()


func _next_delivery(shelf: Fixture, first: bool) -> float:
	var capacity := supply[shelf.item]
	if capacity<=HOT_MAX: return g.t + (12.0 if first else 2.0)
	if capacity>=PLENTIFUL: return g.t + (2.0 if first else 0.6)
	return g.t + (4.0 if first else 1.2)


func _restock(_dt := 0.0) -> void:
	for slot in g.restock.size():
		if not g.restock[slot] or g.t<g.restock[slot]: continue
		var unit: int = g.taken[slot].pop_front()
		# Once the space has been refilled, the old item cannot free that space again.
		for shopper in g.p:
			for source in shopper.sources:
				if source[0]==slot and source[1]==unit: source[1]=-1
		g.restock[slot] = 0.0 if g.taken[slot].is_empty() else _next_delivery(shelves[slot],false)


func _pickup(at: Vector2, forward := Vector2.ZERO, check_stock := false) -> Dictionary:
	var best := INF
	var result := {}
	for b: Fixture in _bins.get(_cell(at), []):
		if b.item < 0:
			continue
		var hit := b.edge(at)
		if hit.z > 1.35:
			continue
		var normal := Vector2(hit.x, hit.y)
		var cost := hit.z + 0.12*normal.dot(forward)
		var empty := check_stock and remaining(b) == 0
		if empty: cost += 4
		if cost < best:
			best = cost
			var point := at - normal*hit.z
			result = {"kind":"empty" if empty else "pick", "item":b.item, "slot":b.slot, "x":point.x, "z":point.y}
	return result


func _lane_x(index: int) -> float:
	return 3.8*index - 0.5


func _lane(at: Vector2) -> int:
	if at.y < CHECKOUT_Z or at.y > CHECKOUT_Z + 1.0:
		return -1
	var i := roundi((at.x + 0.5) / 3.8)
	return i if i >= 0 and i < 6 and absf(_lane_x(i)-at.x) < 0.65 else -1


func busy(till: int) -> bool:
	return g.p.any(func(q):return not q.offline and q.phase in ["locked","scan"] and q.register==till)


func _open_lane(x: float) -> int:
	var lane := -1
	for i in 6:
		if not busy(i) and (lane<0 or absf(_lane_x(i)-x)<absf(_lane_x(lane)-x)):
			lane = i
	return lane


func nearby(p: Dictionary) -> Dictionary:
	var body := Vector2(p.x, p.z)
	if p.stun:
		return {"kind":"stun"}
	if p.phase == "loose":
		var close: bool = not p.cvx and not p.cvz and body.distance_to(_cart_edge(p,body)) <= RECOVER_DISTANCE*speed_factor
		return {"kind":"recover" if close else "loose", "x":p.cx, "z":p.cz}
	if p.phase == "wait":
		return {"kind":"take" if body.distance_to(RACK) < 0.96 else "rack", "x":RACK.x, "z":RACK.y}
	if p.phase == "locked":
		return {"kind":"scan","register":p.register}
	if p.phase != "shop":
		return {"kind":"wait"}
	var cart := Vector2(p.cx, p.cz)
	var till := _lane(cart)
	if till >= 0 and not p.bag.is_empty():
		return {"kind":"busy" if busy(till) else "dock", "register":till}
	if p.bag.size() >= CAPACITY:
		return {"kind":"full"}
	var item := _pickup(cart, cart-body, true)
	return item if item else {"kind":"none"}


func _needed(p: Dictionary, item: int) -> bool:
	return p.left[item] > 0 and p.bag.count(item) < p.left[item]


func target(p: Dictionary, preferred := -1) -> Dictionary:
	if p.phase == "wait":
		return {"x":RACK.x, "z":RACK.y}
	if p.phase == "exit":
		return {"x":OUT.x, "z":OUT.y}
	var cart := Vector2(p.cx, p.cz)
	var best := INF
	var dest := {}
	if p.bag.size() < CAPACITY and p.phase == "shop":
		for b in shelves:
			if not remaining(b) or not _needed(p, b.item):
				continue
			var hit := b.edge(cart)
			var cost := hit.z - (100.0 if b.item==preferred else 0.0)
			if cost < best:
				best = cost
				dest = {"item":b.item, "x":cart.x-hit.x*hit.z, "z":cart.y-hit.y*hit.z}
	if dest:
		return dest
	if p.bag.is_empty(): return {"empty":true}
	var till := _open_lane(p.cx)
	return {"x":_lane_x(till), "z":CHECKOUT_Z, "register":till}


func find_cooldown(p: Dictionary) -> float:
	return maxf(0.0,p.find_at+FIND_COOLDOWN-g.t)


func guide(p: Dictionary) -> Dictionary:
	if p.stun or p.phase!="shop" or p.find_item<0 or g.t>=p.find_at+FIND_TIME: return {}
	var dest := target(p,p.find_item)
	return dest if dest.has("item") else {}


func _axis(value: Variant) -> float:
	return clampf(value, -1.0, 1.0) if (value is float or value is int) and is_finite(value) else 0.0


func _press(value: Variant) -> int:
	if (value is float or value is int) and value > 0 and value <= 2147483647 and value == int(value):
		return int(value)
	return 0


func move(p: Dictionary, input: Dictionary, dt: float) -> void:
	if p.offline: return
	var direction := Vector2(_axis(input.get("x")), _axis(input.get("z"))).limit_length()
	var body := Vector2(p.x, p.z)
	if p.phase in ["shop","loose"]:
		for key in ["cd", "dash", "stun", "shield"]:
			p[key] = maxf(0.0, p[key]-dt)
		if p.phase=="loose" and (p.cvx or p.cvz):
			_roll(p,dt)
		if p.stun:
			p.lastD = maxi(p.lastD, _press(input.get("d")))
			return
	if p.phase in ["wait","exit","loose"]:
		var next: Vector2
		if fixed_store and p.phase == "wait":
			next = (body + direction * (3.0 if _cpu(p) else 5.0) * dt).clamp(Vector2(-14.08, 13.3), Vector2(-11.92, 17.6))
		else:
			next = _constrain(body + direction * 5.8 * speed_factor * dt, body_radius)
			if fixed_store: next.y = minf(next.y, OUT.y)
		p.vx = (next.x-body.x)/dt
		p.vz = (next.y-body.y)/dt
		p.x = next.x
		p.z = next.y
		if p.phase != "loose":
			p.cx = next.x
			p.cz = next.y - handle if p.phase == "wait" else next.y
		return
	if p.phase != "shop":
		return
	var cart := Vector2(p.cx, p.cz)
	var dash := _press(input.get("d"))
	if dash > p.lastD:
		p.lastD = dash
		if not p.cd:
			p.dash = 0.2
			p.dash_hit = false
			p.cd = 2.2
			if direction.length_squared() < 0.01:
				direction = (cart-body)/handle
			p.vx = direction.x*14*speed_factor
			p.vz = direction.y*14*speed_factor
	if not p.dash:
		var speed: float = (2.8+0.14*p.i if _cpu(p) else 6.0)*speed_factor
		var gain := minf(1.0, dt*22)
		p.vx = lerpf(p.vx, direction.x*speed, gain)
		p.vz = lerpf(p.vz, direction.y*speed, gain)
	var pair := push_cart(body,cart,direction,Vector2(p.vx,p.vz)*dt,dt,_constrain,handle,pivot,body_radius,wheel_radius)
	body = pair[0]
	cart = pair[1]
	p.x = snappedf(body.x, 0.001)
	p.z = snappedf(body.y, 0.001)
	p.cx = snappedf(cart.x, 0.001)
	p.cz = snappedf(cart.y, 0.001)


static func push_cart(body: Vector2, cart: Vector2, direction: Vector2, travel: Vector2, dt: float,
		constrain: Callable, reach_length := REACH, axle_length := AXLE,
		body_radius := BODY, wheel_radius := WHEEL) -> PackedVector2Array:
	# Separate body and wheel contacts, joined by a pivot with limited steering.
	var angle := (cart-body).angle()
	if direction.length_squared() >= 0.01:
		angle = rotate_toward(angle, direction.angle(), 8*dt)
	var midpoint := (body+cart)*0.5 + travel
	var forward := Vector2.from_angle(angle)
	var reach := forward * (reach_length*0.5)
	body = constrain.call(midpoint-reach, body_radius)
	cart = limit_cart(midpoint+reach,forward*axle_length,constrain,wheel_radius)
	for i in 3:
		var delta := cart - body
		var distance := delta.length()
		if distance == 0.0 or absf(distance-reach_length) < 0.001:
			break
		var correction := delta * ((distance-reach_length)*0.5/distance)
		body = constrain.call(body+correction,body_radius)
		cart = limit_cart(cart-correction,delta.normalized()*axle_length,constrain,wheel_radius)
	return PackedVector2Array([body,cart])


func _point(cell: int) -> Vector2:
	@warning_ignore("integer_division")
	return Vector2(cell % W - 75, cell / W - 55) * CELL


# Route to individual fixtures so empty displays can be skipped.
# Build once at store load so the first bot action never blocks a match.
func _build_routes() -> void:
	var free := PackedByteArray()
	free.resize(W*H)
	for k in shelves.size() + 6:
		var field := PackedInt32Array()
		field.resize(W*H)
		field.fill(BLOCKED)
		_routes.append(field)
	for i in free.size():
		var point := _point(i)
		if absf(point.x) > 28 or absf(point.y) > 21:
			continue
		var blocked := false
		for b: Fixture in _bins.get(_cell(point), []):
			if b.edge(point).z < 0.55:
				blocked = true
				break
		if blocked:
			continue
		free[i] = 1
		var a := _pickup(point)
		if a:
			_routes[a.slot][i] = 0
		var till := _lane(point)
		if till >= 0:
			_routes[shelves.size()+till][i] = 0
	var queue := PackedInt32Array()
	queue.resize(free.size())
	for field in _routes:
		var head := 0
		var tail := 0
		for i in free.size():
			if field[i] == 0:
				queue[tail] = i
				tail += 1
		while head < tail:
			var i := queue[head]
			head += 1
			for d: int in NEIGHBORS:
				var j := i + d
				if free[j] and field[j] == BLOCKED:
					field[j] = field[i] + 1
					queue[tail] = j
					tail += 1


func _bot(p: Dictionary) -> Dictionary:
	if p.timer > 0.0 or p.stun:
		return {}
	if p.phase == "loose":
		if nearby(p).kind == "recover":
			return {"e":p.lastE+1}
		return {"x":p.cx-p.x, "z":p.cz-p.z}
	if p.phase == "wait":
		if g.t < 0.35 + p.i * 0.55:
			return {}
		if nearby(p).kind == "take":
			return {"e":p.lastE+1}
		return {"x":-13.21-p.x, "z":RACK.y-p.z}
	if p.phase == "locked":
		return {"e":p.lastE+1}
	if p.phase == "exit":
		# Cross the clear aisle before turning past the packing tables.
		if absf(OUT.x-p.x) > 0.1:
			return {"x":signf(OUT.x-p.x)}
		return {"z":1}
	if p.phase != "shop":
		return {}
	var a := nearby(p)
	var goals := []
	for b in shelves:
		if _needed(p,b.item) and remaining(b):
			goals.append(b.slot)
	var checkout: bool = not p.bag.is_empty() and (p.bag.size() >= CAPACITY or (time_limit>0 and g.t > time_limit-8) or goals.is_empty())
	if checkout:
		# Split up across registers and wait if a human is already there.
		var lane: int = _open_lane(p.cx) if busy(p.i) else p.i
		goals = [shelves.size()+lane]
	elif a.kind == "pick" and a.slot in goals:
		return {"e":p.lastE+1}
	elif goals.is_empty():
		return {}
	var at := Vector2(p.cx, p.cz)
	var cell := roundi(at.x/CELL + 75) + roundi(at.y/CELL + 55)*W
	var best := INF
	var motion := Vector2.ZERO
	for k: int in goals:
		var field := _routes[k]
		var product := shelves[k].item if not checkout else PRODUCT_COUNT+int(p.i)
		var bias: float = ((product+int(p.i))%3)*1.15
		if not checkout and p.items and product==p.items[0]: bias -= 18.0
		for x in range(-2,3):
			for z in range(-2,3):
				var i := cell + x + z*W
				if i < 0 or i >= field.size() or field[i] == BLOCKED:
					continue
				var delta := _point(i)-at
				var cost := field[i] + 0.3*delta.length() + bias
				if cost < best:
					best = cost
					motion = delta
	motion = motion.normalized()
	var input := {"x":motion.x, "z":motion.y}
	if not p.cd:
		for q in g.p:
			if q.i != p.i and active(q) and q.phase == "shop" and not q.bag.is_empty() and at.distance_to(Vector2(q.cx,q.cz)) < 1.8:
				input.d = p.lastD+1
				break
	return input


func _event(p: Dictionary, kind: String, value: int) -> void:
	g.seq += 1
	g.events.append({"id":g.seq, "i":p.i, "kind":kind, "val":value, "x":p.cx, "z":p.cz, "t":snappedf(g.t,0.001)})
	if g.events.size() > 12:
		g.events.pop_front()


func _collide(p: Dictionary) -> void:
	if p.phase != "shop" or p.dash <= 0.0 or p.dash_hit:
		return
	var axle := _axle(p)
	var direction := Vector2(p.vx,p.vz).normalized()
	if direction.is_zero_approx(): direction = axle.normalized()
	var center := Vector2(p.cx,p.cz)
	var front := center+axle
	for q in g.p:
		if q.i == p.i or not active(q) or q.phase not in ["shop","loose"] or q.shield:
			continue
		# Project onto the victim's actual pivot, so side hits can reach the handle.
		var body := Vector2(q.x,q.z)
		var link := Vector2(q.cx,q.cz)-body if q.phase=="shop" else Vector2.ZERO
		var strike := Geometry2D.get_closest_point_to_segment(body,front,center-axle)
		var contact := body
		if q.phase=="shop":
			var hits := Geometry2D.get_closest_points_between_segments(front,center-axle,body,body+link+_axle(q))
			strike = hits[0]
			contact = hits[1]
		var along := (contact-body).dot(link)/maxf(link.length_squared(),0.0001)
		if strike.distance_to(contact) > wheel_radius + (wheel_radius if along >= 0.65 else body_radius):
			continue
		var detach := along >= 0.30
		var fall := along < 0.65
		if detach:
			q.cart_yaw = atan2(-link.y,link.x)
			# Deflect a head-on strike past the owner instead of through them.
			var facing := link.normalized()
			var kick := direction
			if kick.dot(facing) < -0.35:
				kick = facing.orthogonal() * (1.0 if kick.dot(facing.orthogonal())>=0 else -1.0)
			q.cvx = kick.x*KICK_SPEED*speed_factor
			q.cvz = kick.y*KICK_SPEED*speed_factor
			q.phase = "loose"
			q.find_item = -1
			q.timer = 0.55 if _cpu(q) else 0.0
		if fall:
			q.stun = STUN_TIME
		q.shield = 1.8
		q.dash = 0.0
		q.vx = 0.0
		q.vz = 0.0
		p.dash_hit = true
		_event(p, "combo" if detach and fall else ("detach" if detach else "knockdown"), q.i)
		break


func _return_unit(source: Array) -> void:
	if source[1]<0: return
	g.taken[source[0]].erase(source[1])
	if g.taken[source[0]].is_empty(): g.restock[source[0]]=0.0


func _take_unit(p: Dictionary, slot: int) -> void:
	var shelf := shelves[slot]
	var missing: Array = g.taken[slot]
	var unit := -1
	var best := INF
	var points := positions[slot]
	for i in shelf.capacity:
		if i in missing: continue
		# Prefer the nearest exposed item on the cart's side of the fixture.
		if points.is_empty():
			unit = i
			break
		var point := points[i]
		var cost := Vector2(point.x-p.cx,point.z-p.cz).length_squared() - point.y*0.8
		if cost < best:
			best = cost
			unit = i
	if unit < 0: return
	if missing.is_empty(): g.restock[slot]=_next_delivery(shelf,true)
	missing.append(unit)
	p.bag.append(shelf.item)
	p.sources.append([slot,unit])
	p.timer = 0.3 if _cpu(p) else 0.06
	_event(p, "pick", shelf.item)


func _interact(p: Dictionary) -> void:
	var a := nearby(p)
	match a.kind:
		"take":
			p.phase = "shop"
			p.vx = 0.0
			p.vz = 0.0
			p.shield = 1.2
			_event(p, "take", g.column)
			g.column = (int(g.column)+1)%3
		"recover":
			var away := Vector2(p.x-p.cx,p.z-p.cz).normalized()
			if away.is_zero_approx():
				away = Vector2(-cos(p.cart_yaw),sin(p.cart_yaw))
			var body := _constrain(Vector2(p.cx,p.cz)+away*handle,body_radius)
			p.x = body.x
			p.z = body.y
			p.phase = "shop"
			p.vx = 0.0
			p.vz = 0.0
			_event(p, "recover", p.i)
		"pick":
			_take_unit(p,a.slot)


func _lock(p: Dictionary, lane: int) -> void:
	p.phase = "locked"
	p.register = lane
	p.vx = 0.0
	p.vz = 0.0
	p.dash = 0.0
	p.find_item = -1
	p.timer = 0.45 if _cpu(p) else 0.0


# Item flight before the scan follows the current basket. After the scan the
# host's event determines whether to animate bagging or a return.
func checkout_item(p: Dictionary) -> Dictionary:
	if p.phase != "scan":
		return {}
	var x := _lane_x(p.register) + 1.35
	var z := CHECKOUT_Z
	if not p.bag.is_empty() and p.timer <= FLIGHT:
		var u: float = 1.0 - p.timer / FLIGHT
		return {"kind":"scan", "item":p.bag[0], "x":lerpf(p.cx,x,u), "z":lerpf(p.cz,z,u),
			"y":0.9 + 0.45*u + 0.46*sin(PI*u), "scale":0.55 + 0.45*u}
	for i in range(g.events.size()-1,-1,-1):
		var ev: Dictionary = g.events[i]
		if ev.i != p.i or not ev.kind in ["scan","return"]:
			continue
		var t := clampf((g.t-ev.t)/(SCAN_INTERVAL-FLIGHT), 0.0, 1.0)
		if t >= 1.0:
			break
		var ok: bool = ev.kind == "scan"
		return {"kind":"accepted" if ok else "returned", "item":ev.val,
			"x":x+(0.0 if ok else 1.65*t), "z":z+(1.15 if ok else -1.35)*t,
			"y":1.35 + 0.33*sin(PI*t) + (-0.25 if ok else 0.7)*t, "scale":1.0-t*t}
	return {}


func _finish(p: Dictionary) -> void:
	# Unscanned goods never count, including any extras after the final target.
	for source in p.sources:
		_return_unit(source)
	p.bag.clear()
	p.sources.clear()
	p.phase = "done"
	p.finished_at = g.t
	p.register = -1
	p.find_item = -1
	for key in ["timer","dash","stun","shield","vx","vz","cvx","cvz"]:
		p[key] = 0.0


func _scan(p: Dictionary, dt: float) -> void:
	var x := _lane_x(p.register)
	var a := dt/maxf(dt,p.timer-FLIGHT+dt)
	p.vx = (x-p.x)*a/dt
	p.vz = (CHECKOUT_Z-REACH-p.z)*a/dt
	p.x += p.vx*dt
	p.z += p.vz*dt
	p.cx = lerpf(p.cx,x,a)
	p.cz = lerpf(p.cz,CHECKOUT_Z,a)
	if p.timer > 0:
		return
	if p.bag.is_empty():
		p.phase = "exit"
		p.x = x
		p.z = 16.45
		p.cx = p.x
		p.cz = p.z
		p.vx = 0.0
		p.vz = 0.0
		return
	_scan_unit(p,SCAN_INTERVAL)


func _list_done(p: Dictionary) -> void:
	if not marathon:
		_finish(p)
		return
	var hot: int = contested.pick_random()
	var zones := range(MAP.BY_ZONE.size())
	zones.erase(MAP.zone_of(hot))
	zones.shuffle()
	var count := maxi(1,g.p.filter(participating).size())
	_new_list(p,hot,clampi(floori(float(supply[hot])/count)+2,5,7),zones)
	p.lists = p.get("lists",0)+1
	p.find_item = -1
	p.timer = SCAN_INTERVAL
	for source in p.sources: _return_unit(source)
	p.bag.clear()
	p.sources.clear()


func _at_exit(p: Dictionary) -> bool:
	return p.z >= OUT.y and absf(p.x-OUT.x) <= 1.1


func _list_bonus(p: Dictionary) -> void:
	p.score += 500
	_event(p, "complete", 500)


func _scan_unit(p: Dictionary, interval: float) -> void:
	var item: int = p.bag.pop_front()
	var source: Array = p.sources.pop_front()
	if p.left[item] > 0:
		p.left[item] -= 1
		p.score += 100
		_event(p, "scan", item)
		if p.left.max() == 0:
			_list_bonus(p)
			_list_done(p)
			return
	else:
		_return_unit(source)
		_event(p, "return", item)
	p.timer = interval


func can_concede(p: Dictionary) -> bool:
	return not marathon and active(p) and g.p.filter(func(q):return q.phase=="done" and q.finished_at>0 and not q.get("conceded",false)).size()==3


func concede(p: Dictionary) -> void:
	if not can_concede(p): return
	p.conceded = true
	_finish(p)
	p.finished_at = 0.0


func _advance_clock(dt: float) -> float:
	dt = minf(dt,1.0/30.0)
	if time_limit>0.0:
		dt = minf(dt,time_limit-g.t)
	g.t += dt
	if time_limit>0.0 and g.t>time_limit-1e-8:
		g.t = time_limit
	return dt


func step(inputs: Dictionary, dt: float) -> void:
	if over() or not is_finite(dt) or dt <= 0:
		return
	dt = _advance_clock(dt)
	_restock(dt)
	while g.events and g.events[0].t < g.t-1.0:
		g.events.pop_front()
	for p in g.p:
		if not active(p):
			continue
		p.timer = maxf(0.0,p.timer-dt)
		var input: Dictionary = _bot(p) if _cpu(p) else inputs.get(p.id, {})
		if p.phase != "shop":
			p.lastD = maxi(p.lastD, _press(input.get("d")))
		var action := _press(input.get("e"))
		var find := _press(input.get("f"))
		if find > p.lastF:
			p.lastF = find
			if p.phase=="shop" and not p.stun and not find_cooldown(p) and p.items:
				var dest := target(p,p.items[0])
				if dest.has("item"):
					p.find_item = dest.item
					p.find_at = g.t
		if p.phase=="locked":
			if action>p.lastE:
				p.phase = "scan"
				p.timer = 0.84
				p.total = p.bag.size()
				p.lastE = action
			continue
		if p.phase == "scan":
			_scan(p,dt)
			p.lastE = maxi(p.lastE,action)
			continue
		move(p,input,dt)
		if p.phase == "exit":
			p.lastE = maxi(p.lastE,action)
			if _at_exit(p):
				if p.left.max()==0:
					_finish(p)
					continue
				_start(p)
				if _cpu(p):
					p.timer = 0.75
			continue
		if p.stun:
			p.lastE = maxi(p.lastE,action)
			continue
		_collide(p)
		if p.phase=="shop" and not p.bag.is_empty():
			var lane := _lane(Vector2(p.cx,p.cz))
			if lane>=0 and not busy(lane):
				_lock(p,lane)
				p.lastE = maxi(p.lastE,action)
				continue
		if action > p.lastE:
			p.lastE = action
			if not p.timer:
				_interact(p)
	separate()
