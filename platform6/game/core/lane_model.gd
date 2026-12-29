extends RefCounted
# Lantern Lane: a repeatable evening below the apartment. Pure rules, no scene.
# "Moments" are fictional and earned only by doing things here. There is no
# purchase, chance roll, clock, streak or expiry; an evening ends when the player
# decides, and repeating an activity stays possible but pays once per evening.
const SCHEMA_VERSION := 1
const DATA_PATH := "res://data/lane.json"
const WEATHER := ["after_rain","drizzle","clear","mist"]
const VISITORS := ["rafi","mira","conductor"]
const QUESTS := ["flood","lamplighter"]
const SLOTS := ["scarf","jacket"]
const MAX_PHOTOS := 12
const MAX_COUNT := 1000000
static var _content: Dictionary = {}
var data: Dictionary

func _init(): data = defaults()

static func content() -> Dictionary:
	if _content.is_empty(): _content = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	return _content

static func defaults() -> Dictionary:
	return {"schema_version":SCHEMA_VERSION,"active":false,"evening":1,"moments":0,"earned":0,"spent":0,
		"tonight":[],"heard":{"rafi":0,"mira":0,"conductor":0},"photos":[],"photo_serial":0,"owned":[],
		"wearing":{"scarf":"","jacket":""},"fares":0,"activities":0,"position":[]}

func snapshot() -> Dictionary: return data.duplicate(true)

func plan(evening: int = -1) -> Dictionary:
	# Every evening is derived from its number, so a saved evening reloads the
	# same. Cycles of 4, 3, 8, 2 and 16 give 48
	# distinct evenings before an arrangement comes round again.
	var n: int = (data.evening if evening < 0 else evening)-1
	var c := content()
	var pick := func(list: Array): return list[n%list.size()]
	return {"weather":pick.call(WEATHER),"visitor":pick.call(VISITORS),"errand":c.errands[(n*5)%c.errands.size()],
		"quest":QUESTS[n%2],"talk":n%3,"cat":(n*2)%3,"line":c.lines[(n*7)%c.lines.size()],"greeting":n%c.arrival.again.size()}

func done(activity: String) -> bool: return activity in data.tonight
func owns(id: String) -> bool: return id in data.owned

static func item(id: String) -> Dictionary:
	for entry in content().shop: if entry.id == id: return entry
	return {}

func apply(action: String, value: Variant = null) -> bool:
	var before := snapshot()
	if _apply(action,value) and valid(data): return true
	data = before
	return false

func _apply(action: String, value: Variant) -> bool:
	match action:
		"enter": data.active = true
		"leave": data.active = false
		"position":
			if not value is Vector3 or not value.is_finite(): return false
			data.position = [roundi(value.x*100.0),roundi(value.z*100.0)] # whole centimetres survive JSON exactly
		"complete":
			if not value is String or not content().earn.has(value): return false
			data.activities += 1
			if done(value): return true # welcome, simply unpaid
			data.tonight.append(value)
			data.moments += int(content().earn[value])
			data.earned += int(content().earn[value])
		"heard":
			if value != plan().visitor: return false
			data.heard[value] = mini(data.heard[value]+1,content().listening[value].beats.size())
		"photo":
			if not value is String or not (value == "nothing" or content().photos.has(value)): return false
			data.photo_serial += 1
			data.photos.append({"subject":value,"evening":data.evening,"serial":data.photo_serial})
			while data.photos.size() > MAX_PHOTOS: data.photos.pop_front()
		"buy":
			var entry := item(str(value))
			if entry.is_empty() or data.moments < int(entry.cost): return false
			var repeatable: bool = entry.get("repeat",false)
			if owns(entry.id) and not repeatable: return false
			data.moments -= int(entry.cost)
			data.spent += int(entry.cost)
			if repeatable: data.fares += 1
			else: data.owned.append(entry.id)
			if entry.kind == "wear": data.wearing[entry.slot] = entry.id
		"wear":
			# {"slot":"scarf","id":""} returns to the original clothes.
			if not value is Dictionary or value.get("slot") not in SLOTS: return false
			var id := str(value.get("id",""))
			if id != "" and (not owns(id) or item(id).get("slot") != value.slot): return false
			data.wearing[value.slot] = id
		"next_evening":
			data.evening += 1
			data.tonight = []
			data.position = []
		_: return false
	return true

func place() -> Vector3: return Vector3(data.position[0]*0.01,0.05,data.position[1]*0.01)

static func whole(value: Variant, low: int = 0, high: int = MAX_COUNT) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(value) and value == floor(value) and value >= low and value <= high

static func valid(c: Variant) -> bool:
	if not c is Dictionary: return false
	var shape := defaults()
	for key in shape:
		if not c.has(key): return false
		if shape[key] is Dictionary and not c[key] is Dictionary: return false
		if shape[key] is Array and not c[key] is Array: return false
	if not whole(c.schema_version,SCHEMA_VERSION,SCHEMA_VERSION) or typeof(c.active) != TYPE_BOOL: return false
	for key in ["moments","earned","spent","photo_serial","fares","activities"]: if not whole(c[key]): return false
	if not whole(c.evening,1): return false
	# Moments cannot appear from an edited or damaged file.
	if c.moments != c.earned-c.spent: return false
	var seen := []
	for id in c.tonight:
		if not id is String or not content().earn.has(id) or id in seen: return false
		seen.append(id)
	for who in VISITORS: if not whole(c.heard.get(who),0,content().listening[who].beats.size()): return false
	if c.photos.size() > MAX_PHOTOS: return false
	for photo in c.photos:
		if not photo is Dictionary or not (photo.get("subject") == "nothing" or content().photos.has(photo.get("subject"))): return false
		if not whole(photo.get("evening"),1) or not whole(photo.get("serial"),1): return false
	seen = []
	for id in c.owned:
		if not id is String or item(id).is_empty() or id in seen: return false
		seen.append(id)
	for slot in SLOTS:
		var worn = c.wearing.get(slot)
		if not worn is String or (worn != "" and (worn not in c.owned or item(worn).get("slot") != slot)): return false
	if c.position.size() not in [0,2]: return false
	for value in c.position: if not whole(value,-10000,10000): return false
	return true

func restore(value: Variant) -> bool:
	if not valid(value): return false
	var next: Dictionary = defaults()
	for key in next: next[key] = value[key].duplicate(true) if value[key] is Dictionary or value[key] is Array else value[key]
	# JSON returns every number as a float.
	for key in ["schema_version","evening","moments","earned","spent","photo_serial","fares","activities"]: next[key] = int(next[key])
	for who in next.heard: next.heard[who] = int(next.heard[who])
	for i in next.position.size(): next.position[i] = int(next.position[i])
	for photo in next.photos:
		photo.evening = int(photo.evening)
		photo.serial = int(photo.serial)
	data = next
	return true
