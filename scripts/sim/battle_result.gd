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
## Phase 3 battle details (BattleSim.Context, seconds, structure damage).
var context: int = 0
var duration: float = 0.0
var wall_damage: float = 0.0
var gate_damage: float = 0.0
var gate_breached: bool = false
## Kill log entries: {"time", "killer", "killer_team", "victim", "victim_team", "friendly"}.
var kills: Array[Dictionary] = []


func winner_name() -> String:
	return "Attacker" if attacker_won else "Defender"
