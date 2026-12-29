extends Node
## The episode lives in the existing HUD and deliberately never calls either save store.
var game
var scene
var prose: Label
var intro: Label
var primary: Button
var alternate: Button
var selection := ""
var return_to: Callable
var phase := 0

func play(owner_, destination: Callable):
 game = owner_
 return_to = destination
 game.hud.clear()
 game.hud.modal.show()
 game.hud.layout_mode = "story"
 game.player.set_controls_enabled(false)
 scene = load("res://world/rafi_carriage.gd").new()
 scene.settings_source = game.audio
 game.hud.content.add_child(scene)
 game.hud.text("Holding Lightly  /  Rafi",27)
 game.hud.text("An optional story. Nothing here changes your save.",16)
 intro = game.hud.content.get_child(-1)
 game.hud.text("",20)
 prose = game.hud.content.get_child(-1)
 primary = game.hud.button("",advance)
 alternate = game.hud.button("",choose_alternate)
 for option in [primary,alternate]:
  option.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 game.hud.button("Return to the game",exit_story)
 scene.manage_button = false
 scene.show_phone()
 scene.shot_settled.connect(arrived)
 options("Notice the urge to refresh","",
  "The last train has reached the dark stretch between stations. Rafi's interview was on Friday. He wakes his phone again even though it didn't buzz.")

func options(a: String,b: String,line: String):
 prose.text = line
 primary.text = a
 primary.visible = not a.is_empty()
 alternate.text = b
 alternate.visible = not b.is_empty()
 if primary.visible: primary.grab_focus()
 else: game.hud.content.get_parent().grab_focus()

func advance():
 match phase:
  0:
   phase = 1
   scene.dim_phone()
   options("Put one follow-up on tomorrow's list","Ask a friend to walk to the station with him",
    "Rafi catches himself reading the blank inbox as a verdict. He knows two things: he sent the application, and they haven't replied. He also knows what he wants. That's not the same as knowing what happens next.")
  1: choose_action("follow_up")
  2:
   phase = 3
   scene.advance()
   options("Look out with Rafi","",
    "His palm has stripes from the handle. He sets the bag down. The interview still matters. For a moment, he doesn't have to hold anything.")
  3:
   phase = 4
   scene.advance()
   if not scene.arrival_announced:
    options("","","Canvas brushes wood. For a beat there's only the sound of the carriage.")
  5: close_scene("window")
  6: show_notes()

func choose_alternate():
 if phase == 1: choose_action("friend")
 elif phase == 5: close_scene("rail")

func choose_action(id: String):
 selection = id
 phase = 2
 var response := "He writes one line on the back of his ticket: follow up tomorrow. He doesn't have to spend the ride deciding it again."
 if id == "friend":
  response = "He asks Inez to meet him at the station. She replies: 'Outside the bakery. I'll bring gloves.' It's not the answer he was waiting for, but it is an answer."
 options("Set the bag under the seat","",response+"\n\n“I can want the door to open without spending the whole night with my ear against it.”")

func arrived():
 if phase != 4: return
 phase = 5
 options("Watch the kitchen window","Listen to the wheels",
  "The glass picks up warm light from the houses below. Rafi's phone is still face down. Stay with one small thing for the rest of this stretch.")

func close_scene(detail: String):
 phase = 6
 scene.custom_minimum_size.y = 142
 intro.hide()
 var noticed := "In an upstairs kitchen, someone shakes a red towel straight before drying a plate. By the time Rafi spots the second plate, the window is gone."
 if detail == "rail":
  scene.cue("rail")
  noticed = "At a join in the track the wheels sound twice, then once. Rafi waits for the rhythm to repeat. It doesn't. The next stretch is quieter."
 var next := "Tomorrow, he'll send the follow-up he wrote on the ticket."
 if selection == "friend": next = "At the station, Inez is waiting. Tomorrow, the application will still be there."
 options("Read the sources and story lessons","",
  noticed+"\n"+next+" Tonight there's no job reply. Rafi leaves the phone face down.")
 game.hud.text("“A good moment doesn't owe me a good ending.”",21)
 var last: Label = game.hud.content.get_child(-1)
 last.add_theme_color_override("font_color",Color("#f3ce99"))

func show_notes():
 game.hud.clear()
 game.hud.modal.show()
 game.hud.layout_mode = "story"
 game.hud.text("What the other passengers are practicing",26)
 game.hud.text("Rafi notices an urge, separates fact from fear, does one thing within his reach, and gives the next minute back to his life. No result is awarded.\n\nAda: set a boundary without waiting for agreement.\nNoor: don't make an apology the price of moving forward.\nMira: keep a good memory without reopening the relationship.\nJo: ask someone to stand with you; detachment is not silence about bullying.\nThe conductor: turn money shame into a date, a number, and a call.\nLeena: separate other people's timeline from your own.",19)
 game.hud.text("Reading notes",23)
 game.hud.text("Ungrasp informed the order: notice before trying to let go. Bhagavad Gita 2.47–48: do your part without requiring a particular result. Yoga Sutras 1.12–15: steady practice and non-grasping. Thich Nhat Hanh's dishwashing essay informed the ordinary attention at the window. Affect labeling and self-distancing experiments helped shape the first beat; they don't prove a game teaches or treats anything. The dialogue and quotes are original.",18)
 var replay = game.hud.button("Play again",func():
  var previous_exit = return_to
  queue_free()
  game.journey.show_holding_lightly(previous_exit)
 )
 game.hud.button("Return to the game",exit_story)
 replay.grab_focus()

func exit_story():
 var callback := return_to
 queue_free()
 callback.call()
