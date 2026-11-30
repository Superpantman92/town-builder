class_name Treasury
extends RefCounted
## The gold-only treasury (docs/REDESIGN_ECONOMY_SLOTS.md sections 11, 13 and
## 15). `stock["gold"]` is whole gold and unbounded. Every add / charge goes
## through this class; there is no second coin, no cap and no conversion.
##
## Instant payments are whole gold. Costs are rounded half up (minimum 1g when
## non-zero) by the data; income and sell proceeds are rounded down by their
## callers.

static func gold(t: Town) -> int:
	if t == null:
		return 0
	return maxi(0, int(t.stock.get("gold", 0)))


## Adds whole gold. Negative amounts are charges.
static func add(t: Town, amount: int) -> void:
	if t == null:
		return
	var value: int = int(amount)
	if value < 0:
		pay(t, -value)
		return
	t.stock["gold"] = gold(t) + value


## True when the treasury can cover `amount` whole gold.
static func can_pay(t: Town, amount: int) -> bool:
	return amount <= 0 or gold(t) >= amount


## Spends whole gold. Returns false and changes nothing when short.
static func pay(t: Town, amount: int) -> bool:
	if t == null:
		return false
	var value: int = int(amount)
	if value <= 0:
		return true
	var have: int = gold(t)
	if have < value:
		return false
	t.stock["gold"] = have - value
	return true


## Takes as much of `amount` as the treasury holds (raids never go negative).
static func take(t: Town, amount: int) -> int:
	var want: int = maxi(0, int(amount))
	var got: int = mini(want, gold(t))
	if got > 0 and pay(t, got):
		return got
	return 0


## Whole gold value of a cost dictionary. Keys: "gold" is whole gold;
## resource keys are ignored here. Repeated copper-style fractions round half
## up so a 0.5g cost becomes 1g.
static func cost_gold(cost: Dictionary) -> int:
	var raw: float = float(cost.get("gold", 0.0))
	if raw <= 0.0:
		return 0
	return maxi(1, Currency.round_half_up(raw))


## True when the town can pay the currency part of `cost`.
static func can_afford_cost(t: Town, cost: Dictionary) -> bool:
	return can_pay(t, cost_gold(cost))


## Spends the currency part of `cost`; resources are the caller's business.
static func pay_cost(t: Town, cost: Dictionary) -> bool:
	return pay(t, cost_gold(cost))


## "5g" (or "free") for a cost dictionary's gold part.
static func format_cost(cost: Dictionary) -> String:
	var value: int = cost_gold(cost)
	return "free" if value <= 0 else Currency.format(value)


## How much gold is missing, formatted for "Needs Ng"; "" when affordable.
static func short_text(t: Town, cost: Dictionary) -> String:
	var need: int = cost_gold(cost)
	var missing: int = need - gold(t)
	return "" if missing <= 0 else "Needs %s" % Currency.format(missing)
