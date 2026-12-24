@tool
extends RefCounted

const Displays = preload("res://maps/display_stock.gd")
const PROPS := {
	"fire_pad":preload("res://maps/gadgets/fire_pad.tscn"),
	"fire_wall":preload("res://maps/gadgets/fire_wall.tscn"),
	"frost_pad":preload("res://maps/gadgets/frost_pad.tscn"),
	"frost_wall":preload("res://maps/gadgets/frost_wall.tscn"),
	"spring_pad":preload("res://maps/gadgets/spring_pad.tscn"),
	"spring_wall":preload("res://maps/gadgets/spring_wall.tscn"),
	"conveyor":preload("res://maps/gadgets/conveyor.tscn"),
	"banana_peel":preload("res://maps/gadgets/banana_peel.tscn"),
	"melon_rind":preload("res://maps/gadgets/melon_rind.tscn"),
	"snow_pile":preload("res://maps/gadgets/snow_pile.tscn"),
	"puddle":preload("res://maps/gadgets/puddle.tscn"),
	"tasting":preload("res://maps/modules/displays/tasting.tscn")}
const GROUPS := ["基础设施","D · 七区货架","D · 广场与湖区","D · 烘焙与农场","D · 收银与后勤","D · 门窗与招牌","D · 墙柱","商品柜与货架","互动机关","地面小物","C · 分区主题"]
# 名称、交互类型、物品库分组。几何尺寸直接使用 Blender 导出的米制网格。
const ITEMS := {
	"c_general":["普通商品 · 曲奇招牌","decor",10],
	"c_tree":["果园 · 结果树","decor",10],
	"c_orchard":["果园 · 枝叶木牌","decor",10],
	"c_pine":["冷冻 · 雪松","decor",10],
	"c_snowcap":["冷冻 · 雪山墙楣","wallprop",10],
	"c_penguin":["冷冻 · 围巾企鹅","decor",10],
	"c_biscuits":["零食 · 巧克力曲奇招牌","decor",10],
	"c_dairy":["乳品 · 雪花灯牌","wallprop",10],
	"c_wheat":["烘焙 · 麦穗可颂牌","decor",10],
	"c_fishery":["生鲜 · 鱼市灯架","decor",10],
	"c_duck":["日用 · 泡沫鸭拱门","decor",10],
	"c_info":["服务 · 咨询台","decor",10],
	"c_sale":["促销 · 星形圆台","decor",10],
	"fire_pad":["喷火器 · 地面","decor",8],
	"fire_wall":["喷火器 · 贴墙","wallprop",8],
	"frost_pad":["冷冻枪 · 地面","decor",8],
	"frost_wall":["冷冻枪 · 贴墙","wallprop",8],
	"spring_pad":["弹簧 · 地面","decor",8],
	"spring_wall":["弹簧 · 贴墙","wallprop",8],
	"conveyor":["传送带","decor",8],
	"banana_peel":["香蕉皮","decor",9],
	"melon_rind":["西瓜皮","decor",9],
	"snow_pile":["雪堆","decor",9],
	"puddle":["水洼","decor",9],
	"tasting":["试吃台","decor",7],
	"soda_case":["单门饮料柜","single",7],
	"chest_case":["上翻盖冰柜","single",7],
	"low_rack":["三层矮架","single",7],
	"tall_rack":["五层普通架","single",7],
	"fruit_island":["双面水果中岛","shelf",7],
	"fruit_11":["水果架 1×1","single",7],
	"fruit_21":["水果架 2×1","single",7],
	"fruit_31":["水果架 3×1","single",7],
	"fruit_22":["双面水果架 2×2","shelf",7],
	"meat_case":["鲜肉柜台","single",7],
	"bake_11":["烘焙玻璃柜 1×1","single",7],
	"bake_21":["烘焙玻璃柜 2×1","single",7],
	"d_plant":["盆栽","decor",2],
	"d_plaza":["橘子花坛","decor",2],
	"d_planter":["圆形花坛","decor",2],
	"d_pip":["柑橘吉祥物","decor",2],
	"d_plinth":["展示底座","decor",2],
	"d_lifebuoy":["救生圈","decor",2],
	"d_reef":["礁石","decor",2],
	"d_pier":["乘船码头","decor",2],
	"d_lagoon":["浅滩木岸","decor",2],
	"d_boat1":["碰碰船一","decor",2],
	"d_boat2":["碰碰船二","decor",2],
	"d_boat3":["碰碰船三","decor",2],
	"d_boat4":["碰碰船四","decor",2],
	"d_ripple":["打捞点","decor",2],
	"d_spray":["船尾水花","decor",2],
	"d_produce":["果蔬架","shelf",1],
	"d_paper":["日用架","shelf",1],
	"d_snack":["零食架","shelf",1],
	"d_ice":["冷饮双面架","shelf",1],
	"d_steak":["牛排冷柜","single",1],
	"d_bread":["吐司台","single",1],
	"d_donut":["甜甜圈台","single",1],
	"d_loaf":["法棍台","single",1],
	"d_flame":["喷火地砖","decor",3],
	"d_vent":["机关地砖","decor",3],
	"d_oven":["石砌面包窑","decor",3],
	"d_bakery":["烘焙屋","decor",3],
	"d_rack":["出炉台","decor",3],
	"d_baguette":["法棍筐","decor",3],
	"d_snow":["大雪堆","decor",3],
	"d_snowlow":["小雪堆","decor",3],
	"d_hen":["双鸡发射架","decor",3],
	"d_chicken":["喷蛋鸡","decor",3],
	"d_nest":["接蛋圈","decor",3],
	"d_daisy":["农场雏菊","decor",3],
	"d_pack":["自助打包台","decor",4],
	"d_guide":["单排引导栏","decor",4],
	"d_rail":["客流护栏","decor",4],
	"d_till":["七区收银台","till",4],
	"d_stool":["收银凳","decor",4],
	"d_pos1":["一号灯箱","decor",4],
	"d_pos2":["二号灯箱","decor",4],
	"d_pos3":["三号灯箱","decor",4],
	"d_pos4":["四号灯箱","decor",4],
	"d_pos5":["五号灯箱","decor",4],
	"d_pos6":["六号灯箱","decor",4],
	"d_inmat":["入口地垫","decor",4],
	"d_outmat":["出口地垫","decor",4],
	"d_cart":["七区购物车","cart",4],
	"d_baskets":["购物篮堆 · 自由采购","decor",4],
	"d_basket":["回收篮","decor",4],
	"d_parcel":["到货纸箱","decor",4],
	"d_lockers":["储物柜长凳","decor",4],
	"d_sign":["PipMart 店招","wallprop",5],
	"d_warehouse":["仓库卷帘门","wallprop",5],
	"d_canopy":["条纹遮阳篷","wallprop",5],
	"d_croissant":["可颂招牌","wallprop",5],
	"d_window":["采光窗","window",5],
	"d_windowlow":["湖岸矮窗","window",5],
	"d_entry":["进口闸机","entry",5],
	"d_exit":["出口闸机","exit",5],
	"d_post":["高墙柱","pillar",6],
	"d_postlow":["低墙柱","pillar",6],
	"d_postlake":["湖岸柱","pillar",6],
	"d_postlake_low":["湖岸矮柱","pillar",6],
	"d_cookie":["饼干柱","pillar",6],
}
const JETS := ["fire_wall","fire_pad","frost_wall","frost_pad"]
const TIMING := {"jet_delay":[0.0,0.0,60.0],"jet_on":[1.2,0.4,12.0],"jet_off":[2.4,0.2,60.0]}
const LEVELS := {
	"d_produce":[0.46],"d_paper":[1.54,0.99,0.46],"d_snack":[1.54,0.99,0.46],
	"d_ice":[1.16,0.37],"d_steak":[0.96],"d_bread":[1.24],"d_donut":[1.24],"d_loaf":[1.24]
}
static var _meshes := {}
static var _sizes := {}


# 已保存的地图内嵌了陈列网格。校验尺寸无需再实例化整套地编物品库。
static func cache_sizes(store: Node3D) -> void:
	for pattern in ["d_*","c_*"]:
		for node: MeshInstance3D in store.find_children(pattern,"MeshInstance3D",true,false):
			if node.mesh and ITEMS.has(String(node.name)):
				_sizes[String(node.name)] = node.mesh.get_aabb().size


static func gadget(obj: Dictionary) -> bool:
	return PROPS.has(obj.get("model")) and obj.model!="tasting"


static func floor_detail(obj: Dictionary) -> bool:
	return gadget(obj) or obj.get("model") in ["d_inmat","d_outmat","d_ripple","d_spray","d_vent","d_flame"]


static func mesh(id: String) -> Mesh:
	if not _meshes.has(id) and not Displays.MODELS.has(id) and not PROPS.has(id):
		var path := "res://maps/modules/zone_c.glb" if id.begins_with("c_") else "res://maps/modules/zone_d.glb"
		if id in ["d_baskets","c_general"]:path = "res://maps/modules/market_dress.glb"
		if id=="d_basket":path = "res://maps/modules/low/basket.glb"
		var imported := (load(path) as PackedScene).instantiate()
		var paint := ShaderMaterial.new()
		paint.shader = preload("res://pipmart.gdshader")
		for part: MeshInstance3D in imported.find_children("*","MeshInstance3D",true,false):
			var key := String(part.name).replace("PMD_","d_").replace("PMC_","c_")
			if key=="d_basket" and id!="d_basket":continue
			if key=="d_baskets":continue # D 版成组模型含回收台，取篮点单独使用无底座的网格。
			if key=="c_stacks":key = "d_baskets"
			var model := part.mesh
			model.surface_set_material(0,paint)
			_meshes[key] = model
		imported.free()
	if (Displays.MODELS.has(id) or PROPS.has(id)) and not _meshes.has(id):
		var display := visual(id)
		var frame: MeshInstance3D = display.get_node("Visual/PMFrame" if PROPS.has(id) else "PMFrame")
		_meshes[id] = frame.mesh
		display.free()
	return _meshes[id]


static func visual(id: String, obj := {}) -> Node3D:
	if PROPS.has(id):
		var prop := PROPS[id].instantiate() as Node3D
		if id in JETS:
			prop.set("initial_delay",obj.get("jet_delay",TIMING.jet_delay[0]))
			var duration: float = obj.get("jet_on",TIMING.jet_on[0])
			prop.set("burst",duration)
			prop.set("interval",snappedf(duration+obj.get("jet_off",TIMING.jet_off[0]),0.01))
		return prop
	if Displays.MODELS.has(id):
		var display := (load(Displays.FOLDER+"low/"+id+".glb") as PackedScene).instantiate() as Node3D
		display.name = id
		Displays.configure(display)
		return display
	var node := MeshInstance3D.new()
	node.name = id
	node.mesh = mesh(id)
	node.material_override = node.mesh.surface_get_material(0)
	return node


static func size(id: String) -> Vector3:
	if Displays.MODELS.has(id): return Displays.MODELS[id].size
	if _sizes.has(id) and not _meshes.has(id): return _sizes[id]
	return mesh(id).get_aabb().size


# 地编热加载新增模型时，避免校验脚本继续使用旧的常量表。
static func has_model(id: Variant) -> bool:
	return ITEMS.has(id)


static func kind(id: String) -> String:
	return ITEMS[id][1] if ITEMS.has(id) else id


static func source(id: String) -> Dictionary:
	return {"model":id} if ITEMS.has(id) else {}


static func title(obj: Dictionary, fallback: String) -> String:
	return ITEMS[obj.model][0] if obj.has("model") else fallback
