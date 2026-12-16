"""The isle kit's bake (docs/design/isle-kit/spec-isle-kit-bake.md).

One piece of the code ruin kit, exported by Godot (tools/isle_kit/export.gd:
scratch/isle_kit/<id>/stone.bin, meta.json), cut down to a low-triangle
stone with the code stone's detail baked into two maps on it:

- <id>_colour.png: the stone's vertex colour (rgb sRGB: its block tones and
  the kit's baked occlusion; a the shelter, linear), as the code stone's
  shader reads COLOR.
- <id>_normal.png: the code stone's faceted faces (chips, joints, the
  ragged blocks the low stone smooths over) in the piece's own frame
  (Godot's axes, n * 0.5 + 0.5), so the far mesh shares it whatever its
  faces. Where the bake's ray met the stone from behind (narrow joints),
  the low stone's own normal.

and writes assets/models/isle_kit/<id>.glb with two meshes, <id> (near) and
<id>_far (the near cut down again, the same maps), no materials (the game
puts shaders/ruin_stone_baked.gdshader on them: scripts/isle_kit.gd), and
<id>.bake.json (the counts). The ivy is not here: it stays its own piece,
cards made in Godot (tools/isle_kit/ivy_cards.gd).

Run through tools/isle_kit.py, or alone:

    python tools/blender.py run art/blender/isle_kit/isle_kit_bake.py -- --id aqueduct_span_a --near 3000 --far 900

The silhouette stays geometry: the cut is a quadric collapse, so the
outline's corners (ragged tops, broken ends) are what it keeps longest.
Godot (x, y, z) = Blender (x, z, -y).
"""

import argparse
import json
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np

ROOT = Path(__file__).resolve().parents[3]
MODELS = ROOT / "assets" / "models" / "isle_kit"
SOURCE = ROOT / "scratch" / "isle_kit"


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--id", required=True)
    p.add_argument("--near", type=int, default=3000, help="the near stone's triangles")
    p.add_argument("--far", type=int, default=900, help="the far stone's triangles")
    p.add_argument("--tex", type=int, default=2048, help="the maps' size (px)")
    p.add_argument("--reach", type=float, default=0.15, help="how far the bake looks from the low stone (kit m)")
    p.add_argument("--voxel", type=float, default=0.08, help="the fused shell's voxel (kit m)")
    return p.parse_args(argv)


def clear():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)


def read_stone(src):
    meta = json.loads((src / "meta.json").read_text())
    n = meta["stone_tris"] * 3
    buf = np.fromfile(src / "stone.bin", dtype="<f4")
    v = buf[: n * 3].reshape(n, 3)
    nr = buf[n * 3: n * 6].reshape(n, 3)
    c = buf[n * 6: n * 10].reshape(n, 4)
    # Godot (x, y, z) -> Blender (x, -z, y).
    v = np.stack([v[:, 0], -v[:, 2], v[:, 1]], axis=1)
    nr = np.stack([nr[:, 0], -nr[:, 2], nr[:, 1]], axis=1)
    # Godot's front faces wind clockwise, Blender's counter-clockwise.
    turn = np.arange(n).reshape(-1, 3)[:, [0, 2, 1]].ravel()
    return meta, v[turn], nr[turn], c[turn]


def raw_mesh(name, v):
    n = len(v)
    me = bpy.data.meshes.new(name)
    me.vertices.add(n)
    me.vertices.foreach_set("co", v.ravel())
    tris = n // 3
    me.loops.add(n)
    me.loops.foreach_set("vertex_index", np.arange(n, dtype=np.int32))
    me.polygons.add(tris)
    me.polygons.foreach_set("loop_start", np.arange(0, n, 3, dtype=np.int32))
    me.update()
    return me


def high_mesh(name, v, nr, c):
    """The code stone as it is: its own faces, normals and colours."""
    me = raw_mesh(name, v)
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    col.data.foreach_set("color", c.ravel())
    me.normals_split_custom_set([tuple(x) for x in nr])
    me.validate()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def low_mesh(v, name, tris, voxel):
    """The stone as one shell: its blocks fused (a voxel remesh `voxel` m:
    the joints between them, narrower, close; the blocks' outline, the
    ragged tops and broken ends, stay), then cut to about `tris` triangles
    and faceted past 35 degrees. The blocks' own faces, joints and chips go
    into the maps."""
    me = raw_mesh(name, v)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bm.to_mesh(me)
    bm.free()
    m = ob.modifiers.new("fuse", "REMESH")
    m.mode = "VOXEL"
    m.voxel_size = voxel
    m.adaptivity = 0.0
    select_only(ob)
    bpy.ops.object.modifier_apply(modifier=m.name)
    print(f"ISLE_KIT {name}: fused shell {len(ob.data.polygons)} faces at {voxel} m")
    decimate(ob, tris)
    return ob


def decimate(ob, tris):
    have = sum(len(f.vertices) - 2 for f in ob.data.polygons)
    if have > tris * 1.02:
        m = ob.modifiers.new("cut", "DECIMATE")
        m.decimate_type = "COLLAPSE"
        m.ratio = tris / have
        m.use_collapse_triangulate = True
        select_only(ob)
        bpy.ops.object.modifier_apply(modifier=m.name)
    select_only(ob)
    bpy.ops.object.shade_smooth()
    me = ob.data
    me.set_sharp_from_angle(angle=np.radians(35.0))
    me.validate()
    return len(me.polygons)


def select_only(ob):
    for o in bpy.context.scene.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def unwrap(ob):
    select_only(ob)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=np.radians(60.0), island_margin=0.0015, area_weight=0.0, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(margin=0.0015, rotate=True, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")


def emission_material(name, what, image=None):
    """Light to bake: the high stone's colour ("rgb"), its alpha ("alpha")
    or its object-space normal ("normal", encoded n * 0.5 + 0.5), black
    where the bake's ray meets a face from behind (it started inside the
    stone, in a joint or under a chip: no answer there). With `image`, an
    image node made active as the bake's target (a self bake)."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    em = nt.nodes.new("ShaderNodeEmission")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    if what == "normal":
        enc = nt.nodes.new("ShaderNodeVectorMath")
        enc.operation = "MULTIPLY_ADD"
        nt.links.new(geo.outputs["Normal"], enc.inputs[0])
        enc.inputs[1].default_value = (0.5, 0.5, 0.5)
        enc.inputs[2].default_value = (0.5, 0.5, 0.5)
        value = enc.outputs["Vector"]
    else:
        attr = nt.nodes.new("ShaderNodeAttribute")
        attr.attribute_name = "Col"
        value = attr.outputs["Alpha" if what == "alpha" else "Color"]
    front = nt.nodes.new("ShaderNodeMath")
    front.operation = "SUBTRACT"
    front.inputs[0].default_value = 1.0
    nt.links.new(geo.outputs["Backfacing"], front.inputs[1])
    mix = nt.nodes.new("ShaderNodeVectorMath")
    mix.operation = "SCALE"
    nt.links.new(value, mix.inputs[0])
    nt.links.new(front.outputs[0], mix.inputs["Scale"])
    nt.links.new(mix.outputs["Vector"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    if image is not None:
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = image
        nt.nodes.active = node
    return mat


def target_material(image):
    mat = bpy.data.materials.new("bake_target")
    mat.use_nodes = True
    nt = mat.node_tree
    node = nt.nodes.new("ShaderNodeTexImage")
    node.image = image
    nt.nodes.active = node
    return mat


def bake(high, low, image, reach):
    """An EMIT bake of the high stone's light onto the low's UVs, no margin
    (it is grown after, from the answers only)."""
    low.data.materials.clear()
    low.data.materials.append(target_material(image))
    for o in bpy.context.scene.objects:
        o.select_set(False)
    high.select_set(True)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    b = bpy.context.scene.render.bake
    b.use_selected_to_active = True
    b.use_cage = False
    b.cage_extrusion = reach
    b.max_ray_distance = reach * 2.0
    b.margin = 0
    bpy.ops.object.bake(type="EMIT")


def self_bake(low, image):
    """The low stone's own object-space normal (where the high gave none)."""
    low.data.materials.clear()
    low.data.materials.append(emission_material("low_normal", "normal", image))
    select_only(low)
    b = bpy.context.scene.render.bake
    b.use_selected_to_active = False
    b.margin = 0
    bpy.ops.object.bake(type="EMIT")


def dilate(rgb, have, size, steps):
    """`rgb` (n, k) grown out of the texels it `have`s into their
    neighbours, `steps` texels, each new texel the mean of its known
    neighbours. Returns the grown values and what is known after."""
    img = rgb.reshape(size, size, -1).copy()
    known = have.reshape(size, size).copy()
    for _ in range(steps):
        total = np.zeros_like(img)
        count = np.zeros((size, size), dtype=np.float32)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            k = np.roll(np.roll(known, dy, 0), dx, 1)
            total += np.roll(np.roll(img * known[..., None], dy, 0), dx, 1)
            count += k
        new = (~known) & (count > 0)
        if not new.any():
            break
        img[new] = total[new] / count[new][:, None]
        known |= new
    return img.reshape(size * size, -1), known.ravel()


def float_image(name, size):
    img = bpy.data.images.new(name, size, size, alpha=True, float_buffer=True)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(np.zeros(size * size * 4, dtype=np.float32))
    return img


def pixels(img):
    a = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(-1, 4)


def save_png(name, rgba, size, path):
    img = bpy.data.images.new(name, size, size, alpha=True)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(np.clip(rgba, 0.0, 1.0).astype(np.float32).ravel())
    img.filepath_raw = str(path)
    img.file_format = "PNG"
    img.save()


def srgb(x):
    x = np.clip(x, 0.0, 1.0)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(x, 1.0 / 2.4) - 0.055)


def main():
    a = args()
    src = SOURCE / a.id
    MODELS.mkdir(parents=True, exist_ok=True)
    clear()
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 1
    scene.cycles.use_denoising = False
    scene.cycles.device = "CPU"
    scene.view_settings.view_transform = "Standard"
    meta, v, nr, c = read_stone(src)
    high = high_mesh(a.id + "_high", v, nr, c)
    low = low_mesh(v, a.id, a.near, a.voxel)
    unwrap(low)
    size = a.tex
    images = {}
    for what in ("normal", "rgb", "alpha"):
        high.data.materials.clear()
        high.data.materials.append(emission_material("high_" + what, what))
        images[what] = float_image(what, size)
        bake(high, low, images[what], a.reach)
    high.data.materials.clear()
    own = float_image("own", size)
    self_bake(low, own)
    pn = pixels(images["normal"])
    po = pixels(own)
    inside = po[:, 3] > 0.5
    answered = inside & (pn[:, :3].max(axis=1) > 0.004)
    print(f"ISLE_KIT {a.id}: {inside.mean() * 100:.1f}% of the map on the stone, "
          f"{(answered.sum() / max(inside.sum(), 1)) * 100:.1f}% of it answered by the high")
    # The normal: the high's where it answered, the low's own elsewhere on
    # the stone; Blender's object frame to Godot's (x, z, -y), encoded.
    n = np.where(answered[:, None], pn[:, :3], po[:, :3]) * 2.0 - 1.0
    n = np.stack([n[:, 0], n[:, 2], -n[:, 1]], axis=1)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)
    n, _ = dilate(n * 0.5 + 0.5, inside, size, 12)
    save_png("normal_out", np.concatenate([n, np.ones((len(n), 1), np.float32)], axis=1), size, MODELS / f"{a.id}_normal.png")
    # The colour: the high's where it answered, grown into the rest.
    pc = pixels(images["rgb"])
    pa = pixels(images["alpha"])
    col = np.concatenate([pc[:, :3], pa[:, :1]], axis=1)
    col, _ = dilate(col, answered, size, 24)
    colour = np.concatenate([srgb(col[:, :3]), col[:, 3:4]], axis=1)
    save_png("colour_out", colour, size, MODELS / f"{a.id}_colour.png")
    # The far: the near cut down again (its UVs kept, the same maps).
    far = low.copy()
    far.data = low.data.copy()
    far.name = a.id + "_far"
    far.data.name = a.id + "_far"
    scene.collection.objects.link(far)
    far_tris = decimate(far, a.far)
    for ob in (low, far):
        ob.data.materials.clear()
    bpy.data.objects.remove(high, do_unlink=True)
    near_tris = len(low.data.polygons)
    glb = MODELS / f"{a.id}.glb"
    for o in scene.objects:
        o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(glb), export_format="GLB", use_selection=True, export_apply=False,
        export_yup=True, export_materials="NONE", export_vertex_color="NONE",
        export_normals=True, export_tangents=False, export_texcoords=True, export_animations=False,
        export_cameras=False, export_lights=False, export_morph=False, export_skins=False)
    info = {"id": a.id, "near_tris": near_tris, "far_tris": far_tris, "tex": size,
            "code_near": meta["code_near"], "code_coarse": meta["code_coarse"], "ivy_cards": meta["ivy_cards"],
            "seed": meta["seed"], "weathered": meta["weathered"], "piece": meta.get("piece", "span")}
    (MODELS / f"{a.id}.bake.json").write_text(json.dumps(info, indent=1) + "\n")
    print(f"ISLE_KIT {a.id}: stone {near_tris} near, {far_tris} far (code {meta['stone_tris']}) -> {glb}")


main()
