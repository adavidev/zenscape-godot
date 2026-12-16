"""python3 tools/blender.py run art/blender/coast/meadow_kit.py

Paired cuts of each headland block. Drop the bevels in the distance while
preserving the tilted fault lines. Both cuts share one Godot vertex buffer.
"""
import json

import bpy
from rock_kit import ROOT, make, bake, STONES

# Long slant joint, split projecting nose, and broken double ledge.
CRAGS = {
    "Rake": (
        [(.99,.15),(.7,.83),(-.06,.91),(-.62,.84),(-1,.4),(-.96,-.3),
         (-.74,-.92),(-.12,-1),(.15,-.67),(.66,-.79),(.87,-.31)],
        [(0,1,1,0,0),(.26,1,.94,-.08,.01),(.42,.84,.78,.04,.12),
         (.49,.89,.86,-.04,.12),(.75,.9,.85,-.09,.07),
         (.91,.77,.75,-.05,.02),(1,.48,.61,.21,-.13)]),
    "Cleft": (
        [(.88,.44),(.26,.91),(-.28,.94),(-.89,.72),(-1,.28),(-.67,.09),
         (-.98,-.15),(-.91,-.56),(-.38,-1),(.34,-.91),(.88,-.6)],
        [(0,1.07,1,0,0),(.36,.96,.92,0,-.09),(.6,.78,.85,.1,-.06),
         (.67,.89,.88,.01,-.1),(.84,.85,.88,.09,-.06),
         (.96,.59,.68,.23,.04),(1,.42,.5,.24,.07)]),
    "Ledge": (
        [(1,.23),(.75,.72),(.36,.83),(-.37,.99),(-.95,.51),(-1,-.21),
         (-.67,-.71),(-.1,-.93),(.61,-.91),(.83,-.33)],
        [(0,1,1,0,0),(.22,1,.95,-.03,.03),(.34,.74,.78,.15,.1),
         (.39,.85,.89,.09,.12),(.64,.84,.85,.08,.13),(.71,.68,.68,.18,.01),
         (.78,.78,.79,.12,.03),(.93,.75,.72,.09,-.03),(1,.54,.52,.21,-.12)]),
    "Scree": STONES["Scree"],
    # Fallen beds. Keep the shoulder broad at sand height and pull
    # the crest toward one end, leaving a long face to catch the sun.
    "ScreeWedge": (
        [(.98,.3),(.57,.82),(-.39,.91),(-.91,.36),(-1,-.34),
         (-.41,-.9),(.6,-.7),(.95,-.35)],
        [(0,.92,.91,0,0),(.5,1,.94,0,0),(.7,.82,.8,-.1,.04),
         (1,.23,.42,-.55,.15)]),
    "ScreeShard": (
        [(1,.18),(.56,.83),(-.21,.96),(-.98,.38),(-.73,-.62),
         (-.12,-.94),(.9,-.41)],
        [(0,.88,.94,0,0),(.46,1,1,0,0),(.8,.63,.61,.22,-.13),
         (1,.38,.14,.37,-.31)]),
}

if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit = {}
    for i, (name, args) in enumerate(CRAGS.items()):
        mesh = make(name, *args, seed=630+i, bevel=.055)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.location.x = i*3
        piece = bake(mesh)
        distant = bake(make(name, *args, seed=630+i, bevel=0))
        offset = len(piece["vertices"]) // 3
        piece["far"] = [offset+j for j in distant["indices"]]
        for attr in ("vertices", "normals"):
            piece[attr].extend(distant[attr])
        kit[name] = piece
        print(name, len(piece["indices"])//3, len(piece["far"])//3)

    (ROOT/"assets/models/meadow_crags.json").write_text(json.dumps(kit, separators=(",",":"))+"\n")
    (ROOT/"scratch").mkdir(exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"scratch/meadow_crags.blend"))
