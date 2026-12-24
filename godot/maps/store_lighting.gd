@tool
extends RefCounted


static func setup(sun: DirectionalLight3D, camera: Camera3D) -> void:
	sun.rotation_degrees = Vector3(-63,-46,0)
	sun.light_color = Color(1.0,0.968,0.914)
	sun.light_energy = 0.146
	sun.light_specular = 0.25
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_opacity = 0.72
	sun.shadow_bias = 0.075
	sun.shadow_normal_bias = 1.1
	sun.shadow_blur = 2.15
	camera.environment.ambient_light_color = Color(0.968,0.981,1.0)
	camera.environment.ambient_light_energy = 0.416


static func fit(sun: DirectionalLight3D, camera: Camera3D) -> void:
	# 正交阴影覆盖整个视锥。以地面为中心收紧深度，低角度预留墙体和货架的高度。
	var slope := maxf(camera.basis.z.y,0.12)
	var depth := maxf(0.0,camera.position.y/slope)
	var reach := maxf(camera.size*2.15,(camera.size*0.5+6.0)/slope)
	camera.near = maxf(0.05,depth-reach)
	camera.far = depth+reach
	sun.directional_shadow_max_distance = camera.far
