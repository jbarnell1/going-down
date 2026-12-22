# The prison's cells and shop

Eight pieces modelled from numbers with the Clinic's kit (`../clinic/kit.py`): the bunk with its bedding, the locker,
the washstand, the shelf (with the towel), and for the shop one window's width of counter, the goods, the card files and
a stool.

```
"$BLENDER" --background --factory-startup --python-exit-code 1 --python assets_src/blender/prison/build_prison.py
```

About two minutes. Options as in `../clinic/README.md`. Then run `node godot/tools/godot.mjs import`.

What the game depends on, checked by `godot/tests/test_prison_models.gd`:

- The four cell pieces share one frame, the cell's, and hang from one point; three cells are mirror images, drawn with
  the mirrored mesh (`client/model_batch.gd`).
- The mattress is under the sleeper, the locker's door is where F opens the cabinet, and what lies on the bed or hangs
  on the wall is where `client/prison_dress.gd` records it: move one and the other must follow.
- The counter is 1.965 m wide, its customer face on the glass line, its top at 1.06 m; nothing but its bars stands before
  the glass. The goods on the shelves are what the shop sells.
- No two faces that look the same way lie within a millimetre of one plane (`prop_prison`): each part's hidden back and
  end is sunk to its own depth.
