class_name Workbench
extends RefCounted
## Fits attachments to the player's guns for salvaged parts, and takes them off again. It keeps nothing itself:
## the parts are in the Wallet and the attachments on the Weapon.

const ATTACHMENTS_DIR := "res://data/attachments"


## Every attachment the bench can fit.
static func catalogue() -> Array[AttachmentSpec]:
	var specs: Array[AttachmentSpec] = []
	for spec in Dealer.specs_in(ATTACHMENTS_DIR):
		if spec is AttachmentSpec:
			specs.append(spec)
	return specs


## The attachment with this id, or null when there is none.
static func attachment(id: StringName) -> AttachmentSpec:
	for spec in catalogue():
		if spec.id == id:
			return spec
	return null


## True when the weapon already carries this attachment.
static func has_fitted(weapon: Weapon, spec: AttachmentSpec) -> bool:
	for fitted in weapon.attachments:
		if fitted.id == spec.id:
			return true
	return false


## Fits the attachment for its parts_cost. The rounds in the magazine stay as they are: a bigger magazine is
## filled by the next reload. False, with no parts spent, when the wallet is short of parts or the gun already
## has one: a gun takes one of each attachment.
static func fit(wallet: Wallet, weapon: Weapon, spec: AttachmentSpec) -> bool:
	if weapon == null or spec == null or has_fitted(weapon, spec):
		return false
	if not wallet.spend_parts(spec.parts_cost):
		return false
	weapon.attachments.append(spec)
	return true


## Takes the attachment off. The parts it cost are not given back. False when it was not fitted.
static func remove(weapon: Weapon, spec: AttachmentSpec) -> bool:
	if weapon == null or spec == null:
		return false
	for i in weapon.attachments.size():
		if weapon.attachments[i].id == spec.id:
			weapon.attachments.remove_at(i)
			# Rounds that only fitted the extended magazine go with it.
			weapon.ammo_in_mag = mini(weapon.ammo_in_mag, weapon.effective().mag)
			return true
	return false
