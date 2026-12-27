# Character pipeline

Turns the Tripo exports into the game-ready `game/characters/*.glb`. Needs `pip install bpy numpy scipy pillow` (Python 3.13).

`WORK/dl/` holds `persian.glb` (the prince: segmented and rigged), `enemy1.glb`, and the older `warrior.glb` / `warrior_rigged.glb` (skeleton and
weights for the enemy); copy the scripts into `WORK/work/` and put
`UAL1_Standard_RM.glb` / `UAL2_Standard_RM.glb` (Quaternius, CC0) there as `ual1.glb` / `ual2.glb`.

1. `prep1.py` welds and decimates the 5M-triangle meshes (prince 45k, raider 38k) and extracts textures.
2. `dump.py WORK/work` transfers high-poly normals, dumps meshes, skeleton and weights to `.npz`.
3. Put the motion capture in `WORK/mocap/` (or set `MOCAP`): `cmuB/*.bvh` from the CMU database
   (github.com/una-dinosauria/cmu-mocap), `accad/` and `pxcmu/` from github.com/fr4j4/pixel-series-mocap, and
   `style100/` from that repo's `clips-100style-v1` release. `mocap.py` reads both formats, `bake.py` retargets
   (calibration, foot locking, root motion), `clips.py` picks the takes, cuts loops and shapes the sword arcs.
   `persian.py WORK/dl/persian.glb WORK/work game/characters` reads the prince with his own weights and packs his 36 textures into one atlas.
4. `build.py WORK/work OUT` rigs the enemy (`fit`, `transfer`, `physique`), keeps the prince's own rig but corrects the shoulder pivots and
   makes neighbouring parts move together along their seams (`hero`), binds the skirt to a 14 x 5 grid of bones driven by `cloth.gd` (`skirt`),
   bakes the clips (root motion on `Root`) and writes the GLBs.
5. `sfx.py OUT` and `tex.py OUT` synthesise the audio and the floor / wall textures.
