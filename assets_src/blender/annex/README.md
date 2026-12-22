# The Annex's furniture

Seventeen pieces of one worn 1980s office, modelled from numbers with the Clinic's kit (`../clinic/kit.py`: shapes,
paints, bake), and three of them a second time as a search leaves them (`filing_open`, `copier_open`, `boxes_open`).

```
"$BLENDER" --background --factory-startup --python-exit-code 1 --python assets_src/blender/annex/build_annex.py
```

About five minutes for all twenty. After `--`: `--only desk,copier` for some of them, `--draft --shots DIR` for quick
pictures without the bake (it writes no model). Then run `node godot/tools/godot.mjs import`. They go to
`godot/assets/props/annex/`; the bench and the planter are also the Clinic's.

What the game depends on, checked by `godot/tests/test_annex_models.gd`:

- Each piece covers the floor of the boxes it stands in for (`client/annex_view.gd` catalogue, hide_boxes). Those boxes
  stay as the piece's measure; only the drawing changed. The front is Godot's -Z: draw it at -Y here, `done` turns it.
- What stands on a top is modelled where `client/annex_dress.gd` `tops` records it. Its x is -X here and its z is Y.
  Move one and the other must follow.
- The desk's kneehole, the space under the meeting table and the cabinet's slats at eye height stay open.
- A hide's back stands on the wall's middle line and the wall is drawn 14 cm thick, so its last 7 cm are inside the wall:
  the back you see must be in front of that.
- Paints named in `kit.GLOWS` give off light: a screen, the copier's lamp and glass. That is written in the vertex
  colours' alpha, which `client/annex_shade.gdshader` reads.
- No raised lines thinner than about 1 cm: from a few metres they break up into dashes that crawl as you walk.
