extends SceneTree
## Renders the demo, clicks a few times, and saves screenshots (needs a display: xvfb-run).
var _frame := 0
var _demo: Node
func _init() -> void:
	_demo = load("res://demo/demo.tscn").instantiate()
	root.add_child(_demo)
func _process(_d: float) -> bool:
	_frame += 1
	if _frame == 40:
		_click(Vector2(250, 200), MOUSE_BUTTON_LEFT)
	if _frame == 43:
		_save("user://demo_hit.png")
	if _frame == 70:
		_click(Vector2(470, 150), MOUSE_BUTTON_RIGHT)
	if _frame == 76:
		_save("user://demo_kill.png")
	if _frame == 160:
		_save("user://demo_calm.png")
		quit()
	return false
func _click(at: Vector2, button: int) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button; e.pressed = true; e.position = at; e.global_position = at
	root.push_input(e)
func _save(path: String) -> void:
	root.get_texture().get_image().save_png(path)
	print("saved ", ProjectSettings.globalize_path(path))
