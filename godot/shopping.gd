extends Node3D

const Session = preload("res://session.gd")
const View = preload("res://race_view.gd")
const HUD = preload("res://shopping_ui.gd")
const Sound = preload("res://market_audio.gd")
const ARROWS := ["→","↘","↓","↙","←","↖","↑","↗"]
const BOTS := HUD.Picker.NAMES
const LOCAL_WEB := "http://127.0.0.1:4690/"
const PREFERENCES := "user://shopper.cfg"
var session: Session
var ui: HUD
var world: View
var native
var bridge
var _background
var zh := true
var _e := 0
var _d := 0
var _f := 0
var _seq := 0
var _receipt := ""
var _phase := ""
var _count := 0
@export_range(30.0,60.0,1.0) var game_fov := 42.0
var _zoom := 16.0
var _focus := Vector3.ZERO
var sound: Sound
var _last_state := ""
var _audio := AudioStreamPlayer.new()
var _notes := {}
var cam: Camera3D

const Competition = Session.Competition
const COURSES := ["","res://maps/麦香便利店.tscn","res://maps/双环速购.tscn"]
var _classic
var _course_view
var _choose := false
var _podium
var _podium_rows := []
var _give := 0
var _use := 0
var _throw := 0


func _switch_course(index: int) -> void:
	if index<0 or index>=COURSES.size() or not _classic:return
	if index==session.course:return
	var next_view
	if index!=Competition.MARKET:
		var packed := load(COURSES[index]) as PackedScene
		if not packed:
			ui.notify(_t("Map unavailable","地图无法加载"),false)
			return
		var store := packed.instantiate()
		store.set_meta("competition",true)
		store.hide()
		add_child(store)
		next_view = store.get_node("PlayView")
		if not next_view.session or not next_view.session.race.has_method("market_state"):
			store.queue_free()
			cam.make_current()
			ui.notify(_t("Check this store layout","地图数据不完整，请检查"),false)
			return
	if is_instance_valid(_course_view):
		_course_view.get_parent().queue_free()
	_course_view = next_view
	session.course = index
	if _course_view:
		session.race = _course_view.session.race
		_course_view.session = session
		_course_view.ui = ui
		_course_view.sound = sound
		_course_view.zh = zh
		_course_view._audio = _audio
	else:
		session.race = _classic
	cam.make_current()
	session._reset(1,false)


func _on_course() -> bool:
	return _course_view!=null and session.phase in ["countdown","playing","results"]


func _scoreboard() -> void:
	if session.course>=0:
		_send("top",{"board":Competition.BOARDS[session.course]})
	else:
		ui.leaders([])


func _clear_stage() -> void:
	if is_instance_valid(_podium):
		_podium.queue_free()
		_podium = null
		_podium_rows.clear()



func _ready() -> void:
	_classic = load("res://classic_round.gd").new()
	session = Session.new(_classic)
	session.published = true
	session.course = Competition.MARKET
	_choose = true
	ui = load("res://maps/market_ui.gd").new()
	world = load("res://classic_view.gd").new()
	sound = Sound.new()
	cam = $Market/MarketCamera
	cam.set_process(false)
	cam.set_process_unhandled_input(false)
	add_child(world)
	world.setup($Market/Store/PipMart,session.race)
	add_child(sound)
	add_child(_audio)
	_audio.volume_db = -14
	session.outgoing.connect(_send)
	session.failed.connect(_error)
	var config := FileAccess.get_file_as_string("res://iuiu.config.json")
	var invite := ""
	if OS.has_feature("web"):
		# Only trusted scripts packed alongside this scene run in the browser.
		var sdk := FileAccess.get_file_as_string("res://web/sdk.js")
		var adapter := FileAccess.get_file_as_string("res://web/bridge.js")
		JavaScriptBridge.eval(sdk+"\n;"+adapter+"\n;void 0",true)
		bridge = JavaScriptBridge.get_interface("PipMartBridge")
		if bridge:
			_background = JavaScriptBridge.create_callback(_background_step)
			var opts: Dictionary = JSON.parse_string(bridge.init(config,_background))
			zh = str(opts.lang).begins_with("zh")
			invite = opts.code
	else:
		native = load("res://iuiu_native.gd").new()
		add_child(native)
		native.setup(JSON.parse_string(config))
		native.message.connect(_receive)
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--room="): invite = arg.trim_prefix("--room=").to_upper()
			if arg == "--lang=en": zh = false
	var saved := ConfigFile.new()
	if saved.load(PREFERENCES)==OK:
		session.command("skin",saved.get_value("shopper","skin",0))
	add_child(ui)
	ui.command.connect(_command)
	ui.setup(zh)
	if not ui._buttons.has("throw"):ui._button("throw",ui._hud,Color("ffce64"))
	_camera({},true,0.0)
	if invite:
		_choose = false
		session.command("join",invite)
	_present()


func _t(en: String, cn: String) -> String:
	return cn if zh else en


func _send(action: String, data: Dictionary) -> void:
	if bridge:
		bridge.send(action,JSON.stringify(data))
	elif native:
		native.send(action,data)
	elif action == "join":
		session.receive({"type":"status","status":"failed"})
	elif action == "top":
		ui.leaders([])


func _receive(packet: Dictionary) -> void:
	match packet.get("type"):
		"copied":
			_copied(packet.ok,packet.code)
		"paste":
			ui.paste_invite(packet.text)
		"top":
			if session.course<0 or packet.get("board")!=Competition.BOARDS[session.course]:return
			var failed: bool = packet.get("failed",false)
			ui.leaders(Competition.local(session.course) if failed else Competition.rows(session.course,packet.entries))
			if failed:ui.notify(_t("Offline · Local results","暂时离线，显示本机成绩"),false)
		"posted":
			if session.course>=0 and packet.get("board")==Competition.BOARDS[session.course] and not packet.ok:
				ui.notify(_t("Saved locally","本机已保存，未上传"),false)
		_:
			if packet.get("type")=="frame" and session.online and not session.host and packet.get("sender")==session.owner and packet.get("g") is Dictionary:
				var index = packet.g.get("map_id")
				if Session._int_range(index,0,2) and session.race.g.countdown==null:
					_switch_course(int(index))
			session.receive(packet)
			if packet.get("type")=="frame" and session.phase=="playing" and not session.host and session.me>=0:
				# 用房间码重入时，本机按键序号从房主已确认的值继续。
				var p: Dictionary = session.race.g.p[session.me]
				_e = maxi(_e,p.lastE)
				_d = maxi(_d,p.lastD)
				_f = maxi(_f,p.lastF)
				_use = maxi(_use,p.get("pressed_use",0))
				_throw = maxi(_throw,p.get("pressed_throw",0))


func _error() -> void:
	ui.notify(_t("Room unavailable or full","房间已满或连接失败，请重试"),false)


func _copied(ok: bool, code: bool) -> void:
	if not ok:
		ui.notify(_t("Select the text and copy manually","请长按或选中文字手动复制"),false)
	else:
		ui.notify(_t("Room code copied","房间号已复制") if code else _t("Link copied","邀请链接已复制"))


func _command(action: String, value = null) -> void:
	match action:
		"course":
			if session.phase!="menu" or not value is int:return
			_choose = value<0
			if not _choose:_switch_course(value)
			_present()
			ui._layout()
		"practice","create","solo","duo":
			if _choose:return
			session.command(action,value)
		"give":
			if session.phase=="playing" and session.race.can_concede(session.race.g.p[session.me]):
				_give = session.race.g.n
		"throw":
			if session.phase=="playing" and not ui.opened:_throw += 1
		"skin":
			if session.phase!="menu" or value==session.skin: return
			session.command("skin",value)
			var saved := ConfigFile.new()
			saved.set_value("shopper","skin",session.skin)
			saved.save(PREFERENCES)
			_tone(455+session.skin*85)
		"mute": AudioServer.set_bus_mute(0,value)
		"action":
			if session.phase == "playing" and not ui.opened: _e += 1
		"dash":
			if session.phase == "playing" and not ui.opened:
				var p: Dictionary = session.race.g.p[session.me]
				if p.phase == "shop" and not p.stun and p.cd <= 0:
					_d += 1
					sound.effect("dash")
		"find":
			if session.phase=="playing" and not ui.opened:
				var p: Dictionary = session.race.g.p[session.me]
				if p.get("tool",-1)>=0:
					_use += 1
					return
				if p.phase=="shop" and not p.stun and not session.race.find_cooldown(p) and session.race.target(p).has("item"):
					_f += 1
					_tone(740)
		"invite":
			if session.online:
				ui.invite(bridge.link(session.code) if bridge else LOCAL_WEB+"?room="+session.code)
		"dialog":
			if bridge: bridge.dialog(value,bridge.link(session.code) if value=="invite" else "")
		"copy", "copy_code":
			if bridge: bridge.copy(value,action=="copy_code")
			else:
				DisplayServer.clipboard_set(value)
				_copied(DisplayServer.clipboard_get()==value,action=="copy_code")
		"top": _scoreboard()
		_: session.command(action,value)


func _unhandled_input(event: InputEvent) -> void:
	if ui.opened or session.phase != "playing": return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_E: _command("action")
			KEY_F: _command("find")
			KEY_R: _command("throw")
			KEY_SPACE, KEY_SHIFT: _command("dash")
			KEY_HOME: _zoom = 16
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: _zoom = maxf(10,_zoom/1.12)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN: _zoom = minf(45,_zoom*1.12)


func _poll() -> void:
	var batch: String = bridge.poll()
	if batch:
		for msg in JSON.parse_string(batch): _receive(msg)


func _background_step(args: Array) -> void:
	_poll()
	if not session.host: return
	for tick in int(args[0]):
		session.advance({"x":0,"z":0,"d":_d,"e":_e,"f":_f})


func _physics_process(_delta: float) -> void:
	if bridge: _poll()
	var direction := Vector2.ZERO
	if session.phase == "playing" and not ui.opened:
		direction = ui.stick
		if not session.local_pair:
			direction += Input.get_vector("ui_left","ui_right","ui_up","ui_down")
		direction.x += int(Input.is_physical_key_pressed(KEY_D))-int(Input.is_physical_key_pressed(KEY_A))
		direction.y += int(Input.is_physical_key_pressed(KEY_S))-int(Input.is_physical_key_pressed(KEY_W))
		direction = direction.limit_length()
	session.advance({"x":direction.x,"z":direction.y,"d":_d,"e":_e,"f":_f,"use":_use,"throw":_throw,"give":_give})


func _frame_camera(target: Vector3, intro: bool) -> void:
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL if intro else Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = game_fov
	# Keep the same vertical span at the focus as zoom and tilt change.
	var distance := 64.0 if intro else cam.size/(2.0*tan(deg_to_rad(game_fov)*0.5))
	cam.position = target + cam.basis.z*distance


func _camera(p: Dictionary, intro: bool, dt: float) -> void:
	if session.phase in ["menu","connecting"]:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.pan_home(dt)
		_focus = cam.position - cam.basis.z*64 - Vector3.UP
		return
	var screen := get_viewport().get_visible_rect().size
	var aspect := screen.x/maxf(1.0,screen.y)
	var wide := aspect > 1.18
	var height := maxf(46,89/aspect) if wide else maxf(46,62/aspect)
	var center := Vector3.ZERO
	var yaw := 0.0
	if intro:
		yaw = 0.27
		if wide: center = -Vector3(cos(yaw),0,-sin(yaw))*height*aspect*.166
	else:
		height = maxf(_zoom,13.0/aspect)
		center = Vector3(p.x,0,p.z)
		if p.phase == "wait": center += Vector3(-1.25,0,-2.45)
		elif p.phase in ["shop","locked"]: center = center.lerp(Vector3(p.cx,0,p.cz),.36)
		elif p.phase == "scan": center += Vector3(.6,0,1)
		elif p.phase == "exit": center.z = minf(19.5,center.z+1.05)
	var gain := 1.0-exp(-11*dt)
	if center.distance_to(_focus)>13 or dt>=1: gain = 1.0
	_focus = _focus.lerp(center,gain)
	cam.size = lerpf(cam.size,height,gain)
	cam.rotation = Vector3(lerp_angle(cam.rotation.x,-.98,gain),lerp_angle(cam.rotation.y,yaw,gain),0)
	_frame_camera(_focus + Vector3.UP,intro)


func _process(dt: float) -> void:
	if _classic and _course_view:
		var on_course := _on_course()
		if _course_view.get_parent().visible!=on_course:
			_course_view.get_parent().visible = on_course
			$Market.visible = not on_course
			world.visible = not on_course
			world.occlusion.hide()
			_course_view.world.occlusion.hide()
			if on_course:
				_course_view.cam.make_current()
				_course_view._phase = ""
			else:
				_course_view._clear_stage()
				cam.make_current()
		if on_course:
			if session.phase=="countdown":
				_e = 0
				_d = 0
				_f = 0
				_use = 0
				_throw = 0
				_give = 0
			_course_view._zoom = _zoom
			_course_view._process(dt)
			return
	if session.phase=="results":
		world.occlusion.hide()
		_present()
		return
	_clear_stage()
	var intro := not session.phase in ["playing","countdown"]
	var g := session.view(Engine.get_physics_interpolation_fraction())
	var i := session.me
	var guide := session.race.guide(g.p[i]) if session.phase=="playing" else {}
	if _classic and _course_view:
		world.draw(_classic.g,0,dt,_classic,true,{})
	else:
		world.draw(g,i,dt,session.race,intro,guide)
	_camera(g.p[i] if i>=0 else {},intro,dt)
	world.occlusion.sync(cam,not intro)
	_present()
	if session.phase == "playing": ui.nameplates(g,cam)


func _tone(freq: int) -> void:
	if not _notes.has(freq):
		var audio := AudioStreamWAV.new()
		audio.format = AudioStreamWAV.FORMAT_16_BITS
		audio.mix_rate = 22050
		var samples := PackedByteArray()
		samples.resize(6000)
		for i in 3000:
			var envelope := minf(i/60.0,1.0)*pow(1.0-i/3000.0,3)
			samples.encode_s16(i*2,roundi(22500*envelope*sin(i*TAU*freq/22050.0)))
		audio.data = samples
		_notes[freq] = audio
	_audio.stream = _notes[freq]
	_audio.play()


func _events(p: Dictionary) -> void:
	for e in session.race.g.events:
		if e.id <= _seq: continue
		if e.kind in ["knockdown","detach","combo"] and (e.i==p.i or e.val==p.i):
			sound.effect(e.kind)
		if e.i != p.i:
			continue
		match e.kind:
			"take": sound.effect("cart")
			"pick":
				sound.effect("pick")
				ui.notify("+1  "+ui.product(e.val))
			"knockdown":
				ui.notify(_t("Knockdown!","撞倒对手！"))
			"detach":
				ui.notify(_t("Cart knocked loose!","撞开购物车！"))
			"combo":
				ui.notify(_t("Knockdown + loose cart!","撞倒对手 + 车脱手！"))
			"recover":
				sound.effect("cart")
				ui.notify(_t("Cart recovered","已捡回购物车"))
			"scan":
				sound.effect("scan")
				_receipt = ui.product(e.val)+_t("  Paid +100","  已结算 +100")
			"return":
				sound.effect("return")
				_receipt = ui.product(e.val)+_t("  Returned","  已退回")
			"complete":
				sound.effect("checkout")
				ui.notify(_t("Full list! +500","清单完成！+500"))
	_seq = session.race.g.seq
	if p.phase != "scan": _receipt = ""


func _label(p: Dictionary) -> String:
	if p.id == session.my_id: return _t("You","你")
	if session.names.has(p.id): return session.names[p.id]
	if not session.race._cpu(p): return _t("Player %d","玩家 %d") % (p.i+1)
	return BOTS[p.skin]+" · AI"


func _show_podium(scores: Array) -> void:
	var rows := []
	for s in scores:
		var place := rows.size()+1 if s.complete else 0
		var caption := _t("Racing","进行中")
		if s.conceded:caption = _t("Forfeit","已投降")
		elif s.offline:caption = _t("Offline","已掉线")
		elif s.complete:
			if session.race.marathon:
				caption = _t("%d pts","%d 分")%s.score
			else:
				var ms := roundi(s.finished*1000)
				caption = "%02d:%02d.%02d"%[ms/60000,ms/1000%60,ms%1000/10]
		elif session.race.over():caption = _t("DNF","未完赛")
		rows.append({"name":s.name,"skin":s.skin,"rank":place,"result":caption})
	if is_instance_valid(_podium) and rows==_podium_rows:return
	_clear_stage()
	_podium_rows = rows
	_podium = load("res://maps/modules/podium.tscn").instantiate()
	add_child(_podium)
	_podium.setup(rows)


func _present() -> void:
	var phase := session.phase
	var g := session.race.g
	var p: Dictionary = g.p[maxi(0,session.me)]
	var countdown := ceili(float(g.countdown)/60.0) if phase == "countdown" else 0
	var remaining := maxi(0,ceili(session.race.time_limit-g.t))
	sound.soundtrack(phase,remaining if session.race.time_limit>0.0 else 999)
	if phase != _phase:
		if phase in ["menu","lobby","countdown"]:
			_e = 0
			_d = 0
			_f = 0
			_give = 0
			_use = 0
			_throw = 0
			_seq = 0
			_receipt = ""
			_last_state = ""
		if phase == "playing" and _phase == "countdown":
			ui.notify(_t("GO!","开抢！"))
			_tone(880)
		if phase == "results":
			# The last scan and completion can arrive in the same snapshot.
			_events(p)
			if p.left.max()>0: _tone(784)
		_phase = phase
	if _count != countdown and countdown: _tone(440)
	_count = countdown
	var scores := []
	for q in g.p:
		if session.race.participating(q):
			scores.append({"name":_label(q),"score":q.score,"seat":q.i,"self":q.id==session.my_id,
				"skin":q.skin,"offline":q.offline,"conceded":q.get("conceded",false),"finished":q.finished_at,
				"complete":Competition.complete(session.race,q)})
	scores.sort_custom(func(a,b):
		if a.complete!=b.complete:return a.complete
		if a.complete and not session.race.marathon and a.finished!=b.finished:return a.finished<b.finished
		if (a.complete or phase!="results") and a.score!=b.score:return a.score>b.score
		return a.seat<b.seat)
	if phase=="results":_show_podium(scores)
	var ended := session.race.over()
	var data := {"phase":phase,"skin":session.skin,"code":session.code,"host":session.host,"bots":g.bots,"members":session.members,
		"countdown":countdown,"time":remaining,"scores":scores,"items":p.items,"goals":p.goals,"left":p.left,"bag":p.bag,
		"find_cd":ceilf(session.race.find_cooldown(p)*10)/10,"find_time":0,"can_find":false,
		"prompt":"","guide":"","cooldown":ceilf(p.cd*10)/10,"state":p.phase,"stunned":p.stun>0,"receipt":"","online":session.online,
		"ended":ended,"auto":p.phase=="done" and p.left.max()>0,
		"winner":ended and not scores.is_empty() and scores[0].self and scores[0].score>0}
	if phase == "playing":
		_events(p)
		if p.phase=="exit" and _last_state!="exit": sound.effect("checkout")
		_last_state = p.phase
		_prompt(p,data)
	data.course = session.course
	data.map_select = _choose and phase=="menu"
	data.map_title = (Competition.NAMES if zh else Competition.EN)[session.course] if session.course>=0 else ""
	data.can_give = phase=="playing" and session.race.can_concede(p)
	data.elapsed = floori(g.t)
	data.limit = session.race.time_limit
	data.lists = p.get("lists",0)
	_customize(data)
	ui.refresh(data)


const Samples = preload("res://maps/sample_items.gd")


func _market_data(data: Dictionary, p: Dictionary) -> void:
	data.extra = p.extra
	data.bonus = p.bonus_points
	data.capacity = 5 if p.basket else Session.Race.CAPACITY
	data.tool = p.tool
	data.ammo = p.ammo
	if p.tool>=0:
		data.tool_icon = Samples.icon(p.tool)
		data.tool_name = Samples.NAMES[p.tool]
		data.tool_help = Samples.HINTS[p.tool]
	var now: float = session.race.g.t
	data.effect = ""
	if p.sweet>now:data.effect = _t("Shield %.1f","防撞 %.1f")%(p.sweet-now)
	elif maxf(p.cheese,p.sprint)>now:data.effect = _t("Boost %.1f","加速 %.1f")%(maxf(p.cheese,p.sprint)-now)
	elif p.chill>now:data.effect = _t("Slow %.1f","减速 %.1f")%(p.chill-now)
	elif p.focus_item>=0:data.effect = _t("Find ","寻找 ")+ui.product(p.focus_item)


func _customize(data: Dictionary) -> void:
	var p: Dictionary = session.race.g.p[maxi(0,session.me)]
	if p.has("tool"):_market_data(data,p)


func _prompt(p: Dictionary, data: Dictionary) -> void:
	if p.stun:
		data.guide = _t("Stunned  %.1fs","眩晕  %.1f 秒") % (ceilf(p.stun*10)/10)
		if p.phase=="loose": data.guide += _t("  ·  Cart loose","  ·  车已脱手")
		return
	var near := session.race.nearby(p)
	var dest := {}
	if p.phase=="shop":
		dest = session.race.guide(p)
		if not dest.is_empty():
			data.find_time = ceili(p.find_at+Session.Race.FIND_TIME-session.race.g.t)
		else:
			dest = session.race.target(p)
		data.can_find = dest.has("item")
	match near.kind:
		"basket":
			data.prompt = _t("Take basket","取购物篮")
			data.guide = _t("5 slots · Shift boosts","容量 5  ·  Shift 加速")
			return
		"sample":
			data.prompt = _t("Take ","拿")+Samples.NAMES[near.station.item]
			data.guide = Samples.HINTS[near.station.item]
			return
		"drop":
			data.prompt = _t("Grab ","捡")+ui.product(near.item)
			return
		"take": data.prompt = _t("Take cart","取车")
		"recover":
			data.prompt = _t("Pick up basket","捡回购物篮") if p.get("basket",false) else _t("Pick up cart","捡车")
			return
		"pick":
			data.prompt = _t("Grab ","拿取 ")+ui.product(near.item)
			data.stock = session.race.stock(near.slot)
		"empty": data.stock = 0
		"scan": data.prompt = _t("Checkout","结账")
	if p.phase == "locked":
		data.guide = _t("Checkout %d · %d items","%d 号收银台 · %d 件") % [p.register+1,p.bag.size()]
	elif p.phase == "scan":
		data.receipt = _receipt if _receipt else _t("Unloading cart…","正在卸货…")
		data.guide = _t("Checkout %d","%d 号收银台") % (p.register+1)+"   %d / %d" % [p.total-p.bag.size(),p.total]
	elif p.phase == "exit":
		dest = session.race.target(p)
		data.guide = _t("Walk to OUT","结账完成 · 走到 OUT 离店") if session.race.fixed_store else _t("Walk to the exit","结账完成 · 从出口离店")
	elif p.phase == "loose":
		dest = near
		data.guide = _t("Return to your cart","车已脱手 · 走近捡车")
	elif near.kind == "busy":
		data.guide = _t("Till busy · try another","收银台忙碌，请稍候")
	elif near.kind == "take":
		data.guide = _t("Take a cart to enter","取车后进入超市")
	elif p.phase=="wait":
		dest = session.race.target(p)
		data.guide = _t("Walk to the cart","走到取车标记处" if session.race.fixed_store else "走近车把取车")
	elif near.kind=="empty":
		if near.get("sold_out",false):
			data.guide = _t("Sold out","已售罄")
			return
		data.guide = _t("Restock in %ds","%d 秒后补货") % ceili(maxf(0,session.race.g.restock[near.slot]-session.race.g.t))
		return
	elif dest.has("empty"):
		data.guide = _t("Waiting for stock","等待补货")
	elif dest.has("register"):
		data.guide = _t("Checkout","前往收银台")
	if dest.has("x") and not dest.has("item") and near.kind!="busy":
		var direction := Vector2(dest.x-p.x,dest.z-p.z)
		data.guide = "%s  %s   %d m" % [ARROWS[posmod(roundi(direction.angle()/(PI/4)),8)],data.guide,ceili(direction.length())]
