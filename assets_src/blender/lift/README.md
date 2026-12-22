# The lift car's fittings

Seven pieces screwed to the car's walls and ceiling, modelled from numbers with the Clinic's kit (`../clinic/kit.py`):
the two screens' cases and their cables, the announcer's loudspeaker, the panel round the hold button, the ceiling
light's frame and louvres, a roof hatch, and the side rails' brackets and ends.

```
"$BLENDER" --background --factory-startup --python-exit-code 1 --python assets_src/blender/lift/build_lift.py
```

About two minutes. Options as in `../clinic/README.md`. Then run `node godot/tools/godot.mjs import`.

They are looks only, and only for the game's 4 m car: the Ward's narrow car keeps its drawn parts (`client/lift.gd`
`fitted`). `godot/tests/test_lift_look.gd` holds them inside the car, on their walls the right way round, and out of
the space in front of the screens, the notices, the hold button, the indicator and the floor paint. The screens' sizes
at the top of `build_lift.py` are `client/lift.gd`'s: change one and change the other.

No two faces that look the same way may lie within a millimetre of one plane (they flicker; `prop_prison` measures the
whole car), hidden backs included: sink each part's back to a depth of its own.
