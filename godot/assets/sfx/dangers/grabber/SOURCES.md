# The ceiling grabber's sounds (danger DG7)

Every file here is made from nothing by `assets_src/sfx/dangers/grabber.py` (plain synthesis with a fixed seed: sine
partials, filtered noise, decays; no recordings, no outside service). Each is a 16-bit mono WAV at 22.05 kHz whose
loudness is set in the file to the middle of its mix category's band (client/dangers/kind_view.gd BANDS, the game's
mix in assets/sfx/MIX.md), with its peak at or under -1.5 dBFS. Rebuild with `python assets_src/sfx/dangers/grabber.py`
from the repository root, then run the import. Played by `client/dangers/grabber_view.gd` from the lamp, through the
base's `play_cue` and `play_loop` (category in brackets); the four loops are set to loop in their `.import` files.

- hum.wav (room, 2 s loop): the bulb's filament buzz, 100 Hz and odd partials, a slow wobble, the odd crackle, and a thin glassy filament ping now and then (2.9 to 4.1 kHz) that no strip light makes. Heard as
  far as the record's hum reach (danger.grabber.hum_r).
- breathe.wav (room, 4 s loop, lifted 2.5 dB in its band): three dull wooden ticks of the reel as the cord pays out a hand's width, a faint creak, three as
  it takes up. In step with the cord's movement on screen.
- whirr.wav (effect): the reel let go, faster and higher, the bulb crackling, a clunk at the drop. The wake.
- clasp.wav (scare): a hollow enamel clang and a cloth thump. The take.
- creak.wav (effect, 3 s loop): the loaded cord, a slow stick-slip. While someone hangs.
- kick.wav (effect): the shade rattled by a hung player's kick.
- whoosh.wav (effect): air past the shade and a light clang. The lunge at nothing.
- clang.wav (scare): a loud bright clang with a long ring. The miss on the last player standing.
- rasp.wav (effect, 1.2 s loop): short gritty strokes. While a crewmate cuts the cord.
- snap.wav (effect): a low twang as the cord parts, the shade crashing to the floor, the bulb's glass, a rattle.
- let_go.wav (effect): the reel running out, then a body landing.
- rearm.wav (effect): the reel winding the cord back up after a lunge, quickening ticks, a stop clunk, the buzz back.
