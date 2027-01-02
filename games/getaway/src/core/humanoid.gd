class_name Humanoid
extends Node3D
## What someone on foot looks like: the player, a guard, a police officer, someone out in the rain. Its origin is at the feet and it
## faces -Z, like the body it is a child of. Whoever owns it says what the figure is doing with pose() and
## act(), and this plays it.
##
## With the fetched people (PersonModel) it is one of them, moved by the fetched animations: who depends on
## `look` and `outfit`. A guard carries a torch.
## Without them it is a plain figure built from Godot's shapes, with its head covered, which crouches and falls
## over and is otherwise still, so the game runs before anything is fetched.

## Who the figure is. It sets who they are, and the plain figure's clothes.
enum Look { ROBBER, GUARD, POLICE, CIVILIAN }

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
## The plain figure's colours. The slice is one night of rain, and dark clothes away from a lamp are a black shape on black. So that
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

## What the people in the street wear, by `outfit`: a coat, trousers and what is on the head.
const _OUTFITS: Array[Dictionary] = [
	{"cloth": Color(0.045, 0.07, 0.15), "trim": Color(0.035, 0.035, 0.04), "head": Color(0.045, 0.07, 0.15)},
	{"cloth": Color(0.24, 0.16, 0.085), "trim": Color(0.04, 0.045, 0.06), "head": Color(0.12, 0.085, 0.055)},
	{"cloth": Color(0.34, 0.22, 0.02), "trim": Color(0.035, 0.05, 0.085), "head": Color(0.34, 0.22, 0.02)},
	{"cloth": Color(0.2, 0.03, 0.03), "trim": Color(0.04, 0.04, 0.045), "head": Color(0.28, 0.26, 0.23)},
	{"cloth": Color(0.13, 0.135, 0.145), "trim": Color(0.03, 0.03, 0.035), "head": Color(0.045, 0.045, 0.05)},
	{"cloth": Color(0.03, 0.12, 0.095), "trim": Color(0.07, 0.055, 0.04), "head": Color(0.26, 0.09, 0.03)},
]
const _SKIN := Color(0.16, 0.1, 0.075)
const _UMBRELLAS: Array[Color] = [Color(0.03, 0.03, 0.035), Color(0.3, 0.05, 0.05), Color(0.06, 0.1, 0.22)]

@export var look := Look.ROBBER
## Which of the people with this look it is: any number, taken round, or -1 for whoever is next. Set it, and
## `umbrella`, before the figure enters the tree.
@export var outfit := -1
## Gives a CIVILIAN an umbrella. -1 is none; any other number, taken round, is which colour.
@export var umbrella := -1
## Draws the plain figure even when the people have been fetched.
@export var plain_only := false

## Things many figures have one of between them, by name: see _shared().
static var _wardrobe := {}
## How many have been whoever was next, by look.
static var _dealt := {}

var _pose: StringName = &"idle"
var _act: StringName = &""
var _speed := 1.0
var _animations: AnimationPlayer
## Seconds between steps of the animation, or 0 to play it on every drawn frame.
var _step_s := 0.0
var _since_step := 0.0
var _umbrella: Node3D
var _grip: UmbrellaGrip
## The plain figure, when there is no model. It is posed on drawn frames.
var _plain: Node3D


func _ready() -> void:
	if outfit < 0:
		outfit = _dealt.get(look, 0)
		_dealt[look] = outfit + 1
	if plain_only or not PersonModel.available():
		_build_plain()
	else:
		_build_person()
	_show_pose()


## True when the figure is one of the fetched, animated people, false for the plain one.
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


## Moves the figure only every `seconds`, to save work on one too far off for it to show. 0 is every frame.
func set_animation_step(seconds: float) -> void:
	if is_equal_approx(seconds, _step_s):
		return
	_step_s = seconds
	_since_step = 0.0
	if _animations != null:
		_animations.callback_mode_process = (
			AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if seconds > 0.0 else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		)


## Puts the umbrella up, or away. Nothing happens without one.
func hold_umbrella(up: bool) -> void:
	if _umbrella != null:
		_umbrella.visible = up
		_grip.active = up


## The pose it is in, and what it is doing over it ("" for nothing).
func current_pose() -> StringName:
	return _pose


func current_act() -> StringName:
	return _act


func _process(delta: float) -> void:
	if _animations != null and _step_s > 0.0:
		_since_step += delta
		if _since_step >= _step_s:
			_animations.advance(_since_step)
			_since_step = 0.0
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


# --- the person ---


func _build_person() -> void:
	var cast: Array[String] = {
		Look.ROBBER: PersonModel.DRIVER, Look.GUARD: PersonModel.GUARDS, Look.POLICE: PersonModel.POLICE,
		Look.CIVILIAN: PersonModel.STREET,
	}[look]
	var person := PersonModel.make(cast, outfit)
	person.name = "Person"
	# They face +Z; bodies in the game face -Z.
	person.rotation.y = PI
	add_child(person)
	var skeleton := PersonModel.skeleton_of(person)
	if look != Look.CIVILIAN:
		_gun(PersonModel.frame(skeleton, "DEF-hand.R", "Gun"))
	elif umbrella >= 0:
		_umbrella = _build_umbrella(umbrella)
		add_child(_umbrella)
		_grip = UmbrellaGrip.new()
		_grip.umbrella = _umbrella
		skeleton.add_child(_grip)
	if look == Look.GUARD:
		# In the chest bone's space +Z is the way the figure faces.
		_torch(PersonModel.frame(skeleton, "DEF-spine.003", "Kit"), Vector3(0.1, 0.06, 0.13), Vector3.BACK)
	_animations = person.get_node("Moves")
	_animations.animation_finished.connect(_on_animation_finished)


# What the plain figure wears. A civilian's comes from their outfit.
func _colours() -> Dictionary:
	if look != Look.CIVILIAN:
		return _LOOKS[look]
	var colours := _OUTFITS[posmod(outfit, _OUTFITS.size())].duplicate()
	colours.merge({
		"helmet": false, "kit": &"", "visor": _SKIN, "rim": _RIM * 0.5, "rim_tint": 0.8, "glow": 0.0,
		"glow_lighten": _GLOW_LIGHTEN,
	})
	return colours


# The one resource of this name, made by `make` the first time it is asked for.
static func _shared(what: String, make: Callable) -> Resource:
	if not _wardrobe.has(what):
		_wardrobe[what] = make.call()
	return _wardrobe[what]


static func _shared_part(parent: Node3D, part_name: String, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	parent.add_child(part)
	return part


static func _tube(what: String, top: float, bottom: float, height: float) -> Mesh:
	return _shared(what, func() -> Mesh:
		var tube := CylinderMesh.new()
		tube.top_radius = top
		tube.bottom_radius = bottom
		tube.height = height
		tube.radial_segments = 16
		tube.rings = 1
		return tube)


# Held up in the right hand, where UmbrellaGrip keeps it.
static func _build_umbrella(colour: int) -> Node3D:
	var held := Node3D.new()
	held.name = "Umbrella"
	held.position = Vector3(0.24, 1.2, -0.26)
	held.rotation = Vector3(0.1, 0.0, 0.12)
	colour = posmod(colour, _UMBRELLAS.size())
	var silk: Material = _shared("umbrella %d" % colour, func() -> Material:
		var material := _matte(_UMBRELLAS[colour], 0.35)
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.rim_enabled = true
		material.rim = 0.4
		return material)
	var canopy: Mesh = _shared("canopy", func() -> Mesh:
		# Eight flat panels, as an umbrella has.
		var cone := CylinderMesh.new()
		cone.top_radius = 0.02
		cone.bottom_radius = 0.52
		cone.height = 0.2
		cone.radial_segments = 8
		cone.rings = 1
		cone.cap_bottom = false
		return cone)
	_shared_part(held, "Canopy", canopy, silk, Vector3(0.0, 0.93, 0.0))
	_shared_part(held, "Shaft", _tube("shaft", 0.009, 0.009, 1.05), _shared("shaft metal", _gunmetal), Vector3(0.0, 0.5, 0.0))
	return held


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


# Legs, a torso, arms holding a gun out (a civilian's hang at their sides), and a covered head, from capsules
# and boxes.
func _build_plain() -> void:
	var colours := _colours()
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
	if look == Look.CIVILIAN:
		_plain_arms_down(cloth)
	else:
		_plain_arms_and_gun(cloth)

	var head := SphereMesh.new()
	head.radius = 0.15 if colours.helmet else 0.125
	head.height = head.radius * 2.1
	_part(_plain, "Head", head, _matte(colours.head, 0.5 if colours.helmet else 1.0), Vector3(0.0, 1.64, 0.0))
	var visor := BoxMesh.new()
	visor.size = Vector3(0.2, 0.11, 0.04) if colours.helmet else Vector3(0.15, 0.035, 0.02)
	_part(_plain, "Visor", visor, _matte(colours.visor, 0.25), Vector3(0.0, 1.65, -head.radius + 0.01))


func _plain_arms_down(cloth: Material) -> void:
	for side: float in [-1.0, 1.0]:
		var arm := CapsuleMesh.new()
		arm.radius = 0.06
		arm.height = 0.62
		_part(_plain, "ArmLeft" if side < 0.0 else "ArmRight", arm, cloth, Vector3(0.25 * side, 1.12, 0.0))


# The arms reach forward to the gun.
func _plain_arms_and_gun(cloth: Material) -> void:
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


## Bends the right arm up to hold an umbrella, over whatever the animation has it doing.
class UmbrellaGrip:
	extends SkeletonModifier3D

	# The way each bone of the arm points, in the person's own space, whose front is +Z and right is -X. A bone
	# points along its own +X.
	const _BONES := {"Bip01 R UpperArm": Vector3(-0.22, -0.9, 0.36), "Bip01 R Forearm": Vector3(0.1, 0.6, 0.78)}

	## How far up the shaft the hand is.
	const _HOLD_M := 0.08

	var umbrella: Node3D

	func _process_modification_with_delta(_delta: float) -> void:
		var skeleton := get_skeleton()
		for bone_name: String in _BONES:
			var bone := skeleton.find_bone(bone_name)
			if bone < 0:
				continue
			var pose := skeleton.get_bone_global_pose(bone)
			var turn := Quaternion(pose.basis.x.normalized(), (_BONES[bone_name] as Vector3).normalized())
			skeleton.set_bone_global_pose(bone, Transform3D(Basis(turn) * pose.basis, pose.origin))
		# The shaft goes through the fist.
		var wrist := skeleton.get_bone_global_pose(skeleton.find_bone("Bip01 R Hand")).origin
		var fingers := skeleton.get_bone_global_pose(skeleton.find_bone("Bip01 R Finger21")).origin
		umbrella.global_position = skeleton.global_transform * wrist.lerp(fingers, 0.8) - umbrella.global_basis.y.normalized() * _HOLD_M
