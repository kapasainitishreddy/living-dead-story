extends RefCounted
# Owns only the Lantern Lane file. Same promises as the other stores: verify
# before replacing, keep a backup, and never overwrite a newer or damaged save.
const Model = preload("res://core/lane_model.gd")
const DEFAULT_PATH := "user://still_here/lane_v1.json"
const MAX_BYTES := 262144

static func result(ok: bool, data: Dictionary = {}, error: String = "", recovered: bool = false) -> Dictionary:
	return {"ok":ok,"data":data,"error":error,"recovered":recovered}

func read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return result(false,{},"missing")
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null: return result(false,{},"unreadable")
	if file.get_length() > MAX_BYTES: return result(false,{},"oversized")
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary: return result(false,{},"damaged")
	var version = json.data.get("schema_version")
	if typeof(version) in [TYPE_INT,TYPE_FLOAT] and version > Model.SCHEMA_VERSION: return result(false,{},"future schema")
	var model := Model.new()
	if not model.restore(json.data): return result(false,{},"damaged")
	return result(true,model.snapshot())

func load_snapshot(path: String = DEFAULT_PATH) -> Dictionary:
	var primary := read_file(path)
	if primary.ok or primary.error == "future schema": return primary
	var backup := read_file(path+".bak")
	if backup.ok: return result(true,backup.data,"The lane was restored from its backup; the damaged file is kept.",true)
	return primary

func save_snapshot(value: Dictionary, path: String = DEFAULT_PATH) -> Dictionary:
	var model := Model.new()
	if not model.restore(value): return result(false,{},"invalid snapshot")
	var old := read_file(path)
	if old.error == "future schema": return result(false,{},"a newer version of the game wrote this save")
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK: return result(false,{},"cannot create the save folder")
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file == null: return result(false,{},"cannot write the save")
	file.store_string(JSON.stringify(model.snapshot()))
	file.close()
	var check := read_file(path+".tmp")
	if not check.ok or check.data != model.snapshot(): return result(false,{},"the new save did not verify")
	if FileAccess.file_exists(path):
		var keep := path+(".bak" if old.ok else ".damaged."+str(Time.get_ticks_usec()))
		if DirAccess.copy_absolute(path,keep) != OK: return result(false,{},"cannot keep the previous save")
	if DirAccess.rename_absolute(path+".tmp",path) != OK: return result(false,{},"cannot replace the save")
	return result(true,model.snapshot())
