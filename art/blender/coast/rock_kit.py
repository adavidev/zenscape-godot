"""python3 tools/blender.py run art/blender/coast/rock_kit.py

Bake four normalized coastal rocks. The game streams the indexed meshes and
horizontal hulls directly on a worker, without instantiating Blender scenes.
The editable Blender library is regenerated in scratch on every run.
"""
from pathlib import Path
import json
import math
import random

import bmesh
import bpy

ROOT = Path(__file__).resolve().parents[3]
# Profiles are height, two scales, two offsets. A bed can jut past the bed
# beneath it. The diagonal cut across the upper corner differs per piece.
STONES = {
    "Fin": (
        [(1,.28),(.55,.8),(-.36,1),(-.92,.62),(-.82,-.69),(-.14,-.97),(.2,-.75),(.83,-.81)],
        [(0,1,1,0,0),(.32,.92,.97,.04,0),(.62,.92,.83,.04,.05),(.89,.81,.78,-.03,.1),(1,.59,.53,-.16,.12)]),
    "Bed": (
        [(.89,.76),(.12,.91),(-.77,.89),(-1,.22),(-.89,-.79),(-.2,-.91),(.55,-.72),(1,-.36)],
        [(0,1,1,0,0),(.38,.96,.98,0,0),(.44,.78,.79,-.06,.04),(.48,.9,.91,-.01,.02),(.82,.89,.89,-.03,0),(1,.7,.64,.03,-.06)]),
    "Spur": (
        [(1,.2),(.65,.93),(-.53,.87),(-.84,.41),(-.91,-.42),(-.36,-.96),(.51,-.88),(.69,-.36)],
        [(0,1.05,1,0,0),(.27,1.03,.89,-.02,0),(.54,.84,.77,-.07,0),(.65,.67,.66,.08,.02),(.91,.64,.6,.13,.05),(1,.31,.44,.3,.07)]),
    "Scree": (
        [(.97,.42),(.32,.79),(-.22,1),(-.88,.58),(-.96,-.28),(-.6,-.79),(.53,-.96),(.95,-.64)],
        [(0,.87,.87,0,0),(.46,1,.96,0,0),(.78,.88,.9,-.04,.07),(1,.53,.54,-.22,.09)]),
}


def make(name, perimeter, profile, seed, bevel=.037):
    rng = random.Random(seed)
    bm = bmesh.new()
    prev = []
    height = 1.6 if name.startswith("Scree") else 4
    for i, (z, sx, sy, dx, dy) in enumerate(profile):
        ring = []
        for x, y in perimeter:
            m = rng.uniform(.94, 1.06)
            u, v = x*sx*m+dx, y*sy*m+dy
            # Tilt the strata together, shaving off a corner at the top.
            tilt = (x*.06-y*.036)*math.sin(math.pi*z) + rng.uniform(-.009,.009)
            if i == 0:
                tilt = 0
            elif i == len(profile)-1:
                tilt = -.038*(1+x) - .026*(1-y)
            ring.append(bm.verts.new((u, v, (z+tilt)*height)))
        if prev:
            for j in range(len(ring)):
                bm.faces.new([prev[j-1], prev[j], ring[j], ring[j-1]])
        else:
            bm.faces.new(ring[::-1])
        prev = ring
    bm.faces.new(prev)
    bm.normal_update()
    for f in bm.faces:
        f.smooth = True
    # A single chamfer on major breaks catches the light. Leave shallow
    # changes in the bed intact to avoid a grid of little bevels.
    edges = [e for e in bm.edges if e.calc_face_angle() > .54]
    if bevel:
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect="EDGES",
                    clamp_overlap=True)
    bm.normal_update()
    for edge in bm.edges:
        edge.smooth = edge.calc_face_angle() < .47
    assert all(e.is_manifold for e in bm.edges)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    return mesh


def bake(mesh):
    # Blender Z up to Godot Y up, clockwise faces. Split normals are stored
    # per corner on hard edges. Normalize the height for runtime scaling.
    mesh.calc_loop_triangles()
    height = max(v.co.z for v in mesh.vertices)
    verts, normals, indices, unique = [], [], [], {}
    for tri in mesh.loop_triangles:
        for k in reversed(tri.loops):
            vi = mesh.loops[k].vertex_index
            n = mesh.corner_normals[k].vector
            key = (vi, *[round(c, 4) for c in n])
            if key not in unique:
                unique[key] = len(unique)
                x, y, z = mesh.vertices[vi].co
                verts.extend(round(c, 5) for c in (x, z/height, -y))
                normals.extend(round(c, 5) for c in (n.x, n.z*height, -n.y))
            indices.append(unique[key])
    # Equal-height slices of the beveled mesh, for the flight solid.
    slices = []
    for i in range(17):
        z = min(.999, max(.001, i/16))*height
        points = []
        for e in mesh.edges:
            a, b = [mesh.vertices[k].co for k in e.vertices]
            if min(a.z,b.z) <= z < max(a.z,b.z):
                p = a.lerp(b,(z-a.z)/(b.z-a.z))
                points.append((p.x,-p.y))
        cx, cy = [sum(column)/len(column) for column in zip(*points)]
        points.sort(key=lambda p: math.atan2(p[1]-cy,p[0]-cx))
        slices.append([round(c,5) for pt in points for c in pt])
    return dict(vertices=verts,normals=normals,indices=indices,slices=slices)


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit = {}
    for i, (name, args) in enumerate(STONES.items()):
        mesh = make(name, *args, seed=51+i)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.location.x = i*3
        kit[name] = bake(mesh)
        print(name, len(mesh.loop_triangles), "triangles")
    (ROOT/"assets/models/coast_rocks.json").write_text(json.dumps(kit, separators=(",",":"))+"\n")
    (ROOT/"scratch").mkdir(exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"scratch/coast_rocks.blend"))
