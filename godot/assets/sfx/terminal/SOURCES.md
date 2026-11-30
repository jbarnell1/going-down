# Sources: the lift's terminal (K2)

Every file here is synthesised in code, from nothing: `node assets_src/sfx/terminal/terminal.mjs` rebuilds all four
(seeded arithmetic; ffmpeg only encodes the samples to mono Ogg Vorbis). No recording, no service, no voice.

Loudness (the script prints it; ffmpeg ebur128, V = the voice, -16.1 LUFS). The hum is a bed on the Ambience bus,
which ducks while the announcer speaks; the other three play on the Effects bus. None goes through the announcer's
voice queue (client/terminal_view.gd plays them on its own players).
- terminal_hum: I -28.1 (V-12), TP -16.7. Played 2 dB under the voice's level while the car is held.
- terminal_chime: I -22.1 (V-6), TP -10.5. terminal_coins: I -22.2 (V-6.1), TP -3.0. terminal_debit: I -22.1 (V-6), TP -1.8.

- terminal_hum.ogg: synthesised in code. The car held in the shaft: the brake's mains hum and its harmonics, a faint
  whine, low air and the cables ticking now and then (6 s loop).
- terminal_chime.ogg: synthesised in code. The machine lighting up: one plain two-tone paging note, falling, and a relay
  click (1.1 s, once, when an offer opens).
- terminal_coins.ogg: synthesised in code. The coin counter adding up a made contract: a counter wheel ticking, coins
  into a steel tray, a clunk (1.7 s, once).
- terminal_debit.ogg: synthesised in code. The counter running back on a lost contract: slowing ticks falling in pitch
  and a dull thunk (1.4 s, once).
