# The Groundskeeper, the Rigger and the Reactor's four, more ruined

Each time the deck of places comes round again, the residents look worse: as always on a first visit, worn on the second
(floors 8 to 14), wrecked on the third (15 to 21). For looks only. The skeletons, clips, sizes, sounds and rules are the
same, and the state follows from the floor's number alone. `godot/client/worn_figure.gd` puts it on; with its `ON` false
everyone looks as on a first visit, everywhere.

## Building

From this folder, with the Blender named in the repository's notes on art:

    blender -b --factory-startup -t 4 --python-exit-code 1 --python build_keeper.py
    blender -b --factory-startup -t 4 --python-exit-code 1 --python build_rigger.py
    blender -b --factory-startup -t 4 --python-exit-code 1 --python build_crew.py

Then the import (`node godot/tools/godot.mjs import`). Each script reads the figure's own model and never writes it. Into
`godot/assets/entities/worn/` it writes:

- `<figure>_worn.glb`: the figure's skeleton without clips, and one mesh of new parts for each state, painted corner by
  corner. The numbers in the file are the colours as they are shown on the screen (sRGB), although the format calls for
  linear ones. The game's renderer (Compatibility) uses a corner's colour as it uses a colour that is already shown, so a
  linear one is darkened twice and the parts come out nearly black. Blender and other viewers show these files too pale;
- `<figure>_<state>.webp`: the figure's own painted skin, worn, with what is gone cut out of it (alpha).

The pictures are imported as WebP with quality 0.82 and mipmaps, and "detect 3D" is off.

`kit.py` holds what the three share. `Canvas` knows for every dot of a skin where on the body it lies, so that paint and
holes are written as functions of a place in metres. `Grow` makes the parts and gives every corner its bones.

## What has to hold

- Every part hangs on bones by their names. No part knows a clip or a pose. When a bone that the parts need is not there,
  nothing is hung and nothing is cut, and the figure looks as ever.
- A line that ends on the body ends inside it and moves as the skin there does, or is made fast with turns that hide its
  end. Skin folds away from a joint, so nothing ends right at one.
- The Rigger's arms, hands and fingers keep their first skin, because the arm that he pays out goes on from them.
- The Reactor's floor has no triangle to spare. The four's new parts may be no more than the triangles that lie wholly in
  what is cut away, which `worn_figure.gd` leaves out (`trimmed`).
- The four's numbers, and every line of the drawings on their screens, stay readable.
- From 8 m the outline's area and the brightness stay within a tenth of the first state's. New rope or bandage darkens
  a figure: the skins are lifted a little to make up for it.
- The parts are drawn as the body is, by the same lamps, and their paint lies within a quarter of the body's. An engine
  without a window draws nothing, so look at them in the real renderer: a window, or a web export in a headless browser.

`godot/tests/test_wear_resident_b.gd` holds these, except how the ends of lines and the arms are done: look at those.
