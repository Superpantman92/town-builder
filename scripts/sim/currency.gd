class_name Currency
extends RefCounted
## Gold / silver display and rounding (docs/REDESIGN_ECONOMY_SLOTS.md
## sections 11 and 13). The treasury is two balances (whole gold coins plus
## 0..100 silver coins) managed by Treasury; 10 silver = 1 gold. Display omits
## a zero remainder ("30g", "5s", "0s") and keeps the sign on debt.

const DEFAULT_SILVER_PER_GOLD := 10


static func silver_per_gold() -> int:
	var market: Variant = Defs.economy.get("market", {})
	if market is Dictionary:
		return maxi(1, int((market as Dictionary).get("silver_per_gold", DEFAULT_SILVER_PER_GOLD)))
	return DEFAULT_SILVER_PER_GOLD


## 25 -> "2g 5s", 300 -> "30g", 5 -> "5s", 0 -> "0s", -25 -> "-2g 5s".
static func format(silver: int) -> String:
	var negative: bool = silver < 0
	var value: int = absi(silver)
	var per_gold: int = silver_per_gold()
	var gold: int = value / per_gold
	var rest: int = value % per_gold
	var out: String = ""
	if gold > 0 and rest > 0:
		out = "%dg %ds" % [gold, rest]
	elif gold > 0:
		out = "%dg" % gold
	else:
		out = "%ds" % rest
	return ("-" if negative else "") + out


## Rounds a silver amount half-up (the documented rule for fees and bonuses).
static func round_half_up(amount: float) -> int:
	if amount < 0.0:
		return -int(floorf(-amount + 0.5))
	return int(floorf(amount + 0.5))


## Formats a possibly fractional silver amount at whole-silver precision.
static func format_amount(amount: float) -> String:
	return format(round_half_up(amount))


## "10 wood" for a resource, "5g" for the treasury (never "5 gold").
static func amount_text(resource: String, amount: float) -> String:
	if resource == "gold":
		return format(round_half_up(amount))
	return "%d %s" % [round_half_up(amount), resource]


## Net rate per minute with a sign, e.g. "+1g", "-10s". Empty when it rounds to 0.
static func format_rate(silver_per_min: float) -> String:
	var whole: int = round_half_up(absf(silver_per_min))
	if whole == 0:
		return ""
	return ("+" if silver_per_min > 0.0 else "-") + format(whole)
