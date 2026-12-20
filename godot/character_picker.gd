extends Control

signal chosen(index: int)

const Model = preload("res://shopper_model.gd")
const NAMES := ["Mochi", "Pip", "Bao", "Kiki"]
const TINTS := [Color("ffd8bd"),Color("c2e7ff"),Color("ffebad"),Color("e4d4ff")]
const TILE := Vector2(84,116)
const CELL := Vector2i(224,264)
var selected := -1
var _stage := SubViewport.new()
var _buttons: Array[BaseButton] = []
var _font: Font


func setup(font: Font) -> void:
	_font = font
	size = Vector2(368,TILE.y)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Share one transparent render across all four buttons and the lobby portraits.
	_stage.size = Vector2i(CELL.x*NAMES.size(),CELL.y)
	_stage.own_world_3d = true
	_stage.transparent_bg = true
	_stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_stage)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.48
	camera.position = Vector3(0,1.94,6)
	camera.rotation.x = -0.135
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff9f3")
	env.ambient_light_energy = 0.56
	camera.environment = env
	_stage.add_child(camera)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-0.65,-0.48,0)
	light.light_energy = 0.68
	_stage.add_child(light)
	for i in NAMES.size():
		var actor := Model.character(i)
		actor.position.x = (i-1.5) * camera.size * CELL.x/CELL.y
		actor.rotation.y = 0.22 if i<2 else -0.22
		_stage.add_child(actor)
		var anim: AnimationPlayer = actor.find_children("*","AnimationPlayer")[0]
		anim.play(&"idle")
		anim.advance(i*0.31)
		var b := BaseButton.new()
		b.name = NAMES[i]
		b.accessibility_name = NAMES[i]
		b.size = TILE
		b.position.x = roundf(i*(size.x-TILE.x)/3)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(func(): chosen.emit(i))
		b.draw.connect(_tile.bind(i))
		_buttons.append(b)
		add_child(b)


func lock(disabled: bool) -> void:
	for b in _buttons: b.disabled = disabled


func select(index: int) -> void:
	if selected==index: return
	selected = index
	for b in _buttons: b.queue_redraw()
	var active := _buttons[index]
	active.pivot_offset = TILE*0.5
	var bounce := active.create_tween()
	bounce.tween_property(active,"scale",Vector2(1.07,1.07),0.09)
	bounce.tween_property(active,"scale",Vector2.ONE,0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func portrait(c: Control, index: int, rect: Rect2, head := false) -> void:
	var region := Rect2(index*CELL.x,0,CELL.x,CELL.y)
	if head: region = Rect2(region.position+Vector2(28,15),Vector2(168,168))
	c.draw_texture_rect_region(_stage.get_texture(),rect,region)


func _tile(i: int) -> void:
	var b := _buttons[i]
	var active := i==selected
	var hover := b.is_hovered() or b.has_focus()
	var bg := StyleBoxFlat.new()
	bg.bg_color = Model.GOLD if active else TINTS[i].lightened(0.15 if hover else 0.0)
	bg.set_corner_radius_all(15)
	bg.set_border_width_all(3 if active or hover else 1)
	bg.border_color = Model.INK if active or hover else TINTS[i].darkened(0.12)
	bg.shadow_color = Model.INK if active else TINTS[i].darkened(0.18)
	bg.shadow_size = 1
	bg.shadow_offset = Vector2(0,3)
	b.draw_style_box(bg,Rect2(Vector2.ZERO,TILE))
	b.draw_set_transform(Vector2(42,81),0,Vector2(1,0.22))
	b.draw_circle(Vector2.ZERO,25,Color("143f4736"),true,-1,true)
	b.draw_set_transform(Vector2.ZERO)
	portrait(b,i,Rect2(5,-1,74,87))
	b.draw_string(_font,Vector2(0,104),NAMES[i],HORIZONTAL_ALIGNMENT_CENTER,TILE.x,16,Model.INK)
	if active:
		b.draw_circle(Vector2(72,11),12,Model.INK,true,-1,true)
		b.draw_polyline(PackedVector2Array([Vector2(66,11),Vector2(71,15),Vector2(78,7)]),Color.WHITE,3,true)
