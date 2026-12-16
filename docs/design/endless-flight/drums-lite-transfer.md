# Drums · D surface transfer

Rebuild B with `python3 tools/blender.py run art/blender/coast/transfer_crag.py -- assets/models/crag_coast.json assets/models/crag_coast_transfer.json`. For the combined study supply the cut library as input and a separate output. Each template must share the source name, orientation and normalized height.

Each split vertex samples D’s nearby high-detail triangles, favoring the matching side of a crease. Near normals stay exact on the full-resolution target. Both levels get local visibility in `ao` from 96 cosine-weighted rays, with 1 fully open. This measures crevices within each template before placement. Positions, indices and flight sections stay unchanged.

Verified repeat output, geometry identity, visibility range and a reduced target using fault_coast.json. Headless import and 400-frame D smoke passed. Trunk handles runtime selection, combined asset, renders and flight. No known test regressions.
