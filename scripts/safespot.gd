extends Marker2D

@export var next_safe_spot: Marker2D

var has_been_visited: bool = false

func mark_as_visited() -> void:
	has_been_visited = true

func reset_node_state() -> void:
	has_been_visited = false

func is_available() -> bool:
	return not has_been_visited
