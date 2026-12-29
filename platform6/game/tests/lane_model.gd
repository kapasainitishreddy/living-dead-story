extends SceneTree
# Rules, economy and save integrity for Lantern Lane.
const Model = preload("res://core/lane_model.gd")
const Store = preload("res://core/lane_store.gd")
var checks := 0
var failures := 0
func check(ok: bool, message: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: "+message)
func _initialize():
	var c := Model.content()
	var m = Model.new()
	check(Model.valid(m.snapshot()),"defaults are valid")
	# Earning
	var expected := 0
	for id in c.earn:
		expected += int(c.earn[id])
		check(m.apply("complete",id),"complete "+id)
	check(m.data.moments == expected and m.data.earned == expected,"each activity pays its listed amount")
	for id in c.earn: check(m.apply("complete",id),"repeating "+id+" stays allowed")
	check(m.data.moments == expected,"repeats in one evening pay nothing extra")
	check(not m.apply("complete","login_bonus") and not m.apply("complete",7),"unknown income is refused")
	# Spending
	var before: int = m.data.moments
	check(m.apply("buy","scarf_marigold"),"buy a scarf")
	check(m.data.moments == before-4 and m.data.wearing.scarf == "scarf_marigold","cost deducted and worn")
	check(not m.apply("buy","scarf_marigold") and m.data.moments == before-4,"never charged twice for one thing")
	check(m.apply("wear",{"slot":"scarf","id":""}) and m.data.wearing.scarf == "","original scarf always available")
	check(not m.apply("wear",{"slot":"jacket","id":"jacket_plum"}),"cannot wear what is not owned")
	check(not m.apply("wear",{"slot":"jacket","id":"scarf_marigold"}),"a scarf is not a jacket")
	while m.data.moments >= 2: check(m.apply("buy","fare"),"bus fare can be given again")
	var poor: Dictionary = m.snapshot()
	check(not m.apply("buy","home_rug") and m.snapshot() == poor,"unaffordable purchase changes nothing")
	check(m.data.moments >= 0 and m.data.moments == m.data.earned-m.data.spent,"ledger balances")
	# Evenings
	check(m.apply("next_evening") and m.data.evening == 2 and m.data.tonight.is_empty(),"next evening on request")
	check(m.data.owned.has("scarf_marigold"),"belongings survive the night")
	var seen := {}
	for n in range(1,241):
		var plan: Dictionary = m.plan(n)
		seen[str([plan.weather,plan.visitor,plan.errand.id,plan.quest,plan.line])] = true
		check(plan == m.plan(n),"evening %d is reproducible" % n) if n < 6 else null
	check(seen.size() == 48,"48 distinct arrangements before the cycle repeats, found %d" % seen.size())
	# Listening arcs
	for i in 9:
		var who: String = m.plan().visitor
		check(m.apply("heard",who),"hear "+who)
		check(not m.apply("heard","ada"),"only tonight's visitor")
		m.apply("next_evening")
	check(m.data.heard.values().max() <= 4,"arcs stop at their written length")
	for i in 20: m.apply("photo","moon")
	check(m.data.photos.size() == Model.MAX_PHOTOS and m.data.photos[-1].serial == 20,"album keeps the latest twelve")
	check(not m.apply("photo","someone_private"),"only authored subjects")
	check(m.apply("position",Vector3(1.234,0,-5)) and not m.apply("position",Vector3(NAN,0,0)),"positions are finite")
	# Tampering and damage
	for bad in [["moments",9999],["evening",0],["owned",["yacht"]],["tonight",["cook","cook"]],["position",[1]],["schema_version",0],["photos","x"],["wearing",{"scarf":"home_rug","jacket":""}]]:
		var broken: Dictionary = m.snapshot()
		broken[bad[0]] = bad[1]
		check(not Model.new().restore(broken),"reject damaged "+str(bad[0]))
	# Store
	var store = Store.new()
	var path := "user://lane_test/%d.json" % Time.get_ticks_usec()
	check(store.load_snapshot(path).error == "missing","no save yet")
	check(store.save_snapshot(m.snapshot(),path).ok,"save")
	check(store.load_snapshot(path).data == m.snapshot(),"exact round trip through JSON")
	var first: Dictionary = m.snapshot()
	m.apply("next_evening")
	check(store.save_snapshot(m.snapshot(),path).ok,"second save keeps a backup")
	FileAccess.open(path,FileAccess.WRITE).store_string("{half a sa")
	var recovered: Dictionary = store.load_snapshot(path)
	check(recovered.ok and recovered.recovered and recovered.data == first,"damaged save recovers from backup")
	check(store.save_snapshot(m.snapshot(),path).ok,"can save after damage")
	var kept := false
	for file in DirAccess.get_files_at("user://lane_test"): if ".damaged." in file: kept = true
	check(kept,"damaged original retained")
	FileAccess.open(path,FileAccess.WRITE).store_string('{"schema_version":2}')
	check(not store.save_snapshot(m.snapshot(),path).ok and FileAccess.get_file_as_string(path) == '{"schema_version":2}',"a newer save is never overwritten")
	# Content
	for entry in c.shop: check(entry.cost > 0 and entry.kind in ["wear","home","pantry","kindness"],"shop entry "+entry.id)
	for line in c.lines: check(line.length() < 90,"reflection stays one short line")
	for word in ["heal","therapy","cure","journey to wellness","you've got this","!"]:
		for line in c.lines: check(not line.to_lower().contains(word),"reflection makes no promise: "+line)
	print("Lane model checks: %d; failures: %d" % [checks,failures])
	quit(1 if failures else 0)
