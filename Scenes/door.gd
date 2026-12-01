class_name Door
extends StaticBody2D

@export var is_open: bool = false
@export var is_locked: bool = false
@export var slide_door: bool = true
@export var slide_offset: Vector2 = Vector2(-32, 0)
@export var open_duration: float = 0.25
@export var enemies_can_open: bool = true
@export var open_command: bool = true

var player_in_range: bool = false
var closed_pos: Vector2
var default_collision_layer: int = 3
var door_tween: Tween

@onready var visual: Control = $DoorMask
@onready var collision_shape_2d: CollisionShape2D = $CollisionShape2D
@onready var occluder: LightOccluder2D = get_node_or_null("LightOccluder2D")
@onready var interact_zone: Area2D = $InteractZone
#@onready var door_audio: AudioStreamPlayer2D = get_node_or_null("DoorAudio")

func _ready() -> void:
	default_collision_layer = collision_layer
	add_to_group("Doors")
	if is_locked:
		add_to_group("LockedDoors")
	closed_pos = visual.position
	interact_zone.body_entered.connect(_on_body_entered)
	interact_zone.body_exited.connect(_on_body_exited)
	apply_door_state(is_open, true)

func _process(delta: float) -> void:
	if player_in_range and Input.is_action_just_pressed("interact"):
		if is_locked:
			#PLAY LOCKED AUDIO
			return
		toggle_door()

func open_door() -> void:
	if not is_open and not is_locked:
		apply_door_state(true, false)

func toggle_door() -> void:
	apply_door_state(not is_open, false)
	
func apply_door_state(open: bool, instant: bool = false) -> void:
	is_open = open
	
	collision_shape_2d.set_deferred("disabled", is_open)
	collision_layer = 0 if is_open else default_collision_layer
	
	if occluder:
		occluder.visible = not is_open
	#if not instant and door_audio:
		
	if door_tween and door_tween.is_valid():
		door_tween.kill()
	var target_pos := closed_pos + (slide_offset if is_open else Vector2.ZERO)
	
	if instant:
		visual.position = target_pos
	else: 
		door_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		door_tween.tween_property(visual, "position", target_pos, open_duration)

func _on_body_entered(body: Node2D) -> void:
	if body.name == "Player" or body.is_in_group("Player"):
		player_in_range = true
	elif enemies_can_open and not is_locked and not is_open and body.is_in_group("Enemies"):
		if "is_alive" in body and body.is_alive:
			apply_door_state(true, false)

func _on_body_exited(body: Node2D) -> void:
	if body.name == "Player" or body.is_in_group("Player"):
		player_in_range = false
	elif not is_locked and is_open and body.is_in_group("Enemies"):
		if "is_alive" in body and body.is_alive and "current_state" in body:
			if body.current_state == body.States.SCARED or body.current_state == body.States.CHASED:
				if interact_zone.get_overlapping_bodies().is_empty():
					apply_door_state(false, false)
