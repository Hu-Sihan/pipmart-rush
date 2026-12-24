extends "res://shopping.gd"

const Lighting = preload("res://maps/store_lighting.gd")
const MapRace = preload("res://maps/map_race.gd")
const MapView = preload("res://maps/map_view.gd")
const AT_TILL := ["docking","locked","scan"]
const TIMES := "user://map_times.cfg"
var _mode := "practice"
var _title := ""
var _record_key := ""
var _second := {}
var _bounds: Rect2


func _ready() -> void:
	# The parent validates the layout after the fixture nodes have initialized.
	set_process(false)
	set_physics_process(false)
	set_process_unhandled_input(false)


func start(store, data: Dictionary) -> void:
	_title = store.scene_file_path.get_file().get_basename()
	_record_key = str(hash([_title,data]))
	_bounds = Rect2(Vector2(store.bounds.position)*MapRace.Rules.CELL,Vector2(store.bounds.size)*MapRace.Rules.CELL)
	cam = $Camera
	Lighting.setup($Sun,cam)
	ui = $HUD
	sound = $Sound
	session = Session.new(MapRace.new(store,data))
	session.course = Session.Competition.for_map(_title)
	if session.course==Session.Competition.BAKERY:session.race.time_limit = 90.0
	world = MapView.new()
	add_child(world)
	world.setup(store,session.race)
	add_child(_audio)
	_audio.volume_db = -14
	zh = not "--lang=en" in OS.get_cmdline_user_args()
	var saved := ConfigFile.new()
	if saved.load(PREFERENCES)==OK:
		session.command("skin",saved.get_value("shopper","skin",0))
	ui.command.connect(_command)
	ui.setup(zh)
	_mode = ["practice","solo","duo"][clampi(store.play_mode,0,2)]
	_command(_mode)
	_camera(session.race.g.p[session.me],false,1)
	_present()
	set_process(true)
	set_physics_process(true)
	set_process_unhandled_input(true)


func _command(action: String, value = null) -> void:
	match action:
		"solo","duo","practice":
			_second = {"x":0.0,"z":0.0,"e":0,"d":0,"f":0}
			session.command(action)
			if session.local_pair: session.names.partner = "P2"
		"top":
			ui.leaders(Competition.local(session.course) if session.course>=0 else _times(false))
		"back","leave":
			session.leave()
			_command(_mode)
		"skin","mute","action","dash","find","give","throw":
			super._command(action,value)


func _times(record: bool) -> Array:
	var saved := ConfigFile.new()
	var err := saved.load(TIMES)
	if err not in [OK,ERR_FILE_NOT_FOUND]: return []
	var rows: Array = saved.get_value("times",_record_key,[])
	if record:
		var changed := false
		for p in session.race.g.p:
			if session.race._cpu(p) or p.phase!="done" or p.left.max()>0: continue
			rows.append({"name":BOTS[p.skin],"self":p.i==0,"ms":roundi(p.finished_at*1000)})
			changed = true
		if changed:
			rows.sort_custom(func(a,b): return a.ms<b.ms)
			rows = rows.slice(0,50)
			saved.set_value("times",_record_key,rows)
			if saved.save(TIMES)!=OK: ui.notify(_t("Time not saved","本机用时保存失败"),false)
	return rows


func _unhandled_input(event: InputEvent) -> void:
	super._unhandled_input(event)
	if not session.local_pair or ui.opened or session.phase!="playing": return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ENTER,KEY_KP_ENTER: _second.e += 1
			KEY_CTRL:
				if event.location==KEY_LOCATION_RIGHT:
					var p: Dictionary = session.race.g.p[1]
					if p.phase=="shop" and not p.stun and not p.cd:
						_second.d += 1
						sound.effect("dash")
			KEY_SLASH:
				var p: Dictionary = session.race.g.p[1]
				if p.phase=="shop" and not p.stun and not session.race.find_cooldown(p) and session.race.target(p).has("item"):
					_second.f += 1
					_tone(740)


func _physics_process(delta: float) -> void:
	if session.local_pair:
		var dir := Vector2.ZERO if ui.opened else Input.get_vector("ui_left","ui_right","ui_up","ui_down")
		_second.x = dir.x
		_second.z = dir.y
		session.inputs.partner = _second
	var before := session.phase
	super._physics_process(delta)
	if session.course<0 and before!="results" and session.phase=="results": _times(true)


func _events(p: Dictionary) -> void:
	if session.local_pair:
		for e in session.race.g.events:
			if e.i!=1 or e.id<=_seq: continue
			match e.kind:
				"take","recover": sound.effect("cart")
				"pick","scan","return": sound.effect(e.kind)
				"complete": sound.effect("checkout")
	super._events(p)


func _customize(data: Dictionary) -> void:
	data.map_local = not session.published
	if data.map_local:
		data.back_label = _t("Play again","再来一局")
		if session.course<0:data.map_title = _title
	data.versus = session.local_pair
	if not session.local_pair: return
	var p: Dictionary = session.race.g.p[1]
	var second := {"items":p.items,"goals":p.goals,"left":p.left,"bag":p.bag,
		"prompt":"","guide":"","cooldown":p.cd,"state":p.phase}
	if data.phase=="playing":
		_prompt(p,second)
		var dest := session.race.guide(p)
		if dest:
			var dir := Vector2(dest.x-p.x,dest.z-p.z)
			second.guide = "%s %s" % [ARROWS[posmod(roundi(dir.angle()/(PI/4)),8)],ui.product(dest.item)]
		if p.phase=="scan": second.guide = _t("Scanning %d / %d","结账 %d / %d") % [p.total-p.bag.size(),p.total]
		if p.phase=="done": second.guide = _t("Finished","已离店")
		if data.state=="done": data.guide = _t("Waiting for P2","等待 P2 离店")
	data.partner = second


func _camera(p: Dictionary, intro: bool, dt: float) -> void:
	if not cam.current: cam.make_current()
	# F6 trial shares a viewport with the editor, whose own camera stays orthographic.
	if session.phase in ["playing","countdown"]:intro = false
	var screen := get_viewport().get_visible_rect().size
	var aspect := screen.x/maxf(1.0,screen.y)
	var center := _bounds.get_center()
	var tilt := 1.18 if intro else 1.07
	var height := maxf(_bounds.size.x/aspect,_bounds.size.y*1.15)+1.5
	if not intro:
		if p.get("outdoors",false): tilt = 1.26
		height = maxf(_zoom*MapRace.Motion.SPEED_FACTOR,8.0/aspect)
		center = Vector2(p.x,p.z)
		if p.phase in ["shop","docking","scan","locked"]:
			center = center.lerp(Vector2(p.cx,p.cz),0.36)
		# A second till can stand directly in front of this one.
		var at_till: bool = p.phase in AT_TILL or (session.local_pair and session.race.g.p[1].phase in AT_TILL)
		if at_till:
			tilt = 1.43
			height = maxf(height*0.75,6.0)
		if session.local_pair:
			var q: Dictionary = session.race.g.p[1]
			if p.phase=="done":
				center = Vector2(q.x,q.z)
			elif q.phase!="done":
				var diff := Vector2(q.x,q.z)-center
				center += diff*0.5
				var near_margin := absf(diff.y)*cos(tilt)*tan(deg_to_rad(game_fov)*0.5)
				height = maxf(height,maxf((absf(diff.x)+5)/aspect,absf(diff.y)*1.25+5)+near_margin)
		# Keep the store in frame near the perimeter, with room for the HUD.
		var view := Vector2(height*aspect,height/sin(tilt))
		var margin := 0.32 if at_till else 0.18
		var span := ((_bounds.size-view)*0.5+view*margin).max(Vector2.ZERO)
		var middle := _bounds.get_center()
		if p.get("ride",0.0)<=0.0:
			center = center.clamp(middle-span,middle+span)
		elif not session.local_pair:
			center = Vector2(p.x,p.z)
	var target := Vector3(center.x,0.42,center.y)
	var gain := 1.0 if dt>=1 or p.get("ride",0.0)>0.7 or target.distance_to(_focus)>12 else 1.0-exp(-11*dt)
	_focus = _focus.lerp(target,gain)
	cam.size = lerpf(cam.size,height,gain)
	cam.rotation.x = lerp_angle(cam.rotation.x,-tilt,gain)
	_frame_camera(_focus,intro)
	Lighting.fit($Sun,cam)

func _prompt(p: Dictionary, data: Dictionary) -> void:
	var delivery = session.race.delivery
	if not delivery or not p.get("outdoors",false) or p.phase not in ["wait","exit"]:
		super._prompt(p,data)
		return
	data.outdoors = true
	if session.race.g.t-p.hit_at<1.35:
		data.guide = _t("Back to the kerb","被撞回路边")
		if p.lost_item>=0: data.guide += "  −1 "+ui.product(p.lost_item)
		return
	if p.ride>0:
		data.guide = _t("Departing…","正在驾车离场")
		return
	var goal: Vector2 = delivery.goal(p)
	var dir := goal-Vector2(p.x,p.z)
	var label: String = delivery.cars[p.i].label
	var guide := _t("Enter store","进店取车")
	if p.phase=="exit":
		if p.parcels>0:
			guide = _t("Load bags","车尾装袋")+"  "+label+"  ×%d"%p.parcels
		elif p.left.max()==0:
			guide = _t("Driver door","前往驾驶门")+"  "+label
		else:
			guide = _t("Unloading","已装车")
		if delivery.ready(p):
			data.prompt = _t("Load one bag","装一袋") if p.parcels else _t("Drive away","上车离开")
	data.guide = "%s  %s  %d m"%[ARROWS[posmod(roundi(dir.angle()/(PI/4)),8)],guide,ceili(dir.length())]
