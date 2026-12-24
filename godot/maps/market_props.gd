extends Node3D

const Samples = preload("res://maps/sample_items.gd")
const Icons = preload("res://shopping_ui.gd").ICONS
const Zone = preload("res://maps/zone_d.gd")
const Race = preload("res://race.gd")
var signs := []
var tables := []
var props := {}
var handbaskets := []
var _world
var _unit := 1.0


func setup(world, race) -> void:
	_world = world
	_unit = 1.6 if race.fixed_store else 1.0
	var white: Texture2D = world._icon('<circle cx="32" cy="32" r="28" fill="#fff9e6" stroke-width="3"/>')
	var special: Texture2D = world._icon('<circle cx="32" cy="32" r="28" fill="#ffdf74" stroke="#99462f" stroke-width="4"/>')
	if race.fixed_store:
		for shelf in Race.shelves:
			var top := 1.1
			for at in race.positions[shelf.slot]:top = maxf(top,at.y)
			var center := Vector3(shelf.center.x,top+.55,shelf.center.y)
			var plate := _badge(center,shelf.item,special if Race.contested.has(shelf.item) else white)
			plate.slot = shelf.slot
		for i in 4:
			var stack := _basket(self)
			stack.position = Vector3(race.BASKET.x,.04+i*.10,race.BASKET.y)
	else:
		for part in race.sections:
			var node: Node3D = part.node
			var zone: Dictionary = part.zone
			var top: float = node.get_node("Collision/HitBox37").shape.size.y
			var column: float = zone.start+(zone.config.width-1)*0.5
			var mid: float = (column+0.5)*2.0*node._half_length/node.length-node._half_length
			var at := node.transform*Vector3(mid,top+0.29,zone.side*node._half_depth*0.75)
			var plate := _badge(at,part.item,special if zone.config.total>=0 else white)
			plate.zone = zone
			plate.node = node
	for station in race.market.stations:
		var icon: Sprite3D = world._marker(self,Samples.icon(0),0.56*_unit)
		icon.no_depth_test = true
		icon.render_priority = 6
		tables.append(icon)
	for shopper in world._shoppers:handbaskets.append(_basket(shopper))


func _basket(parent: Node3D) -> MeshInstance3D:
	var basket := MeshInstance3D.new()
	basket.mesh = Zone.mesh("d_basket")
	basket.scale = Vector3.ONE*(0.42*_unit/basket.mesh.get_aabb().size.x)
	parent.add_child(basket)
	return basket


func _badge(at: Vector3, item: int, ring: Texture2D) -> Dictionary:
	var badge: Sprite3D = _world._marker(self,ring,0.49*_unit)
	badge.position = at
	badge.no_depth_test = true
	badge.render_priority = 4
	var icon: Sprite3D = _world._marker(badge,Icons[item],0.335*_unit)
	icon.no_depth_test = true
	icon.render_priority = 5
	icon.show()
	var mark := {"plate":badge,"item":item,"icon":icon}
	signs.append(mark)
	return mark


func _labels(g: Dictionary, p: Dictionary, race, intro: bool) -> void:
	var inside: bool = not intro and not p.get("outdoors",false) and p.phase!="done"
	var at := Vector3(p.x,0,p.z)
	for mark in signs:
		var badge: Sprite3D = mark.plate
		var delta := at-badge.position
		var dist := Vector2(delta.x,delta.z).length()/_unit
		badge.visible = inside and dist<3.45
		if not badge.visible:continue
		var stock: int
		if race.fixed_store:
			stock = race.stock(mark.slot)
		else:
			var rack: Node3D = mark.node
			if rack.back and delta.dot(rack.basis.z)*mark.zone.side<=0:
				badge.hide()
				continue
			stock = mark.zone.remaining
		var factor := clampf((3.45-dist)*1.6,0.0,1.0)
		badge.modulate.a = factor
		mark.icon.modulate.a = factor if stock>0 else factor*0.24
		badge.scale = Vector3.ONE*(1.12 if p.focus_item==mark.item else 0.92)
	for i in tables.size():
		var station: Dictionary = race.market.stations[i]
		var token: Sprite3D = tables[i]
		token.visible = inside and station.item>=0
		if not token.visible:continue
		token.texture = Samples.icon(station.item)
		if race.fixed_store:
			token.position = Vector3(station.at.x,2.5,station.at.y)
		else:
			token.position = station.node.position+Vector3.UP*(1.96*station.node.scale.y+0.28)
		token.position.y += 0.055*sin(g.t*3.0+i)


func _moving_items(race, t: float) -> void:
	var active := {}
	for obj in race.market.shots+race.market.drops+race.market.hazards:
		var id: int = obj.id
		active[id] = true
		if not props.has(id):
			if obj.has("kind"):
				var effect := Zone.visual(obj.kind)
				add_child(effect)
				effect.set_process(false)
				effect.scale = Vector3.ONE*0.72
				props[id] = effect
			else:
				var prop := MeshInstance3D.new()
				add_child(prop)
				if obj.item<0:
					var ball := SphereMesh.new()
					ball.radius = 0.086
					ball.height = 0.172
					var paint := StandardMaterial3D.new()
					paint.albedo_color = Color("ff8a33")
					ball.material = paint
					prop.mesh = ball
				props[id] = prop
		var node: Node3D = props[id]
		var pos := Vector3(obj.pos.x,0.02,obj.pos.y)
		if obj.has("kind"):
			node.position = pos
			node.advance(t-obj.from)
			continue
		if not obj.has("until"):
			pos.y += 0.48 if obj.item<0 else 0.26+0.52*sin(PI*obj.left/obj.range)
		else: pos.y += 0.055+0.035*sin(t*4.0+id)
		if obj.item<0:node.position = pos
		else:_world._stalls.show_item(node,obj.item,pos,1.15*_unit)
	for id in props.keys():
		if not active.has(id):
			props[id].queue_free()
			props.erase(id)


func draw(g: Dictionary, me: int, race, intro: bool) -> void:
	_labels(g,g.p[maxi(0,me)],race,intro)
	_moving_items(race,g.t)
	for p in g.p:
		var shopper = _world._shoppers[p.i]
		var basket: MeshInstance3D = handbaskets[p.i]
		basket.visible = p.basket and shopper.cart.visible
		if not basket.visible:continue
		shopper.cart.hide()
		basket.position = shopper.cart.position
		if p.phase!="loose":
			var side := Vector2(p.face).orthogonal()*0.22
			basket.position += Vector3(side.x,0.37,side.y)*_unit
			basket.rotation.y = -Vector2(p.face).angle()-PI*0.5
		else:basket.rotation = shopper.cart.rotation
