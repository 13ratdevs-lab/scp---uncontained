class_name BaseHuman
extends CharacterBody2D

@export var voicebox_grab: VoiceboxRow = preload("res://scripts/d_class_voicebox.tres")
@export var hiding_group: String = "HIDESPOTS"
@export var faction_group: String = "DClass"

#States and statuses
enum States{
	CALM, 
	CHASED, 
	SCARED
	}

var current_state = States.CALM
var has_seen_player: bool = false
var is_hiding: bool = false
var default_z_index: int = 0
var default_material: Material = null
var heard_material: CanvasItemMaterial = null
var last_known_player_position: Vector2 = Vector2.ZERO
var has_last_known_position: bool = false
var investigate_target: Vector2 = Vector2.ZERO
var sound_waypoint: Vector2 = Vector2.ZERO
var distract_timer: float = 0
var is_investigating_sound: bool = false
var target_command_door: Door = null

#Colored Threat, Red is dangerous, yellow is safe, green might be later on 
@export var armed_dangerous: bool = false 
@onready var sonar_ping: ColorRect = $SonarLayer/SonarPing

#Chase Related (Not sorted yet)
var cornered_animal: float = 0.0
const KNOCKBACK_FORCE: int = 25
var player_in_range: Node2D = null 
var reaction_time: float = 0
var attacked_reaction_delay: float = 1.0
const REACTION_DELAY: float = 1.0
var corner_timer: float = 0.0
const desperation: float = 1.5 
var distance_to_player: float = 99999
var total_chase_time: float = 0.0

#Amensia Related
var amnesia_buildup: float = 0.0
var amnesia_threshold: float = 0.5
var amnesia_timer: float = 0.0

#Life Monitor
var target_position: Vector2 = Vector2.ZERO
var is_alive: bool = true
var health: int = 60
var target : Node2D = null
var SPEED: float = 250.0

#Voicebox
var has_voicebox: bool = false
var died_from_leap: bool = false
#@export var voicebox_grab: VoiceboxRow
var player_harvest: Node2D = null
var player_in_harvest_zone: Node2D = null

#Node logic (Visited nodes only applies to calm and scared nodes)
var active_escape_node: Marker2D = null
var active_calm_node: Marker2D = null
var active_hide_node: Marker2D = null
var calm_pause_timer: float = 0.0
var visited_nodes_cooldown: Dictionary = {}
var last_calm_node: Marker2D = null

#VARIABLE FOR NODE Testing
#var ignore_node_cooldown: bool = false

#Startup variables, mainly audio
@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D
@onready var take_damage_sound: AudioStreamPlayer2D = $TakeDamage
@onready var injured: AudioStreamPlayer2D = $Injured
@onready var death: AudioStreamPlayer2D = $Death
@onready var stun: AudioStreamPlayer2D = $Stun
@onready var ray_cast_2d: RayCast2D = $RayCast2D
@onready var timer: Timer = $Timer
@onready var ray_cast_walls: ShapeCast2D = $RayCastWalls
@onready var chase_radius: Area2D = $ChaseRadius
@onready var larynx_harvest: Area2D = $LarynxHarvest
@onready var harvest: AudioStreamPlayer2D = $Harvest

#Spawn function
func _ready() -> void:
	add_to_group(faction_group)
	add_to_group("Enemies")
	if sonar_ping:
		sonar_ping.visible = false
		var mat := sonar_ping.material as ShaderMaterial
		if mat:
			var target_color := Color(1.0, 0.2, 0.2, 1.0) if armed_dangerous else Color(1.0, 0.85, 0.15, 1.0)
			mat.set_shader_parameter("ring_color", target_color)
	var player := get_tree().get_first_node_in_group("Player")
	if player and player.has_signal("hearing_mode_ended"):
		player.hearing_mode_ended.connect(on_player_hearing_ended)
	default_z_index = z_index
	default_material = animated_sprite_2d.material
	
	heard_material = CanvasItemMaterial.new()
	heard_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	
	$ChaseRadius/RadiusCollisionShape.disabled = true
	larynx_harvest.monitoring = true
	larynx_harvest.body_entered.connect(_on_larynx_harvest_body_entered)
	larynx_harvest.body_exited.connect(_on_larynx_harvest_body_exited)
	calm_pause_timer = 5.0

func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("Player")
	var show_sonar:bool = false
	if player and "hearing_active" in player:
		var in_hearing: bool = player.hearing_active
		if is_hiding:
			animated_sprite_2d.visible = not in_hearing
		else:
			animated_sprite_2d.visible = true
		if is_alive and not is_hiding:
			var distance_to_player: float = global_position.distance_to(player.global_position)
			var is_moving: bool = velocity.length() > 15
			if in_hearing and distance_to_player <= player.hearing_peripheral_radius_px:
				show_sonar = true
			elif is_moving and distance_to_player <= player.hearing_peripheral_radius_px:
				show_sonar = true
				
	if sonar_ping:
		sonar_ping.visible = show_sonar
		if show_sonar:
			var mat := sonar_ping.material as ShaderMaterial
			if not player.hearing_active:
				sonar_ping.scale = Vector2(0.5, 0.5)
				sonar_ping.modulate.a = 1
				if mat:
					mat.set_shader_parameter("pulse_speed", 6)
			else:
				sonar_ping.scale = Vector2.ONE
				sonar_ping.modulate.a = 1
				if mat: 
					mat.set_shader_parameter("pulse_speed", 2)
			var screen_pos: Vector2 = get_global_transform_with_canvas().origin
			sonar_ping.position = screen_pos - (sonar_ping.size * sonar_ping.scale * 0.5)
			
	if not is_alive and has_voicebox and player_in_harvest_zone != null:
		if Input.is_action_just_pressed("interact"):
			player_harvest_voicebox()

#Physics, pathing, states
func _physics_process(delta: float) -> void:
	if not is_alive:
		return
		
	for spot in visited_nodes_cooldown.keys():
		visited_nodes_cooldown[spot] -= delta
		if visited_nodes_cooldown[spot] <= 0.0:
			visited_nodes_cooldown.erase(spot)
	_check_los()
	
	if player_in_range:
		distance_to_player = global_position.distance_to(player_in_range.global_position)
	else:
		distance_to_player = 99999.0
	match current_state:
		States.CALM:
			if has_seen_player and not is_investigating_sound and distract_timer <= 0:
				current_state = States.SCARED
				active_calm_node = null
				return
			
			chase_radius.monitoring = false
			$ChaseRadius/RadiusCollisionShape.disabled = true
			
			for spot in visited_nodes_cooldown.keys():
				visited_nodes_cooldown[spot] -= delta
				if visited_nodes_cooldown[spot] <= 0.0:
					visited_nodes_cooldown.erase(spot)
					
			# 1. DETECTION FIRST (Works during normal patrol, LURE, OPEN, AND DISTRACT!)
			if target:
				distract_timer = 0.0
				is_investigating_sound = false
				target_command_door = null
				look_at(target.global_position)
				#Audio Spot for seeing but not recognizing the player as a monster
				reaction_time += delta
				if reaction_time >= REACTION_DELAY:
					current_state = States.CHASED
					has_seen_player = true
					chase_radius.monitoring = true
					$ChaseRadius/RadiusCollisionShape.disabled = false
					active_calm_node = null
				return
				
			reaction_time = 0.0
			
			# 2. MOVEMENT (Distracted -> Lured/Door Command -> Normal Calm Patrol)
			if distract_timer > 0:
				distract_timer -= delta
				velocity = Vector2.ZERO
			elif is_investigating_sound:
				var dir := (sound_waypoint - global_position).normalized()
				velocity = dir * (SPEED * 0.6)
				rotation = rotate_toward(rotation, dir.angle(), 6 * delta)
				
				if is_instance_valid(target_command_door) and global_position.distance_to(target_command_door.global_position) < 42:
					target_command_door.open_door()
					target_command_door = null
					is_investigating_sound = false
					velocity = Vector2.ZERO
				elif global_position.distance_to(investigate_target) < 32:
					is_investigating_sound = false
					velocity = Vector2.ZERO
				elif global_position.distance_to(sound_waypoint) < 28 or is_on_wall():
					if sound_waypoint == investigate_target:
						is_investigating_sound = false
						velocity = Vector2.ZERO
					else:
						sound_waypoint = get_sound_waypoint(investigate_target)
			else:
				if calm_pause_timer > 0:
					calm_pause_timer -= delta
					velocity = Vector2.ZERO
					
				elif active_calm_node == null:
					active_calm_node = calm_node_navigation(400.0)
					
					if active_calm_node == null:
						calm_pause_timer = 1.0
				
				if active_calm_node != null:
					if global_position.distance_to(active_calm_node.global_position) < 5.0:
						visited_nodes_cooldown[active_calm_node] = 30.0
						active_calm_node = null
						calm_pause_timer = randf_range(1.5, 4.0)
					else:
						var direction = (active_calm_node.global_position - global_position).normalized()
						velocity = direction * (SPEED * 0.45)
						rotation = rotate_toward(rotation, velocity.angle(), 4.0 * delta)
			
		States.CHASED:
			if not player_in_range:
				var main_scene = get_tree().current_scene
				if main_scene: 
					player_in_range = main_scene.find_child("Player", true, false)
			var player_still_close: bool = false
			if chase_radius.monitoring:
				var player_in_radius = chase_radius.get_overlapping_bodies()
				for body in player_in_radius:
					if body.name == "Player":
						player_still_close = true
						break
			else:
				player_still_close = player_in_range != null
				
			if player_still_close:
				_flee(delta)
			else:
				if player_in_range:
					last_known_player_position = player_in_range.global_position
					has_last_known_position = true
				current_state = States.CALM
				chase_radius.monitoring = false
				$ChaseRadius/RadiusCollisionShape.disabled = true
				player_in_range = null
				target = null
				total_chase_time = 0.0
				cornered_animal = 0.0
				active_escape_node = null
		
		States.SCARED:
			chase_radius.monitoring = false
			$ChaseRadius/RadiusCollisionShape.disabled = true
			
			if target:
				look_at(target.global_position)
				current_state = States.CHASED
				chase_radius.monitoring = true
				$ChaseRadius/RadiusCollisionShape.disabled = false
				active_hide_node = null
				active_calm_node = null
				is_hiding = false
				return
			
			if is_hiding:
				velocity = Vector2.ZERO
				rotation += sin(Time.get_ticks_msec() * 0.0015) * 0.01
				return
			
			if active_hide_node == null:
				active_hide_node = find_hiding_spot(450.0)
			
			if active_hide_node != null:
				if global_position.distance_to(active_hide_node.global_position) < 20.0:
					print(active_hide_node.name)
					is_hiding = true
					animated_sprite_2d.visible = false
					velocity = Vector2.ZERO
					rotation += PI
				else:
					var direction = (active_hide_node.global_position - global_position).normalized()
					velocity = direction * (SPEED * 0.75) # Hurried, nervous pace
					rotation = rotate_toward(rotation, velocity.angle(), 6.0 * delta)
					
			else:
				if active_calm_node == null:
					active_calm_node = calm_node_navigation(400.0, true)
				
				if active_calm_node != null:
					if global_position.distance_to(active_calm_node.global_position) < 25.0:
						visited_nodes_cooldown[active_calm_node] = 15.0
						last_calm_node = active_calm_node
						active_calm_node = null
					else:
						var direction = (active_calm_node.global_position - global_position).normalized()
						velocity = direction * (SPEED * 0.7)
						rotation = rotate_toward(rotation, velocity.angle(), 5.0 * delta)
				else:
					velocity = Vector2.ZERO
	if amnesia_buildup > 0.0:
		amnesia_buildup = move_toward(amnesia_buildup, 0.0, delta * 0.4)
	
	if amnesia_timer > 0.0:
		amnesia_timer -= delta
		target = null
		player_in_range = null
	move_and_slide()
	
	if current_state == States.CALM and is_on_wall() and active_calm_node != null:
		var hit_unlocked_door := false
		for i in get_slide_collision_count():
			var collider := get_slide_collision(i).get_collider()
			if collider is Node and collider.is_in_group("Doors") and not collider.is_in_group("LockedDoors"):
				hit_unlocked_door = true
				break
		if not hit_unlocked_door:
			visited_nodes_cooldown[active_calm_node] = 10.0
			active_calm_node = null
			calm_pause_timer = 0.5

func set_heard(active: bool) -> void:
	if not is_alive or is_hiding or not active:
		z_index = default_z_index
		animated_sprite_2d.material = default_material
		modulate = Color.WHITE
		animated_sprite_2d.visible = true
		return
	
	z_index = 20
	animated_sprite_2d.material = heard_material
	modulate = Color(1.8, 0.35, 0.35, .85)

func on_player_hearing_ended() -> void:
	if is_hiding:
		animated_sprite_2d.visible = true

func hear_voiceline_command(cmd: VoiceboxRow.CommandType, sound_origin: Vector2, _speaker: String) -> void:
	if not is_alive or current_state == States.CHASED or target != null:
		return
	if chase_radius:
		chase_radius.set_deferred("monitoring", true)
		for child in chase_radius.get_children():
			if child is CollisionShape2D:
				child.set_deferred("disabled", false)
	match cmd:
		VoiceboxRow.CommandType.OPEN:
			var nearest_door := find_nearest_command_door(450)
			if nearest_door:
				is_hiding = false
				animated_sprite_2d.visible = true
				active_hide_node = null
				distract_timer = 0
				target_command_door = nearest_door
				investigate_target = nearest_door.global_position
				sound_waypoint = get_sound_waypoint(investigate_target)
				is_investigating_sound = true
				current_state = States.CALM
		VoiceboxRow.CommandType.DISTRACT:
			if not is_hiding:
				target_command_door = null
				is_investigating_sound = true
				velocity = Vector2.ZERO
				rotation = (global_position - sound_origin).angle()
				distract_timer = 3.5
				current_state = States.CALM
		VoiceboxRow.CommandType.LURE:
			if not is_hiding:
				target_command_door = null
				distract_timer = 0
				investigate_target = sound_origin
				sound_waypoint = get_sound_waypoint(investigate_target)
				is_investigating_sound = true
				current_state = States.CALM
		VoiceboxRow.CommandType.CLEAR:
			if is_hiding:
				is_hiding = false
				has_seen_player = false
				animated_sprite_2d.visible = true
				active_hide_node = null
				target_command_door = null
				is_investigating_sound = false
				current_state = States.CALM
			

func find_nearest_command_door(max_dist: float) -> Door:
	var best_door: Door = null
	var best_dist := max_dist
	for node in get_tree().get_nodes_in_group("Doors"):
		var door := node as Door
		if door and not door.is_open and not door.is_locked and door.open_command:
			var d := global_position.distance_to(door.global_position)
			if d < best_dist:
				best_dist = d
				best_door = door
	return best_door

func player_harvest_voicebox() -> void:
	if player_in_harvest_zone and player_in_harvest_zone.has_method("add_voicebox"):
		if player_in_harvest_zone.voicebox_selection.size() >= player_in_harvest_zone.max_voiceboxes:
			return
		
		has_voicebox = false
		set_process(false)
		
		if player_in_harvest_zone.has_method("start_harvest"):
			player_in_harvest_zone.add_voicebox(voicebox_grab)
		
		if died_from_leap:
			animated_sprite_2d.play("harvested_leap")
		else:
			animated_sprite_2d.play("harvested")
		set_process(false)
		harvest.play()

#Navigation while not getting chased or hiding
func calm_node_navigation(max_radius: float, ignore_node_cooldown: bool = false) -> Marker2D:
	var calmspots = get_tree().get_nodes_in_group("CALMSPOTS")
	var visible_calmspots: Array[Marker2D] = []
	var fallback_spots: Array[Marker2D] = []
	var space_state = get_world_2d().direct_space_state
	var forward_direction = Vector2.RIGHT.rotated(rotation)
	
	var enemy_collision: CollisionShape2D = $CollisionShape2D
	
	for spot: Marker2D in calmspots:
		var dist: float = global_position.distance_to(spot.global_position)
		if dist < 40.0 or dist > max_radius:
			continue
		if not ignore_node_cooldown and visited_nodes_cooldown.has(spot):
			continue
		if ignore_node_cooldown and spot == last_calm_node:
			continue
		
		var travel_angle: float = (spot.global_position - global_position).angle()
		var shape_transform := Transform2D(travel_angle + enemy_collision.rotation, global_position)
		
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = enemy_collision.shape
		query.transform = shape_transform
		query.motion = spot.global_position - global_position
		var exclude_list: Array[RID] = [get_rid()]
		for door in get_tree().get_nodes_in_group("Doors"):
			if door is CollisionObject2D and not door.is_in_group("LockedDoors"):
				exclude_list.append(door.get_rid())
			
		query.exclude = exclude_list
		query.collision_mask = collision_mask
		
		var result := space_state.cast_motion(query)
		if result[0] >= 0.98:
			var direction_to_spot = (spot.global_position - global_position).normalized()
			if forward_direction.dot(direction_to_spot) < 0.0:
				fallback_spots.append(spot)
			else:
				visible_calmspots.append(spot)
	
	if visible_calmspots.size() > 0:
		return visible_calmspots.pick_random()
	if fallback_spots.size() > 0:
		return fallback_spots.pick_random()
	return null

func find_hiding_spot(max_radius: float) -> Marker2D:
	var hidespots = get_tree().get_nodes_in_group(hiding_group)
	var visible_hidespots: Array[Marker2D] = []
	var space_state = get_world_2d().direct_space_state
	
	var exclude_list: Array[RID] = [get_rid()]
	for door in get_tree().get_nodes_in_group("Doors"):
		if door is CollisionObject2D and not door.is_in_group("LockedDoors"):
			exclude_list.append(door.get_rid())
	for spot in hidespots:
		if global_position.distance_to(spot.global_position) <= max_radius:
			var query = PhysicsRayQueryParameters2D.create(global_position, spot.global_position)
			query.exclude = [self]
			
			var result = space_state.intersect_ray(query)
			if result.is_empty():
				visible_hidespots.append(spot)
	if visible_hidespots.size() > 0:
		var chosen = visible_hidespots.pick_random()
		print(chosen.name, chosen.get_groups())
		return chosen
	
	return null

func _ignore_unloced_doors() -> void:
	if not ray_cast_walls:
		return
	for door in get_tree().get_nodes_in_group("Doors"):
		if door is CollisionObject2D:
			if door.is_in_group("LockedDoors"):
				ray_cast_walls.remove_exception(door)
			else:
				ray_cast_walls.add_exception(door)
#Targetting
func _check_los() -> void:
	if not player_in_range:
		return
		player_in_range = get_tree().get_first_node_in_group("Player")
	var target_node = active_escape_node if active_escape_node else active_calm_node
	
	if current_state == States.CHASED and target_node != null:
		var node_direction = (target_node.global_position - global_position).normalized()
		return
		
	if not player_in_range:
		active_escape_node = null
		cornered_animal = 0.0
		return
	if current_state == States.CHASED:
		return
	ray_cast_2d.target_position = ray_cast_2d.to_local(player_in_range.global_position)
	ray_cast_2d.force_raycast_update()
	if ray_cast_2d.is_colliding():
		var collider = ray_cast_2d.get_collider()
		if collider == player_in_range:
			last_known_player_position = player_in_range.global_position
			has_last_known_position = true
			target = player_in_range
		else:
			target = null
	else:
		target = null

#Running from threat
func _flee(delta: float) -> void:
	if not player_in_range:
		active_escape_node = null
		cornered_animal = 0.0
		return
	
	var flee_direction = (global_position - player_in_range.global_position).normalized()
	
	var best_door_score:float = -99999
	for node in get_tree().get_nodes_in_group("Doors"):
		var door := node as Door
		if door and not door.is_locked:
			var dist : float = global_position.distance_to(door.global_position)
			if dist > 24 and dist < 450:
				var to_door: Vector2 = (door.global_position - global_position).normalized()
				var align: float = to_door.dot((global_position - player_in_range.global_position).normalized())
				if align > -0.15 and has_clear_node_path(door.global_position):
					var score := (align * 300) - dist
					if score > best_door_score:
						best_door_score = score
						flee_direction = to_door
	
	var num_rays = 16
	var calculate_route = 90
	var flee_route = flee_direction
	var flee_score = -99999
	
	var scanner = ray_cast_walls
	var current_enemy_rotation = rotation
	var current_move_direction = velocity.normalized()
	
	if corner_timer > 0:
		corner_timer -= delta
		
	var forward_colliding: bool = false
	
	total_chase_time += delta

	#Before Escaping
	if total_chase_time < 15.0:
		for i in range(num_rays):
			var angle = i * (PI * 2/num_rays)
			var check_direction = Vector2.RIGHT.rotated(angle)
			
			var flee_current_score = check_direction.dot(flee_direction)
			
			if current_move_direction.length() > 0.1:
				flee_current_score += check_direction.dot(current_move_direction) * 0.2
				
			scanner.target_position = check_direction.rotated(-current_enemy_rotation) * calculate_route
			scanner.force_shapecast_update()
			
			if scanner.is_colliding():
				var safe_fraction = scanner.get_closest_collision_safe_fraction()
				var proximity_multiplier = 1.0 - safe_fraction
				
				flee_current_score -= 15.0 * (proximity_multiplier * proximity_multiplier)
				if safe_fraction > 0.45 and check_direction.dot(flee_direction) > 0.3:
					flee_current_score += 1.5
					
				if current_move_direction.length() > 0.1 and check_direction.dot(current_move_direction) > 0.9:
					if proximity_multiplier > 0.4:
						forward_colliding = true
			else:
				if check_direction.dot(flee_direction) > 0.5:
					flee_current_score += 0.5
					
			ray_cast_2d.target_position = check_direction.rotated(-current_enemy_rotation) * calculate_route
			ray_cast_2d.force_raycast_update()
			
			if ray_cast_2d.is_colliding() and ray_cast_2d.get_collider() == player_in_range:
				flee_current_score -= 50.0
				
			if corner_timer > 0 and current_move_direction.length() > 0.1:
				var path_lock = check_direction.dot(current_move_direction)
				flee_current_score += path_lock * 5.0
				
			if flee_current_score > flee_score:
				flee_score = flee_current_score
				flee_route = check_direction
				
		if forward_colliding and current_move_direction.length() > 0.1:
			if flee_route.dot(current_move_direction) < 0.85:
				if corner_timer <= 0:
					corner_timer = 0.35
					
		if flee_score < -1.5 and distance_to_player < 180.0:
			cornered_animal += delta
		else: 
			cornered_animal = move_toward(cornered_animal, 0.0, delta * 2.0)
			
		if flee_score < -2.5 and active_escape_node == null:
			var best_distance = 300.0
			var safespots = get_tree().get_nodes_in_group("SAFESPOTS")
			print("Escape")
			for spot in safespots:
				var dist = global_position.distance_to(spot.global_position)
				if dist < best_distance:
					best_distance = dist
					active_escape_node = spot
					
		if active_escape_node != null:
			if global_position.distance_to(active_escape_node.global_position) < 30.0:
				if "next_safe_spot" in active_escape_node and active_escape_node.next_safe_spot != null:
					active_escape_node = active_escape_node.next_safe_spot
				else:
					active_escape_node = null
					
		if active_escape_node != null:
			var node_direction = (active_escape_node.global_position - global_position).normalized()
			var node_best_score = -99999.0
			
			for i in range(num_rays):
				var angle = i * (PI * 2/num_rays)
				var check_direction = Vector2.RIGHT.rotated(angle)
				
				var node_current_score = check_direction.dot(node_direction)
				
				if current_move_direction.length() > 0.1:
					node_current_score += check_direction.dot(current_move_direction) * 0.2
				
				scanner.target_position = check_direction.rotated(-current_enemy_rotation) * calculate_route
				scanner.force_shapecast_update()
				
				if scanner.is_colliding():
					var safe_fraction = scanner.get_closest_collision_safe_fraction()
					var proximity_multiplier = 1.0 - safe_fraction
					node_current_score -= 15.0 * (proximity_multiplier * proximity_multiplier)
				
				if node_current_score > node_best_score:
					node_best_score = node_current_score
					flee_route = check_direction
	# Escaping
	else:
		print("Charging out")
		
		flee_route = Vector2.RIGHT.rotated(rotation)
		# Stun
		if distance_to_player <= 65.0 and player_in_range != null:
			print("Player Stunned")
			player_in_range.stun_damage(2, global_position)
			stun.play()
			
			total_chase_time = 0.0
			cornered_animal = 0.0
			active_escape_node = null
			return
			
		if active_escape_node == null:
			var safespots = get_tree().get_nodes_in_group("SAFESPOTS")
			var closest_distance: float = 99999.0
			var nearest_spot: Marker2D = null
			
			for spot in safespots:
				var dist = global_position.distance_to(spot.global_position)
				if dist < closest_distance:
					closest_distance = dist
					nearest_spot = spot
					
			if nearest_spot != null:
				active_escape_node = nearest_spot
				print("Heading to nearest escape node: ", active_escape_node.name)
				
		#Escape Node
		if active_escape_node != null:
			if global_position.distance_to(active_escape_node.global_position) < 30.0:
				if "next_safe_spot" in active_escape_node and active_escape_node.next_safe_spot != null:
					active_escape_node = active_escape_node.next_safe_spot
				else:
					active_escape_node = null
					total_chase_time = 0.0
					cornered_animal = 0.0
					return
					
			var node_direction = (active_escape_node.global_position - global_position).normalized()
			var node_best_score = -99999.0
			
			if player_in_range != null:
				scanner.add_exception(player_in_range)
			
			
			for i in range(num_rays):
				var angle = i * (PI * 2/num_rays)
				var check_direction = Vector2.RIGHT.rotated(angle)
				var node_current_score = check_direction.dot(node_direction)
				
				if current_move_direction.length() > 0.1:
					node_current_score += check_direction.dot(current_move_direction) * 0.2
				
				scanner.target_position = check_direction.rotated(-current_enemy_rotation) * calculate_route
				scanner.force_shapecast_update()
				
				if scanner.is_colliding():
					var safe_fraction = scanner.get_closest_collision_safe_fraction()
					var proximity_multiplier = 1.0 - safe_fraction
					node_current_score -= 15.0 * (proximity_multiplier * proximity_multiplier)
				
				if node_current_score > node_best_score:
					node_best_score = node_current_score
					flee_route = check_direction
		else: 
			flee_route = Vector2.RIGHT.rotated(rotation)
	
	var target_velocity = flee_route * SPEED
	velocity = velocity.lerp(target_velocity, 8.0 * delta)
	
	if velocity.length() > 10:
		rotation = velocity.angle()

#Getting attacked
func take_damage(damage: int, attacker_position: Vector2, is_leap_kill: bool = false) -> void:
	health -= damage
	print (health)
	if health > 20:
		take_damage_sound.play()
	elif health == 20:
		SPEED *= 0.5
		injured.play()
	elif health <= 0:
		_die(is_leap_kill, attacker_position)
		return
	if not player_in_range:
		var main_scene = get_tree().current_scene
		player_in_range = main_scene.find_child("Player", true, false)
	if player_in_range:
		target = player_in_range
		look_at(target.global_position)
		
		current_state = States.CHASED
		has_seen_player = true
		is_hiding = false
		animated_sprite_2d.visible = true
		active_calm_node = null
		active_escape_node = null
		chase_radius.set_deferred("monitoring", true)
		$ChaseRadius/RadiusCollisionShape.set_deferred("disabled", false)

func _has_los_of_player() -> bool:
	var player := player_in_range
	if not player:
		player = get_tree().get_first_node_in_group("Player")
	if not player:
		return false
	
	ray_cast_2d.target_position = ray_cast_2d.to_local(player.global_position)
	ray_cast_2d.force_raycast_update()
	
	if ray_cast_2d.is_colliding():
		return ray_cast_2d.get_collider() == player
	return false

func _on_sight_body_entered(body: Node2D) -> void:
	if body.name == "Player":
		player_in_range = body

func _on_larynx_harvest_body_entered(body: Node2D) -> void:
	if body.name == "Player" or body.is_in_group("Player"):
		player_in_harvest_zone = body

func _on_larynx_harvest_body_exited(body: Node2D) -> void:
	if body == player_in_harvest_zone:
		player_in_harvest_zone = null

#No longer sees player
func _on_sight_body_exited(body: Node2D) -> void:
	if body.name == "Player" and is_alive:
		if current_state == States.CHASED:
			return
			
		animated_sprite_2d.play("idle")
		player_in_range = null
		target = null
		
		current_state = States.CALM
		
		total_chase_time = 0.0
		cornered_animal = 0.0
		active_escape_node = null

#Escape nodes that I named safe spots for some reason, probably tired
func find_closest_safe_spot_beyond_range(min_distance: float) -> Marker2D:
	if not player_in_range:
		return null
		
	var safespots = get_tree().get_nodes_in_group("SAFESPOTS")
	var best_spot: Marker2D = null
	var closest_valid_distance: float = 99999.0
	
	for spot in safespots:
		var distance_to_player_from_spot = spot.global_position.distance_to(player_in_range.global_position)
		
		if distance_to_player_from_spot >= min_distance:
			var distance_to_enemy = global_position.distance_to(spot.global_position)
			
			if distance_to_enemy < closest_valid_distance:
				closest_valid_distance = distance_to_enemy
				best_spot = spot
				
	return best_spot

#I dont even remember anymore
func _on_timer_timeout() -> void:
	pass # Replace with function body.

func build_amnesia(delta: float) -> void:
	if not is_alive:
		return
	if _has_los_of_player():
		return
	
	amnesia_buildup += delta * 1.4
	
	if amnesia_buildup >= amnesia_threshold:
		_trigger_amnesia()


func _trigger_amnesia() -> void:
	if not is_alive:
		return
	
	has_seen_player = false
	is_hiding = false
	target = null
	player_in_range = null
	reaction_time = 0.0
	total_chase_time = 0.0
	cornered_animal = 0.0
	has_last_known_position = false
	last_known_player_position = Vector2.ZERO
	
	active_calm_node = null
	active_escape_node = null
	active_hide_node = null
	calm_pause_timer = 3.5
	current_state = States.CALM
	
	chase_radius.set_deferred("monitoring", false)
	$ChaseRadius/RadiusCollisionShape.set_deferred("disabled", true)

func get_sound_waypoint(goal_pos: Vector2) -> Vector2:
	if has_clear_node_path(goal_pos):
		return goal_pos
	var best_spot: Marker2D = null
	var best_dist : float = INF
	
	for spot in get_tree().get_nodes_in_group("CALMSPOTS"):
		var marker := spot as Marker2D
		if not marker:
			continue
		if global_position.distance_to(marker.global_position) < 24:
			continue
		if has_clear_node_path(marker.global_position):
			var dist_to_goal: float = marker.global_position.distance_to(goal_pos)
			if dist_to_goal < best_dist:
				best_dist = dist_to_goal
				best_spot = marker
	return best_spot.global_position if best_spot else goal_pos

func has_clear_node_path(target_pos: Vector2) -> bool:
	var exclude_list: Array[RID] = [get_rid()]
	for door in get_tree().get_nodes_in_group("Doors"):
		if door is CollisionObject2D and not door.is_in_group("LockedDoors"):
			exclude_list.append(door.get_rid())
	var query := PhysicsRayQueryParameters2D.create(global_position, target_pos, collision_mask, exclude_list)
	var result := get_world_2d().direct_space_state.intersect_ray(query)
	return result.is_empty()
#Death
func _die(is_leap_kill: bool = false, attacker_position: Vector2 = Vector2.ZERO) -> void:
	if not is_alive:
		return
	is_alive = false
	died_from_leap = is_leap_kill
	velocity = Vector2.ZERO
	$CollisionShape2D.set_deferred("disabled", true)
	set_physics_process(false)
	if voicebox_grab != null:
		has_voicebox = true
	if is_leap_kill:
		var impact_direction := (global_position - attacker_position).normalized()
		rotation = impact_direction.angle()
		animated_sprite_2d.play("die_by_leap")
	else:
		animated_sprite_2d.play("die")
	death.play()
	$Sight/CollisionShape2D.set_deferred("disabled", true)
	$ChaseRadius/RadiusCollisionShape.set_deferred("disabled", true)
