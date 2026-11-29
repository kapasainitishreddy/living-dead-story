extends RefCounted
## Authored passenger stories. Read-only: no progression, timers, or user text.
const PACK := "res://data/passenger_stories.json"
var stories: Array

func _init():
 stories = load_catalog(PACK)

func words(value: Variant, maximum: int) -> bool:
 return value is String and not value.strip_edges().is_empty() and value.length() <= maximum

func load_catalog(path: String) -> Array:
 var file := FileAccess.open(path, FileAccess.READ)
 if file == null or file.get_length() > 65536: return []
 var payload: Variant = JSON.parse_string(file.get_as_text())
 if not payload is Dictionary or payload.get("version") != 1: return []
 var items: Variant = payload.get("stories")
 if not items is Array or items.is_empty() or items.size() > 24: return []
 var ids := {}
 for item in items:
  if not item is Dictionary: return []
  for field in ["id","name","title","note","intro"]:
   if not words(item.get(field),180 if field != "intro" else 800): return []
  if ids.has(item.id): return []
  ids[item.id] = true
  if not item.get("episodes") is Array or item.episodes.size() != 3: return []
  for part in item.episodes:
   if not part is Dictionary or not words(part.get("title"),90) or not words(part.get("scene"),1800) or not words(part.get("line"),220): return []
   if not part.get("choices") is Array or part.choices.size() != 2: return []
   for choice in part.choices:
    if not choice is Dictionary or not words(choice.get("label"),75) or not words(choice.get("reply"),900): return []
   if part.choices[0].label == part.choices[1].label: return []
 return items

func find(id: String) -> Dictionary:
 for item in stories:
  if item.id == id: return item.duplicate(true)
 return {}

func episode(id: String, index: int) -> Dictionary:
 var item := find(id)
 if item.is_empty() or index < 0 or index >= item.episodes.size(): return {}
 return item.episodes[index]

func featured(visits: Dictionary) -> Dictionary:
 if stories.is_empty(): return {}
 var index := 0
 for count in visits.values():
  if count is int and count >= 0:
   index = (index + count % stories.size()) % stories.size()
 return stories[index].duplicate(true)
