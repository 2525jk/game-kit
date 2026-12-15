extends SceneTree
func _init() -> void:
	var bad := 0
	for path in _walk("res://addons/game_kit"):
		if path.ends_with(".gd") or path.ends_with(".gdshader") or path.ends_with(".tscn") or path.ends_with(".tres"):
			var r = load(path)
			if r == null:
				print("FAILED ", path); bad += 1
			elif r is Script and not r.can_instantiate() and not path.ends_with("plugin.gd"):
				print("NOT INSTANTIABLE ", path); bad += 1
	print("checked, bad=", bad)
	quit(bad)
func _walk(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir): out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir): out += _walk(dir + "/" + d)
	return out
