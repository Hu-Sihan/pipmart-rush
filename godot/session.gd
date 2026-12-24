extends RefCounted
## One authoritative simulation per party. Only the current host advances time,
## inventory, bot movement or scoring. Guests send input and predict steering.
const Race = preload("res://race.gd")
# 11i ranks high scores first. Reserve 1 for a finish exactly at the time limit.
const TIME_BASE := int(Race.DURATION * 1000) + 1
const DT := 1.0 / 60
const INTERVAL := 1.0 / 12
const POS := ["x", "z", "cx", "cz"]
const PREDICTED := ["wait", "shop", "loose", "exit"]
signal outgoing(action: String, data: Dictionary)
signal failed
const Competition = preload("res://competition.gd")
const Sync = preload("res://course_sync.gd")
var course := -1
var published := false
var record_enabled := true
var race: Race
var local_pair := false
var skin := 0
var _skins := {}
var code := ""
var my_id := "local"
var owner := ""
var members: Array = []
var names := {}
var online := false
var solo := false
var connecting := false
var linked := false
var showing_results := false
var inputs := {}
var _deadline := 0
var _next_snapshot := 0.0
var _last_input := {}
var _resend := 0.0
var _started := false
var _settled := false
var _finished := false
var _last_frame := {}
var _old_frame := {}
var _before: Array = []
var _elapsed := 0.0
var _correction := Vector4.ZERO

var host: bool:
	get: return online and owner == my_id
var me: int:
	get:
		for p in race.g.p:
			if p.id == my_id:
				return p.i
		return -1
var phase: String:
	get:
		if connecting: return "connecting"
		if not linked and not solo: return "menu"
		if linked and not online: return "reconnecting"
		if showing_results: return "results"
		if race.g.countdown == null or race.over(): return "lobby"
		if me < 0 or _settled or race.g.p[me].offline: return "waiting"
		return "countdown" if race.g.countdown > 0 else "playing"


func _init(simulation: Race = null) -> void:
	race = simulation if simulation else Race.new()
	_reset(1, false)


func _reset(n: int, bots: bool) -> void:
	names.clear()
	for m in members: names[m.id] = m.name
	race.reset(n,bots)
	race.g.countdown = null
	race.seat(_ids())
	_apply_skins()
	_before.clear()
	_last_frame = {}
	_old_frame = {}
	_correction = Vector4.ZERO
	inputs.clear()
	_last_input = {}
	_next_snapshot = 0.0
	_started = false
	_settled = false
	_finished = false
	showing_results = false


func _ids() -> Array:
	if local_pair: return [my_id,"partner"]
	if not linked: return [my_id]
	return members.map(func(m): return m.id)


func _apply_skins() -> void:
	var unused := [0,1,2,3]
	for p in race.g.p:
		if race._cpu(p): continue
		var selected: int = skin if p.id==my_id else _skins.get(p.id,p.skin)
		unused.erase(selected)
		if p.skin!=selected:
			p.skin = selected
			_next_snapshot = 0.0
	for p in race.g.p:
		if not race._cpu(p): continue
		p.skin = p.i if p.i in unused else unused.front()
		unused.erase(p.skin)


func _assign() -> void:
	var ids := _ids()
	if race.over(): return
	if race.g.countdown == 0:
		# Friends arriving after GO must get a full round.
		var racers: Array = race.g.p.map(func(p): return p.id)
		ids = ids.filter(func(id): return id in racers)
		if ids.is_empty():
			_reset(race.g.n+1,race.g.bots)
			return
	race.seat(ids)
	_next_snapshot = 0.0


func _begin() -> void:
	race.deal()
	race.g.countdown = 180
	_next_snapshot = 0.0


func command(action: String, value = null) -> void:
	match action:
		"skin":
			if phase!="menu" or not _int_range(value,0,3): return
			skin = int(value)
			_apply_skins()
		"practice", "solo", "duo":
			if phase != "menu": return
			solo = true
			local_pair = action == "duo"
			if local_pair: _skins["partner"] = (skin+1)%4
			_reset(1,action=="practice")
			_begin()
		"create", "join":
			if phase != "menu": return
			connecting = true
			_deadline = Time.get_ticks_msec()+15000
			outgoing.emit("join", {"code":str(value) if action == "join" else "", "skin":skin})
		"bots":
			if host and phase == "lobby":
				# Changing the next roster must not reactivate an early-finished race.
				if _finished: _reset(race.g.n+1,value==true)
				else: race.g.bots = value == true
				_next_snapshot = 0.0
		"begin":
			if not host or phase != "lobby": return
			if _finished: _reset(race.g.n+1,race.g.bots)
			_begin()
		"back":
			if solo: leave()
			else: showing_results = false
		"leave":
			leave()


func leave() -> void:
	if connecting or linked or solo: outgoing.emit("leave",{})
	_deadline = 0
	linked = false
	online = false
	connecting = false
	solo = false
	local_pair = false
	my_id = "local"
	owner = ""
	code = ""
	members = []
	_skins.clear()
	_reset(1,false)


func receive(msg: Dictionary) -> void:
	if not connecting and not linked: return
	match msg.get("type",""):
		"status":
			match msg.status:
				"failed":
					leave()
					failed.emit()
				"connected":
					# The socket opens before the server sends its current roster.
					pass
				_:
					online = false
					if not _deadline: _deadline = Time.get_ticks_msec()+15000
		"room":
			if not msg.me is String or not msg.host is String or not msg.members is Array: return
			if msg.members.size() > 4 or msg.me.is_empty(): return
			var old_ids := _ids()
			var was_host := host
			var roster := []
			var states := {}
			var choices := {}
			for m in msg.members:
				if not m is Dictionary or not m.get("id") is String: return
				roster.append({"id":m.id, "name":str(m.get("name","Guest")).left(15), "host":m.id==msg.host, "self":m.id==msg.me})
				var state = m.get("state")
				if m.id==msg.me: choices[m.id] = skin
				elif state is Dictionary and _int_range(state.get("skin"),0,3):
					choices[m.id] = int(state.skin)
				if state is Dictionary and state.get("n") == race.g.n:
					states[m.id] = _controls(state)
			if not roster.any(func(m): return m.id == msg.me): return
			my_id = msg.me
			owner = msg.host
			code = msg.code
			members = roster
			# A join can precede the first player_state. Lock each choice once racing.
			_skins.merge(choices,race.g.countdown==null or race.over())
			for i in roster.size():
				var m: Dictionary = roster[i]
				names[m.id] = m.name
				m.skin = _skins.get(m.id,i)
			if not online: _last_input = {}
			connecting = false
			linked = true
			online = true
			_deadline = 0
			inputs = states
			if host and not was_host:
				# Discard speculative steering on host migration.
				if not _last_frame.is_empty(): race.g = _last_frame.duplicate(true)
				_old_frame = {}
				_last_frame = {}
				_before.clear()
				_correction = Vector4.ZERO
				_assign()
			elif host and old_ids != _ids():
				_assign()
			if host: _apply_skins()
		"frame":
			if not online or host or msg.get("sender")!=owner:return
			if published:
				var pair := Sync.decode(msg.get("g"),course,race)
				if pair.is_empty():return
				_accept_frame(pair[0])
				if is_same(_last_frame,pair[0]):race.call("apply_market",pair[1])
			elif _valid(msg.get("g")):
				_accept_frame(msg.g)


static func _num(v) -> bool:
	return (v is float or v is int) and is_finite(v)


static func _int_range(v, lo: int, hi: int) -> bool:
	return _num(v) and v >= lo and v <= hi and int(v) == v


static func _controls(raw: Dictionary) -> Dictionary:
	var state := {}
	for key in ["x","z"]:
		state[key] = clampf(raw[key],-1,1) if _num(raw.get(key)) else 0.0
	for key in ["d","e","f","use","throw","give"]:
		state[key] = int(raw[key]) if _int_range(raw.get(key),0,2147483647) else 0
	return state


# Normalize JSON numbers before using a remote state for array indices or physics.
static func _valid(g) -> bool:
	if not g is Dictionary or not g.has_all(["n","bots","t","countdown","p","events","seq","column"]): return false
	if not _int_range(g.n,1,2147483647) or not g.bots is bool or not _num(g.t) or g.t<0 or g.t>Race.DURATION: return false
	if g.countdown != null and not _int_range(g.countdown,0,180): return false
	if g.t>0 and g.countdown != 0: return false
	if not _int_range(g.seq,0,2147483647) or not _int_range(g.column,0,2): return false
	if not g.p is Array or g.p.size()!=4 or not g.events is Array or g.events.size()>16: return false
	if not g.get("taken") is Array or g.taken.size()!=Race.shelves.size(): return false
	if not g.get("restock") is Array or g.restock.size()!=g.taken.size(): return false
	for slot in Race.shelves.size():
		var missing = g.taken[slot]
		var limit := Race.shelves[slot].capacity
		if not missing is Array or missing.size()>limit: return false
		var due = g.restock[slot]
		if not _num(due) or due<0 or due>Race.DURATION+18 or (due==0)!=missing.is_empty(): return false
		var seen := {}
		for j in missing.size():
			if not _int_range(missing[j],0,limit-1): return false
			missing[j] = int(missing[j])
			if seen.has(missing[j]): return false
			seen[missing[j]] = true
	var ids := {}
	var carried := []
	var lanes := []
	var completed := 0
	var automatic := 0
	for i in 4:
		var p = g.p[i]
		if not p is Dictionary or p.get("i")!=i or not p.get("id") is String or ids.has(p.id): return false
		if not _int_range(p.get("skin",i),0,3): return false
		p.skin = int(p.get("skin",i))
		if not p.has("offline"): p.offline = false
		if not p.offline is bool or (p.offline and (p.id=="cpu%d"%i or g.countdown==null)): return false
		ids[p.id] = true
		if not p.get("phase") in ["wait","shop","loose","locked","scan","exit","done"]: return false
		if not _num(p.get("finished_at")) or p.finished_at<0 or p.finished_at>g.t: return false
		if not p.get("conceded",false) is bool:return false
		if p.get("conceded",false) and p.phase!="done":return false
		if (p.phase=="done" and not p.get("conceded",false))!=(p.finished_at>0): return false
		if not _int_range(p.get("register"),0 if p.phase in ["locked","scan","exit"] else -1,5) or not _int_range(p.get("total"),0,10): return false
		if p.phase in ["locked","scan"]:
			if int(p.register) in lanes: return false
			lanes.append(int(p.register))
		if not _int_range(p.get("score"),0,50000) or int(p.score)%100: return false
		for key in ["x","z","cx","cz","vx","vz","cd","dash","stun","shield","timer","cart_yaw","cvx","cvz"]:
			if not _num(p.get(key)) or absf(p[key])>100: return false
		if not p.get("dash_hit") is bool: return false
		if (p.cvx or p.cvz) and (p.phase!="loose" or Vector2(p.cvx,p.cvz).length()>Race.KICK_SPEED+0.001): return false
		if p.stun<0 or p.stun>Race.STUN_TIME or absf(p.cart_yaw)>PI+0.0001: return false
		if p.stun and p.phase not in ["shop","loose"]: return false
		if p.dash and (p.stun or p.phase!="shop"): return false
		for key in ["lastD","lastE","lastF","i","score","register","total"]:
			if not _int_range(p.get(key),-1,2147483647): return false
			p[key] = int(p[key])
		if not p.get("bag") is Array or p.bag.size()>Race.CAPACITY or not p.get("left") is Array or p.left.size()!=Race.PRODUCT_COUNT: return false
		if not p.get("sources") is Array or p.sources.size()!=p.bag.size(): return false
		if not p.get("items") is Array or p.items.size() != (0 if g.countdown == null else Race.LIST_SIZE): return false
		if not p.get("goals") is Array or p.goals.size()!=p.items.size(): return false
		if not _num(p.get("find_at")) or p.find_at < -Race.FIND_COOLDOWN or p.find_at>g.t: return false
		if not _int_range(p.get("find_item"),-1,Race.PRODUCT_COUNT-1): return false
		p.find_item=int(p.find_item)
		if p.phase=="locked" and p.bag.is_empty(): return false
		var zones := []
		var total := 0
		for j in p.items.size():
			if not _int_range(p.items[j],0,Race.PRODUCT_COUNT-1): return false
			p.items[j] = int(p.items[j])
			if (p.items[j] in Race.contested)!=(j==0): return false
			if not _int_range(p.goals[j],5 if j==0 else 2,7 if j==0 else 4): return false
			p.goals[j] = int(p.goals[j])
			total += p.goals[j]
			if j==0 and (p.items[j]!=g.p[0].items[0] or p.goals[j]!=g.p[0].goals[0]): return false
			var zone := Race.MAP.zone_of(p.items[j])
			if zone < 0 or zone in zones: return false
			zones.append(zone)
		if total!=(0 if g.countdown==null else Race.TOTAL): return false
		if p.find_item>=0 and p.find_item not in p.items: return false
		for j in p.left.size():
			var idx: int = p.items.find(j)
			if not _int_range(p.left[j],0,p.goals[idx] if idx>=0 else 0): return false
			p.left[j]=int(p.left[j])
		if p.phase=="done":
			if not p.bag.is_empty() or p.register!=-1 or g.countdown!=0: return false
			if not g.bots and p.id=="cpu%d"%i: return false
			var left: int = p.left.reduce(func(a,v):return a+v,0)
			if p.score!=(Race.TOTAL-left)*100+(500 if left==0 else 0): return false
			if p.get("conceded",false):automatic += 1
			elif left==0:completed += 1
			else:return false
		for j in p.bag.size():
			if not _int_range(p.bag[j],0,Race.PRODUCT_COUNT-1): return false
			p.bag[j]=int(p.bag[j])
			var source = p.sources[j]
			if not source is Array or source.size()!=2 or not _int_range(source[0],0,Race.shelves.size()-1): return false
			source[0] = int(source[0])
			var shelf := Race.shelves[source[0]]
			if shelf.item!=p.bag[j] or not _int_range(source[1],-1,shelf.capacity-1): return false
			source[1] = int(source[1])
			if source[1]==-1: continue
			if not source[1] in g.taken[source[0]] or source in carried: return false
			carried.append(source)
	if automatic and completed!=3: return false
	for e in g.events:
		if not e is Dictionary or not _int_range(e.get("id"),0,g.seq) or not _int_range(e.get("i"),0,3): return false
		if not e.get("kind") in ["scan","return","take","knockdown","detach","combo","recover","complete","pick"]: return false
		var limit := Race.PRODUCT_COUNT-1
		if e.kind=="complete": limit=500
		elif e.kind=="take": limit=2
		elif e.kind in ["knockdown","detach","combo","recover"]: limit=3
		if not _int_range(e.get("val"),0,limit): return false
		for key in ["x","z","t"]:
			if not _num(e.get(key)): return false
		e.i=int(e.i)
		e.val=int(e.val)
		e.id=int(e.id)
	g.seq=int(g.seq)
	g.n=int(g.n)
	g.column=int(g.column)
	if g.countdown != null: g.countdown=int(g.countdown)
	return true


func _accept_frame(g: Dictionary) -> void:
	var old := race.g
	if g.n < old.n: return
	if g.n == old.n:
		if g.t < old.t: return
		if old.countdown != null and (g.countdown == null or g.countdown > old.countdown): return
	else:
		_reset(g.n,g.bots)
	var seat := me
	_old_frame = _last_frame
	_last_frame = g
	_elapsed = 0.0
	race.g = g.duplicate(true)
	if seat >= 0 and me == seat and old.n == g.n and old.p[seat].phase == g.p[seat].phase and g.p[seat].phase in PREDICTED and not g.p[seat].stun:
		var a: Dictionary = old.p[seat]
		var b: Dictionary = g.p[seat]
		_correction += Vector4(a.x-b.x,a.z-b.z,a.cx-b.cx,a.cz-b.cz)
		if _correction.length() > 2.0: _correction = Vector4.ZERO
	else:
		_correction = Vector4.ZERO
	_before.clear()


func advance(control: Dictionary) -> void:
	if _deadline and Time.get_ticks_msec() >= _deadline:
		leave()
		failed.emit()
		return
	if not (online or solo): return
	var g := race.g
	var slot := me
	var driving: bool = phase == "playing"
	if driving and online:
		_resend -= DT
		if _resend <= 0.0 or control != _last_input:
			_last_input = control.duplicate()
			_resend = 0.75
			outgoing.emit("input",control.merged({"n":g.n,"skin":skin},true))
	_elapsed += DT
	if g.countdown != null and not race.over():
		_before = g.p.map(func(p):return p.duplicate())
		if host or solo:
			if g.countdown > 0:
				g.countdown -= 1
				if g.countdown%60 == 0: _next_snapshot = 0.0
			else:
				inputs[my_id] = control
				for shopper in g.p:
					if not race.active(shopper) or race._cpu(shopper): continue
					var keys: Dictionary = inputs.get(shopper.id,{})
					if keys.get("give",0)==g.n and race.can_concede(shopper):
						race.concede(shopper)
						continue
					if not race.has_method("command"): continue
					for key in ["use","throw"]:
						var count := int(keys.get(key,0))
						if count<=shopper.get("pressed_"+key,0):continue
						shopper["pressed_"+key] = count
						race.call("command",shopper,key)
				race.step(inputs, DT)
		elif driving and not published:
			race.move(g.p[slot],control,DT)
			race.separate(slot)
			_correction *= exp(-18.0*DT)
	var ended := race.over()
	if host:
		_next_snapshot -= DT
		if _next_snapshot <= 0 or (ended and not _finished):
			outgoing.emit("frame",Sync.encode(course,race) if published else g)
			_next_snapshot = 0.75 if g.countdown==null or ended else INTERVAL
	if record_enabled and not _started and not ended and slot>=0 and g.countdown==0 and (not race.time_limit or g.t<race.time_limit-3):
		_started = true
		if course>=0:outgoing.emit("run",{"n":g.n,"board":Competition.BOARDS[course]})
		else:outgoing.emit("run",{"n":g.n})
	_finished = ended
	if not _settled and slot>=0 and (ended or (not local_pair and g.p[slot].phase=="done")):
		_settled = true
		showing_results = true
		var p: Dictionary = g.p[slot]
		if not _started or not Competition.complete(race,p):return
		if course>=0:
			var record := Competition.result(course,race,p)
			if record:
				Competition.local(course,record.score)
				outgoing.emit("submit",record)
		elif p.finished_at<=Race.DURATION:
			var elapsed_ms := roundi(p.finished_at*1000)
			outgoing.emit("submit",{"n":g.n,"score":TIME_BASE-elapsed_ms,"elapsed_ms":elapsed_ms})


static func best_times(entries: Array) -> Array:
	var best := {}
	for row in entries:
		if not row is Dictionary or not _int_range(row.get("score"),1,TIME_BASE-1): continue
		var id = row.get("playerId")
		if not id is String or id.is_empty(): continue
		var ms := TIME_BASE - int(row.score)
		if not best.has(id) or ms < best[id].ms:
			best[id] = {"name":str(row.get("displayName","Guest")).left(18), "ms":ms, "self":row.get("isCurrentPlayer")==true}
	var times := best.values()
	times.sort_custom(func(a,b):return a.ms<b.ms)
	return times


func view(alpha: float) -> Dictionary:
	# Interpolation is render-only. Never change scores, clock or physics poses.
	var g := race.g.duplicate()
	g.p = race.g.p.map(func(p):return p.duplicate())
	for p in g.p:
		var amount := alpha
		var from: Dictionary = {}
		var predicted: bool = not published and p.id == my_id and p.phase in PREDICTED
		if online and not host and not predicted:
			if _old_frame.is_empty(): continue
			from = _old_frame.p[p.i]
			amount = clampf((_elapsed+alpha*DT)/INTERVAL,0,1)
			if p.phase == "scan" and from.phase == "scan" and from.bag.size() == p.bag.size():
				p.timer = lerpf(from.timer,p.timer,amount)
		elif not _before.is_empty():
			from = _before[p.i]
		if not from.is_empty() and from.id == p.id and from.phase == p.phase:
			for key in POS: p[key] = lerpf(from[key],p[key],amount)
			if p.phase=="loose":
				p.cvx = lerpf(from.cvx,p.cvx,amount)
				p.cvz = lerpf(from.cvz,p.cvz,amount)
		if predicted and not host and not solo:
			for i in 4: p[POS[i]] += _correction[i]
	return g
