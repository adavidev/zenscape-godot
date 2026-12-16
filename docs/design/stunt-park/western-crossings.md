# Western Isles crossings

Use `./run-stunt-park.command ravine` for the west entrance. Bank left around the first bluff, then right into the basin. Pass the low rock on its north side and line up with the eastern arch. Use `basin` for the reverse approach or `arch` for the southern crossing from the Last Meadow. The Windows launcher takes the same names.

The cuts in western_isles.gd replace the continuous ridge described in the first park handoff. The chart shows the terrain. The two overhangs are placed rock meshes with separate flight volumes. Three flight gates and one coastal rock bank moved onto dry land.

Headless import, 400-frame park smoke and three input flights passed, including the full west-to-east run at about 22 m above water. Local drivers and stills are in scratch/isles-review. Windows and the full suite were not run. No known existing test failures from this change.

## Default map

The normal launch opens the Western Isles. Stunt Park now has open water east of the islands. Its chart covers x = -1600 to 6400 and z = -100 to 7900. Rebake with `python3 tools/map_bake.py --park --step 8 --px 2040` and import headlessly. The dedicated `--world=nahanni` and `--world=doors` remain selectable.

The title meadow and terrain samples passed, including the former mainland. Both the default flight and the dedicated Nahanni ridge launch passed 400-frame smoke checks. The map overlay and the view east through the arch were inspected in game.
