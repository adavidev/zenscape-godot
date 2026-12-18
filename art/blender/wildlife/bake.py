"""Bake the Blender studies to temporary pose arrays for the Godot art stage."""
from pathlib import Path
import struct, bpy
from mathutils import Vector
out=Path('scratch/wildlife')
out.mkdir(parents=True,exist_ok=True)

def tint(mat):
    if not mat.use_nodes: return mat.diffuse_color[:3]
    for node in mat.node_tree.nodes:
        if node.type=='BSDF_PRINCIPLED':
            socket=node.inputs['Base Color']
            if not socket.is_linked: return socket.default_value[:3]
    return None

def bake(species,name,frame):
    bpy.context.scene.frame_set(frame)
    deps=bpy.context.evaluated_depsgraph_get()
    if species=='Bull elk':
        objects=bpy.data.collections[species].all_objects
        center=Vector()
    else:
        root=bpy.data.objects[species]
        objects=root.children_recursive
        center=root.matrix_world.translation
    positions=bytearray()
    normals=bytearray()
    colors=bytearray()
    for ob in objects:
        obj=ob.evaluated_get(deps)
        transform=obj.matrix_world
        if obj.type!='MESH' or obj.hide_render or abs(transform.determinant())<1e-9: continue
        normal=transform.inverted().transposed().to_3x3()
        m=obj.to_mesh(preserve_all_data_layers=True,depsgraph=deps)
        m.calc_loop_triangles()
        paint=m.color_attributes.get('Plumage') or m.color_attributes.get('Coat')
        tints=[tint(mat) for mat in m.materials]
        for tri in m.loop_triangles:
            for idx in ([0,2,1] if transform.determinant()>0 else [0,1,2]):
                v,c=tri.vertices[idx],tri.loops[idx]
                p=transform@m.vertices[v].co-center
                n=(normal@m.corner_normals[c].vector).normalized()
                col=tints[tri.material_index] or paint.data[c if paint.domain=='CORNER' else v].color[:3]
                positions.extend(struct.pack('<3f',p.x,p.z,-p.y))
                normals.extend(struct.pack('<3f',n.x,n.z,-n.y))
                colors.extend(struct.pack('<4f',*col,1))
        obj.to_mesh_clear()
    assert positions
    print(name,len(positions)//36)
    (out/(name+'.pose')).write_bytes(positions+normals+colors)

if 'Bull elk' in bpy.data.collections:
    for key,f in [('elk',1),('bolt',20),('leap',40)]: bake('Bull elk',key,f)
else:
    for species in ('Drake','Hen'):
        for key,f in [('drake',1),('alert',20),('launch',40),('flight',60)]:
            bake(species,key if species=='Drake' else ('hen' if f==1 else 'hen'+key),f)
