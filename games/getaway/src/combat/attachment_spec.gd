class_name AttachmentSpec
extends Resource
## A part the workbench fits to a gun. Each is a .tres file under res://data/attachments.

## The file name without ".tres", and the key used in saves.
@export var id: StringName = &""
@export var display_name := ""

## What it changes: a Weapon.effective() stat name -> the number that stat is multiplied by.
## The suppressor is {"noise_m": 0.35, "damage": 0.95}. Whole-number stats are rounded after multiplying, so
## {"mag": 1.5} is "half as many rounds again, rounded". A name that isn't a stat is ignored.
@export var mods := {}

## Salvaged parts the workbench spends to fit it.
@export var parts_cost := 0
