extends Node3D

const Rack = preload("res://cart_rack.gd")
const Stalls = preload("res://stalls.gd")
const Shopper = preload("res://shopper.gd")
const Model = preload("res://shopper_model.gd")
const MINT := Color("69ffca")
const CREAM := Color("fff1cd")

var occlusion := preload("res://occlusion.tscn").instantiate()
var _rack := Rack.new()
var _stalls := Stalls.new()
var _shoppers: Array[Shopper] = []
var _pad: Node3D
var _guide: Sprite3D
var _recover: Sprite3D
var _tills: Array[Sprite3D] = []
var _rings: Array[Sprite3D] = []
var _locks: Array[Sprite3D] = []


func setup(store: Node3D, race) -> void:
	add_child(_rack)
	add_child(_stalls)
	_rack.setup(store)
	_stalls.setup(store, race)
	_setup_shoppers()
	_pad = Node3D.new()
	_make_pad()
	_make_exit()
	_make_markers(race)


func _setup_shoppers() -> void:
	# The session already interpolates the player, cart and camera together.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for i in 4:
		var shopper := Shopper.new()
		shopper.name = "Shopper%d" % (i+1)
		_shoppers.append(shopper)
		add_child(shopper)
		shopper.setup(i, _rack, _stalls)
		shopper.hide()
	add_child(occlusion)


func draw(g: Dictionary, me: int, dt: float, race, intro: bool, guide: Dictionary = {}) -> void:
	_rack.draw(g)
	_stalls.sync(g.taken)
	_pad.hide()
	var stall := {}
	var show_tills := false
	if not intro and me >= 0 and race.active(g.p[me]):
		var player: Dictionary = g.p[me]
		stall = race.nearby(player)
		if player.phase == "wait" and stall.has("x") and stall.has("z"):
			_pad.position = Vector3(stall.x, 0.09, stall.z)
			_pad.scale = Vector3.ONE * (1.0 + 0.05 * sin(g.t*6.0))
			_pad.show()
		show_tills = player.phase == "shop" and not player.stun and not player.bag.is_empty()
	_stalls.highlight(stall)
	_draw_shoppers(g, me, dt, race, intro, guide)
	var busy := 0
	var time := Time.get_ticks_msec() * 0.001
	for p in g.p:
		if race.active(p) and p.phase in ["locked","scan"]:
			busy |= 1 << int(p.register)
	for i in _tills.size():
		_tills[i].visible = show_tills and (busy & (1 << i)) == 0
		_tills[i].position.y = 1.9 + 0.24*sin(time*4.6 - i*0.42)


func _draw_shoppers(g: Dictionary, me: int, dt: float, race, intro: bool, guide: Dictionary) -> void:
	_guide.hide()
	_recover.hide()
	var time := Time.get_ticks_msec() * 0.001
	for p in g.p:
		var shopper := _shoppers[p.i]
		shopper.visible = race.active(p)
		var lock := _locks[p.i]
		var ring := _rings[p.i]
		lock.visible = shopper.visible and not intro and p.phase in ["docking","locked"]
		ring.visible = lock.visible
		if not shopper.visible:
			continue
		var local: bool = p.i == me and not intro
		shopper.draw(g, p, dt, local, race.checkout_item(p))
		var size := shopper.avatar.scale.x
		if lock.visible:
			if race.fixed_store:
				var lift := size*((3.22 if local else 4.28)+0.13*sin(time*6.0))
				lock.position = shopper.avatar.position + Vector3.UP*lift
			else:
				lock.global_position = shopper.avatar.head_position()
			ring.position = shopper.avatar.position.lerp(shopper.cart.position,0.5) + Vector3.UP*0.09
			ring.rotation.y = time*0.85
			ring.scale = Vector3.ONE*(1.0+0.045*sin(time*7.0))
		if not local:
			continue
		if p.phase == "loose":
			_recover.position = shopper.cart.position + Vector3.UP*size*(2.83+0.2*sin(time*6.5))
			_recover.show()
		elif p.phase == "shop" and not p.stun and not guide.is_empty():
			var center := shopper.avatar.position.lerp(shopper.cart.position,0.32)
			var dir := center.direction_to(Vector3(guide.x,0,guide.z))
			var pulse := sin(time*7.0)
			_guide.position = center + size*(dir*(1.82+0.16*pulse) + Vector3.UP*0.11)
			_guide.rotation.y = atan2(-dir.x,-dir.z)
			_guide.scale = Vector3.ONE*size*(1.0+0.065*pulse)
			_guide.visible = not dir.is_zero_approx()


func _icon(paths: String) -> ImageTexture:
	var image := Image.new()
	var error := image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="192" height="192" viewBox="0 0 64 64" stroke="#113d42" stroke-width="5" stroke-linecap="round" stroke-linejoin="round">' + paths + '</svg>')
	assert(error == OK)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _marker(parent: Node3D, texture: Texture2D, width: float, ground := false) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = texture
	sprite.pixel_size = width / texture.get_width()
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if ground: sprite.rotation.x = -PI/2
	else: sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.hide()
	parent.add_child(sprite)
	return sprite


func _make_markers(race) -> void:
	var arrow := '<path fill="%s" d="M32 5L59 38L43 35V57H21V35L5 38Z"/><path fill="none" stroke="#fff9e6" stroke-width="4" d="M21 28L32 15L39 23"/>'
	_guide = _marker(self,_icon(arrow % "#ffcf42"),1.36,true)
	_guide.no_depth_test = true
	var pin := _icon('<path fill="#ff784b" d="M32 60L24 49A23 23 0 1 1 40 49Z"/><path stroke="#fff9e6" stroke-width="4" fill="none" d="M17 17H22L26 32H41L45 21H24"/><path stroke="#fff9e6" d="M29 39h.1M39 39h.1"/>')
	_recover = _marker(self,pin,1.4 * _shoppers[0].avatar.scale.x)
	_recover.no_depth_test = true
	if race.fixed_store:
		var down := _icon(arrow % "#69ffca")
		for i in 6:
			var marker := _marker(self,down,1.28)
			marker.position = Vector3(race._lane_x(i),1.9,race.CHECKOUT_Z)
			marker.flip_v = true
			_tills.append(marker)
	var lock := _icon('<path fill="none" stroke-width="9" d="M18 30V20a14 14 0 1 1 28 0V30"/><path fill="none" stroke="#fff9e6" stroke-width="3" d="M18 25V20a14 14 0 1 1 28 0V25"/><rect x="10" y="25" width="44" height="34" rx="7" fill="#ffcf42"/><path d="M32 39V48"/><circle cx="32" cy="39" r="3"/>')
	var ring := _icon('<circle fill="none" cx="32" cy="32" r="27" stroke-width="8"/><circle fill="none" cx="32" cy="32" r="27" stroke="#ffcf42" stroke-dasharray="10.2 11"/>')
	var star := _icon('<path fill="#ffda32" d="M32 3L40 21L61 24L46 38L50 59L32 49L14 59L18 38L3 24L24 21Z"/>')
	for shopper in _shoppers:
		var badge := _marker(shopper,lock,1.05 * shopper.avatar.scale.x)
		if not race.fixed_store:
			# 广告牌沿画面竖直方向抬高，间距不受车头朝向和俯视角影响。
			badge.offset.y = lock.get_height()*1.05
			badge.no_depth_test = true
		_locks.append(badge)
		_rings.append(_marker(shopper,ring,3.32 * race.handle / Model.Race.REACH,true))
		for i in 3:
			var spark := _marker(shopper.avatar.stars,star,0.54)
			spark.position = Vector3(0.68,0.11*i,0).rotated(Vector3.UP,i*TAU/3.0)
			spark.no_depth_test = true
			spark.show()


func _disc(radius: float, at: Vector3, color: Color) -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.012
	disc.radial_segments = 32
	Model.mark(_pad, disc, color, at)


func _make_pad() -> void:
	add_child(_pad)
	_pad.hide()
	_disc(0.76, Vector3.ZERO, Model.INK)
	_disc(0.69, Vector3.UP * 0.014, Model.GOLD)
	Model.block(_pad, Model.INK, Vector3(0.06, 0.03, -0.08), Vector3(0.62, 0.01, 0.34))
	Model.block(_pad, Model.INK, Vector3(-0.29, 0.03, -0.12), Vector3(0.07, 0.01, 0.54)).rotation.y = -0.22
	Model.block(_pad, Model.INK, Vector3(-0.4, 0.03, -0.36), Vector3(0.16, 0.01, 0.07))
	Model.block(_pad, Model.INK, Vector3(0.04, 0.03, 0.15), Vector3(0.6, 0.01, 0.07))
	for x in [-0.15, 0.25]:
		_disc(0.083, Vector3(x, 0.03, 0.31), Model.INK)


func _make_exit() -> void:
	# Extend the existing OUT mat through the open facade to the final walking point.
	Model.block(self, Model.INK, Vector3(11, -0.32, 21.8), Vector3(4.3, 0.55, 2.4))
	Model.block(self, CREAM, Vector3(11, -0.05, 21.8), Vector3(4.16, 0.14, 2.3))
	Model.block(self, Model.INK, Vector3(11, 0.036, 21.8), Vector3(2.87, 0.04, 2.2))
	for side in [-1, 1]:
		var x: float = 11 + side * 1.6
		Model.block(self, Model.INK, Vector3(x, 1, 21), Vector3(0.38, 2, 0.53))
		Model.block(self, CREAM, Vector3(x, 1.1, 21), Vector3(0.32, 1.57, 0.58))
		Model.block(self, MINT, Vector3(x, 1.1, 21.3), Vector3(0.13, 1.15, 0.04))
		Model.block(self, Model.GOLD, Vector3(x, 2, 21), Vector3(0.47, 0.18, 0.64))
