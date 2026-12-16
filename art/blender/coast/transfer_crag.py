"""Bake the premium coastal stone's split normals and local visibility onto both LODs.

python3 tools/blender.py run art/blender/coast/transfer_crag.py -- \
    assets/models/crag_coast.json assets/models/crag_coast_transfer.json
"""
import json
import math
from pathlib import Path
import sys

from mathutils import Vector, geometry
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[3]
SOURCE = ROOT / "assets/models/crag_coast.json"
RADIUS = .18  # About a tenth of the original stone width, before instance scaling.


def hemisphere(count):
    # Golden angle on a disk lifted onto a cosine-weighted hemisphere.
    for i in range(count):
        a = i * math.pi * (3 - math.sqrt(5))
        t = (i + .5) / count
        yield Vector((math.sqrt(t)*math.cos(a), math.sqrt(t)*math.sin(a), math.sqrt(1-t)))


RAYS = list(hemisphere(96))


def visibility(tree, point, normal):
    origin = point + normal * .00025
    rotation = normal.to_track_quat('Z', 'Y')
    blocked = 0.
    for ray in RAYS:
        distance = tree.ray_cast(origin, rotation @ ray, RADIUS)[3]
        if distance is not None:
            blocked += (1 - distance/RADIUS)**2
    return round(1 - blocked/len(RAYS), 4)


def triples(values):
    return [values[i:i+3] for i in range(0, len(values), 3)]


def transfer(source, target):
    # rock_kit normalizes Y to unit height, storing the original height on
    # the flat base's downward normal. Work in the sculpt's proportions.
    height = -min(source["normals"][1::3])
    points = [Vector((x, y*height, z)) for x, y, z in triples(source["vertices"])]
    normals = [Vector((x, y/height, z)).normalized() for x, y, z in triples(source["normals"])]
    # Convert clockwise Godot triangles to outward-facing BVH normals.
    faces = [f[::-1] for f in triples(source["indices"])]
    tree = BVHTree.FromPolygons(points, faces, all_triangles=True)
    baked, ao = [], []
    identical = source["indices"] == target["indices"] and source["vertices"] == target["vertices"]
    retain = set(source["indices"]) if identical else set()
    assert len(target["vertices"]) == len(target["normals"])
    for i, (p, n) in enumerate(zip(triples(target["vertices"]), triples(target["normals"]))):
        pos = Vector((p[0], p[1]*height, p[2]))
        axis = Vector((n[0], n[1]/height, n[2])).normalized()
        # At a split corner several source faces are equally close. Pick
        # the one matching this side of the crease, even across a bevel.
        distance = tree.find_nearest(pos)[3]
        hits = tree.find_nearest_range(pos, distance + .035)
        q, face_n, index, _ = min(hits, key=lambda h: (h[3] + .06*(1-axis.dot(h[1])), h[2]))
        a, b, c = faces[index]
        centre = (points[a] + points[b] + points[c]) / 3
        inset = (centre - q).normalized() * min(.006, (centre-q).length * .4)
        ao.append(visibility(tree, q + inset, face_n))
        if i in retain:
            baked.extend(n)
            continue

        projected = geometry.barycentric_transform(
            q, points[a], points[b], points[c], normals[a], normals[b], normals[c]).normalized()
        # Suppress transfers across incompatible faces and distant gaps.
        weight = max(0., min(.85, (axis.dot(projected) - .55)*2.5))
        weight *= max(0., 1 - distance/RADIUS)
        out = axis.lerp(projected, weight).normalized()
        assert out.dot(axis) > .9
        baked.extend(round(v, 5) for v in (out.x, out.y*height, out.z))
    target["normals"] = baked
    target["ao"] = ao
    return ao


def main(input_file, output_file):
    original = json.loads(SOURCE.read_text())
    kit = json.loads(input_file.read_text())
    if output_file.resolve() in (SOURCE.resolve(), input_file.resolve()):
        raise ValueError("Choose a separate output for the baked kit")
    for name, target in kit.items():
        ao = transfer(original[name], target)
        print(name, len(ao), "visibility min/mean/max", min(ao), round(sum(ao)/len(ao), 4), max(ao))
    output_file.write_text(json.dumps(kit, separators=(",", ":"), allow_nan=False) + "\n")


if __name__ == "__main__":
    main(*(ROOT / arg for arg in sys.argv[sys.argv.index("--")+1:]))
