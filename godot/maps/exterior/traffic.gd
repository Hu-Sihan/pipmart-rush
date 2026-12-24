extends RefCounted

const Forecourt = preload("forecourt.gd")
const Motion = preload("res://maps/map_motion.gd")
const GREEN_TIME := 4.2
const PERIOD := 9.6
const LANE := Forecourt.ROAD_Z
const STOP := Forecourt.INSET+1.45+1.78
var roads := []

func _init(site: Node3D) -> void:
	for side in 4:
		var road := site.get_node("Street%d"%side) as Node3D
		if not road.get_meta("traffic"): continue
		var span: float = road.get_meta("span")
		var vehicles := []
		# 两个路口相隔整数个车距，停车时车头均停在停止线前。
		var intervals := maxi(1,floori(2*span/15.6))
		var gap := 2*span/intervals
		var extent: Vector2 = site.get_meta("extent")
		var margin := ceili((extent[side%2]-span)/gap)
		var count := intervals+2*margin+1
		for direction in [-1,1]:
			for row in range(count):
				var car := Forecourt.CARS[(side+row+2)%3].instantiate() as Node3D
				car.get_node("Body").collision_layer = 0
				car.rotation.y = direction*PI*.5
				car.position.z = LANE+direction*1.1
				road.add_child(car)
				vehicles.append({"node":car,"dir":direction,"row":row})
		roads.append({"inverse":(site.transform*road.transform).affine_inverse(),"span":span,
			"axis":side%2,"crossing":span-Forecourt.INSET,"gap":gap,"count":count,"start":-span-STOP-gap*margin,"lights":road.get_node("Signals").get_children(),"vehicles":vehicles,"green":null})

func tick(time: float) -> void:
	for i in roads.size():
		var road: Dictionary = roads[i]
		# 对向同步，横纵交替放行。换向前留出全停的行人过街时间。
		var clock: float = time+road.axis*PERIOD
		var phase := fposmod(clock,2*PERIOD)
		var green := phase < GREEN_TIME or phase >= PERIOD
		road.remaining = GREEN_TIME-phase if phase<PERIOD else 2*PERIOD-phase+GREEN_TIME
		if road.green!=green:
			road.green = green
			for pole in road.lights:
				pole.get_node("Red").visible = not green
				pole.get_node("Green").visible = green
		var advance := floorf(clock/(2*PERIOD))+smoothstep(GREEN_TIME,PERIOD,phase)
		for v in road.vehicles:
			var car: Node3D = v.node
			# 只在道路延伸段尽头回收。同一辆车连续穿过两处路口。
			car.position.x = v.dir*(road.start+road.gap*fposmod(v.row+advance,road.count))
			if not green: car.pose(0,0,advance*road.gap,0)

func _local(road: Dictionary, at: Vector2) -> Vector2:
	return Motion._xz(road.inverse*Motion._world(at))

func wait_for_gap(at: Vector2, heading: Vector2) -> bool:
	for road in roads:
		var q := _local(road,at)
		var next := _local(road,at+heading*.38)
		if absf(q.x)>road.span+LANE: continue
		if absf(q.y-LANE)>=2.21 and absf(next.y-LANE)<2.21 and road.remaining<1.8: return true
	return false

func contact(race, p: Dictionary) -> void:
	var at := Vector2(p.x,p.z)
	var on_road := false
	for road in roads:
		var q := _local(road,at)
		if absf(q.y-LANE)>2.18 or absf(q.x)>road.span+LANE: continue
		if road.green:
			on_road = true
			continue
		for v in road.vehicles:
			var car: Node3D = v.node
			if not car.visible or absf(car.position.z-q.y)>.83: continue
			var half: float = car.get_node("Body/Shape").shape.size.z*.5
			if absf(car.position.x-q.x)>half+.19: continue
			var safe: Vector2 = p.safe
			p.x = safe.x
			p.z = safe.y
			p.cx = p.x
			p.cz = p.z
			p.vx = 0.0
			p.vz = 0.0
			p.hit_at = race.g.t
			p.lost_item = -1
			if p.cargo:
				var bag: Array = p.cargo.pick_random()
				var loss: Array = bag.pop_at(randi_range(0,bag.size()-1))
				p.lost_item = loss[0]
				if loss.size()>2:
					p.extra[loss[0]] += 1
					p.score -= loss[2]
				else:
					p.left[loss[0]] += 1
					p.score -= 100
				race._return_unit(loss[1])
				if bag.is_empty(): p.cargo.erase(bag)
				p.parcels = p.cargo.size()
			return
		on_road = true
	if not on_road: p.safe = at
