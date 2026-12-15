"""Build and export low-poly stylized desert prop assets for Sandcar in Blender 5.3.

Usage:
    blender.exe --background --python blender/scripts/build_desert_props.py

Generates:
    - blender/sources/desert_props.blend
    - godot/assets/models/rock_boulder.glb
    - godot/assets/models/nebka_bush.glb
    - godot/assets/models/fuel_cache.glb
    - godot/assets/models/camp_tent.glb
    - godot/assets/models/victory_arch.glb
    - godot/assets/models/oasis_palm.glb
    - godot/assets/models/cairn_landmark.glb
    - godot/assets/models/kalut_pillar.glb
    - godot/assets/models/saxaul_tree.glb
    - godot/assets/models/route_post.glb
    - public/assets/models/caravanserai_ruin.glb
    - public/assets/models/salt_outcrop.glb
    - public/assets/models/abandoned_wreck.glb

Coordinate convention:
    Blender (bx, by, bz) exported via export_yup=True maps to Godot (gx=bx, gy=bz, gz=-by).
"""

import math
import os
import random
import struct
import json
import bpy
import bmesh
from mathutils import Matrix, Vector, Euler


# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
BLENDER_DIR = os.path.dirname(SCRIPT_DIR)
REPO_ROOT = os.path.dirname(BLENDER_DIR)
BLEND_OUT = os.path.join(BLENDER_DIR, "sources", "desert_props.blend")
MODELS_OUT_DIR = os.path.join(REPO_ROOT, "public", "assets", "models")


# ---------------------------------------------------------------------------
# Color & Material Helpers
# ---------------------------------------------------------------------------
def srgb_to_linear_channel(c: float) -> float:
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def hex_to_linear_rgba(hex_str: str) -> tuple[float, float, float, float]:
    h = hex_str.lstrip("#")
    r = srgb_to_linear_channel(int(h[0:2], 16) / 255.0)
    g = srgb_to_linear_channel(int(h[2:4], 16) / 255.0)
    b = srgb_to_linear_channel(int(h[4:6], 16) / 255.0)
    return (r, g, b, 1.0)


def create_pbr_material(
    name: str,
    base_hex: str,
    roughness: float = 0.8,
    metallic: float = 0.0,
    emissive_hex: str | None = None,
    emission_strength: float = 0.0,
) -> bpy.types.Material:
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(name=name)
    # Blender 5.3+ creates node_tree by default; only fall back to use_nodes if absent
    if mat.node_tree is None and hasattr(mat, "use_nodes"):
        mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = hex_to_linear_rgba(base_hex)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emissive_hex is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = hex_to_linear_rgba(emissive_hex)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def init_materials() -> dict[str, bpy.types.Material]:
    return {
        "rock_neutral": create_pbr_material("Mat_Rock_Neutral", "#FFFFFF", roughness=0.90, metallic=0.04),
        "bush_neutral": create_pbr_material("Mat_Bush_Neutral", "#FFFFFF", roughness=0.92, metallic=0.00),
        "fuel_teal": create_pbr_material(
            "Mat_Fuel_Teal", "#16A39C", roughness=0.35, metallic=0.25,
            emissive_hex="#0B5955", emission_strength=0.65,
        ),
        "cream_cap": create_pbr_material("Mat_Cream_Cap", "#F7E3C6", roughness=0.50, metallic=0.00),
        "teal_paint": create_pbr_material("Mat_Teal_Paint", "#16A39C", roughness=0.40, metallic=0.20),
        "tent_canvas": create_pbr_material("Mat_Tent_Canvas", "#DCC2A3", roughness=0.88, metallic=0.00),
        "tent_terracotta": create_pbr_material("Mat_Tent_Terracotta", "#B84A1E", roughness=0.88, metallic=0.00),
        "steel_dark": create_pbr_material("Mat_Steel_Dark", "#3B332D", roughness=0.55, metallic=0.55),
        "terracotta_accent": create_pbr_material(
            "Mat_Terracotta_Accent", "#B84A1E", roughness=0.45, metallic=0.00,
            emissive_hex="#4A1A08", emission_strength=0.40,
        ),
        "victory_banner": create_pbr_material(
            "Mat_Victory_Banner", "#1F7975", roughness=0.42, metallic=0.15,
            emissive_hex="#0F4D4A", emission_strength=0.50,
        ),
        "wood_crate": create_pbr_material("Mat_Wood_Crate", "#6E4E31", roughness=0.90, metallic=0.00),
        "wood_trim": create_pbr_material("Mat_Wood_Trim", "#523821", roughness=0.92, metallic=0.00),
        "palm_trunk": create_pbr_material("Mat_Palm_Trunk", "#6B4C32", roughness=0.92, metallic=0.00),
        "palm_frond": create_pbr_material("Mat_Palm_Frond", "#3B6939", roughness=0.78, metallic=0.00),
        "cairn_stone": create_pbr_material("Mat_Cairn_Stone", "#8F5D3C", roughness=0.90, metallic=0.00),
        "cairn_stone_alt": create_pbr_material("Mat_Cairn_Stone_Alt", "#A16B47", roughness=0.92, metallic=0.00),
        "golden_beacon": create_pbr_material(
            "Mat_Golden_Beacon", "#E5C187", roughness=0.40, metallic=0.50,
            emissive_hex="#755A2A", emission_strength=0.50,
        ),
        "kalut_clay_light": create_pbr_material("Mat_Kalut_Clay_Light", "#C89B6E", roughness=0.92, metallic=0.00),
        "kalut_clay_dark": create_pbr_material("Mat_Kalut_Clay_Dark", "#9E6B44", roughness=0.94, metallic=0.00),
        "saxaul_bark": create_pbr_material("Mat_Saxaul_Bark", "#7A6855", roughness=0.94, metallic=0.00),
        "saxaul_foliage": create_pbr_material("Mat_Saxaul_Foliage", "#5E7348", roughness=0.85, metallic=0.00),
        "route_ochre": create_pbr_material("Mat_Route_Ochre", "#D9923B", roughness=0.55, metallic=0.05),
        "mudbrick_wall": create_pbr_material("Mat_Mudbrick_Wall", "#C49A6C", roughness=0.94, metallic=0.00),
        "mudbrick_dark": create_pbr_material("Mat_Mudbrick_Dark", "#9E744B", roughness=0.95, metallic=0.00),
        "salt_crystal": create_pbr_material("Mat_Salt_Crystal", "#F2EFE8", roughness=0.28, metallic=0.05),
        "salt_crust": create_pbr_material("Mat_Salt_Crust", "#D8D0C1", roughness=0.72, metallic=0.00),
        "rusted_iron": create_pbr_material("Mat_Rusted_Iron", "#6E3A24", roughness=0.88, metallic=0.45),
        "weathered_paint": create_pbr_material("Mat_Weathered_Paint", "#9E7B56", roughness=0.82, metallic=0.10),
        "wreck_rubber": create_pbr_material("Mat_Wreck_Rubber", "#262321", roughness=0.90, metallic=0.02),
    }


# ---------------------------------------------------------------------------
# Scene & Mesh Utilities
# ---------------------------------------------------------------------------
def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_or_create_collection(name: str) -> bpy.types.Collection:
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    return col


def godot_to_blender(gx: float, gy: float, gz: float) -> Vector:
    return Vector((gx, -gz, gy))


def finalize_bmesh_object(
    bm: bmesh.types.BMesh,
    name: str,
    collection: bpy.types.Collection,
    materials: list[bpy.types.Material],
    location: Vector = Vector((0.0, 0.0, 0.0)),
    parent: bpy.types.Object | None = None,
    smooth: bool = False,
) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = smooth
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    for mat in materials:
        mesh.materials.append(mat)

    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def create_empty(
    name: str,
    collection: bpy.types.Collection,
    location: Vector = Vector((0.0, 0.0, 0.0)),
) -> bpy.types.Object:
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_type = "PLAIN_AXES"
    obj.empty_display_size = 0.5
    obj.location = location
    collection.objects.link(obj)
    return obj


def assign_face_material(faces: list[bmesh.types.BMFace], mat_idx: int) -> None:
    for f in faces:
        if f.is_valid:
            f.material_index = mat_idx


def add_box(
    bm: bmesh.types.BMesh,
    size: tuple[float, float, float],
    center: Vector = Vector((0.0, 0.0, 0.0)),
    rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
    mat_idx: int = 0,
    bevel_offset: float = 0.0,
) -> list[bmesh.types.BMFace]:
    ret = bmesh.ops.create_cube(bm, size=1.0)
    verts = ret["verts"]
    scale_mat = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    rot_mat = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    trans_mat = Matrix.Translation(center)
    bmesh.ops.transform(bm, matrix=trans_mat @ rot_mat @ scale_mat, verts=verts)

    faces = list({f for v in verts for f in v.link_faces})
    if bevel_offset > 0.0:
        edges = list({e for f in faces for e in f.edges})
        bev = bmesh.ops.bevel(
            bm,
            geom=edges,
            offset=bevel_offset,
            segments=1,
            profile=0.5,
            affect="EDGES",
        )
        faces = [f for f in (set(faces) | set(bev["faces"])) if f.is_valid]
    assign_face_material(faces, mat_idx)
    return faces


def add_cone_frustum(
    bm: bmesh.types.BMesh,
    r_bottom: float,
    r_top: float,
    height: float,
    segments: int,
    base_center: Vector = Vector((0.0, 0.0, 0.0)),
    rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
    mat_idx: int = 0,
    cap_ends: bool = True,
) -> list[bmesh.types.BMFace]:
    ret = bmesh.ops.create_cone(
        bm,
        cap_ends=cap_ends,
        cap_tris=False,
        segments=segments,
        radius1=r_bottom,
        radius2=r_top,
        depth=height,
    )
    verts = ret["verts"]
    # create_cone centers depth around Z=0; shift by +height/2 so base_center sits at bottom
    shift = Matrix.Translation(Vector((0.0, 0.0, height * 0.5)))
    rot_mat = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    trans_mat = Matrix.Translation(base_center)
    bmesh.ops.transform(bm, matrix=trans_mat @ rot_mat @ shift, verts=verts)
    faces = list({f for v in verts for f in v.link_faces})
    assign_face_material(faces, mat_idx)
    return faces


def add_beveled_octahedron(
    bm: bmesh.types.BMesh,
    radius: float,
    bevel_offset: float,
    mat_idx: int = 0,
) -> None:
    bm.clear()
    verts = [
        bm.verts.new((radius, 0.0, 0.0)),
        bm.verts.new((-radius, 0.0, 0.0)),
        bm.verts.new((0.0, radius, 0.0)),
        bm.verts.new((0.0, -radius, 0.0)),
        bm.verts.new((0.0, 0.0, radius * 1.18)),
        bm.verts.new((0.0, 0.0, -radius * 1.18)),
    ]
    tris = [
        (0, 2, 4), (2, 1, 4), (1, 3, 4), (3, 0, 4),
        (2, 0, 5), (1, 2, 5), (3, 1, 5), (0, 3, 5),
    ]
    for a, b, c in tris:
        bm.faces.new((verts[a], verts[b], verts[c]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel_offset > 0.0:
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=bevel_offset,
            segments=1,
            profile=0.5,
            affect="EDGES",
        )
    assign_face_material(list(bm.faces), mat_idx)


# ---------------------------------------------------------------------------
# Reusable Sub-Prop Geometry Builders
# ---------------------------------------------------------------------------
def add_jerrycan(
    bm: bmesh.types.BMesh,
    base_pos: Vector,
    yaw: float,
    size_xyz: tuple[float, float, float],
    mat_body_idx: int,
    mat_cap_idx: int,
) -> None:
    """Build a detailed ribbed jerrycan with recessed grip handle, spout neck, and cream cap.

    size_xyz: (width_x, depth_y, height_z) in Blender space.
    Origin of placement is bottom-center at base_pos.
    """
    w, d, h = size_xyz
    sub = bmesh.new()

    # Main lower hull (0 .. 0.84*h)
    body_h = h * 0.84
    add_box(
        sub,
        size=(w, d, body_h),
        center=Vector((0.0, 0.0, body_h * 0.5)),
        mat_idx=mat_body_idx,
        bevel_offset=min(w, d) * 0.08,
    )

    # Upper raised shoulder on spout side (+X half) + handle bridge across top
    shoulder_w = w * 0.42
    shoulder_h = h * 0.16
    add_box(
        sub,
        size=(shoulder_w, d * 0.90, shoulder_h),
        center=Vector((w * 0.25, 0.0, body_h + shoulder_h * 0.42)),
        mat_idx=mat_body_idx,
        bevel_offset=min(w, d) * 0.05,
    )

    # Rear handle pillar (-X end)
    pillar_w = w * 0.15
    add_box(
        sub,
        size=(pillar_w, d * 0.72, shoulder_h * 1.05),
        center=Vector((-w * 0.38, 0.0, body_h + shoulder_h * 0.45)),
        mat_idx=mat_body_idx,
        bevel_offset=min(w, d) * 0.03,
    )

    # Top carry handle bar spanning between rear pillar and shoulder
    handle_len = w * 0.48
    add_box(
        sub,
        size=(handle_len, d * 0.34, h * 0.075),
        center=Vector((-w * 0.12, 0.0, h - h * 0.04)),
        mat_idx=mat_body_idx,
        bevel_offset=min(w, d) * 0.02,
    )

    # Embossed X-stiffening ribs on both front (-Y) and back (+Y) faces
    rib_len = math.hypot(w * 0.56, body_h * 0.56)
    rib_angle = math.atan2(body_h * 0.56, w * 0.56)
    for y_sign in (-1.0, 1.0):
        for ang_sign in (-1.0, 1.0):
            add_box(
                sub,
                size=(rib_len, d * 0.09, h * 0.055),
                center=Vector((0.0, y_sign * d * 0.49, body_h * 0.50)),
                rot_euler=(0.0, ang_sign * rib_angle, 0.0),
                mat_idx=mat_body_idx,
            )

    # Filler neck & cream screw cap
    cap_x = w * 0.26
    cap_z = body_h + shoulder_h * 0.88
    add_cone_frustum(
        sub,
        r_bottom=d * 0.19,
        r_top=d * 0.17,
        height=h * 0.07,
        segments=8,
        base_center=Vector((cap_x, 0.0, cap_z)),
        mat_idx=mat_body_idx,
    )
    add_cone_frustum(
        sub,
        r_bottom=d * 0.21,
        r_top=d * 0.20,
        height=h * 0.085,
        segments=8,
        base_center=Vector((cap_x, 0.0, cap_z + h * 0.06)),
        mat_idx=mat_cap_idx,
    )

    # Transform sub-bmesh into main bm
    xform = Matrix.Translation(base_pos) @ Euler((0.0, 0.0, yaw), "XYZ").to_matrix().to_4x4()
    bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)

    # Merge sub into bm
    tmp_mesh = bpy.data.meshes.new("_tmp_jerry")
    sub.to_mesh(tmp_mesh)
    sub.free()
    bm.from_mesh(tmp_mesh)
    bpy.data.meshes.remove(tmp_mesh)


def add_wooden_crate(
    bm: bmesh.types.BMesh,
    base_pos: Vector,
    size_xyz: tuple[float, float, float],
    mat_plank_idx: int,
    mat_frame_idx: int,
) -> None:
    """Build a wooden expedition supply crate with corner battens, recessed panels, and cross braces."""
    w, d, h = size_xyz
    # Inner plank core
    add_box(
        bm,
        size=(w * 0.92, d * 0.92, h * 0.92),
        center=base_pos + Vector((0.0, 0.0, h * 0.5)),
        mat_idx=mat_plank_idx,
    )
    # Top & bottom rim battens + 4 vertical corner posts
    batten = 0.09
    for z_pos in (base_pos.z + batten * 0.5, base_pos.z + h - batten * 0.5):
        for y_sign in (-1.0, 1.0):
            add_box(bm, (w, batten, batten), Vector((base_pos.x, base_pos.y + y_sign * (d * 0.5 - batten * 0.5), z_pos)), mat_idx=mat_frame_idx)
        for x_sign in (-1.0, 1.0):
            add_box(bm, (batten, d - batten * 1.6, batten), Vector((base_pos.x + x_sign * (w * 0.5 - batten * 0.5), base_pos.y, z_pos)), mat_idx=mat_frame_idx)
    for x_sign in (-1.0, 1.0):
        for y_sign in (-1.0, 1.0):
            add_box(
                bm,
                (batten, batten, h - batten * 1.6),
                Vector((base_pos.x + x_sign * (w * 0.5 - batten * 0.5), base_pos.y + y_sign * (d * 0.5 - batten * 0.5), base_pos.z + h * 0.5)),
                mat_idx=mat_frame_idx,
            )
    # Diagonal braces on front/back faces
    diag_len = math.hypot(w - batten * 2.0, h - batten * 2.0)
    diag_ang = math.atan2(h - batten * 2.0, w - batten * 2.0)
    for y_sign in (-1.0, 1.0):
        add_box(
            bm,
            (diag_len, batten * 0.65, batten * 0.78),
            Vector((base_pos.x, base_pos.y + y_sign * (d * 0.47), base_pos.z + h * 0.5)),
            rot_euler=(0.0, y_sign * diag_ang, 0.0),
            mat_idx=mat_frame_idx,
        )


def add_expedition_tent(
    bm: bmesh.types.BMesh,
    base_pos: Vector,
    yaw: float,
    mat_canvas_idx: int,
    mat_trim_idx: int,
) -> None:
    """Build a draped 4-corner expedition tent with catenary roof sag, entrance awning, and corner stakes."""
    sub = bmesh.new()

    # 3x3 ring grid + peak for catenary canopy sag
    # Footprint ~4.4m x 4.4m (half-width 2.2m, rotated 45 deg or local square)
    hw = 2.15
    peak_h = 2.68
    eave_h = 0.48

    # Base ground corners and mid-eave points
    c_fl = sub.verts.new((hw, -hw, 0.0))
    c_fr = sub.verts.new((hw, hw, 0.0))
    c_br = sub.verts.new((-hw, hw, 0.0))
    c_bl = sub.verts.new((-hw, -hw, 0.0))

    # Mid-edge ground / raised entrance on +X face
    m_f = sub.verts.new((hw * 1.05, 0.0, 1.18))   # doorway arch apex on +X side
    m_r = sub.verts.new((0.0, hw * 0.94, 0.0))
    m_b = sub.verts.new((-hw * 0.94, 0.0, 0.0))
    m_l = sub.verts.new((0.0, -hw * 0.94, 0.0))

    # Mid-slope catenary ring (sags inward & slightly down for realistic canvas tension)
    s_fl = sub.verts.new((hw * 0.56, -hw * 0.56, peak_h * 0.44))
    s_fr = sub.verts.new((hw * 0.56, hw * 0.56, peak_h * 0.44))
    s_br = sub.verts.new((-hw * 0.54, hw * 0.54, peak_h * 0.42))
    s_bl = sub.verts.new((-hw * 0.54, -hw * 0.54, peak_h * 0.42))

    sm_f = sub.verts.new((hw * 0.62, 0.0, peak_h * 0.62))
    sm_r = sub.verts.new((0.0, hw * 0.48, peak_h * 0.40))
    sm_b = sub.verts.new((-hw * 0.48, 0.0, peak_h * 0.40))
    sm_l = sub.verts.new((0.0, -hw * 0.48, peak_h * 0.40))

    peak = sub.verts.new((0.0, 0.0, peak_h))

    # Inner dark recess backing for doorway
    d_in_l = sub.verts.new((hw * 0.45, -0.58, 0.0))
    d_in_r = sub.verts.new((hw * 0.45, 0.58, 0.0))
    d_in_t = sub.verts.new((hw * 0.45, 0.0, 1.18))

    canvas_tris = [
        # Upper pyramid around peak
        (s_fl, sm_f, peak), (sm_f, s_fr, peak),
        (s_fr, sm_r, peak), (sm_r, s_br, peak),
        (s_br, sm_b, peak), (sm_b, s_bl, peak),
        (s_bl, sm_l, peak), (sm_l, s_fl, peak),
        # Lower skirt: Right (+Y)
        (c_fr, m_r, sm_r), (c_fr, sm_r, s_fr),
        (m_r, c_br, s_br), (m_r, s_br, sm_r),
        # Lower skirt: Back (-X)
        (c_br, m_b, sm_b), (c_br, sm_b, s_br),
        (m_b, c_bl, s_bl), (m_b, s_bl, sm_b),
        # Lower skirt: Left (-Y)
        (c_bl, m_l, sm_l), (c_bl, sm_l, s_bl),
        (m_l, c_fl, s_fl), (m_l, s_fl, sm_l),
        # Front (+X) corner wings flanking doorway
        (c_fl, d_in_l, s_fl), (s_fl, d_in_l, sm_f), (d_in_l, m_f, sm_f),
        (c_fr, s_fr, d_in_r), (s_fr, sm_f, d_in_r), (d_in_r, sm_f, m_f),
        # Awning peak overhang
        (sm_f, m_f, d_in_t),
    ]
    for v1, v2, v3 in canvas_tris:
        f = sub.faces.new((v1, v2, v3))
        f.material_index = mat_canvas_idx

    # Dark doorway interior recess + floor sheet
    door_f = sub.faces.new((d_in_l, d_in_r, d_in_t))
    door_f.material_index = mat_trim_idx
    floor_f = sub.faces.new((c_fl, c_fr, c_br, c_bl))
    floor_f.material_index = mat_trim_idx

    # Center pole finial & 4 corner stakes
    add_cone_frustum(sub, 0.08, 0.03, 0.24, 6, Vector((0.0, 0.0, peak_h - 0.04)), mat_idx=mat_trim_idx)
    for sx, sy in ((hw + 0.14, -hw - 0.14), (hw + 0.14, hw + 0.14), (-hw - 0.14, hw + 0.14), (-hw - 0.14, -hw - 0.14)):
        add_cone_frustum(sub, 0.05, 0.03, 0.28, 5, Vector((sx, sy, 0.0)), mat_idx=mat_trim_idx)

    xform = Matrix.Translation(base_pos) @ Euler((0.0, 0.0, yaw), "XYZ").to_matrix().to_4x4()
    bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)

    tmp_mesh = bpy.data.meshes.new("_tmp_tent")
    sub.to_mesh(tmp_mesh)
    sub.free()
    bm.from_mesh(tmp_mesh)
    bpy.data.meshes.remove(tmp_mesh)


# ---------------------------------------------------------------------------
# Prop Builders (7 Assets)
# ---------------------------------------------------------------------------
def build_rock_boulder(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("Rock_Boulder")
    bm = bmesh.new()
    rng = random.Random(4201)

    # Combine 3 faceted icospheres: 80 + 80 + 20 = 180 tris (target 150-240 tris)
    parts = [
        (2, 1.00, Vector((0.0, 0.0, 0.56)), Vector((1.12, 0.96, 0.68))),
        (2, 0.62, Vector((0.62, 0.22, 0.34)), Vector((0.88, 0.80, 0.66))),
        (1, 0.48, Vector((-0.66, -0.28, 0.22)), Vector((0.92, 0.84, 0.64))),
    ]

    for subdiv, rad, offset, scale_v in parts:
        sub = bmesh.new()
        bmesh.ops.create_icosphere(sub, subdivisions=subdiv, radius=rad)
        for v in sub.verts:
            p = Vector((v.co.x * scale_v.x, v.co.y * scale_v.y, v.co.z * scale_v.z))
            # Wind-carved strata & angular facet displacement
            strata = math.sin(p.z * 7.5 + p.x * 1.8) * 0.07
            ridge = math.cos(p.x * 3.1 - p.y * 2.7) * 0.09
            jitter = (rng.random() - 0.5) * 0.12
            p += p.normalized() * (strata + ridge + jitter)
            p += offset
            # Flatten bottom cleanly onto ground plane z=0
            if p.z < 0.03:
                p.z = 0.0
            v.co = p

        tmp = bpy.data.meshes.new("_tmp_rock")
        sub.to_mesh(tmp)
        sub.free()
        bm.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)

    # Normalize overall footprint cleanly to ~2.3m wide x ~1.4m tall with ground at z=0
    min_x = min(v.co.x for v in bm.verts)
    max_x = max(v.co.x for v in bm.verts)
    min_y = min(v.co.y for v in bm.verts)
    max_y = max(v.co.y for v in bm.verts)
    min_z = min(v.co.z for v in bm.verts)
    max_z = max(v.co.z for v in bm.verts)
    cx = (min_x + max_x) * 0.5
    cy = (min_y + max_y) * 0.5
    sx = 2.30 / max(0.01, max_x - min_x)
    sy = 1.98 / max(0.01, max_y - min_y)
    sz = 1.40 / max(0.01, max_z - min_z)
    for v in bm.verts:
        v.co.x = (v.co.x - cx) * sx
        v.co.y = (v.co.y - cy) * sy
        v.co.z = (v.co.z - min_z) * sz

    assign_face_material(list(bm.faces), 0)
    finalize_bmesh_object(bm, "Rock_Boulder", col, [mats["rock_neutral"]], smooth=False)
    return col


def build_nebka_bush(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("Nebka_Bush")
    bm = bmesh.new()
    rng = random.Random(7309)

    def add_foliage_tuft(origin: Vector, dir_vec: Vector, length: float, max_r: float) -> None:
        """Build a 4-sided 2-tier diamond/tamarisk spray (~24 tris)."""
        d_norm = dir_vec.normalized()
        up_ref = Vector((0.0, 0.0, 1.0)) if abs(d_norm.z) < 0.92 else Vector((1.0, 0.0, 0.0))
        side_a = d_norm.cross(up_ref).normalized()
        side_b = d_norm.cross(side_a).normalized()

        ring_specs = [
            (0.00, max_r * 0.22),
            (0.38, max_r * 0.92),
            (0.76, max_r * 0.68),
        ]
        rings = []
        for frac, rad in ring_specs:
            center = origin + d_norm * (length * frac)
            ring = []
            for k in range(4):
                ang = (k / 4.0) * math.tau + frac * 0.35
                r_j = rad * (0.86 + rng.random() * 0.28)
                pt = center + (side_a * math.cos(ang) + side_b * math.sin(ang)) * r_j
                if pt.z < 0.02:
                    pt.z = 0.02
                ring.append(bm.verts.new(pt))
            rings.append(ring)
        tip = bm.verts.new(origin + d_norm * length)

        # Base cap (4 tris via quad split or 2 tris)
        bm.faces.new((rings[0][3], rings[0][2], rings[0][1], rings[0][0]))
        for r_idx in range(len(rings) - 1):
            r0 = rings[r_idx]
            r1 = rings[r_idx + 1]
            for k in range(4):
                kn = (k + 1) % 4
                bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
        top_ring = rings[-1]
        for k in range(4):
            kn = (k + 1) % 4
            bm.faces.new((top_ring[k], top_ring[kn], tip))

    # Central low nebka root mound + 7 radiating tamarisk tufts (~174 tris total)
    add_cone_frustum(bm, r_bottom=0.36, r_top=0.16, height=0.22, segments=6, base_center=Vector((0.0, 0.0, 0.0)))

    # 1 upright crown tuft + 6 angled radial tufts
    add_foliage_tuft(Vector((0.0, 0.0, 0.14)), Vector((0.04, -0.03, 1.0)), length=1.22, max_r=0.34)
    for i in range(6):
        az = (i / 6.0) * math.tau + (rng.random() - 0.5) * 0.32
        tilt = 0.62 + rng.random() * 0.25
        dir_v = Vector((math.cos(az) * math.sin(tilt), math.sin(az) * math.sin(tilt), math.cos(tilt)))
        origin = Vector((math.cos(az) * 0.14, math.sin(az) * 0.14, 0.10))
        add_foliage_tuft(origin, dir_v, length=0.95 + rng.random() * 0.22, max_r=0.29 + rng.random() * 0.06)

    # Fit cleanly to ~1.8m wide, ~1.35m tall, base at z=0
    min_x = min(v.co.x for v in bm.verts)
    max_x = max(v.co.x for v in bm.verts)
    min_y = min(v.co.y for v in bm.verts)
    max_y = max(v.co.y for v in bm.verts)
    min_z = min(v.co.z for v in bm.verts)
    max_z = max(v.co.z for v in bm.verts)
    cx = (min_x + max_x) * 0.5
    cy = (min_y + max_y) * 0.5
    sx = 1.80 / max(0.01, max_x - min_x)
    sy = 1.80 / max(0.01, max_y - min_y)
    sz = 1.35 / max(0.01, max_z - min_z)
    for v in bm.verts:
        v.co.x = (v.co.x - cx) * sx
        v.co.y = (v.co.y - cy) * sy
        v.co.z = (v.co.z - min_z) * sz

    assign_face_material(list(bm.faces), 0)
    finalize_bmesh_object(bm, "Nebka_Bush", col, [mats["bush_neutral"]], smooth=False)
    return col


def build_fuel_cache(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("Fuel_Cache")
    root = create_empty("Fuel_Cache", col)

    # 3 jerrycans on ground matching desert_world.gd positions
    bm_cans = bmesh.new()
    can_specs = [
        (godot_to_blender(0.0, 0.0, 0.0), 0.08),
        (godot_to_blender(0.95, 0.0, 0.35), -0.35),
        (godot_to_blender(-0.85, 0.0, 0.45), 0.42),
    ]
    for pos, yaw in can_specs:
        add_jerrycan(bm_cans, pos, yaw, (0.66, 0.38, 1.08), mat_body_idx=0, mat_cap_idx=1)

    finalize_bmesh_object(
        bm_cans,
        "Fuel_Jerrycans",
        col,
        [mats["fuel_teal"], mats["cream_cap"]],
        parent=root,
        smooth=False,
    )

    # Separate child mesh named Animated_Marker centered at Godot y=4.2
    bm_marker = bmesh.new()
    add_beveled_octahedron(bm_marker, radius=0.95, bevel_offset=0.10, mat_idx=0)
    finalize_bmesh_object(
        bm_marker,
        "Animated_Marker",
        col,
        [mats["fuel_teal"]],
        location=godot_to_blender(0.0, 4.2, 0.0),
        parent=root,
        smooth=False,
    )
    return col


def build_camp_tent(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("Camp_Tent")
    root = create_empty("Camp_Tent", col)

    # 1. Draped expedition canvas tent at Godot (-9.5, 0.0, -2.5)
    bm_tent = bmesh.new()
    add_expedition_tent(
        bm_tent,
        godot_to_blender(-9.5, 0.0, -2.5),
        yaw=math.pi * 0.25,
        mat_canvas_idx=0,
        mat_trim_idx=1,
    )
    finalize_bmesh_object(
        bm_tent,
        "Expedition_Tent",
        col,
        [mats["tent_canvas"], mats["steel_dark"]],
        parent=root,
        smooth=False,
    )

    # 2. Flagpole + terracotta flag at Godot (-7.5, 0..7.2, -5.5)
    bm_flag = bmesh.new()
    pole_base = godot_to_blender(-7.5, 0.0, -5.5)
    add_cone_frustum(bm_flag, 0.22, 0.16, 0.18, 8, pole_base, mat_idx=0)
    add_cone_frustum(bm_flag, 0.12, 0.08, 7.2, 8, pole_base, mat_idx=0)
    add_cone_frustum(bm_flag, 0.11, 0.03, 0.20, 8, pole_base + Vector((0.0, 0.0, 7.2)), mat_idx=0)
    # Waved terracotta flag attached to pole at x=-7.5, extending +2.4m toward x=-5.1, z=5.92..6.88
    flag_segs = 6
    flag_w = 2.4
    flag_h = 0.95
    flag_z0 = 6.4 - flag_h * 0.5
    flag_t = 0.04
    cols_v = []
    for i in range(flag_segs + 1):
        u = i / flag_segs
        fx = pole_base.x + u * flag_w
        fy = pole_base.y + math.sin(u * math.pi * 2.2) * 0.14 * u
        fz_bot = flag_z0 - u * 0.05
        fz_top = fz_bot + flag_h
        v_fl = bm_flag.verts.new((fx, fy - flag_t * 0.5, fz_bot))
        v_bl = bm_flag.verts.new((fx, fy + flag_t * 0.5, fz_bot))
        v_ft = bm_flag.verts.new((fx, fy - flag_t * 0.5, fz_top))
        v_bt = bm_flag.verts.new((fx, fy + flag_t * 0.5, fz_top))
        cols_v.append((v_fl, v_bl, v_ft, v_bt))
    for i in range(flag_segs):
        a = cols_v[i]
        b = cols_v[i + 1]
        for fverts in ((a[0], b[0], b[2], a[2]), (b[1], a[1], a[3], b[3]), (a[2], b[2], b[3], a[3]), (b[0], a[0], a[1], b[1])):
            f = bm_flag.faces.new(fverts)
            f.material_index = 1
    bm_flag.faces.new((cols_v[0][1], cols_v[0][0], cols_v[0][2], cols_v[0][3])).material_index = 1
    bm_flag.faces.new((cols_v[-1][0], cols_v[-1][1], cols_v[-1][3], cols_v[-1][2])).material_index = 1

    finalize_bmesh_object(
        bm_flag,
        "Camp_Flagpole",
        col,
        [mats["steel_dark"], mats["terracotta_accent"]],
        parent=root,
        smooth=False,
    )

    # 3. Trailhead signpost at Godot (-4.6, 0..2.5, -8.5) with angled arrow board
    bm_sign = bmesh.new()
    sign_base = godot_to_blender(-4.6, 0.0, -8.5)
    add_cone_frustum(bm_sign, 0.10, 0.08, 2.5, 6, sign_base, mat_idx=0)
    sign_center = godot_to_blender(-4.1, 2.15, -8.5)
    add_box(bm_sign, (1.80, 0.12, 0.45), sign_center, rot_euler=(0.0, 0.0, 0.25), mat_idx=1, bevel_offset=0.02)
    # Arrowhead tip on sign right edge
    arrow_tip_pos = sign_center + Vector((math.cos(0.25) * 0.94, math.sin(0.25) * 0.94, 0.0))
    add_cone_frustum(
        bm_sign, 0.28, 0.01, 0.36, 4,
        arrow_tip_pos - Vector((math.cos(0.25) * 0.08, math.sin(0.25) * 0.08, 0.0)),
        rot_euler=(0.0, math.pi * 0.5, 0.25),
        mat_idx=1,
    )
    finalize_bmesh_object(
        bm_sign,
        "Trailhead_Signpost",
        col,
        [mats["steel_dark"], mats["teal_paint"]],
        parent=root,
        smooth=False,
    )

    # 4. Wooden supply crate + spare teal jerrycan at Godot (-6.8, 0, -1.0)
    bm_props = bmesh.new()
    add_wooden_crate(bm_props, godot_to_blender(-6.8, 0.0, -1.0), (1.50, 1.10, 0.90), mat_plank_idx=0, mat_frame_idx=1)
    add_jerrycan(bm_props, godot_to_blender(-6.5, 0.90, -1.0), -0.18, (0.55, 0.32, 0.90), mat_body_idx=2, mat_cap_idx=3)
    finalize_bmesh_object(
        bm_props,
        "Camp_Supplies",
        col,
        [mats["wood_crate"], mats["wood_trim"], mats["teal_paint"], mats["cream_cap"]],
        parent=root,
        smooth=False,
    )
    return col


def build_victory_arch(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("Victory_Arch")
    root = create_empty("Victory_Arch", col)

    # 1. Twin 9.5m steel gantry pillars at x=+-5.2, z=-6.0 + top banner (11.0x1.4) at y=8.8
    bm_gantry = bmesh.new()
    for sx in (-5.2, 5.2):
        p_base = godot_to_blender(sx, 0.0, -6.0)
        # Anchor plinth
        add_box(bm_gantry, (0.95, 0.95, 0.32), p_base + Vector((0.0, 0.0, 0.16)), mat_idx=0, bevel_offset=0.04)
        # Main 9.5m tapered steel pillar
        add_cone_frustum(bm_gantry, 0.34, 0.24, 9.5, 8, p_base, mat_idx=0)
        # Structural flange rings
        for ring_z, ring_r in ((3.2, 0.36), (6.4, 0.33), (8.05, 0.31), (9.42, 0.29)):
            add_cone_frustum(bm_gantry, ring_r, ring_r, 0.16, 8, p_base + Vector((0.0, 0.0, ring_z)), mat_idx=0)
        # Diagonal top gusset brace toward arch center
        inward = -1.0 if sx > 0 else 1.0
        add_box(
            bm_gantry,
            (1.65, 0.22, 0.22),
            p_base + Vector((inward * 0.72, 0.0, 7.65)),
            rot_euler=(0.0, -inward * 0.68, 0.0),
            mat_idx=0,
        )

    # Steel perimeter frame around banner
    banner_center = godot_to_blender(0.0, 8.8, -6.0)
    add_box(bm_gantry, (11.16, 0.44, 0.14), banner_center + Vector((0.0, 0.0, 0.72)), mat_idx=0)
    add_box(bm_gantry, (11.16, 0.44, 0.14), banner_center + Vector((0.0, 0.0, -0.72)), mat_idx=0)
    for ex in (-5.48, 5.48):
        add_box(bm_gantry, (0.20, 0.44, 1.48), banner_center + Vector((ex, 0.0, 0.0)), mat_idx=0)

    # Glowing oasis-teal victory banner (11.0 x 1.4 at y=8.8)
    add_box(bm_gantry, (11.0, 0.35, 1.40), banner_center, mat_idx=1, bevel_offset=0.03)
    # Terracotta/teal end accent ribs
    for ex in (-4.8, 4.8):
        add_box(bm_gantry, (0.38, 0.40, 1.24), banner_center + Vector((ex, 0.0, 0.0)), mat_idx=2)

    finalize_bmesh_object(
        bm_gantry,
        "Victory_Gantry",
        col,
        [mats["steel_dark"], mats["victory_banner"], mats["terracotta_accent"]],
        parent=root,
        smooth=False,
    )

    # 2. Terracotta expedition tent + crate + jerrycan side props (matching desert_world.gd)
    bm_side = bmesh.new()
    add_expedition_tent(
        bm_side,
        godot_to_blender(-9.5, 0.0, -2.5),
        yaw=math.pi * 0.25,
        mat_canvas_idx=0,
        mat_trim_idx=1,
    )
    add_wooden_crate(bm_side, godot_to_blender(-6.8, 0.0, -1.0), (1.50, 1.10, 0.90), mat_plank_idx=2, mat_frame_idx=3)
    add_jerrycan(bm_side, godot_to_blender(-6.5, 0.90, -1.0), -0.18, (0.55, 0.32, 0.90), mat_body_idx=4, mat_cap_idx=5)
    finalize_bmesh_object(
        bm_side,
        "Victory_Camp_Props",
        col,
        [
            mats["tent_terracotta"],
            mats["steel_dark"],
            mats["wood_crate"],
            mats["wood_trim"],
            mats["teal_paint"],
            mats["cream_cap"],
        ],
        parent=root,
        smooth=False,
    )
    return col


def build_oasis_palm(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("Oasis_Palm")
    bm = bmesh.new()

    # Curved segmented palm trunk (~5.6m tall, origin at z=0)
    num_segs = 10
    total_h = 5.60
    seg_h = total_h / num_segs

    def trunk_center(t: float) -> Vector:
        # Gentle organic arc leaning ~0.52m in +X and 0.16m in +Y
        return Vector((
            math.sin(t * math.pi * 0.72) * 0.52,
            math.sin(t * math.pi * 0.95) * 0.16,
            t * total_h,
        ))

    for i in range(num_segs):
        t0 = i / num_segs
        t1 = (i + 1) / num_segs
        p0 = trunk_center(t0)
        p1 = trunk_center(t1)
        vec = p1 - p0
        r_bot = 0.34 - 0.15 * t0
        r_top = (0.34 - 0.15 * t1) * 1.12  # flared date-palm bark lip!
        rot_q = Vector((0.0, 0.0, 1.0)).rotation_difference(vec.normalized())
        add_cone_frustum(
            bm,
            r_bottom=r_bot,
            r_top=r_top,
            height=vec.length * 1.04,
            segments=7,
            base_center=p0,
            rot_euler=tuple(rot_q.to_euler("XYZ")),
            mat_idx=0,
        )

    crown = trunk_center(1.0)
    # Fibrous crown hub
    add_cone_frustum(bm, 0.24, 0.18, 0.34, 7, crown - Vector((0.0, 0.0, 0.15)), mat_idx=0)

    # 7 arched palm fronds with 3D V-folded frond blades (so undersides never cull)
    num_fronds = 7
    for f_idx in range(num_fronds):
        az = (f_idx / num_fronds) * math.tau + 0.25
        elev_bias = 0.18 if (f_idx % 2 == 0) else -0.04
        rad_dir = Vector((math.cos(az), math.sin(az), 0.0))
        side_dir = Vector((-math.sin(az), math.cos(az), 0.0))

        frond_len = 2.85 + (f_idx % 3) * 0.16
        steps = 5
        ribs = []
        for s in range(steps + 1):
            u = s / steps
            reach = u * frond_len
            # Arch upward then droop gracefully
            dz = math.sin(u * math.pi * 0.85) * (0.68 + elev_bias) - (u ** 2.1) * 1.25
            spine_pt = crown + Vector((0.0, 0.0, 0.10)) + rad_dir * reach + Vector((0.0, 0.0, dz))
            width = math.sin(max(0.08, u) * math.pi * 0.92) * 0.56
            if s == steps:
                width = 0.03
            droop_v = max(0.04, width * 0.28)
            v_mid_top = bm.verts.new(spine_pt + Vector((0.0, 0.0, 0.035)))
            v_mid_bot = bm.verts.new(spine_pt - Vector((0.0, 0.0, 0.035)))
            v_left = bm.verts.new(spine_pt + side_dir * width - Vector((0.0, 0.0, droop_v)))
            v_right = bm.verts.new(spine_pt - side_dir * width - Vector((0.0, 0.0, droop_v)))
            ribs.append((v_mid_top, v_mid_bot, v_left, v_right))

        for s in range(steps):
            a = ribs[s]
            b = ribs[s + 1]
            quads = (
                (a[0], b[0], b[2], a[2]),  # top-left
                (a[3], b[3], b[0], a[0]),  # top-right
                (a[2], b[2], b[1], a[1]),  # bot-left
                (a[1], b[1], b[3], a[3]),  # bot-right
            )
            for q in quads:
                f = bm.faces.new(q)
                f.material_index = 1

    finalize_bmesh_object(
        bm,
        "Oasis_Palm",
        col,
        [mats["palm_trunk"], mats["palm_frond"]],
        smooth=False,
    )
    return col


def build_cairn_landmark(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("Cairn_Landmark")
    root = create_empty("Cairn_Landmark", col)
    rng = random.Random(9012)

    bm = bmesh.new()

    # 1. Stacked stone cairn base (~2.6m tall, origin at z=0)
    tiers = [
        (2.35, 1.98, 0.62, 0.00, 7, 0),
        (1.94, 1.72, 0.54, 0.56, 7, 1),
        (1.70, 1.48, 0.50, 1.06, 6, 0),
        (1.46, 1.28, 0.46, 1.52, 7, 1),
        (1.26, 1.08, 0.42, 1.92, 6, 0),
        (1.06, 0.84, 0.34, 2.28, 6, 1),
    ]
    for r_b, r_t, h_t, z0, segs, m_idx in tiers:
        sub = bmesh.new()
        add_cone_frustum(
            sub, r_b, r_t, h_t, segs,
            Vector(((rng.random() - 0.5) * 0.14, (rng.random() - 0.5) * 0.14, z0)),
            rot_euler=(0.0, 0.0, rng.random() * math.tau),
            mat_idx=m_idx,
        )
        for v in sub.verts:
            v.co.x += (rng.random() - 0.5) * 0.14
            v.co.y += (rng.random() - 0.5) * 0.14
            if v.co.z > 0.05:
                v.co.z += (rng.random() - 0.5) * 0.05
        tmp = bpy.data.meshes.new("_tmp_cairn")
        sub.to_mesh(tmp)
        sub.free()
        bm.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)

    # Base anchor chocking stones
    for i in range(5):
        ang = (i / 5.0) * math.tau + 0.3
        sx = math.cos(ang) * 2.15
        sy = math.sin(ang) * 2.15
        add_cone_frustum(bm, 0.52, 0.34, 0.45, 5, Vector((sx, sy, 0.0)), rot_euler=(0.0, 0.0, ang), mat_idx=i % 2)

    # 2. Survey mast (9.5m tall, anchored at z=0.80 inside cairn -> top at z=10.30, clearing marker at z=11.4)
    mast_z0 = 0.80
    add_cone_frustum(bm, 0.28, 0.24, 0.22, 8, Vector((0.0, 0.0, 2.58)), mat_idx=2)
    add_cone_frustum(bm, 0.18, 0.12, 9.50, 8, Vector((0.0, 0.0, mast_z0)), mat_idx=3)
    # Crossarm & telemetry fin near top of mast (z=9.65)
    add_box(bm, (1.35, 0.10, 0.10), Vector((0.0, 0.0, 9.65)), mat_idx=2)
    add_box(bm, (0.28, 0.44, 0.06), Vector((0.55, 0.0, 9.75)), rot_euler=(0.35, 0.0, 0.0), mat_idx=3)
    add_box(bm, (0.28, 0.44, 0.06), Vector((-0.55, 0.0, 9.75)), rot_euler=(0.35, 0.0, 0.0), mat_idx=3)
    # Top emitter collar at z=10.30
    add_cone_frustum(bm, 0.20, 0.14, 0.18, 8, Vector((0.0, 0.0, 10.22)), mat_idx=3)

    finalize_bmesh_object(
        bm,
        "Cairn_Base",
        col,
        [mats["cairn_stone"], mats["cairn_stone_alt"], mats["steel_dark"], mats["golden_beacon"]],
        parent=root,
        smooth=False,
    )

    # 3. Separate child mesh named Animated_Marker (beveled golden octahedron centered at Godot y=11.4)
    # Named Cairn_Animated_Marker in .blend because Blender object names are globally unique;
    # main() temporarily swaps it to exact "Animated_Marker" when exporting cairn_landmark.glb.
    bm_marker = bmesh.new()
    add_beveled_octahedron(bm_marker, radius=0.95, bevel_offset=0.10, mat_idx=0)
    finalize_bmesh_object(
        bm_marker,
        "Cairn_Animated_Marker",
        col,
        [mats["golden_beacon"]],
        location=godot_to_blender(0.0, 11.4, 0.0),
        parent=root,
        smooth=False,
    )
    return col


def build_kalut_pillar(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    """Wind-eroded stratified clay yardang spire with horizontal erosion bands."""
    col = get_or_create_collection("Kalut_Pillar")
    bm = bmesh.new()
    rng = random.Random(4101)

    # 9 vertical strata rings from z=0 to z=4.2m: alternating resistant ledges & undercut bands
    # (z, rx, ry, x_shift, y_shift, mat_idx_above)
    strata = [
        (0.00, 1.35, 0.92, 0.00, 0.00, 1),
        (0.45, 1.05, 0.72, 0.05, -0.02, 0),
        (0.85, 1.24, 0.85, 0.08, 0.02, 1),
        (1.35, 0.82, 0.58, 0.14, 0.03, 0),
        (1.80, 1.02, 0.70, 0.18, -0.02, 1),
        (2.35, 0.68, 0.48, 0.22, 0.02, 0),
        (2.85, 0.82, 0.56, 0.25, 0.04, 1),
        (3.45, 0.48, 0.36, 0.28, 0.01, 0),
        (4.05, 0.34, 0.26, 0.30, -0.01, 0),
    ]
    segs = 8
    rings: list[list[bmesh.types.BMVert]] = []
    for r_idx, (z, rx, ry, x_sh, y_sh, _) in enumerate(strata):
        ring = []
        for k in range(segs):
            ang = (k / segs) * math.tau + 0.18
            # Asymmetric yardang profile: streamlined nose at +X, broader tail at -X
            lobe = 1.0 + 0.16 * math.cos(ang * 2.0 + r_idx * 0.4) + (rng.random() - 0.5) * 0.18
            vx = x_sh + math.cos(ang) * rx * lobe
            vy = y_sh + math.sin(ang) * ry * lobe
            vz = z + (0.0 if r_idx == 0 else (rng.random() - 0.5) * 0.08)
            ring.append(bm.verts.new((vx, vy, vz)))
        rings.append(ring)

    # Bottom cap
    f_bot = bm.faces.new(list(reversed(rings[0])))
    f_bot.material_index = 1

    # Side bands with alternating clay strata materials
    for r_idx in range(len(rings) - 1):
        r0 = rings[r_idx]
        r1 = rings[r_idx + 1]
        m_idx = strata[r_idx][5]
        for k in range(segs):
            kn = (k + 1) % segs
            f = bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
            f.material_index = m_idx

    # Eroded sloped cap
    top_center = bm.verts.new((0.32, 0.0, 4.22))
    top_ring = rings[-1]
    for k in range(segs):
        kn = (k + 1) % segs
        f = bm.faces.new((top_ring[k], top_ring[kn], top_center))
        f.material_index = 0

    # Two low windward talus buttress ridges at base
    for side in (-1.0, 1.0):
        add_cone_frustum(
            bm, r_bottom=0.58, r_top=0.18, height=0.95, segments=5,
            base_center=Vector((-0.65, side * 0.48, 0.0)),
            rot_euler=(side * 0.12, 0.25, side * 0.4),
            mat_idx=1,
        )

    # Ground at z=0
    min_z = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z -= min_z

    finalize_bmesh_object(bm, "Kalut_Pillar", col, [mats["kalut_clay_light"], mats["kalut_clay_dark"]], smooth=False)
    return col


def build_saxaul_tree(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    """Twisted desert saxaul/tamarix shrub-tree."""
    col = get_or_create_collection("Saxaul_Tree")
    bm = bmesh.new()
    rng = random.Random(5202)

    def add_twisted_branch(points: list[tuple[Vector, float]], segs: int = 5, mat_idx: int = 0) -> None:
        branch_rings = []
        for idx, (pt, rad) in enumerate(points):
            if idx < len(points) - 1:
                tangent = (points[idx + 1][0] - pt).normalized()
            else:
                tangent = (pt - points[idx - 1][0]).normalized()
            up_ref = Vector((0.0, 0.0, 1.0)) if abs(tangent.z) < 0.92 else Vector((1.0, 0.0, 0.0))
            side_a = tangent.cross(up_ref).normalized()
            side_b = tangent.cross(side_a).normalized()
            ring = []
            for k in range(segs):
                ang = (k / segs) * math.tau + idx * 0.45
                pos = pt + (side_a * math.cos(ang) + side_b * math.sin(ang)) * rad
                ring.append(bm.verts.new(pos))
            branch_rings.append(ring)

        f_base = bm.faces.new(list(reversed(branch_rings[0])))
        f_base.material_index = mat_idx
        for i in range(len(branch_rings) - 1):
            r0, r1 = branch_rings[i], branch_rings[i + 1]
            for k in range(segs):
                kn = (k + 1) % segs
                f = bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                f.material_index = mat_idx
        f_tip = bm.faces.new(branch_rings[-1])
        f_tip.material_index = mat_idx

    def add_foliage_cluster(origin: Vector, dir_vec: Vector, length: float, max_r: float) -> None:
        d_norm = dir_vec.normalized()
        up_ref = Vector((0.0, 0.0, 1.0)) if abs(d_norm.z) < 0.92 else Vector((1.0, 0.0, 0.0))
        side_a = d_norm.cross(up_ref).normalized()
        side_b = d_norm.cross(side_a).normalized()
        rings = []
        for frac, rad in ((0.0, max_r * 0.28), (0.42, max_r), (0.78, max_r * 0.62)):
            center = origin + d_norm * (length * frac)
            ring = []
            for k in range(4):
                ang = (k / 4.0) * math.tau + frac * 0.4
                r_j = rad * (0.85 + rng.random() * 0.30)
                pt = center + (side_a * math.cos(ang) + side_b * math.sin(ang)) * r_j
                ring.append(bm.verts.new(pt))
            rings.append(ring)
        tip = bm.verts.new(origin + d_norm * length)
        f_b = bm.faces.new((rings[0][3], rings[0][2], rings[0][1], rings[0][0]))
        f_b.material_index = 1
        for i in range(len(rings) - 1):
            r0, r1 = rings[i], rings[i + 1]
            for k in range(4):
                kn = (k + 1) % 4
                f = bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                f.material_index = 1
        for k in range(4):
            kn = (k + 1) % 4
            f = bm.faces.new((rings[-1][k], rings[-1][kn], tip))
            f.material_index = 1

    # Gnarled main trunk splitting low
    add_twisted_branch([
        (Vector((0.0, 0.0, 0.0)), 0.24),
        (Vector((0.08, -0.06, 0.42)), 0.19),
        (Vector((-0.04, 0.05, 0.88)), 0.15),
    ], segs=5, mat_idx=0)

    # 4 crooked primary limbs + secondary twigs + foliage tufts
    limb_specs = [
        (Vector((-0.02, 0.04, 0.80)), Vector((0.55, 0.32, 1.55)), Vector((0.88, 0.52, 2.25))),
        (Vector((0.02, -0.03, 0.72)), Vector((-0.62, 0.28, 1.42)), Vector((-1.02, 0.48, 2.08))),
        (Vector((0.04, 0.02, 0.78)), Vector((-0.24, -0.68, 1.48)), Vector((-0.42, -1.08, 2.15))),
        (Vector((0.00, 0.00, 0.86)), Vector((0.18, -0.35, 1.72)), Vector((0.36, -0.58, 2.55))),
    ]
    for p0, p1, p2 in limb_specs:
        add_twisted_branch([(p0, 0.12), (p1, 0.08), (p2, 0.04)], segs=5, mat_idx=0)
        tuft_dir = (p2 - p1).normalized() + Vector((0.0, 0.0, 0.35))
        add_foliage_cluster(p2 - tuft_dir * 0.15, tuft_dir, length=0.78 + rng.random() * 0.20, max_r=0.34)
        # Side twig
        twig_dir = Vector(((rng.random() - 0.5) * 0.9, (rng.random() - 0.5) * 0.9, 0.65)).normalized()
        twig_end = p1 + twig_dir * 0.68
        add_twisted_branch([(p1, 0.065), (twig_end, 0.03)], segs=4, mat_idx=0)
        add_foliage_cluster(twig_end - twig_dir * 0.10, twig_dir + Vector((0.0, 0.0, 0.25)), length=0.66, max_r=0.28)

    min_z = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z -= min_z

    finalize_bmesh_object(bm, "Saxaul_Tree", col, [mats["saxaul_bark"], mats["saxaul_foliage"]], smooth=False)
    return col


def build_route_post(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    """Weathered wooden/iron desert trail post with directional marker."""
    col = get_or_create_collection("Route_Post")
    bm = bmesh.new()

    # Base chocking stones (mat_idx=2: cairn_stone)
    for i in range(5):
        ang = (i / 5.0) * math.tau + 0.25
        sx = math.cos(ang) * 0.26
        sy = math.sin(ang) * 0.26
        add_cone_frustum(bm, 0.19, 0.11, 0.22, 5, Vector((sx, sy, 0.0)), rot_euler=(0.0, 0.0, ang), mat_idx=2)

    # Slightly weathered tilted timber post (mat_idx=0: wood_crate)
    tilt = (0.04, 0.05, 0.12)
    add_box(bm, (0.14, 0.14, 2.35), Vector((0.0, 0.0, 1.15)), rot_euler=tilt, mat_idx=0)

    # Iron base sleeve & top cap collar (mat_idx=1: steel_dark)
    add_box(bm, (0.17, 0.17, 0.28), Vector((0.0, 0.0, 0.20)), rot_euler=tilt, mat_idx=1)
    add_box(bm, (0.17, 0.17, 0.10), Vector((0.05, -0.04, 2.32)), rot_euler=tilt, mat_idx=1)

    # Iron mounting bracket at z=1.95
    add_box(bm, (0.20, 0.20, 0.18), Vector((0.04, -0.03, 1.95)), rot_euler=tilt, mat_idx=1)

    # Directional marker plank pointing +X (wood body + ochre painted tip)
    add_box(bm, (0.62, 0.06, 0.22), Vector((0.28, -0.03, 1.95)), rot_euler=(0.04, 0.03, 0.0), mat_idx=0)
    # Ochre painted arrow head tip
    add_cone_frustum(
        bm, r_bottom=0.16, r_top=0.01, height=0.26, segments=4,
        base_center=Vector((0.58, -0.03, 1.95)),
        rot_euler=(0.0, math.pi * 0.5, 0.0),
        mat_idx=3,
    )

    min_z = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z -= min_z

    finalize_bmesh_object(
        bm, "Route_Post", col,
        [mats["wood_crate"], mats["steel_dark"], mats["cairn_stone"], mats["route_ochre"]],
        smooth=False,
    )
    return col


def build_caravanserai_ruin(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    """Mudbrick desert ruin wall & archway."""
    col = get_or_create_collection("Caravanserai_Ruin")
    bm = bmesh.new()

    # Main twin battered mudbrick piers flanking a 2.6m archway (x = -1.95 and +1.95)
    for x_sign in (-1.0, 1.0):
        px = x_sign * 1.95
        # Lower battered pier plinth
        add_box(bm, (1.45, 1.35, 1.20), Vector((px, 0.0, 0.60)), mat_idx=1)
        # Upper pier shaft
        add_box(bm, (1.28, 1.18, 2.20), Vector((px, 0.0, 2.30)), mat_idx=0)

    # Pointed Persian arch voussoirs spanning x=-1.35..+1.35, z=2.55..3.65
    arch_segs = [
        (-1.05, 2.85, 0.72, 0.52, 0.55),
        (-0.55, 3.30, 0.72, 0.48, 0.98),
        (0.00, 3.48, 0.66, 0.50, 0.00),
        (0.55, 3.30, 0.72, 0.48, -0.98),
        (1.05, 2.85, 0.72, 0.52, -0.55),
    ]
    for ax, az, aw, ah, rot_y in arch_segs:
        add_box(bm, (aw, 1.08, ah), Vector((ax, 0.0, az)), rot_euler=(0.0, rot_y, 0.0), mat_idx=1)

    # Stepped crumbling parapet wall above archway
    add_box(bm, (4.85, 1.05, 0.75), Vector((0.0, 0.0, 3.88)), mat_idx=0)
    add_box(bm, (2.40, 0.92, 0.52), Vector((-0.65, 0.0, 4.45)), mat_idx=1)
    add_box(bm, (1.10, 0.90, 0.42), Vector((1.45, 0.0, 4.38)), mat_idx=0)

    # Broken wing wall extending to -X (stepped ruin)
    add_box(bm, (1.85, 0.95, 2.40), Vector((-3.45, 0.08, 1.20)), mat_idx=0)
    add_box(bm, (1.35, 0.88, 1.35), Vector((-4.85, 0.14, 0.675)), mat_idx=1)

    # Short broken stub wall extending to +X
    add_box(bm, (1.30, 0.95, 1.75), Vector((3.15, -0.06, 0.875)), mat_idx=0)

    # Fallen mudbrick & stone rubble blocks at base
    rubble_specs = [
        ((-2.95, -0.85, 0.24), (0.68, 0.52, 0.48), (0.12, 0.08, 0.42), 1),
        ((-4.35, -0.72, 0.20), (0.58, 0.48, 0.40), (-0.08, 0.14, -0.35), 2),
        ((2.65, 0.78, 0.22), (0.62, 0.50, 0.44), (0.10, -0.12, 0.65), 1),
        ((1.15, -0.92, 0.18), (0.52, 0.44, 0.36), (-0.15, 0.06, 0.25), 2),
    ]
    for pos, sz, rot, m_idx in rubble_specs:
        add_box(bm, sz, Vector(pos), rot_euler=rot, mat_idx=m_idx)

    min_z = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z -= min_z

    finalize_bmesh_object(
        bm, "Caravanserai_Ruin", col,
        [mats["mudbrick_wall"], mats["mudbrick_dark"], mats["cairn_stone"]],
        smooth=False,
    )
    return col


def build_salt_outcrop(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    """Crystalline salt ridge cluster."""
    col = get_or_create_collection("Salt_Outcrop")
    bm = bmesh.new()
    rng = random.Random(6303)

    # Low evaporite crust base mound (mat_idx=1: salt_crust)
    add_cone_frustum(bm, r_bottom=1.12, r_top=0.78, height=0.26, segments=8, base_center=Vector((0.0, 0.0, 0.0)), mat_idx=1)

    # 8 faceted crystalline salt spires erupting from the crust (mat_idx=0: salt_crystal)
    crystal_specs = [
        ((0.00, 0.00, 0.10), 0.34, 0.14, 1.05, 6, (0.08, -0.06, 0.2)),
        ((0.36, 0.18, 0.08), 0.28, 0.10, 0.82, 5, (0.28, 0.18, 0.8)),
        ((-0.34, 0.22, 0.08), 0.26, 0.11, 0.74, 6, (-0.22, 0.26, 1.4)),
        ((0.24, -0.32, 0.06), 0.25, 0.09, 0.68, 5, (0.24, -0.32, 2.1)),
        ((-0.28, -0.26, 0.06), 0.24, 0.09, 0.62, 5, (-0.30, -0.24, 0.5)),
        ((0.62, -0.08, 0.02), 0.20, 0.07, 0.48, 5, (0.38, -0.10, 1.1)),
        ((-0.58, -0.04, 0.02), 0.20, 0.07, 0.44, 5, (-0.36, 0.12, 2.6)),
        ((0.05, 0.48, 0.04), 0.22, 0.08, 0.54, 6, (0.14, 0.34, 0.9)),
    ]
    for pos, rb, rt, h, segs, rot in crystal_specs:
        add_cone_frustum(bm, rb, rt, h, segs, Vector(pos), rot_euler=rot, mat_idx=0)
        # Sharp crystal pyramid tip
        tip_base = Vector(pos) + Euler(rot, "XYZ").to_matrix() @ Vector((0.0, 0.0, h))
        add_cone_frustum(bm, rt, 0.01, h * 0.22, segs, tip_base, rot_euler=rot, mat_idx=0)

    # Ground at z=0
    for v in bm.verts:
        if v.co.z < 0.0:
            v.co.z = 0.0
        else:
            v.co.x += (rng.random() - 0.5) * 0.03
            v.co.y += (rng.random() - 0.5) * 0.03

    finalize_bmesh_object(bm, "Salt_Outcrop", col, [mats["salt_crystal"], mats["salt_crust"]], smooth=False)
    return col


def build_abandoned_wreck(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    """Half-buried weathered desert expedition vehicle wreck for survival scavenging/landmarks."""
    col = get_or_create_collection("Abandoned_Wreck")
    bm = bmesh.new()

    # Materials: 0=rusted_iron, 1=weathered_paint, 2=wreck_rubber, 3=steel_dark, 4=kalut_clay_light (sand drift)
    # Sand drift mound around the buried chassis
    add_cone_frustum(
        bm, r_bottom=2.55, r_top=1.65, height=0.28, segments=10,
        base_center=Vector((0.0, 0.0, 0.0)), mat_idx=4,
    )

    # Tilted rusted ladder-frame rails (half-buried in sand)
    tilt = (0.14, -0.18, 0.08)
    for rx in (-0.48, 0.48):
        add_box(bm, (0.12, 3.60, 0.14), Vector((rx, 0.0, 0.34)), rot_euler=tilt, mat_idx=0, bevel_offset=0.015)

    # Crossmembers & bent front bumper
    for cy in (-1.35, -0.35, 0.65, 1.45):
        add_box(bm, (1.06, 0.12, 0.10), Vector((0.0, cy, 0.34)), rot_euler=tilt, mat_idx=0)
    add_box(bm, (1.68, 0.18, 0.16), Vector((0.0, 1.82, 0.48)), rot_euler=(0.14, -0.22, 0.15), mat_idx=3, bevel_offset=0.02)

    # Weathered cab body shell (open/stripped hood & roof rack)
    add_box(bm, (1.62, 1.45, 0.68), Vector((0.02, 0.25, 0.72)), rot_euler=tilt, mat_idx=1, bevel_offset=0.04)
    # Cab upper greenhouse / roof pillars
    add_box(bm, (1.50, 1.15, 0.56), Vector((0.04, 0.02, 1.24)), rot_euler=tilt, mat_idx=1, bevel_offset=0.04)
    # Open/crumpled hood & engine bay
    add_box(bm, (1.54, 1.08, 0.52), Vector((-0.02, 1.18, 0.66)), rot_euler=(0.18, -0.18, 0.08), mat_idx=1, bevel_offset=0.03)
    add_box(bm, (1.42, 0.92, 0.08), Vector((0.08, 1.12, 1.04)), rot_euler=(0.45, -0.24, 0.14), mat_idx=0, bevel_offset=0.01)

    # Rear pickup bed walls (rusted)
    add_box(bm, (1.62, 1.38, 0.54), Vector((0.0, -1.05, 0.66)), rot_euler=tilt, mat_idx=0, bevel_offset=0.03)

    # Exposed rear axle & 3 remaining weathered wheels (one missing/buried)
    add_cone_frustum(
        bm, r_bottom=0.07, r_top=0.07, height=1.85, segments=8,
        base_center=Vector((-0.92, -1.10, 0.32)), rot_euler=(0.0, math.pi / 2.0, 0.08), mat_idx=3,
    )
    wheel_specs = [
        (Vector((-0.94, 1.18, 0.42)), (0.0, math.pi / 2.0, 0.22)),
        (Vector((0.92, -1.08, 0.36)), (0.0, math.pi / 2.0, -0.12)),
        (Vector((-0.96, -1.12, 0.38)), (0.0, math.pi / 2.0, 0.08)),
    ]
    for w_pos, w_rot in wheel_specs:
        add_cone_frustum(
            bm, r_bottom=0.42, r_top=0.42, height=0.28, segments=12,
            base_center=w_pos, rot_euler=w_rot, mat_idx=2,
        )
        add_cone_frustum(
            bm, r_bottom=0.22, r_top=0.22, height=0.30, segments=8,
            base_center=w_pos, rot_euler=w_rot, mat_idx=0,
        )

    # Tilted spare wheel leaning against the rear bed
    add_cone_frustum(
        bm, r_bottom=0.40, r_top=0.40, height=0.26, segments=12,
        base_center=Vector((0.88, -0.22, 0.42)), rot_euler=(0.25, 1.15, 0.30), mat_idx=2,
    )

    min_z = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z -= min_z

    finalize_bmesh_object(
        bm,
        "Abandoned_Wreck",
        col,
        [
            mats["rusted_iron"],
            mats["weathered_paint"],
            mats["wreck_rubber"],
            mats["steel_dark"],
            mats["kalut_clay_light"],
        ],
        smooth=False,
    )
    return col


# ---------------------------------------------------------------------------
# Export & Inspection
# ---------------------------------------------------------------------------
def select_collection_objects(col: bpy.types.Collection) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for obj in col.all_objects:
        obj.hide_set(False)
        obj.hide_viewport = False
        obj.select_set(True)
    if col.all_objects:
        bpy.context.view_layer.objects.active = col.all_objects[0]


def export_collection_glb(col: bpy.types.Collection, filepath: str) -> None:
    select_collection_objects(col)
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_normals=True,
        export_texcoords=True,
        export_animations=False,
    )


def read_glb_summary(filepath: str) -> dict:
    with open(filepath, "rb") as f:
        magic, version, total_len = struct.unpack("<4sII", f.read(12))
        chunk_len, chunk_type = struct.unpack("<I4s", f.read(8))
        gltf = json.loads(f.read(chunk_len).decode("utf-8"))
    accessors = gltf.get("accessors", [])
    meshes = gltf.get("meshes", [])
    raw_nodes = gltf.get("nodes", [])
    nodes = []
    bb_min = [float("inf")] * 3
    bb_max = [float("-inf")] * 3
    for n in raw_nodes:
        t = n.get("translation") or [0.0, 0.0, 0.0]
        m_idx = n.get("mesh")
        if m_idx is not None:
            for prim in meshes[m_idx].get("primitives", []):
                pos_acc_idx = prim.get("attributes", {}).get("POSITION")
                if pos_acc_idx is not None:
                    acc = accessors[pos_acc_idx]
                    pmin = acc.get("min", [0, 0, 0])
                    pmax = acc.get("max", [0, 0, 0])
                    for ax in range(3):
                        bb_min[ax] = min(bb_min[ax], pmin[ax] + t[ax])
                        bb_max[ax] = max(bb_max[ax], pmax[ax] + t[ax])
        nodes.append({
            "name": n.get("name"),
            "translation": n.get("translation"),
            "mesh": m_idx,
            "children": n.get("children"),
        })
    materials = [m.get("name") for m in gltf.get("materials", [])]
    return {
        "size_bytes": os.path.getsize(filepath),
        "nodes": nodes,
        "materials": materials,
        "bbox_min": [round(v, 3) for v in bb_min],
        "bbox_max": [round(v, 3) for v in bb_max],
    }


def collection_tri_count(col: bpy.types.Collection) -> int:
    total = 0
    for obj in col.all_objects:
        if obj.type == "MESH":
            for poly in obj.data.polygons:
                total += len(poly.vertices) - 2
    return total


def main() -> None:
    reset_scene()
    mats = init_materials()

    exports = [
        (build_rock_boulder(mats), "rock_boulder.glb"),
        (build_nebka_bush(mats), "nebka_bush.glb"),
        (build_fuel_cache(mats), "fuel_cache.glb"),
        (build_camp_tent(mats), "camp_tent.glb"),
        (build_victory_arch(mats), "victory_arch.glb"),
        (build_oasis_palm(mats), "oasis_palm.glb"),
        (build_cairn_landmark(mats), "cairn_landmark.glb"),
        (build_kalut_pillar(mats), "kalut_pillar.glb"),
        (build_saxaul_tree(mats), "saxaul_tree.glb"),
        (build_route_post(mats), "route_post.glb"),
        (build_caravanserai_ruin(mats), "caravanserai_ruin.glb"),
        (build_salt_outcrop(mats), "salt_outcrop.glb"),
        (build_abandoned_wreck(mats), "abandoned_wreck.glb"),
    ]

    os.makedirs(os.path.dirname(BLEND_OUT), exist_ok=True)
    os.makedirs(MODELS_OUT_DIR, exist_ok=True)

    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print(f"[build_desert_props] Saved {BLEND_OUT} ({os.path.getsize(BLEND_OUT)} bytes)")

    for col, filename in exports:
        out_path = os.path.join(MODELS_OUT_DIR, filename)
        swapped = False
        if filename == "cairn_landmark.glb":
            fuel_marker = bpy.data.objects.get("Animated_Marker")
            cairn_marker = bpy.data.objects.get("Cairn_Animated_Marker")
            if fuel_marker is not None and cairn_marker is not None:
                fuel_marker.name = "_Fuel_Animated_Marker_tmp"
                cairn_marker.name = "Animated_Marker"
                swapped = True
        export_collection_glb(col, out_path)
        if swapped:
            cairn_marker.name = "Cairn_Animated_Marker"
            fuel_marker.name = "Animated_Marker"
        tris = collection_tri_count(col)
        info = read_glb_summary(out_path)
        print(f"[build_desert_props] Exported {filename}: {info['size_bytes']} bytes, {tris} tris")
        print(f"  godot bbox min={info['bbox_min']} max={info['bbox_max']}")
        print(f"  materials: {info['materials']}")
        print(f"  nodes: {info['nodes']}")


if __name__ == "__main__":
    main()
