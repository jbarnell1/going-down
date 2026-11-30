# Sources: the Hanging Ward's gusts

No files. Every gust sound is synthesised in code from arithmetic with a fixed seed when the floor is built
(client/dangers/gusts_view.gd), the same way client/sfx.gd makes its stand-ins. Nothing recorded, nothing from a
service, nothing from another game. Each is set to its category's loudness in the game's mix (assets/sfx/MIX.md,
client/dangers/kind_view.gd BANDS: no clipping, peak at most -1 dBFS) and plays at Sfx.BASE_DB on its category's bus;
tests/test_danger_gusts.gd measures every one.

- wind (2D, category effect, the Effects bus: a warning everyone must notice): one stream for the whole gust. The rise
  is low-passed noise whose cutoff sweeps 150 to 600 Hz and whose level climbs 10 dB, with a hollow resonant howl
  (180 to 330 Hz) riding on it and short damped 420 to 620 Hz rope ticks late in it; crossfaded over 0.4 s into the
  sway's roar (noise through a four-pole low-pass at 650 Hz, about 3 dB under the rise's crest) under a gusting
  tremolo, falling away over its last second; then a short tail. Nothing in it is loud above about 1.2 kHz. Its length follows the
  host's rise and sway.
- walkway (3D at each walkway's middle, category effect, heard within 30 m): from the rise's start, a knock of the
  boards now and then, thickening, and a faint clink of the lantern's chain late in the rise; in the sway, dense board
  knocks (a 200 to 500 Hz wooden body under a click low-passed at 1.8 kHz) swelling with each swing of the deck, and
  the chain's clink (short inharmonic partials at about 2.1, 3.4 and 5.7 kHz) at each end of its swing. No creak of a loaded line: that sound is the Rigger's alone.
- stumble (3D at the feet, category effect, heard within 30 m): two heavy board bangs (a 110 to 130 Hz thump, so small
  speakers carry it, and a woody crack under 2.5 kHz) and a body scuff.
- own stumble (2D, category player, the stumbler only): the bang close and a sharp breath in.
