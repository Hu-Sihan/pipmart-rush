extends "res://maps/play_hud.gd"

const Round = preload("res://maps/market_round.gd")
const MarketView = preload("res://maps/market_view.gd")

func start(store, data: Dictionary) -> void:
	_title = store.scene_file_path.get_file().get_basename()
	_record_key = str(hash([_title,data]))
	_bounds = Rect2(Vector2(store.bounds.position)*Round.Rules.CELL,Vector2(store.bounds.size)*Round.Rules.CELL)
	cam = $Camera
	Lighting.setup($Sun,cam)
	ui = $HUD
	sound = $Sound
	session = Session.new(Round.new(store,data))
	session.course = Session.Competition.for_map(_title)
	if session.course==Session.Competition.BAKERY: session.race.time_limit = 90.0
	world = MarketView.new()
	add_child(world)
	world.setup(store,session.race)
	if store.has_meta("competition"):
		ui.hide()
		return
	add_child(_audio)
	_audio.volume_db = -14
	zh = not "--lang=en" in OS.get_cmdline_user_args()
	var saved := ConfigFile.new()
	if saved.load(PREFERENCES)==OK:
		session.command("skin",saved.get_value("shopper","skin",0))
	ui.command.connect(_command)
	ui.setup(zh)
	ui._button("throw",ui._hud,Color("ffce64"))
	_mode = ["practice","solo","duo"][clampi(store.play_mode,0,2)]
	_command(_mode)
	_camera(session.race.g.p[session.me],false,1)
	_present()
	set_process(true)
	set_physics_process(true)
	set_process_unhandled_input(true)


func _command(action: String, value = null) -> void:
	if action in ["find","throw"]:
		if session.phase=="playing" and not ui.opened:
			var p: Dictionary = session.race.g.p[session.me]
			if not session.race.command(p,"use" if action=="find" else "throw") and action=="find" and p.tool>=0:
				ui.notify(Round.Item.HINTS[p.tool],false)
		return
	super._command(action,value)


func _unhandled_input(event: InputEvent) -> void:
	if ui.opened or session.phase!="playing":return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_R:_command("throw")
			KEY_SLASH, KEY_PERIOD:
				if session.local_pair:
					session.race.command(session.race.g.p[1],"use" if event.physical_keycode==KEY_SLASH else "throw")
				return
	super._unhandled_input(event)


func _events(p: Dictionary) -> void:
	for ev in session.race.g.events:
		if ev.id>_seq and ev.i==p.i and ev.kind=="bonus":_receipt = ui.product(ev.val)+"  可选 +%d"%p.bonus_points
	super._events(p)


func _customize(data: Dictionary) -> void:
	super._customize(data)
	_market_data(data,session.race.g.p[maxi(0,session.me)])
	if data.has("partner"):_market_data(data.partner,session.race.g.p[1])


func _prompt(p: Dictionary, data: Dictionary) -> void:
	super._prompt(p,data)
	if p.get("outdoors",false):return
	var near := session.race.nearby(p)
	if p.phase=="exit" and p.left.max()==0 and session.race.side_doors:data.guide = "必选已齐 · 可走侧门或正门"
	if p.phase=="loose" and p.basket:data.guide = "购物篮脱手 · 走近捡回"
	if p.phase=="wait" and near.kind in ["rack","take"]:data.guide = "取购物篮或推车"
	if near.kind=="full":data.guide = "购物篮已满 · 前往收银台" if p.basket else "推车已满 · 前往收银台"
