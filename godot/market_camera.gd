extends Camera3D

const FRAME := Vector2(62.5, 45.0)
const PAN_LIMIT := Vector3(28, 0, 21)
const MIN_HEIGHT := 10.0

@onready var _home := position
@onready var _full_height := size


func _ready() -> void:
	assert(projection == PROJECTION_ORTHOGONAL and keep_aspect == KEEP_HEIGHT)
	get_viewport().size_changed.connect(_fit_view)
	_fit_view()


func _fit_view() -> void:
	var screen := get_viewport().get_visible_rect().size
	if screen.x <= 0 or screen.y <= 0:
		return
	var fraction := size / _full_height
	_full_height = maxf(FRAME.y, FRAME.x * screen.y / screen.x)
	size = maxf(MIN_HEIGHT, fraction * _full_height)


func _pan(offset: Vector2) -> void:
	# Compensate for the camera tilt so a vertical drag follows the floor.
	var down := basis.x.cross(Vector3.UP) / basis.z.y
	position = (position + basis.x * offset.x + down * offset.y).clamp(
		_home - PAN_LIMIT, _home + PAN_LIMIT
	)


func _process(delta: float) -> void:
	var motion := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	motion.x += int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A))
	motion.y += int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W))
	if not motion.is_zero_approx():
		_pan(motion.limit_length() * size * 0.55 * delta)


func _unhandled_input(event: InputEvent) -> void:
	var screen := get_viewport().get_visible_rect().size
	if event is InputEventKey and event.pressed and event.keycode == KEY_HOME:
		position = _home
		size = _full_height
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		_pan(-event.relative * size / screen.y)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			return
		var step := 1.0 / 1.2 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.2
		var previous := size
		size = clampf(size * step, MIN_HEIGHT, _full_height)
		_pan((event.position - screen * 0.5) * (previous - size) / screen.y)
