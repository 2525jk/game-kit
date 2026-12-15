extends CPUParticles2D
## Fires once when spawned and frees itself when finished.


func _ready() -> void:
	finished.connect(queue_free)
	emitting = true
