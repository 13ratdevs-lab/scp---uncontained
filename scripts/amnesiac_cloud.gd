extends Area2D

@export var cloud_duration: float = 12.0
@onready var particles: GPUParticles2D = $GPUParticles2D

func _ready() -> void:
	scale = Vector2(1.5, 1.5)
	var emit_time: float = max(0.5, cloud_duration - particles.lifetime)
	get_tree().create_timer(emit_time).timeout.connect(func(): particles.emitting = false)
	get_tree().create_timer(cloud_duration).timeout.connect(queue_free)

func _physics_process(delta: float) -> void:
	for body in get_overlapping_bodies():
		if body.has_method("build_amnesia"):
			body.build_amnesia(delta)
