extends SceneTree

var checks := 0
var failures := 0

func check(ok: bool, label: String):
 if ok: checks += 1
 else:
  failures += 1
  printerr("FAIL: " + label)

func _initialize(): call_deferred("run")

func button_in(surface, label: String) -> Button:
 for child in surface.get_children():
  if child is Button and child.text == label: return child
 return null

func run():
 var catalog = load("res://core/passenger_stories.gd")
 if catalog == null:
  check(false, "passenger story feature exists")
  quit(1); return
 var shelf = catalog.new()
 check(shelf.stories.size() == 7, "seven separate lives")
 var ids := {}
 var quotes := {}
 for entry in shelf.stories:
  check(not ids.has(entry.id), "unique arc")
  ids[entry.id] = true
  check(entry.episodes.size() == 3, "three authored scenes for " + entry.id)
  for episode in entry.episodes:
   check(episode.choices.size() == 2 and episode.choices[0].reply != episode.choices[1].reply, "two different replies")
   check(not quotes.has(episode.line), "original, distinct character line")
   quotes[episode.line] = true
 check(shelf.featured({}).id == shelf.stories[0].id, "first featured story")
 for count in range(14):
  check(shelf.featured({"rain_town":count}).id == shelf.stories[count % 7].id, "rotation is repeatable")
 check(shelf.featured({"rain_town":2,"arcade":4}).id == shelf.featured({"arcade":4,"rain_town":2}).id, "visit order does not change selection")
 check(shelf.featured({"rain_town":-1,"arcade":"nope"}).id == shelf.stories[0].id, "bad counters have no effect")
 check(shelf.find("missing").is_empty() and shelf.episode(shelf.stories[0].id,3).is_empty(), "invalid selection opens nothing")
 check(not shelf.load_catalog("res://data/does_not_exist.json").size(), "missing pack fails closed")
 var game = load("res://main.tscn").instantiate()
 game.save_path = "user://passenger_story_campaign_test.json"
 game.journey_save_path = "user://passenger_story_journey_test.json"
 root.add_child(game)
 await process_frame
 var helper = load("res://tests/journey_runtime.gd").new()
 var seed = helper.completed_campaign("sleep")
 helper.free()
 check(game.model.restore(seed), "valid completed campaign seed")
 game.route()
 game.dispatch("journey_enter")
 var before_campaign = game.model.snapshot()
 var before_journey = game.journey.model.snapshot()
 var link = button_in(game.hud.footer,"Passenger Stories")
 check(link != null, "board has Passenger Stories")
 if link:
  link.pressed.emit()
  var arc = shelf.stories[0]
  var select = button_in(game.hud.content,arc.name + " · " + arc.title)
  check(select != null, "shelf links to arc with content note")
  if select:
   select.pressed.emit()
   var next = button_in(game.hud.content,arc.episodes[0].title)
   check(next != null, "arc offers the episode without requiring a ride")
   if next:
    next.pressed.emit()
    var response = button_in(game.hud.content,arc.episodes[0].choices[1].label)
    check(response != null, "episode has a voiced choice")
    if response: response.pressed.emit()
    var back = button_in(game.hud.footer,"Back to this story")
    check(back != null, "reply has a way back")
    if back: back.pressed.emit()
   check(button_in(game.hud.footer,"Back to Passenger Stories") != null, "story has shelf back")
 game.hud.close_all()
 game.resume_controls()
 var world = game.world_container.get_child(0)
 var shelf_target = world.find_child("journey_passenger_stories",true,false)
 check(shelf_target != null and world.find_child("PassengerStoryShelf",true,false) != null,"physical carriage shelf and target")
 if shelf_target:
  game.on_interact(shelf_target)
  check(button_in(game.hud.footer,"A pocket card · Holding lightly") != null,"physical shelf opens same menu")
  var card = button_in(game.hud.footer,"A pocket card · Holding lightly")
  if card: card.pressed.emit()
  check(button_in(game.hud.footer,"Back to Passenger Stories") != null,"pocket card is optional and reversible")
  for entry in shelf.stories:
   game.journey.show_passenger_stories()
   var open_arc = button_in(game.hud.content,entry.name + " · " + entry.title)
   check(open_arc != null,"shelf route "+entry.id)
   if not open_arc: continue
   open_arc.pressed.emit()
   for part in entry.episodes:
    var open_part = button_in(game.hud.content,part.title)
    check(open_part != null,"scene "+part.title)
    if not open_part: continue
    open_part.pressed.emit()
    for pick in part.choices: check(button_in(game.hud.content,pick.label) != null,"response "+pick.label)
    var choose = button_in(game.hud.content,part.choices[0].label)
    if choose: choose.pressed.emit()
    var other = button_in(game.hud.footer,"Read the other reply")
    check(other != null,"other reply available")
    if other: other.pressed.emit()
    var leave_scene = button_in(game.hud.footer,"Back to this story")
    if leave_scene: leave_scene.pressed.emit()
 check(game.model.snapshot() == before_campaign, "story never writes campaign progress")
 check(game.journey.model.snapshot() == before_journey, "story never writes visits, choices, or journal")
 game.hud.close_all()
 game.queue_free()
 await process_frame
 print("PASSENGER STORIES: %d passed, %d failed" % [checks,failures])
 quit(1 if failures else 0)