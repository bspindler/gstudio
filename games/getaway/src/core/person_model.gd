class_name PersonModel
extends RefCounted
## The realistic people: the Microsoft Rocketbox avatars in assets.lock.json (see ASSETS.md), moved by the
## animations of the fetched "humanoid" library.
##
## The two sets have different skeletons, so library() turns the animations into ones for a person's: for each
## moment it takes how far every bone has turned from its rest in the one, and turns the matching bone of the
## other as far. The avatars stand with their arms half down and the library's with theirs straight out, so the
## arms, legs and fingers are first brought into line (_lined_up). Everyone of one build shares the result.
##
## frame() is a place on a person's bone that is turned the way the library's own bone is, so what is held or
## worn is placed the same on anyone.

const ANIMATIONS := "humanoid"
## Who there is to be, as asset ids. Nobody here is a child, and nobody is to be added who is.
const DRIVER: Array[String] = ["person_driver"]
const GUARDS: Array[String] = ["person_guard_1", "person_guard_2"]
const POLICE: Array[String] = ["person_police_1", "person_police_2"]
const STREET: Array[String] = [
	"person_street_1", "person_street_2", "person_street_3", "person_street_4", "person_street_5", "person_street_6",
	"person_street_7", "person_street_8",
]

## The library's bone each of a person's follows. A person's thighs hang from the first bone of the spine, not
## the pelvis, so that bone goes with the hips. In order: a bone comes after the one it hangs from.
const BONES := {
	"Bip01 Pelvis": "DEF-hips", "Bip01 Spine": "DEF-hips", "Bip01 Spine1": "DEF-spine.002", "Bip01 Spine2": "DEF-spine.003",
	"Bip01 Neck": "DEF-neck", "Bip01 Head": "DEF-head",
	"Bip01 L Clavicle": "DEF-shoulder.L", "Bip01 L UpperArm": "DEF-upper_arm.L", "Bip01 L Forearm": "DEF-forearm.L",
	"Bip01 L Hand": "DEF-hand.L",
	"Bip01 R Clavicle": "DEF-shoulder.R", "Bip01 R UpperArm": "DEF-upper_arm.R", "Bip01 R Forearm": "DEF-forearm.R",
	"Bip01 R Hand": "DEF-hand.R",
	"Bip01 L Thigh": "DEF-thigh.L", "Bip01 L Calf": "DEF-shin.L", "Bip01 L Foot": "DEF-foot.L", "Bip01 L Toe0": "DEF-toe.L",
	"Bip01 R Thigh": "DEF-thigh.R", "Bip01 R Calf": "DEF-shin.R", "Bip01 R Foot": "DEF-foot.R", "Bip01 R Toe0": "DEF-toe.R",
}
const _ROOT := "Bip01"
const _FINGERS: Array[String] = ["thumb", "f_index", "f_middle", "f_ring", "f_pinky"]
## Bones brought into line with the library's before they follow it, and the bone each points at.
const _LIMBS := {
	"UpperArm": "Forearm", "Forearm": "Hand", "Thigh": "Calf", "Calf": "Foot",
}
const _SAMPLES_PER_S := 30.0
## A trace of their own colours given off, so that people in dark clothes can be made out away from a lamp.
const _GLOW := 0.1

static var _available := -1
# Build (its rest pose, as a number) -> {library, lined_up}.
static var _builds := {}
static var _readied := {}


## True when the people and the animations have all been fetched and imported.
static func available() -> bool:
	if _available < 0:
		_available = 1
		for id: String in [ANIMATIONS] + DRIVER + GUARDS + POLICE + STREET:
			if not AssetLib.has(id) or AssetLib.scene(id) == null:
				_available = 0
				break
	return _available == 1


## A new person, facing +Z, with an AnimationPlayer called "Moves" that plays the library's animations. `which`
## is a place in `cast`, taken round.
static func make(cast: Array[String], which: int) -> Node3D:
	var id := cast[posmod(which, cast.size())]
	var person: Node3D = AssetLib.scene(id).instantiate()
	# The file's own player holds one still pose.
	var still: Node = person.find_child("AnimationPlayer", true, false)
	if still != null:
		still.get_parent().remove_child(still)
		still.free()
	_ready_materials(id, person)
	var moves := AnimationPlayer.new()
	moves.name = "Moves"
	person.add_child(moves)
	moves.add_animation_library(&"", _build_of(skeleton_of(person)).library)
	return person


static func skeleton_of(person: Node3D) -> Skeleton3D:
	return person.find_child("Skeleton3D", true, false)


## Something that rides on a person's bone: the library's `bone` ("DEF-hand.R") and the way that one is turned.
static func frame(skeleton: Skeleton3D, bone: String, frame_name: String) -> Node3D:
	var own: String = BONES.find_key(bone)
	var attachment := BoneAttachment3D.new()
	attachment.name = frame_name + "Bone"
	attachment.bone_name = own
	# The skeleton moves it on drawn frames, so it is not interpolated between physics ticks: it would trail.
	attachment.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	skeleton.add_child(attachment)
	var held := Node3D.new()
	held.name = frame_name
	held.basis = Basis((_build_of(skeleton).lined_up[own] as Quaternion).inverse() * _library_rest(bone))
	attachment.add_child(held)
	return held


# The people are lit by street lamps in the rain: cloth is matte, skin a little less so.
static func _ready_materials(id: String, person: Node3D) -> void:
	if _readied.has(id):
		return
	_readied[id] = true
	for node in person.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		for surface in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface) as BaseMaterial3D
			if material == null:
				continue
			material.metallic = 0.0
			material.roughness = 0.6 if material.resource_name.contains("head") else 0.85
			material.emission_enabled = true
			material.emission = Color.BLACK
			material.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
			material.emission_texture = material.albedo_texture
			material.emission_energy_multiplier = _GLOW
			if material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				# Hair and lashes: cut out, not blended, so that they sort and cast shadows properly.
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				material.alpha_scissor_threshold = 0.4
				material.cull_mode = BaseMaterial3D.CULL_DISABLED


# --- the animations ---


static func _build_of(skeleton: Skeleton3D) -> Dictionary:
	var rests := []
	for bone: String in [_ROOT] + BONES.keys():
		rests.append(skeleton.get_bone_global_rest(skeleton.find_bone(bone)).origin.snappedf(0.001))
	var key := rests.hash()
	if not _builds.has(key):
		_builds[key] = _convert(skeleton)
	return _builds[key]


static func _pairs(skeleton: Skeleton3D) -> Dictionary:
	var pairs := BONES.duplicate()
	for side: String in ["L", "R"]:
		for finger in _FINGERS.size():
			for joint in 3:
				var own := "Bip01 %s Finger%d%s" % [side, finger, "" if joint == 0 else str(joint)]
				if skeleton.find_bone(own) >= 0:
					pairs[own] = "DEF-%s.0%d.%s" % [_FINGERS[finger], joint + 1, side]
	return pairs


static func _library_rest(bone: String) -> Quaternion:
	var library := skeleton_of(_library_model())
	return library.get_bone_global_rest(library.find_bone(bone)).basis.get_rotation_quaternion()


static var _model: Node3D


static func _library_model() -> Node3D:
	if _model == null:
		_model = AssetLib.scene(ANIMATIONS).instantiate()
	return _model


# A person's bones at rest, each turned so that it points the way the library's does at rest.
static func _lined_up(skeleton: Skeleton3D, library: Skeleton3D, pairs: Dictionary) -> Dictionary:
	var at := func(of: Skeleton3D, bone: String) -> Vector3: return of.get_bone_global_rest(of.find_bone(bone)).origin
	var turns := {}
	var lined_up := {}
	for bone: String in pairs:
		var turn := Quaternion.IDENTITY
		var side := bone.substr(0, 8)
		var part := bone.substr(8)
		if _LIMBS.has(part):
			var upper: Quaternion = turns.get(skeleton.get_bone_name(skeleton.get_bone_parent(skeleton.find_bone(bone))), turn)
			if part == "UpperArm" or part == "Thigh":
				upper = Quaternion.IDENTITY
			var next := side + String(_LIMBS[part])
			var own_way: Vector3 = upper * (at.call(skeleton, next) - at.call(skeleton, bone)).normalized()
			turn = Quaternion(own_way, (at.call(library, pairs[next]) - at.call(library, pairs[bone])).normalized()) * upper
		elif part == "Hand":
			turn = (
				_palm(at.call(library, pairs[bone]), at.call(library, pairs[side + "Finger2"]),
					at.call(library, pairs[side + "Finger1"]), at.call(library, pairs[side + "Finger4"]))
				* _palm(at.call(skeleton, bone), at.call(skeleton, side + "Finger2"),
					at.call(skeleton, side + "Finger1"), at.call(skeleton, side + "Finger4")).inverse()
			).get_rotation_quaternion()
		elif part.begins_with("Finger"):
			turn = turns[side + "Hand"]
		turns[bone] = turn
		lined_up[bone] = turn * skeleton.get_bone_global_rest(skeleton.find_bone(bone)).basis.get_rotation_quaternion()
	return lined_up


# The way a hand lies: along the middle finger, and across the knuckles.
static func _palm(wrist: Vector3, middle: Vector3, index: Vector3, little: Vector3) -> Basis:
	var along := (middle - wrist).normalized()
	var out := along.cross(little - index).normalized()
	return Basis(along, out, along.cross(out))


static func _convert(skeleton: Skeleton3D) -> Dictionary:
	var library := skeleton_of(_library_model())
	var player: AnimationPlayer = _library_model().find_child("AnimationPlayer", true, false)
	var pairs := _pairs(skeleton)
	var lined_up := _lined_up(skeleton, library, pairs)
	var hips := library.get_bone_global_rest(library.find_bone("DEF-hips")).origin
	var root := skeleton.get_bone_global_rest(skeleton.find_bone(_ROOT))
	var turned := {}
	for bone: String in pairs:
		turned[bone] = library.get_bone_global_rest(library.find_bone(pairs[bone])).basis.get_rotation_quaternion().inverse() * (lined_up[bone] as Quaternion)
	var made := AnimationLibrary.new()
	for wanted: StringName in Humanoid.POSES.values() + Humanoid.ACTS.values():
		if made.has_animation(wanted) or not player.has_animation(wanted):
			continue
		made.add_animation(wanted, _convert_one(player.get_animation(wanted), skeleton, library, pairs, turned, hips, root))
	return {"library": made, "lined_up": lined_up}


static func _convert_one(
	from: Animation, skeleton: Skeleton3D, library: Skeleton3D, pairs: Dictionary, turned: Dictionary, hips: Vector3, root: Transform3D
) -> Animation:
	var turn_tracks := {}
	var move_tracks := {}
	for track in from.get_track_count():
		var bone := library.find_bone(from.track_get_path(track).get_concatenated_subnames())
		if from.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			turn_tracks[bone] = track
		elif from.track_get_type(track) == Animation.TYPE_POSITION_3D:
			move_tracks[bone] = track
	var to := Animation.new()
	to.length = from.length
	to.loop_mode = from.loop_mode
	var path := "Skeleton3D:"
	var root_track := to.add_track(Animation.TYPE_POSITION_3D)
	to.track_set_path(root_track, path + _ROOT)
	var tracks := {}
	for bone: String in pairs:
		tracks[bone] = to.add_track(Animation.TYPE_ROTATION_3D)
		to.track_set_path(tracks[bone], path + bone)
	var root_turn := root.basis.get_rotation_quaternion()
	var steps := maxi(1, ceili(from.length * _SAMPLES_PER_S))
	var poses: Array[Transform3D] = []
	poses.resize(library.get_bone_count())
	for step in steps + 1:
		var time := from.length * step / steps
		# A bone always comes after the one it hangs from.
		for bone in library.get_bone_count():
			var pose := library.get_bone_rest(bone)
			if turn_tracks.has(bone):
				pose.basis = Basis(from.rotation_track_interpolate(turn_tracks[bone], time))
			if move_tracks.has(bone):
				pose.origin = from.position_track_interpolate(move_tracks[bone], time)
			var parent := library.get_bone_parent(bone)
			poses[bone] = pose if parent < 0 else poses[parent] * pose
		var now := {_ROOT: root_turn}
		# Longer legs carry the hips further.
		var moved := poses[library.find_bone("DEF-hips")].origin - hips
		to.position_track_insert_key(root_track, time, root.origin + moved * (root.origin.y / hips.y))
		for bone: String in pairs:
			now[bone] = poses[library.find_bone(pairs[bone])].basis.get_rotation_quaternion() * (turned[bone] as Quaternion)
			var parent := skeleton.get_bone_name(skeleton.get_bone_parent(skeleton.find_bone(bone)))
			to.rotation_track_insert_key(tracks[bone], time, ((now[parent] as Quaternion).inverse() * (now[bone] as Quaternion)).normalized())
	return to
