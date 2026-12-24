extends RefCounted

const MARKET := 0
const BAKERY := 1
const RING := 2
const BOARDS := ["market-points","bakery-wins","ring-time"]
const NAMES := ["原版大超市","麦香便利店","双环竞速"]
const EN := ["Supermarket","Bakery","Twin Loop"]
const MODES := ["4 分钟 · 连续清单 · 比总分","90 秒 · 限时撤离 · 比完赛次数","不限时 · 采购撤离 · 比速度"]
const MODES_EN := ["4 min · Endless lists · Points","90 s · Escape · Finishes","No limit · Race to your car"]
const TIME_BASE := 86400001
const RECORDS := "user://competition_v1.cfg"


static func for_map(title: String) -> int:
	match title:
		"麦香便利店":return BAKERY
		"双环竞速","双环速购":return RING
	return -1


static func complete(r, p: Dictionary) -> bool:
	if p.get("conceded",false) or p.offline or not r.participating(p): return false
	if r.marathon:return r.g.t>=r.time_limit
	return p.phase=="done" and p.finished_at>0 and p.left.max()==0


static func result(course: int, r, p: Dictionary) -> Dictionary:
	if course<0 or not complete(r,p):return {}
	var ms := roundi((r.g.t if r.marathon else p.finished_at)*1000.0)
	if ms<=0 or ms>=TIME_BASE:return {}
	var points: int = [p.score,1,TIME_BASE-ms][course]
	return {"board":BOARDS[course],"n":r.g.n,"score":points,"elapsed_ms":ms}


static func rows(course: int, entries: Array) -> Array:
	var top := {}
	for e in entries:
		if not e is Dictionary or not e.get("playerId") is String or e.playerId.is_empty():continue
		var value = e.get("score")
		if not (value is int or value is float) or not is_finite(value) or value<0 or value>=TIME_BASE or int(value)!=value:continue
		if course!=MARKET and value==0:continue
		var key: String = e.playerId
		if top.has(key) and top[key].score>=value:continue
		top[key] = {"score":int(value),"ms":TIME_BASE-int(value) if course==RING else 0,"name":str(e.get("displayName","Guest")).left(18),"self":e.get("isCurrentPlayer")==true}
	var sorted := top.values()
	sorted.sort_custom(func(a,b):return a.score>b.score)
	return sorted


static func local(course: int, score := -1) -> Array:
	if course<0:return []
	var file := ConfigFile.new()
	var err := file.load(RECORDS)
	if err not in [OK,ERR_FILE_NOT_FOUND]:return []
	var board: String = BOARDS[course]
	var previous := int(file.get_value(board,"best",-1))
	if score>=0:
		previous = maxi(0,previous)+1 if course==BAKERY else maxi(previous,score)
		file.set_value(board,"best",previous)
		if file.save(RECORDS)!=OK:push_warning("无法保存本机成绩")
	if previous<0:return []
	return rows(course,[{"playerId":"local","displayName":"本机","score":previous,"isCurrentPlayer":true}])
