"""Build the optional Western Isles study via tools/blender.py run art/blender/coast/crag_kit.py.

Keep the production foot and roof axes. A second joint dips through each
piece and chips break away beside it. Both meshes retain this silhouette.
The near mesh opens smaller splits and exposes narrow ledges at the joins.
"""
import math
import random

import bmesh
import bpy
from mathutils import Vector

from fault_kit import CRAGS, ROOT, STONES, fractured, library, validate


def lip(rows, gap, rng, depth):
    """Cut back the bed under the upper lip. Let the seam die out round the side."""
    count = len(rows[0])
    phase = rng.uniform(0, math.tau)
    # Tilt the split as a plane across each face. Jittering each vertex
    # independently would shred the sides of the narrow existing joints.
    direction = Vector((math.cos(phase), math.sin(phase)))
    height = rng.uniform(.34, .65)
    new = [[], []]
    for a, b in zip(rows[gap], rows[gap + 1]):
        w = direction.dot(a.xy)
        meet = height + .16*w
        for row, t, retreat in zip(new, (meet-.105, meet+.045), (1, .035)):
            p = a.lerp(b, t)
            p.xy *= 1 - depth * retreat * min(1, max(.015, .52 + .55*w))
            row.append(p)
    rows[gap+1:gap+1] = new


def ribs(rows, rng, small, near):
    """Split long faces. Common corner breaks carry over the LOD switch."""
    bottom = rows[0]
    size = len(bottom)
    lengths = [(p-bottom[j-1]).length for j, p in enumerate(bottom)]
    broad = sorted(range(size), key=lengths.__getitem__, reverse=True)
    # Steep chips cut into the broadest corners, one edge on each flank.
    corners = {}
    for j in broad:
        if len(corners) == (1 if small else 2):
            break
        if (j-1)%size in corners or (j+1)%size in corners:
            continue
        corners[j] = (rng.uniform(.28, .83), rng.uniform(.19, .35))
    faults = {}
    if near:
        for j in broad:
            if j in corners or lengths[j] < .36:
                continue
            faults[j] = (rng.uniform(.30,.69),rng.uniform(.20,.84),
                         rng.uniform(.16,.38),rng.uniform(.07,.14),rng.choice((-1,1)))
            if len(faults) == (2 if small else 4):
                break

    height = max(p.z for p in rows[-1])
    for i, row in enumerate(rows):
        new = []
        for j, p in enumerate(row):
            a = row[j-1]
            z = p.z/height
            if j in corners:
                peak, width = corners[j]
                weight = max(.03, 1-abs(z-peak)/width)
                # Leave the original vertex at the spine. The shoulder in
                # front of it peels away as a flat triangular spall.
                u = a.lerp(p, .68 + .09*math.sin(10*z))
                u.xy *= 1 - .125*weight
                new.append(u)
            if j in faults:
                start, peak, span, cut, drift = faults[j]
                live = max(0, 1-abs(z-peak)/span)
                t = start + drift * (.09*math.sin(6*z) + .13*(z-.5))
                w = .042 + .12*live
                for offset, strength in ((-.61,.03),(0,1),(.39,.22)):
                    u = a.lerp(p, t+offset*w)
                    u.xy *= 1-(.007+cut*live)*strength
                    new.append(u)
            new.append(p)
        rows[i] = new


def sculpt(name, outline, profile, seed, near):
    base = fractured(name, outline, profile, seed, False)
    # Three extra rows in the production mesh carry its first tilted joint.
    n = len(profile)+3
    width = len(base.vertices)//n
    assert width*n == len(base.vertices)
    rows = [[base.vertices[i*width+j].co.copy() for j in range(width)] for i in range(n)]
    bpy.data.meshes.remove(base)
    spans = sorted(range(n-1), key=lambda i: sum(b.z-a.z for a,b in zip(rows[i], rows[i+1])), reverse=True)
    # Coast scree needs a different facet alignment to clear its shoulder.
    joint_seed = seed+1 if seed == 54 else seed
    rng = random.Random(1801+joint_seed)
    small = name.startswith("Scree")
    ribs(rows, rng, small, near)
    # Use independent randomness so the large overhang is identical on
    # both levels, even when the fine vertical cracks change.
    rng = random.Random(324+joint_seed)
    for rank in range(1 if not near else 3 if small else 4):
        gap = spans[rank]
        lip(rows, gap, rng, (.12 if small else .18) if rank == 0 else rng.uniform(.045,.095))
        for j in range(rank+1,len(spans)):
            if spans[j] > gap:
                spans[j] += 2
    bm = bmesh.new()
    prev = []
    for row in rows:
        verts = [bm.verts.new(v) for v in row]
        if prev:
            for j, v in enumerate(verts):
                bm.faces.new([prev[j-1], prev[j], v, verts[j-1]])
        else:
            bm.faces.new(verts[::-1])
        prev = verts
    bm.faces.new(prev)
    bm.normal_update()
    if near:
        edges = [e for e in bm.edges if e.calc_face_angle() > .84]
        bmesh.ops.bevel(bm, geom=edges, offset=.015, segments=1,
                        affect="EDGES", clamp_overlap=True)
        bm.normal_update()
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = e.calc_face_angle() < .26
    return validate(name, near, bm)


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    library(STONES, 51, "crag_coast.json", 0, sculpt)
    library(CRAGS, 630, "crag_meadow.json", 3, sculpt)
    (ROOT/"scratch").mkdir(exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"scratch/crag_kit.blend"))
