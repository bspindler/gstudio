class_name WetSurface
extends RefCounted
## Makes the district look rained on: the road, tarmac and concrete are swapped for a wet version of
## themselves (wet_surface.gdshader), glossier all over and mirror-smooth in the puddles of a rain mask.

## The kit materials that get wet. Roofs and pavements are concrete, so they puddle too.
const WET_IDS: Array[String] = ["wet_asphalt", "tarmac_lines", "concrete"]
const SHADER := preload("res://src/look/wet_surface.gdshader")

const _MASK_SIZE := 512

static var _rain_mask: NoiseTexture2D
# The dry material's instance id -> its wet version, so each is made once and shared.
static var _wet: Dictionary[int, ShaderMaterial] = {}


## Swaps every surface under `root` that is drawn with one of the WET_IDS materials for its wet version.
## The meshes are untouched: the wet material is an override on the node drawing them. Returns how many
## surfaces were swapped.
static func soak(root: Node) -> int:
	var dry: Array[Material] = []
	for id in WET_IDS:
		dry.append(BuildingKit.material(id))
	var soaked := 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance.mesh == null:
			continue
		for surface in instance.mesh.get_surface_count():
			var material := instance.mesh.surface_get_material(surface)
			if material in dry:
				instance.set_surface_override_material(surface, wet_version(material as BaseMaterial3D))
				soaked += 1
	return soaked


## Takes the wet off every surface under `root` that soak() swapped.
static func dry(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance.mesh == null:
			continue
		for surface in instance.mesh.get_surface_count():
			var wet := instance.get_surface_override_material(surface) as ShaderMaterial
			if wet != null and wet.shader == SHADER:
				instance.set_surface_override_material(surface, null)


## The wet version of a material: its colour, normal and roughness maps under the rain shader.
static func wet_version(dry: BaseMaterial3D) -> ShaderMaterial:
	var id := dry.get_instance_id()
	if _wet.has(id):
		return _wet[id]
	var wet := ShaderMaterial.new()
	wet.shader = SHADER
	wet.set_shader_parameter("albedo_color", dry.albedo_color)
	wet.set_shader_parameter("albedo_texture", dry.albedo_texture)
	wet.set_shader_parameter("normal_texture", dry.normal_texture)
	wet.set_shader_parameter("roughness_texture", dry.roughness_texture)
	wet.set_shader_parameter("roughness", dry.roughness)
	wet.set_shader_parameter("rain_mask", rain_mask())
	_wet[id] = wet
	return wet


## Where water stands: a tiling noise laid over the district's ground plan.
static func rain_mask() -> NoiseTexture2D:
	if _rain_mask == null:
		var noise := FastNoiseLite.new()
		noise.seed = Harbor.HARBOR_SEED
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.012
		noise.fractal_octaves = 4
		_rain_mask = NoiseTexture2D.new()
		_rain_mask.width = _MASK_SIZE
		_rain_mask.height = _MASK_SIZE
		_rain_mask.seamless = true
		_rain_mask.generate_mipmaps = true
		_rain_mask.noise = noise
	return _rain_mask
