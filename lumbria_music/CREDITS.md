# Lumbria: Crowns & Roads — music and sound effects

This folder holds the game's music and sound effects, ready for the adaptive music system. It contains a `.gdignore`, so Godot ignores it (and leaves it out of the web export) until the files are moved into `res://` and wired up.

## Licence status — read this first

- **Music:** generated with Artlist's AI music tool (Lyria 3 Pro, instrumental mode) on the owner's Artlist AI Suite plan, 29 November 2026. These are **original AI generations, not Artlist stock-catalogue tracks**.
  - Artlist's stock-catalogue licence on individual plans **excludes** apps, software and games. Subscribers confirm: *"I'm not using Artlist stock assets in any apps, software or games."* Games are covered only by the Business / custom licence.
  - That wording names *stock* assets. Artlist's public pages did not state the terms for AI-generated music, and the full Terms and Conditions page could not be read here.
  - **Before shipping commercially, get written confirmation from Artlist support that AI-generated music from the AI Suite plan may be used in a commercial web game.**
- **Sound effects:** synthesised from scratch with `sfx/synth.py` (numpy/scipy). They contain no samples or third-party audio, so no licence applies, and they can be changed and regenerated freely.

## Music

All tracks are 44.1 kHz stereo Ogg Vorbis (about 115–130 kbps). Each was loudness-normalised: loops to −16 LUFS and stings to −14 LUFS, true peak −1.5 dBTP.

Loops were trimmed to a whole beat before the generator's closing fade. Then the last 3–4 seconds were crossfaded into the first seconds, so the end of the file runs straight into its start. Set `loop = true` on the stream and they wrap without a gap.

| File | Use | Length | Artlist generation |
| --- | --- | --- | --- |
| `music_peace_1a.ogg` | Calm early game: lute, wooden flute, fiddle, frame drum | 2:48 | `01a22950-3090-7d3f-b11a-5806c623153e` |
| `music_peace_1b.ogg` | Calm early game, variation: hurdy-gurdy, recorder, harp | 2:48 | `01a22950-3382-797d-bc40-4f507e51365e` |
| `music_peace_2a.ogg` | Mid-game prosperity: strings, horn, lute, timpani | 2:51 | `01a22950-3620-7319-afa3-aba92cb55071` |
| `music_peace_2b.ogg` | Mid-game prosperity, festive market day | 2:48 | `01a22950-38fc-7a52-b6f1-3214df54d01d` |
| `music_tension_a.ogg` | Enemy army approaching: low strings, building war drums | 1:52 | `01a22950-3c85-7d20-bfce-523a0dbbc129` |
| `music_tension_b.ogg` | Raiders nearby: pulsing cello, distant drums, horn calls | 1:51 | `01a22950-3f8c-7052-bbee-0feeedbe6970` |
| `music_battle_a.ogg` | Raid or siege: driving drums, staccato strings, heroic brass | 1:52 | `01a22950-4275-7cee-938a-0e50eea712ea` |
| `music_battle_b.ogg` | Armies clash: timpani, galloping strings, wordless choir | 1:48 | `01a22950-4616-76f9-91c6-37f97f13a58c` |
| `sting_victory_a.ogg` | Win a battle or capture a town: brass fanfare | 0:11 | `01a22950-48cb-77f1-aac0-339dcada1c33` (cut from 30.7 s) |
| `sting_victory_b.ogg` | Win the match: folk flourish and horns | 0:16 | `01a22950-4b7e-7a34-84bf-356151b85090` (cut from 45.8 s) |
| `sting_defeat_a.ogg` | Lose a town: sombre strings and horn | 0:17 | `01a22950-4e43-778c-ba3b-3a4d3f31d142` (cut from 138.6 s) |
| `sting_defeat_b.ogg` | Lose the match: cello lament | 0:21 | `01a22950-51d4-738c-81c0-dff9ffecd370` (cut from 6.8 s) |

The generations are saved in the owner's Artlist Toolkit, in the "MCP Session" folder of "Untitled project". Each sting was cut to start on its strongest beat and end on the music's own decay.

### Suggested use

- Two versions of each state: pick one at random when entering the state, and alternate on each loop so a long match doesn't repeat.
- Peace: play `1a`/`1b` early, then `2a`/`2b` once the town is established (for example Town Hall 3+ or after the first capture).
- Tension when a hostile army is sent at a town you own; battle while a fight involving your units is on screen. Crossfade over about 2 seconds between states.
- Stings play over the music on their own bus. Duck the music by about 6 dB while a sting plays, and don't loop stings.

## Sound effects

Mono, 44.1 kHz Ogg Vorbis. There are no hover sounds, on purpose: only actions make a sound.

| File | When | Length |
| --- | --- | --- |
| `sfx/ui_select.ogg` | Clicking or selecting a building, army or button | 0.4 s |
| `sfx/ui_confirm.ogg` | Confirming an order, upgrade or train | 1.6 s |
| `sfx/ui_deny.ogg` | Action refused (not enough resources, recall locked) | 0.7 s |
| `sfx/ui_build_place.ogg` | Construction started | 1.2 s |
| `sfx/ui_upgrade_complete.ogg` | Building upgrade or research finished | 2.7 s |
| `sfx/ui_coins.ogg` | Trade, tax, loot arriving | 1.0 s |
| `sfx/war_horn.ogg` | Army sent to attack, or an incoming-attack warning | 3.5 s |
| `sfx/sword_clash_1..3.ogg` | Melee hits (pick at random) | 1.8 s |
| `sfx/melee_thud_1..3.ogg` | Body hits, spear and shield impacts | 0.8 s |
| `sfx/arrow_whoosh_1..3.ogg` | Arrow or bolt fired | 0.5 s |
| `sfx/arrow_hit_1..3.ogg` | Arrow lands | 0.6 s |
| `sfx/building_collapse.ogg` | Building destroyed or burnt down | 4.2 s |
| `sfx/wall_breach.ogg` | Gate or wall breached | 3.5 s |
| `sfx/fire_loop.ogg` | Burning field or building; loops seamlessly | 5.5 s |

For battle sounds, add a random pitch of ±8% and limit how many play at once (for example 6 clashes at a time) so large fights don't turn into noise.

To change a sound, edit `sfx/synth.py` and run `python sfx/synth.py <output-folder>` (needs numpy, scipy, soundfile and ffmpeg).
