class_name TradeBoard
extends RefCounted
## The player / AI trade board (GDD section 7, docs section 15). Pure rules:
## lot maths, trader-level steps and limits, escrow, storage caps, multi-accept
## offers and AI offers. `Game.trade_offers` owns the live offers; this class
## never keeps state.

const RESOURCES: Array[String] = ["wood", "stone", "iron", "grain", "gold"]
## Market v3 offers are resource-for-resource only; gold is never a side.
const TRADE_RESOURCES: Array[String] = ["wood", "stone", "iron", "grain"]


# --- Data -------------------------------------------------------------------

static func config() -> Dictionary:
	# AI board behaviour lives in data/ai.json; the Market-tier limits live in
	# data/economy.json -> market.trader (one source for all three tiers).
	var out: Dictionary = (Defs.trade("board") as Dictionary).duplicate(true)
	out.merge(Market.trader_config(), true)
	return out


static func trader_level(t: Town) -> int:
	if t == null:
		return 0
	return t.level("market")


## Legacy lot size = base + per-level x trader level (L1 => 1, L2 => 2, L3 => 3).
static func lot_size(level: int) -> int:
	var cfg: Dictionary = config()
	var lv: int = clampi(level, 1, 3)
	return maxi(1, int(cfg.get("lot_size_base", 0)) + int(cfg.get("lot_size_per_level", 1)) * lv)


## Max give-side units per offer: 25 / 250 / 1000.
static func max_offer(level: int) -> int:
	if level < 1:
		return 0
	var arr: Array = config().get("max_offer_by_level", [25, 250, 1000])
	return int(arr[clampi(level, 1, arr.size()) - 1])


## Open offers one owner may keep: 2 base + 1 per Market level => 3 / 4 / 5.
static func max_offers_per_owner(level: int) -> int:
	if level < 1:
		return 0
	var arr: Array = config().get("max_offers_per_owner_by_level", [3, 4, 5])
	return int(arr[clampi(level, 1, arr.size()) - 1])


## Maximum live offers on the whole board (data/ai.json trade.board.board_cap).
static func board_cap() -> int:
	var cfg: Dictionary = config()
	return maxi(1, int(cfg.get("board_cap", 30)))


## Market v3 offers never expire: player and AI offers have no lifetime, and
## the discounted Bank offer is gone (section 16 D/F).
static func expiry_seconds(_level: int = 1) -> float:
	return 0.0


static func is_expired(offer: Dictionary, _now: float) -> bool:
	return offer.is_empty()


## -1: every live offer stays up until it is taken or withdrawn.
static func expiry_left(offer: Dictionary, _now: float) -> float:
	return -1.0 if not offer.is_empty() else 0.0


## True when a new lot is a better deal for the taker than `old`.
static func better_for_taker(new_give: int, new_want: int, old: Dictionary) -> bool:
	var old_give: int = int(old.get("give_per_lot", 0))
	var old_want: int = int(old.get("want_per_lot", 0))
	if old_give <= 0 or old_want <= 0 or new_give <= 0 or new_want <= 0:
		return false
	return new_give * old_want > old_give * new_want


static func is_worse_offer_for_pair(offer: Dictionary, give: String, want: String,
		new_give: int, new_want: int) -> bool:
	return String(offer.get("give", "")) == give and String(offer.get("want", "")) == want \
		and better_for_taker(new_give, new_want, offer)


## Amount steps unlocked at this trader level, e.g. L1 [1, 5], L2 [1, 5, 10].
static func steps(level: int) -> Array[int]:
	var out: Array[int] = []
	if level < 1:
		return out
	var all_steps: Array = config().get("steps_by_level", [[1, 5]])
	var row: Array = all_steps[clampi(level, 1, all_steps.size()) - 1]
	for v: Variant in row:
		out.append(int(v))
	return out


static func all_steps() -> Array[int]:
	var out: Array[int] = []
	for row: Array in (config().get("steps_by_level", []) as Array):
		for v: Variant in row:
			if not out.has(int(v)):
				out.append(int(v))
	out.sort()
	return out


static func ratios() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for pair: Array in config().get("ratios", [[1, 1]]):
		out.append(Vector2i(int(pair[0]), int(pair[1])))
	return out


static func ratio_text(ratio: Vector2i) -> String:
	return "%d:%d" % [ratio.x, ratio.y]


static func find_ratio(g: int, w: int) -> Vector2i:
	for ratio: Vector2i in ratios():
		if ratio.x == g and ratio.y == w:
			return ratio
	return Vector2i(1, 1)


# --- Accepts (v3) -----------------------------------------------------------

## The accepted side(s) of an offer, normalised to [{res, per_lot}]. Old
## single-accept offers without the array read as one gold/resource accept.
static func accepts_of(offer: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var raw: Variant = offer.get("accepts", [])
	if raw is Array:
		for entry: Variant in (raw as Array):
			if entry is Dictionary:
				var res: String = String((entry as Dictionary).get("res", ""))
				var per: int = int((entry as Dictionary).get("per_lot", 0))
				if RESOURCES.has(res) and per > 0:
					out.append({"res": res, "per_lot": per})
	if out.is_empty() and offer.has("want"):
		var want: String = String(offer.get("want", ""))
		var per_lot: int = int(offer.get("want_per_lot", 0))
		if RESOURCES.has(want) and per_lot > 0:
			out.append({"res": want, "per_lot": per_lot})
	return out


static func accepted_resources(offer: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for a: Dictionary in accepts_of(offer):
		var r: String = String(a["res"])
		if not out.has(r):
			out.append(r)
	return out


static func accept_for(offer: Dictionary, resource: String) -> Dictionary:
	for a: Dictionary in accepts_of(offer):
		if String(a["res"]) == resource:
			return a
	return {}


static func offer_wants(offer: Dictionary, resource: String) -> bool:
	return not accept_for(offer, resource).is_empty()


## Value of one side in gold at the current order-book rate. Gold is 1g per
## unit; resources use units / market ratio (the give side's value).
static func side_value(resource: String, amount: float, p_book: OrderBook = null) -> float:
	if resource == "gold":
		return maxf(0.0, amount)
	var book: OrderBook = p_book if p_book != null else Game.order_book
	return book.value(resource, amount)


# --- Lot terms (legacy single accept) ---------------------------------------

## The legacy lot for a ratio: both sides are multiplied by the trader's lot
## size so the ratio stays exact and every lot is a whole number.
static func terms_for_ratio(level: int, ratio: Vector2i, give_amount: float) -> Dictionary:
	var ls: int = lot_size(level)
	var rg: int = maxi(1, ratio.x)
	var rw: int = maxi(1, ratio.y)
	var give_per_lot: int = rg * ls
	var want_per_lot: int = rw * ls
	var cap: int = max_offer(level)
	var lots: int = int(floor(minf(give_amount, float(cap)) / float(give_per_lot)))
	if lots < 1:
		return {
			"ok": false,
			"reason": "At least %d %s (one lot)" % [give_per_lot, "unit"],
			"lot_size": ls,
			"give_per_lot": give_per_lot,
			"want_per_lot": want_per_lot,
			"lots": 0,
			"give_amount": 0,
			"want_amount": 0,
			"ratio_g": rg,
			"ratio_w": rw,
		}
	return {
		"ok": true,
		"lot_size": ls,
		"give_per_lot": give_per_lot,
		"want_per_lot": want_per_lot,
		"lots": lots,
		"give_amount": lots * give_per_lot,
		"want_amount": lots * want_per_lot,
		"ratio_g": rg,
		"ratio_w": rw,
	}


## Whole multi-accept terms: one give unit per lot, one or more accepted
## sides each with units wanted per lot. Used by the v3 place-trade panel.
static func terms_for_multi(level: int, give_amount: float, accepts: Array) -> Dictionary:
	var cap: int = max_offer(level)
	var amount: int = int(floor(minf(give_amount, float(cap))))
	if level < 1 or amount < 1:
		return {}
	var rows: Array[Dictionary] = []
	for raw: Variant in accepts:
		if raw is Dictionary:
			var res: String = String((raw as Dictionary).get("res", ""))
			var per: int = int((raw as Dictionary).get("per_lot", 0))
			if TRADE_RESOURCES.has(res) and per > 0:
				rows.append({"res": res, "per_lot": per})
	if rows.is_empty():
		return {}
	return {
		"ok": true,
		"lot_size": 1,
		"give_per_lot": 1,
		"lots": amount,
		"give_amount": amount,
		"accepts": rows,
		"want": String(rows[0]["res"]),
		"want_per_lot": int(rows[0]["per_lot"]),
		"ratio_g": 1,
		"ratio_w": int(rows[0]["per_lot"]),
	}


## Derives the simplest whole ratio from two amounts (old API / tests).
static func terms_for_amounts(level: int, give_amount: float, want_amount: float) -> Dictionary:
	if give_amount <= 0.0 or want_amount <= 0.0:
		return {}
	var gi: int = maxi(1, int(roundf(give_amount)))
	var wi: int = maxi(1, int(roundf(want_amount)))
	var d: int = _gcd(gi, wi)
	return terms_for_ratio(level, Vector2i(gi / d, wi / d), float(gi))


static func _gcd(a: int, b: int) -> int:
	var x: int = absi(a)
	var y: int = absi(b)
	while y != 0:
		var t: int = y
		y = x % y
		x = t
	return maxi(1, x)


# --- Caps and taking --------------------------------------------------------

## Gold value of the commodity side of one lot. If give is gold, the goods are
## on the first accept side; a gold-for-gold lot has no bonus.
static func market_value(offer: Dictionary, p_book: OrderBook = null) -> float:
	var give: String = String(offer.get("give", ""))
	if give != "gold":
		return side_value(give, float(offer.get("give_per_lot", 0)), p_book)
	var rows: Array[Dictionary] = accepts_of(offer)
	if rows.is_empty():
		return 0.0
	var first: Dictionary = rows[0]
	if String(first["res"]) == "gold":
		return 0.0
	return side_value(String(first["res"]), float(first["per_lot"]), p_book)


## The neutral Lumbria Merchants' Guild: not a town, no Market, infinite stock.
static func is_guild(offer: Dictionary) -> bool:
	return String(offer.get("owner", "")) == "guild" or bool(offer.get("guild", false))


## The Bank's occasional discounted offer: neutral, capped per town.
static func is_bank(offer: Dictionary) -> bool:
	return String(offer.get("owner", "")) == "bank" or bool(offer.get("bank", false))


## Whole-gold bonus on one side's traded value. Round half up; a value of at
## least 5g always pays at least 1g (section 16 F).
static func bonus_for_value(value: float, share: float) -> int:
	if value <= 0.0 or share <= 0.0:
		return 0
	var bonus: int = Currency.round_half_up(value * share)
	if bonus <= 0 and value >= Market.min_bonus_value():
		bonus = 1
	return maxi(0, bonus)


## Seller bonus: 10/12/15% of the give side by the seller's Market level.
static func seller_bonus_for_value(value: float, seller_level: int) -> int:
	return bonus_for_value(value, Market.seller_bonus_share(seller_level))


## Taker bonus: 5/6/8% of the give side by the taker's Market level.
static func taker_bonus_for_value(value: float, taker_level: int) -> int:
	return bonus_for_value(value, Market.taker_bonus_share(taker_level))


## Seller bonus for one lot (kept for UI previews and old callers).
static func bonus_gold(offer: Dictionary, seller_level: int = 1, p_book: OrderBook = null) -> int:
	return seller_bonus_for_value(market_value(offer, p_book), seller_level)


## Taker bonus for one lot (kept for UI previews and old callers).
static func taker_bonus_gold(offer: Dictionary, taker_level: int = 1, p_book: OrderBook = null) -> int:
	return taker_bonus_for_value(market_value(offer, p_book), taker_level)


## Free room in a town's store for `resource` (INF for gold).
static func room(t: Town, resource: String) -> float:
	if t == null or not Defs.resources.has(resource):
		return 0.0
	if resource == "gold":
		return INF
	var cap: float = Economy.cap(t, resource)
	if is_inf(cap):
		return INF
	return maxf(0.0, cap - float(t.stock.get(resource, 0.0)))


## The first accepted side `buyer` can pay/fit, or {} when none works.
static func affordable_accept(offer: Dictionary, buyer: Town, seller: Town) -> Dictionary:
	for a: Dictionary in accepts_of(offer):
		var res: String = String(a["res"])
		var per: int = int(a["per_lot"])
		if res == "gold":
			if Treasury.can_pay(buyer, per):
				return a
		elif float(buyer.stock.get(res, 0.0)) >= float(per):
			if seller == null or room(seller, res) >= float(per):
				return a
	return {}


## "" when `buyer` can take one lot from `offer` held by `seller` (null for a
## guild/bank offer). There is no taker fee: the buyer only pays the accept.
static func buy_block_reason(offer: Dictionary, buyer: Town, seller: Town) -> String:
	if offer.is_empty() or int(offer.get("lots_left", 0)) <= 0:
		return "Sold out"
	if buyer == null:
		return "No town"
	if buyer.level("market") < 1:
		return "Build a Market"
	if String(offer.get("give", "")) == "gold":
		return "Resource-for-resource only"
	for a: Dictionary in accepts_of(offer):
		if String(a["res"]) == "gold":
			return "Resource-for-resource only"
	if seller != null and buyer.owner == seller.owner:
		return "That is your own offer"
	var give: String = String(offer["give"])
	if room(buyer, give) < float(offer["give_per_lot"]):
		return "Storage full for %s" % give.capitalize()
	var accepts: Array[Dictionary] = accepts_of(offer)
	if accepts.is_empty():
		return "No accepted resource"
	if affordable_accept(offer, buyer, seller).is_empty():
		# Name the first accept for the legacy single-accept wording.
		var first: Dictionary = accepts[0]
		var res: String = String(first["res"])
		var per: int = int(first["per_lot"])
		if res == "gold":
			return "Not enough money (need %s)" % Currency.format(per)
		if float(buyer.stock.get(res, 0.0)) < float(per):
			return "Not enough %s (need %d)" % [res.capitalize(), per]
		return "Seller storage full for %s" % res.capitalize()
	return ""


## Mutates a checked offer and both towns. Returns what moved, plus the seller
## and taker bonuses in whole gold and whether either was capped. The give side
## is already in escrow, so it is credited to the buyer but not deducted from
## the seller. Guild/Bank offers have no seller and never run out.
static func apply_lot(offer: Dictionary, buyer: Town, seller: Town, now: float = -1.0) -> Dictionary:
	var at: float = Game.clock if now < 0.0 else now
	var give: String = String(offer["give"])
	var give_per_lot: int = int(offer["give_per_lot"])
	var accept: Dictionary = affordable_accept(offer, buyer, seller)
	if accept.is_empty():
		return {}
	var want: String = String(accept["res"])
	var want_per_lot: int = int(accept["per_lot"])
	if want == "gold":
		if not Treasury.pay(buyer, want_per_lot):
			return {}
		if seller != null:
			Treasury.add(seller, want_per_lot)
	else:
		buyer.stock[want] = float(buyer.stock[want]) - float(want_per_lot)
		if seller != null:
			seller.stock[want] = float(seller.stock[want]) + float(want_per_lot)
	if give == "gold":
		Treasury.add(buyer, give_per_lot)
	else:
		buyer.stock[give] = float(buyer.stock[give]) + float(give_per_lot)
	# Seller and taker bonuses both use the give side's value at the current
	# market rate. Each town's own rolling 60s cap applies (section 16 F).
	var trade_value: float = market_value(offer)
	var raw_seller: int = seller_bonus_for_value(trade_value, seller.level("market")) if seller != null else 0
	var raw_taker: int = taker_bonus_for_value(trade_value, buyer.level("market"))
	var seller_paid: Dictionary = seller.credit_trade_bonus(raw_seller, at) if seller != null else {"gold": 0, "capped": false}
	var taker_paid: Dictionary = buyer.credit_trade_bonus(raw_taker, at)
	if not bool(offer.get("infinite", false)):
		offer["give_amount"] = maxf(0.0, float(offer.get("give_amount", 0.0)) - float(give_per_lot))
		offer["lots_left"] = maxi(0, int(floor(float(offer["give_amount"]) / float(give_per_lot) + 0.000001)))
	return {
		"give": give,
		"give_amount": give_per_lot,
		"want": want,
		"want_amount": want_per_lot,
		"lots_left": int(offer["lots_left"]),
		"value": market_value(offer),
		"bonus": int(seller_paid.get("gold", 0)),
		"taker_bonus": int(taker_paid.get("gold", 0)),
		"seller_capped": bool(seller_paid.get("capped", false)),
		"taker_capped": bool(taker_paid.get("capped", false)),
		"raw_seller_bonus": raw_seller,
		"raw_taker_bonus": raw_taker,
	}


## Refunds the unsold give side of a cancelled / withdrawn offer. Credits what
## fits now and parks the overflow in the town's pending_refunds, which
## Economy.tick drains as room appears. No goods are ever clamped away.
static func refund_remaining(offer: Dictionary, seller: Town) -> float:
	var refund: float = float(offer.get("give_amount", 0.0))
	if refund <= 0.0:
		refund = float(offer.get("give_per_lot", 0)) * int(offer.get("lots_left", 0))
	if seller == null or refund <= 0.0:
		return refund
	var give: String = String(offer["give"])
	if give == "gold":
		Treasury.add(seller, Currency.round_half_up(refund))
		return refund
	var max_v: float = Economy.cap(seller, give)
	var room: float = INF if is_inf(max_v) else maxf(0.0, max_v - float(seller.stock.get(give, 0.0)))
	var credit: float = minf(refund, room)
	if credit > 0.0:
		seller.stock[give] = float(seller.stock.get(give, 0.0)) + credit
	var leftover: float = refund - credit
	if leftover > 0.000001:
		seller.pending_refunds[give] = float(seller.pending_refunds.get(give, 0.0)) + leftover
	return refund


# --- AI ---------------------------------------------------------------------

## A sensible resource-for-resource AI offer: give a surplus, ask for its
## biggest deficit, at a ratio close to the current order-book values.
static func ai_offer(t: Town) -> Dictionary:
	if t == null or trader_level(t) < 1:
		return {}
	var want: String = Trade.deficit(t)
	if want == "":
		return {}
	var give: String = _sale_surplus(t, want)
	if give == "":
		return {}
	var ratio: Vector2i = _fairest_ratio(give, want)
	if ratio == Vector2i.ZERO:
		return {}
	var level: int = trader_level(t)
	var ls: int = lot_size(level)
	var give_per_lot: int = ratio.x * ls
	var reserve: float = float(config().get("ai_min_stock", 10))
	if give == "grain":
		reserve = _grain_sell_reserve(t)
	var spendable: float = float(t.stock.get(give, 0.0)) - reserve
	if spendable < float(give_per_lot):
		return {}
	var share: float = float(config().get("ai_stock_share", 0.25))
	var target: float = minf(float(max_offer(level)), floorf(spendable * share / float(give_per_lot)) * float(give_per_lot))
	if target < float(give_per_lot):
		target = float(give_per_lot)
	var terms: Dictionary = terms_for_ratio(level, ratio, target)
	if terms.is_empty() or not bool(terms.get("ok", false)):
		return {}
	terms["give"] = give
	terms["want"] = want
	return terms


## Grain kept for the army before an AI offers any.
static func _grain_sell_reserve(t: Town) -> float:
	var minutes: float = float((Defs.ai.get("economy", {}) as Dictionary).get("grain_sell_reserve_minutes", 2.0))
	return maxf(float(config().get("ai_min_stock", 10)), ceilf(Economy.upkeep(t) * maxf(minutes, 0.0)))


static func _can_sell_grain(t: Town) -> bool:
	var lot: float = float(lot_size(trader_level(t)))
	return float(t.stock.get("grain", 0.0)) - _grain_sell_reserve(t) >= lot


## Highest produced resource this town may sell, never dipping into the
## army's grain reserve.
static func _sale_surplus(t: Town, not_this: String) -> String:
	var best: String = ""
	var best_v: float = 0.0
	for r: String in Economy.PRODUCED:
		if r == not_this:
			continue
		if r == "grain" and not _can_sell_grain(t):
			continue
		if float(t.stock.get(r, 0.0)) > best_v:
			best_v = float(t.stock[r])
			best = r
	return best


## Ratio whose give-side value is closest to its want-side value at the
## current order-book rates.
static func _fairest_ratio(give: String, want: String) -> Vector2i:
	if not Defs.resources.has(give) or not Defs.resources.has(want):
		return Vector2i.ZERO
	var give_value: float = Game.order_book.unit_gold(give)
	var want_value: float = Game.order_book.unit_gold(want)
	if give_value <= 0.0 or want_value <= 0.0:
		return Vector2i.ZERO
	var best: Vector2i = Vector2i.ZERO
	var best_d: float = INF
	for ratio: Vector2i in ratios():
		var value: float = float(ratio.x) * give_value
		var cost: float = float(ratio.y) * want_value
		if cost <= 0.0:
			continue
		var d: float = absf(value / cost - 1.0)
		if d < best_d:
			best_d = d
			best = ratio
	return best


## Would this AI want one lot of what the offer gives, and can it pay?
static func ai_wants(offer: Dictionary, t: Town) -> bool:
	if offer.is_empty() or t == null or trader_level(t) < 1:
		return false
	var give: String = String(offer["give"])
	if not TRADE_RESOURCES.has(give):
		return false
	if Trade.deficit(t) == give:
		return true
	var accepts: Array[Dictionary] = accepts_of(offer)
	if accepts.is_empty():
		return false
	for a: Dictionary in accepts:
		var want: String = String(a["res"])
		if not TRADE_RESOURCES.has(want):
			continue
		var have_give: float = _amount(t, give)
		var have_want: float = _amount(t, want)
		if have_give < float(config().get("ai_want_ratio", 0.75)) * have_want:
			return true
	return false


## Gold-aware stock helper: "gold" is whole gold, resources are units.
static func _amount(t: Town, resource: String) -> float:
	if resource == "gold":
		return float(Treasury.gold(t))
	return float(t.stock.get(resource, 0.0))
