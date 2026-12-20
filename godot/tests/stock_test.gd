extends SceneTree

const Race = preload("res://race.gd")


func _initialize() -> void:
	_run.call_deferred()


func _visible(stalls, slot: int) -> int:
	var count := 0
	for group in stalls._groups[slot]:
		count += group.active.visible_instance_count
	return count


func _run() -> void:
	var game := preload("res://shopping.tscn").instantiate()
	root.add_child(game)
	var sound = game.sound
	assert(sound.music.playing and sound.music.stream==sound.LOBBY)
	for track in [sound.LOBBY,sound.RACE,sound.RUSH,sound.RESULTS]:
		assert(track.loop and track.get_length()>20.0)
	for muted in [true,false]:
		game.ui._buttons.mute.pressed.emit()
		assert(AudioServer.is_bus_mute(0)==muted)
	assert(not game.get_node("Market/Store/PipMart").has_node("C11_地面导向"))
	var camera_at: Vector3 = game.cam.position
	game._process(0.05)
	assert(not camera_at.is_equal_approx(game.cam.position))
	var avatar = game.world._shoppers[0].avatar
	for i in 4:
		game.session.command("skin",i)
		game._process(0.016)
		assert(game.ui._picker.visible and game.ui._picker.selected==i)
		assert(avatar.skin==i and avatar._bag.get_parent()==avatar._rig)
		assert(avatar._model.scene_file_path==avatar.MODELS[i].resource_path)
		assert(avatar.stars.get_child_count()==3)
	var race: Race = game.session.race
	var stalls = game.world._stalls
	var p: Dictionary = race.g.p[0]
	var total := 0
	stalls.sync(race.g.taken)
	for shelf in Race.shelves:
		var slot := shelf.slot
		assert(_visible(stalls,slot)==shelf.capacity)
		assert(race.positions[slot].size()==shelf.capacity)
		total += shelf.capacity
		p.cx = shelf.center.x
		p.cz = shelf.center.y+1.2
		race._take_unit(p,slot)
		stalls.sync(race.g.taken)
		assert(_visible(stalls,slot)==shelf.capacity-1 and p.bag==[shelf.item])
		p.bag.clear()
		var source: Array = p.sources.pop_back()
		assert(stalls.origin(source).y>0.0)
		race._return_unit(source)
		stalls.sync(race.g.taken)
		assert(_visible(stalls,slot)==shelf.capacity)
	print("Checked pickup and restoration on ",Race.shelves.size()," displays with ",total," units")

	# Simultaneous requests for the last unit of the nearest strawberry stand.
	race.seat(["local","guest"])
	race.deal()
	race.g.taken[6]=range(Race.shelves[6].capacity-1)
	for shopper in [p,race.g.p[1]]:
		shopper.timer=0.0
		shopper.phase="shop"
		shopper.x=-18.0
		shopper.z=2.13
		shopper.cx=-18.0
		shopper.cz=1.0
	race.step({"local":{"e":1},"guest":{"e":1}},1.0/60)
	stalls.sync(race.g.taken)
	var guest: Dictionary = race.g.p[1]
	assert(p.bag==[0] and guest.bag.is_empty() and race.nearby(guest).kind=="empty")
	assert(_visible(stalls,6)==0 and _visible(stalls,1)==24)
	guest.left.fill(0)
	guest.left[0]=2
	assert(race.target(guest).x < -22)
	race.seat(["guest"])
	stalls.sync(race.g.taken)
	assert(_visible(stalls,6)==1)
	race.reset(2,true)
	stalls.sync(race.g.taken)
	assert(_visible(stalls,6)==48)
	race.deal()
	var bot: Dictionary = race.g.p[0]
	bot.phase="shop"
	bot.x=-18.0
	bot.z=2.13
	bot.cx=-18.0
	bot.cz=1.0
	bot.left.fill(0)
	bot.left[0]=2
	race.g.taken[6]=range(48)
	for tick in 600:
		race.step({},1.0/60)
		if bot.bag.size()==2: break
	assert(bot.bag==[0,0] and bot.sources.all(func(s):return s[0]==1))
	print("Last unit, alternate shelf, leaving, restocking and AI rerouting passed")

	game.session.command("practice")
	race.g.bots = false
	race.g.countdown = 0
	p = race.g.p[0]
	p.phase = "shop"
	game._process(0.016)
	assert(avatar.skin==3 and not game.ui._picker.visible)
	assert(sound.music.stream==sound.RACE)
	assert(game.ui._data.guide.is_empty())
	race._take_unit(p,27)
	race._take_unit(p,37)
	game.ui._buttons.find.pressed.emit()
	game._physics_process(1.0/60)
	game._process(0.016)
	assert(sound.voices.pick.playing)
	sound.voices.pick.stop()
	game._present()
	assert(not sound.voices.pick.playing)
	assert(game.world._guide.visible and game.world._tills[1].visible)
	assert(game.ui._data.guide.is_empty() and is_equal_approx(game.world._tills[1].position.z,Race.CHECKOUT_Z))
	assert(race.guide(p).item==p.items[0] and game.ui._buttons.find.disabled)
	for i in 130: race.step({},1.0/60)
	assert(race.g.taken[27].is_empty() and race.g.taken[37]==[0])
	assert(p.sources[0]==[27,-1])
	race._take_unit(p,27)
	race._return_unit(p.sources.pop_front())
	p.bag.pop_front()
	assert(race.g.taken[27].size()==1)
	for i in 600: race.step({},1.0/60)
	game._process(0.016)
	assert(race.g.taken[37].is_empty() and not game.world._guide.visible)
	assert(game.ui._buttons.find.disabled)
	p.x=3.3
	p.cx=3.3
	p.z=8.5
	p.cz=9.63
	game._physics_process(1.0/60)
	game._process(0.016)
	assert(p.phase=="shop" and not game.world._locks[0].visible and game.ui._data.guide.is_empty())
	p.z=11.67
	p.cz=12.8
	game._physics_process(1.0/60)
	game._process(0.016)
	assert(p.phase=="locked" and game.world._rings[0].visible and game.world._locks[0].visible)
	assert(not game.world._tills[1].visible and game.ui._buttons.action.visible)
	game.ui._buttons.action.pressed.emit()
	game._physics_process(1.0/60)
	game._process(0.016)
	assert(p.phase=="scan" and not game.world._rings[0].visible)
	for i in 160: game._physics_process(1.0/60)
	game._process(0.016)
	assert(p.phase=="exit" and not game.ui._buttons.action.visible and not game.world._shoppers[0].cart.visible)
	assert(sound.voices.checkout.playing)
	sound.voices.checkout.stop()
	game._present()
	assert(not sound.voices.checkout.playing)
	assert(is_equal_approx(p.x,3.3) and is_equal_approx(p.z,16.45) and "OUT" in game.ui._data.guide)
	var canvas: Transform2D = game.ui._root.get_global_transform_with_canvas()
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = canvas * Vector2(90,300)
	game.ui._input(touch)
	var drag := InputEventScreenDrag.new()
	drag.position = canvas * Vector2(135,300)
	game.ui._input(drag)
	for i in 12:
		game._physics_process(1.0/60)
		game._process(0.016)
	assert(p.x>4.3 and p.phase=="exit")
	touch.pressed = false
	game.ui._input(touch)
	game._physics_process(1.0/60)
	assert(p.vx==0 and p.vz==0)
	# Local victim's HUD and model while the opponent hits the handle.
	race.seat(["local","guest"])
	guest=race.g.p[1]
	p.phase="shop"
	p.shield=0.0
	p.x=-12.4
	p.cx=p.x
	p.z=Race.REACH
	p.cz=0
	race._take_unit(p,27)
	guest.phase="shop"
	guest.dash=0.1
	guest.cx=-12.95
	guest.x=guest.cx-Race.REACH
	guest.cz=0.565
	guest.z=guest.cz
	for i in 24: game._physics_process(1.0/60)
	game._process(0.016)
	var model=game.world._shoppers[0]
	assert(sound.voices.combo.playing)
	assert(p.phase=="loose" and model.avatar.stars.visible and model.avatar._anim.current_animation=="die")
	assert(model.cart.visible and model._cargo[0].visible and game.world._recover.visible)
	assert(model.cart.position.y>0 and model.cart.position.x>-12.4)
	assert(game.ui._data.stunned and not game.ui._buttons.action.visible)
	for i in 70: game._physics_process(1.0/60)
	game._process(0.016)
	assert(not model.avatar.stars.visible and game.ui._buttons.action.disabled and not game.ui._buttons.dash.visible)
	game.ui.stick=Vector2(1,-0.5).normalized()
	for i in 22: game._physics_process(1.0/60)
	game.ui.stick=Vector2.ZERO
	game._process(0.016)
	assert(not game.ui._buttons.action.disabled and is_equal_approx(model.cart.rotation.y,p.cart_yaw))
	touch.position=canvas*game.ui._buttons.action.get_rect().get_center()
	touch.pressed=true
	game.ui._input(touch)
	game._physics_process(1.0/60)
	game._process(0.016)
	assert(p.phase=="shop" and not game.world._recover.visible and game.ui._buttons.dash.visible and p.bag==[14])
	assert(sound.voices.cart.playing)
	race.g.t=Race.DURATION-20
	game._present()
	assert(sound.music.stream==sound.RUSH)
	sound.voices.scan.stop()
	p.phase="scan"
	p.register=1
	p.timer=0.0
	p.left.fill(0)
	p.left[14]=1
	p.score=1700
	game._physics_process(1.0/60)
	game._process(0.016)
	assert(game.session.phase=="results" and not game.ui._data.ended and p.score==2300)
	assert(sound.music.stream==sound.RESULTS and sound.voices.scan.playing and sound.voices.checkout.playing)
	assert(not model.visible and not race.busy(1) and game.ui._data.scores[0].complete)
	assert(game.world._shoppers[1].visible and game.ui._data.scores.size()==2)
	await sound.voices.checkout.finished
	game.queue_free()
	# Give the audio mixer time to release pending playbacks before shutdown.
	await create_timer(0.15).timeout
	print("Stock, finder, checkout, manual exit, knockdown FX, touch recovery and audio passed")
	quit()
