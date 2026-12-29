extends SceneTree
# Audible contact must coincide with the visible heel strike of the real rig,
# and the planted sole must travel with the ground at every walking pace.
var checks := 0
var failures := 0
func check(ok: bool, message: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + message)
func _initialize(): call_deferred("run")
func run():
	var player = load("res://player/player.gd").new()
	root.add_child(player)
	player.set_physics_process(false)
	player.visual.set_process(false)
	await process_frame
	player.visual.rotation.y = 0.0 # +Z is the rig's forward; measure in that frame
	var prints = load("res://world/wet_footprints.gd").new()
	root.add_child(prints)
	player.footprints = prints
	var heard: Array = []
	player.footstep_contact.connect(func(side: int):
		# Local forward offset of the foot that is supposed to have landed.
		heard.append([side,player.visual.foot_position(side).z-player.visual.foot_position(1-side).z,player.visual.foot_position(side).y])
	)
	const DT := 1.0/60.0
	for pace in [1.4,2.8,4.2]:
		player._reset_footsteps()
		player.last_walk_phase = -1.0
		player.visual.set_locomotion(pace)
		for i in range(40): player.visual.advance_performance(DT)
		player.last_walk_phase = player.visual.walk_phase()
		heard.clear()
		var cycle: float = player.visual.walk_time_scale
		var slip := 0.0
		var samples := 0
		var previous := [player.visual.foot_position(0),player.visual.foot_position(1)]
		for i in range(240):
			player.visual.advance_performance(DT)
			player.advance_footstep(pace*DT,pace,DT,true,player.planted_foot())
			for side in 2:
				var now: Vector3 = player.visual.foot_position(side)
				# Stance only: well after this side's strike, before its toe-off.
				var since := fposmod(player.visual.walk_phase()-[0.96,0.46][side],1.0)
				if since > 0.08 and since < 0.44:
					slip += absf((previous[side].z-now.z)/DT-pace)
					samples += 1
				previous[side] = now
		var expected := 240.0*DT*cycle*2.0
		check(absf(heard.size()-expected) <= 2.0,"%.1f m/s: %d contacts for %.1f visible strides" % [pace,heard.size(),expected])
		var alternating := true
		var leading := true
		for i in heard.size():
			if i > 0 and heard[i][0] == heard[i-1][0]: alternating = false
			if heard[i][1] < 0.2 or heard[i][2] > 0.17: print("  landing offset %.2f height %.3f" % [heard[i][1],heard[i][2]])
			if heard[i][1] < 0.2 or heard[i][2] > 0.17: leading = false
		check(alternating,"%.1f m/s: feet alternate" % pace)
		check(leading,"%.1f m/s: the sounding foot is the one landing in front" % pace)
		print("pace %.1f steps/s %.2f mean planted slip %.2f m/s over %d samples" % [pace,heard.size()/4.0,slip/maxi(1,samples),samples])
		check(samples > 0 and slip/maxi(1,samples) < pace*0.30,"%.1f m/s: planted soles stay with the ground" % pace)
	check(prints.visible_prints() > 20,"contacts press wet prints")
	check(prints.visible_prints() <= prints.CAPACITY,"prints are pooled")
	for i in range(20): prints._process(1.0)
	check(prints.visible_prints() == 0,"prints dry")
	prints.trail(Vector3.ZERO,Vector3(0,0,-6))
	var kept: int = prints.visible_prints()
	for i in range(20): prints._process(1.0)
	check(kept >= 8 and prints.visible_prints() == kept,"an authored trail stays until the scene changes")
	player.queue_free()
	prints.queue_free()
	await process_frame
	print("Planted footstep checks: %d; failures: %d" % [checks,failures])
	quit(1 if failures else 0)
