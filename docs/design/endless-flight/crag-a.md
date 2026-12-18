# Crag A geometry

Use `./run-stunt-park.command meadow --crag-a` for geometry or `--crag-c` with the weathering pass. Regenerate the two JSON libraries and editable `scratch/crag_kit.blend` with `python3 tools/blender.py run art/blender/coast/crag_kit.py`.

The two levels share the dipping break and chipped corners. Near meshes add narrow ledges, smaller splits, chamfers and split normals. Placement transforms are unchanged. Near triangles and 17 baked cross-sections feed collisions. Procedural meshes such as the Drums grass caps and inner Skylight vault keep their existing geometry.

One copy of each of ten templates totals 15,332 near triangles and 3,390 far, up from 4,558 and 2,474. These are library counts. Blender checked manifold edges and self-intersections. Exported indices, welded edge pairing and sections passed. Headless import and Stunt Park A smoke passed for 400 frames. Trunk handles matched stills and flight checks. No known test breakage. No performance or full-suite run.
