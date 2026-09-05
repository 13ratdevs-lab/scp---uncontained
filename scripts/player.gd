extends CharacterBody2D


const SPEED = 300.0
var is_attacking: bool = false

func _physics_process(_delta: float) -> void:
	
	# Attack and attack animation
	if Input.is_action_just_pressed("attack") and not is_attacking:
		is_attacking = true 
		$AnimatedSprite2D.play("Attack")
		print("attack")
		return
		
	#Telling character what to do
	process_movement()
	move_and_slide()
	look_at(get_global_mouse_position())

# Movement and Animations

func process_movement() -> void: 
		# Get the input direction and handle the movement/deceleration.
	# As good practice, you should replace UI actions with custom gameplay actions.
	var direction := Input.get_vector("left", "right", "up", "down")

	velocity = direction * SPEED

func process_animation() -> void:
	if is_attacking:
		return

#Attacking 


func _on_animated_sprite_2d_animation_finished() -> void:
	if is_attacking:
		is_attacking = false
