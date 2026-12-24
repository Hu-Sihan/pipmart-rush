extends RefCounted

const Item = preload("res://maps/sample_items.gd")
const Rules = preload("res://maps/map_rules.gd")
const Motion = preload("res://maps/map_motion.gd")
const CN = Rules.Goods.CN
var stations := []
var baskets := []
var drops := []
var shots := []
var hazards := []
var order: Dictionary
var floor_cells: Dictionary
var serial := 0


func setup(store, data: Dictionary) -> void:
	order = data.get("shopping_rules",{}).duplicate(true)
	for key in ["共同必选","可选加分"]:
		if not order.get(key) is Dictionary:order[key] = {}
		for name in order[key].keys():
			if name not in CN or not _numeric(order[key][name]):order[key].erase(name)
	if not order.get("个人候选") is Array:order["个人候选"] = []
	for key in ["个人种数","每种件数","可选分值","试吃刷新秒"]:
		if not _numeric(order.get(key)):order.erase(key)
	floor_cells = data.floor
	for i in data.items.size():
		var obj: Dictionary = data.items[i]
		if obj.get("model") not in ["d_baskets","tasting"]: continue
		var node := store.get_node("Modules").get_child(i) as Node3D
		var info := {"node":node,"half":Rules.Free.size(obj)*Rules.CELL*0.5,"item":-1,"next":0.0}
		if obj.model=="tasting": stations.append(info)
		else: baskets.append(info)


static func _numeric(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)


func reset() -> void:
	drops.clear()
	shots.clear()
	hazards.clear()
	var pool := range(Item.NAMES.size())
	pool.shuffle()
	for i in stations.size():
		stations[i].item = pool[i%pool.size()]
		stations[i].next = 0.0


func deal(r) -> bool:
	if order.is_empty(): return false
	var stock := {}
	for cell in r.nav.viable:
		var stop: Dictionary = r._stops.get(cell,{})
		if stop.get("kind")!="shelf": continue
		var section: Dictionary = r.sections[stop.index]
		if section.zone.config.total<0: stock[section.item] = true
	var must := {}
	var bonus := {}
	for name in order.get("共同必选",{}):
		var id := CN.find(name)
		if stock.has(id) and must.size()<6:
			must[id] = clampi(int(order["共同必选"][name]),1,10)
	for name in order.get("可选加分",{}):
		var id := CN.find(name)
		if id in r._supply and not must.has(id) and bonus.size()<mini(2,6-must.size()):
			bonus[id] = clampi(int(order["可选加分"][name]),1,5)
	var pool := []
	for name in order.get("个人候选",[]):
		var id := CN.find(name)
		if id in stock and not id in must and not id in bonus and not id in pool: pool.append(id)
	var amount := clampi(int(order.get("个人种数",2)),0,mini(pool.size(),6-must.size()-bonus.size()))
	if must.is_empty() and amount==0: return false
	pool.shuffle()
	for p in r.g.p:
		var needs := must.duplicate()
		for j in amount:
			needs[pool[(int(p.i)*amount+j)%pool.size()]] = clampi(int(order.get("每种件数",2)),1,10)
		p.items = needs.keys()
		p.goals = needs.values()
		r._refill(p)
		p.extra = bonus.duplicate()
		p.items.append_array(bonus.keys())
		p.goals.append_array(bonus.values())
		p.bonus_points = clampi(int(order.get("可选分值",250)),1,999)
	return true


func start(p: Dictionary) -> void:
	p.merge({"extra":{},"bonus_points":250,"tool":-1,"ammo":0,"sweet":0.0,"focus_item":-1,"cheese":0.0,"face":Vector2.UP})
	p.basket = false
	p.pace = 1.0
	p.sprint = 0.0
	p.chill = 0.0


static func capacity(p: Dictionary) -> int:
	return 5 if p.get("basket",false) else Motion.Race.CAPACITY


static func near(at: Vector2, station: Dictionary) -> bool:
	if station.has("at"):return at.distance_to(station.at)<=station.radius
	var node: Node3D = station.node
	var local := node.transform.affine_inverse()*Motion._world(at)
	var gap := Motion._xz(local).abs()*node.scale.x-Vector2(station.half)
	return gap.max(Vector2.ZERO).length()<=0.5


func action(p: Dictionary, bots: bool) -> Dictionary:
	var at := Vector2(p.x,p.z)
	if p.phase=="wait":
		for stack in baskets:
			if near(at,stack): return {"kind":"basket"}
	if p.phase not in ["wait","shop","loose"]: return {}
	if p.tool<0:
		for s in stations:
			if s.item>=0 and near(at,s): return {"kind":"sample","station":s}
	if p.phase=="shop" and p.bag.size()<capacity(p):
		for obj in drops:
			if at.distance_to(obj.pos)<0.69 and (not bots or p.left[obj.item]>p.bag.count(obj.item) or p.extra.get(obj.item,0)>p.bag.count(obj.item)):
				return {"kind":"drop","object":obj,"item":obj.item}
	return {}


func collect(r,p: Dictionary, a: Dictionary) -> void:
	match a.kind:
		"basket":
			p.basket = true
			p.phase = "shop"
			p.cx = p.x
			p.cz = p.z
			p.shield = 0.65
		"sample":
			p.tool = a.station.item
			p.ammo = 3 if p.tool==Item.GUN else 1
			a.station.item = -1
			a.station.next = r.g.t + clampf(float(order.get("试吃刷新秒",12.0)),2.0,90.0)
		"drop":
			var drop: Dictionary = a.object
			drops.erase(drop)
			p.bag.append(drop.item)
			p.sources.append([drop.source[0],drop.source[1],Motion._world(drop.pos)+Vector3.UP*0.12])
			p.timer = 0.1
			p.last_pick = r.g.t
			if p.focus_item==drop.item:p.focus_item = -1
			r._event(p,"pick",drop.item)


func _id() -> int:
	serial += 1
	return serial


func hazard(kind: String, pos: Vector2, t: float, owner := -1) -> void:
	hazards.append({"id":_id(),"kind":kind,"pos":pos,"until":t+9.0,"from":t,"owner":owner,"hit":{}})


func launch(p: Dictionary, direction: Vector2, distance: float, gun := false, spill := false) -> void:
	var i := -1
	var src := []
	if not gun:
		if not p.bag: return
		var k: int = randi_range(0,p.bag.size()-1) if spill else p.bag.size()-1
		i = p.bag.pop_at(k)
		src = p.sources.pop_at(k)
	var pos := Vector2(p.x,p.z) if not spill else Vector2(p.cx,p.cz)
	shots.append({"id":_id(),"pos":pos,"owner":p.i,"item":i,"source":src,"direction":direction.normalized(),"left":distance,"range":distance,"spill":spill})


func knock(r, q: Dictionary, dir: Vector2) -> void:
	if q.shield or q.phase not in ["shop","wait","loose"]:return
	q.stun = 1.1
	q.shield = 1.6
	q.dash = 0.0
	q.vx = 0.0
	q.vz = 0.0
	if q.phase=="shop": spill(r,q,dir)


func spill(r,q: Dictionary, dir: Vector2) -> void:
	if q.basket:q.stun = maxf(q.stun,0.6)
	if q.basket and q.phase=="shop":
		q.phase = "loose"
		q.cart_yaw = -dir.angle()
		q.cvx = dir.x*4.6
		q.cvz = dir.y*4.6
		q.sprint = 0.0
	var n := mini(3,ceili(q.bag.size()*0.35))
	if q.phase=="loose" and q.bag:
		n = 0
		for i in q.bag.size():
			if randf()<0.75: n += 1
		n = maxi(1,n)
	scatter(q,dir,n)
	if not r.fixed_store:r.nav._plans.erase(q.i)


func scatter(p: Dictionary, dir: Vector2, count: int) -> void:
	for i in mini(count,p.bag.size()):
		launch(p,dir.rotated(randf_range(-1.25,1.25)),randf_range(0.7,1.55),false,true)


func _land(r, shot: Dictionary) -> void:
	if shot.item<0: return
	shot.until = r.g.t + 28.0
	drops.append(shot)
	if randf()<0.48:
		if shot.item==14: hazard("puddle",shot.pos,r.g.t)
		if shot.item in [12,13]: hazard("snow_pile",shot.pos,r.g.t)


func _fly(r,shot: Dictionary,dt: float) -> bool:
	var speed := 4.2 if shot.spill else (12.0 if shot.item<0 else 8.8)
	var remaining := minf(dt*speed,shot.left)
	while remaining>0.0:
		var step := minf(remaining,0.11)
		var pos: Vector2 = shot.pos+shot.direction*step
		if (not r.fixed_store and not floor_cells.has(Motion._cell(pos))) or pos.distance_to(r._constrain(pos,0.10))>0.002: return true
		shot.pos = pos
		shot.left -= step
		remaining -= step
		if shot.spill:continue
		for q in r.g.p:
			if q.i==shot.owner or not r.active(q) or q.get("outdoors",false) or q.phase not in ["wait","shop","loose"]:continue
			if pos.distance_to(Vector2(q.x,q.z))<0.36:
				knock(r,q,shot.direction)
				shot.item = -1
				return true
	return shot.left<0.0001


func tick(r, dt: float) -> void:
	for s in stations:
		if s.item<0 and r.g.t>=s.next:s.item = randi_range(0,Item.NAMES.size()-1)
	for shot in shots.duplicate():
		if _fly(r,shot,dt):
			shots.erase(shot)
			_land(r,shot)
	for obj in drops.duplicate():
		if r.g.t>=obj.until:
			r._return_unit(obj.source)
			drops.erase(obj)
			continue
		if r.fixed_store:continue
		var flow: Vector2 = r.belt_velocity(obj.pos)
		if flow.is_zero_approx(): continue
		var next: Vector2 = r.store._limit(obj.pos+flow*dt,0.10)
		if floor_cells.has(Motion._cell(next)) and r.store._allowed(obj.pos,next):
			obj.pos = next
	for h in hazards.duplicate():
		if r.g.t>=h.until:
			hazards.erase(h)
			continue
		for q in r.g.p:
			if not r.active(q) or q.phase not in ["wait","shop","loose"] or q.get("outdoors",false): continue
			if q.i==h.owner and r.g.t<h.from+0.7:continue
			var size := 0.38 if h.kind=="banana_peel" else 0.64
			if Vector2(q.x,q.z).distance_to(h.pos)>size:
				h.hit.erase(q.i)
				continue
			if h.kind=="snow_pile":
				q.chill = r.g.t+2.1
			elif not h.hit.has(q.i):
				h.hit[q.i] = true
				q.wet = r.g.t+0.85
				q.push = q.face*3.6
				q.stun = 0.5
				if h.kind=="banana_peel":h.until = r.g.t


func swap_lane(r, p: Dictionary) -> bool:
	if p.phase!="shop" or p.bag.is_empty():return false
	var best := 1.8
	var other := {}
	for q in r.g.p:
		if q.phase not in ["locked","docking","scan"] or q.bag.is_empty(): continue
		var gap := Vector2(q.cx,q.cz).distance_to(Vector2(p.cx,p.cz))
		if gap<best:
			other = q
			best = gap
	if not other:return false
	var lane: int = other.register
	var till = null if r.fixed_store else r.tills[lane]
	if till and till.owner_id!=other.i:return false
	# 已扫码的物品留在原顾客的购物袋里，只交换站位和收银台占用权。
	for key in ["x","z","cx","cz"]:
		var tmp: float = p[key]
		p[key] = other[key]
		other[key] = tmp
	if till:
		till.release(other.i)
		var dock: Vector3 = till.dock_position()
		var local: Vector3 = till.transform.affine_inverse()*dock
		if not till.try_lock(p.i,local,p.bag.size()):
			till.try_lock(other.i,local,other.bag.size())
			for key in ["x","z","cx","cz"]:
				var tmp: float = p[key]
				p[key] = other[key]
				other[key] = tmp
			return false
	other.phase = "shop"
	other.register = -1
	other.timer = 0.4
	other.shield = 1.0
	p.phase = "docking" if till else "locked"
	p.register = lane
	p.timer = 0.0
	p.vx = 0.0
	p.vz = 0.0
	p.dash = 0.0
	if not r.fixed_store:r.nav._plans.clear()
	return true


func use(r, p: Dictionary) -> bool:
	if p.stun or p.phase not in ["wait","shop","loose"] or p.get("outdoors",false) or p.tool<0:return false
	match p.tool:
		Item.POP:
			p.sweet = r.g.t+6.0
			p.shield = maxf(p.shield,6.0)
		Item.GLASS:
			if p.phase!="shop" or p.focus_item>=0:return false
			var chosen: int = p.items.find_custom(func(id):return p.left[id]>p.bag.count(id))
			if chosen<0:return false
			p.focus_item = p.items[chosen]
		Item.CHEESE:p.cheese = r.g.t+5.0
		Item.PEEL:hazard("banana_peel",Vector2(p.x,p.z),r.g.t,p.i)
		Item.GUN:launch(p,p.face,6.0,true)
		Item.MAGNET:
			var pulled := 0
			for q in r.g.p:
				if q==p or not r.active(q) or q.shield or q.phase not in ["wait","shop","loose"] or q.get("outdoors",false):continue
				var offset := Vector2(p.x-q.x,p.z-q.z)
				if offset.length()>3.6:continue
				q.pull_to = Vector2(p.x,p.z)-p.face*(0.72+0.58*pulled)
				q.pull_until = r.g.t+0.46
				pulled += 1
			if not pulled:return false
		Item.PASS:
			if not swap_lane(r,p):return false
		Item.COUPON:p.score += 100
	p.ammo -= 1
	if p.ammo<=0:p.tool = -1
	return true


static func _market_int(value: Variant, lo: int, hi: int) -> bool:
	return value is int and value>=lo and value<=hi


static func _market_time(value: Variant) -> bool:
	return _numeric(value) and value>=0.0 and value<1.0e9


func _valid_prop(race, obj: Variant, group: String, last_id: int) -> bool:
	if not obj is Dictionary or not _market_int(obj.get("id"),1,last_id):return false
	if not obj.get("pos") is Vector2 or not obj.pos.is_finite() or obj.pos.length()>1.0e5:return false
	if not _market_int(obj.get("owner"),-1,3):return false
	if group!="shots" and not _market_time(obj.get("until")):return false
	if group=="hazards":
		if not obj.get("kind") in ["banana_peel","puddle","snow_pile"]:return false
		if not _market_time(obj.get("from")) or not obj.get("hit") is Dictionary:return false
		for id in obj.hit:
			if not _market_int(id,0,3) or obj.hit[id]!=true:return false
		return true
	if obj.has("kind") or not _market_int(obj.get("item"),-1 if group=="shots" else 0,CN.size()-1):return false
	if group=="shots":
		if obj.has("until") or not obj.get("spill") is bool or not obj.get("direction") is Vector2:return false
		if not obj.direction.is_finite() or obj.direction.length_squared()>1.01:return false
		if not _market_time(obj.get("left")) or not _market_time(obj.get("range")) or obj.range<=0 or obj.left>obj.range or obj.range>10:return false
	if obj.item<0:return true
	var src: Variant = obj.get("source")
	if not src is Array or src.size() not in [2,3]:return false
	if src.size()==3 and (not src[2] is Vector3 or not src[2].is_finite()):return false
	if race.fixed_store:
		if not _market_int(src[0],0,Motion.Race.shelves.size()-1):return false
		var shelf := Motion.Race.shelves[src[0]]
		return shelf.item==obj.item and _market_int(src[1],-1,shelf.capacity-1)
	if src.size()!=3 or not _market_int(src[0],0,race.sections.size()-1):return false
	var slot: Dictionary = race.sections[src[0]]
	return slot.item==obj.item and _market_int(src[1],0,slot.zone.config.capacity-1)


func snapshot() -> Dictionary:
	return {"tables":stations.map(func(s):return [s.item,s.next]),"serial":serial,
		"shots":shots.duplicate(true),"drops":drops.duplicate(true),"hazards":hazards.duplicate(true)}


func validate_snapshot(race, state: Dictionary) -> bool:
	if not state.get("tables") is Array or state.tables.size()!=stations.size():return false
	for table in state.tables:
		if not table is Array or table.size()!=2 or not _market_time(table[1]):return false
		if not _market_int(table[0],-1,Item.NAMES.size()-1):return false
	if not _market_int(state.get("serial"),0,2147483647):return false
	var ids := {}
	for key in ["shots","drops","hazards"]:
		if not state.get(key) is Array or state[key].size()>512:return false
		for obj in state[key]:
			if not _valid_prop(race,obj,key,state.serial) or ids.has(obj.id):return false
			ids[obj.id] = true
	return true


func restore_snapshot(state: Dictionary) -> void:
	for i in stations.size():
		stations[i].item = state.tables[i][0]
		stations[i].next = state.tables[i][1]
	serial = state.serial
	shots = state.shots.duplicate(true)
	drops = state.drops.duplicate(true)
	hazards = state.hazards.duplicate(true)


func command(r, p: Dictionary, key: String) -> bool:
	if not r.active(p) or p.stun or p.get("outdoors",false):return false
	if key=="use":return use(r,p)
	if key=="throw" and p.phase=="shop" and p.bag and p.timer<=0:
		launch(p,p.face,4.8)
		p.timer = 0.25
		return true
	return false


func bot_action(r, p: Dictionary, a: Dictionary) -> bool:
	if not p.timer and not p.stun:
		if a.kind in ["sample","basket","drop"] or (a.kind=="pick" and p.extra.get(a.item,0)>p.bag.count(a.item)):
			return true
		if p.tool>=0 and p.phase=="shop":
			var use_now: bool = p.tool not in [Item.GUN,Item.PEEL,Item.MAGNET,Item.GLASS]
			for q in r.g.p:
				if q.i==p.i or not r.active(q) or q.phase!="shop": continue
				var diff := Vector2(q.x-p.x,q.z-p.z)
				if diff.length()<2.2 and (p.tool!=Item.GUN or diff.normalized().dot(p.face)>0.93):
					use_now = true
			if use_now and use(r,p):p.timer = 0.22
	return false
