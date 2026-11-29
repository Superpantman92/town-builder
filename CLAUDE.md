# Town Builder

Read and follow [AGENTS.md](AGENTS.md). It is the source of truth for the game vision, folder layout, GDScript style, headless tests, and CI.

## Team note: DeepSeek is now part of the build team (added 29 Nov 2026)
- Besides Claude (UI, visual design, complex systems), the owner now runs **DeepSeek (deepseek-flash)** via a headless coding harness on the project manager's machine. It is cheap and handles routine coding, balance/number tables, data rescales and code reviews.
- DeepSeek branches are named `deepseek/*` (e.g. PR #119 trade board + economy pass, PR #121 10x numeric rescale). Expect its commits on main alongside yours; rebase rather than overwrite them.
- When you finish a large task, it's fine to list follow-up work suited to DeepSeek (mechanical refactors, number tuning, test additions) in your PR description so the project manager can route it there and save your turns for design-heavy work.
- Economy values now live mostly in `data/*.json` (incl. `data/ai.json`); see GDD §18 and `TRADE_ECONOMY_PASS.md` for the current numbers.
