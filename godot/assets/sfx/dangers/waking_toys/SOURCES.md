# Toys that wake: sounds

No files. Every sound of the Playroom's waking toys is made from arithmetic at run time in
`client/dangers/waking_toys_view.gd` (`make_snore`, `make_yawn`, `make_song`, `make_mumble`, `make_down`), the same on
every screen (no randomness: the hiss is a fixed integer hash). No recordings, no samples, no outside service.

Each stream's loudness is set in the stream (`to_level`) to a target inside its category's band of the game's mix
(`client/dangers/kind_view.gd` BANDS, measured by `KindView.measure`: the RMS of the part above -50 dBFS), and every
one plays through the base's `play_cue` at the voice's level with max_db 0 on its category's bus.

| Sound | Made of | Length | Category | Loudness in the stream (measured) | Heard to |
|---|---|---|---|---|---|
| snore | filtered noise swelling in and out, a small square-wave purr under the out-breath, few levels | 2.0 s loop (starts at the purr) | effect | -23.7 dBFS | 9 m |
| yawn | a square-wave chirp rising 260 to 980 Hz with a bend a third of the way, a triangle under it | 1.5 s | effect | -21.2 dBFS | 30 m |
| song | our own 32-step tune (opens falling), square lead over a triangle bass, few levels | 4.0 s loop | effect | -19.8 dBFS | 30 m |
| mumble | the chirp stalling, then two falling square notes | 0.6 s | item | -21.7 dBFS | 8 m |
| run-down | a square note falling more than an octave, stuttering out | 0.8 s | effect | -22.7 dBFS | 30 m |

Never a music box (the Minder's), never a squeak (the tiles'), never the shop toy's tin wind.
