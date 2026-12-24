@tool
extends EditorScenePostImport


func _split_counter(fixture: Node3D, fish: bool) -> void:
	var visual := fixture.find_child("Visual*",false,false) as MeshInstance3D
	var arrays := visual.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var parts: Array[SurfaceTool] = []
	for i in 5:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		parts.append(surface)

	# Four trays, each with three identical rows and a distinct vertex tint.
	# The tray rims lie outside this box, including the ice beneath each fish.
	var goods := AABB(Vector3(-2.85, 1.10, -0.65), Vector3(5.7, 0.29, 1.30))
	var columns := 1 if fish else 2
	for index in arrays[Mesh.ARRAY_INDEX]:
		var point := vertices[index]
		var part := 4
		if goods.has_point(point):
			part = floori(point.x / 1.462) + 2
			point.x -= (part - 1.5) * 1.462
			if absf(point.z) > 0.22 or (not fish and point.x > 0):
				continue
			if not fish:
				point.x += 0.326
			point.y -= 1.24
		parts[part].set_color(colors[index])
		parts[part].set_normal(normals[index])
		parts[part].add_vertex(point)
	for part in parts:
		part.index()
	visual.mesh = parts[4].commit()
	for tray in 4:
		var stock := Node3D.new()
		stock.name = ("Stock_鱼档_" if fish else "Stock_肉档_") + str(tray)
		stock.transform = visual.transform
		fixture.add_child(stock)
		var mesh := parts[tray].commit()
		for row in range(-1, 2):
			for col in columns:
				var item := MeshInstance3D.new()
				item.mesh = mesh
				item.position = Vector3((tray - 1.5) * 1.462 + (col - (columns - 1) * 0.5) * 0.652, 1.24, row * 0.441)
				stock.add_child(item)


# 商品成排重复绘制。在导入时合并亚像素倒角，保留接缝两侧的法线与包装色。
func _stock_mesh(source: ArrayMesh) -> ArrayMesh:
	var data := source.surface_get_arrays(0)
	var verts: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var box := source.get_aabb()
	if indices.size()<450 or not box.has_volume():return source
	var step := box.size/9.0
	var grid := {}
	for v in verts:
		var key := Vector3i(((v-box.position)/step).round())
		var center: Vector3 = box.position+Vector3(key)*step
		if not grid.has(key) or v.distance_squared_to(center)<center.distance_squared_to(grid[key]):
			grid[key] = v
	for i in verts.size():
		verts[i] = grid[Vector3i(((verts[i]-box.position)/step).round())]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var kept := 0
	for i in range(0,indices.size(),3):
		var a := verts[indices[i]]
		var b := verts[indices[i+1]]
		var c := verts[indices[i+2]]
		if (b-a).cross(c-a).length_squared()<1e-14:continue
		for j in range(i,i+3):
			var idx := indices[j]
			surface.set_color(colors[idx])
			surface.set_normal(normals[idx])
			surface.add_vertex(verts[idx])
		kept += 3
	if kept<36 or kept>indices.size()*0.9:return source
	surface.index()
	# 保留远处的自动 LOD，避免整排远景仍使用近景的顶点数。
	var lod := ImporterMesh.new()
	lod.add_surface(Mesh.PRIMITIVE_TRIANGLES,surface.commit_to_arrays(),[],{},source.surface_get_material(0))
	lod.generate_lods(60.0,25.0,[])
	var mesh := lod.get_mesh()
	mesh.custom_aabb = box
	return mesh


func _post_import(scene: Node) -> Object:
	var arrows := scene.find_child("C11_地面导向",true,false)
	if arrows: arrows.free()
	_split_counter(scene.find_child("生鲜_肉档", true, false), false)
	_split_counter(scene.find_child("海鲜_鱼档", true, false), true)
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://pipmart.gdshader")
	for model in scene.find_children("*", "MeshInstance3D", true, false):
		model.mesh.surface_set_material(0, paint)

	# Each Stock_ group in the GLB is one product on one fixture.
	var goods := {}
	for stock in scene.find_children("Stock_*", "Node3D", true, false):
		var first := stock.get_child(0) as MeshInstance3D
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		if not goods.has(first.mesh):goods[first.mesh] = _stock_mesh(first.mesh)
		batch.mesh = goods[first.mesh]
		batch.instance_count = stock.get_child_count()
		var poses: Array[Transform3D] = []
		for i in batch.instance_count:
			var item := stock.get_child(i) as MeshInstance3D
			assert(item.mesh == first.mesh)
			poses.append(item.transform)
			batch.set_instance_transform(i, item.transform)
		var display := MultiMeshInstance3D.new()
		# Headless runs cannot read transforms back from the rendering server.
		display.set_meta("poses",poses)
		display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		display.multimesh = batch
		display.name = stock.name
		display.transform = stock.transform
		var parent := stock.get_parent()
		stock.free()
		parent.add_child(display)
		display.owner = scene

	# Marker scales encode full dimensions. Physics nodes retain unit scale.
	for marker in scene.find_children("Hit*", "Node3D", true, false):
		var holder := marker.get_parent()
		var body := holder.get_node_or_null("Collision")
		if not body:
			body = StaticBody3D.new()
			body.name = "Collision"
			holder.add_child(body)
			body.owner = scene
		var hit := CollisionShape3D.new()
		hit.name = marker.name
		hit.transform = marker.transform.orthonormalized()
		if marker.name.begins_with("HitRound"):
			var cylinder := CylinderShape3D.new()
			cylinder.radius = marker.scale.x * 0.5
			cylinder.height = marker.scale.y
			hit.shape = cylinder
		else:
			var box := BoxShape3D.new()
			box.size = marker.scale
			hit.shape = box
		marker.free()
		body.add_child(hit)
		hit.owner = scene
	return scene
