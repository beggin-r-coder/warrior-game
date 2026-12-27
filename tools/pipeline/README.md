# Character pipeline

Turns the Tripo exports into the game-ready `game/characters/*.glb`. Needs `pip install bpy numpy scipy pillow` (Python 3.13).

`WORK/dl/` holds `warrior.glb`, `warrior_rigged.glb`, `enemy1.glb`; copy the scripts into `WORK/work/` and put
`UAL1_Standard_RM.glb` / `UAL2_Standard_RM.glb` (Quaternius, CC0) there as `ual1.glb` / `ual2.glb`.

1. `prep1.py` welds and decimates the 5M-triangle meshes (prince 45k, raider 38k) and extracts textures.
2. `dump.py WORK/work` transfers high-poly normals, dumps meshes, skeleton and weights to `.npz`.
3. `build.py WORK/work OUT` fits the skeleton to each mesh, transfers skin weights, adds skirt bones,
   retargets the clips (foot IK, root motion on `Root`) and writes the GLBs.
4. `sfx.py OUT` and `tex.py OUT` synthesise the audio and the floor / wall textures.
