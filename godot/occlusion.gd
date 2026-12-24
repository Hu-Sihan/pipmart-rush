extends TextureRect

@onready var actors: SubViewport = $Actors
@onready var camera: Camera3D = $Actors/Camera


func _ready() -> void:
	texture = actors.get_texture()
	get_viewport().size_changed.connect(_resize)
	_resize()
	hide()


func _resize() -> void:
	# canvas_items 拉伸时，点阵须与主视口的物理像素对齐。
	actors.size = Vector2i(get_viewport().get_texture().get_size())
	# 遮挡层只输出逐像素抖动轮廓，不重复分配主视口的多采样缓冲。
	actors.msaa_3d = Viewport.MSAA_DISABLED


func sync(source: Camera3D, playing: bool) -> void:
	if playing and not visible:
		# 人物层与主画面共用场景光照，避免在未遮挡的皮肤上出现点阵。
		for light in source.get_parent().get_children():
			if light is Light3D: light.layers |= camera.cull_mask
	visible = playing
	if not playing: return
	# 角色共用同一深度缓冲，彼此遮挡时只保留最前面的角色。
	camera.global_transform = source.global_transform
	camera.projection = source.projection
	camera.keep_aspect = source.keep_aspect
	camera.fov = source.fov
	camera.size = source.size
	camera.near = source.near
	camera.far = source.far
	camera.environment = source.environment
