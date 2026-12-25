# Sources: the big toys (Playroom)

Every file here is synthesised in code, from nothing: `node assets_src/sfx/dangers/playthings.mjs` rebuilds all seven
(seeded arithmetic; ffmpeg only encodes the samples to mono Ogg Vorbis). No recording, no service.

All play as the mix's "effect" category (Effects bus). `tests/test_puzzle_sounds.gd` measures them as the game plays them:
no clipping or clicks, never over the voice, heard about as far as the rules count them, and the Minder heard through them.

- playthings_wind.ogg: a big key turned, a 1.2 s loop; the game plays it higher as the stage fills (0.8 to 1.1).
- playthings_let_go.ogg: the key let go too soon: the pawl catches, the spring sags (0.55 s).
- playthings_bar.ogg: a chime's bar, one note; the four bars are 0.5, 0.595, 0.707 and 0.841 of its speed (0.8 s).
- playthings_wrong.ogg: a wrong note: all four bars knocked and stopped at once (0.6 s).
- playthings_tick.ogg: the marble through one turning piece, higher at each (0.22 s).
- playthings_clatter.ogg: the marble fallen into the tin tray (0.95 s).
- playthings_bell.ogg: the marble's brass bell, three strokes (1.5 s).
