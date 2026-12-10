"""Renders the Gengar turntable with Blender (headless):
  blender --factory-startup -b -P render_frames.py -- --glb gengar.glb --out DIR [--frames 360] [--res 512] [--engine EEVEE|CYCLES] [--only N]
Camera slightly raised and looking down (not head-on), transparent background, one full horizontal turn."""
import sys, math, argparse
import bpy
from mathutils import Vector

ap = argparse.ArgumentParser()
ap.add_argument("--glb", required=True); ap.add_argument("--out", required=True)
ap.add_argument("--frames", type=int, default=360); ap.add_argument("--res", type=int, default=512)
ap.add_argument("--engine", default="EEVEE"); ap.add_argument("--only", type=int, default=-1)
ap.add_argument("--elev", type=float, default=16.0, help="camera elevation in degrees")
ap.add_argument("--samples", type=int, default=48)
ap.add_argument("--dist", type=float, default=2.6, help="camera distance in model sizes (smaller = bigger)")
ap.add_argument("--start", type=float, default=0.0, help="start angle in degrees (frame 0 is not head-on)")
ap.add_argument("--look", default="normal", help="normal | ascii (harder light so the ASCII has volume)")
a = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=a.glb)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
# the model's own animation is not used: only the whole piece turns
bpy.context.scene.frame_set(1)

# world bounding box -> centre and size
pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
center, size = (lo + hi) / 2, max((hi - lo).x, (hi - lo).y, (hi - lo).z)

pivot = bpy.data.objects.new("pivot", None); bpy.context.scene.collection.objects.link(pivot)
pivot.location = center
bpy.context.view_layer.update()   # without this the pivot's matrix_world is still identity and the model comes out shifted
# only the model root hangs from the pivot (the meshes keep their chain of empties with its transforms)
for o in bpy.context.scene.objects:
    if o.parent is None and o is not pivot and o.type in ("EMPTY", "MESH"):
        o.parent = pivot; o.matrix_parent_inverse = pivot.matrix_world.inverted()

# camera: raised, looking slightly down at the centre
cam_d = bpy.data.cameras.new("cam"); cam_d.lens = 70
cam = bpy.data.objects.new("cam", cam_d); bpy.context.scene.collection.objects.link(cam)
dist = size * a.dist
el = math.radians(a.elev)
cam.location = center + Vector((0, -dist * math.cos(el), dist * math.sin(el)))
cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
bpy.context.scene.camera = cam

def light(name, kind, loc, energy, color, sz=None):
    d = bpy.data.lights.new(name, kind); d.energy = energy; d.color = color
    if sz is not None: d.size = sz
    o = bpy.data.objects.new(name, d); bpy.context.scene.collection.objects.link(o); o.location = center + Vector(loc) * size
    o.rotation_euler = (center - o.location).to_track_quat("-Z", "Y").to_euler()
if a.look == "ascii":   # hard light from the upper left, almost no fill: the volume reads in the luminance
    light("key", "AREA", (-1.8, -2.0, 3.0), 1500 * size, (1.0, 1.0, 1.0), 1.6 * size)
    light("rim", "AREA", (2.4, 1.8, 1.0), 500 * size, (0.8, 0.6, 1.0), 2.0 * size)
    light("fill", "AREA", (2.0, -1.4, 0.4), 30 * size, (0.7, 0.75, 1.0), 3.0 * size)
else:
    light("key", "AREA", (-1.6, -2.2, 2.4), 900 * size, (1.0, 0.96, 0.92), 2.5 * size)
    light("rim", "AREA", (2.2, 2.0, 1.2), 700 * size, (0.62, 0.35, 1.0), 2.5 * size)      # purple backlight
    light("fill", "AREA", (2.0, -1.4, 0.4), 250 * size, (0.7, 0.75, 1.0), 3.0 * size)

sc = bpy.context.scene
sc.render.engine = "BLENDER_EEVEE" if a.engine.upper() == "EEVEE" else "CYCLES"
if sc.render.engine == "CYCLES":
    sc.cycles.samples = a.samples; sc.cycles.use_denoising = True; sc.cycles.device = "CPU"
sc.render.resolution_x = sc.render.resolution_y = a.res
sc.render.film_transparent = True
sc.render.image_settings.file_format = "PNG"; sc.render.image_settings.color_mode = "RGBA"
sc.view_settings.view_transform = "Standard"
sc.world = bpy.data.worlds.new("w"); sc.world.use_nodes = True
bg = sc.world.node_tree.nodes["Background"]; bg.inputs[0].default_value = (0.05, 0.03, 0.09, 1); bg.inputs[1].default_value = 0.04 if a.look == "ascii" else 0.35

frames = range(a.frames) if a.only < 0 else [a.only]
for i in frames:
    pivot.rotation_euler = (0, 0, math.radians(a.start + 360.0 * i / a.frames))
    sc.render.filepath = f"{a.out}/f{i:04d}.png"
    bpy.ops.render.render(write_still=True)
print("LISTO", len(list(frames)))
