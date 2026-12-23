# The Arboretum's models

`build_garden.py` makes the garden's small landmarks, its hiding places and its storage from numbers (no source models,
no pictures), with the shapes and the baking in `../clinic/kit.py`. Run it from the checkout root with the command at
the top of the file; `--draft --shots DIR` makes pictures without baking, `--only a,b` a few pieces.

- `statue`, `fountain`, `sundial`, `sheds`, `bandstand`, `lodge`, `aviary`, `arch`: the landmarks, round the middle of
  the solid the rules block. The lodge's front keeps its middle clear: the game hangs a lantern there.
- `shed`, `shed_roof`, `bench`, `log`, `under`: the hides, round the spot a player crouches on. What the player looks out
  through (the crack between the doors, under the sacking, the split in the log, the missing skirt) is part of the model.
- `potting`, `seeds`, `chest`, `bin` and each one `_open`: the storage, closed and searched. Where a found slip lies on an
  open one is in `godot/client/search_view.gd` (MODEL_SLIPS).

A piece's front looks along Blender's -Y, the game's +Z. `godot/tests/test_garden_models.gd`,
`test_arboretum_dress.gd` and `test_hide_inside.gd` hold them to the rules.
