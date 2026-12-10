# Abeille 3D photoréaliste pour l'application CORABEILLE (propriétaire, 10/12/2026 : « une abeille
# totalement en 3D photoréaliste avec de vraies ombres et de vraies ailes »). Modèle procédural
# (aucune image d'autrui) : corps velu (poils rendus), bandes ambre et noires, yeux composés
# brillants, antennes coudées, six pattes segmentées, deux paires d'ailes translucides irisées
# avec nervures ; lumière chaude, ombre réelle sur fond transparent (capteur d'ombre Cycles).
# Usage : python bee.py <sortie> <largeur> <échantillons> <images> [vue]
import math
import sys

import bpy
from mathutils import Vector

out, W, SAMPLES, FRAMES = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
VIEW = sys.argv[5] if len(sys.argv) > 5 else "fly"

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.film_transparent = True
scene.render.resolution_x = W
scene.render.resolution_y = W
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.frame_start = 1
scene.frame_end = FRAMES
scene.render.use_motion_blur = VIEW == "fly"
scene.render.motion_blur_shutter = 0.45


def mat(name, base, rough=0.5, sss=0.0, metal=0.0, coat=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*base, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if sss:
        b.inputs["Subsurface Weight"].default_value = sss
        b.inputs["Subsurface Radius"].default_value = (0.4, 0.2, 0.05)
        b.inputs["Subsurface Scale"].default_value = 0.05
    if coat:
        b.inputs["Coat Weight"].default_value = coat
        b.inputs["Coat Roughness"].default_value = 0.08
    return m


def sphere(name, loc, scale, material, seg=64):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=seg // 2, location=loc)
    o = bpy.context.object
    o.name = name
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bpy.ops.object.shade_smooth()
    o.data.materials.append(material)
    return o


def hair(obj, length, count, color, tip=None, clump=0.0, kink=0.0):
    ps = obj.modifiers.new("poils", "PARTICLE_SYSTEM").particle_system
    s = ps.settings
    s.type = "HAIR"
    s.count = count
    s.hair_length = length
    s.child_type = "INTERPOLATED"
    s.child_percent = 6
    s.rendered_child_count = 6
    s.child_length = 1.0
    s.clump_factor = clump
    s.kink = "CURL" if kink else "NO"
    s.kink_amplitude = kink
    s.roughness_1 = 0.02
    s.roughness_endpoint = 0.015
    s.length_random = 0.45
    s.root_radius = 0.0035
    s.tip_radius = 0.0006
    s.radius_scale = 1.0
    hm = bpy.data.materials.new(obj.name + "_poils")
    hm.use_nodes = True
    nt = hm.node_tree
    nt.nodes.clear()
    outn = nt.nodes.new("ShaderNodeOutputMaterial")
    h = nt.nodes.new("ShaderNodeBsdfHairPrincipled")
    h.parametrization = "COLOR"
    h.inputs["Color"].default_value = (*color, 1)
    h.inputs["Roughness"].default_value = 0.35
    h.inputs["Radial Roughness"].default_value = 0.4
    nt.links.new(h.outputs[0], outn.inputs[0])
    obj.data.materials.append(hm)
    s.material = len(obj.data.materials)
    return ps


# ── Matières ─────────────────────────────────────────────────────────────
chitin = mat("chitine", (0.018, 0.012, 0.008), rough=0.32, coat=0.5)
amber = mat("ambre", (0.62, 0.34, 0.06), rough=0.38, sss=0.25, coat=0.35)
eye = mat("oeil", (0.03, 0.02, 0.015), rough=0.12, coat=1.0)

# Abdomen : bandes ambre / noires (coordonnées de l'objet, axe Y).
abd_m = bpy.data.materials.new("abdomen")
abd_m.use_nodes = True
nt = abd_m.node_tree
bsdf = nt.nodes["Principled BSDF"]
tc = nt.nodes.new("ShaderNodeTexCoord")
sep = nt.nodes.new("ShaderNodeSeparateXYZ")
wave = nt.nodes.new("ShaderNodeMath")
wave.operation = "SINE"
mul = nt.nodes.new("ShaderNodeMath")
mul.operation = "MULTIPLY"
mul.inputs[1].default_value = 27.0
nt.links.new(tc.outputs["Object"], sep.inputs[0])
nt.links.new(sep.outputs["Y"], mul.inputs[0])
nt.links.new(mul.outputs[0], wave.inputs[0])
ramp = nt.nodes.new("ShaderNodeValToRGB")
ramp.color_ramp.elements[0].position = 0.48
ramp.color_ramp.elements[0].color = (0.012, 0.008, 0.005, 1)
ramp.color_ramp.elements[1].position = 0.56
ramp.color_ramp.elements[1].color = (0.70, 0.40, 0.07, 1)
mapr = nt.nodes.new("ShaderNodeMapRange")
mapr.inputs["From Min"].default_value = -1
mapr.inputs["From Max"].default_value = 1
nt.links.new(wave.outputs[0], mapr.inputs["Value"])
nt.links.new(mapr.outputs[0], ramp.inputs[0])
nt.links.new(ramp.outputs[0], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 0.35
bsdf.inputs["Coat Weight"].default_value = 0.4
bsdf.inputs["Coat Roughness"].default_value = 0.1
bsdf.inputs["Subsurface Weight"].default_value = 0.15
bsdf.inputs["Subsurface Radius"].default_value = (0.4, 0.2, 0.05)
bsdf.inputs["Subsurface Scale"].default_value = 0.04

# Aile : membrane translucide irisée, nervures (Voronoi, bords des cellules).
wing_m = bpy.data.materials.new("aile")
wing_m.use_nodes = True
nt = wing_m.node_tree
bsdf = nt.nodes["Principled BSDF"]
bsdf.inputs["Base Color"].default_value = (0.55, 0.52, 0.48, 1)
bsdf.inputs["Roughness"].default_value = 0.06
bsdf.inputs["Transmission Weight"].default_value = 0.75
bsdf.inputs["IOR"].default_value = 1.45
bsdf.inputs["Thin Film Thickness"].default_value = 520
bsdf.inputs["Thin Film IOR"].default_value = 1.5
vor = nt.nodes.new("ShaderNodeTexVoronoi")
vor.feature = "DISTANCE_TO_EDGE"
vor.inputs["Scale"].default_value = 3.2
tc2 = nt.nodes.new("ShaderNodeTexCoord")
nt.links.new(tc2.outputs["Object"], vor.inputs["Vector"])
vr = nt.nodes.new("ShaderNodeValToRGB")
vr.color_ramp.elements[0].position = 0.0
vr.color_ramp.elements[0].color = (0, 0, 0, 1)
vr.color_ramp.elements[1].position = 0.03
vr.color_ramp.elements[1].color = (1, 1, 1, 1)
nt.links.new(vor.outputs["Distance"], vr.inputs[0])
# Alpha : membrane très claire (0,22), nervures opaques.
inv = nt.nodes.new("ShaderNodeMath")
inv.operation = "SUBTRACT"
inv.inputs[0].default_value = 1.0
nt.links.new(vr.outputs[0], inv.inputs[1])
alpha = nt.nodes.new("ShaderNodeMapRange")
alpha.inputs["To Min"].default_value = 0.28
alpha.inputs["To Max"].default_value = 1.0
nt.links.new(inv.outputs[0], alpha.inputs["Value"])
nt.links.new(alpha.outputs[0], bsdf.inputs["Alpha"])
vein_col = nt.nodes.new("ShaderNodeMix")
vein_col.data_type = "RGBA"
vein_col.inputs["A"].default_value = (0.16, 0.10, 0.05, 1)
vein_col.inputs["B"].default_value = (0.6, 0.58, 0.55, 1)
nt.links.new(vr.outputs[0], vein_col.inputs["Factor"])
nt.links.new(vein_col.outputs["Result"], bsdf.inputs["Base Color"])

# ── Corps ────────────────────────────────────────────────────────────────
head = sphere("tete", (0, 0.62, 0.05), (0.27, 0.22, 0.26), chitin)
thorax = sphere("thorax", (0, 0.20, 0.08), (0.33, 0.34, 0.31), chitin)
abdomen = sphere("abdomen", (0, -0.55, 0.02), (0.30, 0.66, 0.27), abd_m)
abdomen.rotation_euler = (math.radians(8), 0, 0)
# Pointe de l'abdomen effilée.
for v in abdomen.data.vertices:
    if v.co.y < -0.15:
        f = max(0.15, 1 - ((abs(v.co.y) - 0.15) / 0.51) ** 1.6 * 0.85)
        v.co.x *= f
        v.co.z *= f
for side in (-1, 1):
    e = sphere(f"oeil{side}", (0.17 * side, 0.66, 0.11), (0.08, 0.13, 0.15), eye, seg=48)
    e.rotation_euler = (0, math.radians(18 * side), math.radians(-8 * side))
# Mandibules.
sphere("mandibule", (0, 0.84, -0.04), (0.08, 0.05, 0.05), chitin, seg=32)

# Poils : thorax dense et doré, tête et abdomen plus courts.
hair(thorax, 0.10, 2600, (0.62, 0.40, 0.12), clump=0.15, kink=0.004)
hair(head, 0.06, 900, (0.48, 0.32, 0.12))
hair(abdomen, 0.035, 1800, (0.55, 0.36, 0.12))


def tube(name, pts, radius, material):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = radius
    cu.bevel_resolution = 6
    sp = cu.splines.new("NURBS")
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.points[i].co = (*p, 1)
    sp.use_endpoint_u = True
    sp.order_u = 3
    o = bpy.data.objects.new(name, cu)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(material)
    # Effilé vers le bout.
    for i, p in enumerate(sp.points):
        p.radius = 1.0 - 0.55 * i / max(1, len(pts) - 1)
    return o


# Antennes coudées.
for side in (-1, 1):
    tube(f"antenne{side}", [(0.07 * side, 0.80, 0.16), (0.13 * side, 0.98, 0.32), (0.16 * side, 1.02, 0.36), (0.28 * side, 1.18, 0.34), (0.36 * side, 1.30, 0.26)], 0.016, chitin)

# Pattes : trois paires articulées (hanche, cuisse vers l'extérieur, genou, tibia vers le bas,
# tarse posé) ; en vol, repliées sous le corps.
fold = 0.45 if VIEW == "fly" else 1.0
for k, (y, fwd) in enumerate([(0.32, 0.10), (0.16, 0.0), (0.0, -0.16)]):
    for side in (-1, 1):
        pts = [
            (0.12 * side, y, -0.14),
            (0.42 * side, y + fwd + 0.04, -0.06 * fold),
            (0.50 * side, y + fwd * 1.6, -0.26 * fold - 0.06),
            (0.58 * side, y + fwd * 2.2 - 0.04, -0.50 * fold - 0.08),
            (0.64 * side, y + fwd * 2.6 - 0.10, -0.58 * fold - 0.10),
        ]
        tube(f"patte{k}{side}", pts, 0.030 + (0.008 if k == 2 else 0), chitin)
        if k == 2:
            # Corbeille à pollen (patte arrière) : pelote ambrée.
            sphere(f"pollen{side}", (0.53 * side, y + fwd * 1.9, -0.36 * fold - 0.07), (0.055, 0.085, 0.055), amber, seg=24)

# ── Ailes ────────────────────────────────────────────────────────────────
def wing(name, length, width, hinge, angle_z, material):
    bm_pts = []
    n = 48
    for i in range(n):
        t = i / n * 2 * math.pi
        # Forme d'aile : ellipse dissymétrique, plus large vers le bout.
        x = (math.cos(t) * 0.5 + 0.5) * length
        y = math.sin(t) * width * (0.55 + 0.45 * (x / length))
        bm_pts.append((x, y, 0))
    me = bpy.data.meshes.new(name)
    me.from_pydata(bm_pts, [], [list(range(n))])
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    for other in bpy.context.selected_objects:
        other.select_set(False)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.poke()
    bpy.ops.mesh.subdivide(number_cuts=3)
    bpy.ops.object.mode_set(mode="OBJECT")
    o.select_set(False)
    sol = o.modifiers.new("epaisseur", "SOLIDIFY")
    sol.thickness = 0.003
    o.data.materials.append(material)
    o.location = hinge
    o.rotation_euler = (0, 0, angle_z)
    return o


wings = []
for side in (-1, 1):
    # Charnière sur le dos du thorax ; l'aile part vers l'extérieur et l'arrière.
    fore = wing(f"aile_av{side}", 1.10, 0.27, (0.14 * side, 0.26, 0.36), 0, wing_m)
    hind = wing(f"aile_ar{side}", 0.72, 0.18, (0.12 * side, 0.12, 0.34), 0, wing_m)
    if VIEW == "fly":
        base_f = math.radians(-12) if side > 0 else math.radians(192)
        base_h = math.radians(-32) if side > 0 else math.radians(212)
    else:
        base_f = math.radians(-68) if side > 0 else math.radians(248)
        base_h = math.radians(-78) if side > 0 else math.radians(258)
    fore.rotation_euler = (0, 0, base_f)
    hind.rotation_euler = (0, 0, base_h)
    wings.append((fore, side, 0.0))
    wings.append((hind, side, 0.2))

# Battement : montée et descente autour de la charnière (axe local Y), légère torsion, en boucle.
for f in range(1, FRAMES + 1):
    phase = (f - 1) / FRAMES * 2 * math.pi
    for o, side, lag in wings:
        if VIEW == "fly":
            o.rotation_euler[1] = -math.radians(55) * math.sin(phase - lag) * (1 if side > 0 else -1)
            o.rotation_euler[0] = math.radians(15) * math.cos(phase - lag)
        else:
            o.rotation_euler[1] = -math.radians(8) * (1 if side > 0 else -1)
        o.keyframe_insert("rotation_euler", frame=f)

# Groupe de l'abeille : légère inclinaison en vol.
root = bpy.data.objects.new("abeille", None)
bpy.context.collection.objects.link(root)
for o in list(bpy.context.collection.objects):
    if o is not root and o.parent is None:
        o.parent = root
root.rotation_euler = (math.radians(-6 if VIEW == "fly" else 0), 0, math.radians(-28))
root.location = (0, 0, 0.75 if VIEW == "fly" else 0.62)

# ── Sol (capteur d'ombre), lumières, caméra ──────────────────────────────
bpy.ops.mesh.primitive_plane_add(size=20, location=(0, 0, -0.05))
ground = bpy.context.object
ground.is_shadow_catcher = True

sun = bpy.data.lights.new("soleil", "SUN")
sun.energy = 3.2
sun.angle = math.radians(6)
sun.color = (1.0, 0.88, 0.70)
so = bpy.data.objects.new("soleil", sun)
bpy.context.collection.objects.link(so)
so.rotation_euler = (math.radians(38), math.radians(-18), math.radians(35))

fill = bpy.data.lights.new("douce", "AREA")
fill.energy = 220
fill.size = 4
fill.color = (0.95, 0.92, 1.0)
fo = bpy.data.objects.new("douce", fill)
bpy.context.collection.objects.link(fo)
fo.location = (-3, -2, 3)
fo.rotation_euler = (math.radians(55), 0, math.radians(-125))

rim = bpy.data.lights.new("contre", "AREA")
rim.energy = 160
rim.size = 2
rim.color = (1.0, 0.8, 0.45)
ro = bpy.data.objects.new("contre", rim)
bpy.context.collection.objects.link(ro)
ro.location = (2.2, 3.0, 1.8)
ro.rotation_euler = (math.radians(-60), 0, math.radians(150))

world = bpy.data.worlds.new("monde")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.18, 0.15, 0.11, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6

cam_d = bpy.data.cameras.new("camera")
cam_d.lens = 62
cam_d.dof.use_dof = True
cam_d.dof.focus_distance = 5.6
cam_d.dof.aperture_fstop = 8
cam = bpy.data.objects.new("camera", cam_d)
bpy.context.collection.objects.link(cam)
scene.camera = cam
cam.location = (3.0, -3.0, 4.2) if VIEW == "fly" else (3.4, -3.3, 3.0)
direction = Vector((0, 0, 0.45)) - cam.location
cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

scene.render.filepath = out
if FRAMES == 1:
    scene.frame_set(1)
    bpy.ops.render.render(write_still=True)
else:
    bpy.ops.render.render(animation=True)
