extends SceneTree

const Session = preload("res://session.gd")
const HUD = preload("res://shopping_ui.gd")
const IDLE := {"x":0,"z":0,"e":0,"d":0}
var room := {"type":"room","code":"PMTEST","me":"a","host":"a","members":[
	{"id":"a","name":"Host","state":{}},{"id":"b","name":"Guest","state":{}}]}
var a := Session.new()
var b := Session.new()
var runs := []
var posts := []
var last := {}

func _send(action: String, data: Dictionary, who: String) -> void:
	if action=="input" and who=="b":
		room.members[1].state = data
		a.receive(room)
	elif action=="frame" and who=="a":
		last = JSON.parse_string(JSON.stringify(data))
		b.receive({"type":"frame","sender":"a","g":last})
	elif action=="run":
		runs.append(who)
	elif action=="submit":
		posts.append(data)

func _ticks(n:int, guest := IDLE) -> void:
	for i in n:
		a.advance(IDLE)
		b.advance(guest)


func _last_scan(index: int) -> void:
	var p: Dictionary=a.race.g.p[index]
	var item: int=p.items[1]
	p.left.fill(0)
	p.left[item]=1
	p.score=1700
	a.race._take_unit(p,Session.Race.shelves.find_custom(func(s):return s.item==item))
	p.phase="scan"
	p.register=index
	p.timer=0.0


func _early_results() -> bool:
	a=Session.new()
	b=Session.new()
	runs.clear()
	posts.clear()
	room.members.append({"id":"d","name":"Fourth","state":{}})
	a.outgoing.connect(_send.bind("a"))
	b.outgoing.connect(_send.bind("b"))
	a.command("create")
	b.command("join","PMTEST")
	a.receive(room)
	b.receive(room.merged({"me":"b"},true))
	a.command("begin")
	_ticks(192)
	assert(runs.size()==2)
	_last_scan(0)
	_ticks(10)
	assert(a.phase=="results" and b.phase=="playing" and posts.size()==1)
	var elapsed := roundi(a.race.g.p[0].finished_at * 1000)
	assert(posts[0].get("elapsed_ms")==elapsed and posts[0].score==90001-elapsed)
	assert(b.race.g.p[0].phase=="done" and b.race.g.p[0].left.max()==0)
	var stamp: float=b.race.g.t
	_ticks(24)
	assert(b.race.g.t>stamp+0.25 and not a.race.over())
	a.command("back")
	a.command("begin")
	assert(a.phase=="waiting" and a.race.g.n==1)
	_last_scan(2)
	_ticks(10)
	assert(not a.race.over() and b.phase=="playing")
	var last_player: Dictionary = a.race.g.p[1]
	last_player.left[last_player.items[0]]-=1
	last_player.score=100
	a.race._take_unit(last_player,27)
	_last_scan(3)
	_ticks(8)
	assert(not a.race.over() and b.phase=="playing" and b.race.can_concede(b.race.g.p[1]))
	_ticks(3,IDLE.merged({"give":1}))
	assert(a.race.over() and b.race.over() and a.phase=="lobby" and b.phase=="results")
	assert(b.race.g.p[1].phase=="done" and b.race.g.p[1].bag.is_empty() and b.race.g.p[1].score==100)
	assert(b.race.g.p[1].left.max()>0 and b.race.g.p[1].finished_at==0 and b.race.g.p[1].conceded)
	_ticks(90)
	assert(posts.size()==1)
	b.command("back")
	a.command("begin")
	_ticks(8)
	assert(a.phase=="countdown" and b.phase=="countdown" and b.race.g.n==2)
	assert(b.race.g.p.all(func(p):return p.phase=="wait" and p.score==0 and p.finished_at==0))
	return true


func _disconnect() -> bool:
	var s := Session.new()
	s.command("skin",3)
	s.command("create")
	s.receive(room)
	var chosen := room.duplicate(true)
	chosen.members[1].state.skin=3.0
	s.receive(chosen)
	assert(s.members[1].get("skin")==3 and s.race.g.p[1].skin==3)
	assert(s.race.g.p[0].skin==3 and s.race.g.p[0].id=="a")
	s.command("bots",true)
	s.command("begin")
	assert(s.race.g.p[2].skin!=3 and s.race.g.p[3].skin!=3 and s.race.g.p[2].skin!=s.race.g.p[3].skin)
	for j in 190: s.advance(IDLE)
	var other: Dictionary=s.race.g.p[1]
	var alone := room.merged({"members":[room.members[0]]},true)
	s.receive(alone)
	assert(other.offline and s.race.g.p[1].id=="b" and s.members.size()==1)
	var snapshot: Dictionary=JSON.parse_string(JSON.stringify(s.race.g))
	snapshot.p[1].skin=4
	assert(not Session._valid(snapshot))
	snapshot.p[1].erase("skin")
	assert(Session._valid(snapshot))
	assert(snapshot.p[1].skin==1)
	snapshot.p[2].offline=true
	assert(not Session._valid(snapshot))
	for j in 60: s.advance(IDLE)
	assert(s.race.g.p[1]==other and other.phase=="wait")
	chosen.members[1].state.skin=0
	s.receive(chosen)
	assert(not other.offline and s.race.g.p[1].id=="b" and other.skin==3)
	s.receive({"type":"status","status":"reconnecting"})
	s.receive({"type":"status","status":"connected"})
	assert(s.phase=="reconnecting")
	s.receive(alone)
	assert(s.phase=="playing" and other.offline and s.names.b=="Guest")
	s.command("leave")
	s.receive(room)
	assert(s.phase=="menu" and s.members.is_empty())
	return true


func _initialize() -> void:
	await process_frame
	seed(4801)
	assert(HUD.room_code("  a3bcde ")=="A3BCDE")
	assert(HUD.room_code("https://11i.xyz/hu-sihan/pipmart-rush?lang=zh&room=abc123#x")=="ABC123")
	for invalid in ["", "a", "HTTPS://11i.xyz/", "bad code!", "room=invalid"]:
		assert(HUD.room_code(invalid).is_empty())
	assert(_disconnect())
	var form := HUD.new()
	root.add_child(form)
	form.setup(true)
	form.refresh({"phase":"menu"})
	assert(form._buttons.create.visible and form._buttons.join.visible and not form._buttons.create.get_rect().intersects(form._buttons.join.get_rect()))
	form._press("join")
	form.paste_invite("https://11i.xyz/hu-sihan/pipmart-rush?room=E12EX9")
	var commands := []
	form.command.connect(func(action,data): commands.append([action,data]))
	form._press("connect")
	assert(commands.back()==["join","E12EX9"] and not form.opened)
	form.refresh({"phase":"lobby","host":true,"bots":false,"members":[],"code":"E12EX9"})
	form.invite("https://11i.xyz/hu-sihan/pipmart-rush?room=E12EX9")
	form._press("copy_code")
	assert(commands.back()==["copy_code","E12EX9"])
	form._press("copy")
	assert(commands.back()==["copy","https://11i.xyz/hu-sihan/pipmart-rush?room=E12EX9"])
	form.free()
	var times := Session.best_times([{"playerId":"b","score":1},{"playerId":"a","score":28001},
		{"playerId":"a","score":30001},{"playerId":"c","score":90001},{"playerId":"d","score":0}])
	assert(times.size()==2 and times[0].ms==60000 and times[1].ms==90000)
	var solo := Session.new()
	solo.command("skin",2)
	solo.command("skin",4)
	solo.command("join","BAD")
	solo.receive({"type":"status","status":"failed"})
	assert(solo.phase=="menu" and not solo.race.g.bots)
	solo.command("practice")
	solo.command("skin",1)
	assert(solo.race.g.p[0].skin==2 and solo.race.g.p[1].skin==1)
	for i in 4: assert(solo.race.g.p.any(func(p):return p.skin==i))
	for i in 180: solo.advance(IDLE)
	assert(solo.phase=="playing" and solo.race.g.t==0)
	assert(solo.race.g.p.all(func(p):return p.phase=="wait"))
	for i in 12:
		var z:float=solo.race.g.p[0].z
		solo.advance({"x":0,"z":-1,"e":0,"d":0})
		assert(is_equal_approx(z-solo.view(.5).p[0].z,5.0/120))
	for i in 260: solo.advance(IDLE)
	assert(solo.race.g.p[0].phase=="wait" and solo.race.g.p.slice(1).all(func(p):return p.phase=="shop"))
	a.command("skin",1)
	b.command("skin",3)
	b.outgoing.connect(func(action,data):
		if action=="join": room.members[1].state.skin=data.skin
	)
	a.outgoing.connect(_send.bind("a"))
	b.outgoing.connect(_send.bind("b"))
	a.command("create")
	b.command("join","PMTEST")
	a.receive(room)
	b.receive(room.merged({"me":"b"},true))
	b.command("begin")
	b.command("bots",true)
	_ticks(300)
	assert(a.phase=="lobby" and b.phase=="lobby" and not a.race.g.bots)
	assert(b.race.g.p[0].skin==1 and b.race.g.p[1].skin==3 and b.race.g.p[1].skin is int)
	assert(a.race.g.p.all(func(p):return p.items.is_empty()))
	assert(a.race.g.t==0 and b.race.g.t==0 and runs.is_empty())
	a.command("begin")
	_ticks(179)
	assert(a.phase=="countdown" and b.phase=="countdown" and runs.is_empty())
	var first: Array = b.race.g.p[1].items.duplicate()
	assert(first.size()==6 and first!=a.race.g.p[0].items)
	assert(a.race.g.p[1].items==first and first[0]==a.race.g.p[0].items[0])
	assert(b.race.g.p[1].goals==a.race.g.p[1].goals and b.race.g.p[1].left[first[0]]>=5)
	assert(first.all(func(id):return id is int))
	_ticks(7)
	assert(a.phase=="playing" and b.phase=="playing" and runs.size()==2)
	assert(a.me==0 and b.me==1 and b.race.g.p[1].phase=="wait")
	assert(room.members[1].state.skin==3)
	_ticks(19,{"x":-1,"z":-1,"e":0,"d":0})
	_ticks(10,{"x":0,"z":0,"e":1,"d":0})
	assert(a.race.g.p[1].phase=="shop" and b.race.g.p[1].phase=="shop")
	assert(b.view(.5).p[1].phase=="shop")
	a.race._take_unit(a.race.g.p[1],27)
	_ticks(8,{"x":0,"z":0,"e":1,"d":0,"f":1})
	assert(b.race.g.taken[27]==[0] and b.race.g.p[1].sources==[[27,0]])
	assert(b.race.guide(b.race.g.p[1]).item==first[0])
	var started: float = b.race.g.p[1].find_at
	_ticks(11,{"x":0,"z":0,"e":1,"d":0,"f":2})
	assert(b.race.g.p[1].find_at==started)
	var forged:Dictionary = last.duplicate(true)
	forged.p[1].score=500
	b.receive({"type":"frame","sender":"b","g":forged})
	assert(b.race.g.p[1].score==0)
	forged.p[1].bag=[999]
	b.receive({"type":"frame","sender":"a","g":forged})
	assert(b.race.g.p[1].score==0)
	forged.p[1].bag=[14]
	forged.taken[27]=[0,0]
	b.receive({"type":"frame","sender":"a","g":forged})
	assert(b.race.g.taken[27]==[0] and b.race.g.p[1].score==0)
	forged.taken[27]=[0]
	forged.p[1].sources=[[27,1]]
	b.receive({"type":"frame","sender":"a","g":forged})
	assert(b.race.g.p[1].score==0)
	forged.p[1].sources=[[27,0]]
	forged.p[1].goals[0]=8
	b.receive({"type":"frame","sender":"a","g":forged})
	assert(b.race.g.p[1].score==0)
	forged.p[1].goals[0]=a.race.g.p[1].goals[0]
	forged.p[1].items[0]=forged.p[1].items[1]
	b.receive({"type":"frame","sender":"a","g":forged})
	assert(b.race.g.p[1].score==0 and b.race.g.p[1].items==first)
	var late := Session.new()
	late.command("join","PMTEST")
	room.members.append({"id":"c","name":"Late","state":{}})
	a.receive(room)
	late.receive(room.merged({"me":"c"},true))
	_ticks(6)
	late.receive({"type":"frame","sender":"a","g":last})
	assert(late.phase=="waiting" and late.me==-1)
	assert(late.race.g.taken[27]==[0])
	_ticks(400)
	assert(b.race.g.taken[27].is_empty() and b.race.g.p[1].sources==[[27,-1]])
	assert(b.race.guide(b.race.g.p[1]).is_empty() and b.race.find_cooldown(b.race.g.p[1])>0)
	_ticks(520)
	assert(b.race.find_cooldown(b.race.g.p[1])==0)
	var guest: Dictionary = a.race.g.p[1]
	var host: Dictionary = a.race.g.p[0]
	host.phase="shop"
	host.cx=-12.95
	host.x=host.cx-Session.Race.REACH
	host.z=0.565
	host.cz=host.z
	host.dash=0.1
	guest.x=-12.4
	guest.cx=guest.x
	guest.z=Session.Race.REACH
	guest.cz=0
	_ticks(12)
	assert(guest.phase=="loose" and b.view(.5).p[1].phase=="loose")
	assert(b.race.g.p[1].stun>0 and b.race.g.p[1].bag==[14] and b.race.g.events.back().kind=="combo")
	assert(b.race.g.p[1].cx>-12.4 and b.race.g.p[1].cvx>0)
	forged=last.duplicate(true)
	forged.p[1].cart_yaw=7
	assert(not Session._valid(forged))
	_ticks(92)
	assert(guest.phase=="loose" and guest.stun==0 and b.view(.5).p[1].cz==0)
	assert(guest.cx>-10.5 and is_equal_approx(b.view(.5).p[1].cx,guest.cx))
	_ticks(23,{"x":1,"z":-0.5,"e":1,"d":0})
	assert(a.race.nearby(guest).kind=="recover" and b.race.nearby(b.race.g.p[1]).kind=="recover")
	_ticks(12,{"x":0,"z":0,"e":2,"d":0})
	assert(guest.phase=="shop" and b.race.g.p[1].phase=="shop" and b.race.g.p[1].sources==[[27,-1]])
	guest.x=-0.5
	guest.cx=-0.5
	guest.z=10.37
	guest.cz=11.5
	_ticks(12)
	assert(guest.phase=="shop" and b.race.g.p[1].phase=="shop")
	_ticks(24,{"x":0,"z":1,"e":2,"d":0,"f":2})
	assert(guest.phase=="locked" and b.race.g.p[1].phase=="locked")
	_ticks(12,{"x":0,"z":0,"e":3,"d":0,"f":2})
	assert(guest.phase=="scan" and b.race.g.p[1].phase=="scan")
	_ticks(100)
	assert(guest.phase=="exit" and b.race.g.p[1].phase=="exit")
	_ticks(120)
	assert(guest.x==-0.5 and is_equal_approx(b.view(.5).p[1].z,16.45))
	_ticks(119,{"x":1,"z":0,"e":3,"d":0})
	assert(absf(b.view(.5).p[1].x-11)<0.25)
	_ticks(64,{"x":0,"z":1,"e":3,"d":0})
	assert(guest.phase=="wait" and b.view(.5).p[1].phase=="wait")
	a.race.g.p[1].score=100
	_ticks(5500)
	late.receive({"type":"frame","sender":"a","g":last})
	late.advance(IDLE)
	assert(late.phase=="lobby")
	assert(a.phase=="results" and b.phase=="results" and posts.is_empty())
	a.command("back")
	b.command("back")
	_ticks(500)
	assert(a.phase=="lobby" and b.phase=="lobby" and runs.size()==2)
	a.command("begin")
	_ticks(90)
	var second: Array = b.race.g.p[1].items.duplicate()
	assert(b.race.g.taken[27].is_empty())
	assert(second!=first and second==a.race.g.p[1].items)
	late.receive({"type":"frame","sender":"a","g":last})
	assert(late.phase=="countdown" and late.me==2)
	assert(late.race.g.p[2].items==a.race.g.p[2].items)
	b.receive({"type":"room","host":"b","me":"b","code":"PMTEST","members":[room.members[1]]})
	assert(b.host and b.phase=="countdown")
	for i in 99: b.advance(IDLE)
	assert(b.phase=="playing" and b.race.g.n==2 and b.race.g.t<0.3)
	assert(b.race.g.p[b.me].items==second)
	assert(b.race.g.p[b.me].skin==3 and b.race.g.p[0].skin==1)
	assert(_early_results())
	print("Lobby, inputs, replay, migration, early results, one score per player and last shopper concession passed")
	quit()
