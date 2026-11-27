extends BaseHuman

func _ready() -> void:
	hiding_group = "JANITOR HIDESPOTS"
	hiding_group = "HIDESPOTS"
	faction_group = "Low Foundation"
	add_to_group(faction_group)
	super._ready()
