extends Area2D

@export var speed: float = 950
@export var damage: int = 10
@export var stun_amount: int = 2
var direction: Vector2 = Vector2.RIGHT

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	get_tree().create_timer(2.5).timeout.connect(queue_free)
	
func _physics_process(delta: float) -> void:
	position += direction * speed * delta

func _on_body_entered(body: Node2D) -> void:
	if body.name == "Player" or body.is_in_group("Player"):
		if body.has_method("stun_damage"):
			body.stun_damage(stun_amount, global_position)
		if body.has_method("take_damage"):
			body.take_damage(damage, global_position)
		queue_free()
	elif body is TileMapLayer or body is StaticBody2D:
		queue_free()
