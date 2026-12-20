extends SceneTree

const Race = preload("res://race.gd")
const DT := 1.0/60.0
var race: Race
var inputs := {"host":{"e":0, "d":0}}


func _initialize() -> void:
	quit(0 if _test() else 1)


func _advance(ticks: int) -> void:
	for i in ticks:
		race.step(inputs, DT)


func _tap() -> void:
	inputs.host.e += 1
	_advance(5)


func _place(p: Dictionary, x: float, z: float) -> void:
	p.x = x
	p.z = z + Race.REACH
	p.cx = x
	p.cz = z
	p.vx = 0.0
	p.vz = 0.0


func _solid_contacts() -> bool:
	# Drive through each combination, including a shielded opponent and a loose cart.
	for carts in 4:
		race.reset(4,false)
		race.seat(["host","guest"])
		var a: Dictionary=race.g.p[0]
		var b: Dictionary=race.g.p[1]
		a.phase="shop" if carts&1 else "loose"
		b.phase="shop" if carts&2 else "loose"
		_place(a,-12.4,2.2)
		_place(b,-12.4,0)
		b.z=-Race.REACH
		if a.phase=="loose":
			a.z=2.2
			a.cx=-16
		if b.phase=="loose":
			b.z=0
			b.cx=-15
		b.shield=1.0
		inputs={"host":{"z":-1}}
		var gap := 2*Race.BODY
		if carts&1: gap+=Race.WHEEL+Race.AXLE-Race.BODY
		if carts&2: gap+=Race.WHEEL+Race.AXLE-Race.BODY
		for tick in 24:
			_advance(1)
			assert((a.cz if carts&1 else a.z)-(b.cz if carts&2 else b.z)>=gap-0.003)
		assert(b.z<(-Race.REACH if carts&2 else 0.0) and not b.stun)
	# A nose-first dash and a flying loose cart both stop at the same shelf.
	race.reset(4,false)
	race.seat(["host"])
	var p: Dictionary=race.g.p[0]
	for phase in ["shop","loose"]:
		p.phase=phase
		_place(p,-11.4,1.2)
		p.x=p.cx-Race.REACH
		p.z=p.cz
		p.dash=0.0
		p.cvx=Race.KICK_SPEED if phase=="loose" else 0.0
		inputs={"host":{"x":1,"d":1}} if phase=="shop" else {}
		_advance(35)
		assert(absf(p.cx+Race.WHEEL+Race.AXLE+9.6)<0.005 and p.cvx==0)
	return true


func _dash_hits() -> bool:
	# Approach at right angles and vary only where the front of the cart hits.
	for hit in ["knockdown", "combo", "detach"]:
		race.reset(5,false)
		race.seat(["host","guest"])
		var p: Dictionary = race.g.p[0]
		var q: Dictionary = race.g.p[1]
		p.phase="shop"
		q.phase="shop"
		_place(q,-12.4,0)
		race._take_unit(q,35)
		var source: Array = q.sources.duplicate(true)
		var z: float = {"knockdown":q.z,"combo":q.z*0.5,"detach":q.cz}[hit]
		_place(p,-14.4,z)
		p.x=p.cx-Race.REACH
		p.z=z
		inputs={"host":{"x":1,"d":1}}
		_advance(12)
		assert(race.g.events.back().kind==hit and p.dash_hit and p.dash>0 and p.cd>0)
		assert(absf(p.cx-(-14.4+14.0*12*DT))<0.01 and p.vx==14)
		assert((q.phase=="loose")==(hit!="knockdown") and (q.stun>0)==(hit!="detach"))
		assert(q.bag==[1] and q.sources==source and p.bag.is_empty())
		if hit!="knockdown": assert(q.cx>-12 and q.cvx>0)
		inputs.host={}
		_place(p,-17,5.8)
		if q.stun:
			var down := Vector2(q.x,q.z)
			inputs.guest={"x":1,"d":1,"f":1,"e":1}
			_advance(55)
			assert(Vector2(q.x,q.z)==down and q.stun>0 and not q.dash and q.find_item==-1)
			inputs.guest={"d":1,"e":1,"f":1}
			_advance(32)
			assert(not q.stun and not q.dash)
		if hit=="knockdown":
			assert(q.phase=="shop")
			continue
		_advance(40)
		assert(q.phase=="loose" and race.nearby(q).kind=="loose" and not q.cvx and not q.cvz)
		var landed := Vector2(q.cx,q.cz)
		assert(landed.x>-10.5 and landed.x<=-9.999 and absf(landed.y)<0.01)
		inputs.guest={"z":1,"d":2,"e":2,"f":2}
		_advance(14)
		assert(q.phase=="loose" and q.z>2.3 and Vector2(q.cx,q.cz)==landed and not q.dash)
		inputs.guest.z=0
		inputs.guest.x=1
		_advance(24)
		inputs.guest.x=0
		inputs.guest.z=-1
		_advance(19)
		assert(q.phase=="loose" and race.nearby(q).kind=="recover")
		inputs.guest={"e":3,"d":2,"f":2}
		_advance(2)
		assert(q.phase=="shop" and race.g.events.back().kind=="recover")
		assert(absf(Vector2(q.x-q.cx,q.z-q.cz).length()-Race.REACH)<0.01 and q.sources==source and q.bag==[1])
	# No passive hits or repeat hits through protection. A bot needs its cart too.
	race.reset(6,true)
	race.seat(["host"])
	var host: Dictionary = race.g.p[0]
	var bot: Dictionary = race.g.p[1]
	host.phase="shop"
	bot.phase="shop"
	_place(host,-13.0,0)
	_place(bot,-12.4,0)
	race._collide(host)
	assert(bot.phase=="shop")
	host.dash=0.1
	bot.shield=0.25
	race._collide(host)
	assert(bot.phase=="shop" and host.dash>0)
	bot.shield=0.0
	race._collide(host)
	assert(bot.phase=="loose" and bot.stun==0)
	inputs={}
	_advance(20)
	assert(bot.phase=="loose")
	_advance(55)
	assert(bot.phase=="shop" and race.g.events.any(func(e):return e.i==bot.i and e.kind=="recover"))
	return true


func _disconnects() -> bool:
	race.reset(8,true)
	race.seat(["host","guest"])
	race.deal()
	race.g.countdown=120
	race.seat(["host","new"])
	assert(race.g.p[1].id=="guest" and race.g.p[1].offline and race.g.p[2].id=="new")
	race.seat(["host","guest","new"])
	race.g.countdown=0
	var host: Dictionary=race.g.p[0]
	var guest: Dictionary=race.g.p[1]
	guest.phase="shop"
	_place(guest,-12.4,0)
	race._take_unit(guest,35)
	race.seat(["host","new"])
	assert(race.g.p[1].id=="guest" and guest.offline and not race.active(guest))
	assert(race.participating(guest) and race.active(race.g.p[3]))
	var frozen:=guest.duplicate(true)
	host.phase="shop"
	_place(host,-13,0)
	host.dash=0.1
	race._collide(host)
	assert(not host.dash_hit)
	inputs={"guest":{"x":1,"d":1,"e":1}}
	_advance(18)
	assert(guest==frozen and race.g.taken[35].size()==1)
	race.seat(["guest","host","new"])
	assert(not guest.offline and race.active(guest) and guest.i==1 and guest.bag==[1])

	# A vacant register can be reused while the disconnected scan is frozen.
	guest.phase="scan"
	guest.register=1
	guest.timer=0.3
	guest.total=1
	race.seat(["host","new"])
	assert(not race.busy(1))
	_advance(24)
	assert(guest.timer==0.3 and guest.bag==[1])
	race._take_unit(host,27)
	race._lock(host,1)
	race.seat(["host","guest","new"])
	assert(guest.register!=1 and race.busy(guest.register) and race.busy(1))
	_advance(24)
	assert(guest.bag.is_empty())

	# The last connected shopper can finish without a disconnected rival.
	for bots in [true,false]:
		race.reset(9,bots)
		race.seat(["host","guest"])
		race.deal()
		race.g.countdown=0
		race.seat(["host"])
		guest=race.g.p[1]
		host=race.g.p[0]
		var item: int=host.items[1]
		host.phase="scan"
		host.register=0
		host.left.fill(0)
		host.left[item]=1
		host.score=1700
		race._take_unit(host,Race.shelves.find_custom(func(s):return s.item==item))
		host.timer=0.0
		_advance(1)
		assert(race.over() and host.score==2300 and guest.offline and not guest.finished_at and not guest.score)
		assert(not race.g.p[2].score and not race.g.p[2].finished_at)
		var result:=race.g.duplicate(true)
		race.seat(["guest","new"])
		_advance(1)
		assert(race.over() and result==race.g)
	return true


func _test() -> bool:
	var start := Time.get_ticks_msec()
	race = Race.new()
	print("Built store and AI fields in ",Time.get_ticks_msec()-start," ms")
	seed(481)
	var offered := {}
	for round_id in 100:
		var count := 2+round_id%3
		race.seat(["a","b","c","d"].slice(0,count))
		race.deal()
		var lists := []
		var hot: int = race.g.p[0].items[0]
		var initial := 0
		for shelf in Race.shelves:
			if shelf.item==hot: initial+=race.remaining(shelf)
		assert(hot in Race.contested and initial<race.g.p[0].goals[0]*count)
		for player in race.g.p:
			assert(player.items.size()==6 and player.goals.size()==6 and player.items[0]==hot)
			assert(player.goals[0]>=5 and player.goals[0]<=7)
			assert(player.goals.reduce(func(a,n):return a+n,0)==Race.TOTAL)
			var zones := []
			for item in player.items:
				var zone := Race.MAP.zone_of(item)
				assert(zone>=0 and not zone in zones and player.left[item]==player.goals[player.items.find(item)])
				if item!=hot: assert(player.left[item]>=2 and player.left[item]<=4)
				zones.append(zone)
				offered[item]=true
			zones.sort()
			assert(not zones in lists)
			lists.append(zones)
	assert(offered.size()==Race.PRODUCT_COUNT)
	for shelf in Race.shelves:
		assert(race._routes[shelf.slot].has(0))
	race.reset(1,false)
	race.seat(["host","host","cpu0"])
	var p: Dictionary = race.g.p[0]
	p.items=[0,1,2,3,4,5]
	p.goals=[2,2,2,2,2,2]
	race._refill(p)
	var empty: Dictionary = race.g.p[1].duplicate(true)
	assert(not race.participating(empty))
	_tap()
	assert(race.nearby(p).kind == "rack")
	inputs.host.z = -1
	_advance(110)
	assert(p.phase == "wait" and race.nearby(p).kind == "take")
	inputs.host.z = 0
	_tap()
	assert(p.phase == "shop" and race.g.column == 1)
	_place(p,-18,1)
	for i in 4:
		_tap()
	assert(race.g.taken[6].size()==4 and race.g.taken[1].is_empty())
	_place(p,-9,5.6)
	for i in 8:
		_tap()
	assert(p.bag.size()==10 and race.nearby(p).kind=="full")
	_place(p,-0.5,9.63)
	p.z = p.cz-Race.REACH
	inputs.host.z = 1
	_advance(24)
	assert(p.phase=="shop" and p.cz>11.5 and not race.busy(0))
	_advance(15)
	inputs.host.z = 0
	assert(p.phase=="locked" and race.busy(0) and p.z>=11.65 and p.cz<12.9)
	inputs.host.x=1
	inputs.host.d=1
	_advance(6)
	assert(p.phase=="locked" and p.x==-0.5 and p.bag.size()==10 and p.dash==0)
	inputs.host.x=0
	_tap()
	_advance(36)
	assert(race.checkout_item(p).kind=="scan" and p.bag.size()==10)
	_advance(12)
	assert(race.checkout_item(p).kind=="accepted" and p.score==100)
	_advance(70)
	assert(race.checkout_item(p).kind=="returned")
	_advance(285)
	assert(p.phase=="exit" and p.score==200 and not race.busy(0))
	_advance(180)
	assert(p.phase=="exit" and p.x==-0.5 and is_equal_approx(p.z,16.45))
	inputs.host.x=1
	_advance(119)
	inputs.host.x=0
	assert(absf(p.x-11)<0.1 and p.phase=="exit")
	inputs.host.z=1
	_advance(49)
	assert(p.phase=="exit" and p.z>21)
	_advance(4)
	inputs.host.z=0
	assert(p.phase=="wait" and p.left[0]==0)
	assert(race.g.taken[6].is_empty() and race.g.taken[34].is_empty())
	assert(race.g.p[1]==empty)
	race.seat(["guest","host"])
	assert(race.g.p[0].score==200)
	var q: Dictionary = race.g.p[1]
	p.phase = "shop"
	q.phase = "shop"
	_place(p,-12.4,1)
	_place(q,-12.4,-0.3)
	race._take_unit(q,6)
	race._take_unit(p,35)
	var toast: Array = p.sources[0].duplicate()
	# Two shoppers scan the same goods against different lists.
	q.items=[6,16,2,20,12,25]
	q.goals=[2,2,2,2,2,2]
	race._refill(q)
	for shopper in [p,q]:
		if shopper==q:
			race._return_unit(q.sources.pop_back())
			q.bag.clear()
			race._take_unit(q,35)
		for i in 3: race._take_unit(shopper,49)
		shopper.phase="scan"
		shopper.register=shopper.i
		shopper.timer=0.0
	_advance(170)
	assert(p.score==300 and p.left[1]==1 and p.left[25]==0)
	assert(q.score==200 and q.left[25]==0 and q.left[1]==0)
	assert(race.g.taken[49].size()<=2 and race.g.taken[35]==[toast[1]])
	_advance(350)
	assert(q.phase=="exit" and q.items==[6,16,2,20,12,25] and q.left[25]==0)
	race.reset(2,true)
	assert(race.g.taken.all(func(units):return units.is_empty()))
	race.deal()
	for i in 90*60:
		if i==1800:
			# A new host receives numeric JSON fields as floats.
			race.g.countdown = 0
			race.g = JSON.parse_string(JSON.stringify(race.g))
			assert(preload("res://session.gd")._valid(race.g))
		_advance(1)
	assert(race.over() and race.g.t<Race.DURATION)
	var complete := 0
	for bot in race.g.p:
		print(bot.id," settled at ",snappedf(bot.finished_at,0.01),"s with ",bot.score)
		assert(bot.phase=="done" and bot.bag.is_empty() and bot.sources.is_empty() and not race.active(bot))
		if bot.left.max()==0:
			complete+=1
			assert(bot.score==Race.TOTAL*100+500)
		else:
			assert(bot.finished_at==race.g.t and bot.score<Race.TOTAL*100)
	assert(complete>=3 and preload("res://session.gd")._valid(JSON.parse_string(JSON.stringify(race.g))))
	var end := race.g.duplicate(true)
	_advance(1)
	assert(race.g == end)
	race.reset(3,false)
	race.seat(["host","guest"])
	race.deal()
	inputs.host={"e":1,"d":0}
	for shopper in race.g.p.slice(0,2):
		shopper.phase="shop"
		_place(shopper,3.3,12.85 if shopper.i==0 else 10.45)
		shopper.z=shopper.cz-Race.REACH
		race._take_unit(shopper,27)
	_advance(2)
	p=race.g.p[0]
	q=race.g.p[1]
	inputs.guest={"z":1}
	_advance(22)
	assert(p.phase=="locked" and q.phase=="shop" and race.busy(1) and q.cz < p.z-1.03)
	inputs.guest={}
	_place(q,7.1,12.85)
	q.z=q.cz-Race.REACH
	_advance(2)
	assert(q.phase=="locked" and q.register==2 and p.register==1)
	_tap()
	assert(p.phase=="scan" and q.phase=="locked")
	for lane in 6:
		race.reset(4,false)
		race.seat(["host"])
		p=race.g.p[0]
		p.phase="shop"
		_place(p,race._lane_x(lane),9.63)
		p.z=p.cz-Race.REACH
		race._take_unit(p,27)
		inputs.host={"z":1,"e":0}
		_advance(50)
		assert(p.phase=="locked" and p.register==lane)
		inputs.host.z=0
		_tap()
		_advance(90)
		assert(p.phase=="exit" and is_equal_approx(p.x,race._lane_x(lane)) and is_equal_approx(p.z,16.45))
		inputs.host.z=-1
		_advance(45)
		assert(p.z>14.5)
		if lane==1:
			p.x=9.5
			inputs.host.z=1
			_advance(100)
			assert(p.phase=="exit" and p.z<21)
	assert(_solid_contacts())
	assert(_dash_hits())
	# A solo shopper finishes on the target scan. The extra unit goes back immediately.
	race.reset(7,false)
	race.seat(["host"])
	race.deal()
	p=race.g.p[0]
	var target: int=p.items[1]
	p.left.fill(0)
	p.left[target]=1
	p.score=(Race.TOTAL-1)*100
	race._take_unit(p,Race.shelves.find_custom(func(s):return s.item==target))
	race._take_unit(p,27)
	var unused: Array = p.sources.back()
	p.phase="scan"
	p.register=0
	p.timer=0.0
	_advance(1)
	assert(race.over() and p.phase=="done" and p.score==2300 and not race.busy(0))
	assert(p.bag.is_empty() and unused[1] not in race.g.taken[27])
	assert(_disconnects())
	print("PipMart race tests, three dash impacts and manual recovery passed.")
	return true
