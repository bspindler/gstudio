class_name Health
extends RefCounted
## Hit points behind armour. While there is armour it takes ARMOR_SHARE of every hit and the body takes the
## rest; a hit bigger than the armour left spills what the armour could not take onto the body.
##
## It is plain data, not a node. Whatever has health keeps one and passes hits on to it, and Throwable and
## gunfire look for `damage(amount, source)` and `hp` on the physics body they hit (or the scene that owns
## it), so that node shows both:
##
##     var health := Health.new()
##     var hp: float:
##         get: return health.hp
##     func damage(amount: float, source: Variant = null) -> void:
##         health.damage(amount, source)
##
## Nothing is freed here. What going down means is up to whoever listens for `down`.

## Emitted once, when hp reaches zero. `source` is whatever was passed to the damage() that did it.
signal down(source: Variant)
## Emitted after any change to hp or armor made through damage() or restore().
signal changed

## The share of a hit that armour takes while it lasts.
const ARMOR_SHARE := 0.6

var max_hp := 100.0
var hp := 100.0
var armor := 0.0


## Takes a hit of `amount`. `source` is who or what did it, for whoever listens to `down`. Someone already
## down takes no more, and an amount that is not above zero does nothing.
func damage(amount: float, source: Variant = null) -> void:
	if is_down() or is_nan(amount) or amount <= 0.0:
		return
	var absorbed := minf(amount * ARMOR_SHARE, maxf(armor, 0.0))
	armor = maxf(armor, 0.0) - absorbed
	hp = maxf(hp - (amount - absorbed), 0.0)
	changed.emit()
	if hp <= 0.0:
		down.emit(source)


func is_down() -> bool:
	return hp <= 0.0


## Back to full hit points. Armour is left as it is: what was shot away has to be bought again.
func restore() -> void:
	hp = max_hp
	changed.emit()
