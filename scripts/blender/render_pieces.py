"""
Atelier Chess — Y2K piece renderer.

Procedurally models a Staunton-style chess set and renders every piece as a
transparent PNG sprite (with a baked soft contact shadow) for each material set.

Run (one Blender process per piece keeps memory flat):
  bash scripts/blender/render_all.sh
"""
import bpy
import bmesh
import json
import math
import os
import sys
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT_DIR = os.path.abspath(argv[0] if argv else "Assets/Pieces")
SAMPLES = int(argv[1]) if len(argv) > 1 else 128
ONLY = argv[2] if len(argv) > 2 else None  # optional "set/colorkind" filter for quick tests

RES_X, RES_Y = 512, 768
ORTHO_SCALE = 1.95          # world units across the image height
CAM_ELEVATION = 52.0        # degrees above the horizon
TARGET_Z = 0.66

# ---------------------------------------------------------------------------
# Scene setup
# ---------------------------------------------------------------------------

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    try:
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        scn.cycles.device = "GPU"
    except Exception as exc:  # pragma: no cover - CPU fallback
        print("GPU unavailable, using CPU:", exc)
    scn.cycles.samples = SAMPLES
    scn.cycles.use_denoising = True
    scn.cycles.max_bounces = 16
    scn.cycles.transmission_bounces = 16
    scn.cycles.glossy_bounces = 8
    scn.render.film_transparent = True
    scn.render.resolution_x = RES_X
    scn.render.resolution_y = RES_Y
    scn.render.resolution_percentage = 100
    scn.render.image_settings.file_format = "PNG"
    scn.render.image_settings.color_mode = "RGBA"
    scn.view_settings.view_transform = "AgX"
    for look in ("AgX - Punchy", "Punchy"):
        try:
            scn.view_settings.look = look
            break
        except Exception:
            pass
    return scn


def build_world(scn):
    world = bpy.data.worlds.new("Y2KStudio")
    scn.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    coord = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    rng = nt.nodes.new("ShaderNodeMapRange")
    rng.inputs["From Min"].default_value = -1.0
    rng.inputs["From Max"].default_value = 1.0
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    stops = [
        (0.00, (0.03, 0.02, 0.10, 1)),   # deep space floor
        (0.40, (0.55, 0.10, 0.65, 1)),   # magenta
        (0.49, (1.00, 0.55, 0.90, 1)),   # hot pink horizon
        (0.51, (1.00, 1.00, 1.00, 1)),   # white-hot horizon line
        (0.56, (0.35, 0.95, 1.00, 1)),   # cyan
        (0.80, (0.55, 0.50, 1.00, 1)),   # lilac
        (1.00, (0.92, 0.92, 1.00, 1)),   # bright sky
    ]
    els[0].position, els[0].color = stops[0]
    els[1].position, els[1].color = stops[-1]
    for pos, col in stops[1:-1]:
        e = els.new(pos)
        e.color = col
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Strength"].default_value = 0.9
    out = nt.nodes.new("ShaderNodeOutputWorld")
    nt.links.new(coord.outputs["Generated"], sep.inputs[0])
    nt.links.new(sep.outputs["Z"], rng.inputs["Value"])
    nt.links.new(rng.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])


def add_area(name, loc, rot, size, color, energy, size_y=None):
    data = bpy.data.lights.new(name, type="AREA")
    data.energy = energy
    data.color = color
    if size_y:
        data.shape = "RECTANGLE"
        data.size = size
        data.size_y = size_y
    else:
        data.size = size
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    obj.location = loc
    obj.rotation_euler = [math.radians(a) for a in rot]
    return obj


def build_lights():
    # Big soft key from camera-left, two neon rim strips for Y2K edge glow.
    add_area("Key", (-2.6, -2.4, 3.6), (48, 0, -45), 2.6, (1.0, 0.97, 1.0), 520)
    add_area("RimPink", (2.4, 1.8, 1.8), (-70, 0, 125), 0.5, (1.0, 0.25, 0.75), 420, size_y=3.0)
    add_area("RimCyan", (-2.4, 1.9, 1.6), (-70, 0, -125), 0.5, (0.2, 0.9, 1.0), 420, size_y=3.0)
    add_area("Top", (0, 0, 4.5), (0, 0, 0), 1.6, (0.85, 0.85, 1.0), 160)


def build_camera(scn):
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ORTHO_SCALE
    cam = bpy.data.objects.new("Cam", cam_data)
    bpy.context.collection.objects.link(cam)
    el = math.radians(CAM_ELEVATION)
    dist = 10.0
    target = Vector((0, 0, TARGET_Z))
    cam.location = target + Vector((0, -math.cos(el) * dist, math.sin(el) * dist))
    direction = target - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scn.camera = cam
    return cam


def build_shadow_catcher():
    bpy.ops.mesh.primitive_plane_add(size=6, location=(0, 0, 0))
    plane = bpy.context.active_object
    plane.name = "ShadowCatcher"
    plane.is_shadow_catcher = True
    return plane

# ---------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------

def principled(name, **kw):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    for key, val in kw.items():
        if key in bsdf.inputs:
            bsdf.inputs[key].default_value = val
        else:
            print(f"[warn] {name}: no input '{key}'")
    return mat


def material_sets():
    return {
        # Pearl chrome with an iridescent oil-slick film vs. translucent grape candy acrylic.
        "chrome": {
            "w": principled(
                "PearlChrome",
                **{
                    "Base Color": (0.93, 0.93, 0.97, 1),
                    "Metallic": 1.0,
                    "Roughness": 0.09,
                    "Thin Film Thickness": 420.0,
                    "Thin Film IOR": 1.45,
                },
            ),
            "b": principled(
                "GrapeCandy",
                **{
                    "Base Color": (0.42, 0.06, 0.78, 1),
                    "Metallic": 0.0,
                    "Roughness": 0.04,
                    "Transmission Weight": 1.0,
                    "IOR": 1.49,
                    "Coat Weight": 1.0,
                    "Coat Roughness": 0.02,
                    "Thin Film Thickness": 260.0,
                },
            ),
        },
        # Frosted ice-blue jelly vs. black holographic chrome.
        "holo": {
            "w": principled(
                "IceJelly",
                **{
                    "Base Color": (0.62, 0.92, 1.0, 1),
                    "Roughness": 0.10,
                    "Transmission Weight": 0.92,
                    "IOR": 1.40,
                    "Subsurface Weight": 0.25,
                    "Subsurface Radius": (0.4, 0.8, 1.0),
                    "Coat Weight": 1.0,
                    "Coat Roughness": 0.03,
                },
            ),
            "b": principled(
                "BlackHolo",
                **{
                    "Base Color": (0.06, 0.06, 0.08, 1),
                    "Metallic": 1.0,
                    "Roughness": 0.12,
                    "Thin Film Thickness": 610.0,
                    "Thin Film IOR": 1.6,
                },
            ),
        },
    }

# ---------------------------------------------------------------------------
# Geometry helpers
# ---------------------------------------------------------------------------

def lathe(name, profile, segments=72):
    """Revolve a list of (radius, z) points (bottom to top) around Z."""
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        if r <= 1e-6:
            rings.append([bm.verts.new((0, 0, z))])
        else:
            ring = []
            for i in range(segments):
                a = 2 * math.pi * i / segments
                ring.append(bm.verts.new((r * math.cos(a), r * math.sin(a), z)))
            rings.append(ring)
    for a_ring, b_ring in zip(rings, rings[1:]):
        if len(a_ring) == 1 and len(b_ring) == 1:
            continue
        if len(a_ring) == 1:
            for i in range(segments):
                bm.faces.new((a_ring[0], b_ring[(i + 1) % segments], b_ring[i]))
        elif len(b_ring) == 1:
            for i in range(segments):
                bm.faces.new((a_ring[i], a_ring[(i + 1) % segments], b_ring[0]))
        else:
            for i in range(segments):
                j = (i + 1) % segments
                bm.faces.new((a_ring[i], a_ring[j], b_ring[j], b_ring[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def arc(cx, cz, rx, rz, a0, a1, steps):
    pts = []
    for i in range(steps + 1):
        t = math.radians(a0 + (a1 - a0) * i / steps)
        pts.append((max(0.0, cx + rx * math.cos(t)), cz + rz * math.sin(t)))
    return pts


def staunton_base(scale=1.0):
    s = scale
    return [
        (0.0, 0.0), (0.385 * s, 0.0), (0.40 * s, 0.018), (0.402 * s, 0.05), (0.385 * s, 0.075),
        (0.345 * s, 0.088), (0.34 * s, 0.11), (0.355 * s, 0.13), (0.335 * s, 0.155),
        (0.29 * s, 0.17), (0.265 * s, 0.195),
    ]


def subsurf(obj, levels=2, apply=True):
    mod = obj.modifiers.new("Subsurf", "SUBSURF")
    mod.levels = levels
    mod.render_levels = levels
    if apply:
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)


def boolean_cut(obj, cutter):
    mod = obj.modifiers.new("Cut", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.solver = "EXACT"
    mod.object = cutter
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(cutter, do_unlink=True)


def cube(name, size, loc, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=[math.radians(r) for r in rot])
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return obj


def sphere(name, r, loc):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=48, ring_count=24)
    obj = bpy.context.active_object
    obj.name = name
    return obj


def bevel(obj, width=0.012, segments=3):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"


def finish(objs, mat):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
        if o.data.materials:
            o.data.materials[0] = mat
        else:
            o.data.materials.append(mat)
    bpy.context.view_layer.objects.active = objs[0]
    for o in objs:
        bpy.context.view_layer.objects.active = o
        try:
            bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
        except Exception:
            bpy.ops.object.shade_smooth()
    return objs

# ---------------------------------------------------------------------------
# Piece models
# ---------------------------------------------------------------------------

def make_pawn():
    prof = staunton_base(0.92) + [
        (0.19, 0.26), (0.145, 0.38), (0.12, 0.48), (0.115, 0.52),
        (0.205, 0.545), (0.215, 0.565), (0.205, 0.585), (0.13, 0.60),
    ] + arc(0, 0.75, 0.175, 0.175, -62, 90, 14)
    body = lathe("Pawn", prof)
    subsurf(body)
    return [body]


def make_rook():
    prof = staunton_base(1.02) + [
        (0.215, 0.27), (0.19, 0.45), (0.19, 0.62), (0.215, 0.74), (0.26, 0.80),
        (0.29, 0.825), (0.295, 0.85), (0.27, 0.87),
        (0.275, 0.90), (0.285, 1.10), (0.285, 1.13), (0.27, 1.14), (0.19, 1.14),
        (0.18, 1.06), (0.0, 1.06),
    ]
    body = lathe("Rook", prof)
    subsurf(body)
    for i in range(3):
        c = cube(f"Crenel{i}", (0.7, 0.085, 0.22), (0, 0, 1.17), rot=(0, 0, i * 60))
        boolean_cut(body, c)
    bevel(body, 0.006, 2)
    return [body]


def make_bishop():
    prof = staunton_base(0.98) + [
        (0.20, 0.27), (0.155, 0.42), (0.13, 0.58), (0.125, 0.66),
        (0.235, 0.69), (0.245, 0.715), (0.235, 0.74), (0.15, 0.76),
        (0.16, 0.80),
    ] + arc(0, 1.03, 0.205, 0.30, -50, 90, 18)
    body = lathe("Bishop", prof)
    subsurf(body)
    slit = cube("Mitre", (0.36, 0.05, 0.45), (0.16, 0, 1.13), rot=(0, 38, 0))
    boolean_cut(body, slit)
    bevel(body, 0.006, 2)
    knob = sphere("Finial", 0.065, (0, 0, 1.38))
    return [body, knob]


def make_queen():
    prof = staunton_base(1.06) + [
        (0.22, 0.28), (0.165, 0.45), (0.135, 0.65), (0.13, 0.86),
        (0.25, 0.89), (0.26, 0.915), (0.25, 0.94), (0.15, 0.965),
        (0.16, 1.00), (0.23, 1.22), (0.275, 1.31), (0.27, 1.33),
        (0.20, 1.31), (0.15, 1.36), (0.08, 1.42), (0.0, 1.43),
    ]
    body = lathe("Queen", prof)
    subsurf(body)
    parts = [body]
    for i in range(9):
        a = 2 * math.pi * i / 9
        parts.append(sphere(f"Pearl{i}", 0.04, (0.255 * math.cos(a), 0.255 * math.sin(a), 1.345)))
    parts.append(sphere("Orb", 0.07, (0, 0, 1.49)))
    return parts


def make_king():
    prof = staunton_base(1.08) + [
        (0.225, 0.28), (0.17, 0.46), (0.14, 0.70), (0.135, 0.92),
        (0.255, 0.95), (0.265, 0.975), (0.255, 1.00), (0.155, 1.025),
        (0.165, 1.06), (0.235, 1.28), (0.255, 1.35), (0.24, 1.40),
        (0.17, 1.46), (0.09, 1.49), (0.0, 1.50),
    ]
    body = lathe("King", prof)
    subsurf(body)
    v = cube("CrossV", (0.075, 0.075, 0.30), (0, 0, 1.63))
    h = cube("CrossH", (0.22, 0.075, 0.075), (0, 0, 1.67))
    mod = v.modifiers.new("Union", "BOOLEAN")
    mod.operation = "UNION"
    mod.solver = "EXACT"
    mod.object = h
    bpy.context.view_layer.objects.active = v
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(h, do_unlink=True)
    bevel(v, 0.016, 3)
    return [body, v]


def make_knight(facing_right):
    prof = staunton_base(1.0) + [(0.27, 0.24), (0.25, 0.27), (0.0, 0.27)]
    base = lathe("KnightBase", prof)
    subsurf(base)

    # Side silhouette of the horse head (x = forward, y = up).
    outline = [
        (-0.22, 0.25), (-0.26, 0.45), (-0.27, 0.70), (-0.22, 0.92), (-0.14, 1.08),
        (-0.10, 1.22), (-0.05, 1.31), (0.00, 1.17), (0.10, 1.12), (0.22, 1.04),
        (0.33, 0.92), (0.40, 0.80), (0.40, 0.72), (0.32, 0.68), (0.20, 0.70),
        (0.09, 0.71), (0.04, 0.60), (0.12, 0.46), (0.20, 0.25),
    ]
    curve = bpy.data.curves.new("KnightHead", type="CURVE")
    curve.dimensions = "2D"
    curve.fill_mode = "BOTH"
    curve.extrude = 0.085
    curve.bevel_depth = 0.055
    curve.bevel_resolution = 6
    curve.resolution_u = 18
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(len(outline) - 1)
    for bp, (x, y) in zip(spline.bezier_points, outline):
        bp.co = (x, y, 0)
        bp.handle_left_type = "AUTO"
        bp.handle_right_type = "AUTO"
    for idx in (6, 13, 16):  # ear tip, mouth, throat notch stay crisp
        spline.bezier_points[idx].handle_left_type = "VECTOR"
        spline.bezier_points[idx].handle_right_type = "VECTOR"
    spline.use_cyclic_u = True
    head = bpy.data.objects.new("KnightHead", curve)
    bpy.context.collection.objects.link(head)
    head.rotation_euler = (math.radians(90), 0, 0)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = head
    head.select_set(True)
    bpy.ops.object.convert(target="MESH")
    head = bpy.context.active_object
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0005)
    bpy.ops.object.mode_set(mode="OBJECT")

    # Sculpt in world axes: x forward, y thickness, z up. Slim muzzle, thick neck.
    def taper(x, z):
        t = min(1.0, max(0.0, (x + 0.27) / 0.67))
        w = 1.08 - 0.40 * t * t
        if z > 1.10:
            w *= max(0.6, 1.0 - (z - 1.10) * 1.8)
        return w
    for v in head.data.vertices:
        v.co.y *= taper(v.co.x, v.co.z)
    wn = head.modifiers.new("WeightedNormal", "WEIGHTED_NORMAL")
    wn.mode = "FACE_AREA"
    wn.keep_sharp = True

    half = 0.14
    eyes = []
    for s_ in (-1, 1):
        eyes.append(sphere(f"Eye{s_}", 0.03, (0.15, s_ * half * taper(0.15, 1.0) * 0.93, 1.0)))
        eyes.append(sphere(f"Nostril{s_}", 0.018, (0.37, s_ * half * taper(0.37, 0.78) * 0.8, 0.79)))
    parts = [base, head] + eyes
    # Near-profile view, nose angled slightly towards the camera.
    yaw = -16 if facing_right else 196
    pivot = bpy.data.objects.new("KnightPivot", None)
    bpy.context.collection.objects.link(pivot)
    for p in parts[1:]:
        p.parent = pivot
    pivot.rotation_euler = (0, 0, math.radians(yaw))
    bpy.context.view_layer.update()
    for p in parts[1:]:
        mw = p.matrix_world.copy()
        p.parent = None
        p.matrix_world = mw
    bpy.data.objects.remove(pivot, do_unlink=True)
    return parts


BUILDERS = {
    "p": lambda c: make_pawn(),
    "r": lambda c: make_rook(),
    "b": lambda c: make_bishop(),
    "q": lambda c: make_queen(),
    "k": lambda c: make_king(),
    "n": lambda c: make_knight(facing_right=(c == "w")),
}

# ---------------------------------------------------------------------------
# Render loop
# ---------------------------------------------------------------------------

def write_manifest():
    scn = reset_scene()
    cam = build_camera(scn)
    bpy.context.view_layer.update()
    anchor = world_to_camera_view(scn, cam, Vector((0, 0, 0)))
    manifest = {
        "anchorX": anchor.x,
        "anchorY": 1.0 - anchor.y,
        "pxWidth": RES_X,
        "pxHeight": RES_Y,
        "unitsPerImageHeight": ORTHO_SCALE,
        "cameraElevation": CAM_ELEVATION,
        "sets": ["chrome", "holo"],
    }
    with open(os.path.join(OUT_DIR, "manifest.json"), "w") as fh:
        json.dump(manifest, fh, indent=2)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    if ONLY == "manifest":
        write_manifest()
        return
    manifest = {}
    for set_name in ("chrome", "holo"):
        for color in ("w", "b"):
            for kind in ("p", "n", "b", "r", "q", "k"):
                key = f"{set_name}/{color}{kind}"
                if ONLY and ONLY != key:
                    continue
                scn = reset_scene()
                build_world(scn)
                build_lights()
                cam = build_camera(scn)
                build_shadow_catcher()
                mats = material_sets()[set_name]
                parts = BUILDERS[kind](color)
                finish(parts, mats[color])

                anchor = world_to_camera_view(scn, cam, Vector((0, 0, 0)))
                set_dir = os.path.join(OUT_DIR, set_name)
                os.makedirs(set_dir, exist_ok=True)
                scn.render.filepath = os.path.join(set_dir, f"{color}{kind}.png")
                bpy.ops.render.render(write_still=True)
                manifest[key] = {"anchorX": anchor.x, "anchorY": 1.0 - anchor.y}
                print("Rendered", key)

    if not ONLY:
        write_manifest()


main()
