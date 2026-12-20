extends Camera3D

const FRAME := Vector2(62.5, 45.0)
const PAN_LIMIT := Vector3(28, 0, 21)
const MIN_HEIGHT := 10.0
const HOME_YAW := 0.2
const PAN_SPEED := 1.25

@onready var _home := position
@onready var _full_height := size
var _rng := RandomNumberGenerator.new()
var _floor := PackedVector2Array()
var _frame := Vector2.ZERO
var _center := Vector2.ZERO
var _previous := Vector2.ZERO
var _destination := Vector2.ZERO
var _speed := PAN_SPEED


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


func pan_home(delta: float) -> void:
	if _floor.is_empty():
		var outline := $"../Floor/Footprint" as CollisionPolygon3D
		for vertex in outline.polygon:
			var point := outline.transform * Vector3(vertex.x,vertex.y,0)
			_floor.append(Vector2(point.x,point.z))
		_rng.randomize()
	var screen := get_viewport().get_visible_rect().size
	if screen.x<=0 or screen.y<=0: return
	rotation = Vector3(-1.15,HOME_YAW,0)
	var aspect := screen.x/screen.y
	size = minf(16.5,24.0/aspect)
	var frame := Vector2(size*aspect,size/basis.z.y)
	if not frame.is_equal_approx(_frame):
		_frame = frame
		_center = Vector2.ZERO
		_destination = _next_stop()
	if _center == _destination:
		_destination = _next_stop()
		_speed = 0.0
	delta = minf(delta,0.1)
	_speed = minf(_speed+delta*2.5,PAN_SPEED)
	var braking := sqrt(5.0*_center.distance_to(_destination))
	_center = _center.move_toward(_destination,delta*minf(_speed,braking))
	position = Vector3(_center.x,0,_center.y) + basis.z*64.0


# Check the full strip swept by the tilted viewport so it can't cut across
# the concave entrance. This only runs at a turn or after a resize.
func _fits(corners: PackedVector2Array, offset: Vector2) -> bool:
	var sweep := corners.duplicate()
	for point in corners: sweep.append(point+offset)
	return Geometry2D.clip_polygons(Geometry2D.convex_hull(sweep),_floor).is_empty()


func _next_stop() -> Vector2:
	var corners := PackedVector2Array()
	for sign_xy in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		corners.append(_center+(_frame*sign_xy*0.5).rotated(-HOME_YAW))
	# At a deep concave corner the only way out may be back along our last path.
	var direction := Vector2.RIGHT if _center.is_zero_approx() else _center.direction_to(_previous)
	for attempt in 16:
		var candidate := Vector2.from_angle(_rng.randf_range(0,TAU))
		if _fits(corners,candidate*4.0):
			direction = candidate
			break
	_previous = _center
	var low := 0.0
	var high := 64.0
	while high-low>0.025:
		var mid := (low+high)*0.5
		if _fits(corners,direction*mid): low = mid
		else: high = mid
	assert(low>0.05 and not direction.is_zero_approx())
	return _center+direction*(low-0.04)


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
