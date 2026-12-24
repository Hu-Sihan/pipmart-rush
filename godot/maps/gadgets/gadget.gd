extends Node3D

signal burned(player: Dictionary)

@export var kind: String
@export_range(0.0,60.0,0.1) var initial_delay := 0.0
@export_range(0.6,72.0,0.1) var interval := 3.6
@export_range(0.4,12.0,0.05) var burst := 1.2
@export_range(0.3,5.0,0.1) var reach := 2.1
@export_range(0.2,4.0,0.1) var speed := 1.8

var forward: Vector2
var origin: Vector2
var area: Rect2
var touching := {}
var fired := -10.0
var clock := 0.0
var active := false
var axis: int
var jet: CPUParticles3D


func _ready() -> void:
	axis = 2 if kind.ends_with("_wall") else 1
	jet = get_node_or_null("Jet")
	if jet: _range(reach)
	set_process(jet!=null)


func _range(length: float) -> void:
	for emitter: CPUParticles3D in [jet,jet.get_node("Sparks")]:
		emitter.initial_velocity_max = length/emitter.lifetime
		emitter.initial_velocity_min = emitter.initial_velocity_max*0.72
		emitter.spread = rad_to_deg(atan(0.16/length)) * (1.55 if emitter!=jet else 1.0)


func _process(dt: float) -> void:
	advance(clock+dt)


func setup(store: Node3D) -> void:
	set_process(false)
	var pose := transform
	if axis==2: pose = get_parent().transform*pose
	origin = Vector2(pose.origin.x,pose.origin.z)
	forward = Vector2(pose.basis.z.x,pose.basis.z.z).normalized()
	var box: CollisionShape3D = $Trigger/Bounds
	var size3: Vector3 = box.shape.size
	var size2 := Vector2(size3.x,size3.z)
	area = Rect2(Vector2(box.position.x,box.position.z)-size2*0.5,size2)
	if jet and axis==2:
		# 喷流沿墙法线探测至下一处实体，贴墙处从枪口起算。
		var tip := jet.position.z
		var end := tip
		while end < tip+reach:
			var at := origin+forward*end*scale.x
			if not at.is_equal_approx(store._limit(at,0.075)): break
			end += 0.05
		reach = clampf(end-tip,0.0,reach)
		if reach>0.0: _range(reach)
		area.end.y = tip+reach


func advance(time: float) -> void:
	var idle := not jet and time>0.0 and clock-fired>1.5 and time>=clock
	clock = time
	if idle:return
	if time==0:
		touching.clear()
		fired = -10.0
	if jet:
		var t := fposmod(time-initial_delay,interval) if time>=initial_delay else interval
		var emit := t<burst-jet.lifetime and reach>0
		active = t<burst and reach>0
		if not active: touching.clear()
		if jet.emitting!=emit:
			jet.emitting = emit
			jet.get_node("Sparks").emitting = emit
		var until := initial_delay-time if time<initial_delay else interval-t
		$Visual/PMGlow.visible = active or until>0.6 or fmod(until,0.16)<0.08
		return
	var age := time-fired
	if kind.begins_with("spring"):
		var lift := -0.046*sin(PI*age/0.075) if age<0.075 else 0.27*sin(PI*clampf((age-0.075)/0.31,0.0,1.0))
		$Visual/PMFrame.material_override.set_shader_parameter("lift",lift)
	elif kind=="puddle":
		$Visual/PMFrame.material_override.set_shader_parameter("age",age)
	elif kind!="conveyor":
		var u := sin(PI*clampf(age/0.48,0.0,1.0))
		$Visual.scale = Vector3(1+0.26*u,1-0.56*u,1+0.18*u)
		if kind in ["banana_peel","melon_rind"]:
			$Visual.rotation.y = 0.65*u
			$Visual.position.y = 0.12*u


func local_point(at: Vector2) -> Vector2:
	var delta := (at-origin)/scale.x
	return Vector2(delta.dot(forward.orthogonal()),delta.dot(forward))


func contact(p: Dictionary, at: Vector2) -> Vector2:
	var local := local_point(at)
	if not area.has_point(local) or (jet and not active):
		touching.erase(p.i)
		return Vector2.ZERO
	if jet and axis==2:
		var t := fposmod(clock-initial_delay,interval)
		var distance := local.y-jet.position.z
		if distance>reach*minf(t/jet.lifetime,1.0) or distance<reach*maxf(0.0,1.0-(burst-t)/jet.lifetime)*0.72-0.42:
			return Vector2.ZERO
	if kind=="conveyor": return forward*speed
	if kind=="snow_pile": p.slow = true
	if kind=="puddle": p.wet = clock+0.4
	if kind.begins_with("spring") and p.frozen>clock: return Vector2.ZERO
	if touching.has(p.i): return Vector2.ZERO
	touching[p.i] = true
	fired = clock
	if kind=="puddle":
		$Visual/PMFrame.material_override.set_shader_parameter("impact",local)
		$Visual/PMFrame.material_override.set_shader_parameter("age",0.0)
	var direction := Vector2(p.vx,p.vz).normalized()
	if direction.is_zero_approx(): direction = forward
	match kind:
		"fire_pad","fire_wall":
			p.push = (forward if axis==2 else -direction)*4.4
			p.stun = maxf(p.stun,0.33)
			burned.emit(p)
		"frost_pad","frost_wall":
			p.push = Vector2.ZERO
			p.frozen = clock+0.87
			p.stun = maxf(p.stun,0.87)
		"spring_pad","spring_wall":
			p.push = forward*7.2
			p.jump = clock+0.42
			p.stun = maxf(p.stun,0.32)
		"banana_peel","melon_rind":
			p.stun = maxf(p.stun,0.43)
			p.push = direction*5.4
			if kind=="melon_rind":
				p.spin = clock+0.43
				p.push = p.push.rotated(0.64)
	if p.stun:
		p.dash = 0.0
		p.vx = 0.0
		p.vz = 0.0
	return Vector2.ZERO
