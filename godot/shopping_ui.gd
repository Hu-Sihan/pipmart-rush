extends CanvasLayer

signal command(action: String, value: Variant)

const INK := Color("113d42")
const PAPER := Color("fff9e6")
const MINT := Color("7af0be")
const GREEN := Color("14735e")
const GOLD := Color("ffcf42")
const RED := Color("c64329")
const MUTED := Color("51726f")
const TILE := Color("f2e9cf")
const SEATS := [Color("ed5442"), Color("37a4fc"), Color("ffb32b"), Color("985ce4")]
const CARD := Vector2(422, 454)
const Race = preload("res://race.gd")
const Picker = preload("res://character_picker.gd")
const MAP = Race.MAP
const ORANGE := preload("res://ui/orange.svg")
const CART := preload("res://ui/cart.svg")
const ICONS := [
	preload("res://ui/berry.svg"), preload("res://ui/toast.svg"), preload("res://ui/milk.svg"),
	preload("res://ui/steak.svg"), preload("res://ui/chips.svg"), preload("res://ui/tissue.svg"),
	preload("res://ui/green_apple.svg"), preload("res://ui/pear.svg"), preload("res://ui/apple.svg"),
	preload("res://ui/fruit_orange.svg"), preload("res://ui/dumplings.svg"), preload("res://ui/ice_pop.svg"),
	preload("res://ui/mint_ice.svg"), preload("res://ui/berry_ice.svg"), preload("res://ui/soda.svg"),
	preload("res://ui/cookie.svg"), preload("res://ui/donut.svg"), preload("res://ui/baguette.svg"),
	preload("res://ui/croissant.svg"), preload("res://ui/greens.svg"), preload("res://ui/fish.svg"),
	preload("res://ui/shampoo.svg"), preload("res://ui/soap.svg"), preload("res://ui/bowl.svg"),
	preload("res://ui/can.svg"), preload("res://ui/oil.svg")
]

var stick := Vector2.ZERO
var opened := false
var _zh := true
var _muted := false
var _data: Dictionary = {}
var _stamp := 0
var _phase := "menu"
var _dialog := ""
var _entries: Array = []
var _page := 0
const PER_PAGE := 7
var _font := FontVariation.new()
var _root := Control.new()
var _hud := Control.new()
var _tags: Array[Label] = []
var _shade := ColorRect.new()
var _card := Control.new()
var _picker := Picker.new()
var _toast := Label.new()
var _url := LineEdit.new()
var _join_code := LineEdit.new()
var _buttons: Dictionary[String, Button] = {}
var _fade: Tween
var _finger := -1
var _origin := Vector2.ZERO
var _touch := false
var _compact := false


func _t(en: String, cn: String) -> String:
	return cn if _zh else en


func product(id: int) -> String:
	return MAP.CN[id] if _zh else MAP.EN[id]


func setup(zh: bool) -> void:
	assert(ICONS.size() == Race.PRODUCT_COUNT and MAP.EN.size() == Race.PRODUCT_COUNT)
	_zh = zh
	layer = 10
	var latin := preload("res://ui/fredoka.ttf")
	var chinese := preload("res://ui/noto-sc-ui.ttf")
	# Portrait layouts enlarge the panel after Godot has scaled down the viewport.
	latin.oversampling = 1.5
	chinese.oversampling = 1.5
	_font.base_font = latin
	_font.fallbacks = [chinese, ThemeDB.fallback_font]
	_touch = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")
	add_child(_root)
	_root.add_child(_hud)
	_root.add_child(_shade)
	_shade.add_child(_card)
	for node in [_root, _hud, _card]:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.draw.connect(_draw_hud)
	for color in SEATS:
		var tag := Label.new()
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.add_theme_font_override("font",_font)
		tag.add_theme_font_size_override("font_size",15)
		tag.add_theme_color_override("font_color",PAPER)
		var badge := _style(INK,10,2)
		badge.border_color = color
		badge.content_margin_left = 8
		badge.content_margin_right = 8
		tag.add_theme_stylebox_override("normal",badge)
		_hud.add_child(tag)
		_tags.append(tag)
		tag.hide()
	_card.draw.connect(_draw_card)
	_card.add_child(_picker)
	_picker.position = Vector2(27,90)
	_picker.setup(_font)
	_picker.chosen.connect(func(index): command.emit("skin",index))
	_shade.mouse_force_pass_scroll_events = false
	_button("create", _card, GOLD, preload("res://ui/invite.svg"))
	_button("join", _card, MINT)
	_button("connect", _card, GOLD)
	_button("practice", _card, TILE)
	_button("share", _card, MINT, preload("res://ui/invite.svg"))
	_button("bots", _card, TILE)
	_button("begin", _card, GOLD)
	_button("leave", _card, TILE)
	_button("close", _card, GOLD)
	_button("copy", _card, MINT)
	_button("copy_code", _card, MINT)
	_button("prev", _card, TILE)
	_button("next", _card, TILE)
	_button("list", _hud, PAPER, preload("res://ui/list.svg"))
	_button("action", _hud, GOLD)
	_button("dash", _hud, Color("ff8463"), preload("res://ui/dash.svg"))
	_button("find", _hud, MINT, preload("res://ui/find.svg"))
	_buttons.find.tooltip_text = _t("Find a missing item (F)", "寻找清单商品 (F)")
	_button("invite", _root, MINT, preload("res://ui/invite.svg"))
	_button("mute", _root, PAPER, preload("res://ui/sound.svg"))
	_button("top", _root, PAPER, preload("res://ui/cup.svg"))
	_buttons.mute.tooltip_text = _t("Sound", "声音")
	_buttons.top.tooltip_text = _t("Leaderboard", "排行榜")
	_buttons.invite.tooltip_text = _t("Invite friends", "邀请好友")
	_card.add_child(_url)
	_url.editable = false
	_url.position = Vector2(30, 186)
	_url.size = Vector2(362, 54)
	_url.add_theme_font_override("font", _font)
	_url.add_theme_font_size_override("font_size", 16)
	_url.add_theme_stylebox_override("read_only", _style(Color.WHITE, 12, 2))
	_url.add_theme_color_override("font_uneditable_color", INK)
	_card.add_child(_join_code)
	_join_code.position = Vector2(27,174)
	_join_code.size = Vector2(368,60)
	_join_code.max_length = 512
	_join_code.placeholder_text = _t("Room code or invite link","房间码或邀请链接")
	_join_code.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_join_code.add_theme_font_override("font", _font)
	_join_code.add_theme_font_size_override("font_size", 20)
	_join_code.add_theme_color_override("font_color", INK)
	_join_code.add_theme_color_override("font_placeholder_color", MUTED)
	_join_code.add_theme_color_override("caret_color", INK)
	_join_code.add_theme_stylebox_override("normal", _style(Color.WHITE, 12, 2))
	_join_code.add_theme_stylebox_override("focus", _style(Color.WHITE, 12, 3))
	_join_code.text_submitted.connect(func(_value): _press("connect"))
	_root.add_child(_toast)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast.add_theme_font_override("font", _font)
	_toast.add_theme_font_size_override("font_size", 18)
	_toast.add_theme_color_override("font_color", PAPER)
	_toast.hide()
	get_viewport().size_changed.connect(_layout)
	_layout()


func _style(color: Color, radius: int, border := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.border_color = INK
	box.set_border_width_all(border)
	if border:
		box.shadow_color = INK
		box.shadow_size = 1
		box.shadow_offset = Vector2(0, border + 1)
	return box


func _button(key: String, parent: Control, color: Color, icon: Texture2D = null) -> void:
	var button := Button.new()
	_buttons[key] = button
	parent.add_child(button)
	button.name = key.capitalize()
	button.icon = icon
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font)
	button.add_theme_constant_override("icon_max_width", 24)
	button.add_theme_constant_override("h_separation", 8)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var tint := color
		if state == "hover": tint = color.lightened(.17)
		if state == "pressed": tint = color.darkened(.1)
		if state == "disabled": tint = TILE
		var style := _style(tint, 16, 3)
		if state == "focus":
			style.bg_color = Color.TRANSPARENT
			style.border_color = Color("2682df")
			style.shadow_size = 0
		button.add_theme_stylebox_override(state, style)
		var ink := MUTED if state == "disabled" else INK
		button.add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", ink)
	button.pressed.connect(_press.bind(key))


func _show(key: String, rect: Rect2, caption := "", px := 20, enabled := true) -> void:
	var b := _buttons[key]
	b.disabled = not enabled
	if b.text != caption or b.size.x != rect.size.x or not b.has_theme_font_size_override("font_size"):
		var available := rect.size.x - (42 if b.icon else 17)
		while px > 12 and _font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > available:
			px -= 1
		b.clip_text = true
		b.text = caption
		b.add_theme_font_size_override("font_size", px)
		if b.icon:
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if caption.is_empty() else HORIZONTAL_ALIGNMENT_LEFT
			var width := _font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var inset := 4.0 if caption.is_empty() else floorf(maxf(4, (rect.size.x - width - 35) / 2))
			for state in ["normal", "hover", "pressed", "disabled", "focus"]:
				var style := b.get_theme_stylebox(state)
				style.content_margin_left = inset
				style.content_margin_right = inset
	b.position = rect.position
	b.size = rect.size
	b.show()


func refresh(data: Dictionary) -> void:
	var stamp := hash(data)
	if stamp == _stamp:
		return
	_stamp = stamp
	_data = data
	if _phase != data.phase:
		_phase = data.phase
		if _phase == "results": _toast.hide()
		if opened: _modal("")
		else:
			_stop_drag()
			_layout()
	else:
		_update()


func _modal(kind: String) -> void:
	_toast.hide()
	_dialog = kind
	command.emit("dialog",kind)
	opened = not kind.is_empty()
	_stop_drag()
	_layout()


func invite(link: String) -> void:
	_url.text = link
	_modal("invite")
	_url.select_all()


func paste_invite(text: String) -> void:
	if _dialog!="join": return
	_join_code.text = text.strip_edges()
	_join_code.caret_column = _join_code.text.length()


func leaders(entries: Array) -> void:
	if _dialog != "loading":
		return
	_entries = entries
	_page = 0
	_modal("leaders")


func notify(message: String, good := true) -> void:
	_toast.text = "   " + message + "   "
	_toast.add_theme_stylebox_override("normal", _style(GREEN if good else RED, 18))
	_toast.size = Vector2(_toast.get_combined_minimum_size().x + 12, 40)
	var y := _card.position.y - 52 if opened or _phase == "results" else _root.size.y - (263 if _touch or _compact else 214)
	_toast.position = Vector2((_root.size.x - _toast.size.x) / 2, y)
	if _fade:
		_fade.kill()
	_toast.show()
	_toast.modulate.a = 1
	_fade = create_tween()
	_fade.tween_interval(1.35)
	_fade.tween_property(_toast, "modulate:a", 0.0, 0.25)
	_fade.tween_callback(_toast.hide)


static func room_code(value: String) -> String:
	var code := value.strip_edges()
	if code.contains("?"):
		var query := code.get_slice("?",1).get_slice("#",0)
		code = ""
		for arg in query.split("&"):
			if arg.get_slice("=",0) in ["room","iuiu_room","roomCode"]:
				code = arg.get_slice("=",1).uri_decode().strip_edges()
				break
	if code.length()<3 or code.length()>20: return ""
	for ch in code:
		if not ch in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-": return ""
	return code.to_upper()


func _press(key: String) -> void:
	if _phase == "playing" and _buttons.has(key):
		_buttons[key].release_focus()
	match key:
		"join":
			_join_code.clear()
			_modal("join")
			_join_code.grab_focus()
		"connect":
			var code := room_code(_join_code.text)
			if not code:
				notify(_t("Enter a valid room code","请输入有效房间码"),false)
				_join_code.grab_focus()
				return
			_modal("")
			command.emit("join",code)
		"list":
			_modal("" if opened else "list")
		"close":
			if opened:
				_modal("")
			else:
				command.emit("back", null)
		"bots":
			command.emit("bots", not _data.bots)
		"mute":
			_muted = not _muted
			_buttons.mute.icon = preload("res://ui/mute.svg") if _muted else preload("res://ui/sound.svg")
			command.emit("mute", _muted)
		"top":
			_modal("loading")
			command.emit("top", null)
		"prev", "next":
			_page += 1 if key=="next" else -1
			_layout()
		"copy":
			_url.select_all()
			command.emit("copy", _url.text)
		"copy_code":
			command.emit("copy_code", _data.code)
		"share":
			command.emit("invite", null)
		_:
			command.emit(key, null)


func _stop_drag() -> void:
	_finger = -1
	stick = Vector2.ZERO


func _input(event: InputEvent) -> void:
	if not _root.is_inside_tree():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if _phase=="menu" and not opened and event.keycode in [KEY_LEFT,KEY_RIGHT]:
			command.emit("skin",posmod(_picker.selected+(1 if event.keycode==KEY_RIGHT else -1),4))
		elif _dialog=="invite" and event.keycode==KEY_C and (event.ctrl_pressed or event.meta_pressed):
			_press("copy")
		elif event.keycode in [KEY_TAB, KEY_Q] and _phase == "playing" and _dialog in ["", "list"]:
			_press("list")
		elif opened and (event.keycode==KEY_ESCAPE or (event.keycode==KEY_E and _dialog!="join")):
			_modal("")
		elif not opened and event.keycode==KEY_ESCAPE and _phase in ["connecting","lobby","waiting","reconnecting"]:
			_press("leave")
		elif event.keycode in [KEY_ENTER, KEY_KP_ENTER] and not get_viewport().gui_get_focus_owner():
			if opened or _phase == "results": _press("close")
			elif _phase == "lobby" and _data.host: _press("begin")
			elif _phase == "menu": _press("create")
			else: return
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if opened or _phase != "playing" or _data.state == "scan":
		return
	var touch := event is InputEventScreenTouch
	var drag := event is InputEventScreenDrag
	var mouse: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT
	if not (touch or drag or mouse or event is InputEventMouseMotion):
		return
	var index: int = event.index if touch or drag else 100
	var pos: Vector2 = _root.get_global_transform_with_canvas().affine_inverse() * event.position
	if touch or mouse:
		if event.pressed:
			# Accept a second thumb and keep the stick from stealing narrow-screen buttons.
			for key in ["action", "dash", "find"]:
				var b := _buttons[key]
				if b.visible and b.get_rect().has_point(pos):
					if touch and not b.disabled:
						_press(key)
						get_viewport().set_input_as_handled()
					return
		if _data.state == "locked": return
		if not event.pressed and index == _finger:
			_stop_drag()
		elif event.pressed and _finger == -1 and pos.x < _root.size.x * .56 and pos.y > 76:
			_finger = index
			_origin = pos
		else:
			return
	elif index == _finger:
		stick = ((pos - _origin) / 34).limit_length()
	else:
		return
	get_viewport().set_input_as_handled()
	_hud.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_stop_drag()


func _layout() -> void:
	var screen := get_viewport().get_visible_rect().size
	var scale_factor := minf(screen.x / 452.0, screen.y / 654.0)
	_root.scale = Vector2.ONE * scale_factor
	_root.size = screen / scale_factor
	_compact = _root.size.x < 795
	_shade.size = _root.size
	_hud.size = _root.size
	var home := not opened and _phase in ["menu", "connecting"]
	_card.size = Vector2(CARD.x,400) if home else CARD
	_picker.visible = home
	_picker.process_mode = Node.PROCESS_MODE_INHERIT if home or _phase in ["lobby","waiting","reconnecting"] else Node.PROCESS_MODE_DISABLED
	var brand := not opened and _phase in ["menu", "connecting", "lobby", "waiting", "reconnecting"]
	var x := _root.size.x * .062 if brand and not _compact else (_root.size.x - CARD.x) * .5
	var y := (_root.size.y - _card.size.y) * .5 + (83 if brand else 0)
	_card.position = Vector2(x, y).round()
	_shade.color = Color("103d4259") if home else (Color("103d4240") if brand or _phase == "countdown" else Color("062e399e"))
	_shade.visible = opened or _phase != "playing"
	_hud.visible = not _shade.visible
	for b in _buttons.values():
		b.hide()
	_url.visible = _dialog == "invite"
	_join_code.visible = _dialog == "join"
	var w := _root.size.x
	if not opened and _phase not in ["countdown", "results"]:
		var right := w - 16
		if _phase == "playing" and _data.online:
			var width := 46 if _compact else 126
			_show("invite", Rect2(right - width, 15, width, 46), "" if _compact else _t("Invite", "邀请好友"), 16)
			right -= width + 9
		_show("top", Rect2(right - 46, 15, 46, 46))
		if not _compact or _phase != "playing":
			_show("mute", Rect2(right - 101, 15, 46, 46))
	if opened:
		_show("close", Rect2(27, 375, 368, 54), _t("Back", "返回"))
		if _dialog=="join":
			_show("connect", Rect2(27, 262, 368, 56), _t("Join room","加入房间"), 21)
			_show("close", Rect2(27, 339, 368, 46), _t("Back","返回"), 17)
		if _dialog=="leaders" and _entries.size()>PER_PAGE:
			_show("prev", Rect2(27, 328, 115, 36), _t("Previous","上一页"), 16, _page>0)
			_show("next", Rect2(280, 328, 115, 36), _t("Next","下一页"), 16, (_page+1)*PER_PAGE<_entries.size())
		if _url.visible:
			_show("copy", Rect2(27, 266, 178, 54), _t("Copy invite link", "复制邀请链接"), 18)
			_show("copy_code", Rect2(217, 266, 178, 54), _t("Copy room code", "复制房间号"), 18)
	elif _phase in ["menu", "connecting"]:
		var joining := _phase == "connecting"
		_picker.lock(joining)
		if joining:
			_show("create", Rect2(27, 254, 368, 59), _t("Connecting…","正在连接…"), 22, false)
			_show("leave", Rect2(27, 327, 368, 46), _t("Cancel","取消连接"), 17)
		else:
			_show("create", Rect2(27, 254, 178, 59), _t("Create room","创建房间"), 20)
			_show("join", Rect2(217, 254, 178, 59), _t("Join room","加入房间"), 20)
			_show("practice", Rect2(27, 327, 368, 46), _t("Solo practice vs AI", "单人练习  ·  对战 AI"), 17)
	elif _phase in ["lobby", "waiting", "reconnecting"]:
		_show("leave", Rect2(27, 390, 368, 39), _t("Leave room", "退出房间"), 16)
	elif _phase == "results":
		_show("close", Rect2(27, 370, 368, 56), _t("Back to room", "返回房间") if _data.online else _t("Main menu", "返回主菜单"))
	_update()


func _update() -> void:
	if _shade.visible:
		_card.queue_redraw()
	if opened or _data.is_empty():
		return
	if _phase in ["menu","connecting"]:
		_picker.select(_data.get("skin",0))
	elif _phase in ["lobby", "waiting", "reconnecting"]:
		var start: bool = _data.host and _phase == "lobby"
		var caption := _t("Start game", "开始游戏") if start else _t("Waiting for host…", "等待房主开始…")
		if _phase == "waiting": caption = _t("Join next round", "下局入场") + "  ·  %ds" % _data.time
		if _phase == "reconnecting": caption = _t("Reconnecting…", "正在重连…")
		_show("share", Rect2(27, 229, 368, 46), _t("Invite friends", "邀请好友") + "    " + _data.code, 18, _phase != "reconnecting")
		var on := _t("On", "开") if _data.bots else _t("Off", "关")
		_show("bots", Rect2(27, 285, 368, 36), _t("Fill empty spots with AI", "用 AI 补齐空位") + "  ·  " + on, 16, start)
		_show("begin", Rect2(27, 332, 368, 48), caption, 20, start)
	elif _phase == "playing":
		_hud.queue_redraw()
		var w := _root.size.x
		var h := _root.size.y
		assert(_data.goals.size() == _data.items.size())
		var total: int = _data.goals.reduce(func(a, n): return a + n, 0)
		var done: int = total - _data.left.reduce(func(a, n): return a + n, 0)
		_show("list", Rect2(15, 15, 139, 46), _t("List", "清单") + " %d/%d" % [done,total], 17)
		if _data.state in ["scan", "locked"]:
			_stop_drag()
		_buttons.action.visible = not _data.stunned and _data.state not in ["scan", "exit"]
		_buttons.dash.visible = not _data.stunned and _data.state == "shop"
		_buttons.find.visible = _buttons.dash.visible
		if _data.state == "locked":
			var confirm := _t("Tap to check out", "点击结账") if _touch else _t("Press E to check out", "按 E 结账")
			_show("action", Rect2(w * .5 - 164, h - 108, 328, 72), confirm, 29)
			return
		var pad := _touch or _compact
		if _buttons.action.visible:
			var can: bool = not _data.prompt.is_empty()
			var prompt: String = _data.prompt if can else (_t("Take cart", "取车") if _data.state == "wait" else _t("Grab", "拿取"))
			if _data.state=="loose": prompt = _t("Pick up cart","捡车")
			if _data.get("stock",-1)==0: prompt = _t("Sold out","已抢空")
			_show("action", Rect2(w - 184, h - 77, 165, 54), ("" if pad else "E  ") + prompt, 18, can)
		if _buttons.dash.visible:
			var dash := _t("Dash", "冲刺") if _data.cooldown <= 0 else "%.1fs" % _data.cooldown
			_show("dash", Rect2(w - 145 if pad else w - 321, h - 144 if pad else h - 77, 126, 54), dash, 18, _data.cooldown <= 0)
			var active: bool = _data.find_time > 0
			var hint := ("" if _touch else "F  ") + _t("Find", "寻货")
			if active: hint = _t("On  %ds", "寻货 %ds") % ceili(_data.find_time)
			elif _data.find_cd > 0: hint = "%.1fs" % _data.find_cd
			_buttons.find.get_theme_stylebox("disabled").bg_color = MINT if active else TILE
			_show("find", Rect2(w - 282 if pad else w - 458, h - 144 if pad else h - 77, 126, 54), hint, 18, _data.can_find and _data.find_cd <= 0 and not active)


func _text(c: Control, text: String, x: float, y: float, width: float, px: int, ink := INK, align := HORIZONTAL_ALIGNMENT_CENTER, outline := 0) -> void:
	while px > 12 and _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	var baseline := Vector2(x, roundf(y + (_font.get_ascent(px) - _font.get_descent(px)) * .5))
	if outline:
		c.draw_string_outline(_font, baseline + Vector2(0, outline * .55), text, align, width, px, outline, INK)
		c.draw_string_outline(_font, baseline, text, align, width, px, outline, INK)
	c.draw_string(_font, baseline, text, align, width, px, ink)


func nameplates(g: Dictionary, camera: Camera3D) -> void:
	if not _hud.visible: return
	var inverse := _hud.get_global_transform_with_canvas().affine_inverse()
	for tag in _tags: tag.hide()
	for player in _data.scores:
		if player.self or player.finished or player.offline: continue
		var p: Dictionary = g.p[player.seat]
		var tag := _tags[player.seat]
		var point := inverse * camera.unproject_position(Vector3(p.x,2.55,p.z))
		if point.y < 82 or point.y > _hud.size.y-85 or (point.x < 200 and point.y < 230): continue
		if tag.text != player.name:
			tag.text = player.name
			tag.reset_size()
		if absf(point.x-_hud.size.x/2) > (_hud.size.x-tag.size.x)/2: continue
		tag.position = (point-tag.size*.5).round()
		tag.show()


func _draw_hud() -> void:
	if _data.is_empty(): return
	var c := _hud
	var w := c.size.x
	var h := c.size.y
	var time: int = _data.time
	c.draw_style_box(_style(RED if time <= 10 else INK, 18), Rect2(w * .5 - 53, 15, 106, 49))
	_text(c, "%d:%02d" % [floori(time / 60.0), time % 60], w * .5 - 53, 38, 106, 26, PAPER)
	var i := 0
	for player in _data.scores:
		var y := 80 + i * 34
		var ink := INK if player.self else PAPER
		c.draw_style_box(_style(MUTED if player.offline else (GOLD if player.self else INK), 12), Rect2(15, y, 148, 30))
		c.draw_circle(Vector2(30, y + 15), 6, SEATS[int(player.seat) % 4], true, -1, true)
		_text(c, ("✓ " if player.complete else "") + player.name, 43, y + 15, 68, 15, ink, HORIZONTAL_ALIGNMENT_LEFT)
		_text(c, _t("Offline","掉线") if player.offline else str(player.score), 111, y + 15, 44, 16, ink, HORIZONTAL_ALIGNMENT_RIGHT)
		i += 1
	if _data.state == "locked":
		c.draw_style_box(_style(PAPER, 22, 3), Rect2(w * .5 - 183, h - 157, 366, 138))
		_text(c, _data.guide, w * .5 - 164, h - 132, 328, 20)
		return
	if _data.state == "scan":
		c.draw_style_box(_style(PAPER, 20, 3), Rect2(w * .5 - 177, h - 105, 354, 79))
		_text(c, _data.receipt, w * .5 - 163, h - 80, 326, 19, GREEN)
		_text(c, _data.guide, w * .5 - 163, h - 50, 326, 17)
		return
	var pad := _touch or _compact
	if _data.state in ["shop","loose"]:
		if _data.get("stock",0)>0:
			var badge := Vector2(w-138,142) if pad else Vector2(w-159,h-113)
			c.draw_style_box(_style(INK, 12), Rect2(badge,Vector2(115,30)))
			_text(c, _t("%d left","剩余 %d 件") % _data.stock, badge.x, badge.y+15, 115, 16, PAPER)
		var fill: int = _data.bag.size()
		var left := w - 144 if pad else 18.0
		var y := 80.0 if pad else h - 77.0
		c.draw_style_box(_style(GOLD if fill == 10 else PAPER, 15, 2), Rect2(left, y, 128, 54))
		c.draw_texture_rect(CART, Rect2(left + 12, y + 9, 23, 23), false)
		_text(c, "%d / 10" % fill, left + 40, y + 20, 79, 20)
		for j in 10:
			c.draw_rect(Rect2(left + 10 + j * 11, y + 39, 9, 6), GREEN if j < fill else Color("b7d0c4"))
	if pad or _finger != -1:
		var center := _origin if _finger != -1 else Vector2(82, h - 86)
		c.draw_circle(center, 54, Color("103d4275"), true, -1, true)
		c.draw_arc(center, 54, 0, TAU, 48, PAPER, 3, true)
		c.draw_circle(center + stick * 29, 24, PAPER, true, -1, true)
	if not _data.guide.is_empty():
		var y := h - 52.0
		var x := w * .5
		if pad: y = h - 188
		elif _data.state=="shop" and not _data.stunned and w < 950: y = h - 124
		elif not _data.stunned and _data.state not in ["exit","loose"]: x -= 156 if _data.state == "shop" else 84
		c.draw_style_box(_style(PAPER, 17, 2), Rect2(x - 155, y - 21, 310, 42))
		_text(c, _data.guide, x - 144, y, 288, 17)


func _draw_card() -> void:
	var c := _card
	if _phase == "countdown":
		_text(c, _t("Get ready!", "准备开抢！"), 0, 18, 422, 38, PAPER, HORIZONTAL_ALIGNMENT_CENTER, 7)
		_text(c, str(_data.countdown), 0, 128, 422, 160, GOLD, HORIZONTAL_ALIGNMENT_CENTER, 16)
		c.draw_style_box(_style(PAPER, 24, 3), Rect2(0, 230, 422, 224))
		_text(c, _t("Your shopping list", "你的采购清单"), 16, 257, 390, 23)
		for i: int in _data.items.size():
			var id: int = _data.items[i]
			var x := 16 + 132 * (i % 3)
			var y := 280 + 82 * floori(i / 3.0)
			c.draw_style_box(_style(GOLD if i == 0 else TILE, 12), Rect2(x, y, 126, 75))
			if i == 0:
				c.draw_style_box(_style(RED, 9), Rect2(x + 64, y + 5, 52, 19))
				_text(c, _t("HOT", "抢购"), x + 64, y + 14, 52, 13, PAPER)
			c.draw_texture_rect(ICONS[id], Rect2(x + (12 if i == 0 else 25), y + 1, 48, 48), false)
			_text(c, "×%d" % _data.goals[i], x + 72, y + (36 if i == 0 else 24), 36, 19)
			_text(c, product(id), x + 4, y + 59, 118, 16)
		return
	if not opened and _phase != "results":
		var narrow := _root.size.x < 534 and _root.size.y < 762
		c.draw_set_transform(Vector2(14 if narrow else 24, -90), -.075, Vector2.ONE * (.81 if narrow else 1.0))
		c.draw_texture_rect(ORANGE, Rect2(0, -45, 87, 87), false)
		_text(c, "PipMart", 82, -3, 282, 78, PAPER, HORIZONTAL_ALIGNMENT_LEFT, 10)
		_text(c, "RUSH!", 182, 53, 194, 53, GOLD, HORIZONTAL_ALIGNMENT_CENTER, 8)
		c.draw_set_transform(Vector2.ZERO)
	c.draw_style_box(_style(PAPER, 26, 4), Rect2(Vector2.ZERO, c.size))
	for i in 15:
		var x := 16 + i * 26
		var color := Color("f25842") if i % 2 == 0 else Color("ffe8b9")
		c.draw_circle(Vector2(x + 13, 12), 13, color, true, -1, true)
		c.draw_rect(Rect2(x, 4, 26, 8), color)
	match _dialog:
		"list":
			_draw_list()
		"invite":
			_text(c, _t("Room ", "房间 ") + _data.code, 24, 90, 374, 32)
			_text(c, _t("Share this link to play together.", "把链接发给好友，点开就能加入房间。"), 24, 145, 374, 18, MUTED)
		"join":
			_text(c, _t("Join room","加入房间"), 24, 77, 374, 32)
			_text(c, _t("Enter a room code or paste an invite link.", "输入好友的房间码，或粘贴邀请链接。"), 24, 131, 374, 17, MUTED)
		"leaders", "loading":
			_text(c, _t("Fastest finishes", "全球通关用时榜"), 24, 53, 374, 27)
			_text(c, _t("Personal best · Fastest first", "每人取最快一次 · 用时越短排名越高"), 24, 83, 374, 16, MUTED)
			if _entries.is_empty() or _dialog == "loading":
				_text(c, "…" if _dialog == "loading" else _t("Finish your list to set a time", "结清全部清单，留下首个通关纪录"), 24, 205, 374, 20, MUTED)
			else:
				for i in range(_page*PER_PAGE,mini((_page+1)*PER_PAGE, _entries.size())):
					var entry: Dictionary = _entries[i]
					_rank(i, entry.name, _time_text(entry.ms), 116 + 32 * (i%PER_PAGE), entry.self)
				if _entries.size()>PER_PAGE:
					_text(c, "%d / %d" % [_page+1,ceili(float(_entries.size())/PER_PAGE)],145,346,132,16,MUTED)
		_:
			if _phase in ["menu", "connecting"]:
				_draw_home()
			elif _phase == "results":
				var title := _t("Time’s up!", "时间到！")
				if _data.auto: title = _t("Auto finish", "自动结算")
				elif _data.winner: title = _t("You win!", "你赢了！")
				elif _data.state=="done": title = _t("List complete!", "清单完成！")
				_text(c, title, 24, 79, 374, 36)
				for i in _data.scores.size():
					var entry: Dictionary = _data.scores[i]
					var suffix := _t(" · Offline"," · 掉线") if entry.offline else ("  ✓" if entry.complete else "")
					var value := _time_text(roundi(entry.finished*1000)) if entry.complete else str(entry.score)+_t(" pts"," 分")
					_rank(i, entry.name+suffix, value, 142 + 47 * i, entry.self)
				var status := _t("Round results", "本局成绩")
				if not _data.ended: status = _t("Other shoppers still playing", "等待其他选手完成") + "  ·  %ds" % _data.time
				elif _data.auto: status = _t("Three finished · paid items only", "已有 3 人完成 · 按已结账商品计分")
				_text(c, status, 24, 330, 374, 18, GREEN)
			else:
				_draw_lobby()


func _time_text(ms: int) -> String:
	return "%d:%02d.%03d" % [floori(ms/60000.0),floori(ms/1000.0)%60,ms%1000]


func _rank(index: int, title: String, value: String, y: int, mine: bool) -> void:
	_card.draw_style_box(_style(GOLD if mine else TILE, 9), Rect2(26, y - 15, 370, 30))
	_text(_card, str(index + 1), 32, y, 31, 18, RED if index == 0 else GREEN)
	_text(_card, title, 77, y, 209, 17, INK, HORIZONTAL_ALIGNMENT_LEFT)
	_text(_card, value, 287, y, 98, 18, INK, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_home() -> void:
	var c := _card
	_text(c, _t("Pick a shopper", "选择角色"), 28, 58, 224, 29, INK, HORIZONTAL_ALIGNMENT_LEFT)
	c.draw_style_box(_style(MINT, 17), Rect2(269, 40, 125, 36))
	_text(c, _t("1–4 players", "1–4 人"), 269, 58, 125, 18)
	_text(c, _t("90 seconds. Race to finish your list!", "90 秒内买齐清单，最快结账获胜！"), 22, 232, 378, 17, MUTED)


func _draw_lobby() -> void:
	var c := _card
	var members: Array = _data.members
	_text(c, _t("Party room", "等待房间"), 27, 57, 264, 27, INK, HORIZONTAL_ALIGNMENT_LEFT)
	_text(c, "%d / 4" % members.size(), 302, 57, 90, 23, GREEN, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 4:
		var x := 26 + (i % 2) * 190
		var y := 84 + floori(i / 2.0) * 70
		c.draw_style_box(_style(TILE, 15), Rect2(x, y, 180, 61))
		if i >= members.size():
			_text(c, _t("+  Open", "+  空位"), x, y + 30, 180, 17, MUTED)
			continue
		var p: Dictionary = members[i]
		c.draw_circle(Vector2(x + 28, y + 30), 23, SEATS[i], true, -1, true)
		_picker.portrait(c,p.get("skin",i),Rect2(x+5,y+7,46,46),true)
		_text(c, p.name, x + 57, y + 18, 112, 16, INK, HORIZONTAL_ALIGNMENT_LEFT)
		var role := _t("Host", "房主") if p.host else _t("Guest", "好友")
		if p.self: role += _t(" · You", " · 你")
		_text(c, role, x + 57, y + 42, 112, 14, GREEN, HORIZONTAL_ALIGNMENT_LEFT)


func _draw_list() -> void:
	var c := _card
	_text(c, _t("Shopping list", "采购清单"), 26, 55, 370, 28)
	_text(c, _t("Item", "商品"), 24, 96, 140, 15, MUTED)
	_text(c, _t("Aisle", "分区"), 161, 96, 101, 15, MUTED)
	_text(c, _t("Paid", "已结"), 266, 96, 68, 15, MUTED)
	_text(c, _t("Cart", "车内"), 332, 96, 65, 15, MUTED)
	for i: int in _data.items.size():
		var id: int = _data.items[i]
		var zone := MAP.zone_of(id)
		var y := 128 + 38 * i
		var need: int = _data.left[id]
		var have: int = _data.bag.count(id)
		var goal: int = _data.goals[i]
		if i == 0:
			c.draw_style_box(_style(Color("ffe9a1"), 10), Rect2(15, y - 18, 392, 36))
			c.draw_style_box(_style(RED, 7), Rect2(58, y + 2, 47, 15))
			_text(c, _t("HOT", "抢购"), 58, y + 9, 47, 12, PAPER)
		c.draw_texture_rect(ICONS[id], Rect2(20, y - 17, 34, 34), false)
		_text(c, product(id), 58, y - 7 if i == 0 else y, 110, 16, INK, HORIZONTAL_ALIGNMENT_LEFT)
		_text(c, MAP.ZONES[zone] if _zh else MAP.EN_ZONES[zone], 169, y, 93, 15, MUTED)
		_text(c, "%d / %d" % [goal - need,goal], 266, y, 68, 18, GREEN if not need else INK)
		if have: c.draw_style_box(_style(GOLD if have > need else MINT, 9), Rect2(345, y - 12, 41, 24))
		_text(c, str(have), 332, y, 65, 16, RED if have > need else INK)
	_text(c, _t("WASD Move   Shift Dash   F Find   E Use   Tab List", "WASD 移动   Shift 冲刺   F 寻货   E 交互   Tab 清单"), 27, 351, 368, 15, GREEN)


