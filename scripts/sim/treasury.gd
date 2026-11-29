class_name Treasury
extends RefCounted
## The two-coin treasury (docs/REDESIGN_ECONOMY_SLOTS.md section 11/13).
## 10 silver = 1 gold. `stock["gold"]` holds whole gold coins and
## `stock["silver"]` holds 0..100 silver coins. Silver above 100 auto-converts
## in 10s -> 1g steps, so silver is always 0..100 and gold is unbounded.
##
## Every add / charge goes through this class: add() applies the cap and
## conversion, pay() spends silver first and breaks gold coins as needed.

const DEFAULT_SILVER_CAP := 100


static func silver_per_gold() -> int:
	return Market.silver_per_gold()


static func silver_cap() -> int:
	var cfg: Dictionary = Market.config()
	return maxi(silver_per_gold(), int(cfg.get("silver_cap", DEFAULT_SILVER_CAP)))


static func gold(t: Town) -> int:
	if t == null:
		return 0
	return maxi(0, int(t.stock.get("gold", 0)))


static func silver(t: Town) -> int:
	if t == null:
		return 0
	return clampi(int(t.stock.get("silver", 0)), 0, silver_cap())


## Whole treasury in silver value: gold x 10 + silver.
static func total_silver(t: Town) -> int:
	return gold(t) * silver_per_gold() + silver(t)


## Adds `silver_amount` of silver value and applies the cap/conversion rule:
## while silver > 100: silver -= 10, gold += 1. Large deposits convert at once
## but produce exactly the same final balances as the loop.
static func add(t: Town, silver_amount: int) -> void:
	if t == null:
		return
	var amount: int = int(silver_amount)
	if amount < 0:
		pay(t, -amount)
		return
	var per: int = silver_per_gold()
	var cap: int = silver_cap()
	var g: int = gold(t)
	var s: int = silver(t) + amount
	if s > cap:
		var steps: int = int(ceili(float(s - cap) / float(per)))
		g += steps
		s -= steps * per
	t.stock["gold"] = g
	t.stock["silver"] = clampi(s, 0, cap)


## True when the treasury can cover `silver_amount` of silver value.
static func can_pay(t: Town, silver_amount: int) -> bool:
	return silver_amount <= 0 or total_silver(t) >= silver_amount


## Spends `silver_amount` of silver value. Silver goes first; when it runs
## out whole gold coins are broken (1g -> 10s) and the change stays in silver.
## Returns false and changes nothing when the treasury is short.
static func pay(t: Town, silver_amount: int) -> bool:
	if t == null:
		return false
	var amount: int = int(silver_amount)
	if amount <= 0:
		return true
	var per: int = silver_per_gold()
	var cap: int = silver_cap()
	var g: int = gold(t)
	var s: int = silver(t)
	if s + g * per < amount:
		return false
	if s >= amount:
		s -= amount
	else:
		var need: int = amount - s
		s = 0
		var coins: int = int(ceili(float(need) / float(per)))
		g -= coins
		s += coins * per - need
	t.stock["gold"] = maxi(g, 0)
	t.stock["silver"] = clampi(s, 0, cap)
	return true


## Takes as much of `silver_amount` as the treasury holds (raids never go
## negative). Returns the silver value actually taken.
static func take(t: Town, silver_amount: int) -> int:
	var want: int = maxi(0, int(silver_amount))
	var got: int = mini(want, total_silver(t))
	if got > 0 and pay(t, got):
		return got
	return 0


## Silver value of a cost dictionary. Keys: "gold" = whole gold coins,
## "silver" = silver coins; resource keys are ignored here.
static func cost_silver(cost: Dictionary) -> int:
	var g: float = float(cost.get("gold", 0.0))
	var s: float = float(cost.get("silver", 0.0))
	return maxi(0, Currency.round_half_up(g * float(silver_per_gold()) + s))


## True when the town can pay the currency part of `cost`.
static func can_afford_cost(t: Town, cost: Dictionary) -> bool:
	return can_pay(t, cost_silver(cost))


## Spends the currency part of `cost`; resources are the caller's business.
static func pay_cost(t: Town, cost: Dictionary) -> bool:
	return pay(t, cost_silver(cost))


## "2g 5s" (or "free") for a cost dictionary's currency part.
static func format_cost(cost: Dictionary) -> String:
	var value: int = cost_silver(cost)
	return "free" if value <= 0 else Currency.format(value)


## How much currency is missing, formatted for "Needs Xg Ys"; "" when affordable.
static func short_text(t: Town, cost: Dictionary) -> String:
	var need: int = cost_silver(cost)
	var missing: int = need - total_silver(t)
	return "" if missing <= 0 else "Needs %s" % Currency.format(missing)


## Old saves stored the treasury as one integer-silver `gold` key. Convert it
## to the two balances once. New games already carry `silver`.
static func migrate_stock(stock: Dictionary) -> void:
	if stock.has("silver"):
		return
	var per: int = silver_per_gold()
	var legacy: int = maxi(0, int(stock.get("gold", 0)))
	stock["gold"] = legacy / per
	stock["silver"] = legacy % per
