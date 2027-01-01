class_name Humanoid
extends Node3D
## What someone on foot looks like: the player, a guard, a police officer. Its origin is at the feet and it
## faces -Z, like the body it is a child of. Whoever owns it says what the figure is doing with pose() and
## act(), and this plays it.
##
## With the fetched model (assets.lock.json "humanoid": Quaternius' Universal Animation Library, CC0) it is
## an animated mannequin, dressed by `look` and with its head covered: nobody in Getaway shows a face. So
## that people can be made out at night, cloth gives off a trace of its colour, the police wear a reflective
## band and a guard carries a torch.
## Without the model it is a plain figure built from Godot's shapes, which crouches and falls over and is
## otherwise still, so the game runs before anything is fetched.

## Who the figure is. It sets the clothes and what covers the head.
enum Look { ROBBER, GUARD, POLICE }

const MODEL_ID := "humanoid"
## Seconds one animation takes to blend into the next.
const BLEND_S := 0.18
## The plain figure's crouch, as a share of its height, and how fast it changes stance.
const CROUCH_SCALE := 0.6
const STANCE_RATE := 10.0

## What a figure can be doing, and the animation that shows it.
const POSES: Dictionary[StringName, StringName] = {
	&"idle": &"Idle",
	&"armed": &"Pistol_Idle",
	&"walk": &"Walk",
	&"run": &"Jog_Fwd",
	&"sprint": &"Sprint",
	&"aim": &"Pistol_Aim_Neutral",
	&"crouch": &"Crouch_Idle",
	&"crouch_walk": &"Crouch_Fwd",
	&"dazed": &"Hit_Head",
	&"down": &"Death01",
}
## Things done once over the pose, after which the pose carries on.
const ACTS: Dictionary[StringName, StringName] = {
	&"fire": &"Pistol_Shoot",
	&"reload": &"Pistol_Reload",
	&"hit": &"Hit_Chest",
}
const _HEAD_BONE := "DEF-head"
const _HAND_BONE := "DEF-hand.R"
const _CHEST_BONE := "DEF-spine.003"

## The slice is one night of rain, and dark clothes away from a lamp are a black shape on black. So that
## people can be made out: cloth gives off a trace of its colour, lightened (_CLOTH_GLOW, as an emission
## energy, and _GLOW_LIGHTEN), and catches the light at its edges (_RIM); the police wear a reflective band; a guard carries a torch.
## That edge light is mostly white (_RIM_TINT is the share of the cloth's own colour in it), which washes
## near-black cloth out to pale grey, so the robber has a weaker one that keeps more of the cloth's colour.
## Lightening does the same to the glow of near-black cloth, so the robber gives off much less, and only the
## cloth's own colour.
const _CLOTH_GLOW := 0.1
const _GLOW_LIGHTEN := 0.25
const _ROBBER_GLOW := 0.03
const _ROBBER_GLOW_LIGHTEN := 0.0
const _RIM := 0.6
const _RIM_TINT := 0.3
const _ROBBER_RIM := 0.2
const _ROBBER_RIM_TINT := 0.75
const _BAND_COLOUR := Color(0.8, 0.86, 0.5)
const _BAND_GLOW := 0.7
const _TORCH_COLOUR := Color(1.0, 0.93, 0.8)
const _TORCH_ENERGY := 2.0
const _TORCH_RANGE_M := 9.0
const _TORCH_ANGLE_DEG := 26.0

## Clothes, and what is on the head: `cloth` is the body, `trim` the joints, gloves and boots (on the plain
## figure, the legs). `rim` and `rim_tint` are the edge light on both, `glow` and `glow_lighten` what they give
## off.
const _LOOKS := {
	Look.ROBBER: {
		"cloth": Color(0.11, 0.12, 0.145), "trim": Color(0.025, 0.027, 0.032), "helmet": false, "kit": &"",
		"head": Color(0.02, 0.02, 0.025), "visor": Color(0.16, 0.17, 0.19),
		"rim": _ROBBER_RIM, "rim_tint": _ROBBER_RIM_TINT,
		"glow": _ROBBER_GLOW, "glow_lighten": _ROBBER_GLOW_LIGHTEN,
	},
	Look.GUARD: {
		"cloth": Color(0.32, 0.31, 0.28), "trim": Color(0.09, 0.09, 0.09), "helmet": true, "kit": &"torch",
		"head": Color(0.1, 0.1, 0.1), "visor": Color(0.02, 0.02, 0.025),
		"rim": _RIM, "rim_tint": _RIM_TINT,
		"glow": _CLOTH_GLOW, "glow_lighten": _GLOW_LIGHTEN,
	},
	Look.POLICE: {
		"cloth": Color(0.1, 0.16, 0.34), "trim": Color(0.04, 0.05, 0.09), "helmet": true, "kit": &"band",
		"head": Color(0.82, 0.83, 0.85), "visor": Color(0.02, 0.025, 0.04),
		"rim": _RIM, "rim_tint": _RIM_TINT,
		"glow": _CLOTH_GLOW, "glow_lighten": _GLOW_LIGHTEN,
	},
}

@export var look := Look.ROBBER
## Draws the plain figure even when the model has been fetched.
@export var plain_only := false

## Fetched scenes found not to be the model this expects. Each is refused, with a warning, once.
static var _refused := {}

var _pose: StringName = &"idle"
var _act: StringName = &""
var _speed := 1.0
var _animations: AnimationPlayer
## The plain figure, when there is no model. It is posed on drawn frames.
var _plain: Node3D


func _ready() -> void:
	var model := AssetLib.scene(MODEL_ID) if not plain_only else null
	if model == null or not _build_model(model):
		_build_plain()
	_show_pose()


## True when the figure is the animated model, false for the plain one.
func has_model() -> bool:
	return _animations != null


## What the figure is doing from now on: a key of POSES. `speed` plays a walk or a run faster or slower, to
## match how fast the body is going. Calling it every frame with the same pose is fine.
func pose(to: StringName, speed := 1.0) -> void:
	if not POSES.has(to):
		push_error("Humanoid: no pose '%s'" % to)
		return
	_speed = speed
	if to == _pose:
		if _animations != null and _act == &"":
			_animations.speed_scale = _speed
		return
	_pose = to
	# Going down cuts short whatever was being done.
	if to == &"down":
		_act = &""
	if _act == &"":
		_show_pose()


## Does something once, a key of ACTS, then goes back to the pose. Nothing shows on the plain figure.
func act(what: StringName) -> void:
	if not ACTS.has(what):
		push_error("Humanoid: no act '%s'" % what)
		return
	if _animations == null or _pose == &"down":
		return
	_act = what
	_animations.speed_scale = 1.0
	if _animations.current_animation == ACTS[what]:
		# Again before the last one finished: a second shot. Playing what is already playing does nothing.
		_animations.seek(0.0, true)
	else:
		_animations.play(ACTS[what], BLEND_S * 0.5)


## The pose it is in, and what it is doing over it ("" for nothing).
func current_pose() -> StringName:
	return _pose


func current_act() -> StringName:
	return _act


func _process(delta: float) -> void:
	if _plain == null:
		return
	var ease_in := 1.0 - exp(-STANCE_RATE * delta)
	var crouched := _pose == &"crouch" or _pose == &"crouch_walk"
	_plain.scale.y = lerpf(_plain.scale.y, CROUCH_SCALE if crouched else 1.0, ease_in)
	_plain.rotation.x = lerpf(_plain.rotation.x, PI * 0.5 if _pose == &"down" else 0.0, ease_in)


func _show_pose() -> void:
	if _animations == null:
		return
	_animations.speed_scale = _speed
	_animations.play(POSES[_pose], BLEND_S)


func _on_animation_finished(_animation: StringName) -> void:
	if _act != &"":
		_act = &""
		_show_pose()


# --- the model ---


# Puts the fetched model under this node, dressed for the look. False, adding nothing, when the scene is not
# the model this expects.
func _build_model(scene: PackedScene) -> bool:
	if _refused.has(scene):
		return false
	var model := scene.instantiate() as Node3D
	var skeleton: Skeleton3D = model.find_child("Skeleton3D", true, false) if model != null else null
	var animations: AnimationPlayer = model.find_child("AnimationPlayer", true, false) if model != null else null
	var missing := animations == null or skeleton == null or skeleton.find_bone(_HEAD_BONE) < 0
	for animation: StringName in POSES.values() + ACTS.values():
		missing = missing or not animations.has_animation(animation)
	if missing:
		_refused[scene] = true
		push_warning('Humanoid: the fetched model "%s" is not the one expected; drawing a plain figure.' % MODEL_ID)
		if model != null:
			model.free()
		return false
	model.name = "Model"
	# The model faces +Z; bodies in the game face -Z.
	model.rotation.y = PI
	add_child(model)

	var colours: Dictionary = _LOOKS[look]
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.get_surface_override_material_count():
			var material := mesh.mesh.surface_get_material(surface)
			var joints := material != null and material.resource_name.contains("Joints")
			mesh.set_surface_override_material(surface, _cloth(colours, colours.trim if joints else colours.cloth))

	var head := _attachment(skeleton, _HEAD_BONE, "HeadCover")
	if colours.helmet:
		_helmet(head, colours.head, colours.visor)
	else:
		_balaclava(head, colours.head, colours.visor)
	_gun(_attachment(skeleton, _HAND_BONE, "Gun"))
	# In the chest bone's space +Z is the way the figure faces.
	var chest := _attachment(skeleton, _CHEST_BONE, "Kit")
	if colours.kit == &"band":
		_band(chest, Vector3(0.0, 0.03, 0.01))
	elif colours.kit == &"torch":
		_torch(chest, Vector3(0.1, 0.06, 0.13), Vector3.BACK)

	animations.animation_finished.connect(_on_animation_finished)
	_animations = animations
	return true


# A node that rides on a bone. The skeleton moves it on drawn frames, so it is not interpolated between
# physics ticks: it would trail the animated body.
static func _attachment(skeleton: Skeleton3D, bone: String, attachment_name: String) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new()
	attachment.name = attachment_name
	attachment.bone_name = bone
	attachment.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	skeleton.add_child(attachment)
	return attachment


# A knitted mask over the whole head, with a pair of goggles where the eyes would be. In the head bone's
# space: +Y is up and +Z is the way the face looks.
static func _balaclava(head: Node3D, wool: Color, lens: Color) -> void:
	var hood := SphereMesh.new()
	hood.radius = 0.13
	hood.height = 0.31
	_part(head, "Hood", hood, _matte(wool, 1.0), Vector3(0.0, 0.125, 0.012))
	var neck := CylinderMesh.new()
	neck.top_radius = 0.085
	neck.bottom_radius = 0.09
	neck.height = 0.16
	_part(head, "Neck", neck, _matte(wool, 1.0), Vector3(0.0, -0.02, -0.005))
	var goggles := BoxMesh.new()
	goggles.size = Vector3(0.19, 0.05, 0.06)
	_part(head, "Goggles", goggles, _matte(lens, 0.25), Vector3(0.0, 0.14, 0.118))


# A helmet with a full visor down over the face, and a wrap round the neck.
static func _helmet(head: Node3D, shell: Color, visor: Color) -> void:
	var dome := SphereMesh.new()
	dome.radius = 0.14
	dome.height = 0.29
	_part(head, "Helmet", dome, _matte(shell, 0.45), Vector3(0.0, 0.135, 0.005))
	var face := SphereMesh.new()
	face.radius = 0.125
	face.height = 0.21
	_part(head, "Visor", face, _matte(visor, 0.15), Vector3(0.0, 0.105, 0.05))
	var neck := CylinderMesh.new()
	neck.top_radius = 0.1
	neck.bottom_radius = 0.095
	neck.height = 0.14
	_part(head, "Neck", neck, _matte(Color(0.03, 0.03, 0.035), 1.0), Vector3(0.0, -0.03, -0.005))


# A pistol in the right hand. In the hand bone's space +Y runs from the wrist along the fingers.
static func _gun(hand: Node3D) -> void:
	var metal := _gunmetal()
	var slide := BoxMesh.new()
	slide.size = Vector3(0.035, 0.24, 0.045)
	_part(hand, "Slide", slide, metal, Vector3(0.0, 0.17, 0.045))
	var grip := BoxMesh.new()
	grip.size = Vector3(0.032, 0.05, 0.11)
	_part(hand, "Grip", grip, metal, Vector3(0.0, 0.085, 0.0))


# A reflective band round the chest, as on a police vest. It gives off a little light of its own, since
# nothing in the dark is there for it to reflect.
static func _band(chest: Node3D, at: Vector3) -> void:
	var band := CylinderMesh.new()
	band.top_radius = 0.2
	band.bottom_radius = 0.2
	band.height = 0.05
	band.cap_top = false
	band.cap_bottom = false
	var material := _matte(_BAND_COLOUR, 0.3)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.emission_enabled = true
	material.emission = _BAND_COLOUR
	material.emission_energy_multiplier = _BAND_GLOW
	# The chest is wider than it is deep.
	_part(chest, "Band", band, material, at).scale = Vector3(1.0, 1.0, 0.74)


# A small torch clipped to the chest, lighting the ground ahead and the one who carries it. `ahead` is the
# way the figure faces, in `chest`'s space.
static func _torch(chest: Node3D, at: Vector3, ahead: Vector3) -> void:
	var lens := BoxMesh.new()
	lens.size = Vector3(0.035, 0.05, 0.03)
	var glass := _matte(_TORCH_COLOUR, 0.2)
	glass.emission_enabled = true
	glass.emission = _TORCH_COLOUR
	glass.emission_energy_multiplier = 2.0
	_part(chest, "TorchLens", lens, glass, at)
	var beam := SpotLight3D.new()
	beam.name = "Torch"
	beam.light_color = _TORCH_COLOUR
	beam.light_energy = _TORCH_ENERGY
	beam.spot_range = _TORCH_RANGE_M
	beam.spot_angle = _TORCH_ANGLE_DEG
	beam.shadow_enabled = false
	chest.add_child(beam)
	# A light shines along its own -Z; it is tipped a little down, at the ground ahead.
	beam.transform = Transform3D(Basis.looking_at(ahead + Vector3.DOWN * 0.25), at + ahead * 0.03)


static func _part(parent: Node3D, part_name: String, mesh: PrimitiveMesh, material: Material, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	mesh.material = material
	part.mesh = mesh
	part.position = at
	parent.add_child(part)
	return part


static func _matte(colour: Color, roughness := 0.85) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	return material


# Cloth: matte, with a trace of its own colour given off and its edges catching the light, so a figure in
# the dark is a shape that can be made out.
static func _cloth(look_colours: Dictionary, colour: Color, roughness := 0.85) -> StandardMaterial3D:
	var material := _matte(colour, roughness)
	material.rim_enabled = true
	material.rim = look_colours.rim
	material.rim_tint = look_colours.rim_tint
	material.emission_enabled = true
	material.emission = colour.lightened(look_colours.glow_lighten)
	material.emission_energy_multiplier = look_colours.glow
	return material


static func _gunmetal() -> StandardMaterial3D:
	var material := _matte(Color(0.06, 0.06, 0.065), 0.4)
	material.metallic = 0.7
	return material


# --- the plain figure ---


# Legs, a torso, arms holding a gun out, and a covered head, from capsules and boxes.
func _build_plain() -> void:
	var colours: Dictionary = _LOOKS[look]
	_plain = Node3D.new()
	_plain.name = "Plain"
	# Posed on drawn frames.
	_plain.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_plain)
	var cloth := _cloth(colours, colours.cloth)
	var trim := _cloth(colours, colours.trim, 0.9)

	for side: float in [-1.0, 1.0]:
		var leg := CapsuleMesh.new()
		leg.radius = 0.085
		leg.height = 0.86
		_part(_plain, "LegLeft" if side < 0.0 else "LegRight", leg, trim, Vector3(0.1 * side, 0.43, 0.0))
	var torso := CapsuleMesh.new()
	torso.radius = 0.2
	torso.height = 0.7
	_part(_plain, "Torso", torso, cloth, Vector3(0.0, 1.17, 0.0))
	if colours.kit == &"band":
		_band(_plain, Vector3(0.0, 1.3, 0.0))
	elif colours.kit == &"torch":
		_torch(_plain, Vector3(0.1, 1.36, -0.2), Vector3.FORWARD)
	# The arms reach forward to the gun.
	var arm_left := CapsuleMesh.new()
	arm_left.radius = 0.065
	arm_left.height = 0.62
	_part(_plain, "ArmLeft", arm_left, cloth, Vector3(-0.19, 1.27, -0.2)).basis = Basis(
		Vector3(0.94, 0.0, 0.34), Vector3(0.2, 0.81, -0.55), Vector3(-0.28, 0.59, 0.76)
	)
	var arm_right := CapsuleMesh.new()
	arm_right.radius = 0.065
	arm_right.height = 0.62
	_part(_plain, "ArmRight", arm_right, cloth, Vector3(0.24, 1.33, -0.2)).basis = Basis(
		Vector3.RIGHT, Vector3(0.0, 0.34, -0.94), Vector3(0.0, 0.94, 0.34)
	)
	var gun := BoxMesh.new()
	gun.size = Vector3(0.04, 0.12, 0.3)
	_part(_plain, "Gun", gun, _gunmetal(), Vector3(0.25, 1.37, -0.52))

	var head := SphereMesh.new()
	head.radius = 0.15 if colours.helmet else 0.125
	head.height = head.radius * 2.1
	_part(_plain, "Head", head, _matte(colours.head, 0.5 if colours.helmet else 1.0), Vector3(0.0, 1.64, 0.0))
	var visor := BoxMesh.new()
	visor.size = Vector3(0.2, 0.11, 0.04) if colours.helmet else Vector3(0.15, 0.035, 0.02)
	_part(_plain, "Visor", visor, _matte(colours.visor, 0.25), Vector3(0.0, 1.65, -head.radius + 0.01))
