# The Clinic's furniture

Nine pieces modelled from numbers: no source models, no pictures. `kit.py` has the shapes (tubes, pressed fronts,
castors, cushions), the paints and the bake; `build_clinic.py` has the pieces.

```
"$BLENDER" --background --factory-startup --python-exit-code 1 --python assets_src/blender/clinic/build_clinic.py
```

About six minutes for all nine. After `--`: `--only gurney,wheelchair` for some of them, `--draft --shots DIR` for quick
pictures without the bake (it writes no model). Then run `node godot/tools/godot.mjs import`.

What the game depends on, checked by `godot/tests/test_clinic_models.gd`:

- Each piece keeps its footprint in `godot/sim/furniture.gd` (the beds and cabinets: `client/annex_view.gd` hide_boxes).
- The three pieces a search opens have a drawer where `client/search_view.gd` draws one pulled out, and flat tops.
- The bed is open to the floor between its legs. The cabinet's slats leave a gap at eye height, 1.47 to 1.52 m, and the
  frames that meet in the middle of its doors are thin: they stand right in front of the player's eyes.

The unused parts of each picture are filled with the nearest colour. Left black, they show as dark specks at a distance.
