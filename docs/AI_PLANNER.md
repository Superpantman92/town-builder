# AI planner (Challenge 1): goal-oriented, utility-scored lords

`scripts/ai/ai_controller.gd` still contains the original nine-round if/else
controller. It is kept intact behind `data/ai.json` `planner.mode = "legacy"`.
The utility planner in `scripts/ai/planner/` is a second way to run the same
four lords through the same public `Game` API.

## Architecture

| Piece | File | What it does |
| --- | --- | --- |
| `AiGoal` | `scripts/ai/planner/ai_goal.gd` | Base goal: `score(state) -> [0,1]`, `plan(state) -> Array[PlannerAction]`, optional always-on `support(state)`, and a personality weight. |
| `PlannerAction` | `scripts/ai/planner/planner_action.gd` | One step: id, label, cost, a precondition `Callable`, and an execute `Callable`. Actions mutate the match through `Game` only. |
| `AiPlanner` | `scripts/ai/planner/ai_planner.gd` | Scores every goal every `interval_s`, picks the top goal with hysteresis, runs its plan, then the cheap support actions, and records the trace. |
| Goals | `scripts/ai/planner/goals/*.gd` | The eleven behaviours below. |

The planner tree is save-friendly: `AiPlanner` holds no reference back to
`AiController`; the controller is passed into `update()` / `think()`. It has
no RNG of its own, and every tie is broken in a fixed goal order, so the same
match state always produces the same scores and the same goal.

### Hysteresis

The planner will not switch just because another goal is a hair better:

- a challenger must beat the current goal by `hysteresis_margin` (default 0.06);
- the current goal is held for `hold_s` (default 35 s) after a switch;
- a goal that scores 0 is dropped immediately;
- a goal whose plan did nothing is marked stalled and loses its hold on the
  next decision, so an idle goal cannot starve a useful one.

### Goals

| Goal id | Scores on | Plan (public `Game` calls) |
| --- | --- | --- |
| `grow_economy` | grain / resource deficits, opening progress, free plots, unaffordable Town Hall, saving for repair | `Game.request_repair`, `fix_deficit` / `spend_build` helpers (they call `request_build` / `request_upgrade`) |
| `trade_surplus` | surplus, a missing resource, Market presence, live board lots | `Game.ai_bank_sell`, `Game.ai_post_trade`, `Game.ai_take_trade`; support: `Game.ai_set_asks`, `Game.ai_buy_needs` |
| `build_military` | missing Military, army below `min_army`, grain rate, raids suffered, late Siege Workshop | `Game.request_build` / `Game.request_upgrade`, `spend_train`; support: `recall_idle` |
| `raid` | a RAID plan in `attack_plans` with its ratio and expected loot | `Game.create_army`, `Game.issue_order(RAID)`, `Game.set_army_stance` |
| `attack` | a CAPTURE plan (siege crew / fort) | `Game.create_army`, `Game.issue_order(ATTACK)`, `Game.set_army_stance` |
| `defend` | a warning on a town this lord owns | `defend` (meet / hold), `recall_idle` |
| `seek_alliance` | a free Embassy slot and a candidate lord | Embassy build, `Game.propose_alliance` / `Game.propose_treaty`; support: relation drift and courting |
| `joint_attack` | `Game.joint_plan(owner, ally)` is non-empty | `Game.propose_joint_attack` |
| `answer_aid` | an allied town is warned while this lord is safe | `Game.gift` gold / grain, else `Game.create_army` + `Game.issue_order(DEFEND_WALLS)` |
| `pursue_wonder` | a wonder project is running, or Town Hall 3 / Military 2 are ready | `LateGameAi.wonders` (`Game.start_wonder` / `Game.contribute_wonder`) |
| `claim_title` | a title can be claimed or contested | `LateGameAi.titles` (`Game.claim_title` / `Game.contest_title`) |

All goal scores are clamped to `[0, 1]` by `AiGoal.scaled()` and by
`AiPlanner.score_state()`. Goal weights and per-lord multipliers live in the
new `planner` block in `data/ai.json`; no existing balance numbers were
changed.

## Selecting a planner

```json
"planner": {
  "mode": "legacy",
  "interval_s": 15.0,
  "hysteresis_margin": 0.06,
  "hold_s": 35.0,
  "max_actions_per_think": 6,
  "action_budget": 8.0,
  "weights": { ... },
  "personality": { "baron": { ... }, "warlord": { ... }, "merchant": { ... }, "player": { ... } }
}
```

`mode` is `"legacy"` or `"utility"`. The default is **legacy** because the
utility planner did not meet every acceptance target (see the results below).

For a harness run, the mode can be overridden without editing the data file:

```bash
GODOT=$HOME/bin/godot ./tools/playtest.sh --seeds 4 --minutes 20 --planner utility
```

`--ai-trace` prints one line per planner tick with each lord's goal and score:

```text
[ai-trace] t=  120 Baron goal=build_military score=0.72 best=build_military best_score=0.72 actions=train scores=grow_economy=0.40 build_military=0.72 ...
```

The same trace is available to tests through `AiController.planner_trace()`
and `AiPlanner.trace_line()`; `Game.ai_trace` is the runtime switch.

## Tests

`tests/test_ai_planner.gd` covers:

- every goal scores in `[0, 1]` across fresh, developed and threatened states;
- scoring and the first decision are deterministic for a fixed state/seed;
- hysteresis holds a goal inside the margin and hold window, then switches;
- a dead goal is dropped immediately;
- `--ai-trace` records goal and score;
- legacy and utility both run 10 simulated minutes headless;
- a utility match saves / loads and replays identically.

Run the whole suite with `GODOT=$HOME/bin/godot ./tools/run_tests.sh`.

## Results

All four final tables used this branch's code, Classic, Normal, 45 simulated
minutes. AI-vs-AI used seeds 1000–1011; human-like used seeds 2000–2011 (a
separate sample so the human-like bot is not compared on the same matches as
the all-AI table). A pre-change baseline on main (`fd37017`) with the same
AI-vs-AI seeds and human-like seeds 1000–1011 is included for regression
checks. Default `planner.mode` is still `legacy`.

### Method

- 12 AI-vs-AI matches: `--seeds 12 --minutes 45 --seed 1000 --planner <mode>`.
- 12 human-like Normal matches: `--seeds 12 --minutes 45 --seed 2000 --player human_like --difficulty normal --planner <mode>`.
- 24 matches per planner. "Before" is the legacy controller; "after" is utility.

### Before / after (24 matches)

| Metric | Target | Legacy (before) | Utility (after) |
| --- | --- | --- | --- |
| AI-vs-AI winners (12) | every lord ≥ 3/24 overall | baron 2, warlord 3, player 3, merchant 4 | baron 3, warlord 4, player 0, merchant 5 |
| AI-vs-AI battles / match | 5–8 | 5.8 | 2.4 |
| AI-vs-AI attacker wins | 40–60% | 27 of 70 (38.6%) | 9 of 29 (31.0%) |
| Human-like Normal wins (seeds 2000–2011) | 35–55% | 4/12 (33%) | 4/12 (33%) |
| 24-match winner spread (AI + human-like) | every lord ≥ 3 | baron 5, warlord 5, player 7, merchant 7 | baron 5, warlord 4, player 4, merchant 11 |
| Combined battles / match | 5–8 | 5.05 | 2.35 |
| Combined attacker wins | 40–60% | 50 of 122 (41.0%) | 24 of 57 (42.1%) |
| Captures (AI-vs-AI) | — | 0 | 1 |
| Joint ops executed (AI-vs-AI) | — | 7 (4 wins) | 3 (0 wins) |
| Grain desertions (AI-vs-AI) | — | 7 | 56 |

Pre-change baseline on main `fd37017`, same AI-vs-AI command without `--planner`:
winners baron 2, warlord 3, player 3, merchant 4; 5.8 battles; attacker 27 of 70
(38.6%). Human-like on seeds 1000–1011: **6/12 (50%)**, inside the 35–55%
target. The 4/12 human-like figure above is the seed 2000–2011 sample, which
came in under the target for *both* planners; it is not a legacy-vs-utility
regression.

### Verdict

The utility planner is **not** the default. It missed the battle-count and
attacker-win targets, the Player lord won 0 of 12 AI-vs-AI matches, grain
desertions jumped (56 vs 7), and joint operations mostly failed. The framework,
flag, tests and `--ai-trace` are in place so it can be tuned later. Turn it on
with `--planner utility` or by setting `planner.mode` to `"utility"`.

Legacy remains the default. On the same seeds as the pre-change baseline it
matches the AI-vs-AI table exactly, so shipping this branch does not change
default lord behaviour.
