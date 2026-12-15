"""Headless Blender utility to export a .blend file (or a specific collection) to .glb.

Usage:
  blender --background scene.blend --python export_glb.py -- out.glb
  blender --background --python export_glb.py -- scene.blend out.glb
  blender --background scene.blend --python export_glb.py -- --collection MyCol out.glb
"""

from __future__ import annotations

import os
import sys
import bpy


def _parse_args() -> tuple[str | None, str, str | None]:
    if "--" not in sys.argv:
        raise SystemExit("Expected '--' followed by output .glb path (and optional input .blend path).")
    args = sys.argv[sys.argv.index("--") + 1 :]
    collection_name: str | None = None
    positional: list[str] = []
    i = 0
    while i < len(args):
        if args[i] == "--collection" and i + 1 < len(args):
            collection_name = args[i + 1]
            i += 2
        else:
            positional.append(args[i])
            i += 1

    if len(positional) == 1:
        return None, os.path.abspath(positional[0]), collection_name
    if len(positional) == 2:
        return os.path.abspath(positional[0]), os.path.abspath(positional[1]), collection_name
    raise SystemExit(f"Invalid arguments after '--': {args}")


def export_glb(
    output_glb: str,
    input_blend: str | None = None,
    collection_name: str | None = None,
) -> None:
    if input_blend:
        bpy.ops.wm.open_mainfile(filepath=input_blend)

    os.makedirs(os.path.dirname(output_glb), exist_ok=True)

    use_selection = False
    swapped_marker: tuple[bpy.types.Object, str, bpy.types.Object | None, str | None] | None = None
    if collection_name:
        col = bpy.data.collections.get(collection_name)
        if col is None:
            lower_target = collection_name.lower()
            for cand in bpy.data.collections:
                if cand.name.lower() == lower_target:
                    col = cand
                    break
        if col is None:
            raise SystemExit(f"Collection '{collection_name}' not found in {bpy.data.filepath}")

        objs = list(col.all_objects)
        cairn_marker = next((o for o in objs if o.name == "Cairn_Animated_Marker"), None)
        if cairn_marker is not None:
            colliding = bpy.data.objects.get("Animated_Marker")
            if colliding is not None and colliding != cairn_marker:
                colliding.name = "_Animated_Marker_tmp"
                swapped_marker = (cairn_marker, "Cairn_Animated_Marker", colliding, "Animated_Marker")
            else:
                swapped_marker = (cairn_marker, "Cairn_Animated_Marker", None, None)
            cairn_marker.name = "Animated_Marker"

        bpy.ops.object.select_all(action="DESELECT")
        for obj in objs:
            obj.hide_set(False)
            obj.hide_viewport = False
            obj.select_set(True)
        if objs:
            bpy.context.view_layer.objects.active = objs[0]
        use_selection = True

    all_triangulated = all(
        len(p.vertices) == 3
        for obj in (objs if collection_name else bpy.data.objects)
        if obj.type == "MESH" and obj.data is not None
        for p in obj.data.polygons
    )

    try:
        bpy.ops.export_scene.gltf(
            filepath=output_glb,
            export_format="GLB",
            export_yup=True,
            export_apply=True,
            export_normals=True,
            export_tangents=all_triangulated,
            export_texcoords=True,
            export_image_format="AUTO",
            export_materials="EXPORT",
            export_attributes=True,
            export_cameras=False,
            export_lights=False,
            use_selection=use_selection,
        )
    finally:
        if swapped_marker is not None:
            cairn_marker, orig_cairn_name, colliding, orig_colliding_name = swapped_marker
            cairn_marker.name = orig_cairn_name
            if colliding is not None and orig_colliding_name is not None:
                colliding.name = orig_colliding_name
    print(f"Exported GLB: {output_glb} ({os.path.getsize(output_glb)} bytes)")


def main() -> None:
    input_blend, output_glb, collection_name = _parse_args()
    export_glb(output_glb=output_glb, input_blend=input_blend, collection_name=collection_name)


if __name__ == "__main__":
    main()
