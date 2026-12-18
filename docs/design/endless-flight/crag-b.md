# Coastal weathering

Run `./run-stunt-park.command split --crag-b` for material only. The combined `--crag-c` uses the same Stunt Park ground parameters with the new kit.
Rebuild the packed 1024² slope, crevice and mineral texture with `python3 tools/bake_crag.py` using NumPy. Keep the import settings for mipmaps and linear alpha data.
The cliff shader samples it in world space at 53 m and 9.7 m, adds baked CUSTOM3 recesses, olive shelf lichen and wetness above sea level, and fades toward the eastern mainland. The Drums retain their brine wash. Meshes and collision are unchanged.
Headless import, 400-frame smoke and eight launch checks on terrain and bare rock materials passed for B. No known test regressions. Trunk handles the matched renders and flight. GPU cost remains unmeasured.
