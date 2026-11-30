# Phase C addendum (#111): AoE/Civ layout (from Game Designer, 29 Nov 12:59)
Where this conflicts with Part 2 of REDESIGN_ARMIES_UI.md, this replaces it.
Context: the user played B1 and said the UI is the main issue. He wants proper buttons, an easy-to-navigate menu, click a building to upgrade it, click an enemy town to raid/capture/offer alliance/trade, and a Civilization / Age of Empires layout.

## C1. Layout (AoE bottom panel + Civ top bar)
- Remove the left rail and right panel layout.
- TOP BAR (40px, Civ style): resource chips left to right (wood, stone, iron, grain, gold, population), each with icon, amount and +rate. Centre: day and clock, speed controls. Right: Armies (list, click to select), Diplomacy, Log, Menu.
- BOTTOM COMMAND PANEL (180px, full width, AoE style), three zones:
  - LEFT (~30%): portrait of the selection with name, owner banner, key stats. Building: level, output/min, upgrade or queue progress. Town: owner, wall level, intel, relations. Army: unit icons with counts, strength bar, order.
  - MIDDLE (~45%): 5x3 grid of action buttons for the current selection.
  - RIGHT (~25%): square minimap.
- Queue chips above the panel (what's being built or trained, each with a cancel x). Toasts top-right, below the top bar.

## C2. What each click does (no hidden actions)
- Left-click anything on the map selects it and fills the bottom panel. Right-click only repeats a visible button, as a shortcut. Clicking empty ground clears the selection and shows the capital's summary.
- Own building: Upgrade (U), Info (I), plus its special actions (Military: Train and Research buttons; Market: Trade and Place Trade; Embassy: Diplomacy; Watchtower: Intel), and Repair if burned.
- Empty plot: Build, which opens the grid of buildable buildings.
- Own town: Train, Build, Research, Trade, Place Trade, Diplomacy, New Army, Defend Walls (all garrison).
- Enemy or neutral town: Raid (R), Capture (C), Offer Alliance (L), Trade (T), Send Gift (G), View Intel (V). Raid and Capture first open an army picker (your armies or the garrison, with ETA and outcome band), then Send. That's 3 clicks counting the confirm.
- Fort: Capture, View Intel.
- Own army: Attack (A), Raid (R), Defend Outskirts (O), Defend Walls (W), Halt (H), Return (B), Retreat (X), Split, Merge, Burn Fields toggle, Fight to the Last toggle. Attack and Raid then wait for a target click, with a changed cursor and a hint bar: "Click a town to raid. Esc to cancel".
- Enemy army: View Intel, Intercept (pick one of your armies, which halts on that road ahead of the enemy).
- Sub-screens (Build grid, Train, Trade, Research, Diplomacy) open as a centred modal (~720x480) with tabs. Esc or X closes it. The game keeps running unless paused.

## C3. Main menu
- Full-screen title over a slowly orbiting map camera. Large stacked buttons: Continue (when a save exists), New Game, How to Play, Settings, Credits, Quit.
- New Game: difficulty (Easy/Normal/Hard), AI count (1-3), seed, Start.
- Pause (Esc): Resume, Settings, How to Play, Restart, Quit to Menu.
- Settings: volume, UI scale (80-150%), edge scroll, show hotkeys on buttons, keybind list.

## C4. Button visual spec
- Action grid buttons 64x64 with a 48px icon; hotkey letter bottom-right, 12px, in a dark pill. Small text buttons 40px tall with 16px horizontal padding. Menu buttons 280x56. Radius 8px, gap 8px.
- Normal: fill #222A36, 1px border #3A4556, icon #E8E6E1.
- Hover: fill #2E3848, gold border #E2B54A, 1px lift with shadow, tooltip after 300ms.
- Pressed: fill #1A2029, no lift.
- Active or toggled on: gold fill at 20% plus gold border.
- Disabled: 40% opacity, greyscale icon, never hidden. The tooltip leads with the reason in red ("Needs Military L3", "Short 40 iron", "No army available", "Recall locked (past 75%)").
- Tooltip (max width 280px): bold title with hotkey; one-line description; cost row with icons (green if affordable, red if not); time row; reason line when disabled.
- Audio: soft click on press, dull thunk on a disabled press.
- Every button has an icon and a tooltip. Placeholder flat SVG glyphs are fine, swappable later.

## C5. Acceptance (replaces the old Phase C list)
1. Every C2 action is a visible button in the bottom panel; nothing is right-click-only.
2. Selecting a building, town, enemy town, fort, army or enemy army fills the portrait zone and the correct button grid. Esc deselects.
3. Disabled buttons show their reason in the tooltip.
4. Main menu, New Game, pause and settings work. UI scale works from 80% to 150%.
5. Nothing overlaps at 1280x720; checked at 4K.
6. All legacy UI nodes (left rail, right panel, old HUD) are removed.
7. GUT tests cover the selection-to-button-set mapping and the disabled-reason logic.
8. PR screenshots: title screen, a building selected, an enemy town selected, an army mid-order, a modal.
Also carry over the hotkey section already on #111 (each hotkey does exactly one thing, with a test).

Builder: Claude Opus with extended thinking. If it's near the turn cap, split it: C-a = layout, bottom panel, selection and buttons; C-b = menus, modals, settings, polish.
