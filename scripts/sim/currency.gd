class_name Currency
extends RefCounted
## Gold-only display and rounding (docs/REDESIGN_ECONOMY_SLOTS.md sections 11,
## 13 and 15). Gold is the only currency; the treasury is the whole-gold
## balance in stock["gold"]. Currency.format takes whole gold. Per-minute
## rates and market prices may be fractional gold, so prices use
## format_price and the treasury keeps a fractional remainder.

## Rounds half up (the documented rule for costs and bonuses).
static func round_half_up(amount: float) -> int:
	if amount < 0.0:
		return -int(floorf(-amount + 0.5))
	return int(floorf(amount + 0.5))


## 0 -> "0g", 5 -> "5g", -25 -> "-25g".
static func format(gold: int) -> String:
	return "%dg" % gold


## Formats a possibly fractional gold amount at whole-gold precision.
static func format_amount(amount: float) -> String:
	return format(round_half_up(amount))


## A market price per unit, e.g. 1.0 -> "1g", 0.45 -> "0.45g", 1.3 -> "1.3g".
static func format_price(amount: float) -> String:
	if absf(amount - roundf(amount)) < 0.0001:
		return format(roundi(amount))
	var text: String = ("%.2f" % absf(amount)).trim_suffix("0").trim_suffix(".")
	return ("-" if amount < 0.0 else "") + text + "g"


## "10 wood" for a resource, "5g" for gold (never "5 gold").
static func amount_text(resource: String, amount: float) -> String:
	if resource == "gold":
		return format(round_half_up(amount))
	return "%d %s" % [round_half_up(amount), resource]


## Net rate per minute with a sign, e.g. "+1g", "-2g". Empty when it rounds to 0.
static func format_rate(gold_per_min: float) -> String:
	var whole: int = round_half_up(absf(gold_per_min))
	if whole == 0:
		return ""
	return ("+" if gold_per_min > 0.0 else "-") + format(whole)
