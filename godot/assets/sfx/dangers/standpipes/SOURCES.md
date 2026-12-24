# Sources: the standpipes (Arboretum)

Every file here is synthesised in code, from nothing: `node assets_src/sfx/dangers/standpipes.mjs` rebuilds all eleven,
byte for byte (seeded arithmetic; ffmpeg only encodes the samples to mono Ogg Vorbis). No recording, no service.

Loudness (the script prints it, by the game's own measure in client/dangers/kind_view.gd; V = the voice, -16.1). All play
as the mix's "effect" category (Effects bus, max_db 0); the game's test (test_standpipes_view, test_the_sounds) holds each
inside the effect band and at least 3 dB under the voice.

- standpipe_low.ogg, standpipe_middle.ogg, standpipe_high.ogg: synthesised in code. A tap tried: a soft breathy note, 175, 294 and 494 Hz (1.3 s, V-4.4).
- standpipe_whistle_low.ogg, standpipe_whistle_middle.ogg, standpipe_whistle_high.ogg: synthesised in code. A valve opened: the same three notes as a steam whistle, heard across the garden (2.6 s, V-3.5).
- standpipe_shriek_0.ogg, standpipe_shriek_1.ogg, standpipe_shriek_2.ogg: synthesised in code. A wrong valve: a sour wavering chord for each pipe, by its place and not its note (1.6 s, V-3.5).
- standpipe_knock.ogg: synthesised in code. A shut pipe settling: two dull knocks, the same file for all three (0.75 s, V-6.5).
- standpipe_run.ogg: synthesised in code. Water running out of an open pipe, the same file for all three (3 s loop, V-8.4).
