# The generating station's models

`build_station.py` makes the Reactor floor's control room and what stands on its landing from numbers (no source models,
no pictures), with the shapes and the baking in `../clinic/kit.py`. Run it from the checkout root with the command at the
top of the file; `--draft --shots DIR` makes pictures without baking, `--only a,b` a few pieces. A full bake takes about a
quarter of an hour.

- `board_gen`, `board_burnt`, `board_open`: switchboard bays that stand once in a run; `board_feed`, `board_rec`,
  `board_relay` take the other places in turn (`godot/client/station_floor_dress.gd` bay_kinds).
- `desk_plain`, `desk_call`: the control desk under the wired glass. `desk_plain` holds its two plain sections side by side
  in one picture, and the game puts a whole row together from the two halves in one mesh (`desk_mesh`); `desk_call` has the
  telephone.
- `cabinet`: the fuse cabinet. It keeps flat the places where the game draws its lettered plate, its stripes and its lamp,
  and its clips meet the fuse the game puts in them (`godot/client/station_view.gd` _cabinet).
- `turbine`: the stopped engine at the end of the hall, its great wheel toward the lift; it stays inside the box the rules
  keep for it. `crane`: the hall's crane over it, from runway to runway.
- `hook`, `card_slot`, `table`: the landing. The table's top is where the cassette lies.

Nothing on them glows or is a word: the marks are bars. A piece's front looks along Blender's -Y, the game's +Z.
`godot/tests/test_station_models.gd` and `test_station_floor_dress.gd` hold them to the rules.
