class_name BattleResult
extends RefCounted
## Outcome of one battle. The phase 3 battle scene fills the same fields.

var attacker_won: bool = false
## Unit id -> count lost / left.
var attacker_losses: Dictionary = {}
var attacker_survivors: Dictionary = {}
var defender_losses: Dictionary = {}
var defender_survivors: Dictionary = {}
var attacker_power: float = 0.0
var defender_power: float = 0.0
## Short human readable reason ("Wall L3 needs a Siege Engine", ...).
var note: String = ""
