extends Node3D

const Model = preload("res://shopper_model.gd")
const Rack = preload("res://cart_rack.gd")
const Stalls = preload("res://stalls.gd")
const Race = preload("res://race.gd")

var avatar := Model.new()
var cart := Node3D.new()
var _rack: Rack
var _stalls: Stalls
var _cargo: Array[MeshInstance3D] = []
var _flying := MeshInstance3D.new()
var _flash: MeshInstance3D
var _dash := Node3D.new()
var _speed_factor := 1.0

# Keep cargo slots in cart-local units while the simulation runs in map metres.
func fit_to_grid(width: float, speed_factor: float, finish: Material) -> void:
	_speed_factor = speed_factor
	avatar.scale = Vector3.ONE * (width / (2.0 * Model.FOOT_RADIUS))
	_dash.scale = avatar.scale
	var chassis := cart.get_child(0) as MeshInstance3D
	chassis.material_override = finish
	cart.scale = Vector3.ONE * (width / (_rack.mesh.get_aabb().size.z * Rack.SCALE))
	# A small status light on the scanner replaces the full-width scan strip.
	_flash.scale = Vector3(0.13, 0.7, 0.43)


func setup(index: int, rack: Rack, stalls: Stalls) -> void:
	_rack = rack
	_stalls = stalls
	add_child(avatar)
	avatar.setup(index)
	add_child(cart)
	var chassis := MeshInstance3D.new()
	chassis.mesh = rack.mesh
	chassis.scale = Vector3.ONE * Rack.SCALE
	cart.add_child(chassis)
	for i in Race.CAPACITY:
		var slot := MeshInstance3D.new()
		cart.add_child(slot)
		_cargo.append(slot)
	add_child(_flying)
	_flash = Model.block(self, Color.WHITE, Vector3.ZERO, Vector3(0.78, 0.04, 0.23))
	add_child(_dash)
	for side in [-1, 1]:
		var streak := CylinderMesh.new()
		streak.top_radius = 0.0
		streak.bottom_radius = 0.06
		streak.height = 1.55
		streak.radial_segments = 6
		Model.mark(_dash, streak, Model.GOLD, Vector3(0.42 * side, 0.46, 0.84)).rotation.x = PI/2


func draw(g: Dictionary, p: Dictionary, dt: float, local: bool, item: Dictionary) -> void:
	# Simulation owns the two poses. No second physics body or prediction runs here.
	avatar.dress(p.skin)
	var at := Vector3(p.x, 0, p.z)
	var basket := Vector3(p.cx, 0, p.cz)
	var velocity := Vector3(p.vx, 0, p.vz)
	var distance := at.distance_to(avatar.position)
	var speed := 0.0 if distance > 1.6 * _speed_factor or dt <= 0 else minf(velocity.length() * 2, distance / dt)
	var detached: bool = p.phase == "loose"
	var pushing: bool = p.phase in ["shop", "docking", "locked", "scan"]
	cart.visible = pushing or detached
	avatar.position = at
	avatar.pointer.visible = local and p.phase not in ["docking","locked"] and not p.stun
	avatar.pointer.position.y = 2.56 + 0.10 * sin(g.t * 6.0)
	avatar.move(basket - at if pushing else velocity, speed / _speed_factor, pushing, p.phase == "exit" and p.get("parcels",1)>0, dt, p.stun)
	_dash.visible = p.phase == "shop" and not p.stun and p.dash > 0
	_flying.visible = not item.is_empty()
	_flash.visible = _flying.visible and item.kind != "scan"
	if not cart.visible:
		return

	cart.position = basket
	cart.rotation.y = p.cart_yaw if detached else atan2(at.z - basket.z, basket.x - at.x)
	var kick := Vector2(p.cvx,p.cvz).length() / (Race.KICK_SPEED * _speed_factor)
	cart.position.y += cart.scale.x * 1.8*kick*(1.0-kick)
	cart.rotation.z = -0.22*sin(TAU*kick)
	if _dash.visible:
		_dash.position = at
		_dash.rotation.y = atan2(at.x - basket.x, at.z - basket.z)
		_dash.scale.z = avatar.scale.x * clampf(p.dash * 15, 0.01, 1.0)
	# Derive pickup arcs from the same event clock as the queue and scanner.
	var slot: int = p.bag.size() - 1
	var flights := {}
	for i in range(g.events.size() - 1, -1, -1):
		var ev: Dictionary = g.events[i]
		var age: float = g.t - ev.t
		if age >= Rack.TRAVEL:
			break
		if ev.i != p.i:
			continue
		var u := smoothstep(0.0, Rack.TRAVEL, age)
		if ev.kind == "take" and p.phase == "shop":
			var origin: Vector3 = ev.origin if ev.has("origin") else _rack.front(ev.val)
			cart.position = origin.lerp(basket, u) + Vector3.UP * (0.52 * cart.scale.x * sin(PI*u))
			cart.rotation.y = lerp_angle(ev.get("yaw", PI/2), cart.rotation.y, u)
		elif slot >= 0 and ev.kind == "pick" and p.phase == "shop":
			var source := _stalls.origin(p.sources[slot])
			flights[slot] = cart.to_local(source).lerp(_slot(slot), u) + Vector3.UP * (0.62 * sin(PI*u))
			slot -= 1

	for i in _cargo.size():
		var model := _cargo[i]
		model.visible = i < p.bag.size() and not (i == 0 and item.get("kind") == "scan")
		if model.visible:
			_stalls.show_item(model, p.bag[i], flights.get(i, _slot(i)))

	if _flying.visible:
		_stalls.show_item(_flying, item.item, Vector3(item.x, item.y, item.z), 2.1 * item.scale * cart.scale.x)
	if _flash.visible:
		_flash.position = item.get("scanner", Vector3(0.85 + 3.8*p.register, 1.32, Race.CHECKOUT_Z))
		_flash.material_override.albedo_color = Color("ff5136") if item.kind == "returned" else Color("48ffc4")


func _slot(i: int) -> Vector3:
	return Vector3((i % 3 - 1) * 0.303 + 0.08, 0.76 + floorf(i / 6.0) * 0.23, (floori(i / 3.0) % 2 - 0.5) * 0.296)
