"""Studio views of the four keyed poses. Run using --blend mallards.blend."""
import bpy
from mathutils import Vector
from pathlib import Path

scene=bpy.context.scene
scene.render.engine='CYCLES'
scene.cycles.samples=12
scene.cycles.use_denoising=True
scene.cycles.max_bounces=3
scene.render.resolution_percentage=100
scene.render.resolution_x=1260
scene.render.resolution_y=748
scene.world=bpy.data.worlds.new('Softbox')
scene.world.color=(.47,.63,.8)
scene.view_settings.view_transform='AgX'
scene.view_settings.look='AgX - Medium High Contrast'
bpy.ops.object.camera_add()
camera=bpy.context.object
scene.camera=camera
camera.data.type='ORTHO'
camera.data.clip_start=.005
floor_mat=bpy.data.materials.new('Water')
floor_mat.use_nodes=True
ns=floor_mat.node_tree.nodes
links=floor_mat.node_tree.links
bs=ns.get('Principled BSDF')
bs.inputs['Base Color'].default_value=(.037,.148,.159,1)
bs.inputs['Metallic'].default_value=.32
bs.inputs['Roughness'].default_value=.28
bump=ns.new('ShaderNodeBump')
noise=ns.new('ShaderNodeTexNoise')
coord=ns.new('ShaderNodeTexCoord')
noise.inputs['Scale'].default_value=14.
noise.inputs['Detail'].default_value=1.5
bump.inputs['Strength'].default_value=.36
bump.inputs['Distance'].default_value=.006
links.new(coord.outputs['Object'],noise.inputs['Vector'])
links.new(noise.outputs['Fac'],bump.inputs['Height'])
links.new(bump.outputs['Normal'],bs.inputs['Normal'])
bpy.ops.mesh.primitive_plane_add(size=16)
floor=bpy.context.object
floor.data.materials.append(floor_mat)
for pos,col,powr,size in [((1,-1,2),(1,.82,.61),45,1.2),((-.8,1.1,1),(1,.72,.4),58,1),((-.7,-1,1.5),(.54,.76,1),17,1.8)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    light=bpy.context.object
    light.rotation_euler=(-Vector(pos)).to_track_quat('-Z','Y').to_euler()
    light.data.color=col
    light.data.size=size
    light.data.energy=powr
out=Path('scratch/duck_art').resolve()
out.mkdir(exist_ok=True,parents=True)
drake=bpy.data.objects['Drake']
hen=bpy.data.objects['Hen']
poses={
    'pair':(1,1.31,(1,-3,1.09),(.249,.16,0),(-.245,-.126,0),.09),
    'watch':(20,1.27,(1,-3,.7),(.226,.14,0),(-.221,-.135,0),.1),
    'run':(40,1.34,(1.3,-3,.44),(.19,.155,.142),(-.26,-.14,.136),.309),
    'flight':(60,1.78,(1.35,-2,1.64),(.32,-.06,.8),(-.34,.10,.8),.81),
}
for label,(frame,width,ang,p,q,z) in poses.items():
    scene.frame_set(frame)
    floor.location.z=-.2 if frame==60 else 0
    if frame==60:
        bs.inputs['Base Color'].default_value=(.19,.36,.48,1)
        bs.inputs['Metallic'].default_value=0
    drake.location=p
    hen.location=q
    hen.rotation_euler.z=.29 if frame!=60 else .04
    camera.data.ortho_scale=width
    camera.location=Vector((0,0,z))+Vector(ang)
    camera.rotation_euler=(-Vector(ang)).to_track_quat('-Z','Y').to_euler()
    scene.render.filepath=str(out/(label+'.png'))
    bpy.ops.render.render(write_still=True)
