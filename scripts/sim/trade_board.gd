class_name TradeBoard
extends RefCounted
## The player / AI trade board (GDD section 7). Pure rules: lot maths,
## trader-level steps and limits, escrow, storage caps and AI offers.
## `Game.trade_offers` owns the live offers; this class never keeps state.

const RESOURCES: Array[String] = ["wood", "stone", "iron", "grain", "gold"]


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


## Lot size = base + per-level x trader level (L1 => 1, L2 => 2, L3 => 3).
static func lot_size(level: int) -> int:
	var cfg: Dictionary = config()
	var lv: int = clampi(level, 1, 3)
	return maxi(1, int(cfg.get("lot_size_base", 0)) + int(cfg.get("lot_size_per_level", 1)) * lv)


static func max_offer(level: int) -> int:
	if level < 1:
		return 0
	var arr: Array = config().get("max_offer_by_level", [30, 80, 200])
	return int(arr[clampi(level, 1, arr.size()) - 1])


## Open offers one owner may keep at this Market level. 0 without a Market.
static func max_offers_per_owner(level: int) -> int:
	if level < 1:
		return 0
	var arr: Array = config().get("max_offers_per_owner_by_level", [3, 5, 7])
	return int(arr[clampi(level, 1, arr.size()) - 1])


## Maximum live offers on the whole board (data/ai.json trade.board.board_cap).
static func board_cap() -> int:
	var cfg: Dictionary = config()
	return maxi(1, int(cfg.get("board_cap", cfg.get("max_active_offers", 14))))


## Offers expire after this many seconds of game time at 1x: 90/120/150 by
## Market level. The value is stored on each offer at posting time.
static func expiry_seconds(level: int = 1) -> float:
	var arr: Array = config().get("expiry_s_by_level", [90.0, 120.0, 150.0])
	var lv: int = clampi(maxi(level, 1), 1, arr.size())
	var by_level: float = float(arr[lv - 1])
	return maxf(1.0, by_level if level >= 1 else float(config().get("expiry_s", by_level)))


static func is_expired(offer: Dictionary, now: float) -> bool:
	return now - float(offer.get("created_at", now)) >= float(offer.get("expiry_s", expiry_seconds()))


## Seconds until the offer expires (0 when it is already due).
static func expiry_left(offer: Dictionary, now: float) -> float:
	return maxf(0.0, float(offer.get("expiry_s", expiry_seconds())) - (now - float(offer.get("created_at", now))))


## True when a new lot is a better deal for the taker than `old`: it gives
## more of the same resource for each unit of the wanted resource.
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


## Every step value in the tier table (1, 5, 10, 50), so the UI can show the
## L2/L3 buttons disabled rather than omitting them.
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


# --- Lot terms --------------------------------------------------------------

## The lot for a ratio: both sides are multiplied by the trader's lot size so
## the ratio stays exact and every lot is a whole number. An L1 trader (lot
## size 1) posting 20 wood for 20 gold makes twenty 1-wood-for-1-gold lots.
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


## Derives the simplest whole ratio from two amounts, then rounds to lots.
## Used by tests and by any caller that only knows the two amounts.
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

## The one shared market (Game.market). Used for values, fees and bonuses.
static func market() -> Market:
	return Game.market


## Silver value of the commodity side of one lot. If give is gold, the goods
## are on the want side; if both sides are gold there is nothing to value.
static func market_value(offer: Dictionary, p_market: Market = null) -> float:
	var m: Market = p_market if p_market != null else market()
	var give: String = String(offer.get("give", ""))
	var want: String = String(offer.get("want", ""))
	if give != "gold":
		return m.value(give, float(offer.get("give_per_lot", 0)))
	if want != "gold":
		return m.value(want, float(offer.get("want_per_lot", 0)))
	return 0.0


## The neutral Lumbria Merchants' Guild: not a town, no Market, infinite stock.
## Kept for old saves; the guild no longer posts regular offers (section 12 J).
static func is_guild(offer: Dictionary) -> bool:
	return String(offer.get("owner", "")) == "guild" or bool(offer.get("guild", false))


## The Bank's occasional discounted offer: neutral, capped per town.
static func is_bank(offer: Dictionary) -> bool:
	return String(offer.get("owner", "")) == "bank" or bool(offer.get("bank", false))


## 20/25/30% of the market value of the goods the seller sold, whole silver.
static func bonus_silver(offer: Dictionary, seller_level: int = 1, p_market: Market = null) -> int:
	return maxi(0, Currency.round_half_up(market_value(offer, p_market) * Market.seller_bonus_share(seller_level)))


## 10/13/16% of the market value of the goods the taker receives, whole silver.
static func taker_bonus_silver(offer: Dictionary, taker_level: int = 1, p_market: Market = null) -> int:
	return maxi(0, Currency.round_half_up(market_value(offer, p_market) * Market.taker_bonus_share(taker_level)))


## Free room in a town's store for `resource` (INF for gold).
static func room(t: Town, resource: String) -> float:
	if t == null or not Defs.resources.has(resource):
		return 0.0
	var cap: float = Economy.cap(t, resource)
	if is_inf(cap):
		return INF
	return maxf(0.0, cap - float(t.stock.get(resource, 0.0)))


## "" when `buyer` can take one lot from `offer` held by `seller` (null for a
## guild offer). There is no taker fee: the buyer only pays the want side.
static func buy_block_reason(offer: Dictionary, buyer: Town, seller: Town) -> String:
	if offer.is_empty() or int(offer.get("lots_left", 0)) <= 0:
		return "Sold out"
	if buyer == null:
		return "No town"
	if buyer.level("market") < 1:
		return "Build a Market"
	if seller != null and buyer.owner == seller.owner:
		return "That is your own offer"
	if is_bank(offer):
		var allow: int = int(offer.get("per_player_cap", 10))
		if Bank.taken_by(offer, buyer) + int(offer["give_per_lot"]) > allow:
			return "Bank offer limit (%d units)" % allow
	var give: String = String(offer["give"])
	var want: String = String(offer["want"])
	var give_per_lot: int = int(offer["give_per_lot"])
	var want_per_lot: int = int(offer["want_per_lot"])
	if want == "gold":
		if not Treasury.can_pay(buyer, want_per_lot):
			return "Not enough money (need %s)" % Currency.format(want_per_lot)
	elif float(buyer.stock.get(want, 0.0)) < float(want_per_lot):
		return "Not enough %s (need %d)" % [want.capitalize(), want_per_lot]
	# Never clamp goods away: reject the whole lot when either side is full.
	if room(buyer, give) < float(give_per_lot):
		return "Storage full for %s" % give.capitalize()
	if seller != null and room(seller, want) < float(want_per_lot):
		return "Seller storage full for %s" % want.capitalize()
	return ""


## Mutates a checked offer and both towns. Returns what moved, plus the seller
## and taker bonuses in whole silver and whether either was capped. The give
## side is already in escrow, so it is credited to the buyer but not deducted
## from the seller. Guild offers have no seller and never run out.
static func apply_lot(offer: Dictionary, buyer: Town, seller: Town, now: float = -1.0) -> Dictionary:
	var at: float = Game.clock if now < 0.0 else now
	var give: String = String(offer["give"])
	var want: String = String(offer["want"])
	var give_per_lot: int = int(offer["give_per_lot"])
	var want_per_lot: int = int(offer["want_per_lot"])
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
	# Both parties earn a Market-level bonus from the same market value. Each
	# town's rolling 60s cap is enforced on its own books.
	var raw_seller: int = bonus_silver(offer, seller.level("market") if seller != null else 0) if seller != null else 0
	# The Bank's discount is the deal; neutral stock pays no trade bonus.
	var raw_taker: int = 0 if is_bank(offer) else taker_bonus_silver(offer, buyer.level("market"))
	var seller_paid: Dictionary = seller.credit_trade_bonus(raw_seller, at) if seller != null else {"silver": 0, "capped": false}
	var taker_paid: Dictionary = buyer.credit_trade_bonus(raw_taker, at)
	# Demand from the player's side: taking a lot buys its commodity (up);
	# having your own offer taken sells it (down). AI-to-AI lots are a
	# reallocation between rivals and leave the shared price alone. Guild
	# lots count as the player/taker buying.
	var player_bought: bool = buyer.owner == Game.PLAYER_TOWN
	var player_sold: bool = seller != null and seller.owner == Game.PLAYER_TOWN
	if give != "gold":
		if player_bought:
			market().nudge(give, give_per_lot, 1)
		elif player_sold:
			market().nudge(give, give_per_lot, -1)
	elif want != "gold":
		if player_bought:
			market().nudge(want, want_per_lot, -1)
		elif player_sold:
			market().nudge(want, want_per_lot, 1)
	if not bool(offer.get("infinite", false)):
		offer["lots_left"] = int(offer["lots_left"]) - 1
	if is_bank(offer):
		var taken: Dictionary = offer.get("taken_by", {})
		taken[buyer.id] = int(taken.get(buyer.id, 0)) + give_per_lot
		offer["taken_by"] = taken
	return {
		"give": give,
		"give_amount": give_per_lot,
		"want": want,
		"want_amount": want_per_lot,
		"lots_left": int(offer["lots_left"]),
		"value": market_value(offer),
		"bonus": int(seller_paid.get("silver", 0)),
		"taker_bonus": int(taker_paid.get("silver", 0)),
		"seller_capped": bool(seller_paid.get("capped", false)),
		"taker_capped": bool(taker_paid.get("capped", false)),
		"raw_seller_bonus": raw_seller,
		"raw_taker_bonus": raw_taker,
	}


## Refunds the unsold give side of a cancelled / expired offer. Credits what
## fits now and parks the overflow in the town's pending_refunds, which
## Economy.tick drains as room appears. No goods are ever clamped away.
static func refund_remaining(offer: Dictionary, seller: Town) -> float:
	var refund: float = float(offer.get("give_per_lot", 0)) * int(offer.get("lots_left", 0))
	if seller == null or refund <= 0.0:
		return refund
	var give: String = String(offer["give"])
	if give == "gold":
		Treasury.add(seller, int(refund))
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


# --- Guild ----------------------------------------------------------------

## A small neutral Lumbria Merchants' Guild offer near the market price: a
## 5-10 unit resource-for-resource or resource-for-silver lot. The guild has
## infinite stock and no Market. `id` / `now` are supplied by Game.
static func guild_offer(id: int, now: float, rng: RandomNumberGenerator = null) -> Dictionary:
	var cfg: Dictionary = Market.guild_config()
	var lo: int = maxi(1, int(cfg.get("lot_min", 5)))
	var hi: int = maxi(lo, int(cfg.get("lot_max", 10)))
	var jitter: float = maxf(0.0, float(cfg.get("price_jitter", 0.15)))
	var m: Market = market()
	var produced: Array[String] = ["wood", "stone", "iron", "grain"]
	var roll_rng: RandomNumberGenerator = rng if rng != null else Game.rng
	var give: String = produced[roll_rng.randi_range(0, produced.size() - 1)]
	var amount: int = roll_rng.randi_range(lo, hi)
	var roll: float = 1.0 + roll_rng.randf_range(-jitter, jitter)
	var want: String = "gold"
	var want_amount: int = maxi(1, int(roundf(float(amount) * m.price(give) * roll)))
	if roll_rng.randf() < 0.5:
		var others: Array[String] = produced.duplicate()
		others.erase(give)
		want = others[roll_rng.randi_range(0, others.size() - 1)]
		want_amount = clampi(int(roundf(float(amount) * m.price(give) / maxf(m.price(want), 0.001) * roll)), lo, hi)
	var ratio_g: int = amount
	var ratio_w: int = want_amount
	var d: int = _gcd(ratio_g, ratio_w)
	return {
		"id": id,
		"owner": "guild",
		"town_id": "",
		"from": "",
		"guild": true,
		"infinite": true,
		"give": give,
		"want": want,
		"give_amount": float(amount),
		"want_amount": float(want_amount),
		"give_per_lot": amount,
		"want_per_lot": want_amount,
		"lot_size": 1,
		"ratio_g": ratio_g / d,
		"ratio_w": ratio_w / d,
		"lots_total": 1,
		"lots_left": 1,
		"trader_level": 1,
		"created_at": now,
		"expiry_s": maxf(1.0, float(cfg.get("lifetime_s", 90.0))),
	}


# --- AI ---------------------------------------------------------------------

## A sensible AI offer: give a surplus, ask for its biggest deficit, at the
## allowed ratio whose Exchange value is closest to 1:1, sized by its trader
## level and stock. Returns {} when it has nothing worth posting.
static func ai_offer(t: Town) -> Dictionary:
	if t == null or trader_level(t) < 1:
		return {}
	var want: String = ""
	var give: String = ""
	if Treasury.total_silver(t) < int(config().get("ai_gold_low", 150.0)):
		# Gold is the unit currency now: sell a surplus for gold when short.
		want = "gold"
		give = _sale_surplus(t, want)
	else:
		want = Trade.deficit(t)
		if want == "":
			# Full stores: a grain-rich town still posts grain for gold, so
			# the army owners can buy it. Keep the army's feed reserve.
			if not _can_sell_grain(t):
				return {}
			want = "gold"
			give = "grain"
		else:
			give = _sale_surplus(t, want)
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


## Grain kept for the army before an AI offers any: at least the configured
## minutes of grain upkeep (data/ai.json economy.grain_sell_reserve_minutes).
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


## Ratio with the value of the give side closest to the value of the want
## side at market base prices (wood 10s, stone 10s, iron 20s, grain 10s).
static func _fairest_ratio(give: String, want: String) -> Vector2i:
	var base: Dictionary = Exchange.base_prices()
	if not base.has(give) or not base.has(want):
		return Vector2i.ZERO
	var best: Vector2i = Vector2i.ZERO
	var best_d: float = INF
	for ratio: Vector2i in ratios():
		var value: float = float(ratio.x) * float(base[give])
		var cost: float = float(ratio.y) * float(base[want])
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
	var want: String = String(offer["want"])
	if not Defs.resources.has(give) or not Defs.resources.has(want):
		return false
	if Trade.deficit(t) == give:
		return true
	var have_give: float = _amount(t, give)
	var have_want: float = _amount(t, want)
	return have_give < float(config().get("ai_want_ratio", 0.75)) * have_want


## Coin-aware stock helper: "gold" is silver value, resources are units.
static func _amount(t: Town, resource: String) -> float:
	if resource == "gold":
		return float(Treasury.total_silver(t))
	return float(t.stock.get(resource, 0.0))
