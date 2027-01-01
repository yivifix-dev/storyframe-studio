"""
StoryFrame Studio — 3D Character Turnaround Preview & GLB/BLEND Exporter.
Renders a 3-view studio turnaround sheet (Front, 3/4, Back) + exports .glb and .blend.
Compatible with Blender 4.0 - 5.x.
"""

import json
import math
import os
import sys

import bpy

THIS_DIR = os.path.dirname(os.path.abspath(__file__))
if THIS_DIR not in sys.path:
    sys.path.insert(0, THIS_DIR)

from roblox_character import build_roblox_character, hex_to_rgba, make_plastic_material


def _clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _setup_studio_world_and_lights():
    scene = bpy.context.scene
    world = bpy.data.worlds.new("StoryFrameStudioWorld")
    scene.world = world
    if hasattr(world, "use_nodes") and not world.use_nodes:
        world.use_nodes = True
    nt = world.node_tree
    bg = nt.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.86, 0.87, 0.88, 1.0)
        bg.inputs["Strength"].default_value = 0.95

    # Soft studio floor for contact shadow
    bpy.ops.mesh.primitive_plane_add(size=18.0, location=(0.0, 0.0, 0.0))
    floor = bpy.context.active_object
    floor.name = "StudioFloor"
    floor_mat = make_plastic_material("StudioFloorMat", (0.86, 0.87, 0.88, 1.0), roughness=0.92, coat=0.0)
    floor.data.materials.append(floor_mat)

    def add_area(name, loc, rot_deg, energy, size, color=(1.0, 1.0, 1.0)):
        ld = bpy.data.lights.new(name=name, type="AREA")
        ld.energy = energy
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        lo.rotation_euler = tuple(math.radians(a) for a in rot_deg)
        scene.collection.objects.link(lo)

    # Key, Fill, Rim
    add_area("KeyLight", (-3.2, -4.5, 4.2), (55, 0, -35), energy=520.0, size=3.5)
    add_area("FillLight", (4.0, -3.5, 2.8), (65, 0, 42), energy=260.0, size=4.5, color=(0.95, 0.97, 1.0))
    add_area("RimLight", (0.0, 4.2, 3.6), (-55, 0, 0), energy=320.0, size=4.0)


def _setup_camera(scene):
    cam_data = bpy.data.cameras.new("TurnaroundCamera")
    cam_data.lens = 52.0
    cam_obj = bpy.data.objects.new("TurnaroundCamera", cam_data)
    cam_obj.location = (0.0, -6.2, 1.25)
    cam_obj.rotation_euler = (math.radians(88.5), 0.0, 0.0)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj


def _configure_render(scene, output_png, width=1280, height=720):
    engines = []
    try:
        engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    except Exception:
        engines = ["BLENDER_EEVEE_NEXT", "BLENDER_EEVEE", "CYCLES"]

    if "BLENDER_EEVEE_NEXT" in engines:
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    elif "BLENDER_EEVEE" in engines:
        scene.render.engine = "BLENDER_EEVEE"
    else:
        scene.render.engine = "CYCLES"

    if scene.render.engine == "CYCLES":
        scene.cycles.samples = 24
        if hasattr(scene.cycles, "use_denoising"):
            scene.cycles.use_denoising = False
    elif hasattr(scene, "eevee") and hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = 24

    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = output_png


def _delete_hierarchy(root_obj):
    to_remove = []

    def walk(obj):
        to_remove.append(obj)
        for ch in obj.children:
            walk(ch)

    walk(root_obj)
    for obj in reversed(to_remove):
        bpy.data.objects.remove(obj, do_unlink=True)


def main():
    argv = sys.argv
    if "--" not in argv:
        raise RuntimeError("Missing -- <payload.json>")
    payload_path = argv[argv.index("--") + 1]
    with open(payload_path, "r", encoding="utf-8") as f:
        payload = json.load(f)

    char_data = payload.get("character") or {}
    expression = payload.get("expression") or (char_data.get("roblox") or {}).get("expression") or "happy"
    output_png = payload["output_png"]
    output_glb = payload.get("output_glb") or ""
    output_blend = payload.get("output_blend") or ""

    _clear_scene()
    scene = bpy.context.scene
    _setup_studio_world_and_lights()
    _setup_camera(scene)

    col = bpy.data.collections.new("CharactersPreview")
    scene.collection.children.link(col)

    # 3-view turnaround: Front (left), 3/4 (center), Back (right)
    print("STORYFRAME_PROGRESS|20|Construyendo personaje 3D...")
    rig_front = build_roblox_character(char_data, col, location=(-1.55, 0.0, 0.0), rotation_z=0.0, expression=expression)
    rig_threeq = build_roblox_character(char_data, col, location=(0.0, 0.0, 0.0), rotation_z=math.radians(-32.0), expression=expression)
    rig_back = build_roblox_character(char_data, col, location=(1.55, 0.0, 0.0), rotation_z=math.radians(180.0), expression=expression)

    print("STORYFRAME_PROGRESS|55|Renderizando hoja de personaje 3D...")
    _configure_render(scene, output_png)
    bpy.ops.render.render(write_still=True)

    # Keep only a clean centered front-facing rig for .glb and .blend export
    _delete_hierarchy(rig_front["root"])
    _delete_hierarchy(rig_threeq["root"])
    _delete_hierarchy(rig_back["root"])
    rig_export = build_roblox_character(char_data, col, location=(0.0, 0.0, 0.0), rotation_z=0.0, expression=expression)
    rig_export["root"].name = "StoryFrame_Character"

    if output_glb:
        print("STORYFRAME_PROGRESS|82|Exportando modelo .GLB interactivo...")
        os.makedirs(os.path.dirname(output_glb), exist_ok=True)
        try:
            bpy.ops.export_scene.gltf(
                filepath=output_glb,
                export_format="GLB",
                use_selection=False,
            )
        except Exception as exc:
            print(f"[StoryFrame Blender] GLB export skipped: {exc}")

    if output_blend:
        print("STORYFRAME_PROGRESS|94|Guardando archivo .blend...")
        os.makedirs(os.path.dirname(output_blend), exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=output_blend)

    print("STORYFRAME_PROGRESS|100|Vista previa 3D lista")


if __name__ == "__main__":
    main()
