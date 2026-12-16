"""Blender 5.2. python3 tools/blender.py run --factory art/blender/ducks/mallards.py"""
from pathlib import Path
from math import cos, sin, tau, radians, sqrt
from functools import lru_cache
import random
import bpy
import bmesh
from mathutils import Vector, Euler

HERE = Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
frames = (1, 20, 40, 60)
for t, label in zip(frames, ('Drift', 'Alert', 'Run', 'Flight')):
    scene.timeline_markers.new(label, frame=t)
scene.frame_end = frames[-1]

def paint(name, rough):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nodes = m.node_tree.nodes
    bs = nodes.get('Principled BSDF')
    bs.inputs['Roughness'].default_value = rough
    bs.inputs['Specular IOR Level'].default_value = .22
    c = nodes.new('ShaderNodeVertexColor')
    c.layer_name = 'Plumage'
    c.location = (-480, 150)
    m.node_tree.links.new(c.outputs['Color'], bs.inputs['Base Color'])
    return m

mat = paint('River feathers', .78)

@lru_cache(None)
def rgb(code):
    return tuple((int(code[i:i+2],16)/255.)**2.2 for i in (0,2,4))

def cm(v):
    return Vector(v)*.01

def node(name, parent, loc, data=None):
    obj = bpy.data.objects.new(name, data)
    collection.objects.link(obj)
    obj.parent = parent
    obj.location = cm(loc)
    if data is None:
        obj.empty_display_size = .022
        obj.empty_display_type = 'PLAIN_AXES'
    return obj

def pose(obj, angles, scales=None):
    for i,(t,a) in enumerate(zip(frames,angles)):
        obj.rotation_euler = Euler(tuple(map(radians,a)))
        obj.keyframe_insert(data_path='rotation_euler',frame=t)
        if scales:
            obj.scale = (scales[i],)*3
            obj.keyframe_insert(data_path='scale', frame=t)
    # Keys describe alternative sculpts, not an interpolated take-off.
    for curve in obj.animation_data.action.layers[0].strips[0].channelbag(obj.animation_data.action_slot).fcurves:
        for k in curve.keyframe_points:
            k.interpolation = 'CONSTANT'

class Part:
    """Author in centimetres. Islands in one part share a pivot and material."""
    def __init__(self):
        self.verts, self.faces, self.color, self.smooth = [], [], [], []
        self.paint = {}

    def loft(self, rings, palette, smooth=True, grain=.038):
        offset = len(self.verts)
        n = len(rings[0])
        for ring in rings:
            self.verts.extend(cm(v) for v in ring)
        def panel(face,band,j):
            self.faces.append(face)
            c = palette if isinstance(palette,str) else palette(band,j)
            gain = rng.uniform(1-grain,1+grain)
            self.color.append(tuple(v*gain for v in rgb(c))+(1,))
            self.smooth.append(smooth)
        panel(tuple(range(offset,offset+n)),0,0)
        for i in range(len(rings)-1):
            for j in range(n):
                a = offset+i*n+j
                b = offset+i*n+(j+1)%n
                panel((a,a+n,b+n,b),i,j)
        end = len(self.verts)
        panel(tuple(range(end-1,end-n-1,-1)),len(rings)-2,0)

    def xloft(self, points, palette, n=14):
        self.loft([[(x,w*cos(tau*j/n), (hi+lo+(hi-lo)*sin(tau*j/n))*.5)
                   for j in range(n)] for x,w,lo,hi in points],palette)

    def zloft(self, points, palette, n=14):
        self.loft([[(x+d*cos(tau*j/n),w*sin(tau*j/n),z)
                    for j in range(n)] for z,x,d,w in points],palette)

    def oval(self, c, size, color, n=8, rot=0):
        turn = Euler((0,radians(rot),0)).to_matrix()
        self.loft([[Vector(c)+turn@Vector((size[0]*cos(t)*cos(tau*j/n),
                    size[1]*cos(t)*sin(tau*j/n),size[2]*sin(t))) for j in range(n)]
                    for t in (-1.40,-.8,0,.8,1.40)],color)

    def plume(self, start, tip, width, color, edge=None, axis=(0,0,1), bow=0):
        a,b = Vector(start),Vector(tip)
        chord = Vector(axis).normalized()
        norm = (b-a).cross(chord).normalized()
        rings = []
        for t,w in ((0,.32),(.42,.97),(.78,.90),(.95,.51),(1,.09)):
            p = a.lerp(b,t)+norm*(bow*4*t*(1-t))
            rings.append([p+chord*(u*width*w)+norm*(v*width*w)
                          for u,v in ((-1,0),(0,.23),(1,0),(0,-.23))])
        self.loft(rings,lambda i,j: (edge if edge and i>=2 else color),True,.06)

    def marking(self, outline, surface, tone):
        # Paint narrow markings directly on the curvature, with a paper-thin back.
        offset = len(self.verts)
        pts = [Vector(surface(x,z)) for x,z in outline]
        center = sum(pts,Vector())/len(pts)
        self.verts.extend(cm(p) for p in pts+[center])
        for i in range(len(pts)):
            v = (offset+i,offset+(i+1)%len(pts),offset+len(pts))
            self.faces.append(v)
            self.color.append(rgb(tone)+(1,))
            self.smooth.append(True)

    def finish(self,name,parent,pivot=(0,0,0),material=mat):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts,[],self.faces)
        mesh.update()
        layer = mesh.color_attributes.new(name='Plumage',type='BYTE_COLOR',domain='CORNER')
        for f,c,s in zip(mesh.polygons,self.color,self.smooth):
            f.use_smooth = s
            for k in f.loop_indices:
                layer.data[k].color=self.paint.get(mesh.loops[k].vertex_index,c)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        if 'Body' in name or 'Folded' in name:
            for f in bm.faces:
                if len(f.verts)==3 and f.normal.y*f.calc_center_median().y<0:
                    f.normal_flip()
        bm.to_mesh(mesh)
        bm.free()
        mesh.materials.append(material)
        return node(name,parent,pivot,mesh)

ivory='F4EBD3'
black='241E24'
ink='34303A'
blue='3651A4'
body_sections = [(-22,1.4,4.7,6.0),(-19,4.2,1.4,6.8),(-14,6.9,-2,8.1),
    (-7,8.8,-4,9.6),(1,9.4,-4.7,10.0),(7,9.0,-4.2,10.6),(11,8.1,-3.1,11.1),
    (15,6.6,-1.6,11.6),(18,4.8,1.0,11.9),(20,2.8,3.4,10.6),(20.9,.8,5.7,8.7)]

def hull(hen,root):
    p=Part()
    def band(i,j):
        alt = sin((j+.5)*tau/16)
        if hen:
            if alt < -.4: return 'BD8752'
            if alt > .4: return '77482F'
            return 'A66938' if i<7 else 'B77943'
        if i<2: return '272836'
        if i>=6 and alt>-.74: return ('7D3625','883D29','94482F')[min(i-6,2)]
        if i==5 and alt>-.35: return '843B29'
        if alt>.45:return '675446'
        return 'DACFBB' if alt<-.2 else 'C1BAAB'
    p.xloft(body_sections,band,16)
    for i in range(2,len(body_sections)):
        for j in range(16):
            h=sin(j*tau/16)
            if hen:
                hue = '674B37' if h>.25 else '846040' if h>-.30 else 'AC855E'
            else:
                hue = 'D2CABA' if h<-.6 else 'A39F97' if h<.38 else '817062'
                if i>=6 and h>-.82: hue = '693E33' if h<.5 else '5C3630'
                if i==5 and h>.20: hue='724936'
            p.paint[16*i+j]=tuple(c*rng.uniform(.94,1.07) for c in rgb(hue))+(1,)
    for j in range(-3,4):
        p.plume((-14,j*1.18,5.2),(-26+.55*abs(j),j*1.55,7.7-.2*abs(j)),
                1.13, '7B5136' if hen else '534940','D6B27D' if hen else ivory,(0,1,0))
    if not hen:
        for s in (-1,1):
            p.oval((-19,s*1.7,7.8),(4.7,1.15,1.1),black,8,15)
            p.oval((-22,s*1.7,9.65),(1.75,.92,.66),black,8,64)
            p.oval((-21.2,s*1.7,10.82),(1.5,.56,.39),black,8,-8)
    # Stagger the short breast feathers independently of the wing pattern.
    marks = rng if hen else random.Random(83)
    for side in (-1,1):
        def surface(x,z):
            for a,b in zip(body_sections,body_sections[1:]):
                if a[0]<=x<=b[0]:
                    _,r,l,h=[m+(n-m)*(x-a[0])/(b[0]-a[0]) for m,n in zip(a,b)]
                    return x,side*(.04+r*sqrt(max(0,1-((2*z-h-l)/(h-l))**2))),z
        for i in range(5):
            for j in range(10):
                x=-13+j*3.15+1.3*(i%2)+marks.uniform(-.4,.4)
                z=.5+i*1.69+marks.uniform(-.25,.25)
                if x<-9 and i==0 or x>14 and i==0 or i>2 and x<6: continue
                if not hen and (x<10 or marks.random()<.24): continue
                a=marks.uniform(.76,1.15) * (1 if hen else .72)
                p.marking([(x-1.25*a,z-.58),(x+.25,z-.33),(x+1.29*a,z+.65),
                        (x-.23,z+.29),(x-.93*a,z-.05)],surface,marks.choice(['50382A','654633','76573D'] if hen else ['774C3C','62392F','80503D']))
    torso=p.finish('Body',root)
    pose(torso,[(0,0,0),(0,-4,0),(0,-17,0),(0,3,0)])
    return torso

def head(hen,body):
    p=Part()
    neckline=[(-3,0,4.3,4.5),(0,0,4.7,4.8),(3,0,3.9,4.1),(4.3,0,3.58,3.8),
              (5.15,0,3.43,3.54),(7,0,3.3,3.42),(9,.2,3.52,3.7),(10,.2,3.64,3.94)]
    p.zloft(neckline,lambda i,j: ('896444' if hen else ('59372F' if i<3 else ivory if i==3 else '104540')))
    neck=p.finish('Neck',body,(13.2,0,7.9))
    pose(neck,[(0,16,0),(0,5,0),(0,44,0),(0,78,0)])
    p=Part()
    # Carry the hen's eye stripe toward the nape and taper it to the bill.
    profile = [(-4,.1,2.2,2.7),(-3.15,.45,3.9,3.7),(-1.7,.7,5,4.34),(-.35,.5,5.33,4.5),
               (1.6,0,5.25,4.45),(2.85,-.4,4.75,4.15),(4.25,-.9,3.87,3.45),
               (5.08,-1,2.7,2.38),(5.46,-1,1.05,1.1)]
    rings=[]
    for i,(h,x,d,w) in enumerate(profile):
        ring=[]
        for j in range(20):
            t=tau*j/20
            xx=x+d*cos(t)
            col = (['A88561','B79771','C9AF84','AF885E','6C4228','C8A778','83512C','6C4329','583921'] if hen else
                   ['183035','1E4243','15504D','15564E','225D52','215650','194143','19353E','162D35'])[i]
            if hen and i==4 and abs(sin(t))<.5: col='C7904E'
            if hen and i==5 and abs(sin(t))<.5: col='A36E3D'
            light = (1+.14*cos(3*t+i*1.7)+.08*sin(5*t-i)) if not hen else (1+.07*cos(4*t+i))
            p.paint[20*i+j]=tuple(q*light for q in rgb(col))+(1,)
            lift = (.30*cos(t)-.17*cos(2*t)) if i in (3,4,5) else 0
            ring.append((xx,w*sin(t),h+lift-.6 if i==4 else h+lift))
        rings.append(ring)
    p.loft(rings,'715439')
    p.xloft([(3.4,2.6,-2.4,1.98),(5.1,2.11,-2.13,.64),(7,1.83,-2.08,-.35),
              (9.4,2.16,-2.30,-.82),(10.8,2.03,-2.38,-1.0),(11.65,1.41,-2.32,-1.23),
              (11.94,.55,-2.19,-1.52)],
             lambda i,j: ('5B4030' if hen and i<3 and j<6 else
                         'DE7729' if hen and j<6 else 'D3A635' if j<6 else 'BC651E'),12)
    p.oval((11.48,0,-1.34),(.55,.66,.23),ink,8,22)
    for s in (-1,1):
        p.oval((6.35,1.02*s,-.05),(.62,.29,.16),'593E1D',6,22)
        y=4.14*s
        p.oval((1.39,y,1.13),(.99,.38,.94),'593722' if hen else '102C28',9)
        if hen:
            p.oval((.32,4.16*s,2.18),(2.64,.175,.365),'E6CB99',8,-6)
            p.oval((-.82,4.24*s,1.06),(2.9,.29,.48),'593B28',8,-3)
        p.oval((1.44,4.40*s,1.16),(.78,.25,.75),'A96224',10)
        p.oval((1.47,4.52*s,1.19),(.67,.24,.67),'201514',10)
        p.oval((1.63,4.74*s,1.5),(.167,.075,.164),'FFF9D8',6)
    skull=p.finish('Head and bill',neck,(.2,0,10.1))
    pose(skull,[(0,-10,12) if hen else (0,-13,-5),(0,-4,9),(0,-31,0),(0,-81,0)])

def folded(body,s,hen):
    p=Part()
    # Shell, then curved panels laid close to the same contour.
    origin=(-5,s*6.53,5.48)
    p.loft([[Vector(origin)+Vector((12.35*cos(t)*cos(tau*j/24),3.37*cos(t)*sin(tau*j/24),4.21*sin(t)))
             for j in range(24)] for t in (-1.45,-1.03,-.65,-.34,0,.34,.65,1.03,1.45)],
           '73462A' if hen else '827A70')
    for k in range(4):
        p.plume((-7,7.15*s,3+k),(-20.65+k*.5,(5.3+.35*k)*s,6.65+k*.46),.79,
                 '44342F' if hen else '49444A','987E67')
    def surf(x,z):
        r=1-((x+5)/12.35)**2-((z-5.48)/4.21)**2
        return x,s*(6.53+3.37*sqrt(max(r,0))+.085),z
    for k in range(6):
        x=-13.5+k*1.65
        z=4.1-.115*k+.10*cos(k*1.8)
        for bottom,top,c in [(-.3,.15,ivory),(.15,.48,'252437'),(.48,1.72,blue if k%2 else '364E7C'),
                             (1.72,2.02,ink),(2.02,2.5,ivory)]:
            p.marking([(x-1.3,z+bottom+.09),(x+.36,z+bottom),(x+top*.62+.36,z+top),
                       (x+top*.62-1.3,z+top+.09)],surf,c)
    for i in range(3):
        for j in range(4):
            x=4.0-j*3.65-i*1.05
            z=6.47+i*.96+rng.uniform(-.14,.14)
            if j==0: z-=1.5
            stripe = rng.choice(['74422C','805439','563621']) if hen else rng.choice(['978674','AB9E8D','857865'])
            p.marking([(x+2,z),(x+.24,z+.84),(x-2.9,z+.58),(x-3.81,z-.12),(x-2.65,z-.52)],
                      surf, stripe)
    for j in range(4):
        p.plume((3-j,6.1*s,8.65),(-12.0-j*1.5,s*(5.1+.35*j),8.36-j*.43),1.15,
                '734427' if hen else '766957','A3774D' if hen else '9E8F77',(0,1,0))
    obj=p.finish('Folded wing',body)
    pose(obj,[(0,0,0)]*4,[1,1,0,0])

def wing(body,s,hen):
    p=Part()
    # Wings sweep back to the wrist, then angle out to the primaries.
    def section(y,front,back,z,h):
        return [(front+(back-front)*t,y*s,z+h*u) for t,u in
                ((0,0),(.08,.68),(.31,1),(.72,.57),(1,0),(.68,-.44),(.22,-.6))]
    p.loft([section(*r) for r in [(0,5,-10,0,2.7),(9,5.5,-11,1,2.4),
            (17,4.1,-10.5,1.8,2),(24,6.2,-6,2.2,1.25),(33,4,-3,2.6,.5)]],
            lambda i,j: ('745039' if hen else '867869') if j<4 else 'DED3BF')
    for j in range(10):
        x=4.8-j*1.12
        y=42.6-j*.38-.122*j*j
        p.plume((x,20*s,2),(2-j*1.98,y*s,3-.22*j),1.65,
                 '594D46' if j%2 else '494141','342E30',axis=(1,0,0),bow=-.4*s)
    for j in range(10):
        y=2+j*2.03
        end=-17.8+.25*j
        p.plume((-4,s*y,1),(end,(y+3)*s,1),1.6,blue,ivory,(0,1,0))
        p.plume((-4,s*y,1.3),(end+1.15,(y+3)*s,1.48),1.52,ink,ink,(0,1,0))
        p.plume((-4,s*y,1.64),(end+2.16,(y+3)*s,1.95),1.54,
                '344CA7' if j%2 else '394691','344896',(0,1,0))
        p.plume((0,s*y,2.3),(-9,(y+2)*s,2.5),1.54,'735541' if hen else '8F7E68',ivory,(0,1,0))
    for j in range(13):
        y=j*2.25
        p.plume((3.8,s*y,2.85),(-6+j*.31,s*(y+4.2),3.25),1.69,'865F40' if hen else '8C7F70',
                'B69971' if hen else 'A89885',(0,1,0))
    obj=p.finish('Spread wing',body,(6,s*5.7,7.4))
    pose(obj,[(0,0,0),(0,0,0),(62*s,8,-14*s),(8*s,-4,-7*s)], [0,0,1,1])

def foot(body,s):
    p=Part()
    p.zloft([(-8,-1,.78,.72),(-6,-.8,.65,.58),(-2,0,.93,.91),(0,0,1,1)],'D9631C',7)
    p.xloft([(-2,.4,-8.64,-7.72),(-.5,1,-8.85,-7.58),(4,2.52,-9,-8.15),(5.6,2.8,-8.8,-8.37)],'E66D20',7)
    for j in (-1,0,1):
        p.plume((-.75,0,-8.27),(6.4-abs(j)*.47,j*2.9,-8.63),.4,'FC8A27',axis=(0,1,0))
    obj=p.finish('Web',body,(-4,3.8*s,-2.4))
    pose(obj,[(25*s,39,0),(15*s,16,0),(16*s,39+46*s,0),(6*s,114,0)])

for hen in (False,True):
    rng=random.Random(714)
    name='Hen' if hen else 'Drake'
    collection=bpy.data.collections.new(name)
    scene.collection.children.link(collection)
    root=node(name,None,(0,60 if hen else -60,0))
    if hen: root.scale=(.934,)*3
    body=hull(hen,root)
    head(hen,body)
    for s in (1,-1):
        folded(body,s,hen)
        wing(body,s,hen)
        foot(body,s)
    for frame in (1,40,60):
        scene.frame_set(frame)
        points = []
        tris = 0
        for ob in collection.objects:
            if ob.type=='MESH' and ob.scale.x:
                points.extend(ob.matrix_world@v.co for v in ob.data.vertices)
                tris += sum(len(f.vertices)-2 for f in ob.data.polygons)
        bounds=[round(max(p[i] for p in points)-min(p[i] for p in points),3) for i in range(3)]
        print(name,frame,tris,bounds)
scene.frame_set(1)
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        space=area.spaces.active
        space.region_3d.view_distance=2.0
        space.shading.color_type='VERTEX'
        space.overlay.show_overlays=False
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'mallards.blend'), compress=True)
