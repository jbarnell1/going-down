# The trapdoor's sounds (DG8)

No sound files of its own. Every sound is made from arithmetic in `client/dangers/trapdoor_view.gd` when first
played, from a fixed seed, so it is the same on every screen and rebuilds from nothing:

- `hiss`: the draught. Four seconds of filtered noise swelling slowly, a low hollow resonance round 340 Hz and a few
  grit ticks, crossfaded so it loops without a seam.
- `creak_soft`: a short dry creak (stick-slip pulses ringing three wood resonances). The Playroom's is lower and
  softer (`net_creak`).
- `crack`: a long loud creak, splinter ticks and grit pouring for about a second.
- `give`: a snap, boards going, a low thud, a hinge bang and debris. The Playroom's is a tear (`rip`).
- `sag`: a deep groan and a thump (it holds).
- `pull`: a scrape and a thump. `fall`: falling air, then a heavy thud.

It also plays three of the game's own files, unchanged (their sources are in `assets/sfx/SOURCES.md`):

- `assets/sfx/clinic/drip.ogg`: under the Clinic's patch, on the floor below.
- `assets/sfx/playroom/net_flap.ogg`: under the Playroom's crack and tear.
- `assets/sfx/player/breath_winded.ogg`: the hanging player's own breath, on their screen only.
