# Licensed music drop-in slots

Put the Artlist tracks here with exactly these names (brief: `artlist_music_prompt.md`).
When a file is present it replaces the matching procedural layer; missing files fall back to the built-in procedural music.

| File | Music slot (`data/audio.json` → `music_files`) | Plays when |
| --- | --- | --- |
| `music_peace_1.ogg` | `calm` | calm town building |
| `music_peace_2.ogg` | `winter` | the Winter world event (calm variant) |
| `music_tension.ogg` | `tension` | enemies marching on you / a rival near crown victory |
| `music_battle.ogg` | `battle` | a visible battle |
| `sting_victory.ogg` | `victory` | match won |
| `sting_defeat.ogg` | `defeat` | match lost |

Add `CREDITS.md` (title, artist, Artlist URL, licence) next to the files. Keep loops under ~5 MB each (web build).
