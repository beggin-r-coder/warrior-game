# Character pipeline

Turns the Tripo exports into the game-ready `game/characters/*.glb`. Needs `pip install bpy numpy scipy pillow` (Python 3.13).

`WORK/dl/` holds `warrior.glb`, `warrior_rigged.glb`, `enemy1.glb`; copy the scripts into `WORK/work/` and put
`UAL1_Standard_RM.glb` / `UAL2_Standard_RM.glb` (Quaternius, CC0) there as `ual1.glb` / `ual2.glb`.

1. `prep1.py` welds and decimates the 5M-triangle meshes (prince 45k, raider 38k) and extracts textures.
2. `dump.py WORK/work` transfers high-poly normals, dumps meshes, skeleton and weights to `.npz`.
3. Put the motion capture in `WORK/mocap/` (or set `MOCAP`): `cmuB/*.bvh` from the CMU database
   (github.com/una-dinosauria/cmu-mocap), `accad/` and `pxcmu/` from github.com/fr4j4/pixel-series-mocap, and
   `style100/` from that repo's `clips-100style-v1` release. `mocap.py` reads both formats, `bake.py` retargets
   (calibration, foot locking, root motion), `clips.py` picks the takes, cuts loops and shapes the sword arcs.
4. `build.py WORK/work OUT` fits the skeleton to each mesh, transfers skin weights, corrects shoulders and build (`physique()`), adds skirt bones,
   bakes the clips (root motion on `Root`) and writes the GLBs.
5. `sfx.py OUT` and `tex.py OUT` synthesise the audio and the floor / wall textures.
