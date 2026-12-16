"""A lit patch of alpine grass for the Blender proof renders only."""
import bpy
import random
from math import cos, sin
from mathutils import Vector as V


def stand():
    rng=random.Random(28)
    u=rng.uniform
    shell=[]
    def tone(name,c):
        m=bpy.data.materials.new(name)
        m.use_nodes=True
        shader=m.node_tree.nodes['Principled BSDF']
        shader.inputs['Base Color'].default_value=(*c,1)
        shader.inputs['Roughness'].default_value=.93
        return m
    rock=[tone('Shale',c) for c in [(.126,.127,.144),(.156,.159,.155),(.175,.167,.149),(.102,.112,.127)]]
    moss=[tone('Turf',c) for c in [(.078,.095,.041),(.086,.102,.052),(.121,.119,.053)]]
    grass=[tone('Sedge',c) for c in [(.172,.223,.061),(.305,.276,.082),(.436,.379,.129),(.111,.152,.044),(.457,.136,.029),(.639,.45,.132)]]
    def stone(pos,scales,pal,sub=2):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub,location=pos)
        o=bpy.context.object
        for v in o.data.vertices:
            v.co *= u(.88,1.13)
        for m in pal: o.data.materials.append(m)
        for f in o.data.polygons:
            f.material_index=rng.randrange(len(pal))
        o.scale=scales
        return o
    stone((0,0,-.176),(2.04,1.8,.186),moss,3)
    for i in range(13):
        x=u(-1.83,1.84)
        y=rng.choice([-1,1])*u(.48,1.11)
        r=u(.03,.17)
        stone((x,y,-.04),(r,r*.8,r*.62),rock,1)
    for i in range(5):
        x=u(-.23,.29)
        y=u(-.32,.41)
        sc=u(.28,.46)
        shell.append(stone((x,y,.069),(sc,sc*.94,sc*1.28),rock))
    verts,faces,indices=[],[],[]
    def tri(a,b,c,color):
        i=len(verts)
        verts.extend([a,b,c])
        faces.append((i,i+1,i+2))
        indices.append(color)
    for i in range(1450):
        a=u(0,6.283)
        r=u(0,1)**.5
        x,y=1.95*r*cos(a),1.62*r*sin(a)
        z=.004-.15*r*r
        h=u(.044,.175)
        if -.39<y<.1 and abs(x)<1.14: h*=.37
        p=V((x,y,z))
        for j in range(6):
            v=V((u(-.01,.01),u(-.011,.011),0))
            end=p+V((u(-.084,.037),u(-.064,.064),h*u(.65,1.32)))
            tri(p+v,p-v,end,rng.randrange(4))
        if h>.10 and rng.random()<.13:
            t=p+V((-.042,0,h*1.5))
            tri(p,p+V((.006,0,0)),t,1)
            for j in range(6):
                tri(t,t+V((.022*cos(j),.022*sin(j),.018)),t+V((.022*cos(j+1),.022*sin(j+1),.014)),rng.choice([4,5]))
    me=bpy.data.meshes.new('Meadow')
    me.from_pydata(verts,[],faces)
    ob=bpy.data.objects.new('Meadow',me)
    bpy.context.scene.collection.objects.link(ob)
    for m in grass: me.materials.append(m)
    for i,f in zip(indices,me.polygons): f.material_index=i
    return shell


def shoot(scene,bull,rig,out):
    out.mkdir(exist_ok=True,parents=True)
    scene.render.engine='CYCLES'
    scene.cycles.samples=10
    scene.cycles.use_denoising=True
    scene.cycles.max_bounces=2
    scene.render.resolution_percentage=100
    scene.render.resolution_x=1170
    scene.render.resolution_y=1080
    scene.view_settings.view_transform='AgX'
    scene.view_settings.look='AgX - Medium High Contrast'
    world=bpy.data.worlds.new('Dawn')
    world.use_nodes=True
    world.node_tree.nodes['Background'].inputs['Color'].default_value=(.39,.53,.62,1)
    scene.world=world
    def light(at,color,power,size):
        bpy.ops.object.light_add(type='AREA',location=at)
        obj=bpy.context.object
        obj.data.energy=power
        obj.data.color=color
        obj.data.shape='DISK'
        obj.data.size=size
        obj.rotation_euler=(V((0,0,1.4))-obj.location).to_track_quat('-Z','Y').to_euler()
    light((4,-4,6),(1,.86,.7),630,3)
    light((-2,2,4),(1,.69,.36),800,2.4)
    light((-3,-4,3),(.62,.8,1),195,4)
    shell=stand()
    bpy.ops.object.camera_add()
    cam=bpy.context.object
    cam.data.type='ORTHO'
    scene.camera=cam
    for f,pos,target,width,name in [(1,(3.8,-9,2.47),(.19,0,1.51),4.04,'alert'),
                                    (1,(8.8,-6,2.91),(.13,0,1.54),4.14,'three'),
                                    (20,(2,-10,1.94),(.19,0,1.51),4.24,'bolt'),
                                    (40,(2,-10,2.43),(.14,0,1.92),4.93,'leap')]:
        scene.frame_set(f)
        for ob in shell: ob.hide_render=f!=40
        cam.location=pos
        cam.data.ortho_scale=width
        cam.rotation_euler=(V(target)-V(pos)).to_track_quat('-Z','Y').to_euler()
        scene.render.filepath=str(out/(name+'.png'))
        bpy.ops.render.render(write_still=True)
