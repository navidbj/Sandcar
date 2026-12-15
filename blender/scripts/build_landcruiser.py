"""Procedural Blender 5.3 builder for the showroom-grade Land Cruiser 70/80 Expedition 4x4.

Coordinate convention (Blender Z-up -> Godot Y-up via glTF export_yup=True):
  Godot (gx, gy, gz)  <==>  Blender (bx = gx, by = -gz, bz = gy)
  - Godot -Z (forward) == Blender +Y
  - Godot +Z (rear)    == Blender -Y
  - Godot +Y (up)      == Blender +Z
  - Godot +X (right)   == Blender +X

Outputs:
  - blender/models/landcruiser_expedition.blend
  - public/assets/models/vehicles/landcruiser.glb

Run headlessly:
  blender --background --python-exit-code 1 --python blender/scripts/build_landcruiser.py
"""

from __future__ import annotations

import math
import os
import sys
import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector


REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BLEND_OUT = os.path.join(REPO_ROOT, "blender", "models", "landcruiser_expedition.blend")
GLB_OUT = os.path.join(REPO_ROOT, "public", "assets", "models", "vehicles", "landcruiser.glb")

# Exact Godot vehicle dimensions matching VehicleSim & VehicleRig
WHEEL_RADIUS = 0.464
WHEEL_WIDTH = 0.34
AXLE_FRONT_BY = 1.42   # Godot gz = -1.42
AXLE_REAR_BY = -1.38   # Godot gz = +1.38
TRACK_HALF_X = 0.95    # Godot gx = +/-0.95
HUB_REST_BZ = -0.176   # Godot gy = -0.176
SPRING_TOP_BZ = 0.32   # Godot gy = +0.32
SPRING_TRACK_X = 0.646 # Godot gx = +/-0.646
ARCH_CENTER_BZ = 0.08
ARCH_RADIUS = 0.565    # Clears 0.464m tire even at full +0.08m bump & full lock


def to_blender(gx: float, gy: float, gz: float) -> Vector:
    """Convert Godot (x, y, z) coordinates to Blender (x, y, z)."""
    return Vector((gx, -gz, gy))


def srgb_channel_to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_to_linear_rgba(hex_str: str, alpha: float = 1.0) -> tuple[float, float, float, float]:
    h = hex_str.lstrip("#")
    r = srgb_channel_to_linear(int(h[0:2], 16) / 255.0)
    g = srgb_channel_to_linear(int(h[2:4], 16) / 255.0)
    b = srgb_channel_to_linear(int(h[4:6], 16) / 255.0)
    return (r, g, b, alpha)


def hex_to_srgb_rgba(hex_str: str, alpha: float = 1.0) -> tuple[float, float, float, float]:
    h = hex_str.lstrip("#")
    return (int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0, alpha)


# ---------------------------------------------------------------------------
# Procedural PBR Image Texture Synthesis (packed cleanly into .blend / .glb)
# ---------------------------------------------------------------------------

def _heightfield_to_normal_rgba(height: np.ndarray, strength: float = 1.5) -> np.ndarray:
    """Convert a 2D tileable heightfield [0..1] into tangent-space RGBA normal map."""
    h, w = height.shape
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = -dy
    nz = np.ones_like(height)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[:, :, 0] = (nx * inv_len) * 0.5 + 0.5
    rgba[:, :, 1] = (ny * inv_len) * 0.5 + 0.5
    rgba[:, :, 2] = (nz * inv_len) * 0.5 + 0.5
    return np.clip(rgba, 0.0, 1.0)


def _create_packed_image(name: str, rgba: np.ndarray, colorspace: str = "Non-Color") -> bpy.types.Image:
    h, w, _ = rgba.shape
    img = bpy.data.images.new(name, width=w, height=h, alpha=False)
    img.colorspace_settings.name = colorspace
    img.pixels.foreach_set(rgba.astype(np.float32).ravel())
    img.pack()
    return img


def generate_procedural_textures() -> dict[str, bpy.types.Image]:
    """Synthesize subtle tileable PBR albedo, roughness, and normal maps via NumPy."""
    rng = np.random.default_rng(42)
    n = 256
    y, x = np.mgrid[0:n, 0:n].astype(np.float32) / n

    # 1. Clearcoat micro-roughness / subtle orange-peel normal for body paint
    peel_h = (
        0.5 * np.sin(2.0 * math.pi * (x * 24.0 + y * 7.0)) * np.cos(2.0 * math.pi * (y * 23.0 - x * 5.0))
        + 0.35 * rng.normal(0.0, 0.25, (n, n))
    ).astype(np.float32)
    paint_norm = _heightfield_to_normal_rgba(peel_h, strength=0.35)

    # 2. Brushed aluminum / steel directional grain
    streak = rng.normal(0.0, 1.0, (n, 16)).astype(np.float32)
    streak_full = np.repeat(streak, n // 16, axis=1)
    fine_grain = rng.normal(0.0, 0.22, (n, n)).astype(np.float32)
    metal_h = (
        0.6 * np.sin(2.0 * math.pi * y * 48.0 + streak_full * 0.8)
        + 0.4 * fine_grain
    ).astype(np.float32)
    metal_norm = _heightfield_to_normal_rgba(metal_h, strength=0.9)
    metal_rough_val = np.clip(0.38 + 0.06 * metal_h, 0.26, 0.52)
    metal_rough = np.ones((n, n, 4), dtype=np.float32)
    metal_rough[:, :, 0] = metal_rough_val
    metal_rough[:, :, 1] = metal_rough_val
    metal_rough[:, :, 2] = metal_rough_val

    # 3. Tire / dark rubber micro-grain
    rubber_h = (
        0.65 * rng.normal(0.0, 0.45, (n, n))
        + 0.35 * np.sin(2.0 * math.pi * x * 32.0) * np.sin(2.0 * math.pi * y * 32.0)
    ).astype(np.float32)
    tire_norm = _heightfield_to_normal_rgba(rubber_h, strength=1.4)
    tire_rough_val = np.clip(0.74 + 0.07 * rubber_h, 0.62, 0.86)
    tire_rough = np.ones((n, n, 4), dtype=np.float32)
    tire_rough[:, :, 0] = tire_rough_val
    tire_rough[:, :, 1] = tire_rough_val
    tire_rough[:, :, 2] = tire_rough_val

    # 4. Expedition crate wood grain (albedo + normal + roughness)
    warp = 0.04 * np.sin(2.0 * math.pi * x * 3.0) + 0.02 * np.sin(2.0 * math.pi * x * 7.0)
    rings = 0.5 + 0.5 * np.sin(2.0 * math.pi * (y * 14.0 + warp * 18.0))
    fibers = rng.normal(0.0, 0.08, (n, n)).astype(np.float32)
    wood_h = np.clip(0.75 * rings + 0.25 * fibers, 0.0, 1.0)
    wood_norm = _heightfield_to_normal_rgba(wood_h, strength=1.6)
    wood_albedo = np.ones((n, n, 4), dtype=np.float32)
    # Warm honey-oak wood tones stored directly in sRGB space for Blender 8-bit sRGB PNG packing
    base_r, base_g, base_b, _ = hex_to_srgb_rgba("#B58856")
    dark_r, dark_g, dark_b, _ = hex_to_srgb_rgba("#7C552E")
    t_wood = np.clip(wood_h, 0.0, 1.0)
    wood_albedo[:, :, 0] = dark_r + (base_r - dark_r) * t_wood
    wood_albedo[:, :, 1] = dark_g + (base_g - dark_g) * t_wood
    wood_albedo[:, :, 2] = dark_b + (base_b - dark_b) * t_wood

    wood_rough_val = np.clip(0.74 + 0.12 * (1.0 - t_wood), 0.58, 0.92)
    wood_rough = np.ones((n, n, 4), dtype=np.float32)
    wood_rough[:, :, 0] = wood_rough_val
    wood_rough[:, :, 1] = wood_rough_val
    wood_rough[:, :, 2] = wood_rough_val

    return {
        "paint_norm": _create_packed_image("Tex_Paint_Normal", paint_norm, "Non-Color"),
        "metal_norm": _create_packed_image("Tex_Metal_Normal", metal_norm, "Non-Color"),
        "metal_rough": _create_packed_image("Tex_Metal_Rough", metal_rough, "Non-Color"),
        "tire_norm": _create_packed_image("Tex_Tire_Normal", tire_norm, "Non-Color"),
        "tire_rough": _create_packed_image("Tex_Tire_Rough", tire_rough, "Non-Color"),
        "wood_albedo": _create_packed_image("Tex_Wood_Albedo", wood_albedo, "sRGB"),
        "wood_norm": _create_packed_image("Tex_Wood_Normal", wood_norm, "Non-Color"),
        "wood_rough": _create_packed_image("Tex_Wood_Rough", wood_rough, "Non-Color"),
    }


def _attach_tex(
    mat: bpy.types.Material,
    socket_name: str,
    image: bpy.types.Image,
    is_normal: bool = False,
    normal_strength: float = 0.25,
) -> None:
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = image
    if is_normal:
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = normal_strength
        nt.links.new(tex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs[socket_name])
    else:
        nt.links.new(tex.outputs["Color"], bsdf.inputs[socket_name])


def make_pbr_material(
    name: str,
    base_hex: str,
    roughness: float = 0.5,
    metallic: float = 0.0,
    coat_weight: float = 0.0,
    coat_roughness: float = 0.25,
    emission_hex: str | None = None,
    emission_strength: float = 0.0,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    if mat.node_tree is None:
        mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = hex_to_linear_rgba(base_hex)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat_weight
        bsdf.inputs["Coat Roughness"].default_value = coat_roughness
    if emission_hex is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = hex_to_linear_rgba(emission_hex)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def create_materials(textures: dict[str, bpy.types.Image]) -> dict[str, bpy.types.Material]:
    paint = make_pbr_material(
        "Mat_Body_Paint",
        "#B84A1E",
        roughness=0.30,
        metallic=0.18,
        coat_weight=0.82,
        coat_roughness=0.14,
    )
    _attach_tex(paint, "Normal", textures["paint_norm"], is_normal=True, normal_strength=0.06)

    roof = make_pbr_material(
        "Mat_Roof_White",
        "#EFEAD8",
        roughness=0.38,
        metallic=0.04,
        coat_weight=0.30,
        coat_roughness=0.24,
    )
    _attach_tex(roof, "Normal", textures["paint_norm"], is_normal=True, normal_strength=0.07)

    glass = make_pbr_material(
        "Mat_Glass",
        "#090D12",
        roughness=0.06,
        metallic=0.25,
        coat_weight=0.85,
        coat_roughness=0.04,
    )

    headlight = make_pbr_material(
        "Mat_Headlight",
        "#FFF6DF",
        roughness=0.12,
        metallic=0.10,
        emission_hex="#FFE6AD",
        emission_strength=1.1,
    )

    taillight = make_pbr_material(
        "Mat_Taillight",
        "#9C1616",
        roughness=0.20,
        metallic=0.10,
        emission_hex="#FF241C",
        emission_strength=0.35,
    )

    amber = make_pbr_material(
        "Mat_Amber_Light",
        "#D97706",
        roughness=0.18,
        metallic=0.08,
        emission_hex="#FF9500",
        emission_strength=0.45,
    )

    trim = make_pbr_material("Mat_Trim_Dark", "#161618", roughness=0.68, metallic=0.05)
    _attach_tex(trim, "Normal", textures["tire_norm"], is_normal=True, normal_strength=0.18)

    steel = make_pbr_material("Mat_Steel", "#212327", roughness=0.38, metallic=0.78)
    _attach_tex(steel, "Normal", textures["metal_norm"], is_normal=True, normal_strength=0.16)
    _attach_tex(steel, "Roughness", textures["metal_rough"], is_normal=False)

    wheel_face = make_pbr_material("Mat_Wheel_Face", "#2C3036", roughness=0.30, metallic=0.86)
    _attach_tex(wheel_face, "Normal", textures["metal_norm"], is_normal=True, normal_strength=0.10)

    chrome = make_pbr_material("Mat_Chrome", "#E2E4E8", roughness=0.14, metallic=0.96)
    _attach_tex(chrome, "Normal", textures["metal_norm"], is_normal=True, normal_strength=0.04)

    alloy_rim = make_pbr_material("Mat_Alloy_Rim", "#CDD2DA", roughness=0.22, metallic=0.90)
    _attach_tex(alloy_rim, "Normal", textures["metal_norm"], is_normal=True, normal_strength=0.10)

    spring_red = make_pbr_material("Mat_Spring_Red", "#CE2212", roughness=0.34, metallic=0.45, coat_weight=0.4)

    teal = make_pbr_material("Mat_Teal_Gear", "#167A75", roughness=0.44, metallic=0.14)
    _attach_tex(teal, "Normal", textures["tire_norm"], is_normal=True, normal_strength=0.12)

    wood = make_pbr_material("Mat_Crate_Wood", "#B58856", roughness=0.76, metallic=0.03)
    _attach_tex(wood, "Base Color", textures["wood_albedo"], is_normal=False)
    _attach_tex(wood, "Normal", textures["wood_norm"], is_normal=True, normal_strength=0.28)
    _attach_tex(wood, "Roughness", textures["wood_rough"], is_normal=False)

    sand_track = make_pbr_material("Mat_Sand_Track", "#E2AC19", roughness=0.52, metallic=0.08)
    _attach_tex(sand_track, "Normal", textures["tire_norm"], is_normal=True, normal_strength=0.15)

    tire = make_pbr_material("Mat_Tire", "#18191C", roughness=0.74, metallic=0.03)
    _attach_tex(tire, "Normal", textures["tire_norm"], is_normal=True, normal_strength=0.30)
    _attach_tex(tire, "Roughness", textures["tire_rough"], is_normal=False)

    tire_groove = make_pbr_material("Mat_Tire_Groove", "#0E0F11", roughness=0.90, metallic=0.02)
    _attach_tex(tire_groove, "Normal", textures["tire_norm"], is_normal=True, normal_strength=0.22)

    return {
        "paint": paint,
        "roof": roof,
        "glass": glass,
        "headlight": headlight,
        "taillight": taillight,
        "amber": amber,
        "trim": trim,
        "steel": steel,
        "wheel_face": wheel_face,
        "chrome": chrome,
        "alloy": alloy_rim,
        "spring_red": spring_red,
        "teal": teal,
        "wood": wood,
        "sand_track": sand_track,
        "tire": tire,
        "tire_groove": tire_groove,
    }


# ---------------------------------------------------------------------------
# BMesh Geometry Primitives
# ---------------------------------------------------------------------------

def _assign_mat(faces: list[bmesh.types.BMFace], mat_idx: int, smooth: bool = True) -> None:
    for f in faces:
        if f.is_valid:
            f.material_index = mat_idx
            f.smooth = smooth


def _collect_bevel_faces(
    orig_faces: list[bmesh.types.BMFace],
    b_ret: dict,
) -> list[bmesh.types.BMFace]:
    """Collect all valid faces from an initial primitive and any bevel verts/edges/faces."""
    collected: set[bmesh.types.BMFace] = {f for f in orig_faces if f.is_valid}
    collected.update(f for f in b_ret.get("faces", []) if f.is_valid)
    for v in b_ret.get("verts", []):
        if v.is_valid:
            collected.update(f for f in v.link_faces if f.is_valid)
    for e in b_ret.get("edges", []):
        if e.is_valid:
            collected.update(f for f in e.link_faces if f.is_valid)
    return list(collected)


def bm_add_box(
    bm: bmesh.types.BM,
    size: tuple[float, float, float],
    center: tuple[float, float, float],
    mat_idx: int,
    rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
    bevel_width: float = 0.0,
    bevel_segments: int = 1,
    rot_matrix: Matrix | None = None,
) -> list[bmesh.types.BMFace]:
    sx, sy, sz = size
    rot_m = rot_matrix if rot_matrix is not None else (
        Matrix.Rotation(rot_euler[2], 4, "Z")
        @ Matrix.Rotation(rot_euler[1], 4, "Y")
        @ Matrix.Rotation(rot_euler[0], 4, "X")
    )
    mat = Matrix.Translation(center) @ rot_m @ Matrix.Diagonal((sx, sy, sz, 1.0))
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=mat)
    verts = ret["verts"]
    faces = list({f for v in verts for f in v.link_faces})
    _assign_mat(faces, mat_idx)
    if bevel_width > 0.0:
        edges = list({e for f in faces for e in f.edges})
        b_ret = bmesh.ops.bevel(
            bm,
            geom=edges,
            offset=bevel_width,
            segments=bevel_segments,
            profile=0.5,
            affect="EDGES",
            clamp_overlap=True,
        )
        faces = _collect_bevel_faces(faces, b_ret)
        _assign_mat(faces, mat_idx)
    return faces


def bm_add_cylinder(
    bm: bmesh.types.BM,
    radius1: float,
    radius2: float,
    depth: float,
    segments: int,
    center: tuple[float, float, float],
    mat_idx: int,
    rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
    cap_ends: bool = True,
    bevel_caps: float = 0.0,
) -> list[bmesh.types.BMFace]:
    mat = (
        Matrix.Translation(center)
        @ Matrix.Rotation(rot_euler[2], 4, "Z")
        @ Matrix.Rotation(rot_euler[1], 4, "Y")
        @ Matrix.Rotation(rot_euler[0], 4, "X")
    )
    ret = bmesh.ops.create_cone(
        bm,
        cap_ends=cap_ends,
        cap_tris=False,
        segments=segments,
        radius1=radius1,
        radius2=radius2,
        depth=depth,
        matrix=mat,
    )
    verts = ret["verts"]
    faces = list({f for v in verts for f in v.link_faces})
    _assign_mat(faces, mat_idx)
    if bevel_caps > 0.0 and cap_ends:
        cap_edges = [
            e
            for f in faces
            for e in f.edges
            if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(40.0)
        ]
        if cap_edges:
            b_ret = bmesh.ops.bevel(
                bm,
                geom=list(set(cap_edges)),
                offset=bevel_caps,
                segments=1,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )
            faces = _collect_bevel_faces(faces, b_ret)
            _assign_mat(faces, mat_idx)
    return faces


def bm_add_sphere(
    bm: bmesh.types.BM,
    radius: float,
    center: tuple[float, float, float],
    mat_idx: int,
    u_segments: int = 16,
    v_segments: int = 10,
    scale_xyz: tuple[float, float, float] = (1.0, 1.0, 1.0),
) -> list[bmesh.types.BMFace]:
    mat = Matrix.Translation(center) @ Matrix.Diagonal((*scale_xyz, 1.0))
    ret = bmesh.ops.create_uvsphere(
        bm,
        u_segments=u_segments,
        v_segments=v_segments,
        radius=radius,
        matrix=mat,
    )
    verts = ret["verts"]
    faces = list({f for v in verts for f in v.link_faces})
    _assign_mat(faces, mat_idx)
    return faces


def bm_add_torus_arc(
    bm: bmesh.types.BM,
    center: tuple[float, float, float],
    major_r: float,
    minor_r: float,
    major_segs: int,
    minor_segs: int,
    mat_idx: int,
    start_deg: float = 0.0,
    end_deg: float = 360.0,
    rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
    cap_ends: bool = False,
) -> list[bmesh.types.BMFace]:
    """Create a torus or toroidal arc (for D-rings, steering wheel, light bezels, etc.)."""
    full_circle = abs(end_deg - start_deg) >= 359.9
    steps = major_segs if full_circle else major_segs + 1
    xform = (
        Matrix.Translation(center)
        @ Matrix.Rotation(rot_euler[2], 4, "Z")
        @ Matrix.Rotation(rot_euler[1], 4, "Y")
        @ Matrix.Rotation(rot_euler[0], 4, "X")
    )
    rings = []
    for i in range(steps):
        t = i / major_segs
        ang = math.radians(start_deg + (end_deg - start_deg) * t)
        ca, sa = math.cos(ang), math.sin(ang)
        ring = []
        for j in range(minor_segs):
            b = (2.0 * math.pi * j) / minor_segs
            r = major_r + math.cos(b) * minor_r
            p = xform @ Vector((r * ca, r * sa, math.sin(b) * minor_r))
            ring.append(bm.verts.new(p))
        rings.append(ring)

    faces = []
    seg_count = major_segs if full_circle else major_segs
    for i in range(seg_count):
        r0 = rings[i]
        r1 = rings[(i + 1) % len(rings)]
        for j in range(minor_segs):
            jn = (j + 1) % minor_segs
            faces.append(bm.faces.new((r0[j], r0[jn], r1[jn], r1[j])))

    if not full_circle and cap_ends:
        faces.append(bm.faces.new(list(reversed(rings[0]))))
        faces.append(bm.faces.new(rings[-1]))

    _assign_mat(faces, mat_idx)
    return faces


def bm_add_swept_tube(
    bm: bmesh.types.BM,
    points: list[Vector],
    radius: float | list[float],
    ring_segs: int,
    mat_idx: int,
    closed: bool = False,
    cap_ends: bool = True,
) -> list[bmesh.types.BMFace]:
    """Sweep a circular cross-section along a 3D polyline with parallel-transport framing."""
    rings: list[list[bmesh.types.BMVert]] = []
    n = len(points)
    prev_tangent: Vector | None = None
    prev_normal: Vector | None = None

    for i, p in enumerate(points):
        if closed:
            tangent = (points[(i + 1) % n] - points[(i - 1) % n]).normalized()
        elif i == 0:
            tangent = (points[1] - points[0]).normalized()
        elif i == n - 1:
            tangent = (points[-1] - points[-2]).normalized()
        else:
            tangent = (points[i + 1] - points[i - 1]).normalized()

        if prev_normal is None:
            ref = Vector((0.0, 0.0, 1.0)) if abs(tangent.z) < 0.92 else Vector((1.0, 0.0, 0.0))
            normal = tangent.cross(ref).normalized()
        else:
            rot_q = prev_tangent.rotation_difference(tangent)
            normal = (rot_q @ prev_normal).normalized()
        binormal = tangent.cross(normal).normalized()
        prev_tangent = tangent
        prev_normal = normal

        rad = radius[i] if isinstance(radius, list) else radius
        ring = []
        for s in range(ring_segs):
            ang = (2.0 * math.pi * s) / ring_segs
            offset = (normal * math.cos(ang) + binormal * math.sin(ang)) * rad
            ring.append(bm.verts.new(p + offset))
        rings.append(ring)

    faces: list[bmesh.types.BMFace] = []
    seg_count = n if closed else n - 1
    for i in range(seg_count):
        r0 = rings[i]
        r1 = rings[(i + 1) % n]
        for s in range(ring_segs):
            sn = (s + 1) % ring_segs
            faces.append(bm.faces.new((r0[s], r0[sn], r1[sn], r1[s])))

    if not closed and cap_ends:
        faces.append(bm.faces.new(list(reversed(rings[0]))))
        faces.append(bm.faces.new(rings[-1]))

    _assign_mat(faces, mat_idx)
    return faces


def bm_add_revolved_profile(
    bm: bmesh.types.BM,
    profile_xr: list[tuple[float, float]],
    segments: int,
    mat_idx: int,
    center: Vector = Vector((0.0, 0.0, 0.0)),
    closed_profile: bool = True,
    segment_mat_indices: list[int] | None = None,
) -> list[bmesh.types.BMFace]:
    """Revolve a 2D (x_axial, radius) profile around the X axis."""
    rings: list[list[bmesh.types.BMVert]] = []
    for px, pr in profile_xr:
        ring = []
        for s in range(segments):
            ang = (2.0 * math.pi * s) / segments
            ring.append(
                bm.verts.new(center + Vector((px, math.cos(ang) * pr, math.sin(ang) * pr)))
            )
        rings.append(ring)

    faces = []
    p_count = len(profile_xr) if closed_profile else len(profile_xr) - 1
    for i in range(p_count):
        r0 = rings[i]
        r1 = rings[(i + 1) % len(rings)]
        seg_mat = segment_mat_indices[i] if segment_mat_indices is not None else mat_idx
        seg_faces = []
        for s in range(segments):
            sn = (s + 1) % segments
            f = bm.faces.new((r0[s], r1[s], r1[sn], r0[sn]))
            seg_faces.append(f)
            faces.append(f)
        _assign_mat(seg_faces, seg_mat)
    return faces


def bm_add_arch_flare(
    bm: bmesh.types.BM,
    side: float,
    by_center: float,
    bz_center: float,
    r_inner: float,
    r_outer: float,
    bx_inner: float,
    bx_outer: float,
    mat_idx: int,
    bolt_mat_idx: int,
    segs: int = 16,
    start_deg: float = 8.0,
    end_deg: float = 172.0,
) -> list[bmesh.types.BMFace]:
    """Create a multi-bevel sculpted fender flare with 10 recessed stainless pocket bolts."""
    rings = []
    for i in range(segs + 1):
        t = i / segs
        ang = math.radians(start_deg + (end_deg - start_deg) * t)
        ca, sa = math.cos(ang), math.sin(ang)
        # Taper flare slightly near bottom tips
        tip_taper = min(1.0, min(t, 1.0 - t) * 5.0)
        bx_out = bx_inner + (bx_outer - bx_inner) * (0.45 + 0.55 * tip_taper)
        bx_mid = bx_inner + (bx_out - bx_inner) * 0.72
        r_mid = r_inner + (r_outer - r_inner) * 0.62

        # 6-point sculpted flare cross-section
        pts = [
            (side * bx_inner, by_center + ca * r_inner, bz_center + sa * r_inner),
            (side * bx_mid, by_center + ca * (r_inner + 0.015), bz_center + sa * (r_inner + 0.015)),
            (side * bx_out, by_center + ca * (r_inner + 0.040), bz_center + sa * (r_inner + 0.040)),
            (side * bx_out, by_center + ca * r_mid, bz_center + sa * r_mid),
            (side * (bx_inner + 0.02), by_center + ca * r_outer, bz_center + sa * r_outer),
            (side * bx_inner, by_center + ca * r_outer, bz_center + sa * r_outer),
        ]
        rings.append([bm.verts.new(p) for p in pts])

    faces = []
    n_pts = len(rings[0])
    for i in range(segs):
        a = rings[i]
        b = rings[i + 1]
        for k in range(n_pts):
            kn = (k + 1) % n_pts
            quad = (a[k], a[kn], b[kn], b[k]) if side > 0 else (a[kn], a[k], b[k], b[kn])
            faces.append(bm.faces.new(quad))
    faces.append(bm.faces.new(rings[0] if side < 0 else tuple(reversed(rings[0]))))
    faces.append(bm.faces.new(tuple(reversed(rings[-1])) if side < 0 else rings[-1]))
    _assign_mat(faces, mat_idx)

    # 10 recessed stainless pocket bolts along the flare face
    r_bolt = r_inner + (r_outer - r_inner) * 0.76
    for b_idx in range(10):
        bt = (b_idx + 0.5) / 10.0
        bang = math.radians(start_deg + (end_deg - start_deg) * bt)
        by_b = by_center + math.cos(bang) * r_bolt
        bz_b = bz_center + math.sin(bang) * r_bolt
        bx_b = side * (bx_inner + (bx_outer - bx_inner) * 0.56)
        bm_add_cylinder(
            bm,
            0.011,
            0.010,
            0.022,
            6,
            (bx_b, by_b, bz_b),
            bolt_mat_idx,
            rot_euler=(0.0, math.pi / 2.0, 0.0),
        )
    return faces


def bm_apply_box_uvs(bm: bmesh.types.BM, scale: float = 1.0) -> None:
    """Assign clean distortion-free triplanar box UVs to every loop in the bmesh."""
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * scale, co.y * scale
            elif ax >= ay and ax >= az:
                u, v = co.y * scale, co.z * scale
            else:
                u, v = co.x * scale, co.z * scale
            loop[uv_layer].uv = (u, v)


def _merge_subsurf_object_into_bm(
    target_bm: bmesh.types.BM,
    sub_bm: bmesh.types.BM,
    materials: list[bpy.types.Material],
    subsurf_levels: int = 1,
) -> None:
    """Apply Catmull-Clark Subdivision Surface to a bmesh part and merge into target_bm."""
    bmesh.ops.recalc_face_normals(sub_bm, faces=list(sub_bm.faces))
    tmp_mesh = bpy.data.meshes.new("_tmp_subsurf")
    sub_bm.to_mesh(tmp_mesh)
    sub_bm.free()
    for m in materials:
        tmp_mesh.materials.append(m)

    tmp_obj = bpy.data.objects.new("_tmp_subsurf_obj", tmp_mesh)
    bpy.context.scene.collection.objects.link(tmp_obj)
    if subsurf_levels > 0:
        mod = tmp_obj.modifiers.new("Subsurf", "SUBSURF")
        mod.levels = subsurf_levels
        mod.render_levels = subsurf_levels
        mod.boundary_smooth = "PRESERVE_CORNERS"

    depsgraph = bpy.context.evaluated_depsgraph_get()
    eval_obj = tmp_obj.evaluated_get(depsgraph)
    eval_mesh = eval_obj.to_mesh()
    target_bm.from_mesh(eval_mesh)
    eval_obj.to_mesh_clear()

    bpy.data.objects.remove(tmp_obj, do_unlink=True)
    bpy.data.meshes.remove(tmp_mesh)


def finalize_bmesh_to_object(
    bm: bmesh.types.BM,
    name: str,
    materials: list[bpy.types.Material],
    location: Vector = Vector((0.0, 0.0, 0.0)),
    sharp_angle_deg: float = 48.0,
    uv_scale: float = 1.0,
) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm_apply_box_uvs(bm, scale=uv_scale)

    # Split sharp edges so smooth shading stays silky on curves and crisp on machined edges
    thresh = math.radians(sharp_angle_deg)
    sharp_edges = [
        e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > thresh
    ]
    if sharp_edges:
        bmesh.ops.split_edges(bm, edges=sharp_edges)

    bmesh.ops.triangulate(bm, faces=list(bm.faces), quad_method="BEAUTY", ngon_method="BEAUTY")

    # Prune unused materials per object and remap face material_index to compacted slots
    used_indices = sorted({f.material_index for f in bm.faces if f.is_valid})
    remap = {old_idx: new_idx for new_idx, old_idx in enumerate(used_indices)}
    for f in bm.faces:
        if f.is_valid:
            f.material_index = remap[f.material_index]
    compacted_materials = [materials[i] for i in used_indices]

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    for mat in compacted_materials:
        mesh.materials.append(mat)

    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    bpy.context.scene.collection.objects.link(obj)
    return obj


# ---------------------------------------------------------------------------
# 1. Sculpted Exterior Body Shell, Cabin Greenhouse, Roof & Trim
# ---------------------------------------------------------------------------

def _body_width_scale(by: float) -> float:
    if by > 1.75:
        t = (by - 1.75) / 0.41
        return 1.0 - 0.065 * (t * t)
    if by < -1.85:
        t = (-1.85 - by) / 0.27
        return 1.0 - 0.040 * (t * t)
    return 1.0


def _body_top_z(by: float) -> float:
    if by >= 0.84:
        t = (by - 0.84) / (2.16 - 0.84)
        return 0.91 - 0.065 * (t ** 1.15)
    return 0.91


def _build_sculpted_hull_subsurf(
    target_bm: bmesh.types.BM,
    materials: list[bpy.types.Material],
    mat_idx: dict[str, int],
) -> None:
    """Build watertight sculpted Land Cruiser lower hull with real recessed wheel arch cutouts."""
    bm = bmesh.new()
    crease_layer = bm.edges.layers.float.new("crease_edge")

    # Compute exact Y stations across front valence, front arch, doors, rear arch, rear quarter
    dz_sill = 0.23 - ARCH_CENTER_BZ
    dy_arch = math.sqrt(max(0.0, ARCH_RADIUS * ARCH_RADIUS - dz_sill * dz_sill))
    ang_start = math.degrees(math.acos(dy_arch / ARCH_RADIUS))
    ang_end = 180.0 - ang_start

    arch_samples = 10
    front_arch_pts = []
    for i in range(arch_samples + 1):
        a = math.radians(ang_start + (ang_end - ang_start) * (i / arch_samples))
        front_arch_pts.append((AXLE_FRONT_BY + math.cos(a) * ARCH_RADIUS, ARCH_CENTER_BZ + math.sin(a) * ARCH_RADIUS, True))

    rear_arch_pts = []
    for i in range(arch_samples + 1):
        a = math.radians(ang_start + (ang_end - ang_start) * (i / arch_samples))
        rear_arch_pts.append((AXLE_REAR_BY + math.cos(a) * ARCH_RADIUS, ARCH_CENTER_BZ + math.sin(a) * ARCH_RADIUS, True))

    stations: list[tuple[float, float, bool]] = (
        [(2.16, 0.26, False), (2.06, 0.24, False)]
        + front_arch_pts
        + [(0.74, 0.23, False), (0.30, 0.23, False), (-0.18, 0.23, False), (-0.68, 0.23, False)]
        + rear_arch_pts
        + [(-2.02, 0.24, False), (-2.12, 0.26, False)]
    )

    # Side profile columns: each station gets 4 side rows (bottom -> mid -> shoulder -> top_edge)
    # plus 3 crown vertices across the top deck (left_inner, center, right_inner)
    # and inner tub vertices for recessed wheel wells!
    left_cols: list[list[bmesh.types.BMVert]] = []
    right_cols: list[list[bmesh.types.BMVert]] = []
    top_crown_cols: list[list[bmesh.types.BMVert]] = []
    floor_left: list[bmesh.types.BMVert] = []
    floor_right: list[bmesh.types.BMVert] = []

    for by, bz_bot, is_arch in stations:
        ws = _body_width_scale(by)
        bz_top = _body_top_z(by)
        bz_shoulder = bz_top - 0.055
        bz_mid = max(bz_bot + 0.085, 0.58 if not is_arch else bz_bot + 0.095)
        bz_mid = min(bz_mid, bz_shoulder - 0.055)

        x_bot = 0.82 * ws
        x_mid = 0.905 * ws
        x_sh = 0.885 * ws
        x_top = 0.815 * ws

        l_col = [
            bm.verts.new((-x_bot, by, bz_bot)),
            bm.verts.new((-x_mid, by, bz_mid)),
            bm.verts.new((-x_sh, by, bz_shoulder)),
            bm.verts.new((-x_top, by, bz_top)),
        ]
        r_col = [
            bm.verts.new((x_bot, by, bz_bot)),
            bm.verts.new((x_mid, by, bz_mid)),
            bm.verts.new((x_sh, by, bz_shoulder)),
            bm.verts.new((x_top, by, bz_top)),
        ]
        left_cols.append(l_col)
        right_cols.append(r_col)

        # Crowned top surface (hood crown + cabin sill floor)
        crown_lift = 0.032 if by >= 0.84 else 0.01
        top_crown_cols.append([
            bm.verts.new((-0.44 * ws, by, bz_top + crown_lift * 0.72)),
            bm.verts.new((0.0, by, bz_top + crown_lift)),
            bm.verts.new((0.44 * ws, by, bz_top + crown_lift * 0.72)),
        ])

        # Inner wheel-well / chassis floor edge at |x| = 0.54
        tub_z = bz_bot if not is_arch else min(0.64, bz_bot + 0.01)
        floor_left.append(bm.verts.new((-0.54 * ws, by, tub_z)))
        floor_right.append(bm.verts.new((0.54 * ws, by, tub_z)))

    paint_faces = []
    trim_faces = []
    n_st = len(stations)

    for i in range(n_st - 1):
        # Left & Right side sheet metal (3 quad rows per side)
        for row in range(3):
            f_l = bm.faces.new((left_cols[i][row], left_cols[i + 1][row], left_cols[i + 1][row + 1], left_cols[i][row + 1]))
            f_r = bm.faces.new((right_cols[i][row], right_cols[i][row + 1], right_cols[i + 1][row + 1], right_cols[i + 1][row]))
            paint_faces.extend((f_l, f_r))

        # Top deck across hood / cabin floor
        tc0, tc1 = top_crown_cols[i], top_crown_cols[i + 1]
        paint_faces.append(bm.faces.new((left_cols[i][3], left_cols[i + 1][3], tc1[0], tc0[0])))
        paint_faces.append(bm.faces.new((tc0[0], tc1[0], tc1[1], tc0[1])))
        paint_faces.append(bm.faces.new((tc0[1], tc1[1], tc1[2], tc0[2])))
        paint_faces.append(bm.faces.new((tc0[2], tc1[2], right_cols[i + 1][3], right_cols[i][3])))

        # Recessed wheel well arch lip & inner floor pan
        trim_faces.append(bm.faces.new((floor_left[i], floor_left[i + 1], left_cols[i + 1][0], left_cols[i][0])))
        trim_faces.append(bm.faces.new((right_cols[i][0], right_cols[i + 1][0], floor_right[i + 1], floor_right[i])))
        trim_faces.append(bm.faces.new((floor_right[i], floor_right[i + 1], floor_left[i + 1], floor_left[i])))

    # Close Front Fascia (i = 0) & Rear Tailgate (i = n_st - 1) cleanly as quads
    def _cap_end(idx: int, is_front: bool) -> None:
        ws = _body_width_scale(stations[idx][0])
        by_end = stations[idx][0] + (0.035 if is_front else -0.025)
        lc = left_cols[idx]
        rc = right_cols[idx]
        tc = top_crown_cols[idx]
        fl = floor_left[idx]
        fr = floor_right[idx]

        # Intermediate vertical columns across X (-0.44, 0.0, +0.44)
        mid_cols = []
        for frac, x_frac in ((0.75, -0.44), (1.0, 0.0), (0.75, 0.44)):
            bx_c = x_frac * ws
            by_c = stations[idx][0] + (0.035 if is_front else -0.025) * frac
            z0 = lc[0].co.z
            z3 = tc[0].co.z if x_frac < 0 else (tc[1].co.z if x_frac == 0 else tc[2].co.z)
            z1 = lc[1].co.z
            z2 = lc[2].co.z
            mid_cols.append([
                bm.verts.new((bx_c, by_c, z0)),
                bm.verts.new((bx_c, by_c, z1)),
                bm.verts.new((bx_c, by_c, z2)),
                bm.verts.new((bx_c, by_c, z3)),
            ])
        end_grid = [lc] + mid_cols + [rc]
        for c in range(len(end_grid) - 1):
            for r in range(3):
                v0, v1, v2, v3 = end_grid[c][r], end_grid[c + 1][r], end_grid[c + 1][r + 1], end_grid[c][r + 1]
                f = bm.faces.new((v0, v1, v2, v3) if is_front else (v1, v0, v3, v2))
                paint_faces.append(f)
        # Cap bottom strip between floor and lower fascia edge
        bot_verts = [fl, mid_cols[0][0], mid_cols[1][0], mid_cols[2][0], fr]
        for c in range(len(bot_verts) - 1):
            if c == 0:
                tri = (fl, lc[0], mid_cols[0][0]) if is_front else (lc[0], fl, mid_cols[0][0])
                trim_faces.append(bm.faces.new(tri))
            elif c == 3:
                tri = (mid_cols[2][0], rc[0], fr) if is_front else (rc[0], mid_cols[2][0], fr)
                trim_faces.append(bm.faces.new(tri))
        # Center bottom quad
        q = (fl, mid_cols[0][0], mid_cols[1][0], mid_cols[2][0])
        trim_faces.append(bm.faces.new(q if is_front else tuple(reversed(q))))
        q2 = (fl, mid_cols[2][0], fr)
        trim_faces.append(bm.faces.new(q2 if is_front else tuple(reversed(q2))))

    _cap_end(0, is_front=True)
    _cap_end(n_st - 1, is_front=False)

    _assign_mat(paint_faces, mat_idx["paint"])
    _assign_mat(trim_faces, mat_idx["trim"])

    # Mark edge creases on sharp character lines, wheel arch lips, and sill edges
    for e in bm.edges:
        if len(e.link_faces) == 2:
            m0, m1 = e.link_faces[0].material_index, e.link_faces[1].material_index
            if m0 != m1:
                e[crease_layer] = 0.90
            elif e.calc_face_angle(0.0) > math.radians(38.0):
                e[crease_layer] = 0.72

    _merge_subsurf_object_into_bm(target_bm, bm, materials, subsurf_levels=1)


def _build_cabin_and_roof(
    target_bm: bmesh.types.BM,
    materials: list[bpy.types.Material],
    mat_idx: dict[str, int],
) -> None:
    """Build sculpted Land Cruiser cabin pillars, recessed tinted glass, rain gutters, and white expedition roof."""
    # 1. Recessed matte dark-tinted glass core (NO cabin interior)
    bm = bmesh.new()
    # Tapered greenhouse glass shell (sits slightly recessed inside A/B/C/D pillar frames)
    glass_bot = [
        bm.verts.new((-0.79, 0.80, 0.89)),
        bm.verts.new((0.0, 0.84, 0.89)),
        bm.verts.new((0.79, 0.80, 0.89)),
        bm.verts.new((0.79, -2.01, 0.89)),
        bm.verts.new((0.0, -2.03, 0.89)),
        bm.verts.new((-0.79, -2.01, 0.89)),
    ]
    glass_top = [
        bm.verts.new((-0.71, 0.44, 1.54)),
        bm.verts.new((0.0, 0.47, 1.55)),
        bm.verts.new((0.71, 0.44, 1.54)),
        bm.verts.new((0.71, -1.80, 1.54)),
        bm.verts.new((0.0, -1.82, 1.55)),
        bm.verts.new((-0.71, -1.80, 1.54)),
    ]
    g_faces = []
    n_g = len(glass_bot)
    for k in range(n_g):
        kn = (k + 1) % n_g
        g_faces.append(bm.faces.new((glass_bot[k], glass_bot[kn], glass_top[kn], glass_top[k])))
    g_faces.append(bm.faces.new(glass_top))
    g_faces.append(bm.faces.new(list(reversed(glass_bot))))
    _assign_mat(g_faces, mat_idx["glass"])

    # Black rubber window gasket trim framing windshield, side windows, and rear cargo glass
    # Beltline rubber window sill moldings
    for side in (-1.0, 1.0):
        bm_add_box(bm, (0.045, 2.78, 0.032), (side * 0.815, -0.60, 0.905), mat_idx["trim"], bevel_width=0.008)
        # Upper window frame seal
        bm_add_box(bm, (0.045, 2.26, 0.032), (side * 0.745, -0.68, 1.53), mat_idx["trim"], bevel_width=0.008)
    # Windshield lower cowl seal & upper header seal
    bm_add_box(bm, (1.58, 0.05, 0.035), (0.0, 0.82, 0.905), mat_idx["trim"], bevel_width=0.008)
    bm_add_box(bm, (1.44, 0.05, 0.035), (0.0, 0.46, 1.53), mat_idx["trim"], bevel_width=0.008)
    # Rear hatch window seal
    bm_add_box(bm, (1.54, 0.05, 0.035), (0.0, -2.02, 0.905), mat_idx["trim"], bevel_width=0.008)

    # Sculpted Painted A / B / C / D Pillars & Roof Header Frame (Mat_Body_Paint)
    for side in (-1.0, 1.0):
        # A-pillar (sloped windshield pillar with contoured cross-section)
        bm_add_swept_tube(
            bm,
            [Vector((side * 0.81, 0.82, 0.89)), Vector((side * 0.735, 0.45, 1.54))],
            radius=0.048,
            ring_segs=10,
            mat_idx=mat_idx["paint"],
        )
        # B-pillar (front/rear door divider)
        bm_add_box(
            bm,
            (0.068, 0.105, 0.68),
            (side * 0.785, -0.22, 1.215),
            mat_idx["paint"],
            rot_euler=(0.0, side * 0.115, 0.0),
            bevel_width=0.012,
        )
        # B-pillar black window channel trim
        bm_add_box(
            bm,
            (0.04, 0.12, 0.64),
            (side * 0.775, -0.22, 1.215),
            mat_idx["trim"],
            rot_euler=(0.0, side * 0.115, 0.0),
            bevel_width=0.006,
        )
        # C-pillar (rear door / cargo window divider)
        bm_add_box(
            bm,
            (0.068, 0.125, 0.68),
            (side * 0.785, -1.12, 1.215),
            mat_idx["paint"],
            rot_euler=(0.0, side * 0.115, 0.0),
            bevel_width=0.012,
        )
        # D-pillar (wide sculpted rear corner pillar)
        bm_add_box(
            bm,
            (0.085, 0.19, 0.69),
            (side * 0.775, -1.91, 1.215),
            mat_idx["paint"],
            rot_euler=(0.31, side * 0.11, 0.0),
            bevel_width=0.016,
        )
        # Roof side cantrail header
        bm_add_box(bm, (0.08, 2.30, 0.065), (side * 0.745, -0.68, 1.545), mat_idx["paint"], bevel_width=0.015)

    # Rear barn-door vertical window divider & rear header
    bm_add_box(bm, (0.08, 0.075, 0.68), (0.0, -1.92, 1.215), mat_idx["paint"], rot_euler=(0.31, 0.0, 0.0), bevel_width=0.01)
    bm_add_box(bm, (1.50, 0.08, 0.065), (0.0, 0.45, 1.545), mat_idx["paint"], bevel_width=0.015)
    bm_add_box(bm, (1.48, 0.08, 0.065), (0.0, -1.81, 1.545), mat_idx["paint"], bevel_width=0.015)

    # Roof rain gutters (classic 70-series steel drip rails wrapping perimeter)
    gutter_pts = [
        Vector((-0.77, 0.47, 1.555)),
        Vector((0.0, 0.50, 1.565)),
        Vector((0.77, 0.47, 1.555)),
        Vector((0.78, -0.68, 1.555)),
        Vector((0.77, -1.83, 1.555)),
        Vector((0.0, -1.85, 1.565)),
        Vector((-0.77, -1.83, 1.555)),
        Vector((-0.78, -0.68, 1.555)),
    ]
    bm_add_swept_tube(bm, gutter_pts, radius=0.018, ring_segs=8, mat_idx=mat_idx["trim"], closed=True)

    # Transfer cabin frame & glass into target_bm
    tmp_m = bpy.data.meshes.new("_tmp_cabin")
    bm.to_mesh(tmp_m)
    bm.free()
    target_bm.from_mesh(tmp_m)
    bpy.data.meshes.remove(tmp_m)

    # 2. Contrast Off-White Expedition Roof Cap (Mat_Roof_White) via Subdivision Surface
    roof_bm = bmesh.new()
    crease = roof_bm.edges.layers.float.new("crease_edge")
    # Build sculpted fiberglass roof shell with crowned center & rolled perimeter lip
    r_y_vals = [0.49, 0.30, -0.20, -0.68, -1.16, -1.64, -1.85]
    r_rings = []
    for by in r_y_vals:
        is_tip = abs(by - 0.49) < 0.01 or abs(by + 1.85) < 0.01
        hw = 0.72 if is_tip else 0.775
        z_base = 1.565
        z_peak = 1.645 if not is_tip else 1.615
        pts = [
            (-hw, by, z_base),
            (-hw * 1.03, by, z_base + 0.04),
            (-hw * 0.72, by, z_peak - 0.008),
            (0.0, by, z_peak),
            (hw * 0.72, by, z_peak - 0.008),
            (hw * 1.03, by, z_base + 0.04),
            (hw, by, z_base),
        ]
        r_rings.append([roof_bm.verts.new(p) for p in pts])

    r_faces = []
    for i in range(len(r_rings) - 1):
        a, b = r_rings[i], r_rings[i + 1]
        for k in range(len(a) - 1):
            r_faces.append(roof_bm.faces.new((a[k], a[k + 1], b[k + 1], b[k])))
        # Close bottom underside
        r_faces.append(roof_bm.faces.new((a[-1], a[0], b[0], b[-1])))
    # Front and rear end caps
    for k in range(len(r_rings[0]) - 1):
        if k < len(r_rings[0]) - 2:
            pass
    r_faces.append(roof_bm.faces.new(list(reversed(r_rings[0]))))
    r_faces.append(roof_bm.faces.new(r_rings[-1]))

    # Add 3 longitudinal stiffening ribs on roof top
    for rx in (-0.34, 0.0, 0.34):
        bm_add_box(roof_bm, (0.042, 1.96, 0.018), (rx, -0.68, 1.645), mat_idx["roof"], bevel_width=0.006)

    _assign_mat(r_faces, mat_idx["roof"])
    for e in roof_bm.edges:
        if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(55.0):
            e[crease] = 0.75

    _merge_subsurf_object_into_bm(target_bm, roof_bm, materials, subsurf_levels=1)


def _build_body_surface_details(bm: bmesh.types.BM, mat_idx: dict[str, int]) -> None:
    """Hood power bulge + louver vents, wipers, door seams, hinges, handles, fender flares, mirrors."""
    # Hood power bulge (sculpted beveled crest)
    bm_add_box(bm, (0.98, 1.08, 0.068), (0.0, 1.44, 0.90), mat_idx["paint"], rot_euler=(-0.045, 0.0, 0.0), bevel_width=0.028, bevel_segments=3)
    # Twin hood vent louvers (6 angled slats per side in dark trim)
    for side in (-1.0, 1.0):
        bm_add_box(bm, (0.28, 0.38, 0.022), (side * 0.28, 1.32, 0.935), mat_idx["trim"], rot_euler=(-0.045, 0.0, 0.0), bevel_width=0.005)
        for v in range(6):
            vy = 1.18 + v * 0.056
            bm_add_box(
                bm,
                (0.24, 0.022, 0.018),
                (side * 0.28, vy, 0.946),
                mat_idx["steel"],
                rot_euler=(-0.38, 0.0, 0.0),
                bevel_width=0.003,
            )

    # Cowl grille & twin windshield wipers
    bm_add_box(bm, (1.28, 0.11, 0.026), (0.0, 0.87, 0.915), mat_idx["trim"], bevel_width=0.006)
    for wx in (-0.34, 0.28):
        bm_add_swept_tube(
            bm,
            [
                Vector((wx, 0.86, 0.93)),
                Vector((wx + 0.14, 0.78, 0.99)),
                Vector((wx + 0.36, 0.72, 1.04)),
            ],
            radius=0.011,
            ring_segs=6,
            mat_idx=mat_idx["trim"],
        )

    # Door panel seam grooves (conforming to curved side tumblehome)
    for side in (-1.0, 1.0):
        for seam_y in (0.80, -0.18, -1.08):
            bm_add_swept_tube(
                bm,
                [
                    Vector((side * 0.835, seam_y, 0.25)),
                    Vector((side * 0.905, seam_y, 0.58)),
                    Vector((side * 0.885, seam_y, 0.86)),
                ],
                radius=0.008,
                ring_segs=5,
                mat_idx=mat_idx["trim"],
            )
        # Horizontal lower rub-strip molding along doors
        bm_add_box(bm, (0.028, 1.88, 0.048), (side * 0.905, -0.14, 0.54), mat_idx["trim"], bevel_width=0.008)
        # Front fender vent badge plate
        bm_add_box(bm, (0.022, 0.16, 0.055), (side * 0.895, 0.96, 0.74), mat_idx["trim"], bevel_width=0.006)

        # Exposed 70-series external door hinges (2 per door)
        for hy, hz in ((0.78, 0.74), (0.78, 0.44), (-0.20, 0.74), (-0.20, 0.44)):
            hx = 0.895 if hz > 0.6 else 0.882
            bm_add_box(bm, (0.032, 0.068, 0.036), (side * hx, hy, hz), mat_idx["paint"], bevel_width=0.007)
            bm_add_cylinder(bm, 0.010, 0.010, 0.048, 8, (side * (hx + 0.014), hy, hz), mat_idx["chrome"])

        # Flush chrome door handles with recessed black pull pockets (front & rear doors)
        for hy in (-0.06, -0.96):
            bm_add_box(bm, (0.022, 0.16, 0.062), (side * 0.895, hy, 0.77), mat_idx["trim"], bevel_width=0.006)
            bm_add_box(bm, (0.032, 0.13, 0.028), (side * 0.908, hy, 0.77), mat_idx["chrome"], bevel_width=0.007)

        # Side amber turn repeater indicator on front fender
        bm_add_box(bm, (0.024, 0.075, 0.032), (side * 0.896, 1.12, 0.74), mat_idx["amber"], bevel_width=0.005)

        # Dual-arm expedition side mirrors
        bm_add_swept_tube(
            bm,
            [Vector((side * 0.82, 0.76, 0.96)), Vector((side * 1.04, 0.76, 0.98))],
            radius=0.016,
            ring_segs=8,
            mat_idx=mat_idx["trim"],
        )
        bm_add_swept_tube(
            bm,
            [Vector((side * 0.78, 0.68, 1.18)), Vector((side * 1.04, 0.76, 1.14))],
            radius=0.014,
            ring_segs=8,
            mat_idx=mat_idx["trim"],
        )
        bm_add_box(bm, (0.095, 0.12, 0.21), (side * 1.06, 0.76, 1.06), mat_idx["trim"], bevel_width=0.022, bevel_segments=3)
        bm_add_box(bm, (0.014, 0.095, 0.18), (side * 1.055, 0.70, 1.06), mat_idx["glass"], bevel_width=0.004)

    # Rear barn-door vertical split seam, hinges, rear handle & fuel filler cap
    bm_add_box(bm, (0.016, 0.022, 0.60), (0.0, -2.14, 0.58), mat_idx["trim"])
    bm_add_box(bm, (0.14, 0.035, 0.04), (-0.14, -2.145, 0.72), mat_idx["chrome"], bevel_width=0.008)
    # Recessed fuel filler door on left rear quarter
    bm_add_box(bm, (0.02, 0.16, 0.15), (-0.892, -1.86, 0.74), mat_idx["trim"], bevel_width=0.006)
    bm_add_box(bm, (0.016, 0.135, 0.125), (-0.896, -1.86, 0.74), mat_idx["paint"], bevel_width=0.005)

    # 4 Flared Riveted Fender Arches + Rear Mudflaps
    for side in (-1.0, 1.0):
        for ay in (AXLE_FRONT_BY, AXLE_REAR_BY):
            bm_add_arch_flare(
                bm,
                side=side,
                by_center=ay,
                bz_center=ARCH_CENTER_BZ,
                r_inner=ARCH_RADIUS - 0.005,
                r_outer=ARCH_RADIUS + 0.095,
                bx_inner=0.80,
                bx_outer=1.12,
                mat_idx=mat_idx["trim"],
                bolt_mat_idx=mat_idx["chrome"],
                segs=14,
                start_deg=12.0,
                end_deg=168.0,
            )
        # Rear flexible mudflaps behind rear wheels
        bm_add_box(
            bm,
            (0.28, 0.026, 0.28),
            (side * 0.96, -1.96, 0.10),
            mat_idx["trim"],
            rot_euler=(0.12, 0.0, 0.0),
            bevel_width=0.006,
        )


# ---------------------------------------------------------------------------
# 2. Front Fascia, Grille, Projector Headlights, Rear LED Taillights
# ---------------------------------------------------------------------------

def _build_grille_and_lights(bm: bmesh.types.BM, mat_idx: dict[str, int]) -> None:
    """Build honeycomb front grille with chrome badge bar, projector headlights, amber signals, and rear LEDs."""
    # Front grille frame & dark radiator backing
    bm_add_box(bm, (1.56, 0.06, 0.34), (0.0, 2.185, 0.67), mat_idx["trim"], bevel_width=0.014)
    bm_add_box(bm, (0.96, 0.04, 0.28), (0.0, 2.175, 0.67), mat_idx["trim"])

    # Outer chrome grille surround frame (top, bottom, left, right rails)
    bm_add_box(bm, (1.02, 0.055, 0.028), (0.0, 2.212, 0.82), mat_idx["chrome"], bevel_width=0.006)
    bm_add_box(bm, (1.02, 0.055, 0.028), (0.0, 2.212, 0.52), mat_idx["chrome"], bevel_width=0.006)
    for sx in (-0.495, 0.495):
        bm_add_box(bm, (0.032, 0.055, 0.32), (sx, 2.212, 0.67), mat_idx["chrome"], bevel_width=0.006)

    # Honeycomb mesh lattice inside grille opening (diamond/hex crossed ribs)
    for i in range(-9, 10):
        cx = i * 0.048
        if abs(cx) > 0.44:
            continue
        bm_add_box(bm, (0.012, 0.028, 0.28), (cx, 2.205, 0.67), mat_idx["steel"], rot_euler=(0.0, 0.62, 0.0))
        bm_add_box(bm, (0.012, 0.028, 0.28), (cx, 2.205, 0.67), mat_idx["steel"], rot_euler=(0.0, -0.62, 0.0))

    # Horizontal chrome badge bar + raised central emblem plaque
    bm_add_box(bm, (0.98, 0.042, 0.038), (0.0, 2.222, 0.675), mat_idx["chrome"], bevel_width=0.008)
    bm_add_box(bm, (0.28, 0.046, 0.068), (0.0, 2.228, 0.675), mat_idx["steel"], bevel_width=0.010)
    bm_add_box(bm, (0.24, 0.050, 0.036), (0.0, 2.232, 0.675), mat_idx["chrome"], bevel_width=0.006)

    # Recessed Multi-Part Round Projector Headlights + Amber Corner Turn Signals
    for side in (-1.0, 1.0):
        hx = side * 0.62
        hy = 2.185
        hz = 0.68
        # Outer dark bucket bezel + chrome beauty ring
        bm_add_cylinder(bm, 0.142, 0.142, 0.055, 20, (hx, hy + 0.01, hz), mat_idx["trim"], rot_euler=(math.pi / 2.0, 0.0, 0.0), bevel_caps=0.008)
        bm_add_torus_arc(bm, (hx, hy + 0.036, hz), 0.125, 0.016, 20, 6, mat_idx["chrome"], rot_euler=(math.pi / 2.0, 0.0, 0.0))
        # Inner parabolic chrome reflector dish
        bm_add_cylinder(bm, 0.116, 0.072, 0.05, 16, (hx, hy + 0.018, hz), mat_idx["chrome"], rot_euler=(math.pi / 2.0, 0.0, 0.0))
        # Glowing projector lens core + halo ring
        bm_add_sphere(bm, 0.058, (hx, hy + 0.028, hz), mat_idx["headlight"], u_segments=12, v_segments=8, scale_xyz=(1.0, 0.55, 1.0))
        bm_add_torus_arc(bm, (hx, hy + 0.032, hz), 0.095, 0.010, 18, 6, mat_idx["headlight"], rot_euler=(math.pi / 2.0, 0.0, 0.0))

        # Amber corner turn signal + marker lamp beside headlights
        bm_add_box(bm, (0.095, 0.07, 0.16), (side * 0.78, 2.145, 0.68), mat_idx["trim"], bevel_width=0.008)
        bm_add_box(bm, (0.075, 0.078, 0.135), (side * 0.78, 2.150, 0.68), mat_idx["amber"], bevel_width=0.006)

    # Detailed Rectangular Rear LED Taillights (brake/tail red + amber signal + white reverse)
    for side in (-1.0, 1.0):
        tx = side * 0.72
        ty = -2.138
        tz = 0.66
        # Housing frame
        bm_add_box(bm, (0.28, 0.065, 0.26), (tx, ty, tz), mat_idx["trim"], bevel_width=0.012)
        # Main emissive red brake/tail LED panel (upper + outer chamber)
        bm_add_box(bm, (0.24, 0.072, 0.14), (tx, ty - 0.006, tz + 0.045), mat_idx["taillight"], bevel_width=0.006)
        # Lower amber turn indicator + white reverse bar
        bm_add_box(bm, (0.125, 0.072, 0.075), (tx + side * 0.055, ty - 0.006, tz - 0.065), mat_idx["amber"], bevel_width=0.005)
        bm_add_box(bm, (0.105, 0.072, 0.075), (tx - side * 0.065, ty - 0.006, tz - 0.065), mat_idx["headlight"], bevel_width=0.005)
        # Horizontal LED divider ribs
        bm_add_box(bm, (0.25, 0.076, 0.014), (tx, ty - 0.008, tz - 0.022), mat_idx["trim"])

    # Rear license plate pocket + chrome light bar
    bm_add_box(bm, (0.38, 0.035, 0.19), (-0.28, -2.135, 0.64), mat_idx["trim"], bevel_width=0.008)
    bm_add_box(bm, (0.33, 0.032, 0.15), (-0.28, -2.142, 0.64), mat_idx["roof"], bevel_width=0.004)


# ---------------------------------------------------------------------------
# 3. ARB Bullbar, Winch, Skid Plate, Rock Sliders, Rear Bumper & Spare Carrier
# ---------------------------------------------------------------------------

def _build_armor_and_recovery(bm: bmesh.types.BM, mat_idx: dict[str, int]) -> None:
    """Build ARB-style bullbar, winch & hook, skid plate, rock sliders, rear bumper & swing-out spare."""
    # --- ARB-Style Front Steel Bullbar ---
    # Central winch cradle bumper
    bm_add_box(bm, (1.10, 0.28, 0.24), (0.0, 2.28, 0.37), mat_idx["steel"], bevel_width=0.022, bevel_segments=3)
    # Angled side bullbar wings wrapping toward front wheel arches
    for side in (-1.0, 1.0):
        bm_add_box(
            bm,
            (0.48, 0.24, 0.22),
            (side * 0.72, 2.20, 0.37),
            mat_idx["steel"],
            rot_euler=(0.0, 0.0, -side * 0.26),
            bevel_width=0.02,
        )
        # Recessed bumper fog lights
        bm_add_cylinder(bm, 0.052, 0.052, 0.04, 14, (side * 0.70, 2.30, 0.38), mat_idx["headlight"], rot_euler=(math.pi / 2.0, 0.0, 0.0))
        # Upright bullbar push pillars + rubber bump overriders
        bm_add_box(bm, (0.075, 0.10, 0.42), (side * 0.44, 2.34, 0.66), mat_idx["steel"], bevel_width=0.012)
        bm_add_box(bm, (0.06, 0.04, 0.30), (side * 0.44, 2.39, 0.62), mat_idx["trim"], bevel_width=0.008)
        # Twin red forged D-ring recovery shackles hanging from clevis mounts
        bm_add_box(bm, (0.055, 0.08, 0.085), (side * 0.36, 2.42, 0.33), mat_idx["steel"], bevel_width=0.008)
        bm_add_torus_arc(
            bm,
            (side * 0.36, 2.45, 0.28),
            0.042,
            0.013,
            16,
            8,
            mat_idx["spring_red"],
            start_deg=-35.0,
            end_deg=215.0,
            rot_euler=(0.0, math.pi / 2.0, math.pi),
            cap_ends=True,
        )

    # Triple-hoop tubular brush guard (center A-hoop + outer headlight protection loops)
    bm_add_swept_tube(
        bm,
        [
            Vector((-0.44, 2.36, 0.48)),
            Vector((-0.43, 2.38, 0.84)),
            Vector((-0.36, 2.38, 0.90)),
            Vector((0.36, 2.38, 0.90)),
            Vector((0.43, 2.38, 0.84)),
            Vector((0.44, 2.36, 0.48)),
        ],
        radius=0.032,
        ring_segs=12,
        mat_idx=mat_idx["steel"],
    )
    # Outer wing brush hoops
    for side in (-1.0, 1.0):
        bm_add_swept_tube(
            bm,
            [
                Vector((side * 0.44, 2.36, 0.82)),
                Vector((side * 0.84, 2.28, 0.80)),
                Vector((side * 0.90, 2.18, 0.62)),
                Vector((side * 0.90, 2.14, 0.44)),
            ],
            radius=0.026,
            ring_segs=10,
            mat_idx=mat_idx["steel"],
        )
    # Center cross-bar for auxiliary light tabs
    bm_add_cylinder(bm, 0.024, 0.024, 0.88, 10, (0.0, 2.38, 0.68), mat_idx["steel"], rot_euler=(0.0, math.pi / 2.0, 0.0))

    # Winch Assembly: Motor housing, spooled winch rope (16 coils), CNC hawse fairlead & forged hook
    bm_add_cylinder(bm, 0.088, 0.088, 0.14, 14, (-0.23, 2.30, 0.48), mat_idx["steel"], rot_euler=(0.0, math.pi / 2.0, 0.0))
    bm_add_cylinder(bm, 0.082, 0.082, 0.12, 14, (0.23, 2.30, 0.48), mat_idx["steel"], rot_euler=(0.0, math.pi / 2.0, 0.0))
    # Spooled winch rope coils
    for w_i in range(14):
        wx = -0.145 + w_i * 0.022
        bm_add_torus_arc(bm, (wx, 2.30, 0.48), 0.064, 0.011, 16, 6, mat_idx["trim"], rot_euler=(0.0, math.pi / 2.0, 0.0))
    # CNC Aluminum Hawse Fairlead
    bm_add_box(bm, (0.30, 0.045, 0.095), (0.0, 2.435, 0.40), mat_idx["alloy"], bevel_width=0.010)
    bm_add_box(bm, (0.20, 0.052, 0.036), (0.0, 2.438, 0.40), mat_idx["trim"], bevel_width=0.004)
    # Forged Red Winch Hook seated against fairlead
    bm_add_torus_arc(
        bm,
        (0.0, 2.48, 0.38),
        0.036,
        0.012,
        14,
        8,
        mat_idx["spring_red"],
        start_deg=-40.0,
        end_deg=230.0,
        rot_euler=(math.pi / 2.0, 0.0, 0.0),
        cap_ends=True,
    )

    # Ribbed Aluminum Front Skid Plate
    skid_rot = (-0.34, 0.0, 0.0)
    bm_add_box(bm, (1.16, 0.72, 0.045), (0.0, 1.94, 0.14), mat_idx["alloy"], rot_euler=skid_rot, bevel_width=0.012)
    for rx in (-0.42, -0.21, 0.0, 0.21, 0.42):
        bm_add_box(bm, (0.038, 0.64, 0.022), (rx, 1.93, 0.118), mat_idx["alloy"], rot_euler=skid_rot, bevel_width=0.005)

    # Tubular Rock Sliders (dual rail + kicked-out step + 3 frame outriggers per side)
    for side in (-1.0, 1.0):
        # Inner main slider rail
        bm_add_cylinder(bm, 0.034, 0.034, 1.68, 12, (side * 0.87, 0.02, 0.19), mat_idx["steel"], rot_euler=(math.pi / 2.0, 0.0, 0.0), bevel_caps=0.005)
        # Outer kicked-out tubular rock rail
        bm_add_swept_tube(
            bm,
            [
                Vector((side * 0.88, 0.84, 0.19)),
                Vector((side * 0.99, 0.68, 0.19)),
                Vector((side * 1.01, -0.62, 0.19)),
                Vector((side * 0.88, -0.78, 0.19)),
            ],
            radius=0.030,
            ring_segs=10,
            mat_idx=mat_idx["steel"],
        )
        # Gusset crossbars & chassis outriggers
        for oy in (0.60, 0.02, -0.56):
            bm_add_cylinder(bm, 0.024, 0.024, 0.44, 8, (side * 0.68, oy, 0.17), mat_idx["steel"], rot_euler=(0.0, math.pi / 2.0, 0.0))
            bm_add_cylinder(bm, 0.022, 0.022, 0.14, 8, (side * 0.94, oy, 0.19), mat_idx["steel"], rot_euler=(0.0, math.pi / 2.0, 0.0))

    # --- Rear Steel Bumper, Tow Hitch & Swing-Out Spare Tire Carrier ---
    bm_add_box(bm, (1.88, 0.22, 0.21), (0.0, -2.20, 0.34), mat_idx["steel"], bevel_width=0.022, bevel_segments=3)
    # Diamond-plate step insert on top of rear bumper
    bm_add_box(bm, (1.28, 0.16, 0.02), (0.0, -2.22, 0.45), mat_idx["alloy"], bevel_width=0.005)
    # Class-III Tow Hitch Receiver + Ball Mount + Pin
    bm_add_box(bm, (0.12, 0.18, 0.11), (0.0, -2.29, 0.28), mat_idx["steel"], bevel_width=0.01)
    bm_add_box(bm, (0.075, 0.16, 0.065), (0.0, -2.38, 0.28), mat_idx["steel"], bevel_width=0.008)
    bm_add_sphere(bm, 0.036, (0.0, -2.44, 0.34), mat_idx["chrome"], u_segments=12, v_segments=8)
    bm_add_cylinder(bm, 0.012, 0.012, 0.14, 8, (0.0, -2.35, 0.28), mat_idx["chrome"], rot_euler=(0.0, math.pi / 2.0, 0.0))

    # Rear Red Recovery D-Ring Shackles
    for side in (-1.0, 1.0):
        bm_add_box(bm, (0.05, 0.07, 0.075), (side * 0.56, -2.31, 0.32), mat_idx["steel"], bevel_width=0.006)
        bm_add_torus_arc(
            bm,
            (side * 0.56, -2.34, 0.27),
            0.038,
            0.012,
            14,
            8,
            mat_idx["spring_red"],
            start_deg=-35.0,
            end_deg=215.0,
            rot_euler=(0.0, math.pi / 2.0, math.pi),
            cap_ends=True,
        )

    # Swing-Out Spare Tire Carrier Arm (hinged at right rear bumper corner bx=+0.82)
    bm_add_cylinder(bm, 0.042, 0.042, 0.16, 12, (0.82, -2.22, 0.44), mat_idx["steel"])
    bm_add_swept_tube(
        bm,
        [
            Vector((0.82, -2.22, 0.48)),
            Vector((0.82, -2.24, 0.62)),
            Vector((0.24, -2.24, 0.66)),
            Vector((-0.18, -2.24, 0.56)),
        ],
        radius=0.032,
        ring_segs=10,
        mat_idx=mat_idx["steel"],
    )
    # Vertical spare carrier hub tower & high-mount 3rd brake light
    bm_add_box(bm, (0.20, 0.14, 0.28), (0.24, -2.22, 0.80), mat_idx["steel"], bevel_width=0.012)
    bm_add_box(bm, (0.14, 0.06, 0.42), (0.24, -2.20, 1.15), mat_idx["steel"], bevel_width=0.008)
    bm_add_box(bm, (0.18, 0.05, 0.055), (0.24, -2.24, 1.37), mat_idx["taillight"], bevel_width=0.006)
    # Full-detail spare wheel mounted on swing-out carrier
    _add_wheel_geometry(
        bm,
        center=Vector((0.24, -2.36, 0.88)),
        scale_val=0.88,
        outward_dir=-1.0,
        axis="Y",
        mat_idx=mat_idx,
        include_rotor=False,
    )

    # Left-rear antenna mount bracket at Godot (-0.82, 0.92, 2.06) -> Blender (-0.82, -2.06, 0.92)
    bm_add_box(bm, (0.09, 0.09, 0.04), (-0.82, -2.06, 0.90), mat_idx["steel"], bevel_width=0.006)


# ---------------------------------------------------------------------------
# 4. Expedition Roof Rack, Lightbar, Spotlights, Awning, Hi-Lift, Jerrycans, Crate, Traction Boards, Snorkel
# ---------------------------------------------------------------------------

def _build_roof_expedition_gear(bm: bmesh.types.BM, mat_idx: dict[str, int]) -> None:
    """Build expedition steel roof rack and all mounted overland gear."""
    # --- Steel Expedition Roof Rack ---
    # 6 Heavy-duty gutter-clamp feet per side
    for side in (-1.0, 1.0):
        for ry in (0.32, -0.02, -0.36, -0.70, -1.04, -1.58):
            bm_add_box(bm, (0.045, 0.055, 0.115), (side * 0.745, ry, 1.62), mat_idx["steel"], bevel_width=0.006)
    # 8 Transverse load crossbars
    for ry in (0.34, 0.08, -0.20, -0.48, -0.76, -1.04, -1.32, -1.62):
        bm_add_box(bm, (1.48, 0.042, 0.026), (0.0, ry, 1.69), mat_idx["steel"], bevel_width=0.005)
    # Lower and upper tubular perimeter rails
    for rz in (1.70, 1.79):
        bm_add_swept_tube(
            bm,
            [
                Vector((-0.73, 0.38, rz)),
                Vector((0.73, 0.38, rz)),
                Vector((0.75, 0.32, rz)),
                Vector((0.75, -1.60, rz)),
                Vector((0.73, -1.66, rz)),
                Vector((-0.73, -1.66, rz)),
                Vector((-0.75, -1.60, rz)),
                Vector((-0.75, 0.32, rz)),
            ],
            radius=0.019,
            ring_segs=8,
            mat_idx=mat_idx["steel"],
            closed=True,
        )
    # Corner vertical basket posts
    for sx in (-0.74, 0.74):
        for sy in (0.34, -0.64, -1.62):
            bm_add_cylinder(bm, 0.015, 0.015, 0.09, 8, (sx, sy, 1.745), mat_idx["steel"])

    # --- Curved Front LED Lightbar (across front brow of roof rack) ---
    lb_pts = []
    for k in range(13):
        t = (k / 12.0) * 2.0 - 1.0  # -1..1
        lx = t * 0.64
        ly = 0.44 - 0.045 * (t * t)
        lb_pts.append(Vector((lx, ly, 1.73)))
    bm_add_swept_tube(bm, lb_pts, radius=0.042, ring_segs=10, mat_idx=mat_idx["steel"])
    # 12 individual LED reflector optics across curved lightbar face
    for k in range(12):
        t = ((k + 0.5) / 12.0) * 2.0 - 1.0
        lx = t * 0.58
        ly = 0.472 - 0.045 * (t * t)
        bm_add_box(bm, (0.078, 0.025, 0.052), (lx, ly, 1.73), mat_idx["headlight"], rot_euler=(0.0, 0.0, -t * 0.14), bevel_width=0.005)

    # --- 4 Roof Auxiliary Spotlights (above lightbar on rack cross-bar) ---
    for lx in (-0.45, -0.15, 0.15, 0.45):
        bm_add_cylinder(bm, 0.088, 0.072, 0.105, 18, (lx, 0.32, 1.87), mat_idx["steel"], rot_euler=(math.pi / 2.0, 0.0, 0.0), bevel_caps=0.008)
        bm_add_torus_arc(bm, (lx, 0.372, 1.87), 0.080, 0.010, 18, 6, mat_idx["chrome"], rot_euler=(math.pi / 2.0, 0.0, 0.0))
        bm_add_sphere(bm, 0.068, (lx, 0.365, 1.87), mat_idx["headlight"], u_segments=14, v_segments=8, scale_xyz=(1.0, 0.4, 1.0))

    # --- Side Awning Tube (mounted along left side of rack bx=-0.83) ---
    bm_add_box(bm, (0.11, 2.06, 0.125), (-0.83, -0.64, 1.74), mat_idx["trim"], bevel_width=0.018)
    bm_add_box(bm, (0.12, 0.04, 0.135), (-0.83, 0.39, 1.74), mat_idx["alloy"], bevel_width=0.008)
    bm_add_box(bm, (0.12, 0.04, 0.135), (-0.83, -1.67, 1.74), mat_idx["alloy"], bevel_width=0.008)
    for ay in (0.05, -1.32):
        bm_add_box(bm, (0.12, 0.045, 0.06), (-0.77, ay, 1.72), mat_idx["steel"])

    # --- Hi-Lift Farm Jack (mounted along right side of rack bx=+0.82) ---
    # Perforated red steel I-beam bar
    bm_add_box(bm, (0.038, 1.24, 0.068), (0.82, -0.68, 1.76), mat_idx["spring_red"], bevel_width=0.005)
    # Climbing holes along jack beam (dark trim recesses)
    for h_i in range(12):
        hy = -1.18 + h_i * 0.09
        bm_add_cylinder(bm, 0.011, 0.011, 0.044, 8, (0.82, hy, 1.76), mat_idx["trim"], rot_euler=(0.0, math.pi / 2.0, 0.0))
    # Lifting mechanism runner, handle bar & steel base foot
    bm_add_box(bm, (0.095, 0.16, 0.11), (0.82, -0.60, 1.76), mat_idx["steel"], bevel_width=0.008)
    bm_add_cylinder(bm, 0.015, 0.015, 0.68, 8, (0.85, -0.34, 1.79), mat_idx["chrome"], rot_euler=(math.pi / 2.0, 0.0, 0.0))
    bm_add_box(bm, (0.12, 0.14, 0.032), (0.82, -1.31, 1.76), mat_idx["steel"], bevel_width=0.005)

    # --- Twin Oasis-Teal Jerrycans with Embossed Ribs, Handles, Straps & Chrome Caps ---
    for jx in (-0.44, -0.08):
        # Main stamped steel jerrycan body
        bm_add_box(bm, (0.28, 0.42, 0.24), (jx, -0.34, 1.83), mat_idx["teal"], bevel_width=0.025, bevel_segments=3)
        # Embossed X-pattern reinforcement ribs on top & sides
        bm_add_box(bm, (0.20, 0.30, 0.016), (jx, -0.34, 1.955), mat_idx["teal"], rot_euler=(0.0, 0.0, 0.55), bevel_width=0.004)
        bm_add_box(bm, (0.20, 0.30, 0.016), (jx, -0.34, 1.955), mat_idx["teal"], rot_euler=(0.0, 0.0, -0.55), bevel_width=0.004)
        # Triple-bar carrying handle & angled pour spout with chrome cam-lock cap
        bm_add_box(bm, (0.09, 0.18, 0.038), (jx - 0.04, -0.34, 1.97), mat_idx["teal"], bevel_width=0.006)
        bm_add_cylinder(bm, 0.034, 0.030, 0.07, 12, (jx + 0.07, -0.20, 1.98), mat_idx["chrome"], rot_euler=(0.2, 0.0, 0.0), bevel_caps=0.005)
        # Twin black tie-down ratchet straps over jerrycan
        for sy in (-0.48, -0.20):
            bm_add_box(bm, (0.295, 0.032, 0.255), (jx, sy, 1.83), mat_idx["trim"], bevel_width=0.004)

    # --- Slatted Wooden Expedition Crate (real slatted planks + steel corner brackets & latches) ---
    cx, cy, cz = 0.40, -0.38, 1.84
    # Inner dark liner core
    bm_add_box(bm, (0.48, 0.56, 0.22), (cx, cy, cz), mat_idx["trim"])
    # Individual wood slats on sides & top
    for sz in (-0.075, 0.0, 0.075):
        bm_add_box(bm, (0.52, 0.58, 0.056), (cx, cy, cz + sz), mat_idx["wood"], bevel_width=0.005)
    for tx in (-0.17, 0.0, 0.17):
        bm_add_box(bm, (0.145, 0.60, 0.024), (cx + tx, cy, cz + 0.12), mat_idx["wood"], bevel_width=0.005)
    # Steel corner braces & tie-down straps
    for sx in (-0.255, 0.255):
        for sy in (-0.285, 0.285):
            bm_add_box(bm, (0.035, 0.035, 0.25), (cx + sx, cy + sy, cz), mat_idx["steel"], bevel_width=0.004)
    for sy in (-0.18, 0.18):
        bm_add_box(bm, (0.535, 0.035, 0.255), (cx, cy + sy, cz), mat_idx["steel"], bevel_width=0.004)

    # --- Twin Yellow Traction Boards with Molded Grip Teeth ---
    for tx in (-0.42, 0.42):
        # Main curved/ramped recovery board body
        bm_add_box(bm, (0.30, 1.06, 0.032), (tx, -1.08, 1.745), mat_idx["sand_track"], bevel_width=0.008)
        # Ramped front & rear tips
        bm_add_box(bm, (0.30, 0.14, 0.028), (tx, -0.52, 1.76), mat_idx["sand_track"], rot_euler=(0.24, 0.0, 0.0), bevel_width=0.006)
        bm_add_box(bm, (0.30, 0.14, 0.028), (tx, -1.64, 1.76), mat_idx["sand_track"], rot_euler=(-0.24, 0.0, 0.0), bevel_width=0.006)
        # Molded grip teeth grid (3 columns x 9 rows of pyramidal lugs)
        for row_i in range(9):
            ry = -1.48 + row_i * 0.10
            for col_x in (-0.095, 0.0, 0.095):
                bm_add_cylinder(
                    bm,
                    0.018,
                    0.006,
                    0.022,
                    4,
                    (tx + col_x, ry, 1.77),
                    mat_idx["sand_track"],
                    rot_euler=(0.0, 0.0, math.pi / 4.0),
                )
        # Mounting pin knobs
        for py in (-1.36, -0.80):
            bm_add_cylinder(bm, 0.014, 0.014, 0.045, 8, (tx, py, 1.77), mat_idx["steel"])

    # --- Right A-Pillar Safari Snorkel with Cyclonic Pre-Cleaner Head ---
    # Fender intake body + swept A-pillar duct
    bm_add_box(bm, (0.07, 0.36, 0.10), (0.915, 1.06, 0.85), mat_idx["trim"], bevel_width=0.02)
    bm_add_swept_tube(
        bm,
        [
            Vector((0.91, 0.90, 0.87)),
            Vector((0.89, 0.78, 0.96)),
            Vector((0.86, 0.64, 1.24)),
            Vector((0.82, 0.48, 1.56)),
            Vector((0.82, 0.48, 1.66)),
        ],
        radius=0.046,
        ring_segs=12,
        mat_idx=mat_idx["trim"],
    )
    # A-pillar steel mounting bracket
    bm_add_box(bm, (0.08, 0.04, 0.04), (0.78, 0.62, 1.24), mat_idx["steel"], bevel_width=0.005)
    # Cyclonic pre-cleaner head (swirl collar + dust bowl + cap)
    bm_add_cylinder(bm, 0.056, 0.072, 0.06, 14, (0.82, 0.48, 1.68), mat_idx["trim"], bevel_caps=0.006)
    bm_add_cylinder(bm, 0.105, 0.098, 0.09, 16, (0.82, 0.48, 1.74), mat_idx["glass"], bevel_caps=0.008)
    bm_add_cylinder(bm, 0.112, 0.102, 0.028, 16, (0.82, 0.48, 1.79), mat_idx["trim"], bevel_caps=0.006)
    bm_add_cylinder(bm, 0.054, 0.054, 0.015, 12, (0.82, 0.48, 1.66), mat_idx["chrome"])


# ---------------------------------------------------------------------------
# 5. Undercarriage, Ladder Frame, Solid Axles, Tie-Rod & Stainless Exhaust
# ---------------------------------------------------------------------------

def _build_undercarriage(bm: bmesh.types.BM, mat_idx: dict[str, int]) -> None:
    """Build ladder frame rails, crossmembers, solid axles + ribbed diff housings, tie-rod, and exhaust."""
    # Contoured ladder frame rails (arched over front and rear axles)
    for side in (-1.0, 1.0):
        rail_pts = [
            Vector((side * 0.46, 2.15, 0.24)),
            Vector((side * 0.46, 1.78, 0.24)),
            Vector((side * 0.46, 1.42, 0.29)),
            Vector((side * 0.46, 1.04, 0.19)),
            Vector((side * 0.46, 0.50, 0.14)),
            Vector((side * 0.46, -0.75, 0.14)),
            Vector((side * 0.46, -1.06, 0.22)),
            Vector((side * 0.46, -1.38, 0.28)),
            Vector((side * 0.46, -1.78, 0.24)),
            Vector((side * 0.46, -2.14, 0.24)),
        ]
        # Build boxed rail by sweeping / placing segments cleanly
        for k in range(len(rail_pts) - 1):
            p0, p1 = rail_pts[k], rail_pts[k + 1]
            mid = (p0 + p1) * 0.5
            d = p1 - p0
            seg_len = d.length + 0.03
            pitch = math.atan2(d.z, d.y)
            bm_add_box(bm, (0.105, seg_len, 0.135), tuple(mid), mat_idx["steel"], rot_euler=(pitch, 0.0, 0.0), bevel_width=0.012)

    # 5 Crossmembers + transmission skid belly pan
    for cy, cz in ((1.86, 0.23), (0.95, 0.17), (0.02, 0.12), (-0.82, 0.16), (-1.92, 0.23)):
        bm_add_box(bm, (0.88, 0.095, 0.09), (0.0, cy, cz), mat_idx["steel"], bevel_width=0.01)
    bm_add_box(bm, (0.64, 0.52, 0.055), (0.0, 0.16, 0.08), mat_idx["steel"], bevel_width=0.01)

    # Front & Rear Solid Axles + Ribbed Differential Housings + Steering Tie-Rod + Radius Arms
    for ay, diff_x, is_front in ((AXLE_FRONT_BY, 0.14, True), (AXLE_REAR_BY, 0.0, False)):
        az = -0.14
        # Heavy-duty axle tube
        bm_add_cylinder(bm, 0.048, 0.048, 1.72, 14, (0.0, ay, az), mat_idx["steel"], rot_euler=(0.0, math.pi / 2.0, 0.0))
        # Pumpkin differential housing + ribbed cover + 10 radial bolts
        bm_add_sphere(bm, 0.145, (diff_x, ay, az), mat_idx["steel"], u_segments=16, v_segments=10, scale_xyz=(0.95, 1.15, 0.95))
        for r_ang in (0.0, 0.6, -0.6):
            bm_add_box(bm, (0.022, 0.24, 0.20), (diff_x + r_ang * 0.10, ay, az), mat_idx["steel"], bevel_width=0.005)
        for b_i in range(10):
            ang = (2.0 * math.pi * b_i) / 10.0
            by_dir = 1.0 if is_front else -1.0
            bm_add_cylinder(
                bm,
                0.009,
                0.009,
                0.024,
                6,
                (diff_x + math.cos(ang) * 0.105, ay + by_dir * 0.14, az + math.sin(ang) * 0.105),
                mat_idx["chrome"],
                rot_euler=(math.pi / 2.0, 0.0, 0.0),
            )
        # Radius arms / trailing links connecting axle to chassis frame
        for side in (-1.0, 1.0):
            target_y = ay - 0.68 if is_front else ay + 0.68
            bm_add_swept_tube(
                bm,
                [Vector((side * 0.56, ay, az - 0.02)), Vector((side * 0.46, target_y, 0.12))],
                radius=0.026,
                ring_segs=8,
                mat_idx=mat_idx["steel"],
            )

    # Front Heavy-Duty Steering Tie-Rod & Drag Link (behind/in front of front axle)
    bm_add_cylinder(bm, 0.020, 0.020, 1.56, 10, (0.0, AXLE_FRONT_BY - 0.12, -0.15), mat_idx["chrome"], rot_euler=(0.0, math.pi / 2.0, 0.0))
    bm_add_swept_tube(
        bm,
        [Vector((-0.44, AXLE_FRONT_BY + 0.10, 0.16)), Vector((0.68, AXLE_FRONT_BY + 0.08, -0.13))],
        radius=0.018,
        ring_segs=8,
        mat_idx=mat_idx["steel"],
    )

    # Stainless Exhaust Muffler & Mandrel-Bent Tailpipe + Polished Chrome Tip
    bm_add_cylinder(bm, 0.095, 0.095, 0.56, 14, (-0.34, -0.72, 0.03), mat_idx["chrome"], rot_euler=(math.pi / 2.0, 0.0, 0.0), bevel_caps=0.015)
    bm_add_swept_tube(
        bm,
        [
            Vector((-0.34, 0.35, 0.06)),
            Vector((-0.34, -0.45, 0.03)),
        ],
        radius=0.030,
        ring_segs=10,
        mat_idx=mat_idx["steel"],
    )
    bm_add_swept_tube(
        bm,
        [
            Vector((-0.34, -0.98, 0.03)),
            Vector((-0.36, -1.24, 0.14)),
            Vector((-0.42, -1.52, 0.16)),
            Vector((-0.48, -1.88, 0.09)),
            Vector((-0.52, -2.18, 0.08)),
        ],
        radius=0.032,
        ring_segs=12,
        mat_idx=mat_idx["chrome"],
    )
    # Polished double-wall chrome exhaust tip
    bm_add_cylinder(bm, 0.048, 0.044, 0.14, 16, (-0.525, -2.23, 0.08), mat_idx["chrome"], rot_euler=(math.pi / 2.0, 0.0, 0.08), bevel_caps=0.005)


# ---------------------------------------------------------------------------
# 6. Modular Wheel, Caliper, Coilover Spring, Driveshaft & Antenna Objects
# ---------------------------------------------------------------------------

def _add_wheel_geometry(
    bm: bmesh.types.BM,
    center: Vector,
    scale_val: float,
    outward_dir: float,
    axis: str,
    mat_idx: dict[str, int],
    include_rotor: bool = True,
) -> None:
    """Create showcase Mud-Terrain tire & forged beadlock wheel:
    48-seg bulged tire carcass + 2 concentric sidewall ribs, dark recessed tread groove band,
    36 interlocking chevron tread blocks + mud-ejector ribs + 36 sidewall armor biting lugs,
    36-seg deep-dish gunmetal barrel + 6 split Y-spokes (12 tapered arms), CNC alloy beadlock ring
    with 20 chrome hex bolts, 6 conical lug nuts, Aisin locking hub, and cross-drilled/slotted rotor."""
    r = WHEEL_RADIUS * scale_val
    w = WHEEL_WIDTH * scale_val
    hw = w * 0.5
    rim_r = r * 0.53  # ~0.246m (17-inch off-road rim)
    groove_r = r - 0.024 * scale_val  # 0.440m recessed tread valley base

    if axis == "X":
        xform = Matrix.Translation(center)
    else:
        # Spare wheel facing -Y (rearward): local -X mapped to -Y via Z +90 deg
        xform = Matrix.Translation(center) @ Matrix.Rotation(math.pi / 2.0, 4, "Z")

    temp_bm = bmesh.new() if axis != "X" else bm
    origin = Vector((0.0, 0.0, 0.0)) if axis != "X" else center

    # 1. 48-Segment Watertight Curved Tire Carcass + Dark Recessed Tread Groove Band + Sidewall Ribs
    profile_xr = [
        (-hw * 0.82, rim_r * 0.94),
        (-hw * 0.98, rim_r + 0.016 * scale_val),   # Rim-protector bead lip
        (-hw * 0.94, rim_r + 0.032 * scale_val),
        (-hw * 1.00, rim_r + 0.095 * scale_val),   # Bulged sidewall
        (-hw * 0.96, groove_r * 0.945),
        (-hw * 0.84, groove_r * 0.992),
        (-hw * 0.78, groove_r),
        (-hw * 0.40, groove_r + 0.002 * scale_val),
        (hw * 0.40, groove_r + 0.002 * scale_val),
        (hw * 0.78, groove_r),
        (hw * 0.84, groove_r * 0.992),
        (hw * 0.96, groove_r * 0.945),
        (hw * 1.00, rim_r + 0.095 * scale_val),
        (hw * 0.94, rim_r + 0.032 * scale_val),
        (hw * 0.98, rim_r + 0.016 * scale_val),
        (hw * 0.82, rim_r * 0.94),
    ]
    seg_mats = (
        [mat_idx["tire"]] * 6
        + [mat_idx["tire_groove"]] * 3
        + [mat_idx["tire"]] * 7
    )
    bm_add_revolved_profile(
        temp_bm,
        profile_xr,
        segments=48,
        mat_idx=mat_idx["tire"],
        center=origin,
        closed_profile=True,
        segment_mat_indices=seg_mats,
    )

    # 2 concentric molded sidewall rib rings on both outer & inner sidewalls
    for side in (-1.0, 1.0):
        for rib_r, rib_x, rib_thick in (
            (rim_r + 0.052 * scale_val, hw * 0.968, 0.0055 * scale_val),
            (rim_r + 0.082 * scale_val, hw * 0.992, 0.0065 * scale_val),
        ):
            bm_add_torus_arc(
                temp_bm,
                (origin.x + side * rib_x, origin.y, origin.z),
                rib_r,
                rib_thick,
                48,
                8,
                mat_idx["tire"],
                rot_euler=(0.0, math.pi / 2.0, 0.0),
            )

    # 2. 36 Interlocking Mud-Terrain Chevron Tread Blocks + Mud-Ejector Ribs + Sidewall Armor Lugs
    tread_n = 36
    sh_x_len = 0.092 * scale_val
    sh_arc_w = 0.044 * scale_val
    sh_slant = 0.28
    eff_arc_half = 0.5 * (sh_x_len * math.sin(sh_slant) + sh_arc_w * math.cos(sh_slant))
    bevel_tread = 0.004 * scale_val
    r_top = math.sqrt((r * r) - max(0.0, eff_arc_half - 0.003 * scale_val) ** 2)
    lug_base_r = groove_r - 0.004 * scale_val
    lug_thick = r_top - lug_base_r
    lug_mid_r = lug_base_r + lug_thick * 0.5

    for i in range(tread_n):
        ang = (2.0 * math.pi / tread_n) * i
        ang_r = ang + math.pi / tread_n  # Half-pitch stagger between left & right sides

        # Outer hooked shoulder lugs (left & right staggered)
        for side, s_ang, slant_dir in ((-1.0, ang, 1.0), (1.0, ang_r, -1.0)):
            rot_sh_lug = (
                Matrix.Rotation(s_ang - math.pi / 2.0, 4, "X")
                @ Matrix.Rotation(slant_dir * sh_slant, 4, "Z")
            )
            bm_add_box(
                temp_bm,
                (sh_x_len, sh_arc_w, lug_thick),
                (origin.x + side * (hw * 0.56), origin.y + math.cos(s_ang) * lug_mid_r, origin.z + math.sin(s_ang) * lug_mid_r),
                mat_idx["tire"],
                rot_matrix=rot_sh_lug,
                bevel_width=bevel_tread,
                bevel_segments=1,
            )
            # Outer hooked shoulder tip wrapping onto tire shoulder edge
            hook_ang = s_ang - 0.032
            hook_r = lug_mid_r - 0.006 * scale_val
            rot_hook = (
                Matrix.Rotation(hook_ang - math.pi / 2.0, 4, "X")
                @ Matrix.Rotation(side * 0.24, 4, "Y")
            )
            bm_add_box(
                temp_bm,
                (0.036 * scale_val, 0.030 * scale_val, lug_thick * 0.85),
                (origin.x + side * (hw * 0.78), origin.y + math.cos(hook_ang) * hook_r, origin.z + math.sin(hook_ang) * hook_r),
                mat_idx["tire"],
                rot_matrix=rot_hook,
                bevel_width=0.003 * scale_val,
                bevel_segments=1,
            )

        # Staggered V-chevron center blocks
        for side, c_ang, c_slant in ((-1.0, ang + 0.045, -0.36), (1.0, ang_r + 0.045, 0.36)):
            rot_ctr = (
                Matrix.Rotation(c_ang - math.pi / 2.0, 4, "X")
                @ Matrix.Rotation(c_slant, 4, "Z")
            )
            bm_add_box(
                temp_bm,
                (0.070 * scale_val, 0.042 * scale_val, lug_thick),
                (origin.x + side * (hw * 0.20), origin.y + math.cos(c_ang) * lug_mid_r, origin.z + math.sin(c_ang) * lug_mid_r),
                mat_idx["tire"],
                rot_matrix=rot_ctr,
                bevel_width=bevel_tread,
                bevel_segments=1,
            )

        # Center mud-ejector stone-ejector rib inside the recessed groove channel
        ej_ang = ang + math.pi / (2.0 * tread_n)
        ej_thick = lug_thick * 0.56
        ej_r = groove_r - 0.002 * scale_val + ej_thick * 0.5
        bm_add_box(
            temp_bm,
            (0.022 * scale_val, 0.030 * scale_val, ej_thick),
            (origin.x, origin.y + math.cos(ej_ang) * ej_r, origin.z + math.sin(ej_ang) * ej_r),
            mat_idx["tire"],
            rot_matrix=Matrix.Rotation(ej_ang - math.pi / 2.0, 4, "X"),
            bevel_width=0.003 * scale_val,
            bevel_segments=1,
        )

        # 36 sculpted alternating sidewall armor biting lugs wrapping down upper sidewall
        is_long = (i % 2 == 0)
        for side in (-1.0, 1.0):
            b_ang = ang if side < 0 else ang_r
            bite_r = groove_r * (0.905 if is_long else 0.930)
            bite_x = origin.x + side * hw * (0.938 if is_long else 0.910)
            rot_bite = (
                Matrix.Rotation(b_ang - math.pi / 2.0, 4, "X")
                @ Matrix.Rotation(-side * 0.40, 4, "Y")
            )
            bm_add_box(
                temp_bm,
                (0.022 * scale_val, (0.034 if is_long else 0.042) * scale_val, (0.068 if is_long else 0.046) * scale_val),
                (bite_x, origin.y + math.cos(b_ang) * bite_r, origin.z + math.sin(b_ang) * bite_r),
                mat_idx["tire"],
                rot_matrix=rot_bite,
                bevel_width=0.003 * scale_val,
                bevel_segments=1,
            )

    # 3. 36-Segment Forged Beadlock Wheel: Deep-Dish Gunmetal Barrel + 6 Split Y-Spokes + CNC Beadlock Ring
    rim_profile = [
        (origin.x - outward_dir * hw * 0.80, rim_r * 0.96),
        (origin.x - outward_dir * hw * 0.80, rim_r * 0.88),
        (origin.x + outward_dir * hw * 0.56, rim_r * 0.88),
        (origin.x + outward_dir * hw * 0.78, rim_r * 0.95),
        (origin.x + outward_dir * hw * 0.86, rim_r * 0.98),
        (origin.x + outward_dir * hw * 0.86, rim_r * 0.86),
        (origin.x + outward_dir * hw * 0.64, rim_r * 0.83),
    ]
    rel_rim = [(px - origin.x, pr) for px, pr in rim_profile]
    bm_add_revolved_profile(temp_bm, rel_rim, segments=36, mat_idx=mat_idx["wheel_face"], center=origin, closed_profile=True)

    # Bright CNC-machined billet aluminum beadlock clamp ring + 20 chrome hex bolts
    ring_profile = [
        (outward_dir * hw * 0.85, rim_r * 0.84),
        (outward_dir * hw * 0.85, rim_r * 0.995),
        (outward_dir * hw * 0.92, rim_r * 0.995),
        (outward_dir * hw * 0.935, rim_r * 0.96),
        (outward_dir * hw * 0.935, rim_r * 0.87),
        (outward_dir * hw * 0.91, rim_r * 0.835),
    ]
    bm_add_revolved_profile(temp_bm, ring_profile, segments=36, mat_idx=mat_idx["alloy"], center=origin, closed_profile=True)

    bolt_x = origin.x + outward_dir * (hw * 0.938)
    for b_i in range(20):
        ang = (2.0 * math.pi / 20.0) * b_i
        by = origin.y + math.cos(ang) * (rim_r * 0.915)
        bz = origin.z + math.sin(ang) * (rim_r * 0.915)
        bm_add_cylinder(
            temp_bm,
            0.0085 * scale_val,
            0.0080 * scale_val,
            0.016 * scale_val,
            6,
            (bolt_x, by, bz),
            mat_idx["chrome"],
            rot_euler=(0.0, math.pi / 2.0, 0.0),
            bevel_caps=0.0015 * scale_val,
        )

    # Recessed lug pocket hub bowl + 6 Split Y-Spokes (12 tapered curving arms) + 6 Chrome Conical Lug Nuts
    hub_face_x = origin.x + outward_dir * (hw * 0.24)
    bm_add_cylinder(
        temp_bm,
        0.114 * scale_val,
        0.106 * scale_val,
        0.12 * scale_val,
        24,
        (hub_face_x, origin.y, origin.z),
        mat_idx["wheel_face"],
        rot_euler=(0.0, math.pi / 2.0, 0.0),
        bevel_caps=0.004 * scale_val,
    )
    for s in range(6):
        base_ang = (2.0 * math.pi / 6.0) * s
        # Y-spoke root stem curving outward from center hub
        stem_r = 0.118 * scale_val
        stem_x = origin.x + outward_dir * (hw * 0.30)
        rot_stem = (
            Matrix.Rotation(base_ang - math.pi / 2.0, 4, "X")
            @ Matrix.Rotation(outward_dir * 0.34, 4, "Y")
        )
        bm_add_box(
            temp_bm,
            (0.030 * scale_val, 0.044 * scale_val, 0.062 * scale_val),
            (stem_x, origin.y + math.cos(base_ang) * stem_r, origin.z + math.sin(base_ang) * stem_r),
            mat_idx["wheel_face"],
            rot_matrix=rot_stem,
            bevel_width=0.005 * scale_val,
            bevel_segments=1,
        )
        # Split Y-spoke pair (2 tapered curved arms per spoke = 12 total arms)
        for arm_sign in (-1.0, 1.0):
            # Inner arm segment
            a1 = base_ang + arm_sign * 0.16
            r1 = 0.156 * scale_val
            x1 = origin.x + outward_dir * (hw * 0.42)
            rot1 = (
                Matrix.Rotation(a1 - math.pi / 2.0, 4, "X")
                @ Matrix.Rotation(outward_dir * 0.46, 4, "Y")
                @ Matrix.Rotation(-arm_sign * 0.24, 4, "X")
            )
            bm_add_box(
                temp_bm,
                (0.026 * scale_val, 0.028 * scale_val, 0.056 * scale_val),
                (x1, origin.y + math.cos(a1) * r1, origin.z + math.sin(a1) * r1),
                mat_idx["wheel_face"],
                rot_matrix=rot1,
                bevel_width=0.004 * scale_val,
                bevel_segments=1,
            )
            # Outer arm segment meeting deep-dish barrel lip
            a2 = base_ang + arm_sign * 0.23
            r2 = 0.194 * scale_val
            x2 = origin.x + outward_dir * (hw * 0.56)
            rot2 = (
                Matrix.Rotation(a2 - math.pi / 2.0, 4, "X")
                @ Matrix.Rotation(outward_dir * 0.58, 4, "Y")
                @ Matrix.Rotation(-arm_sign * 0.14, 4, "X")
            )
            bm_add_box(
                temp_bm,
                (0.022 * scale_val, 0.022 * scale_val, 0.056 * scale_val),
                (x2, origin.y + math.cos(a2) * r2, origin.z + math.sin(a2) * r2),
                mat_idx["wheel_face"],
                rot_matrix=rot2,
                bevel_width=0.004 * scale_val,
                bevel_segments=1,
            )

        # 6 Chrome conical lug nuts (offset 30 deg from spokes)
        lug_ang = base_ang + math.pi / 6.0
        bm_add_cylinder(
            temp_bm,
            0.014 * scale_val,
            0.009 * scale_val,
            0.030 * scale_val,
            6,
            (
                origin.x + outward_dir * (hw * 0.36),
                origin.y + math.cos(lug_ang) * 0.074 * scale_val,
                origin.z + math.sin(lug_ang) * 0.074 * scale_val,
            ),
            mat_idx["chrome"],
            rot_euler=(0.0, math.pi / 2.0 * outward_dir, 0.0),
            bevel_caps=0.002 * scale_val,
        )

    # 4. Protruding Aisin-Style Manual Locking Hub Dial
    hub_x = origin.x + outward_dir * (hw * 0.68)
    bm_add_cylinder(
        temp_bm,
        0.068 * scale_val,
        0.058 * scale_val,
        0.078 * scale_val,
        24,
        (hub_x, origin.y, origin.z),
        mat_idx["steel"],
        rot_euler=(0.0, math.pi / 2.0 * outward_dir, 0.0),
        bevel_caps=0.006 * scale_val,
    )
    bm_add_cylinder(
        temp_bm,
        0.048 * scale_val,
        0.045 * scale_val,
        0.032 * scale_val,
        24,
        (hub_x + outward_dir * 0.042 * scale_val, origin.y, origin.z),
        mat_idx["chrome"],
        rot_euler=(0.0, math.pi / 2.0 * outward_dir, 0.0),
        bevel_caps=0.003 * scale_val,
    )
    bm_add_box(
        temp_bm,
        (0.026 * scale_val, 0.072 * scale_val, 0.022 * scale_val),
        (hub_x + outward_dir * 0.056 * scale_val, origin.y, origin.z),
        mat_idx["spring_red"],
        bevel_width=0.004 * scale_val,
    )

    # 5. Cross-Drilled & Slotted Ventilated Brake Rotor (spins with wheel, clears caliper)
    if include_rotor:
        rotor_x = origin.x - outward_dir * 0.055 * scale_val
        bm_add_cylinder(
            temp_bm,
            0.098 * scale_val,
            0.090 * scale_val,
            0.040 * scale_val,
            24,
            (rotor_x + outward_dir * 0.015 * scale_val, origin.y, origin.z),
            mat_idx["steel"],
            rot_euler=(0.0, math.pi / 2.0, 0.0),
            bevel_caps=0.004 * scale_val,
        )
        for dx_plate in (-0.009 * scale_val, 0.009 * scale_val):
            bm_add_cylinder(
                temp_bm,
                0.178 * scale_val,
                0.178 * scale_val,
                0.010 * scale_val,
                32,
                (rotor_x + dx_plate, origin.y, origin.z),
                mat_idx["chrome"],
                rot_euler=(0.0, math.pi / 2.0, 0.0),
                bevel_caps=0.002 * scale_val,
            )
        for v_i in range(12):
            vang = (2.0 * math.pi * v_i) / 12.0
            bm_add_box(
                temp_bm,
                (0.012 * scale_val, 0.058 * scale_val, 0.010 * scale_val),
                (rotor_x, origin.y + math.cos(vang) * 0.142 * scale_val, origin.z + math.sin(vang) * 0.142 * scale_val),
                mat_idx["steel"],
                rot_euler=(vang, 0.0, 0.0),
            )
        # 8 angled rotor cooling slots + 16 cross-drilled dimples on outward rotor face
        face_x = rotor_x + outward_dir * 0.0135 * scale_val
        for sl_i in range(8):
            sang = (2.0 * math.pi * sl_i) / 8.0
            rot_sl = (
                Matrix.Rotation(sang - math.pi / 2.0, 4, "X")
                @ Matrix.Rotation(0.32, 4, "X")
            )
            bm_add_box(
                temp_bm,
                (0.003 * scale_val, 0.005 * scale_val, 0.058 * scale_val),
                (face_x, origin.y + math.cos(sang) * 0.140 * scale_val, origin.z + math.sin(sang) * 0.140 * scale_val),
                mat_idx["steel"],
                rot_matrix=rot_sl,
            )
            for dr_r, dr_off in ((0.124 * scale_val, 0.18), (0.156 * scale_val, 0.24)):
                dang = sang + dr_off
                bm_add_cylinder(
                    temp_bm,
                    0.004 * scale_val,
                    0.004 * scale_val,
                    0.003 * scale_val,
                    6,
                    (face_x, origin.y + math.cos(dang) * dr_r, origin.z + math.sin(dang) * dr_r),
                    mat_idx["steel"],
                    rot_euler=(0.0, math.pi / 2.0, 0.0),
                )

    if axis != "X":
        bmesh.ops.transform(temp_bm, matrix=xform, verts=list(temp_bm.verts))
        tmp_mesh = bpy.data.meshes.new("_tmp_spare")
        temp_bm.to_mesh(tmp_mesh)
        temp_bm.free()
        bm.from_mesh(tmp_mesh)
        bpy.data.meshes.remove(tmp_mesh)


def build_wheel_object(
    name: str,
    godot_pos: tuple[float, float, float],
    outward_dir: float,
    materials: list[bpy.types.Material],
    mat_idx: dict[str, int],
) -> bpy.types.Object:
    bm = bmesh.new()
    _add_wheel_geometry(
        bm,
        center=Vector((0.0, 0.0, 0.0)),
        scale_val=1.0,
        outward_dir=outward_dir,
        axis="X",
        mat_idx=mat_idx,
        include_rotor=True,
    )
    return finalize_bmesh_to_object(bm, name, materials, location=to_blender(*godot_pos), sharp_angle_deg=48.0, uv_scale=2.2)


def build_caliper_object(
    name: str,
    godot_pos: tuple[float, float, float],
    outward_dir: float,
    materials: list[bpy.types.Material],
    mat_idx: dict[str, int],
) -> bpy.types.Object:
    """Create red multi-piston brake caliper + forged steering knuckle inside each wheel hub."""
    bm = bmesh.new()
    rotor_x = -outward_dir * 0.055

    # Red multi-piston brake caliper straddling the rear-upper arc of the 0.178m rotor (clears 0.216m rim barrel)
    cal_ang = math.radians(150.0)
    cal_r = 0.154
    cal_y = math.cos(cal_ang) * cal_r
    cal_z = math.sin(cal_ang) * cal_r
    bm_add_box(
        bm,
        (0.064, 0.062, 0.110),
        (rotor_x, cal_y, cal_z),
        mat_idx["spring_red"],
        rot_matrix=Matrix.Rotation(cal_ang, 4, "X"),
        bevel_width=0.010,
        bevel_segments=1,
    )
    # Caliper bridge pistons & chrome bleed screw
    for pz in (-0.026, 0.026):
        bm_add_cylinder(
            bm,
            0.019,
            0.019,
            0.070,
            10,
            (rotor_x, cal_y + 0.012, cal_z + pz),
            mat_idx["spring_red"],
            rot_euler=(0.0, math.pi / 2.0, 0.0),
        )
    bm_add_cylinder(bm, 0.006, 0.006, 0.022, 6, (rotor_x - outward_dir * 0.015, cal_y + 0.015, cal_z + 0.060), mat_idx["chrome"])

    # Forged steel steering knuckle / hub carrier behind rotor
    knuckle_x = -outward_dir * 0.115
    bm_add_cylinder(bm, 0.088, 0.078, 0.075, 14, (knuckle_x, 0.0, 0.0), mat_idx["steel"], rot_euler=(0.0, math.pi / 2.0, 0.0), bevel_caps=0.006)
    # Upper & lower ball-joint ears + caliper mounting web
    bm_add_box(bm, (0.055, 0.068, 0.26), (knuckle_x - outward_dir * 0.015, 0.0, 0.0), mat_idx["steel"], bevel_width=0.008)
    bm_add_box(bm, (0.042, 0.11, 0.08), (knuckle_x + outward_dir * 0.018, cal_y * 0.72, cal_z * 0.72), mat_idx["steel"], bevel_width=0.006)
    # Rearward steering arm
    bm_add_box(bm, (0.040, 0.14, 0.042), (knuckle_x - outward_dir * 0.02, -0.09, -0.04), mat_idx["steel"], bevel_width=0.006)

    return finalize_bmesh_to_object(bm, name, materials, location=to_blender(*godot_pos), sharp_angle_deg=48.0, uv_scale=2.0)


def build_spring_object(
    name: str,
    godot_pos: tuple[float, float, float],
    inward_dir: float,
    materials: list[bpy.types.Material],
    mat_idx: dict[str, int],
) -> bpy.types.Object:
    """Create coilover shock extending -0.44m down from origin with high-segment red helix,
    chrome damper rod, anodized body, and piggyback remote reservoir."""
    bm = bmesh.new()

    # Upper billet mounting clevis & polyurethane bushing at origin (z=0)
    bm_add_cylinder(bm, 0.028, 0.028, 0.052, 12, (0.0, 0.0, 0.0), mat_idx["alloy"], rot_euler=(math.pi / 2.0, 0.0, 0.0))
    bm_add_cylinder(bm, 0.016, 0.016, 0.058, 10, (0.0, 0.0, 0.0), mat_idx["trim"], rot_euler=(math.pi / 2.0, 0.0, 0.0))

    # Upper & lower shock bodies + chrome damper shaft extending from z=0 down to z=-0.44
    bm_add_cylinder(bm, 0.036, 0.036, 0.20, 16, (0.0, 0.0, -0.11), mat_idx["alloy"], bevel_caps=0.004)
    bm_add_cylinder(bm, 0.022, 0.022, 0.24, 14, (0.0, 0.0, -0.31), mat_idx["chrome"])
    bm_add_cylinder(bm, 0.034, 0.034, 0.10, 14, (0.0, 0.0, -0.37), mat_idx["steel"], bevel_caps=0.004)

    # Top & bottom machined spring perches + threaded preload collars
    bm_add_cylinder(bm, 0.086, 0.086, 0.024, 20, (0.0, 0.0, -0.032), mat_idx["alloy"], bevel_caps=0.004)
    bm_add_cylinder(bm, 0.086, 0.086, 0.024, 20, (0.0, 0.0, -0.405), mat_idx["alloy"], bevel_caps=0.004)
    # Bottom heim-joint eye at z=-0.44
    bm_add_cylinder(bm, 0.026, 0.026, 0.048, 12, (0.0, 0.0, -0.435), mat_idx["steel"], rot_euler=(math.pi / 2.0, 0.0, 0.0))

    # High-segment helical red coil spring (6.5 turns, 64 sweep steps x 8 ring segments)
    turns = 6.5
    steps = 64
    coil_r = 0.072
    wire_r = 0.0135
    helix_pts: list[Vector] = []
    for i in range(steps + 1):
        t = i / steps
        ang = t * turns * 2.0 * math.pi
        hz = -0.046 - t * 0.346
        helix_pts.append(Vector((math.cos(ang) * coil_r, math.sin(ang) * coil_r, hz)))
    bm_add_swept_tube(bm, helix_pts, radius=wire_r, ring_segs=8, mat_idx=mat_idx["spring_red"])

    # Piggyback Remote Reservoir (tucked cleanly on the inward/rear side so it never hits tire or frame)
    res_x = inward_dir * 0.11
    res_y = -0.055
    bm_add_cylinder(bm, 0.034, 0.034, 0.21, 16, (res_x, res_y, -0.155), mat_idx["alloy"], bevel_caps=0.006)
    bm_add_cylinder(bm, 0.036, 0.036, 0.026, 16, (res_x, res_y, -0.045), mat_idx["spring_red"], bevel_caps=0.004)
    bm_add_cylinder(bm, 0.036, 0.036, 0.022, 16, (res_x, res_y, -0.265), mat_idx["spring_red"], bevel_caps=0.004)
    # Billet bridge clamp + braided hose connecting shock cap to reservoir
    bm_add_box(bm, (0.12, 0.05, 0.032), (res_x * 0.5, res_y * 0.5, -0.09), mat_idx["steel"], bevel_width=0.005)
    bm_add_swept_tube(
        bm,
        [
            Vector((0.0, 0.0, -0.02)),
            Vector((res_x * 0.6, res_y * 0.6, -0.015)),
            Vector((res_x, res_y, -0.04)),
        ],
        radius=0.011,
        ring_segs=8,
        mat_idx=mat_idx["trim"],
    )

    return finalize_bmesh_to_object(bm, name, materials, location=to_blender(*godot_pos), sharp_angle_deg=52.0, uv_scale=2.5)


def build_driveshaft_object(
    materials: list[bpy.types.Material],
    mat_idx: dict[str, int],
) -> bpy.types.Object:
    """Create Driveshaft at Godot (0, -0.03, -0.02) along Blender Y with ribbed slip-yoke & twin U-joints."""
    bm = bmesh.new()
    # Main steel/chrome driveshaft tube along local Y
    bm_add_cylinder(bm, 0.040, 0.040, 2.74, 18, (0.0, 0.0, 0.0), mat_idx["chrome"], rot_euler=(math.pi / 2.0, 0.0, 0.0))
    # Ribbed center slip-yoke spline collar
    bm_add_cylinder(bm, 0.056, 0.056, 0.34, 18, (0.0, 0.14, 0.0), mat_idx["steel"], rot_euler=(math.pi / 2.0, 0.0, 0.0), bevel_caps=0.006)
    for r_i in range(12):
        ang = (2.0 * math.pi * r_i) / 12.0
        bm_add_box(
            bm,
            (0.012, 0.28, 0.014),
            (math.cos(ang) * 0.055, 0.14, math.sin(ang) * 0.055),
            mat_idx["chrome"],
            rot_euler=(0.0, ang, 0.0),
        )
    # Detailed U-joint yokes, cross-spiders, and 4-bolt companion flanges at front, transfer-case & rear
    for fy in (-1.32, -0.58, 0.60, 1.32):
        bm_add_cylinder(bm, 0.072, 0.072, 0.032, 16, (0.0, fy, 0.0), mat_idx["steel"], rot_euler=(math.pi / 2.0, 0.0, 0.0), bevel_caps=0.004)
        bm_add_box(bm, (0.115, 0.075, 0.048), (0.0, fy + 0.04, 0.0), mat_idx["steel"], bevel_width=0.008)
        bm_add_box(bm, (0.048, 0.075, 0.115), (0.0, fy - 0.04, 0.0), mat_idx["steel"], bevel_width=0.008)
        for b_i in range(4):
            ang = math.pi / 4.0 + b_i * (math.pi / 2.0)
            bm_add_cylinder(
                bm,
                0.008,
                0.008,
                0.042,
                6,
                (math.cos(ang) * 0.052, fy, math.sin(ang) * 0.052),
                mat_idx["chrome"],
                rot_euler=(math.pi / 2.0, 0.0, 0.0),
            )
    return finalize_bmesh_to_object(
        bm,
        "Driveshaft",
        materials,
        location=to_blender(0.0, -0.03, -0.02),
        sharp_angle_deg=48.0,
        uv_scale=2.0,
    )


def build_antenna_object(
    materials: list[bpy.types.Material],
    mat_idx: dict[str, int],
) -> bpy.types.Object:
    """Create Antenna_Pivot at Godot (-0.82, 0.92, 2.06) with helical spring base, tapered whip (+1.48m), and red tip."""
    bm = bmesh.new()
    # Hex mounting nut + helical stainless spring base (0 to +0.10m)
    bm_add_cylinder(bm, 0.028, 0.028, 0.024, 6, (0.0, 0.0, 0.012), mat_idx["steel"])
    spring_pts = []
    for i in range(36):
        t = i / 35.0
        ang = t * 4.5 * 2.0 * math.pi
        spring_pts.append(Vector((math.cos(ang) * 0.018, math.sin(ang) * 0.018, 0.025 + t * 0.08)))
    bm_add_swept_tube(bm, spring_pts, radius=0.005, ring_segs=6, mat_idx=mat_idx["chrome"])
    bm_add_cylinder(bm, 0.022, 0.018, 0.032, 12, (0.0, 0.0, 0.115), mat_idx["steel"])
    # Tapered fiberglass whip extending up to +1.48m
    bm_add_cylinder(bm, 0.015, 0.006, 1.36, 12, (0.0, 0.0, 0.80), mat_idx["trim"])
    # High-visibility red tip beacon at +1.48m
    bm_add_sphere(bm, 0.034, (0.0, 0.0, 1.48), mat_idx["spring_red"], u_segments=14, v_segments=10)
    return finalize_bmesh_to_object(
        bm,
        "Antenna_Pivot",
        materials,
        location=to_blender(-0.82, 0.92, 2.06),
        sharp_angle_deg=48.0,
        uv_scale=2.5,
    )


# ---------------------------------------------------------------------------
# Scene Assembly & Export
# ---------------------------------------------------------------------------

def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def build_scene() -> list[bpy.types.Object]:
    clear_scene()
    textures = generate_procedural_textures()
    mats_dict = create_materials(textures)
    mat_keys = list(mats_dict.keys())
    materials = [mats_dict[k] for k in mat_keys]
    mat_idx = {k: i for i, k in enumerate(mat_keys)}

    # 1. Main sculpted vehicle Body at (0, 0, 0)
    body_bm = bmesh.new()
    _build_sculpted_hull_subsurf(body_bm, materials, mat_idx)
    _build_cabin_and_roof(body_bm, materials, mat_idx)
    _build_body_surface_details(body_bm, mat_idx)
    _build_grille_and_lights(body_bm, mat_idx)
    _build_armor_and_recovery(body_bm, mat_idx)
    _build_roof_expedition_gear(body_bm, mat_idx)
    _build_undercarriage(body_bm, mat_idx)
    body_obj = finalize_bmesh_to_object(body_bm, "Body", materials, location=Vector((0.0, 0.0, 0.0)), sharp_angle_deg=48.0, uv_scale=1.0)

    # 2. Modular animated child nodes with exact Godot-matching origins
    objects: list[bpy.types.Object] = [body_obj]
    objects.append(build_driveshaft_object(materials, mat_idx))
    objects.append(build_antenna_object(materials, mat_idx))

    wheel_specs = [
        ("Wheel_FL", (-0.95, -0.176, -1.42), -1.0),
        ("Wheel_FR", (0.95, -0.176, -1.42), 1.0),
        ("Wheel_RL", (-0.95, -0.176, 1.38), -1.0),
        ("Wheel_RR", (0.95, -0.176, 1.38), 1.0),
    ]
    for w_name, g_pos, out_dir in wheel_specs:
        objects.append(build_wheel_object(w_name, g_pos, out_dir, materials, mat_idx))

    caliper_specs = [
        ("Caliper_FL", (-0.95, -0.176, -1.42), -1.0),
        ("Caliper_FR", (0.95, -0.176, -1.42), 1.0),
        ("Caliper_RL", (-0.95, -0.176, 1.38), -1.0),
        ("Caliper_RR", (0.95, -0.176, 1.38), 1.0),
    ]
    for c_name, g_pos, out_dir in caliper_specs:
        objects.append(build_caliper_object(c_name, g_pos, out_dir, materials, mat_idx))

    spring_specs = [
        ("Spring_FL", (-0.646, 0.32, -1.42), 1.0),
        ("Spring_FR", (0.646, 0.32, -1.42), -1.0),
        ("Spring_RL", (-0.646, 0.32, 1.38), 1.0),
        ("Spring_RR", (0.646, 0.32, 1.38), -1.0),
    ]
    for s_name, g_pos, in_dir in spring_specs:
        objects.append(build_spring_object(s_name, g_pos, in_dir, materials, mat_idx))

    return objects


def report_stats(objects: list[bpy.types.Object]) -> None:
    total_tris = 0
    for obj in objects:
        mesh = obj.data
        mesh.calc_loop_triangles()
        tris = len(mesh.loop_triangles)
        total_tris += tris
        bx, by, bz = obj.location
        xs = [v.co.x for v in mesh.vertices]
        ys = [v.co.y for v in mesh.vertices]
        zs = [v.co.z for v in mesh.vertices]
        mat_names = [m.name for m in mesh.materials if m is not None]
        extra = ""
        if obj.name.startswith("Wheel_"):
            max_rad = max(math.hypot(v.co.y, v.co.z) for v in mesh.vertices)
            extra = f" | max_r={max_rad:.4f}m"
            assert abs(max_rad - WHEEL_RADIUS) <= 0.002, (
                f"{obj.name} outer radius {max_rad:.4f}m outside {WHEEL_RADIUS}+/-0.002m"
            )
        print(
            f"  {obj.name:16s} | tris={tris:6d} | godot=({bx:6.3f},{bz:6.3f},{-by:6.3f}) "
            f"| local_bbox=x[{min(xs):.3f},{max(xs):.3f}] y[{min(ys):.3f},{max(ys):.3f}] z[{min(zs):.3f},{max(zs):.3f}]"
            f"{extra} | mats={mat_names}"
        )

        # Strict assertion: non-body animated/chassis objects must NEVER contain Mat_Body_Paint
        if obj.name.startswith(("Wheel_", "Caliper_", "Spring_")) or obj.name in ("Driveshaft", "Antenna_Pivot"):
            assert "Mat_Body_Paint" not in mat_names, (
                f"Material bleed detected on {obj.name}: Mat_Body_Paint in material slots {mat_names}"
            )
            for poly in mesh.polygons:
                poly_mat = mesh.materials[poly.material_index]
                assert poly_mat is not None and poly_mat.name != "Mat_Body_Paint", (
                    f"Material bleed detected on {obj.name} face {poly.index}: {poly_mat.name if poly_mat else None}"
                )

    print(f"Total triangles: {total_tris}")
    print(f"Materials ({len(bpy.data.materials)}): {[m.name for m in bpy.data.materials]}")
    print(f"Packed images ({len(bpy.data.images)}): {[i.name for i in bpy.data.images]}")


def main() -> None:
    objects = build_scene()
    report_stats(objects)

    os.makedirs(os.path.dirname(BLEND_OUT), exist_ok=True)
    os.makedirs(os.path.dirname(GLB_OUT), exist_ok=True)

    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print(f"Saved blend: {BLEND_OUT} ({os.path.getsize(BLEND_OUT)} bytes)")

    bpy.ops.export_scene.gltf(
        filepath=GLB_OUT,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_normals=True,
        export_tangents=True,
        export_texcoords=True,
        export_image_format="AUTO",
        export_materials="EXPORT",
        export_attributes=True,
        export_cameras=False,
        export_lights=False,
    )
    print(f"Exported GLB: {GLB_OUT} ({os.path.getsize(GLB_OUT)} bytes)")


if __name__ == "__main__":
    main()
