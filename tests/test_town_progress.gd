extends GutTest

const SLABS_REQUIRED: int = TownProgress.STAGES[TownProgress.Stage.IRON]["slabs"]
const INGOTS_REQUIRED: int = TownProgress.STAGES[TownProgress.Stage.CRAFTS]["ingots"]
const FULL_DAYS_REQUIRED: int = TownProgress.STAGES[TownProgress.Stage.DEFENCE]["days_since_trade"]

var progress: TownProgress
var facts: TownProgress.Snapshot


func before_each() -> void:
	progress = TownProgress.new()
	facts = TownProgress.Snapshot.new()
	watch_signals(progress)


func test_settlement_starts_with_only_the_lumber_yard_unlocked() -> void:
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.SETTLEMENT)
	assert_eq(progress.recipe_lock_reason(BuildingRecipe.LUMBER_YARD), "")
	assert_eq(progress.recipe_lock_reason(BuildingRecipe.MASONHOUSE), "Build a Lumber yard first")
	assert_false(progress.has_reached(TownProgress.Stage.WORKSHOP))
	assert_signal_not_emitted(progress, "stage_changed")


func test_workshop_requires_a_finished_lumber_yard() -> void:
	facts.finished[BuildingRecipe.LUMBER_YARD] = 0
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.SETTLEMENT)
	facts.finished[BuildingRecipe.LUMBER_YARD] = 1
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.WORKSHOP)
	assert_eq(progress.recipe_lock_reason(BuildingRecipe.MASONHOUSE), "")
	assert_signal_emitted_with_parameters(progress, "stage_changed", [TownProgress.Stage.WORKSHOP])


func test_iron_requires_both_a_finished_masonhouse_and_the_slab_threshold() -> void:
	_finish_lumber_yard()
	facts.slabs_delivered = SLABS_REQUIRED
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.WORKSHOP, "Slabs alone do not qualify")
	facts.finished[BuildingRecipe.MASONHOUSE] = 1
	facts.slabs_delivered = SLABS_REQUIRED - 1
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.WORKSHOP, "One slab short")
	assert_string_contains(progress.recipe_lock_reason(BuildingRecipe.REFINERY), "deliver %d" % SLABS_REQUIRED)
	facts.slabs_delivered = SLABS_REQUIRED
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.IRON)
	assert_eq(progress.recipe_lock_reason(BuildingRecipe.REFINERY), "")


func test_crafts_requires_the_first_ingot_delivery() -> void:
	_reach_iron()
	facts.finished[BuildingRecipe.REFINERY] = 1
	facts.ingots_delivered = INGOTS_REQUIRED - 1
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.IRON, "Finishing the Refinery alone does not qualify")
	facts.ingots_delivered = INGOTS_REQUIRED
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.CRAFTS)
	assert_eq(progress.recipe_lock_reason(BuildingRecipe.ARTISAN), "")
	assert_eq(progress.recipe_lock_reason(BuildingRecipe.BLACKSMITH), "")


func test_trade_accepts_either_finished_craft_building() -> void:
	for recipe_id: StringName in [BuildingRecipe.BLACKSMITH, BuildingRecipe.ARTISAN]:
		progress = TownProgress.new()
		facts = TownProgress.Snapshot.new()
		_reach_iron()
		facts.ingots_delivered = INGOTS_REQUIRED
		progress.update(facts)
		assert_eq(progress.stage, TownProgress.Stage.CRAFTS)
		facts.finished[recipe_id] = 1
		progress.update(facts)
		assert_eq(progress.stage, TownProgress.Stage.TRADE, "%s qualifies on its own" % recipe_id)


func test_defence_waits_one_full_day_from_trade_even_past_day_three() -> void:
	_reach_iron()
	facts.ingots_delivered = INGOTS_REQUIRED
	var trade_at: float = 20.75
	facts.clock_day = trade_at
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.CRAFTS)
	facts.finished[BuildingRecipe.BLACKSMITH] = 1
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.TRADE)
	facts.clock_day = 21.0
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.TRADE, "Midnight does not finish the wait")
	facts.clock_day = trade_at + FULL_DAYS_REQUIRED - 0.001
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.TRADE)
	facts.clock_day = trade_at + FULL_DAYS_REQUIRED
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.DEFENCE)
	assert_eq(progress.recipe_lock_reason(BuildingRecipe.BARRACKS), "")


func test_milestones_arrive_in_order_and_cannot_be_lost() -> void:
	facts.finished[BuildingRecipe.MASONHOUSE] = 1
	facts.finished[BuildingRecipe.ARTISAN] = 1
	facts.slabs_delivered = SLABS_REQUIRED
	facts.ingots_delivered = INGOTS_REQUIRED
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.SETTLEMENT)
	assert_signal_not_emitted(progress, "stage_changed")

	_finish_lumber_yard()
	assert_eq(progress.stage, TownProgress.Stage.TRADE)
	assert_signal_emit_count(progress, "stage_changed", 4)
	for index: int in 4:
		assert_signal_emitted_with_parameters(progress, "stage_changed", [TownProgress.Stage.WORKSHOP + index], index)

	facts = TownProgress.Snapshot.new()
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.TRADE, "Losing buildings and stock does not relock Trade")
	assert_signal_emit_count(progress, "stage_changed", 4)
	facts.clock_day = 1.0 + FULL_DAYS_REQUIRED
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.DEFENCE)
	assert_signal_emitted_with_parameters(progress, "stage_changed", [TownProgress.Stage.DEFENCE], 4)
	progress.update(TownProgress.Snapshot.new())
	assert_eq(progress.stage, TownProgress.Stage.DEFENCE)
	assert_signal_emit_count(progress, "stage_changed", 5)


func test_unlock_all_bypasses_prerequisites_once() -> void:
	progress.unlock_all()
	progress.unlock_all()
	progress.update(facts)
	assert_eq(progress.stage, TownProgress.Stage.DEFENCE)
	assert_true(progress.fully_unlocked)
	assert_signal_emit_count(progress, "stage_changed", 1)


func test_hub_delivery_totals_survive_spending_and_withdrawal() -> void:
	var hub: HubEconomy = HubEconomy.new()
	hub.deposit_slabs_at_hub(7)
	assert_true(hub.try_load_caravan(BankMarket.SLABS, 7))
	hub.deposit_slabs_at_hub(1)
	hub.deposit_iron_at_hub(1)
	assert_true(hub.try_withdraw_ingot())
	hub.deposit_slabs_at_hub(-1)
	hub.deposit_iron_at_hub(0)
	assert_eq(hub.hub_slabs, 1)
	assert_eq(hub.hub_iron, 0)
	assert_eq(hub.slabs_delivered, 8)
	assert_eq(hub.ingots_delivered, 1)


func _finish_lumber_yard() -> void:
	facts.finished[BuildingRecipe.LUMBER_YARD] = 1
	progress.update(facts)


func _reach_iron() -> void:
	_finish_lumber_yard()
	facts.finished[BuildingRecipe.MASONHOUSE] = 1
	facts.slabs_delivered = SLABS_REQUIRED
	progress.update(facts)
