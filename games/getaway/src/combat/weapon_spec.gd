class_name WeaponSpec
extends Resource
## The numbers that make one gun. Each gun is a .tres file under res://data/weapons, so adding a gun is a data
## change. A spec is shared and never changed in play: Weapon holds the state of one gun in someone's hands.

## The file name without ".tres", and the key used in saves.
@export var id: StringName = &""
@export var display_name := ""

## Damage of one projectile at the muzzle. A shotgun deals this per pellet.
@export var damage := 0.0
## Rounds per minute with the trigger held.
@export var rpm := 0.0
## Rounds in a full magazine.
@export var mag := 0
## Game seconds a reload takes.
@export var reload_s := 0.0

## Half-angle of the cone the shots land in, in degrees.
@export var spread_deg := 0.0
## The aim kick after each shot of a burst, in degrees: x is to the right, y is up. Shot n uses entry n, and
## shots past the end reuse the last entry.
@export var recoil_pattern := PackedVector2Array()

## How well a round keeps its damage through cover, from 0 (loses the material's full share) to 1 (loses nothing).
## See Ballistics.penetrate.
@export_range(0.0, 1.0) var penetration := 0.0
## How far away a shot is heard, in metres.
@export var noise_m := 0.0
## Projectiles per shot: 1, or 8 for the shotgun.
@export var pellets := 1

## Dealer price in cash.
@export var price := 0
## Reputation needed before the dealer offers it.
@export var rep_required := 0
## False for a weapon that is only ever earned as a job reward.
@export var buyable := true
