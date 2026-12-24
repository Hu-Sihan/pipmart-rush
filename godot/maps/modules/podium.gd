extends SubViewportContainer

const Shopper = preload("res://shopper_model.gd")
const GESTURES := [&"idle", &"jump", &"emote-yes", &"interact-right", &"emote-no"]

@onready var _steps: Array[Node3D] = [$Studio/Stage/Winner, $Studio/Stage/Second, $Studio/Stage/Third, $Studio/Stage/Fourth]
@onready var _camera: Camera3D = $Studio/Camera
var _count := 0
var _font := FontVariation.new()


func _ready() -> void:
	_font.base_font = preload("res://ui/fredoka.ttf")
	_font.fallbacks = [preload("res://ui/noto-sc-ui.ttf"), ThemeDB.fallback_font]
	resized.connect(_frame)


func setup(rows: Array) -> void:
	_count = mini(rows.size(), _steps.size())
	for i in _steps.size():
		var step := _steps[i]
		step.visible = i < _count
		if not step.visible: continue
		var row: Dictionary = rows[i]
		var rank := clampi(row.rank, 0, 4)
		_caption(step.get_node("Name"), row.name)
		_caption(step.get_node("Result"), row.result)
		step.get_node("Number").text = str(rank) if rank else "–"
		if not rank:
			for part in ["Plinth", "Cap"]:
				var mesh: MeshInstance3D = step.get_node(part)
				var paint := mesh.material_override.duplicate() as StandardMaterial3D
				paint.albedo_color = Color("89a6a7")
				mesh.material_override = paint
			step.get_node("Result").modulate = Color("cbdfdb")
		var spot: Marker3D = step.get_node("Spot")
		var actor := spot.get_child(0) as Node3D
		var skin := clampi(row.skin, 0, Shopper.MODELS.size()-1)
		if actor.scene_file_path != Shopper.MODELS[skin].resource_path:
			actor.free()
			actor = Shopper.character(skin)
			spot.add_child(actor)
		_celebrate(actor, rank)
	$Studio/Stage/Confetti.emitting = _count > 0 and rows[0].rank > 0
	$Studio/Stage/Ribbons.emitting = $Studio/Stage/Confetti.emitting
	_frame()


func _caption(label: Label3D, value: String) -> void:
	label.font = _font
	label.text = value.left(10).strip_edges().replace("\n", " ")
	if value.length() > 10: label.text += "…"
	var width := _font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x
	label.pixel_size = minf(0.0084, 2.91 / maxf(width, 1.0))


func _celebrate(actor: Node3D, rank: int) -> void:
	var player: AnimationPlayer = actor.find_children("*", "AnimationPlayer")[0]
	player.play(&"idle")
	if not rank: return
	var action: StringName = GESTURES[rank]
	assert(player.has_animation(action))
	var dance := actor.create_tween().set_loops()
	dance.tween_callback(player.play.bind(action, 0.09))
	dance.tween_interval(player.get_animation(action).length)
	dance.tween_callback(player.play.bind(&"idle", 0.14))
	dance.tween_interval(0.73 + 0.28 * rank)


func _frame() -> void:
	if _count == 0 or size.y <= 0 or size.x <= 0: return
	var aspect := size.aspect()
	var split := aspect < 1.0 and _count > 2
	var width := 3.28 * (2 if split else _count) + 1.8
	var span := maxf(17.4 if split else 9.55, width / aspect)
	var distance := span * 0.5 / tan(deg_to_rad(_camera.fov) * 0.5)
	_camera.position = Vector3(0, 1.33, 0) + _camera.basis.z * distance
	for part in [$Studio/Stage/Dais, $Studio/Stage/Gilt, $Studio/Stage/Floor]:
		part.visible = not split
	for i in _count:
		var step := _steps[i]
		var column := i
		if _count > 2 and not split and i < 2: column = 1 - i
		var x := (column - (_count - 1) * 0.5) * 3.28
		var y := 0.0
		if split:
			x = 0.0 if _count == 3 and i == 2 else (i % 2 - 0.5) * 3.28
			y = 3.0 if i < 2 else -3.2
		step.position = Vector3(x, y, 0)
		step.get_node("Spot").rotation.y = -x * 0.049
