class_name VoicelineDial
extends Control

signal voiceline_chosen(index: int)

@export var outer_radius: float = 175.0
@export var inner_radius: float = 55.0 
@export var base_color: Color = Color(0.14, 0.03, 0.04, 0.90)
@export var hightlight_color: Color = Color(0.55, 0.08, 0.09, 0.95)
@export var border_color: Color = Color(1, 0.25, 0.16, 0.75)

var labels: Array[String] = []
var hovered_index: int = -1

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

func open_dial(new_labels: Array[String]) -> void:
	labels = new_labels
	hovered_index = -1
	visible = true
	queue_redraw()
	
func close_dial() -> int:
	visible = false
	var chosen := hovered_index
	if chosen >= 0:
		voiceline_chosen.emit(chosen)
	return chosen
	
func _process(delta: float) -> void:
	if not visible or labels.is_empty():
		return
	
	var center := size * 0.5
	var mouse_offset := get_local_mouse_position() - center
	var dist := mouse_offset.length()
	
	var new_hover := -1
	if dist >= inner_radius and dist <= outer_radius * 1.4:
		var angle := fposmod(mouse_offset.angle(), TAU)
		var slice_angle := TAU / float(labels.size())
		new_hover = int(angle / slice_angle) % labels.size()
	
	if new_hover != hovered_index:
		hovered_index = new_hover
		queue_redraw()
	
func _draw() -> void:
	if labels.is_empty():
		return
	
	var center := size * 0.5
	var count := labels.size()
	var slice_angle := TAU / float(count)
	var font := ThemeDB.fallback_font
	
	for i in range(count):
		var start_angle := i * slice_angle
		var end_angle := (i + 1) * slice_angle
		var color := hightlight_color if i == hovered_index else base_color
		
		_draw_ring_slice(center, inner_radius, outer_radius, start_angle, end_angle, color)
		
		var mid_angle := start_angle + (slice_angle * 0.5)
		var text_pos := center + Vector2.RIGHT.rotated(mid_angle) * ((inner_radius + outer_radius) * 0.5)
		var text_size := font.get_string_size(labels[i], HORIZONTAL_ALIGNMENT_CENTER, -1, 16)
		draw_string(font, text_pos - Vector2(text_size.x * 0.5, -5.0), labels[i], HORIZONTAL_ALIGNMENT_CENTER, -1, 16, Color.WHITE)
		
func _draw_ring_slice(center: Vector2, r_in: float, r_out: float, a_start: float, a_end: float, col: Color) -> void:
		var steps := 24
		var points := PackedVector2Array()
		for s in range(steps + 1):
			var a := lerpf(a_start, a_end, float(s) / steps)
			points.append(center + Vector2.RIGHT.rotated(a) * r_out)
		for s in range(steps, -1, -1):
			var a := lerpf(a_start, a_end, float(s) / steps)
			points.append(center + Vector2.RIGHT.rotated(a) * r_in)
		draw_colored_polygon(points, col)
		draw_polyline(points + PackedVector2Array([points[0]]), border_color, 2.0)
