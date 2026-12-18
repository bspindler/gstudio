extends SceneTree
## Draws the particle textures in assets/fx from seeded noise, so the game needs no outside art for its effects.
## The PNGs are committed; run this again only to change how they look:
##
##     tools/godot.sh --headless --path games/getaway -s tools/gen_fx_textures.gd
##     tools/godot.sh --headless --path games/getaway --import
##
## The same seeds give the same pictures on every run.
##
## smoke_puff.png    4 x 4 flipbook: a puff of smoke that swells and thins out. Grey, tinted by the particle.
## fireball.png      4 x 4 flipbook: a ball of fire that swells and breaks up. Coloured by heat, drawn additive.
## muzzle_flash.png  2 x 2 sheet: four different star-shaped flashes; a particle picks one at random.
## splash_ring.png   one ripple ring, drawn flat on the ground.
## soft_dot.png      one soft round dot: droplets, chips, a spark's glow.

const OUT := "res://assets/fx/"
## Frames along each side of a flipbook, and the size of one frame in pixels.
const GRID := 4
const FRAME := 128

# Heat to colour, coolest first: nothing, deep red, orange, yellow, white.
const _HEAT: Array[Color] = [
	Color(0.0, 0.0, 0.0),
	Color(0.55, 0.06, 0.0),
	Color(1.0, 0.42, 0.04),
	Color(1.0, 0.85, 0.35),
	Color(1.0, 1.0, 0.95),
]


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	_save(_flipbook(GRID, FRAME, _smoke_pixel.bind(_noise(11, 1.6), _noise(12, 4.5))), "smoke_puff.png")
	_save(_flipbook(GRID, FRAME, _fire_pixel.bind(_noise(21, 2.2), _noise(22, 5.0))), "fireball.png")
	_save(_flipbook(2, FRAME, _flash_pixel.bind(_noise(31, 1.0))), "muzzle_flash.png")
	_save(_flipbook(1, 64, _ring_pixel.bind(_noise(41, 1.5))), "splash_ring.png")
	_save(_flipbook(1, 32, _dot_pixel), "soft_dot.png")
	quit()


func _save(image: Image, file: String) -> void:
	var err := image.save_png(OUT + file)
	if err != OK:
		push_error("gen_fx_textures: could not write %s (error %d)" % [OUT + file, err])
	else:
		print("wrote ", OUT + file)


func _noise(noise_seed: int, frequency: float) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.frequency = frequency
	return noise


## A sheet of `grid` x `grid` frames, each `frame` pixels square. `pixel` is called as pixel(p, t, index) for every
## pixel: p is its place in its frame, from -1 to 1 on both axes with y up; t runs from 0 on the first frame to 1
## on the last; index is the frame's number. It returns the pixel's colour.
func _flipbook(grid: int, frame: int, pixel: Callable) -> Image:
	var image := Image.create(grid * frame, grid * frame, false, Image.FORMAT_RGBA8)
	var frames := grid * grid
	for index in frames:
		var t := 0.0 if frames == 1 else float(index) / float(frames - 1)
		@warning_ignore("integer_division")
		var origin := Vector2i(index % grid, index / grid) * frame
		for y in frame:
			for x in frame:
				var p := Vector2((x + 0.5) / frame * 2.0 - 1.0, 1.0 - (y + 0.5) / frame * 2.0)
				image.set_pixelv(origin + Vector2i(x, y), pixel.call(p, t, index))
	return image


func _smoke_pixel(p: Vector2, t: float, _index: int, shape: FastNoiseLite, detail: FastNoiseLite) -> Color:
	var billow := shape.get_noise_3d(p.x, p.y, t * 0.6)
	var wisps := detail.get_noise_3d(p.x, p.y, t * 0.35) * 0.5 + 0.5
	# The puff's edge is pushed in and out by the noise, and it swells as it ages.
	var from_edge := clampf(1.0 - (p.length() + billow * 0.28) / lerpf(0.7, 0.92, t), 0.0, 1.0)
	var density := smoothstep(0.0, 0.55, from_edge)
	# It thins from the outside in: late frames keep only their thickest wisps.
	var thin := lerpf(0.15, 0.8, t)
	density *= smoothstep(thin - 0.25, thin + 0.25, wisps + from_edge * 0.8)
	density *= smoothstep(1.0, 0.85, p.length())
	# Lighter on top and where it is thick, so it reads as a lit volume and not a flat disc.
	var light := clampf(0.66 + 0.16 * p.y + 0.3 * (wisps - 0.5) + 0.1 * from_edge, 0.0, 1.0)
	return Color(light, light, light, density)


func _fire_pixel(p: Vector2, t: float, _index: int, shape: FastNoiseLite, detail: FastNoiseLite) -> Color:
	var billow := shape.get_noise_3d(p.x, p.y, t * 0.9)
	# Ridged noise gives the bright seams of a rolling fireball.
	var seams := 1.0 - absf(detail.get_noise_3d(p.x, p.y, t * 0.7))
	var from_edge := clampf(1.0 - (p.length() + billow * 0.3) / lerpf(0.5, 0.8, t), 0.0, 1.0)
	var heat := pow(from_edge, lerpf(0.7, 1.4, t)) * lerpf(1.0, seams * seams * 1.2, 0.35 + 0.65 * t)
	# It breaks up as it burns out.
	var gone := lerpf(-0.2, 0.75, t)
	heat *= smoothstep(gone - 0.2, gone + 0.3, seams * 0.6 + from_edge)
	heat = clampf(heat * lerpf(1.5, 1.0, t), 0.0, 1.0) * smoothstep(0.98, 0.75, p.length())
	return _heat_colour(heat)


func _flash_pixel(p: Vector2, _t: float, index: int, rays: FastNoiseLite) -> Color:
	var r := p.length()
	var angle := p.angle()
	# Noise read around a circle gives rays of uneven length that join up at the full turn.
	var ray := rays.get_noise_3d(cos(angle) * 1.6, sin(angle) * 1.6, index * 7.3) * 0.5 + 0.5
	var reach := 0.22 + 0.72 * pow(clampf(ray * 1.5, 0.0, 1.0), 3.0)
	var heat := pow(clampf(1.0 - r / reach, 0.0, 1.0), 1.4) + exp(-pow(r / 0.2, 2.0))
	return _heat_colour(clampf(heat, 0.0, 1.0) * smoothstep(1.0, 0.85, r))


func _ring_pixel(p: Vector2, _t: float, _index: int, breaks: FastNoiseLite) -> Color:
	var r := p.length()
	var angle := p.angle()
	var broken := breaks.get_noise_2d(cos(angle) * 2.0, sin(angle) * 2.0) * 0.5 + 0.5
	var ring := exp(-pow((r - 0.74) / 0.09, 2.0)) * lerpf(0.55, 1.0, broken)
	return Color(1.0, 1.0, 1.0, clampf(ring, 0.0, 1.0))


func _dot_pixel(p: Vector2, _t: float, _index: int) -> Color:
	var soft := smoothstep(1.0, 0.0, p.length())
	return Color(1.0, 1.0, 1.0, soft * soft)


## A heat from 0 to 1 as a colour on the _HEAT ramp. Its alpha is the heat too, so cold pixels add nothing.
func _heat_colour(heat: float) -> Color:
	var at := clampf(heat, 0.0, 1.0) * (_HEAT.size() - 1)
	var low := mini(int(at), _HEAT.size() - 2)
	var colour := _HEAT[low].lerp(_HEAT[low + 1], at - low)
	colour.a = smoothstep(0.0, 0.3, heat)
	return colour
