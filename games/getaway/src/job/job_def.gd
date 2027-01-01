class_name JobDef
extends Resource
## One job: what it pays and what stands in the way. Each is a .tres file under res://data/jobs.

## The file name without ".tres", and the key used in saves.
@export var id := ""
@export var title := ""
## The district it is in, and the feature of that district (DistrictGen.District.features) it happens at.
@export var district := "harbor"
@export var place := ""
@export var cash_reward := 0
## Reputation for the first success. Each one after pays `rep_decay` of the one before, never less than 1.
@export var rep_reward := 0
@export var rep_decay := 0.5
@export var parts_reward := 0
## A weapon given for the first success only, or &"" for none.
@export var earned_weapon: StringName = &""
## How many ways the place can be laid out.
@export var layouts := 1
## Guards the first time. There is one more after each success, up to `guards_most`.
@export var guard_count := 0
@export var guards_most := 0
## Seconds until a quiet theft is found out and the police are called.
@export var found_out_after_s := 90.0


## The reputation success number `run` pays, counted from 1.
func rep_for(run: int) -> int:
	return maxi(roundi(rep_reward * pow(rep_decay, run - 1)), 1)


func guards_for(successes: int) -> int:
	return mini(guard_count + successes, maxi(guards_most, guard_count))
