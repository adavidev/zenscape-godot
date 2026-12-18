# Terrain material default

Run `python3 tools/play.py -- --no-title`. Add `--no-terrain-materials` for the previous look. The default adds procedural rock beds, green and straw patches, and wet sand and gravel variation. Geometry and water are unchanged.

For matched stills run the command below, then change before to after and remove `--no-terrain-materials`.

```
python3 tools/drive.py tools/harness/look_views.gd --rendered --timeout 100 -- --out=scratch/terrain_materials/before --hold=90 --views=rock,cruise,coast --scene-args --no-title --preset=full --grass-level=ultra --render-scale=1 --dynamic-res=0 --mac-trades=0 --msaa=8 --screen-aa=smaa --ssao=1 --shadow-size=16384 --cloud-full-res --valley-mist-res=full --seed=1 --day=0 --no-terrain-materials
```

Headless import and 400-frame smoke passed. Inspected all three pairs. No known broken tests. Flight performance and transitions in motion remain unchecked.
