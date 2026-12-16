"""Bake looping in-place performances from the static bull.blend study."""
from pathlib import Path
from math import sin, cos, atan2, acos, tau, radians, pi
import json
import struct

import bpy
from mathutils import Vector as V, Matrix

OUT = Path(__file__).resolve().parent
scene = bpy.context.scene
rig = bpy.data.objects['Bull | FK']
body, face = sorted(rig.children, key=lambda o: -len(o.data.vertices))
rig.animation_data_clear()
rig.location = (0, 0, 0)
scene.timeline_markers.clear()
scene.render.fps = 60
scene.frame_start = 0
for pb in rig.pose.bones:
    pb.matrix_basis = Matrix.Identity(4)
for action in list(bpy.data.actions):
    bpy.data.actions.remove(action)

# Identify the two disconnected shells of each ear by their bounds.
edges = [[] for _ in face.data.vertices]
for e in face.data.edges:
    i, j = e.vertices
    edges[i].append(j)
    edges[j].append(i)
unseen = set(range(len(edges)))
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode='EDIT')
for sign, side in ((-1, '.R'), (1, '.L')):
    bone = rig.data.edit_bones.new('Ear'+side)
    bone.head = (1.165, sign*.093, 1.974)
    bone.tail = (.907, sign*.297, 2.193)
    bone.parent = rig.data.edit_bones['Head']
bpy.ops.object.mode_set(mode='OBJECT')
ears = {s: face.vertex_groups.new(name='Ear'+s) for s in ('.L', '.R')}
while unseen:
    part = [unseen.pop()]
    for i in part:
        for j in edges[i]:
            if j in unseen:
                part.append(j)
                unseen.remove(j)
    points = [face.data.vertices[i].co for i in part]
    if (min(p.x for p in points) < .97 and max(p.x for p in points) > 1.13
            and min(p.z for p in points) > 1.85 and max(p.z for p in points) < 2.24):
        face.vertex_groups['Head'].remove(part)
        ears['.L' if points[0].y > 0 else '.R'].add(part, 1, 'REPLACE')

# Consolidate the painted body and all the trim into a single draw.
bpy.ops.object.select_all(action='DESELECT')
for ob in (body, face):
    ob.select_set(True)
    if ob.data.color_attributes['Coat'].domain == 'POINT':
        attrs = ob.data.color_attributes
        src = attrs['Coat']
        dest = attrs.new(name='Corners', type='FLOAT_COLOR', domain='CORNER')
        for loop in ob.data.loops:
            dest.data[loop.index].color = src.data[loop.vertex_index].color
        attrs.remove(src)
        dest.name = 'Coat'
    ob.modifiers[0].use_deform_preserve_volume = False
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()
fur = body.data.materials[0]
body.data.materials.clear()
body.data.materials.append(fur)
body.data.color_attributes.active_color = body.data.color_attributes['Coat']
body.name = 'Bull'
pbones = rig.pose.bones
bones = rig.data.bones
basis = {b.name: b.matrix_local.to_3x3() for b in bones}
root = bones['Chest'].head_local.copy()
up = V((0, 0, 1))
front = ('Arm', 'Radius', 'Cannon', 'Pastern')
hind = ('Thigh', 'Shank', 'Hind cannon', 'Hind pastern')
legs = [tuple(n+side for n in chain) for chain in (front, hind) for side in ('.R', '.L')]


def tilt(angle):
    return Matrix.Rotation(-angle, 3, 'Y')


def yaw(degrees):
    return Matrix.Rotation(radians(degrees), 3, 'Z')


def smooth(t):
    t = min(1, max(0, t))
    return t*t*(3-2*t)


def pulse(t, start, end, duration):
    return smooth((t-start)/duration)*smooth((end-t)/duration)


def angle(v):
    return atan2(v.z, v.x)


def step(phase, run):
    # Exactly linear on the ground. Continue backward after toe-off, then
    # reach past the next footprint before the leg swings back into contact.
    duty, stride, height = (.21, 4.5, .43) if run else (.625, 1.44, .135)
    if phase <= duty:
        return stride*(duty*.5-phase), 0, 0
    t = (phase-duty)/(1-duty)
    # Shorten aerial follow-through on a gallop so the fore and hind
    # hooves clear each other beneath the chest.
    follow = (1-duty)*t*(1-t)*(1-2*t)
    if run:
        follow /= 1+4*t*(1-t)
    reach = stride*(duty*(smooth(t)-.5)-follow)
    return reach, height*sin(pi*t)**1.6, sin(pi*t)**2*(1+.4*cos(pi*t))


def plant(names, delta, roll, reach, lift, flex, run):
    # Compute a folded cannon angle, then solve a planar two-link IK problem
    # with the radius and cannon treated as one bent rigid segment.
    fore = names[0].startswith('Arm')
    shoulder = bones[names[0]].head_local
    hip = root+delta+roll@(shoulder-root)
    if run:
        reach += (.115 if fore else -.07)*sin(pi*min(1.0, lift/.32)*.5)
        lift += .085*sin(pi*min(1.0, lift/.15)*.5)
    a, b, c, d = [bones[n].tail_local-bones[n].head_local for n in names]
    toe = radians(-66 if run else -34)*flex
    bend = radians((-77 if fore else 39) if run else (-44 if fore else 18))*flex
    target = bones[names[-1]].tail_local + V((reach, 0, .006+lift)) - tilt(toe)@d
    span = target-hip
    lower = b+tilt(bend)@c
    # Allow the scapula to glide when the foot reaches full extension.
    shift = span.normalized()*max(0, span.length-a.length-lower.length+.001)
    span -= shift
    v = (span.length_squared-a.length_squared-lower.length_squared)/(2*a.length*lower.length)
    elbow = (1 if fore else -1)*acos(min(1, max(-1, v)))
    upper = angle(span)-atan2(lower.length*sin(elbow), a.length+lower.length*cos(elbow))
    shin = upper+elbow-angle(lower)
    angles = (upper-angle(a), shin, shin+bend, toe)
    parent = roll
    pbones[names[0]].location = basis[names[0]].inverted()@roll.inverted()@shift
    for n, turn in zip(names, angles):
        child = tilt(turn)
        rotate(n, parent.inverted()@child)
        parent = child


def rotate(n, turn):
    q = (basis[n].inverted()@turn@basis[n]).to_quaternion()
    q.make_compatible(pbones[n].rotation_quaternion)
    pbones[n].rotation_quaternion = q


def pose(clip, t):
    w = tau*t
    bob, pitch, neck, head, look, ears_back = 0, 0, 0, 0, 0, 0
    if clip == 'idle':
        bob = .007*sin(2*w)
        neck = -11+1.6*sin(2*w-.42)
        look = -6+21*pulse(t,.1,.68,.19)-7*pulse(t,.68,.97,.12)
        head = -8+2.3*sin(2*w-.88)-3*pulse(t,.61,.86,.08)
    elif clip == 'graze':
        nibble = sin(w*8)*(.5+.5*sin(3*w))
        chew = pulse(t,.48,.75,.094)
        pitch, bob = -3+.8*chew, -.034+.017*chew
        neck = -101+1.5*sin(3*w)+14*chew+.8*nibble
        head = -43+2*sin(3*w+.5)+11*chew+3*nibble
        look = 12*sin(w)+4*sin(3*w)
    elif clip == 'alert':
        bob = .01+.005*sin(2*w)
        pitch = 1.5
        neck = 5+1.2*cos(w)
        head = 3+2*sin(2*w-.6)
        look = 19*pulse(t,.08,.55,.12)-12*pulse(t,.54,.96,.09)
        ears_back = -18
    elif clip == 'stroll':
        bob = -.024-.02*cos(2*w-1.1)
        pitch = 1.5*cos(2*w-.4)
        neck = -19-3*cos(2*w-.85)
        head = -11-2.4*cos(2*w-1.6)
        look = 4*sin(w)
        ears_back = 6
    elif clip == 'bolt':
        bob = .018-.085*cos(w-2.0)+.021*cos(2*w-1.3)
        pitch = 7*cos(w-.85)
        neck = -25+7*cos(w-.81)
        head = -4+5*cos(w-1.44)
        ears_back = 24
    roll = tilt(radians(pitch))
    throat = yaw(look*.48)@tilt(radians(neck))
    skull = yaw(look)@tilt(radians(head))
    delta = bob*up
    rotate('Chest', roll)
    pbones['Chest'].location = basis['Chest'].inverted()@delta
    rotate('Neck', roll.inverted()@throat)
    rotate('Head', throat.inverted()@skull)
    for side, sign in (('.L', 1), ('.R', -1)):
        flick = 0 if clip == 'bolt' else 27*pulse(t,.3+.17*sign,.37+.17*sign,.029)
        rotate('Ear'+side, yaw(sign*(ears_back+flick)-.4*look))
    for i, leg in enumerate(legs):
        run = clip == 'bolt'
        offset = (.34, .48, 0, .14) if run else (.24, .74, 0, .5)
        foot = step((t-offset[i])%1, run) if clip in ('stroll', 'bolt') else (0, 0, 0)
        plant(leg, delta, roll, *foot, run)


for clip, duration in [('idle',5), ('graze',6), ('stroll',1.2), ('alert',2.5), ('bolt',.5)]:
    action = bpy.data.actions.new(clip)
    action.use_fake_user = True
    rig.animation_data_create().action = action
    frames = round(duration*scene.render.fps)
    for i in range(frames+1):
        pose(clip, i/frames)
        for pb in pbones:
            pb.keyframe_insert('rotation_quaternion', frame=i)
            if pb.name == 'Chest' or pb.name.startswith(('Arm', 'Thigh')):
                pb.keyframe_insert('location', frame=i)

scene.frame_set(0)
rig.animation_data.action = bpy.data.actions['idle']
scene.frame_end = 300
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'animated.blend'), compress=True)
path = OUT/'animated.glb'
bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', export_vertex_color='ACTIVE',
                          export_animation_mode='ACTIONS', export_frame_range=False,
                          export_optimize_animation_size=True, export_force_sampling=True)
data = path.read_bytes()
doc = json.loads(data[20:20+struct.unpack_from('<I', data, 12)[0]])
for anim in doc['animations']:
    print(anim['name'], max(doc['accessors'][s['input']]['max'][0] for s in anim['samplers']))
print(doc['meshes'][0]['primitives'][0]['attributes'])
