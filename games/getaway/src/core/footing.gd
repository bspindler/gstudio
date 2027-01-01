class_name Footing
extends RefCounted
## Gets someone on foot up a kerb. A body with a round bottom meets the edge of even a low step too steeply for
## the engine to call it floor, so move_and_slide() alone stops there as if at a wall.

## The highest step anyone walks up without a jump: a kerb is half of this.
const MAX_STEP_M := 0.3
## How far past the body's own place it must be able to stand for the step to count.
const REACH_M := 0.36
const _LEAST_M := 0.01


## Call just before move_and_slide(). Where the way `body` is going is blocked by something low with level
## ground on top, lifts the body onto that height.
static func step_up(body: CharacterBody3D) -> void:
	var way := Vector3(body.velocity.x, 0.0, body.velocity.z)
	if way.length() < 0.1 or body.velocity.y > 0.0:
		return
	var at := body.global_transform
	var ahead := way.normalized() * REACH_M
	if not body.test_move(at, ahead):
		return
	# In the air, there is nothing to step from.
	if not body.is_on_floor() and not body.test_move(at, Vector3.DOWN * MAX_STEP_M):
		return
	var lift := Vector3.UP * MAX_STEP_M
	if body.test_move(at, lift) or body.test_move(at.translated(lift), ahead):
		return
	var landing := KinematicCollision3D.new()
	if not body.test_move(at.translated(lift + ahead), -lift, landing):
		return
	var rise := MAX_STEP_M + landing.get_travel().y
	if rise < _LEAST_M or landing.get_normal().angle_to(Vector3.UP) > body.floor_max_angle:
		return
	body.global_position.y += rise
	body.velocity.y = 0.0
