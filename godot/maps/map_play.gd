extends "res://maps/map_motion.gd"

@export_enum("对战 AI","单人练习","本地双人") var play_mode := 0

@export_group("采购清单")
## 使用商品中文名。共同必选和可选加分为商品名到件数的字典，个人候选为名称数组。
@export var shopping_rules: Dictionary = {}

var gates := {}
var entrance: Vector2i
var bounds: Rect2i

func _ready() -> void:
	var data: Dictionary = get_meta(&"pipmart_layout_v2").duplicate(true)
	Rules.Free.Zone.cache_sizes(self)
	Rules.upgrade_layout(data)
	data.shopping_rules = shopping_rules
	set_meta(&"pipmart_layout_v2",data)
	walls = Rules.walls_for(data)
	var result := Rules.check(data,walls)
	if not result.errors.is_empty() or data.items.size() != $Modules.get_child_count():
		$PlayView/HUD/Status.show()
		set_physics_process(false)
		set_process_unhandled_key_input(false)
		return
	free_layout = data.has("outline")
	if not free_layout:
		preload("res://maps/wall_joints.gd").apply($Walls,walls)
	entrance = result.path[0]
	gates = Rules.doors(data)
	for i in data.items.size():
		var obj: Dictionary = data.items[i]
		var node := $Modules.get_child(i)
		if not free_layout and obj.kind in ["single","shelf","till"]:
			var center := Rect2(obj.rect).get_center()*Rules.CELL
			node.position = Vector3(center.x,0,center.y)
		if node is CartZone or node is Checkout or node is Shelf:
			node.set_physics_process(false)
		if node is CartZone:
			var anchor := Rules.anchor(obj)
			var dir: Vector2i = Rules.DIRECTIONS[obj.turn]
			node.can_refill = _cart_clear.bind(node)
			node.stock_changed.connect(_sync_stack.bind(node,anchor,dir))
			_sync_stack(node,anchor,dir)
			continue
		if free_layout:
			continue
		for side in Rules.zones(obj):
			var r: Rect2i = side.rect
			for x in range(r.position.x,r.end.x):
				for z in range(r.position.y,r.end.y):
					zones[Vector2i(x,z)] = node
	bounds = Rect2i(entrance,Vector2i.ONE)
	for cell in data.floor:
		bounds = bounds.merge(Rect2i(cell,Vector2i.ONE))
	_build_contacts(data)
	if exterior:
		var extent := preload("res://maps/exterior/forecourt.gd").bounds(exterior)
		var low := Vector2i((extent.position/Rules.CELL).floor())
		bounds = Rect2i(low,Vector2i((extent.end/Rules.CELL).ceil())-low)
	$PlayView.start(self,data)

# 满载占地和取车格均已在保存时预留，只在这个范围内更新。
func _sync_stack(stack: CartZone, anchor: Vector2i, dir: Vector2i) -> void:
	_sync_row(stack)
	if free_layout:
		return
	var pickup := stack.pickup_step()
	for i in ceili(Rules.cart_length(stack.capacity))+1:
		var cell := anchor + dir*i
		if i == pickup:
			zones[cell] = stack
		else:
			zones.erase(cell)
