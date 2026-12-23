# The Hanging Ward homes' furniture (WH3, 2026-11-27)

| Game file | Source | Licence | Fetched |
| --- | --- | --- | --- |
| `range.glb`, `table.glb`, `dresser.glb`, `bed.glb`, `bath.glb`, `clock.glb`, `pram.glb` (each + `*_Image_0.webp`) | Generated with Meshy on the owner's paid plan, 21 Nov 2026 (the eight homes credits the owner approved) | the owner's (paid plan) | 2026-11-21 |
| `copper.glb`, `mangle.glb` (+ `*_Image_0.webp`) | One Meshy piece (a wash copper beside a mangle), same plan and date, cut in two at the gap between them | the owner's (paid plan) | 2026-11-21 |

Made small by `assets_src/blender/ward/build_ward_meshy.py`: joined, decimated to 4,000-6,000 triangles, centred
on the floor, colour cut to 1024 px (imported lossy, as the Playroom's). The game fits each to its piece's rules box
(`client/ward/homes_dress.gd`). The rugs are built in code from the Ward's own CC0 photographs.

The plain pieces (armchair, hearth, drawers, cabinet, sideboard, shelf, sink, toilet, hooks, desk, lockers, workbench,
tool_wall, coal_bin, drying_rack, under_stair, wardrobe, wardrobe_wide), the wall pictures (`picture_*`, scenes and all)
and the crockery shelves (china_a, china_b) are made from numbers by
`assets_src/blender/ward/build_ward.py`: no source models and no pictures.
