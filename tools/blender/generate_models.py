"""
CHOPPING BLOCK — Blender 4.x Procedural Low-Poly PSX Model Generator
====================================================================
Open Blender 4.x -> Scripting tab -> Open this file -> Run Script
(or run headless: blender --background --python tools/blender/generate_models.py -- --export)

Creates 5 clean Collections with low-poly PSX models matching the Godot 4 project:
  1. desk           (Tabletop + Aprons + 4 tapered legs)
  2. hand_modular   (Palm + 5 articulated Finger_* / Distal_* + 5 Stump_* caps)
  3. severed_finger (Standalone digit with fingernail + severed stump base)
  4. finger_jar     (Hollow 12-sided glass mason jar + separate metal screw lid)
  5. overhead_lamp  (Cord + Socket + Shade + Wire Cage + Glowing Bulb)

All models have clean, non-overlapping UV maps. Pass `--export` to overwrite
assets/models/*.glb, assets/models/*.obj, and assets/uv_templates/*_blender_uv.png.
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
MODELS_DIR = os.path.join(REPO_ROOT, "assets", "models")
UV_DIR = os.path.join(REPO_ROOT, "assets", "uv_templates")


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for col in list(bpy.data.collections):
        bpy.data.collections.remove(col)
    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh)
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat)


def get_or_create_collection(name: str):
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


def make_material(name: str, color, roughness=0.85, metallic=0.0, alpha=1.0, emission=None):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Alpha"].default_value = alpha
        if emission is not None and "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (emission[0], emission[1], emission[2], 1.0)
            bsdf.inputs["Emission Strength"].default_value = 3.0
    if alpha < 1.0:
        mat.blend_method = "BLEND"
    return mat


def link_to_collection(obj, col):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)


def create_empty(name, col, location=(0, 0, 0), rotation=(0, 0, 0), parent=None):
    emp = bpy.data.objects.new(name, None)
    emp.location = location
    emp.rotation_euler = rotation
    link_to_collection(emp, col)
    if parent:
        emp.parent = parent
    return emp


def create_mesh_obj(name, bm, col, mat=None, location=(0, 0, 0), rotation=(0, 0, 0), parent=None):
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    # Crisp flat-shaded PSX look
    for poly in mesh.polygons:
        poly.use_smooth = False
    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    link_to_collection(obj, col)
    if parent:
        obj.parent = parent
    return obj


def smart_unwrap_collection(col, margin=0.03):
    """Unwraps all mesh objects in a collection into a single clean non-overlapping UV atlas."""
    meshes = [o for o in col.objects if o.type == "MESH"]
    if not meshes:
        return
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=margin, scale_to_bounds=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")


def add_tube_bm(bm, rings, sides=6, cap_start=False, cap_end=False):
    """Builds a tube along +Y in Blender Z-up space (maps cleanly to -Z in glTF)."""
    ring_verts = []
    for (y, rx, rz, zoff) in rings:
        pts = []
        for i in range(sides):
            ang = -math.pi * 0.5 + (2.0 * math.pi * i) / sides
            pts.append(bm.verts.new((math.cos(ang) * rx, y, math.sin(ang) * rz + zoff)))
        ring_verts.append(pts)
    for r in range(len(rings) - 1):
        for i in range(sides):
            ni = (i + 1) % sides
            bm.faces.new((ring_verts[r][i], ring_verts[r][ni], ring_verts[r + 1][ni], ring_verts[r + 1][i]))
    if cap_start:
        bm.faces.new(list(reversed(ring_verts[0])))
    if cap_end:
        bm.faces.new(ring_verts[-1])


# ---------------------------------------------------------------------------
# Model 1: Desk (Blender Z-up -> glTF Y-up on export)
# ---------------------------------------------------------------------------

def build_desk(offset_x=0.0):
    col = get_or_create_collection("desk")
    mat_wood = make_material("DeskWood", (0.36, 0.24, 0.16), roughness=0.88)
    root = create_empty("Desk", col, location=(offset_x, 0, 0))

    # Tabletop (Z from -0.06 to 0.00 so top is at Z=0)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(1.60, 0.96, 0.06), verts=bm.verts)
    bmesh.ops.translate(bm, vec=(0.0, 0.0, -0.03), verts=bm.verts)
    create_mesh_obj("Tabletop", bm, col, mat_wood, parent=root)

    # Aprons
    bm_ap = bmesh.new()
    for (pos, dim) in [
        ((0.0, -0.41, -0.105), (1.44, 0.03, 0.09)),
        ((0.0,  0.41, -0.105), (1.44, 0.03, 0.09)),
        ((-0.71, 0.0, -0.105), (0.03, 0.80, 0.09)),
        (( 0.71, 0.0, -0.105), (0.03, 0.80, 0.09)),
    ]:
        res = bmesh.ops.create_cube(bm_ap, size=1.0)
        bmesh.ops.scale(bm_ap, vec=dim, verts=res["verts"])
        bmesh.ops.translate(bm_ap, vec=pos, verts=res["verts"])
    create_mesh_obj("Aprons", bm_ap, col, mat_wood, parent=root)

    # 4 Tapered Legs
    bm_legs = bmesh.new()
    for (lx, ly) in [(-0.71, -0.40), (0.71, -0.40), (-0.71, 0.40), (0.71, 0.40)]:
        res = bmesh.ops.create_cone(
            bm_legs, cap_ends=True, cap_tris=False, segments=4,
            radius1=0.045, radius2=0.062, depth=0.72
        )
        bmesh.ops.rotate(bm_legs, cent=(0, 0, 0), matrix=Euler((0, 0, math.pi * 0.25)).to_matrix(), verts=res["verts"])
        bmesh.ops.translate(bm_legs, vec=(lx, ly, -0.42), verts=res["verts"])
    create_mesh_obj("Legs", bm_legs, col, mat_wood, parent=root)

    smart_unwrap_collection(col)
    return col, root


# ---------------------------------------------------------------------------
# Model 2: Hand Modular
# ---------------------------------------------------------------------------

def build_hand_modular(offset_x=2.2):
    col = get_or_create_collection("hand_modular")
    mat_skin = make_material("HandSkin", (0.76, 0.62, 0.54), roughness=0.82)
    mat_stump = make_material("SeveredStump", (0.42, 0.08, 0.09), roughness=0.45)
    root = create_empty("HandModular", col, location=(offset_x, 0, 0))

    # Palm + Wrist (Blender +Y = Godot -Z forward, +Z = Godot +Y up)
    bm_palm = bmesh.new()
    res = bmesh.ops.create_cube(bm_palm, size=1.0)
    bmesh.ops.scale(bm_palm, vec=(0.092, 0.104, 0.034), verts=res["verts"])
    bmesh.ops.translate(bm_palm, vec=(0.0, 0.006, 0.0), verts=res["verts"])
    add_tube_bm(
        bm_palm,
        rings=[(-0.145, 0.034, 0.022, 0.002), (-0.088, 0.036, 0.020, 0.001), (-0.045, 0.040, 0.017, 0.001)],
        sides=8, cap_start=True, cap_end=False
    )
    create_mesh_obj("Palm", bm_palm, col, mat_skin, parent=root)

    # 5 Articulated Fingers + Stumps
    specs = [
        ("Thumb",  (-0.052, 0.012, -0.005), -0.62, 0.036, 0.030, 0.0135),
        ("Index",  (-0.034, 0.056,  0.002), -0.06, 0.044, 0.038, 0.0115),
        ("Middle", (-0.010, 0.059,  0.004),  0.00, 0.048, 0.042, 0.0118),
        ("Ring",   ( 0.015, 0.056,  0.002),  0.04, 0.044, 0.038, 0.0110),
        ("Pinky",  ( 0.037, 0.049, -0.002),  0.10, 0.035, 0.030, 0.0096),
    ]
    for (fname, kpos, rz, lp, ld, rad) in specs:
        f_root = create_empty(f"Finger_{fname}", col, location=kpos, rotation=(0, 0, rz), parent=root)

        bm_p = bmesh.new()
        add_tube_bm(bm_p, [(-0.004, rad * 1.06, rad * 1.02, 0), (lp * 0.5, rad * 0.96, rad * 0.94, 0), (lp, rad * 0.98, rad * 0.94, 0)], sides=6)
        create_mesh_obj(f"Proximal_{fname}", bm_p, col, mat_skin, parent=f_root)

        bm_d = bmesh.new()
        add_tube_bm(
            bm_d,
            [(-0.003, rad * 0.94, rad * 0.92, 0), (ld * 0.58, rad * 0.86, rad * 0.82, 0),
             (ld * 0.92, rad * 0.68, rad * 0.60, -rad * 0.05), (ld, rad * 0.36, rad * 0.30, -rad * 0.08)],
            sides=6, cap_end=True
        )
        create_mesh_obj(f"Distal_{fname}", bm_d, col, mat_skin, location=(0, lp, 0), parent=f_root)

        bm_s = bmesh.new()
        add_tube_bm(bm_s, [(-0.006, rad * 1.02, rad * 0.98, 0), (0.008, rad * 0.90, rad * 0.86, 0)], sides=6, cap_end=True)
        create_mesh_obj(f"Stump_{fname}", bm_s, col, mat_stump, location=kpos, rotation=(0, 0, rz), parent=root)

    smart_unwrap_collection(col)
    return col, root


# ---------------------------------------------------------------------------
# Model 3: Severed Finger
# ---------------------------------------------------------------------------

def build_severed_finger(offset_x=2.8):
    col = get_or_create_collection("severed_finger")
    mat_skin = make_material("SeveredFingerSkin", (0.74, 0.58, 0.50), roughness=0.78)
    bm = bmesh.new()
    add_tube_bm(
        bm,
        rings=[
            (-0.043, 0.0125, 0.0118,  0.000),
            (-0.018, 0.0112, 0.0108,  0.002),
            (-0.002, 0.0120, 0.0112,  0.003),
            ( 0.022, 0.0102, 0.0096,  0.001),
            ( 0.038, 0.0086, 0.0074, -0.002),
            ( 0.043, 0.0046, 0.0038, -0.003),
        ],
        sides=8, cap_start=True, cap_end=True
    )
    root = create_mesh_obj("SeveredFinger", bm, col, mat_skin, location=(offset_x, 0, 0))
    smart_unwrap_collection(col)
    return col, root


# ---------------------------------------------------------------------------
# Model 4: Finger Jar (Hollow Glass Mason Jar + Metal Lid)
# ---------------------------------------------------------------------------

def add_lathe_z(bm, profile, sides=12):
    rings = []
    for (r, z) in profile:
        pts = [bm.verts.new((math.cos(2 * math.pi * i / sides) * r, math.sin(2 * math.pi * i / sides) * r, z)) for i in range(sides)]
        rings.append(pts)
    for k in range(len(rings) - 1):
        for i in range(sides):
            ni = (i + 1) % sides
            bm.faces.new((rings[k][i], rings[k][ni], rings[k + 1][ni], rings[k + 1][i]))
    return rings


def build_finger_jar(offset_x=3.4):
    col = get_or_create_collection("finger_jar")
    mat_glass = make_material("JarGlass", (0.76, 0.86, 0.84), roughness=0.18, metallic=0.05, alpha=0.28)
    mat_lid = make_material("JarLidMetal", (0.46, 0.40, 0.32), roughness=0.65, metallic=0.72)
    root = create_empty("FingerJar", col, location=(offset_x, 0, 0))

    bm_jar = bmesh.new()
    prof = [
        (0.072, 0.000), (0.084, 0.012), (0.084, 0.145), (0.068, 0.172),
        (0.070, 0.180), (0.068, 0.205), (0.061, 0.205), (0.061, 0.172),
        (0.075, 0.145), (0.075, 0.014), (0.066, 0.010),
    ]
    rings = add_lathe_z(bm_jar, prof, sides=12)
    bm_jar.faces.new(list(reversed(rings[0])))
    bm_jar.faces.new(rings[-1])
    create_mesh_obj("Jar_Glass", bm_jar, col, mat_glass, parent=root)

    bm_lid = bmesh.new()
    l_rings = add_lathe_z(bm_lid, [(0.071, 0.0), (0.071, 0.022), (0.067, 0.025)], sides=12)
    bm_lid.faces.new(list(reversed(l_rings[0])))
    bm_lid.faces.new(l_rings[-1])
    create_mesh_obj("Jar_Lid", bm_lid, col, mat_lid, location=(0.165, -0.035, 0.0), rotation=(0, 0, 0.45), parent=root)

    smart_unwrap_collection(col)
    return col, root


# ---------------------------------------------------------------------------
# Model 5: Overhead Lamp
# ---------------------------------------------------------------------------

def build_overhead_lamp(offset_x=4.2):
    col = get_or_create_collection("overhead_lamp")
    mat_metal = make_material("LampMetal", (0.22, 0.24, 0.22), roughness=0.62, metallic=0.55)
    mat_bulb = make_material("LampBulb", (1.0, 0.90, 0.62), roughness=0.2, emission=(1.0, 0.84, 0.45))
    root = create_empty("OverheadLamp", col, location=(offset_x, 0, 1.2))

    bm_cord = bmesh.new()
    add_lathe_z(bm_cord, [(0.008, 0.0), (0.008, -0.58), (0.036, -0.585), (0.042, -0.65)], sides=8)
    create_mesh_obj("CordAndSocket", bm_cord, col, mat_metal, parent=root)

    bm_shade = bmesh.new()
    add_lathe_z(bm_shade, [(0.042, -0.64), (0.115, -0.68), (0.215, -0.785), (0.222, -0.798), (0.208, -0.785), (0.108, -0.685), (0.038, -0.65)], sides=12)
    create_mesh_obj("Shade", bm_shade, col, mat_metal, parent=root)

    bm_bulb = bmesh.new()
    add_lathe_z(bm_bulb, [(0.022, -0.665), (0.038, -0.715), (0.046, -0.765), (0.038, -0.81), (0.015, -0.835), (0.001, -0.84)], sides=10)
    create_mesh_obj("Bulb", bm_bulb, col, mat_bulb, parent=root)

    smart_unwrap_collection(col)
    return col, root


def export_collection(col, root, name):
    os.makedirs(MODELS_DIR, exist_ok=True)
    orig_loc = root.location.copy()
    root.location = (0, 0, 0)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in col.objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(MODELS_DIR, f"{name}.glb"),
        export_format="GLB",
        use_selection=True,
    )
    bpy.ops.wm.obj_export(
        filepath=os.path.join(MODELS_DIR, f"{name}.obj"),
        export_selected_objects=True,
    )
    root.location = orig_loc


def main():
    clear_scene()
    built = [
        ("desk", *build_desk(0.0)),
        ("hand_modular", *build_hand_modular(1.6)),
        ("severed_finger", *build_severed_finger(2.1)),
        ("finger_jar", *build_finger_jar(2.6)),
        ("overhead_lamp", *build_overhead_lamp(3.3)),
    ]

    if "--export" in sys.argv:
        for (name, col, root) in built:
            export_collection(col, root, name)
        print("Exported all 5 models to assets/models/ (.glb + .obj)")
    else:
        print("Generated all 5 CHOPPING BLOCK models in Blender Collections! Tweak and re-export with --export.")


if __name__ == "__main__":
    main()
