@tool
extends RefCounted

# 旧货架仍按地图原有的每格四件处理。新柜体按可取货的独立列分区。
enum { FRUIT, BAKERY, DRINK, FROZEN, FRESH, GROCERY }
const FOLDER := "res://maps/modules/displays/"
const PRODUCTS := [
	[FRUIT, 4, 4, 0], # 草莓
	[BAKERY, 2, 1, 0], # 吐司
	[DRINK, 3, 3, 0], # 牛奶
	[FRESH, 2, 1, 0], # 鲜肉
	[GROCERY, 2, 2, 0], # 薯片
	[GROCERY, 2, 1, 0], # 纸品
	[FRUIT, 3, 3, 0], # 青苹果
	[FRUIT, 3, 2, 0], # 甜梨
	[FRUIT, 3, 3, 0], # 红苹果
	[FRUIT, 3, 3, 0], # 鲜橙
	[FROZEN, 3, 2, -90], # 速冻水饺
	[FROZEN, 4, 2, -90], # 冰棒
	[FROZEN, 3, 3, 0], # 薄荷冰淇淋
	[FROZEN, 4, 4, 0], # 草莓冰淇淋
	[DRINK, 4, 3, 0], # 饮料
	[GROCERY, 3, 2, 0], # 曲奇
	[BAKERY, 3, 1, 0], # 甜甜圈
	[BAKERY, 1, 1, 0], # 法棍
	[BAKERY, 2, 1, 0], # 牛角包
	[FRUIT, 2, 2, 0], # 蔬菜
	[FRESH, 1, 2, 0], # 水产
	[GROCERY, 3, 2, 0], # 洗发水
	[GROCERY, 2, 2, 0], # 肥皂
	[GROCERY, 2, 2, 0], # 碗
	[GROCERY, 3, 2, 0], # 罐头
	[GROCERY, 2, 2, 0], # 食用油
]

# 每一面共用同一组托盘。层板坐标为距地高度和朝顾客的偏移，单位为米。
const MODELS := {
	"soda_case": {"family":DRINK, "pitch":0, "space":Vector3(0.54,0.264,0.471), "tilt":0,
		"levels":[Vector2(0.36,-0.059),Vector2(0.655,-0.059),Vector2(0.95,-0.059),Vector2(1.245,-0.059),Vector2(1.54,-0.059)], "size":Vector3(0.727,2.0671,0.874),
		"front":[14], "back":[]},
	"chest_case": {"family":FROZEN, "pitch":0.614, "space":Vector3(0.535,0.138,0.54), "tilt":0,
		"levels":[Vector2(0.698,-0.02775)], "size":Vector3(1.451,0.978,0.9255),
		"front":[12,11], "back":[]},
	"low_rack": {"family":GROCERY, "pitch":0.465, "space":Vector3(0.439,0.257,0.338), "tilt":0,
		"levels":[Vector2(0.1556,0.025),Vector2(0.483,0.025),Vector2(0.815,0.025)], "size":Vector3(1.5,1.1647,0.5),
		"front":[4,15,24], "back":[]},
	"tall_rack": {"family":GROCERY, "pitch":0.465, "space":Vector3(0.439,0.257,0.338), "tilt":0,
		"levels":[Vector2(0.1556,0.025),Vector2(0.483,0.025),Vector2(0.815,0.025),Vector2(1.147,0.025),Vector2(1.479,0.025)], "size":Vector3(1.5,1.8287,0.5),
		"front":[5,21,22], "back":[]},
	"fruit_island": {"family":FRUIT, "pitch":0.579, "space":Vector3(0.483,0.245,0.356), "tilt":0.269,
		"levels":[Vector2(0.564,0.267)], "size":Vector3(1.847,1.1578,1.0996),
		"front":[8,7,9], "back":[0,6,19]},
	"fruit_11": {"family":FRUIT, "pitch":0.5, "space":Vector3(0.387,0.247,0.386), "tilt":0,
		"levels":[Vector2(0.608,0)], "size":Vector3(0.5,0.7105,0.5),
		"front":[8], "back":[]},
	"fruit_21": {"family":FRUIT, "pitch":0.5, "space":Vector3(0.387,0.247,0.386), "tilt":0,
		"levels":[Vector2(0.608,0)], "size":Vector3(1,0.7105,0.5),
		"front":[8,7], "back":[]},
	"fruit_31": {"family":FRUIT, "pitch":0.5, "space":Vector3(0.387,0.247,0.386), "tilt":0,
		"levels":[Vector2(0.608,0)], "size":Vector3(1.5,0.7105,0.5),
		"front":[8,7,9], "back":[]},
	"fruit_22": {"family":FRUIT, "pitch":0.5, "space":Vector3(0.387,0.247,0.386), "tilt":0,
		"levels":[Vector2(0.608,0.25)], "size":Vector3(1,0.7105,1),
		"front":[8,7], "back":[0,9]},
	"meat_case": {"family":FRESH, "pitch":0.744, "space":Vector3(0.645,0.119,0.281), "tilt":0.204,
		"levels":[Vector2(0.665,0.27975),Vector2(0.819,-0.11925)], "size":Vector3(2.45,1.462,1.2255),
		"front":[3,3,20], "back":[]},
	"bake_11": {"family":BAKERY, "pitch":0.446, "space":Vector3(0.374,0.146,0.145), "tilt":0,
		"levels":[Vector2(0.6577,0.1),Vector2(0.7388,-0.102)], "size":Vector3(0.5,0.986,0.5),
		"front":[18], "back":[]},
	"bake_21": {"family":BAKERY, "pitch":0.446, "space":Vector3(0.374,0.146,0.145), "tilt":0,
		"levels":[Vector2(0.6577,0.1),Vector2(0.7388,-0.102)], "size":Vector3(1,0.986,0.5),
		"front":[18,16], "back":[]},
}

static func columns(model: String) -> int:
	return MODELS[model].front.size()


# 物理架位按预制体本地坐标排列。背面沿同一条 X 轴编号，与实际取货一致。
static func bay_at(model: String, local: Vector2) -> Vector2i:
	var count := columns(model)
	var x := floori((local.x/MODELS[model].size.x+0.5)*count)
	var rear: bool = local.y<0.0 and not MODELS[model].back.is_empty()
	return Vector2i(clampi(x,0,count-1),int(rear))


# 旧地图可把多列合为一个区。只拆检查器的草稿，确认后才写回地图。
static func separate(parts: Array) -> Array:
	var result := []
	for part in parts:
		if part.width == 1:
			result.append(part)
			continue
		var width: int = part.width
		for col in width:
			var bay: Dictionary = part.duplicate()
			bay.width = 1
			for key in ["capacity","initial","total"]:
				var count: int = part[key]
				if count < 0: continue
				@warning_ignore("integer_division")
				bay[key] = count/width + int(col<count%width)
			if bay.capacity==0:
				bay.capacity = 1
				if bay.total<0: bay.total = 0
			result.append(bay)
	return result


static func accepts(model: String, item: int) -> bool:
	return item >= 0 and item < PRODUCTS.size() and (not MODELS.has(model) or PRODUCTS[item][0] == MODELS[model].family)


static func capacity(model: String, item: int, width: int) -> int:
	if not accepts(model,item): return 0
	var spec: Array = PRODUCTS[item]
	return width * spec[1] * spec[2] * MODELS[model].levels.size()


static func configure(visual: Node3D) -> void:
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://pipmart.gdshader")
	for part: MeshInstance3D in visual.find_children("*","MeshInstance3D",true,false):
		if String(part.name).ends_with("Glass"):
			var glass := StandardMaterial3D.new()
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.cull_mode = BaseMaterial3D.CULL_DISABLED
			glass.albedo_color = Color(0.48,0.86,0.94,0.19)
			glass.roughness = 0.14
			part.material_override = glass
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			part.material_override = paint


# 先铺各列前排，再向后填。取货和补货只改变可见实例数，已摆好的商品不会移位。
static func arrange(batch: MultiMesh, model: String, item: int, start: int, width: int, side: int) -> void:
	var cabinet: Dictionary = MODELS[model]
	var spec: Array = PRODUCTS[item]
	var across: int = spec[1]
	var rows: int = spec[2]
	var space: Vector3 = cabinet.space
	var cell := Vector3(space.x/across,space.y,space.z/rows)
	var pose := Basis(Vector3.RIGHT,deg_to_rad(spec[3]))
	var bounds: AABB = Transform3D(pose,Vector3.ZERO)*batch.mesh.get_aabb()
	var ratio := cell/bounds.size
	var scale_by := 0.948*minf(ratio.x,minf(ratio.y,ratio.z))
	var bottom := bounds.get_center()
	bottom.y = bounds.position.y
	var rack := Basis(Vector3.UP,PI if side < 0 else 0.0)*Basis(Vector3.RIGHT,cabinet.tilt)
	var levels: Array = cabinet.levels
	for i in batch.instance_count:
		var column := start+i%width
		@warning_ignore("integer_division")
		var slot := i/width
		var level := slot%levels.size()
		@warning_ignore("integer_division")
		var place := slot/levels.size()
		@warning_ignore("integer_division")
		var row := place/across
		var x: float = (column-(columns(model)-1)*0.5)*cabinet.pitch
		var center := Vector3(x,levels[level].x,side*levels[level].y)
		if model=="chest_case" and column==1: center.y += 0.015
		var offset := Vector3((place%across-(across-1)*0.5)*cell.x,0.0008,((rows-1)*0.5-row)*cell.z)
		var origin := center+rack*(offset-bottom*scale_by)
		batch.set_instance_transform(i,Transform3D((rack*pose).scaled(Vector3.ONE*scale_by),origin))
