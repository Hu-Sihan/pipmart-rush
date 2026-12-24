extends RefCounted

const Race = preload("res://race.gd")
const MAX_BYTES := 262144


static func encode(course: int, r) -> Dictionary:
	var state: Dictionary = r.g.duplicate()
	state.p = []
	for player in r.g.p:
		var copy: Dictionary = player.duplicate()
		# Exploration is private to the host. Rebuild it on host migration.
		copy.erase("explored")
		copy.erase("belt_turn")
		state.p.append(copy)
	var bytes := var_to_bytes([state,r.market_state()])
	return {"map_id":course,"length":bytes.size(),"data":Marshalls.raw_to_base64(bytes.compress(FileAccess.COMPRESSION_DEFLATE))}


static func _index(v, length: int) -> bool:
	return v is int and v>=0 and v<length


static func _number(v) -> bool:
	return (v is int or v is float) and is_finite(v) and absf(v)<1.0e9


static func _source(s, r) -> bool:
	if not s is Array or s.size()<2 or s.size()>3:return false
	if not _index(s[0],r.g.restock.size()) or not s[1] is int or s[1]<-1:return false
	var limit: int = Race.shelves[s[0]].capacity if r.fixed_store else r.sections[s[0]].zone.config.capacity
	return s[1]<limit and (s.size()==2 or (s[2] is Vector3 and s[2].is_finite()))


static func _valid_player(p, r, i: int, t: float) -> bool:
	if not p is Dictionary or p.get("i")!=i or not p.get("id") is String or not _index(p.get("skin"),4):return false
	if not p.get("phase") in ["wait","shop","loose","locked","docking","scan","exit","done"]:return false
	if not p.has_all(["offline","focus_item","push","face"]):return false
	for key in ["ammo","tool","bonus_points","score","register","total","find_item","focus_item","lastE","lastD","lastF"]:
		if not p.get(key) is int:return false
	for key in ["pressed_use","pressed_throw","lists"]:
		if not _index(p.get(key,0),2147483647):return false
	if not p.get("conceded",false) is bool or (p.get("conceded",false) and p.phase!="done"):return false
	if not _number(p.get("pull_until",0.0)) or (p.has("pull_until") and not p.has("pull_to")):return false
	for key in ["x","z","cx","cz","vx","vz","cvx","cvz","timer","dash","stun","shield","cd","cart_yaw","finished_at","find_at","lastE","lastD","lastF","score","total","register","find_item","tool","ammo","bonus_points","sweet","cheese","chill","sprint"]:
		if not _number(p.get(key)):return false
	if not p.offline is bool or not p.get("basket") is bool or not p.get("dash_hit") is bool:return false
	if not _index(p.tool+1,9) or not _index(p.find_item+1,Race.PRODUCT_COUNT+1) or not _index(p.get("focus_item",-1)+1,Race.PRODUCT_COUNT+1):return false
	var lanes: int = 6 if r.fixed_store else r.tills.size()
	if not _index(p.register+1,lanes+1) or (p.phase in ["docking","locked","scan"] and p.register<0):return false
	if p.finished_at<0 or p.finished_at>t or (p.phase=="done" and not p.get("conceded",false))!=(p.finished_at>0):return false
	if not p.get("items") is Array or p.items.size()>6 or not p.get("goals") is Array or p.goals.size()!=p.items.size():return false
	if not p.get("left") is Array or p.left.size()!=Race.PRODUCT_COUNT or not p.get("extra") is Dictionary:return false
	if not p.get("bag") is Array or p.bag.size()>10 or not p.get("sources") is Array or p.sources.size()!=p.bag.size():return false
	for value in p.items+p.bag+p.extra.keys():
		if not _index(value,Race.PRODUCT_COUNT):return false
	for count in p.left+p.goals+p.extra.values():
		if not _index(count,101):return false
	for source in p.sources:
		if not _source(source,r):return false
	for key in ["face","push","safe","pull_to"]:
		if p.has(key) and (not p[key] is Vector2 or not p[key].is_finite()):return false
	if p.score<0 or p.total<0 or p.total>10 or p.bonus_points<1 or p.bonus_points>999:return false
	if not r.fixed_store:
		p.explored = {}
		if not p.get("slow") is bool:return false
		for key in ["jump","frozen","spin","wet","last_pick","pace"]:
			if not _number(p.get(key)):return false
		if r.delivery:
			if not p.get("outdoors") is bool or not p.get("safe") is Vector2 or not p.get("cargo") is Array or p.cargo.size()>32:return false
			for key in ["hit_at","lost_item","ride","loaded","drop","parcels"]:
				if not _number(p.get(key)):return false
			if not _index(p.lost_item+1,Race.PRODUCT_COUNT+1) or not _index(p.parcels,33) or not _index(p.loaded,1001):return false
			for bag in p.cargo:
				if not bag is Array or bag.size()>10:return false
				for item in bag:
					if not item is Array or item.size() not in [2,3] or not _index(item[0],Race.PRODUCT_COUNT) or not _source(item[1],r):return false
					if item.size()==3 and not _number(item[2]):return false
	return true


static func decode(packet, course: int, r) -> Array:
	if not packet is Dictionary or packet.get("map_id")!=course:return []
	var n = packet.get("length")
	if not _number(n) or n<1 or n>MAX_BYTES or int(n)!=n or not packet.get("data") is String or packet.data.length()>MAX_BYTES:return []
	var bytes := Marshalls.base64_to_raw(packet.data).decompress(int(n),FileAccess.COMPRESSION_DEFLATE)
	if bytes.size()!=n:return []
	# Object deserialization stays disabled. The sender must also be the room owner.
	var pair = bytes_to_var(bytes)
	if not pair is Array or pair.size()!=2 or not pair[0] is Dictionary or not pair[1] is Dictionary:return []
	var g: Dictionary = pair[0]
	if not _index(g.get("n"),2147483647) or not g.get("bots") is bool or not _number(g.get("t")) or g.t<0 or (r.time_limit>0 and g.t>r.time_limit):return []
	if not g.has("countdown") or (g.countdown!=null and not _index(g.countdown,181)):return []
	if not _index(g.get("column"),3) or not _index(g.get("seq"),2147483647):return []
	if not g.get("restock") is Array or g.restock.size()!=r.g.restock.size() or not g.get("taken") is Array or g.taken.size()!=r.g.taken.size():return []
	for due in g.restock:
		if not _number(due) or due<0:return []
	for j in g.taken.size():
		if not g.taken[j] is Array or g.taken[j].size()>Race.shelves[j].capacity:return []
		for unit in g.taken[j]:
			if not _index(unit,Race.shelves[j].capacity):return []
	if not g.get("p") is Array or g.p.size()!=4 or not g.get("events") is Array or g.events.size()>16:return []
	var ids := {}
	for i in 4:
		if not _valid_player(g.p[i],r,i,g.t) or ids.has(g.p[i].id):return []
		ids[g.p[i].id] = true
	for e in g.events:
		if not e is Dictionary or not _index(e.get("i"),4) or not _index(e.get("id"),g.seq+1) or not e.get("kind") is String:return []
		if not _index(e.get("val"),1001) or (e.kind in ["scan","bonus","return","pick"] and e.val>=Race.PRODUCT_COUNT):return []
		for key in ["x","z","t"]:
			if not _number(e.get(key)):return []
	if not r.validate_market(pair[1]):return []
	return pair
