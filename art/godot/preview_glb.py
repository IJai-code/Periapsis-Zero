"""A quick look at an exported GLB: a sun, a sky, a camera, Eevee, small.

    blender -b --factory-startup --python art/godot/preview_glb.py -- <glb> <out.png> cx cy cz tx ty tz [lens]

(Blender axes: z up.)
"""
import math
import sys

import bpy
from mathutils import Vector

a = sys.argv[sys.argv.index('--') + 1:]
glb, out = a[0], a[1]
cam_at = Vector(tuple(float(v) for v in a[2:5]))
look = Vector(tuple(float(v) for v in a[5:8]))
lens = float(a[8]) if len(a) > 8 else 32.0
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
bpy.ops.import_scene.gltf(filepath=glb)
bpy.ops.mesh.primitive_plane_add(size=60)
g = bpy.context.object
m = bpy.data.materials.new('ground')
m.use_nodes = True
m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.16, 0.14, 0.11, 1)
m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 0.95
g.data.materials.append(m)
sun = bpy.data.lights.new('sun', 'SUN')
sun.energy = 3.5
sun.angle = math.radians(1.5)
so = bpy.data.objects.new('sun', sun)
sc.collection.objects.link(so)
so.rotation_euler = (math.radians(55), 0, math.radians(-35))
w = bpy.data.worlds.new('w')
w.use_nodes = True
sky = w.node_tree.nodes.new('ShaderNodeTexSky')
w.node_tree.links.new(sky.outputs[0], w.node_tree.nodes['Background'].inputs[0])
w.node_tree.nodes['Background'].inputs[1].default_value = 0.35
sc.world = w
cd = bpy.data.cameras.new('c')
cd.lens = lens
co = bpy.data.objects.new('c', cd)
sc.collection.objects.link(co)
co.location = cam_at
co.rotation_euler = (look - cam_at).to_track_quat('-Z', 'Y').to_euler()
sc.camera = co
sc.render.engine = 'BLENDER_EEVEE'
sc.render.resolution_x, sc.render.resolution_y = 960, 540
sc.view_settings.view_transform = 'AgX'
sc.render.filepath = out
bpy.ops.render.render(write_still=True)
