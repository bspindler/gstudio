class_name Rain
extends GPUParticles3D
## Rain that follows the camera: a box of falling streaks kept over wherever the player is looking from, and
## the rings the drops leave where they land.
##
## The streaks stop at whatever is overhead (the Roofs height field), so it is dry in the tunnel, in the
## garage and under the elevated road. A drop is tested against the roofs a step ahead of where it is (the
## scene's collision_base_size), because it falls most of a metre between tests and would otherwise show
## through a ceiling before it was stopped. The quality preset thins the rain through `amount_ratio` (see
## LookPresets), and the splashes thin with it.

## The render layer the streaks are drawn on, and no other (counted from 1, as in the editor). A spotlight
## must leave it out of its cull mask: lit by one, the streaks' own lighting goes wrong and they draw as
## black and red dashes. Omni lights (the streetlights) light them as they should.
const RENDER_LAYER := 2

## How far above the camera the drops start.
const HEIGHT_ABOVE_CAMERA_M := 16.0
## How far ahead of the camera the middle of the rain is, so more of it falls in view.
const LEAD_M := 8.0
## How many splashes are on the ground at once in full rain.
const SPLASHES := 32
const SPLASH_LIFE_S := 0.32
## Splashes land within this distance of the camera.
const SPLASH_REACH_M := 14.0
const SPLASH_SIZE_M := 0.36
## A splash's drop is traced down from this far above the camera: higher than any roof, so that it lands on
## top of a building and not on the ground inside it.
const SPLASH_DROP_FROM_M := 80.0

const _RING_PX := 64
const _SPLASH_SEED := 9041

var _splashes: Array[Decal] = []
var _ages := PackedFloat32Array()
var _rng := Rng.new(_SPLASH_SEED)


func _ready() -> void:
	# The rain is placed in the world each frame, whatever it is parented to.
	top_level = true
	# It and its splashes are moved on drawn frames, so they must not be interpolated between physics ticks
	# as well. The splashes take this from the rain.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	layers = 1 << (RENDER_LAYER - 1)
	var ring := _ring_texture(false)
	var ring_normal := _ring_texture(true)
	for i in SPLASHES:
		var splash := Decal.new()
		splash.top_level = true
		splash.size = Vector3(SPLASH_SIZE_M, 0.5, SPLASH_SIZE_M)
		splash.texture_albedo = ring
		splash.texture_normal = ring_normal
		splash.albedo_mix = 0.12
		splash.upper_fade = 0.0
		splash.visible = false
		add_child(splash)
		_splashes.append(splash)
		# Staggered, so they do not all land on the same frame.
		_ages.append(SPLASH_LIFE_S * (1.0 + float(i) / SPLASHES))


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var ahead := -camera.global_basis.z
		ahead.y = 0.0
		global_position = camera.global_position + ahead.normalized() * LEAD_M + Vector3(0.0, HEIGHT_ABOVE_CAMERA_M, 0.0)
	for i in SPLASHES:
		_ages[i] += delta
		var splash := _splashes[i]
		if not splash.visible:
			continue
		var life := _ages[i] / SPLASH_LIFE_S
		if life >= 1.0:
			splash.visible = false
			continue
		splash.scale = Vector3.ONE * lerpf(0.25, 1.0, life)
		splash.modulate.a = 1.0 - life


func _physics_process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_visible_in_tree():
		return
	var space := get_world_3d().direct_space_state
	var wanted := int(round(SPLASHES * amount_ratio))
	for i in wanted:
		if _ages[i] < SPLASH_LIFE_S * (1.0 + _rng.randf() * 0.5):
			continue
		# A drop falls from high above to whatever is under it: the road, a roof, the deck.
		var angle := _rng.randf() * TAU
		var from := camera.global_position + Vector3(cos(angle), 0.0, sin(angle)) * (sqrt(_rng.randf()) * SPLASH_REACH_M)
		from.y += SPLASH_DROP_FROM_M
		var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (SPLASH_DROP_FROM_M + 30.0), 1 << (Harbor.LAYER_WORLD - 1))
		var hit := space.intersect_ray(query)
		if hit.is_empty() or hit.normal.y < 0.7:
			continue
		_splashes[i].global_position = hit.position
		_splashes[i].visible = true
		_ages[i] = 0.0


# A ring that is see-through in the middle and at the rim: as a white ring whose alpha is its strength, or as
# the normal map of that ring standing up from the surface.
static func _ring_texture(as_normal: bool) -> ImageTexture:
	var image := Image.create(_RING_PX, _RING_PX, true, Image.FORMAT_RGBA8)
	var centre := Vector2(_RING_PX, _RING_PX) * 0.5
	for y in _RING_PX:
		for x in _RING_PX:
			var out := Vector2(x + 0.5, y + 0.5) - centre
			var radius := out.length() / centre.x
			var height := _ring_height(radius)
			if as_normal:
				var slope := (_ring_height(radius + 0.02) - _ring_height(radius - 0.02)) * 4.0
				var tilt := out.normalized() * -slope
				image.set_pixel(x, y, Color(tilt.x * 0.5 + 0.5, tilt.y * 0.5 + 0.5, 1.0, 1.0))
			else:
				image.set_pixel(x, y, Color(1.0, 1.0, 1.0, height))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _ring_height(radius: float) -> float:
	return smoothstep(0.5, 0.75, radius) * smoothstep(0.98, 0.8, radius)
