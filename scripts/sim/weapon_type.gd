class_name WeaponType
extends RefCounted
## Weapon kinds shared by recipes, physical crates, and spendable town stock.

enum Kind { NONE, SWORD, BOW }


static func label(kind: Kind) -> String:
	match kind:
		Kind.SWORD:
			return "sword"
		Kind.BOW:
			return "bow"
	return ""
