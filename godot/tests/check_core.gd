extends SceneTree
## Behaviour checks for the kit's core helpers. Exits non-zero on failure.
## Usage: godot --headless --path godot -s res://tests/check_core.gd
var _fails := 0

func _init() -> void:
	_atomic_json()
	_time_juice.call_deferred()

func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1

func _atomic_json() -> void:
	var path := "user://kit_test/save.json"
	AtomicJson.remove(path)
	_check(AtomicJson.read(path).is_empty(), "read of a missing file is {}")
	_check(AtomicJson.write(path, {"wins": 3, "name": "Owl"}) == OK, "write succeeds")
	var data := AtomicJson.read(path)
	_check(data.get("wins") == 3.0 and data.get("name") == "Owl", "round trip")
	_check(not FileAccess.file_exists(path + ".tmp"), "no .tmp left after a write")
	# A crash between writing the temp file and renaming it: read() recovers the temp.
	AtomicJson.remove(path)
	var orphan := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	orphan.store_string('{"wins": 4}')
	orphan.close()
	_check(AtomicJson.read(path).get("wins") == 4.0, "an orphaned .tmp is recovered")
	AtomicJson.remove(path)
	_check(not FileAccess.file_exists(path + ".tmp"), "remove() clears the .tmp too")

func _time_juice() -> void:
	var juice := TimeJuice.new()
	root.add_child(juice)
	juice.hit_stop(0.1)
	_check(is_equal_approx(Engine.time_scale, juice.hit_stop_scale), "hit_stop freezes")
	juice.slow_motion(0.25)
	_check(is_equal_approx(Engine.time_scale, juice.hit_stop_scale), "slow motion waits for the hit-stop")
	await create_timer(0.15, true, false, true).timeout
	_check(is_equal_approx(Engine.time_scale, juice.slow_scale), "then slows")
	await create_timer(0.2, true, false, true).timeout
	_check(is_equal_approx(Engine.time_scale, 1.0), "then returns to normal in real time")
	juice.slow_motion(0.05)
	Engine.time_scale = 0.5  # another system takes over the clock
	await create_timer(0.1, true, false, true).timeout
	_check(is_equal_approx(Engine.time_scale, 0.5), "leaves a speed it didn't set alone")
	Engine.time_scale = 1.0
	print("core checks, fails=", _fails)
	quit(_fails)
