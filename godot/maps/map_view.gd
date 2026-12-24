extends "res://race_view.gd"

const Rules = preload("res://maps/map_rules.gd")
const Shelf = preload("res://maps/modules/shelf_stock.gd")
const GlassDoor = preload("res://maps/modules/glass_door.gd")
var _doors: Array[GlassDoor] = []
var _roof: Node3D


func setup(store: Node3D, race) -> void:
	_roof = store.get_node_or_null("Roof")
	for door in store.get_node("Doors").get_children():
		if door is GlassDoor: _doors.append(door)
	# The prefabs own their live stock. Reuse their meshes without creating
	# another cart queue, initializing a fixed set of tills or loading a store.
	assert(not race.stacks.is_empty() and not Shelf._meshes.is_empty())
	var cart := race.stacks[0].get_node("Carts/Cart_01").find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	add_child(_rack)
	add_child(_stalls)
	_rack.mesh = cart.mesh
	_stalls.setup_products(Shelf._meshes)
	_setup_shoppers()
	for shopper in _shoppers:
		shopper.fit_to_grid(Rules.DIAMETER, race.speed_factor, cart.material_override)
	_make_markers(race)


func draw(g: Dictionary, me: int, dt: float, race, intro: bool, guide: Dictionary = {}) -> void:
	_draw_shoppers(g, me, dt, race, intro, guide)
	if race.gadgets:
		for p in g.p:
			var shopper = _shoppers[p.i]
			var jump := sin(PI*clampf((p.jump-g.t)/0.42,0,1))*0.52
			shopper.avatar.position.y += jump
			if p.phase=="shop": shopper.cart.position.y += jump
			shopper.avatar.rotation.y = TAU*clampf((p.spin-g.t)/0.43,0,1)
			shopper.avatar.rotation.z = 0.055*sin(g.t*48) if g.t<p.frozen else 0.0
	if race.delivery:
		if _roof: _roof.visible = g.p[me].outdoors
		for p in g.p:
			if not race.participating(p): continue
			race.delivery.draw(p,_shoppers[p.i],dt)
	for door in _doors:
		var occupied := false
		for shopper in _shoppers:
			if not shopper.visible: continue
			if door.senses(shopper.avatar.position) or (shopper.cart.visible and door.senses(shopper.cart.position)):
				occupied = true
				break
		door.advance(dt,occupied)
