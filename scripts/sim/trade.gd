class_name Trade
extends RefCounted
## Market trade (GDD section 7): fixed swaps and direct offers between towns.
## The fixed Quick Swap is 3:1 (2:1 at Market L3); the trade board is the
## primary player-facing system (see TradeBoard).


## How many of `give` you hand over per 1 received at a Market swap.
static func swap_ratio(t: Town) -> float:
	var base: float = float(Defs.trade("swap_ratio"))
	if t.level("market") >= int(Defs.trade("swap_ratio_top_level")):
		base = float(Defs.trade("swap_ratio_top"))
	# Issue #209: Market Charter lowers the ratio (never below 1:1).
	return maxf(1.0, base + t.life_swap)


static func merchants(t: Town) -> int:
	return t.level("market") * int(Defs.trade("merchants_per_level"))


static func capacity(t: Town) -> float:
	return merchants(t) * float(Defs.trade("merchant_carry"))


## "" when the fixed Market swap can happen, else a short UI reason.
static func swap_block_reason(t: Town, give: String, want: String, amount: float) -> String:
	if t == null:
		return "No town"
	if t.level("market") < 1:
		return "Build a Market"
	if give == want or not Defs.resources.has(give) or not Defs.resources.has(want):
		return "Pick two different resources"
	if amount <= 0.0:
		return "Choose an amount"
	if _amount(t, give) < amount:
		return "Not enough %s" % ("money" if give == "gold" else give.capitalize())
	var gain: float = amount / swap_ratio(t)
	if want != "gold":
		var cap: float = Economy.cap(t, want)
		if not is_inf(cap) and float(t.stock[want]) + gain > cap:
			return "Storage full for %s" % want.capitalize()
	return ""


## Fixed swap at your own Market: pay `amount` of `give`, get amount / ratio of `want`.
## Rejects the whole swap when the received goods would overflow the store.
static func swap(t: Town, give: String, want: String, amount: float) -> bool:
	if swap_block_reason(t, give, want, amount) != "":
		return false
	var gain: float = amount / swap_ratio(t)
	if give == "gold":
		if not Treasury.pay(t, ceili(amount)):
			return false
	else:
		t.stock[give] = float(t.stock[give]) - amount
	if want == "gold":
		Treasury.add(t, maxi(0, int(floorf(gain + 0.000001))))
	else:
		t.stock[want] = float(t.stock[want]) + gain
	return true


## Biggest shortage of `t`: resource with the lowest net rate (grain first
## if it's negative). Returns "" when nothing is short.
static func deficit(t: Town) -> String:
	var net: Dictionary = Economy.net_rates(t)
	if float(net["grain"]) < 0.0:
		return "grain"
	var worst: String = ""
	var worst_stock: float = INF
	for r: String in Economy.PRODUCED:
		var share: float = float(t.stock[r]) / maxf(Economy.cap(t, r), 1.0)
		if share < worst_stock:
			worst_stock = share
			worst = r
	# All stores full / no meaningful shortage: nothing to fix or trade for.
	return "" if worst == "" or worst_stock >= 0.999 else worst


## Would AI town `t` accept giving `want_amt` of `want` for `give_amt` of `give`?
## It must want what it gets (its deficit or low stock), have what it gives,
## the offer must be fair (value of give >= 0.8 x want) and relations not hostile.
static func ai_accepts(t: Town, give: String, give_amt: float, want: String, want_amt: float, relation: int) -> bool:
	if relation < 0 or give == want or give_amt <= 0.0 or want_amt <= 0.0:
		return false
	if _amount(t, want) < want_amt + float(Defs.trade("ai_accept_spare_stock")):
		return false
	var fair: bool = _value(give, give_amt) >= 0.8 * _value(want, want_amt)
	var needed: bool = deficit(t) == give or _amount(t, give) < _amount(t, want)
	return fair and needed


## Moves resources both ways between two towns (instant delivery). Rejects the
## whole trade when either side's store would overflow, so nothing is clamped
## away after payment.
static func execute(a: Town, give: String, give_amt: float, b: Town, want: String, want_amt: float) -> bool:
	if give == want or give_amt <= 0.0 or want_amt <= 0.0:
		return false
	if _amount(a, give) < give_amt or _amount(b, want) < want_amt:
		return false
	if give != "gold":
		var b_cap: float = Economy.cap(b, give)
		if not is_inf(b_cap) and float(b.stock[give]) + give_amt > b_cap:
			return false
	if want != "gold":
		var a_cap: float = Economy.cap(a, want)
		if not is_inf(a_cap) and float(a.stock[want]) + want_amt > a_cap:
			return false
	if give == "gold":
		if not Treasury.pay(a, Currency.round_half_up(give_amt)):
			return false
		Treasury.add(b, Currency.round_half_up(give_amt))
	else:
		a.stock[give] = float(a.stock[give]) - give_amt
		b.stock[give] = float(b.stock[give]) + give_amt
	if want == "gold":
		if not Treasury.pay(b, Currency.round_half_up(want_amt)):
			return false
		Treasury.add(a, Currency.round_half_up(want_amt))
	else:
		b.stock[want] = float(b.stock[want]) - want_amt
		a.stock[want] = float(a.stock[want]) + want_amt
	return true


## Gold value of a side at the current order-book rate (gold is 1g/unit).
static func _value(resource: String, amount: float) -> float:
	if resource == "gold":
		return amount
	return Game.order_book.value(resource, amount)


## Gold-aware stock helper: "gold" is whole gold, resources are units.
static func _amount(t: Town, resource: String) -> float:
	if resource == "gold":
		return float(Treasury.gold(t))
	return float(t.stock.get(resource, 0.0))
