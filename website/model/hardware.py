"""Generate the display assembly and milled base using Blender 5.1's bpy.
Run with Blender's Python or a Python 3.13 environment containing bpy==5.1.2.
Coordinates below are in cm, Y up and +Z towards the viewer (glTF)."""
import math
from pathlib import Path
import bpy

bpy.ops.wm.read_factory_settings(use_empty=True)
root = Path(__file__).resolve().parents[1]
parts = {}


def rounded(part, x, y, z, w, h, d, r, bevel=.02, axis='y', steps=6, uv=None):
    # Sweep a rounded rectangle around the cross section of a machined edge.
    v, faces, coords = parts.setdefault(part, ([], [], []))
    offset = len(v)
    count = 4 * (steps + 1)
    rings = [(0, bevel), (.29, .29 * bevel), (1, 0)]
    profile = [(-d/2 + t*bevel, b) for t, b in rings]
    profile += [(-u, b) for u, b in reversed(profile)]
    for k, (depth, inset) in enumerate(profile):
        for corner in range(4):
            cx = (w/2 - r) * (1 if corner in (0, 3) else -1)
            cy = (h/2 - r) * (1 if corner in (0, 1) else -1)
            for j in range(steps+1):
                a = (corner + j/steps)*math.pi/2
                u, t = cx+math.cos(a)*(r-inset), cy+math.sin(a)*(r-inset)
                px, py, pz = {'y':(u, depth, -t), 'z':(u, t, depth), 'x':(depth,t,-u)}[axis]
                v.append((x+px, -z-pz, y+py))
                coords.append(((u/w+.5+uv[0])/16, (5-uv[1]+.5+t/h)/6) if uv else (u/w+.5,t/h+.5))
        if k:
            start = offset+count*(k-1)
            for j in range(count):
                a, b = start+j, start+(j+1)%count
                faces.append((a,b,b+count,a+count))
    faces.append(tuple(range(offset,offset+count))[::-1])
    faces.append(tuple(range(len(v)-count,len(v))))


# Frame, gasket, glass. The display is a discrete assembly articulated in Three.
rounded('Lid', 0,10.4,0, 32,20.8,.43, 1.12,.135,'z',12)
rounded('Gasket', 0,10.4,.206, 31.88,20.68,.095,1.07,.04,'z',12)
rounded('Glass',0,10.4,.25, 31.74,20.54,.04,1,.015,'z',12)
rounded('Hinge',0,.015,0, 26.9,.54,.86,.26,.165,'z')
rounded('Base',0,-.55,10.81,32,22.12,1.16,1.3,.37,'y',12)
rounded('Top',0,-.13,10.81,32,22.12,.35,1.3,.065,'y',12)
rounded('Well',0,.042,6.79,27.7,11.45,.04,.4,.015)
rounded('Inset',0,.05,17.03,14.08,8.06,.035,.51,.014)
rounded('Trackpad',0,.068,17.03,13.97,7.95,.028,.48,.012)
rounded('Grip',0,-.07,21.864, 6.8,.19,.03,.09,.009,'z')
for sign in [-1,1]:
    rounded('Speakers', sign*14.78,.053,6.79,1.19,11.24,.017,.15,.006)
    for p in [1.68,3.22,4.76]:
        rounded('Socket',sign*15.997,-.437,p,.99,.4,.028,.186,.01,'x')
        rounded('Port',sign*16.012,-.437,p,.84,.279,.012,.133,.005,'x')
    rounded('Port',sign*16.005,-.437,6.43,.424,.424,.026,.211,.01,'x')
    rounded('Vent',sign*15.89,-.81,7.5,9.8,.105,.028,.052,.01,'x')
    for p in [1.1,20.6]:
        rounded('Feet',sign*14.6,-1.13,p,1.42,1.42,.16,.709,.055)

# Key coordinates double as an atlas index for the legend texture.
rows = [[1.45]+[1]*12+[1.15], [1]*13+[1.65], [1.48]+[1]*12+[1.23],
        [1.8]+[1]*11+[1.8], [2.28]+[1]*10+[2.28],
        [1,1,1,1.33,5.25,1.33,1,1,1,1]]
for row, widths in enumerate(rows):
    pitch = 27.35 / sum(widths)
    left = -13.675
    for col, size in enumerate(widths):
        width = pitch * size
        rounded('Keys',left+width/2,.122,2.163+row*1.854,width-.122,1.71,.165,.16,.055,
                'y',3,(col,row))
        left += width

for name, (vertices, polys, coords) in parts.items():
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], polys)
    uv = mesh.uv_layers.new()
    for loop in mesh.loops:
        uv.data[loop.index].uv = coords[loop.vertex_index]
    for face in mesh.polygons:
        face.use_smooth = True
    obj = bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    obj.modifiers.new('Polished edges','WEIGHTED_NORMAL').weight = 65

bpy.ops.export_scene.gltf(filepath=str(root/'public'/'notebook.glb'), export_format='GLB',
                          export_apply=True, export_materials='NONE', export_yup=True)
