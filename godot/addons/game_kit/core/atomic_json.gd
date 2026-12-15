class_name AtomicJson
extends RefCounted
## Crash-safe JSON files for saves and settings. write() saves to `path.tmp` first and only
## then renames it over `path`, so a crash, a power cut or a full disk mid-write leaves the
## last good save intact instead of a half-written one. read() also picks up a `.tmp` that
## was written but never renamed (the game stopped between the two steps).
## Harvested from roguelike-s0ftware's SaveManager.
##
##   AtomicJson.write("user://saves/profile_1.json", {"name": "Owl", "wins": 3})
##   var data: Dictionary = AtomicJson.read("user://saves/profile_1.json")  # {} if none


## Writes `data` to `path` atomically. Returns OK, or the error (logged) with the old file kept.
static func write(path: String, data: Dictionary, indent: String = "\t") -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var temp_path: String = path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write %s (%s)" % [temp_path, error_string(FileAccess.get_open_error())])
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data, indent))
	var error: Error = file.get_error()
	file.close()
	if error != OK:
		push_error("Could not write %s (%s)" % [temp_path, error_string(error)])
		return error  # (the last good file stays where it is)
	error = DirAccess.rename_absolute(temp_path, path)
	if error != OK:
		push_error("Could not replace %s (%s)" % [path, error_string(error)])
	return error


## The dictionary saved at `path`, or {} if there is none or it doesn't parse. Note JSON
## brings ints back as floats and dictionary keys as strings.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		path += ".tmp"
		if not FileAccess.file_exists(path):
			return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## Deletes the file at `path` and any leftover `.tmp` of it (which read() would otherwise
## pick up as the save).
static func remove(path: String) -> void:
	for file_path in [path, path + ".tmp"]:
		if FileAccess.file_exists(file_path):
			DirAccess.remove_absolute(file_path)
