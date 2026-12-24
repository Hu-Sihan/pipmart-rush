extends "res://maps/map_race.gd"

# 地编与正式地图共用到车交付、道具和机关，同步时仅传递可变状态。
const Market = preload("res://maps/market_actions.gd")
const Item = Market.Item
var market := Market.new()
var side_doors := []


func _init(shop, data: Dictionary) -> void:
	super(shop,data)
	market.setup(shop,data)
	for gadget in gadgets:
		if gadget.kind.begins_with("fire"):gadget.burned.connect(_burn)
	if delivery:
		var i := 0
		for gate in data.mounts:
			if not gate.kind in Rules.DOORS:continue
			var door: Dictionary = delivery.gates[i]
			if gate.kind=="exit" and gate.get("side_exit",false):
				door.side = true
				side_doors.append(door)
				_stops[door.cell].side = true
			i += 1


func reset(n: int, bots: bool) -> void:
	market.reset()
	super.reset(n,bots)


func _start(p: Dictionary) -> void:
	super._start(p)
	market.start(p)
	p.last_pick = g.t
	p.explored = {}


func deal() -> void:
	if not market.deal(self):super.deal()


func _burn(p: Dictionary) -> void:
	# 手提篮移动时暂用步行状态；脱手的容器不在角色身上。
	if p.phase=="shop" or (p.phase=="wait" and p.basket):
		market.scatter(p,p.push.normalized(),2)


func guide(p: Dictionary) -> Dictionary:
	if p.stun or p.phase!="shop" or p.focus_item<0:return {}
	var dest := nav.find(p,self,p.focus_item)
	return dest if dest.get("item")==p.focus_item else {}


func nearby(p: Dictionary) -> Dictionary:
	if not p.stun and not p.get("outdoors",false):
		if p.phase=="loose":
			var lost := super.nearby(p)
			if lost.kind=="recover": return lost
		var a := market.action(p,_cpu(p))
		if a: return a
		if p.phase=="shop" and p.bag.size()>=Market.capacity(p):return {"kind":"full"}
	return super.nearby(p)


func _interact(p: Dictionary) -> void:
	var a := nearby(p)
	if a.kind in ["basket","sample","drop"]:
		market.collect(self,p,a)
		return
	if a.kind=="recover" and p.basket:
		p.phase = "shop"
		p.cx = p.x
		p.cz = p.z
		_event(p,"recover",p.i)
		return
	super._interact(p)


func _take_unit(p: Dictionary, slot: int) -> void:
	if p.bag.size()>=Market.capacity(p):return
	var amount: int = p.bag.size()
	super._take_unit(p,slot)
	if p.bag.size()==amount:return
	p.last_pick = g.t
	if sections[slot].item==p.focus_item:p.focus_item = -1


func _restock(dt := 0.0) -> void:
	super._restock(dt)
	market.tick(self,dt)


func _collide(p: Dictionary) -> void:
	if p.basket or p.dash<=0 or p.dash_hit:return
	super._collide(p)
	if p.dash_hit:
		var ev: Dictionary = g.events.back()
		var q: Dictionary = g.p[ev.val]
		market.spill(self,q,Vector2(p.vx,p.vz).normalized())


func _scan_unit(p: Dictionary, interval: float) -> void:
	var id: int = p.bag[0]
	if p.extra.get(id,0)<=0:
		super._scan_unit(p,interval)
		return
	p.bag.pop_front()
	var src: Array = p.sources.pop_front()
	p.extra[id] -= 1
	p.score += p.bonus_points
	if delivery:
		if p.cargo.is_empty() or p.cargo.back().size()>=store.items_per_bag:p.cargo.append([])
		p.cargo.back().append([id,src,p.bonus_points])
	_event(p,"bonus",id)
	p.timer = interval


func _list_done(p: Dictionary) -> void:
	# 最后一件必选品之后仍可能有应得分的可选品。
	p.timer = tills[p.register].seconds_per_item


func _bot(p: Dictionary) -> Dictionary:
	if p.get("outdoors",false) or p.phase not in ["wait","shop","loose"]:return super._bot(p)
	var a := nearby(p)
	if market.bot_action(self,p,a):return {"e":p.lastE+1}
	return nav.bot(p,self,a)


func move(p: Dictionary, input: Dictionary, dt: float) -> void:
	if p.phase=="exit" and p.left.max()>0 and not p.get("outdoors",false):
		for door in side_doors:
			var at := Vector2(p.x,p.z)-Vector2(door.center)
			if absf(at.cross(door.inward))<door.half+0.08 and at.dot(door.inward)<0.32:
				var vec := Vector2(_axis(input.get("x")),_axis(input.get("z")))
				vec -= Vector2(door.inward)*minf(0.0,vec.dot(door.inward))
				input = input.merged({"x":vec.x,"z":vec.y},true)
	var heading := Vector2(_axis(input.get("x")),_axis(input.get("z")))
	if not heading.is_zero_approx() and not p.stun:p.face = heading.normalized()
	if p.sweet>g.t:p.shield = maxf(p.shield,p.sweet-g.t)
	if p.get("pull_until",0.0)>g.t and not p.stun:
		var delta := Vector2(p.pull_to)-Vector2(p.x,p.z)
		_shift(p,false,delta.limit_length(9.6*dt))
	var carried: bool = p.basket and p.phase=="shop"
	if carried:
		var dash := _press(input.get("d"))
		if dash>p.lastD and not p.cd and not p.stun:
			p.sprint = g.t+3.0
			p.cd = 8.0
		p.lastD = maxi(p.lastD,dash)
		for key in ["shield","cd"]:p[key] = maxf(0,p[key]-dt)
		p.phase = "wait"
	var pace := speed_factor
	speed_factor *= (1.42 if p.sprint>g.t else 1.0)*(1.32 if p.cheese>g.t else 1.0)*(0.48 if p.chill>g.t else 1.0)
	super.move(p,input,dt)
	speed_factor = pace
	if carried:
		p.phase = "shop"
		var hand := _constrain(Vector2(p.x,p.z)+p.face*0.23,0.16)
		p.cx = hand.x
		p.cz = hand.y


func _axle(p: Dictionary) -> Vector2:
	return Vector2.from_angle(-p.cart_yaw)*0.01 if p.get("basket",false) else super._axle(p)


func _contact(p: Dictionary, q: Dictionary, pc: bool, qc: bool, local: int) -> bool:
	if (pc and p.basket and p.phase=="shop") or (qc and q.basket and q.phase=="shop"):return false
	return super._contact(p,q,pc,qc,local)


func command(p: Dictionary, key: String) -> bool:
	return market.command(self,p,key)


# 地编的终局取决于必选品和撤离进度。所有持续效果使用同一个正向模拟时钟。
func step(inputs: Dictionary, dt: float) -> void:
	if over() or dt<=0 or not is_finite(dt):return
	dt = _advance_clock(dt)
	_restock(dt)
	while g.events and g.events.front().t<g.t-1.0:g.events.pop_front()
	for p in g.p:
		if not active(p):continue
		p.timer = maxf(0.0,p.timer-dt)
		var input: Dictionary = _bot(p) if _cpu(p) else inputs.get(p.id,{})
		var action := _press(input.get("e"))
		var pressed: bool = action>p.lastE
		if p.phase!="shop":p.lastD = maxi(p.lastD,_press(input.get("d")))
		match p.phase:
			"locked":
				if pressed:
					p.phase = "scan"
					p.timer = 0.84
					p.total = p.bag.size()
			"scan":_scan(p,dt)
			"exit":
				move(p,input,dt)
				if _at_exit(p):
					if p.left.max()==0:_finish(p)
					else:_start(p)
			"docking":_approach(p,dt)
			_:
				move(p,input,dt)
				if not p.stun:
					_collide(p)
					if p.phase=="shop" and p.bag:
						var lane := _lane(Vector2(p.cx,p.cz))
						if lane>=0 and not busy(lane):_lock(p,lane)
					if pressed and not p.timer and p.phase!="docking":_interact(p)
		p.lastE = maxi(p.lastE,action)
	separate()


# 房主只发送会改变的数值，货架配置、模型和节点引用均来自本地图。
func market_state() -> Dictionary:
	var state := market.snapshot()
	state.merge({
		"stock":sections.map(func(s):return [s.zone.remaining,s.zone.reserve,s.zone.wait]),
		"carts":stacks.map(func(s):return [s.available,s._elapsed]),
		"tills":tills.map(func(t):return [t.owner_id,t.remaining]),
		"fired":gadgets.map(func(a):return a.fired),
	})
	return state


func validate_market(state: Dictionary) -> bool:
	var counts := {"stock":sections.size(),"carts":stacks.size(),"tills":tills.size(),"fired":gadgets.size()}
	for key in counts:
		if not state.get(key) is Array or state[key].size()!=counts[key]:return false
		if key=="fired":continue
		for row in state[key]:
			if not row is Array or row.size()!=(3 if key=="stock" else 2) or not Market._market_time(row.back()):return false
	for i in sections.size():
		var stock: Array = state.stock[i]
		var cfg: Dictionary = sections[i].zone.config
		if not Market._market_int(stock[0],0,cfg.capacity):return false
		if cfg.total<0:
			if not Market._market_int(stock[1],-1,-1):return false
		elif not Market._market_int(stock[1],0,cfg.total-stock[0]):return false
	for i in stacks.size():
		if not Market._market_int(state.carts[i][0],0,stacks[i].capacity):return false
	for lane in state.tills:
		if not Market._market_int(lane[0],-1,3):return false
	for time in state.fired:
		if not Market._numeric(time):return false
	return market.validate_snapshot(self,state)


func apply_market(state: Dictionary) -> void:
	for i in sections.size():
		var zone: Dictionary = sections[i].zone
		var stock: Array = state.stock[i]
		zone.remaining = stock[0]
		zone.reserve = stock[1]
		zone.wait = stock[2]
		if zone.display:zone.display.visible_instance_count = zone.remaining
	for i in stacks.size():
		var stack := stacks[i]
		stack._elapsed = state.carts[i][1]
		if stack.available!=state.carts[i][0]:
			stack.available = state.carts[i][0]
			stack._sync()
			stack.stock_changed.emit()
	for i in tills.size():
		var lane := tills[i]
		if lane.owner_id!=state.tills[i][0]:
			lane.owner_id = state.tills[i][0]
			lane.get_node("Gate/Barrier").set_deferred("disabled",lane.owner_id<0)
		lane.remaining = state.tills[i][1]
	market.restore_snapshot(state)
	for i in gadgets.size():
		gadgets[i].fired = state.fired[i]
		gadgets[i].advance(g.t)
	if delivery:
		delivery.traffic.tick(g.t)
		for p in g.p:
			if p.ride>0.7 and store.car_hits.erase(p.i):
				delivery.cars[p.i].node.get_node("Body").collision_layer = 0
