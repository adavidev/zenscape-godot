# Western Isles rock study

Budget and iteration cap use the skill's defaults. Keep production defaults at bd97b18f. Test Stunt Park via studies/endless_flight.tscn with --no-title and seed 1.

- Lane A owns the Blender kit and geometry selection for --crag-a and --crag-c. Bake a more detailed reusable kit with chipped and fractured silhouettes and face relief, sensible distance levels, preserved placements and verified collision. Keep the current material interface.
- Lane B owns weathering and material selection for --crag-b and --crag-c. Add scale-aware rock relief, strata, contact darkening and localized coastal weathering that works on both libraries. Keep geometry and collision unchanged.
- Each lane imports and smokes headlessly and records checks and touched files. Trunk owns all rendered windows, the four matched variants, flight checks and integration. Compare the same wide, low and close views of Last Meadow, Split Headland, the Drums and the Skylight. Review against the existing landscape art. No benchmarks or full suite.
