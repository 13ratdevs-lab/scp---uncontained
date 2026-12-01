extends CharacterBody2D
#CURRENTLY NEED POLISHING OF THE VOICELINES AND MODEL

#Movement (not leap)
var SPEED: float = 600.0
var normal_speed: float = 600.0
var slow_timer: float = 0.0
var is_stunned: bool = false

#Combat
var is_attacking: bool = false
var last_attack_time: int = 0
var alt_attack: bool = false
var hitbox_offset: Vector2
var health: int = 100
var max_health: int = 100
@export var voicebox_heal: int = 20
var stun_health: int = 3
# 3 is no stun, 2 is light blur(Gunfire and tutorial enemy attack), 1 is moderate(slow), 0 is heavy(Flashbang)
var stun_timer: Timer
var is_alive: bool = true
@onready var low_health_overlay: ColorRect = get_tree().root.find_child("LowHealthPulse", true, false)

#Amnesiac Cloud
@export var amnesiac_cloud_scene: PackedScene
@export var cloud_cooldown: float = 8.0
var can_use_cloud: bool = true
var cloud_timer: Timer
@onready var amnesiac_cloud: AudioStreamPlayer2D = $"Amnesiac Cloud"

#Leap Variables, some are for testing different types of leaps
var is_charging_leap: bool = false
var is_leaping: bool = false
var leap_charge: float = 0.0
var max_leap_charge: float = 1.0
var min_leap_speed: float = 900.0
var max_leap_speed: float = 1200.0
var leap_duration: float = 0.45
var leap_turn_speed: float = 4.5
var leap_direction: Vector2 = Vector2.ZERO
var leap_timer: Timer
var hit_enemies: Array[Node2D] = []

var dazed: float = 0.0
var blur: float = 0.0
var stumble_vector: Vector2 = Vector2.ZERO
var stumble_timer: float = 0.0

#Voiceboxes
@export var max_voiceboxes: int = 5
@export var devoid_voicebox: VoiceboxRow
var voicebox_selection: Array[VoiceboxRow] = []
var selected_slot: int = 0
var selection_open: bool = false
@onready var voiceline: AudioStreamPlayer2D = $Voiceline
@onready var voicebox_row: HBoxContainer = get_tree().root.find_child("VoiceboxRow", true, false)
@onready var voiceline_dial: VoicelineDial = get_tree().root.find_child("VoicelineDial", true, false)
var is_harvesting: bool = false
@export var harvest_duration: float = 0.8 #For animation
@export var voiceline_hear_radius: float = 650.0
#Unselected = US Background = BG Selected = S Border = B
const USBG := Color(0.16, 0.04, 0.05, 0.90)
const USB := Color(0.42, 0.09, 0.11, 0.95)
const SBG := Color(0.38, 0.06, 0.08, 0.96)
const SB := Color(1, 0.24, 0.16, 1)

#Hearing
var hearing_active: bool = false
var normal_texture_scale: float = 1.0
@export var hearing_texture_scale: float = 3.5
@export var hearing_speed_multiplier: float = 0.45
@onready var periphery_hearing: PointLight2D = $Peripherial
signal hearing_mode_ended
var hearing_tween: Tween = null
var normal_light_energy: float = 1.0
var normal_light_color: Color = Color.WHITE
@onready var peripheral_shader: ShaderMaterial = $PeripherialVision/ColorRect.material as ShaderMaterial
@export var normal_peripheral_radius_px: float = 260.0
@export var hearing_peripheral_radius_px: float = 850.0
#@onready var hearing_active_audio: AudioStreamPlayer2D = $Hearing

#Audio
var move_audio_timer: float = 0.0
var step_interval_timer: float = 0.0
var step_delay: float = 0.50
@onready var swing: AudioStreamPlayer2D = $Swing
@onready var walking: AudioStreamPlayer2D = $Walking
@onready var charging_pounce: AudioStreamPlayer2D = $"Charging Leap"
@onready var pounce: AudioStreamPlayer2D = $Pounce
@onready var pounce_landing: AudioStreamPlayer2D = $"Pounce Landing"
#voicebox consume

#Every Other Onready
@onready var hitbox: Area2D = $Hitbox
@onready var distortion_filter: ShaderMaterial = _find_distortion_filter()

func _find_distortion_filter() -> ShaderMaterial:
	var filter_node = get_tree().root.find_child("DistortionFilter", true, false)
	if filter_node and filter_node.has_node("ColorRect"):
		return filter_node.get_node("ColorRect").material as ShaderMaterial
	return null

func _ready() -> void:
	hitbox_offset = hitbox.position 
	hitbox.monitoring = false
	
	update_voicebox_theme()
	
	stun_timer = Timer.new()
	add_child(stun_timer)
	stun_timer.one_shot = true
	stun_timer.timeout.connect(stun_recovery)
	
	leap_timer = Timer.new()
	add_child(leap_timer)
	leap_timer.one_shot = true
	leap_timer.timeout.connect(_end_leap)
	
	if periphery_hearing:
		normal_texture_scale = periphery_hearing.texture_scale
		normal_light_energy = periphery_hearing.energy
		normal_light_color = periphery_hearing.color
	if devoid_voicebox != null:
		voicebox_selection.append(devoid_voicebox)
	if voicebox_row:
		voicebox_row.visible = false
		update_voicebox_ui()
	cloud_timer = Timer.new()
	add_child(cloud_timer)
	cloud_timer.one_shot = true
	cloud_timer.timeout.connect(func(): can_use_cloud = true)
	
	if peripheral_shader:
		peripheral_shader.set_shader_parameter("radius_px", normal_peripheral_radius_px)

func _physics_process(delta: float) -> void:
	if not is_alive:
		return
	if is_harvesting:
		velocity = Vector2.ZERO
		move_and_slide()
		return
	handle_leap_input(delta)
	handle_voicebox_input()
	handle_cloud_input()
	handle_hearing_input()
	
	if Input.is_action_just_pressed("attack") and not is_attacking and not is_leaping and not is_charging_leap:
		var now := Time.get_ticks_msec()
		alt_attack = (now - last_attack_time < 900) and not alt_attack
		last_attack_time = now
		
		set_hearing_mode(false)
		is_attacking = true 
		hit_enemies.clear()
		hitbox.monitoring = true
		swing.play()
		$AnimatedSprite2D.flip_v = alt_attack
		$AnimatedSprite2D.play("Attack")
		await get_tree().create_timer(.45).timeout
		$AnimatedSprite2D.play("Idle")
		is_attacking = false
		hitbox.monitoring = false
		hit_enemies.clear()
		return
	
	if dazed > 0.0:
		dazed = move_toward(dazed, 0.0, delta * 0.65)
		
		if Engine.get_physics_frames() % 12 == 0:
			var random_dir = Vector2(randf_range(-1, 1), randf_range(-1, 1))
			if random_dir != Vector2.ZERO:
				stumble_vector = random_dir.normalized() * 300.0 * dazed
			else:
				stumble_vector = Vector2.ZERO
		stumble_timer -= delta
	else: 
		stumble_vector = Vector2.ZERO
	if distortion_filter:
		distortion_filter.set_shader_parameter("dazed", dazed)
		distortion_filter.set_shader_parameter("blur", blur)
		
	process_movement(delta)
	move_and_slide()
	walk_audio(delta)
	if is_leaping:
		rotation = leap_direction.angle()
	else: 
		look_at(get_global_mouse_position())

func _process(delta: float) -> void:
	if low_health_overlay and low_health_overlay.material is ShaderMaterial:
		var mat := low_health_overlay.material as ShaderMaterial
		if health > 0 and health < 60:
			var severity: float = clampf((40 - float(health)) / 40, 0.15, 1)
			var pulse_speed: float = lerpf(3, 7, severity)
			var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.001 * pulse_speed)
			var target_intensity: float = lerpf(0.25, 0.75, severity) * lerpf(0.55, 1, pulse)
			mat.set_shader_parameter("intensity", target_intensity)
		else: 
			mat.set_shader_parameter("intensity", 0)
	if peripheral_shader:
		var screen_pos := get_global_transform_with_canvas().origin
		var viewport_size := get_viewport_rect().size
		peripheral_shader.set_shader_parameter("player_screen_pos", screen_pos / viewport_size)
func handle_hearing_input() -> void:
	if is_attacking or is_leaping:
		return
	if Input.is_action_just_pressed("Hearing Mode"):
		set_hearing_mode(not hearing_active)
		#AUDIO LOCATION

func handle_leap_input(delta: float) -> void:
	if Input.is_action_just_pressed("Leap") and not is_leaping and not is_attacking:
		$AnimatedSprite2D.play("Leap")
		is_charging_leap = true
		leap_charge = 0.0
		charging_pounce.play()
		
	if is_charging_leap:
		leap_charge = min(leap_charge + delta, max_leap_charge)
		
		if Input.is_action_just_released("Leap"):
			if leap_charge >= max_leap_charge:
				_start_leap()
			else:
				is_charging_leap = false
				leap_charge = 0.0
				charging_pounce.stop()
				$AnimatedSprite2D.play("Idle")

func handle_voicebox_input() -> void:
	if Input.is_action_just_pressed("Larynges"):
		selection_open = not selection_open
		if voicebox_row:
			voicebox_row.visible = selection_open
			if selection_open:
				update_voicebox_ui()
				
	if selection_open and voicebox_selection.size() > 0:
		if Input.is_action_just_released("wheel_down"):
			selected_slot = (selected_slot + 1) % voicebox_selection.size()
			update_voicebox_ui()
		elif Input.is_action_just_released("wheel_up"):
			selected_slot = (selected_slot - 1 + voicebox_selection.size()) % voicebox_selection.size()
			update_voicebox_ui()
			
	if Input.is_action_just_pressed("Voiceline Dial Menu"):
		_open_voiceline_dial()
	elif  Input.is_action_just_released("Voiceline Dial Menu"):
		if voiceline_dial and voiceline_dial.visible:
			var chosen_index := voiceline_dial.close_dial()
			if chosen_index >= 0:
				play_voiceline_at(chosen_index)
	
	if Input.is_action_just_pressed("Voicebox Consume"):
		consume_selected_voicebox()

func consume_selected_voicebox() -> void:
	if voicebox_selection.is_empty():
		return
	var current_voicebox: VoiceboxRow = voicebox_selection[selected_slot]
	
	if current_voicebox == devoid_voicebox or selected_slot == 0:
		return
	
	voicebox_selection.remove_at(selected_slot)
	selected_slot = clampi(selected_slot, 0, voicebox_selection.size() - 1)
	health = mini(health + voicebox_heal, max_health)
	print(health)
	#consume_audio.play()
	update_voicebox_ui()

func handle_cloud_input() -> void:
	if Input.is_action_just_pressed("Amnesiac Cloud") and can_use_cloud:
		if amnesiac_cloud_scene:
			can_use_cloud = false
			cloud_timer.wait_time = cloud_cooldown
			cloud_timer.start()
			
			var cloud := amnesiac_cloud_scene.instantiate()
			get_tree().current_scene.add_child(cloud)
			cloud.global_position = global_position
			cloud.z_index = 5
			amnesiac_cloud.play()

func set_hearing_mode(active: bool) -> void:
	if not periphery_hearing:
		return
	if hearing_tween and hearing_tween.is_valid():
		hearing_tween.kill()
	
	hearing_tween = create_tween().set_parallel(true)
	
	if active:
		hearing_active = true
		periphery_hearing.shadow_enabled = false
		hearing_tween.tween_property(periphery_hearing, "texture_scale", hearing_texture_scale, 0.25)
		
		if peripheral_shader:
			hearing_tween.tween_property(peripheral_shader, "shader_parameter/inside_desaturate", 0.85, 0.25)
			hearing_tween.tween_property(peripheral_shader, "shader_parameter/radius_px", hearing_peripheral_radius_px, 0.25)
	else: 
		hearing_tween.tween_property(periphery_hearing, "texture_scale", normal_texture_scale, 0.25)
		
		if peripheral_shader:
			hearing_tween.tween_property(peripheral_shader, "shader_parameter/inside_desaturate", 0.0, 0.25)
			hearing_tween.tween_property(peripheral_shader, "shader_parameter/radius_px", normal_peripheral_radius_px, 0.25)
		
		hearing_tween.chain().tween_callback(func():
			hearing_active = false
			periphery_hearing.shadow_enabled = true
			hearing_mode_ended.emit()
		)

func _open_voiceline_dial() -> void:
	if voicebox_selection.is_empty() or not voiceline_dial:
		return
	var current_voicebox: VoiceboxRow = voicebox_selection[selected_slot]
	if current_voicebox.voicelines.is_empty():
		return
	
	var display_labels: Array[String] = []
	for i in range(current_voicebox.voicelines.size()):
		if i < current_voicebox.voiceline_labels.size() and current_voicebox.voiceline_labels[i] != "":
			display_labels.append(current_voicebox.voiceline_labels[i])
		else:
			display_labels.append("Line" + str(i + 1))
	voiceline_dial.open_dial(display_labels)
	
func play_voiceline_at(line_index: int) -> void:
	if voicebox_selection.is_empty():
		return
	var current_voicebox: VoiceboxRow = voicebox_selection[selected_slot]
	if line_index >= 0 and line_index < current_voicebox.voicelines.size():
		var stream := current_voicebox.voicelines[line_index]
		if stream and not voiceline.playing:
			voiceline.stream = stream
			voiceline.play()
			
	if current_voicebox == devoid_voicebox:
		return
			
	if line_index >= 0 and line_index < current_voicebox.voiceline_commands.size():
		var cmd := current_voicebox.voiceline_commands[line_index]
		broadcast_voiceline_command(cmd, global_position, current_voicebox.speaker_name)

func broadcast_voiceline_command(cmd: VoiceboxRow.CommandType, sound_origin: Vector2, speaker: String) -> void:
	for enemy in get_tree().get_nodes_in_group("Enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("hear_voiceline_command"):
			continue
		if global_position.distance_to(enemy.global_position) <= voiceline_hear_radius:
			enemy.hear_voiceline_command(cmd, sound_origin, speaker)

func start_harvest() -> void:
	is_harvesting = true
	velocity = Vector2.ZERO
	#$AnimatedSprite2D.play("harvest")
	#Swap await line for await $AnimatedSprite2D.animation_finished
	await get_tree().create_timer(harvest_duration).timeout
	is_harvesting = false

func _start_leap() -> void:
	if hearing_active:
		set_hearing_mode(false)
	is_charging_leap = false
	is_leaping = true
	charging_pounce.stop()
	pounce.play()
	$AnimatedSprite2D.play("Leap")
	hit_enemies.clear()
	hitbox.monitoring = true
	leap_direction = (get_global_mouse_position() - global_position).normalized()
	if leap_direction == Vector2.ZERO:
		leap_direction = Vector2.RIGHT.rotated(rotation)
	leap_timer.wait_time = leap_duration
	leap_timer.start()

func _end_leap() -> void:
	#if hit_enemies.is_empty():
		# FOR WHEN I GET BETTER AUDIO pounce_landing.play()
	is_leaping = false
	hitbox.set_deferred("monitoring", false)
	hit_enemies.clear()
	$AnimatedSprite2D.play("Idle")

func process_movement(delta: float) -> void: 
	if is_leaping:
		var target_direction := (get_global_mouse_position() - global_position). normalized()
		if target_direction != Vector2.ZERO:
			leap_direction = leap_direction.slerp(target_direction, leap_turn_speed * delta).normalized()
		var charge_ratio := leap_charge / max_leap_charge
		var current_leap_speed: float = lerpf(min_leap_speed, max_leap_speed, charge_ratio)
		
		velocity = (leap_direction * current_leap_speed) + stumble_vector
		return
	
	var direction := Input.get_vector("left", "right", "up", "down")
		
	if dazed > 0.0 and stumble_timer <= 0.0:
		stumble_timer = randf_range(0.15, 0.35)
		if randf() < 0.4 * dazed:
			direction = -direction
		
	var current_speed := SPEED
	if is_charging_leap:
		var charge_ratio: float = leap_charge / max_leap_charge
		var charge_slowdown: float = lerpf(0.4, 0.0, charge_ratio)
		current_speed = SPEED * charge_slowdown
	elif hearing_active:
		current_speed = SPEED * hearing_speed_multiplier
	velocity = (direction * current_speed) + stumble_vector

func process_animation() -> void:
	if is_attacking or is_leaping or is_charging_leap:
		return

func walk_audio(delta: float) -> void:
	var direction := Input.get_vector("left", "right", "down", "up")
	var is_moving := direction != Vector2.ZERO and velocity.length() > 10.0 and not is_leaping
	
	if is_moving:
		move_audio_timer += delta
		if move_audio_timer >= 0.2:
			step_interval_timer -= delta
			if step_interval_timer <= 0.0:
				walking.pitch_scale = randf_range(0.9, 1.10)
				walking.play()
				step_interval_timer = step_delay
	else:
		move_audio_timer = 0.0
		step_interval_timer = 0.0

#Attacking I forgot why I have this and serves no purpose right now. 
#func _on_animated_sprite_2d_animation_finished() -> void:
	#if is_attacking:
		#print(health)

func take_damage(damage: int, _attacker_position: Vector2 = Vector2.ZERO) -> void:
	if not is_alive:
		return
	health -= damage
	print(health)
	if health <= 0:
		_die()

func _die() -> void:
	if not is_alive:
		return
	is_alive = false
	velocity = Vector2.ZERO
	
	if hearing_active:
		set_hearing_mode(false)
	
	hitbox.set_deferred("monitoring", false)
	$CollisionShape2D.set_deferred("disabled", true)
	
	$AnimatedSprite2D.play("Death")
	#AUDIO HERE

func stun_damage(target_stun_level: int, _attacker_position: Vector2) -> void:
	stun_health = mini(stun_health, target_stun_level)
	if is_charging_leap:
		is_charging_leap = false
		leap_charge = 0.0
		charging_pounce.stop()
	print(stun_health)
	
	if stun_health == 2:
		SPEED = normal_speed
		blur = 0.5

	elif stun_health == 1:
		SPEED = normal_speed * 0.25
		dazed = 1.0
	elif stun_health == 0:
		#For future implementation (flashbangs)
		SPEED = normal_speed * 0.20
	if stun_health < 3:
		print("Stun recovery")
		stun_timer.wait_time = 1.5
		stun_timer.start()

func stun_recovery() -> void:
	print("Recovered")
	stun_health = 3
	SPEED = normal_speed
	dazed = 0.0
	blur = 0.0 

func add_voicebox(new_voicebox: VoiceboxRow) -> bool:
	if voicebox_selection.size() >= max_voiceboxes:
		print("Full")
		return false
	
	voicebox_selection.append(new_voicebox)
	print("Voicebox Added")
	update_voicebox_ui()
	return true

func play_selected_voiceline() -> void:
	if voicebox_selection.is_empty():
		return
	
	var current_voicebox: VoiceboxRow = voicebox_selection[selected_slot]
	if current_voicebox.voicelines.size() > 0 and not voiceline.playing:
		voiceline.stream = current_voicebox.voicelines[0]
		voiceline.play()

func update_voicebox_ui() -> void:
	if not voicebox_row:
		return
	
	var slots := voicebox_row.get_children()
	for i in range(slots.size()):
		var slot := slots[i]
		var icon_node: TextureRect = slot.get_node("Icon")
		
		if i < voicebox_selection.size():
			icon_node.texture = voicebox_selection[i].icon
			icon_node.visible = true
		else:
			icon_node.texture = null
			icon_node.visible = false
		
		slot.modulate = Color(1.2, 1.2, 1.2) if i == selected_slot else Color(0.6, 0.6, 0.6)

func update_voicebox_theme() -> void:
	if not voicebox_row:
		return
	var slots := voicebox_row.get_children()
	for i in range(slots.size()):
		var slot := slots[i] as Control
		if not slot:
			continue
		var is_selected := (i == selected_slot)
		if slot is Panel or slot is PanelContainer:
			var style := StyleBoxFlat.new()
			style.bg_color = SBG if is_selected else USBG
			style.border_color = SB if is_selected else USB
			style.set_border_width_all(3 if is_selected else 2)
			style.set_corner_radius_all(8)
			style.content_margin_bottom = 8
			style.content_margin_left = 8
			style.content_margin_right = 8
			style.content_margin_top = 8
			slot.add_theme_stylebox_override("panel", style)
			
		slot.modulate = Color(1, 0.88, 0.85, 1) if is_selected else Color(0.68, 0.35, 0.36, 0.85)
		slot.scale = Vector2(1.08, 1.08) if is_selected else Vector2.ONE

func dim_room_lights(dim: bool) -> void:
	for node in get_tree().current_scene.find_children("*", "PointLight2D", true, false):
		var light := node as PointLight2D
		if is_ancestor_of(light):
			continue
			
		if not light.has_meta("base_energy"):
			light.set_meta("base_energy", light.energy)
		var base_energy: float = light.get_meta("base_energy")
		var target_energy: float = base_energy * 0.25 if dim else base_energy
		
		var light_tween := create_tween()
		light_tween.tween_property(light, "energy", target_energy, 0.25)

func _on_hitbox_body_entered(body: Node2D) -> void:
	if (is_attacking or is_leaping) and body.name.begins_with("Human"):
		if body not in hit_enemies:
			hit_enemies.append(body)
			var damage := 40
			if is_leaping:
				var charge_ratio := leap_charge / max_leap_charge
				damage = int(lerp(40.0, 100.0, charge_ratio))
				body.take_damage(damage, position, true)
				leap_timer.stop()
				_end_leap()
			else: 
				body.take_damage(damage, position, false)
