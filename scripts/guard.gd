class_name GuardEnemy
extends BaseHuman

@export var bullet_scene: PackedScene
@export var fire_cooldown: float = 1.2
@export var preferred_combat_distance: float = 260.0

var can_shoot: bool = true
var shoot_timer: Timer

@onready var muzzle: Marker2D = $Muzzle
@onready var gunshot: AudioStreamPlayer2D = $Gunshot

func _ready() -> void:
	armed_dangerous = true
	faction_group = "Guard"

	shoot_timer = Timer.new()
	add_child(shoot_timer)
	shoot_timer.one_shot = true
	shoot_timer.timeout.connect(func(): can_shoot = true)
	super._ready()

func find_hiding_spot(_max_radius: float) -> Marker2D:
	return null
	
func _physics_process(delta: float) -> void:
	if is_alive and current_state == States.SCARED and has_last_known_position:
		_check_los()
		if current_state == States.CHASED:
			super._physics_process(delta)
			return
		var dist_to_last_pos := global_position.distance_to(last_known_player_position)
		if dist_to_last_pos < 28.0:
			has_last_known_position = false
		else: 
			var dir := (last_known_player_position - global_position).normalized()
			var safe_dir := get_wall_safe_direction(dir, dir)
			velocity = safe_dir * (SPEED * 0.75)
			rotation = rotate_toward(rotation, velocity.angle(), 6.0 * delta)
			move_and_slide()
			
			if is_on_wall():
				has_last_known_position = false
			return
	super._physics_process(delta)
func _flee(delta: float) -> void:
	if not player_in_range:
		return
	var to_player := player_in_range.global_position - global_position
	var dist := to_player.length()
	var dir_to_player := to_player.normalized()
	
	rotation = rotate_toward(rotation, dir_to_player.angle(), 10.0 * delta)
	
	var desired_dir := Vector2.ZERO
	if dist < preferred_combat_distance:
		desired_dir = -dir_to_player
	elif dist > preferred_combat_distance + 120.0:
		desired_dir = dir_to_player * 0.5
	
	var move_dir := get_wall_safe_direction(desired_dir, dir_to_player)
	velocity = velocity.lerp(move_dir * (SPEED * 0.65), 8.0 * delta)
	
	if can_shoot and has_clear_shot():
		fire_weapon(dir_to_player)
	
func get_wall_safe_direction(desired_dir: Vector2, dir_to_player: Vector2) -> Vector2:
	if desired_dir == Vector2.ZERO:
		return Vector2.ZERO
	var num_rays := 16
	var check_dist := 75.0
	var best_dir := Vector2.ZERO
	var best_score := -99999.0
	
	for i in range(num_rays):
		var angle := i * (PI * 2.0 / num_rays)
		var candidate := Vector2.RIGHT.rotated(angle)
		var score := candidate.dot(desired_dir) * 2.0
		
		score -= candidate.dot(dir_to_player) * 0.5
		ray_cast_walls.target_position = candidate.rotated(-rotation) * check_dist
		ray_cast_walls.force_shapecast_update()
		
		if ray_cast_walls.is_colliding():
			var safe_fraction := ray_cast_walls.get_closest_collision_safe_fraction()
			score -= 15.0 * pow(1.0 - safe_fraction, 2.0)
			
		if score > best_score:
			best_score = score
			best_dir = candidate
	return best_dir

func has_clear_shot() -> bool:
	ray_cast_2d.target_position = ray_cast_2d.to_local(player_in_range.global_position)
	ray_cast_2d.force_raycast_update()
	if ray_cast_2d.is_colliding():
		return ray_cast_2d.get_collider() == player_in_range
	return false
	
func fire_weapon(shoot_dir: Vector2) -> void:
	if not bullet_scene:
		return
	gunshot.play()
	can_shoot = false
	shoot_timer.wait_time = fire_cooldown
	shoot_timer.start()
	var bullet := bullet_scene.instantiate()
	get_tree().current_scene.add_child(bullet)
	var spawn_pos := muzzle.global_position if (muzzle and muzzle.global_position.distance_to(global_position) < 100) else (global_position + shoot_dir * 24)
	bullet.global_position = spawn_pos
	bullet.direction = shoot_dir
	bullet.rotation = shoot_dir.angle()
