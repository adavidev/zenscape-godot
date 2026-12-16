"""Bake the mallard studies into two single-surface, looping GLBs. See README."""
from math import cos, radians, sin, tau
from pathlib import Path
import json
import struct

import bpy
from mathutils import Euler, Vector

HERE = Path(__file__).resolve().parent
SCENE = bpy.context.scene
SCENE.render.fps = 50
CLIPS = {'drift': 200, 'alert': 50, 'launch': 15, 'flight': 8}


def rig_bird(species):
    root = bpy.data.objects[species]
    scale = root.scale.x
    points, faces, colors = [], [], []
    joints = {}
    weights = []

    def bone(name, head, parent=None):
        joints[name] = (Vector(head)*scale, parent)

    bone('Body', (0, 0, .04))
    bone('Neck', (.132, 0, .079), 'Body')
    bone('Head', (.134, 0, .180), 'Neck')
    for s in (1, -1):
        bone(f'Fold{s}', (-.04, s*.05, .055), 'Body')
        bone(f'Wing{s}', (.06, s*.057, .074), 'Body')
        bone(f'Wrist{s}', (.085, s*.262, .094), f'Wing{s}')
        bone(f'Leg{s}', (-.04, s*.038, -.024), 'Body')
        bone(f'Foot{s}', (-.05, s*.038, -.104), f'Leg{s}')

    # Reassemble the parts in the unposed local frame, preserving per-corner
    # paint. The two folded shells have central origins, so use their centres.
    for ob in root.children_recursive:
        m = ob.data
        part = ob.name.split('.')[0]
        origin = ob.location.copy()
        if part == 'Head and bill':
            origin += ob.parent.location
        s = 1 if sum(v.co.y + origin.y for v in m.vertices) > 0 else -1
        base = len(points)
        for v in m.vertices:
            points.append((origin + v.co)*scale)
            if part == 'Spread wing':
                # Flex the primaries over a broad band around the wrist.
                t = min(1, max(0, (abs(v.co.y)-.155)/.10))
                weights.append({f'Wing{s}': 1-t, f'Wrist{s}': t})
            elif part == 'Folded wing':
                weights.append({f'Fold{s}': 1})
            elif part == 'Web':
                weights.append({f'Foot{s}' if v.index >= 28 else f'Leg{s}': 1})
            else:
                weights.append({part.split()[0]: 1})
        for poly in m.polygons:
            faces.append([base+i for i in poly.vertices])
            colors.extend(m.color_attributes['Plumage'].data[i].color[:] for i in poly.loop_indices)

    mesh = bpy.data.meshes.new(species + ' feathers')
    mesh.from_pydata(points, [], faces)
    mesh.polygons.foreach_set('use_smooth', [True]*len(faces))
    layer = mesh.color_attributes.new(name='Plumage', type='BYTE_COLOR', domain='CORNER')
    for c, value in zip(layer.data, colors):
        c.color = value
    mesh.materials.append(bpy.data.materials['River feathers'])
    mesh.update()
    bird = bpy.data.objects.new(species + ' mesh', mesh)
    arm = bpy.data.armatures.new(species + ' joints')
    rig = bpy.data.objects.new(species + ' rig', arm)
    bpy.ops.object.select_all(action='DESELECT')
    for ob in (bird, rig):
        SCENE.collection.objects.link(ob)
        ob.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    for name, (head, parent) in joints.items():
        b = arm.edit_bones.new(name)
        b.head, b.tail = head, head+Vector((0,.02,0))
        if parent:
            b.parent = arm.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT')
    for name in joints:
        bird.vertex_groups.new(name=name)
    for i, pairs in enumerate(weights):
        for name, weight in pairs.items():
            if weight > 0:
                bird.vertex_groups[name].add([i], weight, 'REPLACE')
    bird.parent = rig
    bird.modifiers.new('Feathers', 'ARMATURE').object = rig
    return rig, bird, scale


def pose(rig, scale, clip, frame, length):
    def key(name, x=0, y=0, z=0, lift=0, size=1):
        pb = rig.pose.bones[name]
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = Euler(tuple(map(radians, (x,y,z)))).to_quaternion()
        pb.keyframe_insert('rotation_quaternion', frame=frame)
        if name == 'Body':
            pb.location = Vector((0,0,lift*scale))
            pb.keyframe_insert('location', frame=frame)
        if name.startswith(('Wing','Fold')):
            pb.scale = (size,)*3
            pb.keyframe_insert('scale', frame=frame)

    a = tau*frame/length
    flying = clip == 'flight'
    running = clip == 'launch'
    moving = flying or running
    beat = 2*a if running else a
    if moving:
        pitch = (3 if flying else -16) + 2*sin(beat)
        neck = (77 if flying else 47) + 2.5*cos(beat)
        key('Body', y=pitch, lift=(0 if flying else .092) - .012*cos(beat-.52))
        key('Neck', y=neck)
        key('Head', y=-neck-pitch+1.5*sin(beat-.48))
    elif clip == 'alert':
        key('Body', y=-4+.55*sin(a), lift=.004*cos(a))
        key('Neck', y=4+sin(a))
        key('Head', y=-1.5*cos(a), z=8+10*sin(a)**3)
    else:
        turn = (1 if scale < 1 else -1) * (8+15*sin(a)**3)
        key('Body', x=2.2*sin(3*a), y=1.3*cos(2*a), lift=.006*sin(2*a))
        key('Neck', y=16+3*sin(3*a), z=.32*turn)
        key('Head', y=-11-2*sin(3*a)+5*cos(a), z=.68*turn)
    for s in (1,-1):
        # Shrink the inactive form into the shoulder. Never use a singular
        # joint matrix, even on hidden feathers during a clip crossfade.
        key(f'Fold{s}', size=.015 if moving else 1)
        angle = (25+34*cos(beat) if running else 9+51*cos(beat)) if moving else 61
        sweep = -11+7*sin(beat) if moving else -53
        key(f'Wing{s}', s*angle, 4+9*sin(beat) if moving else 0,
            s*sweep, size=1 if moving else .015)
        key(f'Wrist{s}', s*(-16*sin(beat+.22)-5) if moving else 0,
            -6*cos(beat) if moving else 0, s*(-8+9*sin(beat)) if moving else 0)
        if running:
            key(f'Leg{s}', s*15, 42+54*s*cos(a))
            key(f'Foot{s}', y=-20+24*s*sin(a))
        elif flying:
            key(f'Leg{s}', s*7, 111+2*cos(a))
            key(f'Foot{s}', y=53)
        else:
            paddle = a*(1 if clip == 'alert' else 5)
            key(f'Leg{s}', s*(20+5*cos(paddle)), 34+s*25*cos(paddle))
            key(f'Foot{s}', y=-21+s*35*sin(paddle))


def export(species):
    rig, bird, scale = rig_bird(species)
    rig.animation_data_create()
    actions = []
    for clip, length in CLIPS.items():
        action = bpy.data.actions.new(clip)
        actions.append(action)
        action.use_fake_user = True
        rig.animation_data.action = action
        for frame in range(length+1):
            pose(rig, scale, clip, frame, length)
        samples = []
        for frame in range(length+1):
            SCENE.frame_set(frame)
            evaluated = bird.evaluated_get(bpy.context.evaluated_depsgraph_get())
            points = [v.co.copy() for v in evaluated.data.vertices]
            if not frame:
                start = points
            samples.append((min(p.z for p in points), max(p.z for p in points),
                            max(p.y for p in points)-min(p.y for p in points)))
        seam = max((p-q).length for p,q in zip(start, points))
        assert seam < 1e-5
        print(species, clip, 'low/high/span (m)', min(v[0] for v in samples),
              max(v[1] for v in samples), max(v[2] for v in samples), 'seam', seam)
    dest = HERE/(species.lower()+'.glb')
    bpy.ops.export_scene.gltf(filepath=str(dest), use_selection=True,
                              export_animation_mode='ACTIONS', export_force_sampling=True,
                              export_vertex_color='ACTIVE', export_yup=True)
    data = dest.read_bytes()
    gltf = json.loads(data[20:20+struct.unpack_from('<I', data, 12)[0]])
    assert {a['name'] for a in gltf['animations']} == set(CLIPS)
    assert len(gltf['meshes']) == len(gltf['meshes'][0]['primitives']) == 1
    assert 'COLOR_0' in gltf['meshes'][0]['primitives'][0]['attributes']
    for action in actions:
        bpy.data.actions.remove(action, do_unlink=True)
    for ob in (bird, rig):
        bpy.data.objects.remove(ob, do_unlink=True)


for original in list(bpy.data.actions):
    bpy.data.actions.remove(original, do_unlink=True)
for name in ('Drake', 'Hen'):
    export(name)
