extends RefCounted

const Motion = preload("res://maps/map_motion.gd")
const Rules = Motion.Rules
const DRIVE_TIME := 3.2
const LOAD_TIME := .38
const CELL := Rules.CELL
const Traffic = preload("traffic.gd")
const BEND := 3.0
# 广场车位与路侧车位均并入同向车道中心。
const AHEAD := Traffic.Forecourt.CENTER+1.1-2.78-BEND
const CURB_SHIFT := Traffic.Forecourt.ROAD_Z-3.48-1.1
var traffic: Traffic
var site: Node3D
var cars: Array[Dictionary] = []
var gates: Array[Dictionary]
var entry: Dictionary
var grid := AStarGrid2D.new()
var parking := {}
var routes := {}

func _init(store, data: Dictionary) -> void:
	site = store.exterior
	traffic = Traffic.new(site)
	gates = store.gates_out
	parking = store.car_hits.duplicate()
	for gate in gates:
		if gate.cell==store.entrance: entry = gate
	for i in 4:
		var car := site.get_node("Car%d"%i) as Node3D
		var pose := site.transform*car.transform
		# 以车道的行驶方向量到外景空气墙，转弯部分按弧长计入。
		var curb := bool(car.get_meta("curb"))
		var forward := Motion._xz(car.basis.z if curb else car.basis.x).normalized()
		var bounds: Rect2 = site.get_meta("limits")
		var travel := forward.abs().dot(bounds.size*0.5) - forward.dot(Motion._xz(car.position)-bounds.get_center()) + 0.02
		if not curb: travel += AHEAD+BEND*(PI*0.5-1.0)
		cars.append({"travel":travel,"curb":curb,"node":car,"rest":car.transform,"label":car.get_meta("parking"),
			"seat":Motion._xz(pose*car.get_node("Seat").position),
			"boot":Motion._xz(pose*car.get_node("Boot").position)})
	# 室外只让步行角色通过。室内继续使用单行通道与货架导航。
	var step := maxf(CELL,sqrt(float(store.bounds.get_area())/150000.0)*CELL)
	var limits := Rect2(store.bounds)
	grid.region = Rect2i(Vector2i((limits.position*CELL/step).floor()),Vector2i((limits.size*CELL/step).ceil()))
	grid.cell_size = Vector2.ONE*step
	grid.offset = grid.cell_size*.5
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for x in range(grid.region.position.x,grid.region.end.x):
		for y in range(grid.region.position.y,grid.region.end.y):
			var cell := Vector2i(x,y)
			var pos := grid.get_point_position(cell)
			if data.floor.has(Motion._cell(pos)) or pos.distance_to(store._limit(pos,Motion.RADIUS))>.001:
				grid.set_point_solid(cell)

func reset(store) -> void:
	store.car_hits = parking.duplicate()
	routes.clear()
	traffic.tick(0)
	for car in cars:
		car.node.transform = car.rest
		car.node.visible = true
		car.node.pose(0,0,0,0)
		car.lift = 0.0
		car.node.get_node("Body").collision_layer = 1

func start(p: Dictionary) -> void:
	if not p.has("loaded"):
		p.loaded = 0
		var spawn: Vector2 = cars[p.i].seat
		p.x = spawn.x
		p.z = spawn.y
	p.outdoors = true
	p.cargo = []
	p.safe = Vector2(p.x,p.z)
	if not p.has("hit_at"):
		p.hit_at = -10.0
		p.lost_item = -1
	p.parcels = 0
	p.ride = 0.0
	p.drop = 0.0
	p.cx = p.x
	p.cz = p.z

func can_cross(p: Dictionary, a: Vector2, b: Vector2) -> bool:
	if a==b: return true
	for gate in gates:
		if b.distance_squared_to(gate.center)>6.25: continue
		var before := (a-Vector2(gate.center)).dot(gate.inward)
		var after := (b-Vector2(gate.center)).dot(gate.inward)
		if (before>0)==(after>0): continue
		if absf((b-Vector2(gate.center)).cross(gate.inward))>gate.half+.04: continue
		if after>0:
			if p.phase!="wait" or gate.kind=="exit": return false
			p.outdoors = false
		else:
			if p.phase!="exit" or gate.kind=="entry": return false
			p.outdoors = true
		break
	return true

func goal(p: Dictionary) -> Vector2:
	if p.phase=="wait": return entry.center+entry.inward*.49
	return cars[p.i].boot if p.parcels>0 else cars[p.i].seat

func ready(p: Dictionary) -> bool:
	return p.outdoors and p.phase=="exit" and p.ride==0 and p.drop<=0 and Vector2(p.x,p.z).distance_to(goal(p))<.63

func action(p: Dictionary) -> void:
	if not ready(p): return
	if p.parcels>0:
		p.cargo.pop_front()
		p.parcels = p.cargo.size()
		p.loaded += 1
		p.drop = LOAD_TIME
	elif p.left.max()==0:
		p.ride = .001

func advance(store, p: Dictionary, dt: float) -> void:
	p.drop = maxf(0,p.drop-dt)
	if p.ride>0:
		p.ride += dt
		if p.ride>.7:
			var car: Dictionary = cars[p.i]
			if store.car_hits.erase(p.i): car.node.get_node("Body").collision_layer = 0
			var at := Motion._xz(site.transform*_pose(car,_distance(car,p.ride)).origin)
			p.x = at.x
			p.z = at.y
			p.cx = p.x
			p.cz = p.z

func returned(p: Dictionary) -> bool:
	if p.left.max()==0: return p.ride>=DRIVE_TIME
	return p.outdoors and p.parcels==0 and p.drop<=0

func _nearest(at: Vector2) -> Vector2i:
	var base := Vector2i((at/grid.cell_size).floor())
	var best := base
	var distance := INF
	for dx in range(-2,3):
		for dy in range(-2,3):
			var id := base+Vector2i(dx,dy)
			if not grid.is_in_boundsv(id) or grid.is_point_solid(id): continue
			var d := at.distance_squared_to(grid.get_point_position(id))
			if d<distance:
				best = id
				distance = d
	return best

func _walk(p: Dictionary, at: Vector2, end: Vector2) -> Vector2:
	var route: Dictionary = routes.get(p.i,{})
	if not route or route.end!=end or at.distance_to(route.last)>1.2:
		var start := _nearest(at)
		var stop := _nearest(end)
		if not grid.is_in_boundsv(start) or not grid.is_in_boundsv(stop): return end
		route = {"path":grid.get_point_path(start,stop),"end":end,"last":at,"index":0}
		routes[p.i] = route
	route.last = at
	while route.index<route.path.size() and at.distance_to(route.path[route.index])<.19:
		route.index += 1
	return end if route.index>=route.path.size() else route.path[route.index]

func bot(p: Dictionary) -> Dictionary:
	var at := Vector2(p.x,p.z)
	if p.ride>0 or p.drop>0: return {}
	if ready(p): return {"e":p.lastE+1}
	var aim: Vector2
	if p.outdoors:
		if p.phase=="wait":
			var pad: Vector2 = entry.center-entry.inward*.61
			aim = goal(p) if at.distance_to(pad)<.83 else _walk(p,at,pad)
		else:
			aim = _walk(p,at,goal(p))
	else:
		for gate in gates:
			if gate.get("side",false) and p.left.max()>0:continue
			if gate.kind!="entry" and at.distance_to(gate.center)<.68:
				aim = gate.center-gate.inward*.77
				var vec := at.direction_to(aim)
				return {"x":vec.x,"z":vec.y}
		return {}
	var dir := at.direction_to(aim)
	if p.outdoors and traffic.wait_for_gap(at,dir): return {}
	return {"x":dir.x,"z":dir.y}

static func _distance(car: Dictionary, time: float) -> float:
	var progress := clampf((time-.73)/(DRIVE_TIME-.73),0,1)
	return progress*(0.42+progress*.58)*float(car.travel)


static func _pose(car: Dictionary, distance: float) -> Transform3D:
	var pose: Transform3D = car.rest
	var turn := 0.0
	if car.curb:
		pose.origin += pose.basis.x*CURB_SHIFT*smoothstep(0,4.2,distance)+pose.basis.z*distance
		turn = .8*sin(PI*minf(1,distance/4.2))
	else:
		turn = clampf((distance-AHEAD)/BEND,0,PI*.5)
		pose.origin += pose.basis.z*(minf(distance,AHEAD)+BEND*sin(turn))
		pose.origin += pose.basis.x*(BEND*(1-cos(turn))+maxf(0,distance-AHEAD-BEND*PI*.5))
	pose.basis = pose.basis.rotated(Vector3.UP,turn)
	return pose


func draw(p: Dictionary, shopper: Node3D, dt: float) -> void:
	var c: Dictionary = cars[p.i]
	var car: Node3D = c.node
	var time: float = p.ride
	car.visible = p.phase!="done"
	if not car.visible: return
	if time>.33: shopper.hide()
	var unloading: bool = p.phase=="exit" and p.outdoors and (p.parcels>0 or p.drop>0) and Vector2(p.x,p.z).distance_to(c.boot)<1.18
	var lift := move_toward(float(c.get("lift",0)),1.0 if unloading else 0.0,dt*4.1)
	c.lift = lift
	var door := clampf(minf(time,.7-time)*4.2,0,1)
	var distance := _distance(c,time)
	car.transform = _pose(c,distance)
	car.pose(lift,door,distance,p.loaded)
	var parcels := car.get_node("Parcels")
	if p.loaded>0 and p.loaded<=parcels.get_child_count():
		var bag := parcels.get_child(p.loaded-1) as Node3D
		if not bag.has_meta("rest"): bag.set_meta("rest",bag.position)
		var target: Vector3 = bag.get_meta("rest")
		bag.position = target
		if p.drop>0:
			var u := 1.0-float(p.drop)/LOAD_TIME
			var hand := (site.transform*car.transform).affine_inverse()*Vector3(p.x,.58,p.z)
			bag.position = hand.lerp(target,u)+Vector3.UP*.38*sin(PI*u)
