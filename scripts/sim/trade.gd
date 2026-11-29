class_name Trade
extends RefCounted
## Market trade (GDD section 7): fixed swaps and offers between towns.


## How many of `give` you hand over per 1 received at a Market swap.
static func swap_ratio(t: Town) -> float:
	if t.level("market") >= 5:
		return float(Defs.trade("swap_ratio_l5"))
	return float(Defs.trade("swap_ratio"))


static func merchants(t: Town) -> int:
	return t.level("market") * int(Defs.trade("merchants_per_level"))


static func capacity(t: Town) -> float:
	return merchants(t) * float(Defs.trade("merchant_carry"))


## Fixed swap at your own Market: pay `amount` of `give`, get amount / ratio of `want`.
static func swap(t: Town, give: String, want: String, amount: float) -> bool:
	if t.level("market") < 1 or give == want or amount <= 0.0 or float(t.stock.get(give, 0.0)) < amount:
		return false
	t.stock[give] = float(t.stock[give]) - amount
	t.stock[want] = minf(float(t.stock[want]) + amount / swap_ratio(t), Economy.cap(t, want))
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
	return worst


## Would AI town `t` accept giving `want_amt` of `want` for `give_amt` of `give`?
## It must want what it gets (its deficit or low stock), have what it gives,
## the offer must be fair (value of give >= 0.8 x want) and relations not hostile.
static func ai_accepts(t: Town, give: String, give_amt: float, want: String, want_amt: float, relation: int) -> bool:
	if relation < 0 or give == want:
		return false
	if float(t.stock.get(want, 0.0)) < want_amt + 50.0:
		return false
	var base: Dictionary = Exchange.base_prices()
	var fair: bool = give_amt * float(base[give]) >= 0.8 * want_amt * float(base[want])
	var needed: bool = deficit(t) == give or float(t.stock[give]) < float(t.stock[want])
	return fair and needed


## Moves resources both ways between two towns (instant delivery).
static func execute(a: Town, give: String, give_amt: float, b: Town, want: String, want_amt: float) -> bool:
	if float(a.stock.get(give, 0.0)) < give_amt or float(b.stock.get(want, 0.0)) < want_amt:
		return false
	a.stock[give] = float(a.stock[give]) - give_amt
	b.stock[give] = minf(float(b.stock[give]) + give_amt, Economy.cap(b, give))
	b.stock[want] = float(b.stock[want]) - want_amt
	a.stock[want] = minf(float(a.stock[want]) + want_amt, Economy.cap(a, want))
	return true
