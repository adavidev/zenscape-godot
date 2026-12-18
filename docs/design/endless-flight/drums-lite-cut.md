# Simplified D foot library

Run `python3 tools/blender.py run art/blender/coast/cut_crag.py` to rebuild `assets/models/crag_coast_cut.json`. The script collapses two copies of each premium Blender sculpt, splits normals at the original 0.26 radian threshold and copies D's 17 flight sections. The wheel collider follows the new near triangles.

One copy of each of the four templates totals 1,554 near and 604 distant triangles, down from 6,142 and 1,350. The largest measured near vertex-to-surface distance in either direction was 0.0467 Blender units before height normalization.

Repeat export, manifold, self-intersection, welded edge, finite data and slice checks passed. Headless import and the 400-frame Stunt Park D smoke passed. Trunk handles selection, in-game checks and stills. No known test regressions.
