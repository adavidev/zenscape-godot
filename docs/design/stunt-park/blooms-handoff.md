# Hidden Lake wildflowers

Run `./run-stunt-park.command hidden-lawn` for the meadow, `hidden-land` for the approach or `hidden` for the lake. The local comparison is in `scratch/blooms/index.html`. The plane in the flight still is posed. All ten views match camera, field of view and morning light.

The previous limit was 32 line segments shared by all authored flower fields in the world. A winding drift takes one segment per pair of consecutive points. EndlessPatch now indexes the segments by tile in authoring order. The native grower and the distant ground shader consume the same lists. Six new drifts add 15 segments along the lake meadow, leaving the central landing line open. Of 2,208 tiles in this layout, 41 have candidates and the busiest has 17. Heavy overlap still costs more.

Rebuild local native kernels with `tools/build_native_kernels.py` (grass version 9). Mac debug and release rebuilt here. Older versions fall back to script for this layout. Windows unverified.

Headless import and 400-frame smoke checks passed for Stunt Park and standalone Nahanni. Scratch checks passed for flight, landing and takeoff, flowers disabled, 9,737 lookups up to 522 segments, and full-scan equivalence over 15,924 flowers in ten cells. Inspected rendered comparisons at Full. No known broken tests. No full suite or frame timing run.
