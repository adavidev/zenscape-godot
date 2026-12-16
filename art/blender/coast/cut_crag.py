"""Regenerate the reduced Western Isles libraries via tools/blender.py run art/blender/coast/cut_crag.py."""
import json

import bmesh
import bpy
from mathutils.bvhtree import BVHTree

from crag_kit import CRAGS, ROOT, STONES, sculpt, validate
from rock_kit import bake


def simplify(obj, near, budget):
    # Start both levels from the same premium shape. Blender's quadric
    # collapse keeps breaks between planes ahead of bevels and shallow cuts.
    modifier = obj.modifiers.new("Reduce", 'DECIMATE')
    modifier.ratio = budget / len(obj.data.loop_triangles)
    modifier.use_collapse_triangulate = True
    deps = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    bm.from_mesh(obj.evaluated_get(deps).data)
    obj.modifiers.remove(modifier)
    # A collapse can move the buried sole a few millimetres. Restore
    # its origin before the kit exporter normalizes the roof to one.
    floor = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z -= floor
    bm.normal_update()
    for f in bm.faces:
        f.smooth = True
    for edge in bm.edges:
        edge.smooth = edge.calc_face_angle() < .26
    return validate(obj.name, near, bm)


def vertex_error(source, target):
    # Sample the two directions to catch lost chips and new protrusions.
    tree = BVHTree.FromPolygons([v.co for v in target.vertices],
                                [t.vertices[:] for t in target.loop_triangles],
                                all_triangles=True)
    return max(tree.find_nearest(v.co)[3] for v in source.vertices)


def reduce_kit(source, shapes, seed):
    kit = {}
    for i, (name, args) in enumerate(shapes.items()):
        mesh = sculpt(name, *args, seed + i, True)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        original = source[name]
        assert len(mesh.loop_triangles) * 3 == len(original["indices"])
        ratios = (("indices", .254), ("far", .45))
        data = dict(vertices=[], normals=[], slices=original["slices"])
        for level, fraction in ratios:
            budget = len(original[level]) // 3 * fraction
            low = simplify(obj, level == "indices", budget)
            piece = bake(low)
            offset = len(data["vertices"]) // 3
            data[level] = [offset + k for k in piece["indices"]]
            for attr in ("vertices", "normals"):
                data[attr].extend(piece[attr])
            error = max(vertex_error(mesh, low), vertex_error(low, mesh))
            print(name, level, len(original[level])//3, "->", len(data[level])//3,
                  "max vertex offset", round(error, 4))
            bpy.data.meshes.remove(low)
        kit[name] = data
        bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.meshes.remove(mesh)
    return kit


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    models = ROOT / "assets/models"
    for name, shapes, seed in (("coast", STONES, 51), ("meadow", CRAGS, 630)):
        source = json.loads((models / f"crag_{name}.json").read_text())
        result = reduce_kit(source, shapes, seed)
        (models / f"crag_{name}_cut.json").write_text(json.dumps(result, separators=(",", ":")) + "\n")
