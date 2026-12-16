# Rock geometry comparison

Stunt Park loads both fractured CoastKit libraries with the slate material by default. Use `--rock-light-b` for the geometry alone or `--rock-light-original` for the original kit and material. All CoastKit placements use these templates when enabled, including the brow around the Skylight. The procedural cave interior is separate.

Run `python3 tools/blender.py run art/blender/coast/fault_kit.py` to rebuild both JSON assets and the editable `scratch/fault_kit.blend`. Broad cuts carry into the far level. The near geometry supplies the bevels, split normals, collision triangles and seventeen sections per piece. The existing rock shading bake reads the new geometry.

The bake checks manifold edges and triangle intersections. Headless import and Stunt Park smoke passed. Matched stills and the flight check are coordinated on the trunk. Frame cost was not measured.
