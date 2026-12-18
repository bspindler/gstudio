extends OmniLight3D
## The light of a muzzle flash or an explosion: it starts at the energy set in the scene and burns out.

## Seconds from entering the world to dark.
@export var fade_s := 0.1


func _ready() -> void:
	create_tween().tween_property(self, ^"light_energy", 0.0, fade_s)
