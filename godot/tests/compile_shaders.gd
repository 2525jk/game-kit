extends SceneTree
## Draws a rect with every kit shader for a few frames, so the renderer compiles them all.
## Needs a real renderer (xvfb-run on Linux); shader errors show in the output as
## "SHADER ERROR". Usage: godot --path godot -s res://tests/compile_shaders.gd
var _frames := 0
func _init() -> void:
	var x := 0
	for f in Array(DirAccess.get_files_at("res://addons/game_kit/shaders")) + _lighting():
		if not f.ends_with(".gdshader"):
			continue
		var path: String = f if f.begins_with("res://") else "res://addons/game_kit/shaders/" + f
		var rect := ColorRect.new()
		rect.size = Vector2(16, 16)
		rect.position = Vector2(x % 640, 16 * (x / 640))
		x += 16
		var material := ShaderMaterial.new()
		material.shader = load(path)
		rect.material = material
		root.add_child(rect)
		print("drawing ", path)
func _lighting() -> Array:
	var out := []
	for f in DirAccess.get_files_at("res://addons/game_kit/lighting"):
		out.append("res://addons/game_kit/lighting/" + f)
	out.append("res://addons/game_kit/fx/screen_fx.gdshader")
	return out
func _process(_d: float) -> bool:
	_frames += 1
	if _frames > 5:
		quit()
	return false
