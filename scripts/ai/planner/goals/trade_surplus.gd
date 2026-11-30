class_name TradeSurplusGoal
extends AiGoal
## TradeSurplus: sell what the town has above its reserve through the Market
## desk (Game.market_sell, the same Sell 10 the player uses, issue #232),
## keep the standing asks fresh, and trade lots with the other lords.
## The ask / buy upkeep runs as `support` every planner tick, matching the old
## controller's always-on trade calls.


func _init() -> void:
	id = "trade_surplus"
	title = "Trade surplus"


func score(state: Dictionary) -> float:
	var t: Town = state.get("town") as Town
	if t == null:
		return 0.0
	var raw: float = 0.06
	if t.count_of("market") > 0:
		raw += 0.18
	for r: String in Bank.RESOURCES:
		if float(Game.bank_surplus_amount(t.id, r)) >= 10.0:
			raw += 0.05
	if Trade.deficit(t) != "":
		raw += 0.14
	if not Game.trade_offers.is_empty():
		raw += 0.10
	if float(Treasury.gold(t)) >= 30.0:
		raw += 0.04
	return scaled(raw, weight())


func plan(state: Dictionary) -> Array[PlannerAction]:
	var out: Array[PlannerAction] = []
	var t: Town = state.get("town") as Town
	if t == null:
		return out
	out.append(PlannerAction.new("bank_sell", "Sell surplus at the Market", 1.0,
		func() -> bool: return t.count_of("market") > 0 or t.count_of("storehouse") > 0,
		func() -> bool: return bool(Game.ai_bank_sell(t.id)), id))
	out.append(PlannerAction.new("post_trade", "Post a trade-board offer", 1.0,
		func() -> bool: return t.count_of("market") > 0,
		func() -> bool: return not Game.ai_post_trade(t.id).is_empty(), id))
	out.append(PlannerAction.new("take_trade", "Take a good board lot", 1.0,
		func() -> bool: return not Game.trade_offers.is_empty(),
		func() -> bool: return bool(Game.ai_take_trade(t.id)), id))
	return out


func support(state: Dictionary) -> Array[PlannerAction]:
	var out: Array[PlannerAction] = []
	var t: Town = state.get("town") as Town
	if t == null:
		return out
	out.append(PlannerAction.new("asks", "Refresh standing asks", 0.5,
		func() -> bool: return t.count_of("market") > 0,
		func() -> bool: return int(Game.ai_set_asks(t.id)) > 0, id))
	out.append(PlannerAction.new("buy_needs", "Buy a missing resource", 0.5,
		func() -> bool: return t.count_of("market") > 0,
		func() -> bool: return bool(Game.ai_buy_needs(t.id)), id))
	return out
