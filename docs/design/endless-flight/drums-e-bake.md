# Drums E baked material

Launch `./run-stunt-park.command drums --crag-d --drums-bake`. The Drums banks receive private materials with `drums_bake` enabled and `crag_tex` bound to `assets/textures/drums_stone.png`. No vertices, indices or collision change.
Regenerate with `python3 tools/blender.py run tools/bake_drums_stone.py`. The seamless 1024² procedural height field supplies signed slopes, cavity visibility and curvature-weighted pigment. It projects across the two meshes at 76 m and adds 13.7 m flakes at close range. The existing sky bounce and tide response remain active.
Headless import, 400-frame Stunt Park smoke and eight active material checks passed, including neighboring rock isolation. Trunk handles matched captures and flight. No known test regressions. No GPU timing or full suite.
