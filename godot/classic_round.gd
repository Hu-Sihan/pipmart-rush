extends "res://race.gd"

const Market = preload("res://maps/market_actions.gd")
const Item = Market.Item
const BASKET := Vector2(-12.04,13.85)
var market := Market.new()


func _init() -> void:
	# 复用原店入口和现成的烘焙、果园、冷柜陈列，取用点与原碰撞体同坐标。
	market.baskets.append({"at":BASKET,"radius":0.8})
	for at in [Vector2(-9.803,-14.696),Vector2(-23.5982,2.4399),Vector2(13.654,4.4),Vector2(13.67,-10.275)]:
		market.stations.append({"at":at,"radius":2.0,"item":-1,"next":0.0})
	marathon = true
	time_limit = 240.0
	super(true)


func reset(n: int, bots: bool) -> void:
	market.reset()
	super.reset(n,bots)


func _start(p: Dictionary) -> void:
	super._start(p)
	market.start(p)
	p.wet = 0.0
	p.push = Vector2.ZERO


func market_state() -> Dictionary:
	return market.snapshot()


func validate_market(state: Dictionary) -> bool:
	return market.validate_snapshot(self,state)


func apply_market(state: Dictionary) -> void:
	market.restore_snapshot(state)


func command(p: Dictionary, key: String) -> bool:
	return market.command(self,p,key)


func _restock(dt := 0.0) -> void:
	# 原店按货架单件编号回补，落地商品也要断开已补货的来源。
	for obj in market.shots+market.drops:
		if obj.item<0:continue
		var source: Array = obj.source
		var slot: int = source[0]
		if g.restock[slot] and g.t>=g.restock[slot] and g.taken[slot].front()==source[1]:
			source[1] = -1
	super._restock(dt)
	market.tick(self,dt)


func nearby(p: Dictionary) -> Dictionary:
	if not p.stun and p.phase in ["wait","shop"]:
		var a := market.action(p,_cpu(p))
		if a:
			if a.kind=="basket":return {"kind":"basket","x":BASKET.x,"z":BASKET.y}
			return a
		if p.phase=="shop" and p.bag.size()>=Market.capacity(p):return {"kind":"full"}
	return super.nearby(p)


func _interact(p: Dictionary) -> void:
	var a := nearby(p)
	if a.kind in ["basket","sample","drop"]:
		market.collect(self,p,a)
	elif a.kind=="recover" and p.basket:
		p.phase = "shop"
		p.cx = p.x
		p.cz = p.z
		_event(p,"recover",p.i)
	else:
		super._interact(p)


func _needed(p: Dictionary, item: int) -> bool:
	return p.bag.size()<Market.capacity(p) and super._needed(p,item)


func _take_unit(p: Dictionary, slot: int) -> void:
	if p.bag.size()>=Market.capacity(p):return
	var before: int = p.bag.size()
	super._take_unit(p,slot)
	if p.bag.size()>before and shelves[slot].item==p.focus_item:p.focus_item = -1


func guide(p: Dictionary) -> Dictionary:
	if p.phase=="shop" and not p.stun and p.focus_item>=0:
		var hit := target(p,p.focus_item)
		if hit.get("item")==p.focus_item:return hit
	return super.guide(p)


func _bot(p: Dictionary) -> Dictionary:
	if p.phase in ["wait","shop"] and market.bot_action(self,p,nearby(p)):
		return {"e":p.lastE+1}
	if p.i==1 and p.phase=="wait" and g.t>0.9:
		var dir := BASKET-Vector2(p.x,p.z)
		return {"x":dir.x,"z":dir.y}
	return super._bot(p)


func _collide(p: Dictionary) -> void:
	if p.basket or p.dash<=0 or p.dash_hit:return
	super._collide(p)
	if p.dash_hit:
		var ev: Dictionary = g.events.back()
		market.spill(self,g.p[ev.val],Vector2(p.vx,p.vz).normalized())


func _axle(p: Dictionary) -> Vector2:
	return Vector2.from_angle(-p.cart_yaw)*.01 if p.get("basket",false) else super._axle(p)


func _contact(p: Dictionary, q: Dictionary, pc: bool, qc: bool, local: int) -> bool:
	if (pc and p.basket and p.phase=="shop") or (qc and q.basket and q.phase=="shop"):return false
	return super._contact(p,q,pc,qc,local)


func move(p: Dictionary, input: Dictionary, dt: float) -> void:
	var heading := Vector2(_axis(input.get("x")),_axis(input.get("z"))).limit_length()
	if not p.stun and not heading.is_zero_approx():p.face = heading.normalized()
	var impulse: Vector2 = p.push
	if g.t<p.get("pull_until",0.0) and not p.stun:
		impulse += (Vector2(p.pull_to)-Vector2(p.x,p.z)).limit_length(9.6*dt)/dt
	p.push = p.push.move_toward(Vector2.ZERO,dt*19.0)
	var pace := speed_factor
	speed_factor *= (1.32 if p.cheese>g.t else 1.0)*(0.48 if p.chill>g.t else 1.0)
	if p.basket and p.phase=="shop":
		var dash := _press(input.get("d"))
		if dash>p.lastD and not p.cd and not p.stun:
			p.sprint = g.t+3.0
			p.cd = 8.0
		p.lastD = maxi(p.lastD,dash)
		for key in ["cd","shield","stun"]:p[key] = maxf(0,p[key]-dt)
		var vel := heading*5.8*speed_factor*(1.42 if p.sprint>g.t else 1.0) if not p.stun else Vector2.ZERO
		var at := _constrain(Vector2(p.x,p.z)+(vel+impulse)*dt,body_radius)
		var hand := _constrain(at+p.face*.36,.23)
		p.x = at.x
		p.z = at.y
		p.cx = hand.x
		p.cz = hand.y
		p.vx = vel.x
		p.vz = vel.y
	else:
		super.move(p,input,dt)
		if not impulse.is_zero_approx():_shift(p,false,impulse*dt)
	speed_factor = pace
