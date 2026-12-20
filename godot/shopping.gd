extends Node3D

const Session = preload("res://session.gd")
const View = preload("res://race_view.gd")
const HUD = preload("res://shopping_ui.gd")
const Sound = preload("res://market_audio.gd")
const Native = preload("res://iuiu_native.gd")
const ARROWS := ["→","↘","↓","↙","←","↖","↑","↗"]
const BOTS := HUD.Picker.NAMES
const LOCAL_WEB := "http://127.0.0.1:4690/"
const PREFERENCES := "user://shopper.cfg"
var session := Session.new()
var ui := HUD.new()
var world := View.new()
var native: Native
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
var _zoom := 16.0
var _focus := Vector3.ZERO
var sound := Sound.new()
var _last_state := ""
var _audio := AudioStreamPlayer.new()
var _notes := {}
@onready var cam: Camera3D = $Market/MarketCamera


func _ready() -> void:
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
		native = Native.new()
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
	_camera({},true,0.0)
	if invite: session.command("join", invite)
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
			ui.leaders(Session.best_times(packet.entries))
			if packet.get("failed",false): ui.notify(_t("Leaderboard unavailable","排行榜暂不可用"),false)
		"posted":
			ui.notify(_t("Finish time saved","通关用时已上传") if packet.ok else _t("Time not uploaded","通关用时未上传"),packet.ok)
		_:
			session.receive(packet)


func _error() -> void:
	ui.notify(_t("Room unavailable or full","房间已满或连接失败，请重试"),false)


func _copied(ok: bool, code: bool) -> void:
	if not ok:
		ui.notify(_t("Select the text and copy manually","请长按或选中文字手动复制"),false)
	else:
		ui.notify(_t("Room code copied","房间号已复制") if code else _t("Link copied","邀请链接已复制"))


func _command(action: String, value = null) -> void:
	match action:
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
		"top": _send("top",{})
		_: session.command(action,value)


func _unhandled_input(event: InputEvent) -> void:
	if ui.opened or session.phase != "playing": return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_E: _command("action")
			KEY_F: _command("find")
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
		direction = ui.stick + Input.get_vector("ui_left","ui_right","ui_up","ui_down")
		direction.x += int(Input.is_physical_key_pressed(KEY_D))-int(Input.is_physical_key_pressed(KEY_A))
		direction.y += int(Input.is_physical_key_pressed(KEY_S))-int(Input.is_physical_key_pressed(KEY_W))
		direction = direction.limit_length()
	session.advance({"x":direction.x,"z":direction.y,"d":_d,"e":_e,"f":_f})


func _camera(p: Dictionary, intro: bool, dt: float) -> void:
	if session.phase in ["menu","connecting"]:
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
	cam.position = _focus + Vector3.UP + cam.basis.z*64


func _process(dt: float) -> void:
	var intro := not session.phase in ["playing","countdown"]
	var g := session.view(Engine.get_physics_interpolation_fraction())
	var i := session.me
	var guide := session.race.guide(g.p[i]) if session.phase=="playing" else {}
	world.draw(g,i,dt,session.race,intro,guide)
	_camera(g.p[i] if i>=0 else {},intro,dt)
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


func _present() -> void:
	var phase := session.phase
	var g := session.race.g
	var p: Dictionary = g.p[maxi(0,session.me)]
	var countdown := ceili(float(g.countdown)/60.0) if phase == "countdown" else 0
	var remaining := ceili(Session.Race.DURATION-g.t)
	sound.soundtrack(phase,remaining)
	if phase != _phase:
		if phase in ["menu","lobby","countdown"]:
			_e = 0
			_d = 0
			_f = 0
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
				"offline":q.offline,"finished":q.finished_at,"complete":q.phase=="done" and q.left.max()==0})
	scores.sort_custom(func(a,b):
		if a.score!=b.score: return a.score>b.score
		if a.finished!=b.finished: return a.finished<b.finished
		return a.seat<b.seat)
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
	ui.refresh(data)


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
		"take": data.prompt = _t("Take cart","取车")
		"recover":
			data.prompt = _t("Pick up cart","捡车")
			return
		"pick":
			data.prompt = _t("Grab ","拿取 ")+ui.product(near.item)
			data.stock = session.race.remaining(Session.Race.shelves[near.slot])
		"empty": data.stock = 0
		"scan": data.prompt = _t("Checkout","结账")
	if p.phase == "locked":
		data.guide = _t("Checkout %d · %d items","%d 号收银台 · %d 件") % [p.register+1,p.bag.size()]
	elif p.phase == "scan":
		data.receipt = _receipt if _receipt else _t("Unloading cart…","正在卸货…")
		data.guide = _t("Checkout %d","%d 号收银台") % (p.register+1)+"   %d / %d" % [p.total-p.bag.size(),p.total]
	elif p.phase == "exit":
		dest = session.race.target(p)
		data.guide = _t("Walk to OUT","结账完成 · 走到 OUT 离店")
	elif p.phase == "loose":
		dest = near
		data.guide = _t("Return to your cart","车已脱手 · 走近捡车")
	elif near.kind == "busy":
		data.guide = _t("Till busy · try another","收银台忙碌，请稍候")
	elif near.kind == "take":
		data.guide = _t("Take a cart to enter","取车后进入超市")
	elif p.phase=="wait":
		dest = session.race.target(p)
		data.guide = _t("Walk to the cart","走到取车标记处")
	elif near.kind=="empty":
		data.guide = _t("Restock in %ds","%d 秒后补货") % ceili(maxf(0,session.race.g.restock[near.slot]-session.race.g.t))
		return
	elif dest.has("empty"):
		data.guide = _t("Waiting for stock","等待补货")
	elif dest.has("register"):
		data.guide = _t("Checkout","前往收银台")
	if dest.has("x") and not dest.has("item") and near.kind!="busy":
		var direction := Vector2(dest.x-p.x,dest.z-p.z)
		data.guide = "%s  %s   %d m" % [ARROWS[posmod(roundi(direction.angle()/(PI/4)),8)],data.guide,ceili(direction.length())]
