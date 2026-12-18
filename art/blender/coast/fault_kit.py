"""python3 tools/blender.py run art/blender/coast/fault_kit.py

Cut the existing normalized templates inwards. Staggered, tapering joints
cross the tilted bedding. Leave more intact faces on the fallen stones.
Both index levels share those major silhouettes. Only the near cut has
the chipped chamfers. Keep the original foot, height and placement axes.
"""
import json
import math
import random

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from rock_kit import ROOT, STONES, bake, make
from meadow_kit import CRAGS


def fractured(name, outline, profile, seed, near):
    # Start with the exact unbevelled source, including its tilted beds.
    base = make(name, outline, profile, seed, bevel=0)
    count = len(outline)
    rows = [[base.vertices[i*count+j].co.copy() for j in range(count)]
            for i in range(len(profile))]
    # At the sheared upper lip the tilted penultimate bed can rise
    # above the cap. Leave room for the chamfer under its lowest cut.
    ceiling = min(p.z for p in rows[-1])
    for row in reversed(rows[1:-1]):
        ceiling -= .095
        for p in row:
            p.z = min(p.z, ceiling)
    rng = random.Random(seed+725)
    small = name.startswith("Scree")
    # Insert a dipping joint into one of the broader existing faces.
    # The seam vanishes around the far side, preserving large planes.
    spans = sorted(range(len(profile)-1),
                   key=lambda i: profile[i+1][0]-profile[i][0], reverse=True)
    at = rng.choice(spans[:2])
    phase = rng.uniform(0, math.tau)
    depth = .14 if small else .24
    extra = [[], [], []]
    for j, (a, b) in enumerate(zip(rows[at], rows[at+1])):
        w = math.cos(math.tau*j/count-phase)
        dip = .48 + .18*w + rng.uniform(-.04,.04)
        for layer, (t, inset) in zip(extra, [(-.16, .18), (0, 1), (.12, .03)]):
            p = a.lerp(b, dip+t)
            p.xy *= 1-depth*inset*max(.05,.55+.55*w)
            layer.append(p)
    rows[at+1:at+1] = extra

    # Give one face a dominant joint and let smaller cracks die at a bed.
    # A fallen shard already has an exposed break across its whole shoulder.
    limit = 0 if name == "ScreeShard" else 1 if small else 2 + (seed % 2)
    edges = sorted(range(count), key=lambda j: (rows[0][j]-rows[0][j-1]).length,
                   reverse=True)
    seams = {}
    for j in edges:
        if len(seams) == limit:
            break
        if (j-1)%count in seams or (j+1)%count in seams:
            continue
        major = not seams and not small
        # Height in the original profile, independent of the extra shelf rings.
        peak = rng.uniform(.35, .75) if major else rng.choice((.24, .56, .83))
        span = rng.uniform(.47, .64) if major else rng.uniform(.21, .38)
        cut = rng.uniform(.15, .23) if major else rng.uniform(.085, .145)
        drift = rng.choice((-1, 1)) * rng.uniform(.33, .68)
        seams[j] = (peak, span, cut, drift, rng.uniform(.31, .69), rng.uniform(.3, .7))

    bm = bmesh.new()
    prev = []
    for row in rows:
        ring = []
        center = sum(row, Vector())/count
        for j, p in enumerate(row):
            if j in seams:
                peak, span, cut, drift, start, bias = seams[j]
                a = row[j-1]
                h = (p.z+a.z)*.5 / (1.6 if small else 4.0)
                # Turn at the widest part of the joint, then pinch out.
                delta = h-peak
                mid = start + drift * (delta if delta < 0 else -.48*delta)
                mid = max(.235, min(.765, mid + rng.uniform(-.036, .036)))
                opening = max(0, 1-abs(delta)/span)
                width = .115 + .21*opening
                # Keep a shallow facet beyond the break so caps never have
                # collinear corners and each ring retains the same topology.
                retreat = .009 + cut * opening
                for t, inset in ((-width*bias, .05), (0, 1), (width*(1-bias), .24)):
                    q = a.lerp(p, mid+t)
                    q.xy = q.xy.lerp(center.xy, inset*retreat)
                    ring.append(bm.verts.new(q))
            ring.append(bm.verts.new(p))
        if prev:
            for j, v in enumerate(ring):
                bm.faces.new([prev[j-1], prev[j], v, ring[j-1]])
        else:
            bm.faces.new(ring[::-1])
        prev = ring
    bm.faces.new(prev)
    bm.normal_update()
    if near:
        edges = [e for e in bm.edges if e.calc_face_angle() > .86]
        bmesh.ops.bevel(bm, geom=edges, offset=.022, segments=1,
                        affect="EDGES", clamp_overlap=True)
        bm.normal_update()
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = e.calc_face_angle() < .32
    bpy.data.meshes.remove(base)
    return validate(name, near, bm)


def validate(name, near, bm):
    assert all(e.is_manifold and e.is_contiguous for e in bm.edges)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    assert not mesh.validate()
    mesh.calc_loop_triangles()
    faces = [tri.vertices[:] for tri in mesh.loop_triangles]
    tree = BVHTree.FromPolygons([v.co for v in mesh.vertices], faces, all_triangles=True)
    collisions = [(a,b) for a,b in tree.overlap(tree)
                  if a < b and not set(faces[a]).intersection(faces[b])]
    assert not collisions, (name, near, collisions)
    return mesh


def library(source, start, file_name, y, sculpt=fractured):
    kit = {}
    for i, (name, args) in enumerate(source.items()):
        mesh = sculpt(name, *args, start+i, True)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.location = (i*3, y, 0)
        data = bake(mesh)
        low = sculpt(name, *args, start+i, False)
        distant = bake(low)
        bpy.data.meshes.remove(low)
        offset = len(data["vertices"])//3
        data["far"] = [offset+j for j in distant["indices"]]
        for attr in ("vertices", "normals"):
            data[attr].extend(distant[attr])
        kit[name] = data
        print(name, len(data["indices"])//3, len(data["far"])//3)
    (ROOT/"assets/models"/file_name).write_text(json.dumps(kit, separators=(",", ":"))+"\n")


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    library(STONES, 51, "fault_coast.json", 0)
    library(CRAGS, 630, "fault_crags.json", 3)
    (ROOT/"scratch").mkdir(exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"scratch/fault_kit.blend"))
