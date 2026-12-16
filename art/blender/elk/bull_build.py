"""Build the editable bull and its pose keys with Blender 5.2.
python3 tools/blender.py run --factory art/blender/elk/bull_build.py -- proof
"""
import bpy
import bmesh
import math
import random
import sys
from math import sin, cos, pi, radians
from mathutils import Vector as V, Matrix, noise
from pathlib import Path

OUT = Path(__file__).resolve().parent
PROOF = Path("scratch/elk_art").resolve()
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
bull = bpy.data.collections.new('Bull elk')
scene.collection.children.link(bull)
random.seed(1786)
rng = random.uniform


def rgb(code):
    return V(tuple(((int(code[i:i + 2], 16) / 255 + 0.055) / 1.055)**2.4 for i in (0, 2, 4)))


def mat(name, color, rough=.83):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb(color), 1)
    m.roughness = rough
    return m


fur = mat('Autumn coat', 'b9814d')
fur.use_nodes = True
tree = fur.node_tree
paint = tree.nodes.new('ShaderNodeVertexColor')
paint.layer_name = 'Coat'
paint.location = (-540, 280)
tree.links.new(paint.outputs['Color'], tree.nodes['Principled BSDF'].inputs['Base Color'])
tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = .86
eye = mat('Obsidian', '1e1411', .21)
iris = mat('Amber', '844729', .29)
dark = mat('Sable', '35241e')
black = mat('Velvet', '160f12')
nose = mat('Wet muzzle', '32272a', .39)
hoof = mat('Horn', '3f3431', .52)
hoofrim = mat('Hoof crown', '756154')
snow = mat('Catchlight', 'fffce0')
cream = mat('Ivory', 'ebd1a5')
ear = mat('Ear velvet', 'b77c5d')
ear_edge = mat('Ear edge', '795136')
brow = mat('Brow', '966848')
tufts = [mat('Ruff '+str(i), c) for i,c in enumerate(('452e26','58372b','674333','704734'))]
horn = [mat('Antler '+str(i), c) for i,c in enumerate(('583827','775136','946948','b48c5c','d7b17b','ebcf99'))]
parts = []
rest = []
bones = {}
def joint(name, a, b, parent):
    bones[name] = (V(a), V(b), parent)


def mesh(name, verts, faces, material, bone=None, smooth=False):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bull.objects.link(ob)
    if material:
        me.materials.append(material)
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    if bone:
        vg = ob.vertex_groups.new(name=bone)
        vg.add(range(len(verts)), 1, 'REPLACE')
        parts.append(ob)
    else:
        rest.append(ob)
    return ob


def loft(name, rings, material=None, bone=None, n=12, smooth=False, up=None):
    # Each cross-section lies perpendicular to the centreline. Radius across,
    # radius through, and an optional tilt of the major axis.
    verts, faces = [], []
    points = [V(row[:3]) for row in rings]
    axis = V(up) if up else V((0, 1, 0))
    for i, row in enumerate(rings):
        d = (points[min(i+1,len(rings)-1)]-points[max(i-1,0)]).normalized()
        across = (axis-axis.dot(d)*d).normalized()
        if across.length < .01:
            across = V((0,0,1))
        through = d.cross(across).normalized()
        axis = across
        for j in range(n):
            a = j*2*pi/n
            verts.append(points[i] + across*(row[3]*cos(a)) + through*(row[-1]*sin(a)))
            if i:
                k = i*n+j
                l = i*n+(j+1)%n
                faces.append((k-n,l-n,l,k))
    faces.extend([tuple(reversed(range(n))), tuple(range(len(verts)-n,len(verts)))])
    return mesh(name, verts, faces, material, bone, smooth)


def oval(name, at, radii, m=None, bone=None, tilt=0, n=12, smooth=True):
    verts, faces = [], []
    transform = Matrix.Rotation(radians(tilt),3,'Y')
    for i in range(1,n//2):
        b = pi*i/(n//2)
        for j in range(n):
            a = j*2*pi/n
            verts.append(V(at)+transform@V((radii[0]*cos(a)*sin(b),radii[1]*sin(a)*sin(b),radii[2]*cos(b))))
            if i > 1:
                k = len(verts)-1
                l = k-j+(j+1)%n
                faces.append((k-n,l-n,l,k))
    size = len(verts)
    for sign in (1,-1):
        pole = len(verts)
        verts.append(V(at)+transform@V((0,0,sign*radii[2])))
        k = 0 if sign > 0 else size-n
        for j in range(n):
            faces.append((pole,k+j,k+(j+1)%n))
    return mesh(name,verts,faces,m,bone,smooth)


def limb(name, a, b, radii):
    # Extend into adjacent joints for the skin union.
    return loft(name, [(*V(a).lerp(V(b),t),w,h) for t,w,h in radii])


ROOT = (0,0,1.22)
joint('Chest', ROOT, (.59,0,1.32), None)
joint('Neck', (.63,0,1.32), (1.17,0,1.904), 'Chest')
joint('Head', (1.17,0,1.904), (1.685,0,1.737), 'Neck')
loft('Barrel', [(-1,0,1.29,.08,.125),(-.92,0,1.29,.225,.27),(-.74,0,1.28,.305,.356),
    (-.52,0,1.27,.302,.354),(-.31,0,1.245,.287,.318),(-.08,0,1.22,.33,.37),
    (.18,0,1.18,.373,.423),(.43,0,1.176,.35,.454),(.65,0,1.2,.30,.445),
    (.83,0,1.215,.236,.355),(.968,0,1.23,.125,.19)],n=24)
loft('Mane',[(.57,0,1.226,.31,.37),(.748,0,1.356,.315,.417),(.879,0,1.52,.281,.377),
    (1.009,0,1.704,.215,.298),(1.121,0,1.848,.162,.227),(1.209,0,1.957,.136,.148)],n=20)
loft('Tail',[(-.886,0,1.53,.075,.052),(-1.004,0,1.426,.094,.072),(-1.021,0,1.282,.068,.044),(-1,0,1.225,.016,.02)])
loft('Skull',[(1.09,0,1.938,.10,.105),(1.188,0,1.956,.142,.164),(1.312,0,1.959,.14,.165),
    (1.409,0,1.919,.111,.138),(1.494,0,1.85,.086,.109),(1.61,0,1.768,.083,.092),
    (1.678,0,1.722,.088,.075),(1.713,0,1.706,.063,.059)],n=20)
oval('Jaw',(1.362,0,1.799),(.225,.122,.101),tilt=20)
oval('Chin',(1.595,0,1.675),(.125,.075,.048),tilt=17)
for sign, side in ((-1,'.R'),(1,'.L')):
    s=sign
    y=.177*s
    front=[(.735,y,1.197),(.544,y,.859),(.64,y,.519),(.616,y,.152),(.72,y,.048)]
    hind=[(-.685,y,1.282),(-.492,y,.86),(-.818,y,.52),(-.793,y,.155),(-.69,y,.049)]
    for chain,names in [(front,['Arm','Radius','Cannon','Pastern']), (hind,['Thigh','Shank','Hind cannon','Hind pastern'])]:
        for i, name in enumerate(names):
            joint(name+side,chain[i],chain[i+1],names[i-1]+side if i else 'Chest')
    oval('Blade',(.576,.208*s,1.204),(.253,.148,.39),tilt=-16)
    oval('Biceps',(.637,.205*s,1.005),(.164,.131,.236),tilt=32)
    oval('Haunch',(-.699,.186*s,1.183),(.266,.17,.391),tilt=-17)
    limb('Thigh',*hind[:2],[(-.25,.12,.18),(.24,.158,.248),(.68,.14,.22),(1.12,.075,.079)])
    limb('Shin',*hind[1:3],[(-.1,.094,.13),(.29,.111,.144),(.63,.063,.083),(1.05,.05,.066)])
    limb('Forearm',*front[1:3],[(-.25,.115,.127),(.2,.093,.118),(.73,.048,.058),(1.03,.051,.061)])
    for chain, pastern in [(front,'Pastern'),(hind,'Hind pastern')]:
        a,b,c=chain[2:]
        oval('Joint',a,(.063,.053,.073))
        limb('Shin',a,b,[(0,.048,.053),(.37,.035,.038),(.78,.033,.035),(1,.043,.047)])
        oval('Fetlock',b,(.052,.045,.05))
        limb('Pastern',b,c,[(-.08,.041,.049),(.64,.039,.041),(.82,.04,.043)])
        for half in (-1,1):
            x=c[0]
            dy=half*.024
            foot=loft('Cloven hoof',[(x+.015,y+dy*1.12,.003,.021,.077),(x+.012,y+dy,.033,.024,.078),
                (x-.004,y+dy,.069,.022,.068),(x-.028,y+dy*.86,.097,.021,.046)],hoof,pastern+side,8)
            oval('Dewclaw',(x-.112,y+dy,.121),(.019,.013,.026),hoofrim,pastern+side,-20,8)

# Weld and simplify the skin before painting. Only the small features remain separate.
def merge(objs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active=objs[0]
    bpy.ops.object.join()
    return objs[0]


body=merge(rest)
body.name='Wapiti | continuous skin'
body.data.remesh_voxel_size=.014
bpy.ops.object.voxel_remesh()
for kind, params in [('SMOOTH',dict(iterations=5,factor=.76)), ('DECIMATE',dict(ratio=min(1,6300/len(body.data.polygons))))]:
    mod=body.modifiers.new(kind,kind)
    for k,v in params.items(): setattr(mod,k,v)
    bpy.ops.object.modifier_apply(modifier=mod.name)
for poly in body.data.polygons:
    poly.use_smooth = True
body.data.materials.clear()
body.data.materials.append(fur)


def ramp(a,b,x):
    t=max(0,min(1,(x-a)/(b-a)))
    return t*t*(3-2*t)


def coat(p):
    x,y,z=p
    fleck=noise.noise(V((x*13, y*26, z*39)))
    wash=noise.noise(p*5)
    v=z+.035*wash+.023*fleck
    c=rgb('99704b').lerp(rgb('bb946c'),ramp(1.49,1.09,v))
    c=c.lerp(rgb('dec595'),ramp(1.06,.78,v)*ramp(.67,.19,x)*ramp(-.55,-.28,x))
    c=c.lerp(rgb('72502d'),ramp(1.43,1.66,v)*.78)
    # Dark ridge along the spine, with a warmer band across the shoulder.
    c=c.lerp(rgb('644936'),ramp(1.43,1.58,v)*ramp(.18,.045,abs(y))*.7)
    shoulder=x-.32*(v-1.15)+.06*wash
    c=c.lerp(rgb('d4b180'),ramp(.12,.35,shoulder)*ramp(.6,.39,shoulder)*ramp(.9,1.38,v)*.43)
    rump=ramp(-.78,-.89,x-.35*(v-1.28)+.028*fleck)*ramp(.90,1.13,v)
    c=c.lerp(rgb('71442b'),ramp(-.68,-.86,x-.35*(v-1.28))*.85)
    c=c.lerp(rgb('e3c999'),rump)
    c=c.lerp(rgb('764429'),ramp(.93,.65,v))
    c=c.lerp(rgb('3d2823'),ramp(.83,.38,v))
    c=c.lerp(rgb('a96d42'),ramp(.26,.09,v)*.7)
    mane=ramp(.41,.78,x+.47*(v-1.16)+.04*fleck)*ramp(.61,1.01,z)
    c=c.lerp(rgb('513a31').lerp(rgb('745440'),ramp(1.38,1.97,v)),mane)
    guard=noise.noise(V(((x+.45*z)*22, y*17, z*5)))
    c*=1+.32*guard*mane
    face=ramp(1.13,1.33,x+.3*(z-1.9))*ramp(1.49,1.69,z)
    c=c.lerp(rgb('946342').lerp(rgb('b28c63'),ramp(1.79,2.07,z)),face)
    c=c.lerp(rgb('705044'),ramp(1.43,1.61,x))
    c=c.lerp(rgb('d6b17e'),ramp(1.42,1.65,x)*ramp(1.802,1.717,z-.2*abs(y)))
    c=c.lerp(rgb('3b2620'),ramp(1.577,1.68,x)*ramp(1.67,1.734,z))
    cheek=ramp(1.13,1.27,x)*ramp(1.46,1.31,x)*ramp(.055,.13,abs(y))
    c=c.lerp(rgb('d9b989'),cheek*ramp(.074,.007,abs(v+.3*(x-1.3)-1.84))*.65)
    return c*(1+.25*wash+.27*fleck)


colors=body.data.color_attributes.new(name='Coat',type='FLOAT_COLOR',domain='POINT')
for v in body.data.vertices:
    colors.data[v.index].color=(*coat(v.co),1)

# Crown with six points per side, ridged bases and worn, sun-bleached tips.
def branch(coords, start, end, n=8):
    ob=loft('Ivory tip',coords,horn[0],'Head',n)
    for color in horn[1:]:
        ob.data.materials.append(color)
    for f in ob.data.polygons:
        t=min(1,f.index//n/max(1,len(coords)-2))
        f.material_index=round(start+(end-start)*t)
    return ob


for s in (-1,1):
    def hornline(rows, start=2, end=5):
        return branch([(x, s*y, z+(.02 if s>0 else 0)*(z-2.1), r) for x,y,z,r in rows],start,end)
    hornline([(1.219,.085,2.03,.051),(1.228,.094,2.135,.049),(1.228,.098,2.151,.064),
        (1.227,.11,2.18,.059),(1.22,.121,2.198,.042),(1.19,.17,2.305,.042),
        (1.08,.243,2.446,.041),(.935,.331,2.57,.041),(.756,.406,2.666,.039),
        (.59,.448,2.703,.034),(.464,.476,2.745,.029),(.298,.483,2.84,.022),
        (.20,.468,2.925,.012),(.135,.458,3,.002)],0,4)
    hornline([(1.2,.157,2.25,.031),(1.33,.162,2.294,.029),(1.443,.16,2.321,.022),
              (1.547,.142,2.397,.014),(1.599,.119,2.485,.002)],1)
    hornline([(1.116,.234,2.401,.029),(1.232,.261,2.442,.027),(1.346,.27,2.52,.021),
              (1.411,.266,2.624,.012),(1.431,.263,2.691,.002)],1)
    hornline([(.971,.303,2.53,.03),(1.003,.342,2.657,.028),(1.083,.362,2.79,.019),
              (1.09,.35,2.908,.002)])
    hornline([(.741,.411,2.64,.036),(.764,.421,2.75,.031),(.834,.429,2.912,.025),
              (.866,.416,3.04,.013),(.862,.396,3.126-.034*s,.002)])
    hornline([(.461,.468,2.728,.026),(.504,.499,2.829,.021),(.55,.5,2.977,.014),
              (.547,.478,3.058,.002)],3)
    for j in range(9):
        a=2*pi*j/9
        oval('Burr',(1.227+.055*cos(a),s*(.106+.055*sin(a)),2.164),(.012,.013,.018),
             horn[random.choice([0,1,2])],'Head',n=8)
    # Ears have a folded blade, darker rim and fine pale inner ridge.
    loft('Ear',[(1.165,.093*s,1.974,.044,.062),(1.117,.157*s,2.005,.044,.074),
        (1.026,.23*s,2.071,.034,.079),(.953,.278*s,2.131,.021,.044),
        (.907,.297*s,2.193,.004,.009)],ear_edge,'Head',10,up=(1,s,0))
    loft('Lining',[(1.154,.169*s,2.009,.012,.028),(1.061,.252*s,2.067,.012,.061),
        (.99,.29*s,2.126,.009,.042),(.943,.306*s,2.168,.004,.006)],ear,'Head',8,up=(1,s,0))
    # Almond socket, light brow and lacrimal mark.
    oval('Orbital',(1.362,.123*s,1.978),(.076,.021,.051),brow,'Head',18)
    oval('Socket',(1.37,.14*s,1.973),(.043,.01,.029),dark,'Head',15)
    oval('Eye',(1.373,.148*s,1.974),(.03,.015,.022),iris,'Head',13)
    oval('Pupil',(1.376,.157*s,1.977),(.022,.01,.016),eye,'Head')
    oval('Gleam',(1.388,.166*s,1.985),(.005,.003,.005),snow,'Head',n=8)
    loft('Eyelid',[(1.313,.13*s,1.999,.003),(1.346,.146*s,2.017,.011),
        (1.391,.141*s,2.012,.009),(1.423,.124*s,1.99,.002)],cream,'Head',6)
    loft('Tear',[(1.391,.139*s,1.965,.009),(1.423,.121*s,1.939,.012),
        (1.453,.112*s,1.915,.002)],dark,'Head',7)
    oval('Nostril',(1.726,.066*s,1.759),(.032,.012,.014),black,'Head',-17)
    loft('Lip',[(1.486,.086*s,1.716,.002),(1.555,.076*s,1.689,.006),
        (1.639,.081*s,1.669,.007),(1.709,.064*s,1.662,.006),(1.74,.01*s,1.654,.004)],dark,'Head',6)
oval('Nose',(1.695,0,1.741),(.07,.088,.058),nose,'Head',20,16)
oval('Lower lip',(1.655,0,1.64),(.078,.069,.024),brow,'Head',8)
# Overlapping tapered guard hairs along the brisket and poll.
for j in range(52):
    f=j/51
    y=rng(-.151,.151)
    x=1.042+f*.22-2.2*y*y
    z=1.124+f*.512
    loft('Ruff',[(x-.137,y*.6,z+.122,.036,.054),(x-.010,y,z,.035,.034),
        (x+rng(-.069,.011),y*1.13,z-rng(.064,.168),.002,.003)],
        tufts[random.choice([0,1,1,2])],'Neck',6)
for j in range(20):
    f=j/19
    x=.505+f*.536
    z=1.61+f*.39
    y=rng(-.051,.051)
    loft('Hackles',[(x+.082,y,z-.098,.041,.062),(x+.022,y,z,.047,.03),
        (x-rng(.002,.021),y,z+rng(.017,.04),.003,.003)],random.choice(tufts[1:]),'Neck',6)
details=merge(parts)
details.name='Rack, face, ruff and hooves'
# Bake hard-edged patches into one corner colour layer, retaining gloss
# for the eyes and muzzle. The remaining swatches are construction aids.
swatches=list(details.data.materials)
gloss = [eye,nose,iris,black,snow]
for m in gloss:
    m.use_nodes=True
    shader=m.node_tree.nodes['Principled BSDF']
    shader.inputs['Base Color'].default_value=m.diffuse_color
    shader.inputs['Roughness'].default_value=m.roughness
coats=details.data.color_attributes.new(name='Coat', type='FLOAT_COLOR', domain='CORNER')
slots=[]
for poly in details.data.polygons:
    m=swatches[poly.material_index]
    slots.append(gloss.index(m)+1 if m in gloss else 0)
    for idx in poly.loop_indices:
        rgba=m.diffuse_color[:]
        pos=details.data.vertices[details.data.loops[idx].vertex_index].co
        if m in horn:
            tone=ramp(2.21,2.95,pos.z)
            col=rgb('68452e').lerp(rgb('bd9264'),tone)
            col=col.lerp(rgb('ead5ac'),.8*ramp(3,5,horn.index(m)))
            rgba=(*col*(1.0+.13*noise.noise(pos*18)),1)
        coats.data[idx].color=rgba
details.data.materials.clear()
for m in [fur,*gloss]:
    details.data.materials.append(m)
for poly,slot in zip(details.data.polygons,slots):
    poly.material_index=slot

# Joint proximity on the limbs, landmark blends down the spine and into the skull.
def weights(p):
    x,y,z=p
    side='.R' if y<0 else '.L'
    head=ramp(1.147,1.297,x+.17*(z-1.87))*ramp(1.49,1.575,z)
    neck=ramp(.5,.94,x+.25*(z-1.3))*ramp(.90,1.32,z)
    leg=ramp(1.36,.73,z)*ramp(.24,.56,abs(x))*ramp(.035,.14,abs(y))
    if z<.71: leg=1.
    names=['Thigh','Shank','Hind cannon','Hind pastern'] if x<0 else ['Arm','Radius','Cannon','Pastern']
    hip=ramp(.69,1.01,z)
    knee=ramp(.439,.589,z)
    ankle=ramp(.114,.208,z)
    coeffs=[hip,(1-hip)*knee,(1-knee)*ankle,1-ankle]
    w={'Head':head, 'Neck':(1-head)*neck, 'Chest':(1-head)*(1-neck)*(1-leg)}
    for name, weight in zip(names,coeffs):
        w[name+side]=(1-head)*(1-neck)*leg*weight
    return w


groups={n:body.vertex_groups.new(name=n) for n in bones}
for v in body.data.vertices:
    for n,w in weights(v.co).items():
        if w>0: groups[n].add([v.index],w,'REPLACE')
arm=bpy.data.armatures.new('Wapiti skeleton')
rig=bpy.data.objects.new('Bull | FK',arm)
bull.objects.link(rig)
bpy.ops.object.select_all(action='DESELECT')
bpy.context.view_layer.objects.active=rig
rig.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
for n,(a,b,parent) in bones.items():
    bone=arm.edit_bones.new(n)
    bone.head=a
    bone.tail=b
    if parent: bone.parent=arm.edit_bones[parent]
bpy.ops.object.mode_set(mode='OBJECT')
arm.display_type='STICK'
for obj in [body,details]:
    obj.parent=rig
    mod=obj.modifiers.new('Wapiti','ARMATURE')
    mod.object=rig
    mod.use_deform_preserve_volume=True


def pose(frame, label, height, pitch, neck, head, near_front, far_front, near_hind, far_hind):
    """Absolute change from rest in the sagittal plane, positive raises muzzle."""
    values=[pitch,neck,head,*near_front,*near_hind,*far_front,*far_hind]
    turns=dict(zip(bones,values))
    for n, (a,b,parent) in bones.items():
        pb=rig.pose.bones[n]
        turn=Matrix.Rotation(-radians(turns[n]-turns.get(parent,0)),3,'Y')
        base=pb.bone.matrix_local.to_3x3()
        pb.rotation_quaternion=(base.inverted()@turn@base).to_quaternion()
        pb.keyframe_insert('rotation_quaternion',frame=frame)
    rig.location.z=height
    rig.keyframe_insert('location',frame=frame)
    scene.timeline_markers.new(label,frame=frame)


pose(1,'Alert',0,0,0,0, (0,0,0,0), (1,1,8,0), (0,0,0,0), (0,1,8,0))
pose(20,'Bolt',.020,-3,-23,-10, (20,43,65,18), (0,5,-39,-60), (-26,-22,-51,-71), (24,31,24,11))
pose(40,'Leap',.71,10,-13,4, (24,58,-31,-85), (12,38,-64,-89), (-21,-10,-54,-80), (2,9,-53,-80))
scene.frame_start=1
scene.frame_end=40
scene.frame_set(1)
scene.render.fps=24
rig.animation_data.action.name='Study | alert, bolt, leap'
rig.select_set(False)
for o in [body,details]:
    o.data.calc_loop_triangles()
    print(o.name,len(o.data.loop_triangles),'tris')
for ar in bpy.context.screen.areas:
    if ar.type=='VIEW_3D':
        ar.spaces.active.shading.color_type='VERTEX'
        ar.spaces.active.region_3d.view_location=(0.28,0,1.49)
        ar.spaces.active.region_3d.view_distance=5.4
        ar.spaces.active.region_3d.view_rotation=V((-2.8,7,-1)).to_track_quat('-Z','Y')
for frame in (1,20,40):
    scene.frame_set(frame)
    dg=bpy.context.evaluated_depsgraph_get()
    feet=details.evaluated_get(dg)
    for obj in (body,details):
        assert all(abs(sum(g.weight for g in v.groups)-1)<.001 for v in obj.data.vertices)
    soles=[]
    for group in details.vertex_groups:
        if 'pastern' in group.name.lower():
            soles.append(round(min((feet.matrix_world@v.co).z for v in feet.data.vertices
                                   if any(g.group == group.index for g in v.groups)),3))
    print('Hoof heights (m)',frame,soles)
scene.frame_set(1)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'bull.blend'),compress=True)
if 'proof' in sys.argv:
    from bull_proof import shoot
    shoot(scene,bull,rig,PROOF)
