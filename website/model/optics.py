"""Blender 5.1. Lathe-turned parts for the camera detail."""
import math
from pathlib import Path
import bpy

bpy.ops.wm.read_factory_settings(use_empty=True)


def turn(name, section):
    vertices, faces = [], []
    segments = 128
    for j in range(segments):
        angle = math.tau * j / segments
        for radius, depth in section:
            vertices.append((radius*math.cos(angle), -depth, radius*math.sin(angle)))
            i = len(vertices)-1
            k = j*len(section) + len(vertices) % len(section)
            faces.append((i, (i+len(section)) % (segments*len(section)),
                          (k+len(section)) % (segments*len(section)), k))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    for face in mesh.polygons:
        face.use_smooth = True
    part = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(part)
    part.modifiers.new('Chamfer highlights','WEIGHTED_NORMAL')


def ring(name, inner, outer, depth, r=.015):
    turn(name, [(inner+r,0),(outer-r,0),(outer,r),(outer,depth-r),
                (outer-r,depth),(inner+r,depth),(inner,depth-r),(inner,r)])


ring('Barrel',.39,1.12,.43,.035)
ring('Edge',1.117,1.143,.084,.008)
ring('Collar',.49,.91,.21)
ring('Iris',.38,.81,.09)
ring('Stop',.54,.95,.11)
ring('Trim',.822,.89,.055)
ring('Rim',.88,1.11,.16)
ring('Band',.96,1.05,.031,.008)
for name, radius in [('Glass',.86),('Element',.65)]:
    turn(name,[(radius*.001,0),(radius*.985,0),(radius,.016),(radius,.046)] +
         [(radius*(1-i/20),.047+.19*(1-(1-i/20)**2)) for i in range(1,21)])

bpy.ops.export_scene.gltf(filepath=str(Path(__file__).resolve().parents[1]/'public'/'optics.glb'),
                          export_format='GLB', export_apply=True, export_materials='NONE')
